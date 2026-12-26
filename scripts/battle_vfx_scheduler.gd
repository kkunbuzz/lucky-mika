class_name BattleVfxScheduler
extends RefCounted
## 调度：cue 派发（世界/HUD 双时钟与历史）、同目标命中合并窗口、招式/完美闪避/追猎/
## 蓄力/Boss/预警/护盾/治疗/召唤的编排、弹道特效挂载、护盾光环生命周期、每帧推进。
# 不持有节点：field / hud / 两个时钟 / 历史 / 活跃列表 / 命中窗口 / 光环表都属于宿主
# BattleVfxDirector；cue 表走宿主的 _cue_table，节点搭建走宿主的 _spawner。
# host 不做强类型，且只持弱引用（WeakRef），避免与宿主形成 RefCounted 环而在退出时泄漏。

const SheetType = preload("res://scripts/battle_vfx_sheet.gd")

var _host_ref: WeakRef = null


func initialize(host) -> void:
	_host_ref = weakref(host)


func play_cue(cue_id: String, position: Vector2, params: Dictionary = {}) -> Dictionary:
	var _host = _host_ref.get_ref()
	var spec: Dictionary = _host._cue_table.cue_spec(cue_id)
	if spec.is_empty():
		push_warning("Unknown battle VFX cue: %s" % cue_id)
		return {}
	var layer := String(spec.get("layer", "world"))
	var cue := {
		"id": cue_id,
		"position": position,
		"params": params.duplicate(true),
		"tier": int(spec.get("tier", 1)),
		"variant": String(spec.get("variant", "neutral")),
		"shape": String(spec.get("shape", "")),
		"layer": layer,
		"time": float(_host.hud_clock) if layer == "hud" else float(_host.world_clock),
	}
	if layer == "hud":
		_host.hud_history.append(cue)
		while _host.hud_history.size() > int(_host.active_cap):
			_host.hud_history.remove_at(0)
		return cue
	_host.history.append(cue)
	while _host.history.size() > 240:
		_host.history.remove_at(0)
	var field: Node2D = _host.field
	if field != null and is_instance_valid(field) and field.is_inside_tree():
		cue["node"] = _host._spawner.spawn_cue_node(cue_id, position, spec, params)
	return cue


func play_projectile_fired(hostile: bool, kind: String, position: Vector2, direction: Vector2 = Vector2.RIGHT) -> Dictionary:
	var _host = _host_ref.get_ref()
	var side := "enemy" if hostile else "player"
	var profile: Dictionary = _host._cue_table.projectile_profile(hostile)
	var params := {"kind": kind, "direction": direction, "profile": profile}
	return play_cue("muzzle." + side, position, params)


func play_hit(target, tier: int, position: Vector2, params: Dictionary = {}) -> Dictionary:
	var _host = _host_ref.get_ref()
	var target_id := target_id_of(target)
	var now := float(_host.world_clock)
	var window_seconds := 0.05 if bool(params.get("multi_hit", false)) else 0.08
	var window: Dictionary = _host._hit_windows.get(target_id, {})
	if not window.is_empty() and now - float(window.get("time", -999.0)) <= window_seconds:
		if int(window.get("tier", 0)) >= tier:
			return window.get("cue", {})
		var old_node = window.get("node")
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()
			_host._active.erase(old_node)
	var side := String(params.get("variant", "player"))
	var cue_id := "impact.light.%s" % side
	if tier >= 3 and side == "player":
		cue_id = "impact.finisher.player"
	elif tier >= 2:
		cue_id = "impact.heavy.%s" % side
	var local_params := params.duplicate(true)
	local_params["target_id"] = target_id
	local_params["main_hit"] = true
	var cue := play_cue(cue_id, position, local_params)
	_host._hit_windows[target_id] = {"time": now, "tier": tier, "cue": cue, "node": cue.get("node")}
	return cue


func active_hit_tier(target) -> int:
	var _host = _host_ref.get_ref()
	var window: Dictionary = _host._hit_windows.get(target_id_of(target), {})
	return int(window.get("tier", 0))


## Phase B：招式起手 cue（脚边 gather/尘土或冲刺残影）；重击叠加拳位星闪与脚下尘土预兆。
func play_move_startup(move_id: String, unit) -> Dictionary:
	var _host = _host_ref.get_ref()
	var entry: Dictionary = _host._cue_table.move_entry(move_id)
	var cue_id := String(entry.get("startup_cue", ""))
	if cue_id == "":
		return {}
	var offset: Vector2 = _host._cue_table.entry_vec2(entry, "startup_offset", Vector2(0.0, -8.0))
	var params := unit_params(unit, offset, float(entry.get("startup_scale", 1.0)),
		float(entry.get("startup_rotation", 0.0)), int(entry.get("startup_z", 9)))
	var res := play_cue(cue_id, Vector2(params["position"]), params)
	if move_id == "mika_heavy" and unit != null and is_instance_valid(unit):
		var facing := unit_facing(unit)
		var base_pos := unit_position(unit)
		var fist_pos := base_pos + Vector2(28.0 if facing else -28.0, -96.0)
		_host._spawner.spawn_heavy_glint(fist_pos, facing)
		play_cue("move.ground_ring.small", base_pos + Vector2(0.0, -4.0),
			{"z_index": 9, "scale": 0.85, "duration_override": 0.18})
	return res


## Phase B：判定开始时的主弧。多段招式（A5）按 hit_index 换形状与角度。
func play_move_active(move_id: String, unit, hit_index: int = 1) -> Dictionary:
	var _host = _host_ref.get_ref()
	var entry: Dictionary = _host._cue_table.move_entry(move_id)
	var cue_id: String = _host._cue_table.resolve_move(move_id, "active", hit_index)
	if cue_id == "":
		return {}
	var offset: Vector2 = _host._cue_table.entry_vec2_indexed(entry, "active_offsets", "active_offset", hit_index, Vector2(0.0, -78.0))
	var rotation := float(_host._cue_table.entry_float_indexed(entry, "active_rotations", "active_rotation", hit_index, 0.0))
	var scale_value := float(_host._cue_table.entry_float_indexed(entry, "active_scales", "active_scale", hit_index, 1.0))
	var params := unit_params(unit, offset, scale_value, rotation, int(entry.get("active_z", 17)))
	return play_cue(cue_id, Vector2(params["position"]), params)


## Phase B：命中主爆点 + 招式专属余波（地面环、空中拖尾、A5 终结）。
func play_move_hit(move_id: String, target, tier: int, hit_index: int, position: Vector2, facing_right: bool = true) -> Dictionary:
	var _host = _host_ref.get_ref()
	var entry: Dictionary = _host._cue_table.move_entry(move_id)
	var multi := hit_index > 1 or int(entry.get("tier", 1)) >= 2
	var cue := play_hit(target, tier, position, {
		"variant": "player",
		"multi_hit": multi,
		"hit_index": hit_index,
		"facing": facing_right,
	})
	var ring_key := "finisher_ring" if tier >= 3 else "hit_ring"
	var ring_size := String(entry.get(ring_key, ""))
	if ring_size != "" and target != null and is_instance_valid(target):
		play_cue("move.ground_ring." + ring_size, target.position + Vector2(0.0, -6.0),
			{"z_index": 9, "scale": 1.0 if tier < 3 else 1.12})
	if bool(entry.get("hit_air_trail", false)):
		play_cue("trail.air.player", position + Vector2(0.0, -18.0),
			{"rotation": -1.42, "scale": 0.95, "z_index": 17})
	return cue


## Phase B：完美闪避只在 Boss 强普攻被无敌帧躲掉时调用。
func play_perfect_dodge(unit) -> Dictionary:
	return play_cue("perfect.dodge.player", unit_position(unit) + Vector2(0.0, -6.0),
		{"z_index": 9, "facing": unit_facing(unit)})


## Phase B：追猎开始——目标脚边锁定环 + 米卡脚边短尾。
func play_follow_lock(unit, target) -> Dictionary:
	var target_pos := unit_position(target)
	play_cue("follow.lock", target_pos + Vector2(0.0, -4.0), {"z_index": 9})
	return play_cue("dash.afterimage", unit_position(unit) + Vector2(0.0, -60.0),
		{"facing": unit_facing(unit), "scale": 0.62, "z_index": 16})


## Phase B：蓄力 release = 薄荷大爆点 + 双地面环。
func play_charge_release(unit) -> Dictionary:
	var at := unit_position(unit)
	play_cue("charge.release", at + Vector2(0.0, -70.0), {"z_index": 18})
	play_cue("move.ground_ring.large", at + Vector2(0.0, -6.0), {"z_index": 9, "scale": 1.12})
	play_cue("move.ground_ring.medium", at + Vector2(0.0, -6.0), {"z_index": 9, "scale": 0.82})
	return play_cue("impact.finisher.player", at + Vector2(0.0, -70.0), {"variant": "player"})


## Phase B：Boss 阶段爆裂。99 双形态额外叠一层更大的 99 专属爆发与第二道环。
func play_boss_phase(enemy) -> Dictionary:
	var at := unit_position(enemy)
	var is_final := is_boss99(enemy)
	var scale_value := 1.0 if is_final else 0.82
	var cue := play_cue("phase.change", at + Vector2(0.0, -90.0),
		{"scale": scale_value, "z_index": 20})
	play_cue("boss.phase.ring", at + Vector2(0.0, -6.0),
		{"z_index": 9, "scale": 1.08 if is_final else 0.84})
	if is_final:
		play_cue("boss99.phase", at + Vector2(0.0, -112.0), {"scale": 1.0, "z_index": 20})
		play_cue("boss.phase.ring", at + Vector2(0.0, -6.0), {"z_index": 9, "scale": 1.32})
	return cue


## Phase B：Boss 死亡残骸。小 Boss 用现有敌方爆炸，99 号用大爆点 + 双环。
func play_boss_death(enemy) -> Dictionary:
	var at := unit_position(enemy)
	var is_final := is_boss99(enemy)
	var cue: Dictionary
	if is_final:
		cue = play_cue("boss99.death", at + Vector2(0.0, -80.0), {"scale": 1.0, "z_index": 20})
	else:
		cue = play_cue("boss.death", at + Vector2(0.0, -70.0), {"scale": 0.78, "z_index": 20})
	play_cue("boss.death.ring", at + Vector2(0.0, -6.0),
		{"z_index": 9, "scale": 1.28 if is_final else 0.88})
	if is_final:
		play_cue("boss.death.ring", at + Vector2(0.0, -6.0), {"z_index": 9, "scale": 1.62})
	return cue


## 99 号双形态普攻与强普攻：99A 为折纸粉白袖风/前冲气浪锥，99B 为裂核重爪/前方半圆过载穹顶。
## 强普攻特效严格贴合前方半圆判定区，背后不叠全圆震波环，让玩家一眼读清“绕到身后即安全”。
func play_boss99_attack(enemy, is_strong: bool = false, is_second: bool = false) -> Dictionary:
	var phase_idx: int = 0
	if enemy != null and is_instance_valid(enemy) and enemy.get("phase_index") != null:
		phase_idx = int(enemy.get("phase_index"))
	if phase_idx <= 0:
		if not is_strong:
			var arc_scale: float = 0.95 if not is_second else 1.02
			var arc_rot: float = -0.10 if is_second else 0.06
			var arc_params: Dictionary = unit_params(enemy, Vector2(56.0, -82.0), arc_scale, arc_rot, 18)
			return play_cue("boss99.a.arc", Vector2(arc_params["position"]), arc_params)
		var heavy_a_params: Dictionary = unit_params(enemy, Vector2(52.0, -56.0), 1.06, 0.0, 19)
		return play_cue("boss99.a.heavy", Vector2(heavy_a_params["position"]), heavy_a_params)
	if not is_strong:
		var claw_scale: float = 1.0 if not is_second else 1.08
		var claw_rot: float = 0.14 if is_second else -0.08
		var claw_params: Dictionary = unit_params(enemy, Vector2(64.0, -84.0), claw_scale, claw_rot, 18)
		return play_cue("boss99.b.claw", Vector2(claw_params["position"]), claw_params)
	var slam_params: Dictionary = unit_params(enemy, Vector2(18.0, -14.0), 1.06, 0.0, 19)
	return play_cue("boss99.b.slam", Vector2(slam_params["position"]), slam_params)


## 99 号核心聚能涡流：覆盖强普攻蓄力（strong）、弹幕咏唱（barrage）与破壳重启（reboot）。
func play_boss99_charge(enemy, kind: String = "strong") -> Dictionary:
	var at: Vector2 = unit_position(enemy)
	var charge_scale: float = 0.95
	if kind == "reboot":
		charge_scale = 1.08
	elif kind == "barrage":
		charge_scale = 0.88
	var cue: Dictionary = play_cue("boss99.core.charge", at + Vector2(0.0, -82.0),
		{"scale": charge_scale, "z_index": 19})
	if kind == "reboot":
		play_cue("boss99.a.pulse", at + Vector2(0.0, -6.0), {"z_index": 9})
	return cue


## 99A 第一条命归零瞬间的外壳崩裂闪光与脚底震波环。
func play_boss99_shell_crack(enemy) -> Dictionary:
	var at: Vector2 = unit_position(enemy)
	var cue: Dictionary = play_cue("boss99.shell.crack", at + Vector2(0.0, -76.0),
		{"scale": 0.86, "z_index": 20})
	play_cue("boss.phase.ring", at + Vector2(0.0, -6.0), {"scale": 0.96, "z_index": 9})
	return cue


## 99A 周期脉冲能力：脚下脉冲环 + 胸口聚能涡流。
func play_boss99_pulse(enemy) -> Dictionary:
	var at: Vector2 = unit_position(enemy)
	var cue: Dictionary = play_cue("boss99.a.pulse", at + Vector2(0.0, -6.0),
		{"scale": 1.12, "z_index": 9})
	play_cue("boss99.core.charge", at + Vector2(0.0, -82.0), {"scale": 0.78, "z_index": 18})
	return cue


## 米卡受创击倒触地与战败终结震地演出。
func play_hero_knockdown_slam(hero, is_defeat: bool = false) -> Dictionary:
	var at: Vector2 = unit_position(hero)
	var slam_scale: float = 1.18 if is_defeat else 0.98
	var cue: Dictionary = play_cue("hero.knockdown.slam", at + Vector2(0.0, -6.0),
		{"scale": slam_scale, "z_index": 9})
	play_cue("jump.land", at + Vector2(0.0, -4.0), {"facing": unit_facing(hero), "z_index": 9})
	if is_defeat:
		play_cue("hero.defeat.burst", at + Vector2(0.0, -76.0), {"scale": 1.06, "z_index": 19})
		play_cue("boss.phase.ring", at + Vector2(0.0, -6.0), {"scale": 0.88, "z_index": 9})
	return cue


func play_warning(kind: String, source, position: Vector2, duration: float, params: Dictionary = {}) -> Dictionary:
	var local_params := params.duplicate(true)
	local_params["duration_override"] = duration
	local_params["source"] = source
	return play_cue("warning." + kind, position, local_params)


func play_shield_changed(unit, before: int, after: int, position: Vector2 = Vector2.INF) -> Dictionary:
	var at := position if position != Vector2.INF else unit_position(unit)
	var side := unit_side(unit)
	if after > before:
		ensure_aura(unit, side)
		return play_cue("shield.gain." + side, at, {"amount": after - before})
	if after > 0:
		flash_aura(unit)
		return play_cue("shield.absorb." + side, at, {"amount": before - after})
	remove_aura(unit)
	return play_cue("shield.break." + side, at, {"amount": before})


func play_heal(source, target, position: Vector2 = Vector2.INF) -> Dictionary:
	var at := position if position != Vector2.INF else unit_position(target)
	var params := {
		"from": unit_position(source),
		"to": unit_position(target) + Vector2(0.0, -78.0),
	}
	play_cue("heal.beam", at, params)
	return play_cue("heal.bloom", at, {})


func play_summon_portal(position: Vector2, hostile: bool = true) -> Dictionary:
	var side := "enemy" if hostile else "player"
	return play_cue("summon.portal." + side, position, {})


func attach_projectile_visual(projectile: Node2D, hostile: bool) -> bool:
	var _host = _host_ref.get_ref()
	if projectile == null or not is_instance_valid(projectile):
		return false
	var profile: Dictionary = _host._cue_table.projectile_profile(hostile)
	var default_asset_id: String = String(profile.get("asset_id", ""))
	var default_scale: float = float(profile.get("render_scale", 0.4))
	var sheet: SheetType = null
	if hostile and projectile.has_meta("vfx_kind") and String(projectile.get_meta("vfx_kind")) == "boss99_orb":
		var boss99_entry: Dictionary = _host._cue_table.asset_entry("fx_boss99_b_orb")
		if not boss99_entry.is_empty():
			var boss99_sheet: SheetType = SheetType.new()
			if boss99_sheet.setup(boss99_entry, 0.0, bool(_host.reduce_flash), 0.72):
				sheet = boss99_sheet
			else:
				boss99_sheet.queue_free()
	if sheet == null:
		if default_asset_id == "":
			return false
		var entry: Dictionary = _host._cue_table.asset_entry(default_asset_id)
		if entry.is_empty():
			return false
		var default_sheet: SheetType = SheetType.new()
		if not default_sheet.setup(entry, 0.0, bool(_host.reduce_flash), default_scale):
			default_sheet.queue_free()
			return false
		sheet = default_sheet
	for child in projectile.get_children():
		if child is Polygon2D:
			child.visible = false
		elif not hostile and child is Line2D:
			child.visible = false
	var pivot := Node2D.new()
	pivot.name = "VfxPivot"
	var init_dir: Variant = projectile.get("direction")
	if init_dir is Vector2 and (init_dir as Vector2).length_squared() > 0.001:
		pivot.rotation = (init_dir as Vector2).angle()
	projectile.add_child(pivot)
	pivot.add_child(sheet)
	projectile.set_meta("vfx_sheet", sheet)
	projectile.set_meta("vfx_pivot", pivot)
	projectile.set_meta("vfx_last_pos", projectile.position)
	projectile.set_meta("vfx_hostile", hostile)
	projectile.set_meta("vfx_trail_t", 0.0)
	return true


func advance_projectile(projectile: Node2D, step: float) -> void:
	if projectile == null or not is_instance_valid(projectile) or not projectile.has_meta("vfx_sheet"):
		return
	var sheet = projectile.get_meta("vfx_sheet")
	if sheet is SheetType:
		sheet.advance(step)
	var prev_pos: Vector2 = projectile.get_meta("vfx_last_pos", projectile.position)
	var delta_pos: Vector2 = projectile.position - prev_pos
	if projectile.has_meta("vfx_pivot"):
		var pivot = projectile.get_meta("vfx_pivot")
		if pivot != null and is_instance_valid(pivot):
			if delta_pos.length_squared() > 0.01:
				pivot.rotation = delta_pos.angle()
	projectile.set_meta("vfx_last_pos", projectile.position)
	# 玩家火球飞行时每 2 帧（约 1/30s）在尾部生成一个逐渐缩小的薄荷方块残影。
	if not bool(projectile.get_meta("vfx_hostile", true)):
		var _host = _host_ref.get_ref()
		var trail_t := float(projectile.get_meta("vfx_trail_t", 0.0)) + maxf(0.0, step)
		var interval := 2.0 / 60.0
		if trail_t >= interval:
			trail_t = fmod(trail_t, interval)
			var back_dir := -delta_pos.normalized() if delta_pos.length_squared() > 0.01 else Vector2.LEFT
			var spawn_pos := projectile.position + back_dir * 22.0
			_host._spawner.spawn_fireball_afterimage(spawn_pos)
		projectile.set_meta("vfx_trail_t", trail_t)


func play_shield_aura(unit, side: String, duration: float = -1.0) -> void:
	ensure_aura(unit, side, duration)


## 护盾吸收命中时的短促波纹（docs/027 §5.7）。
func flash_shield_aura(unit) -> void:
	flash_aura(unit)


func clear_shield_aura(unit) -> void:
	remove_aura(unit)


## 护盾剩余时间进入最后 1.2s 时返回 true；HUD 与光环用同一阈值。
func is_shield_critical(unit) -> bool:
	var _host = _host_ref.get_ref()
	if unit == null or not is_instance_valid(unit):
		return false
	var aura = _host._shield_nodes.get(unit.get_instance_id())
	if aura == null or not is_instance_valid(aura):
		return false
	if not aura.has_meta("vfx_expires_at"):
		return false
	return float(aura.get_meta("vfx_expires_at")) - float(_host.world_clock) <= float(_host.SHIELD_CRITICAL_LEAD)


## 波末进入商店时清掉已冻结的短命世界特效；护盾光环等持续状态保留。
func clear_transient_world() -> void:
	var _host = _host_ref.get_ref()
	for node in _host._active:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_host._active.clear()
	_host._hit_windows.clear()


func advance(step: float) -> void:
	var _host = _host_ref.get_ref()
	_host.world_clock += maxf(0.0, step)
	cleanup_hit_windows()
	var active: Array[Node2D] = _host._active
	active = active.filter(func(node): return node != null and is_instance_valid(node))
	_host._active = active
	for node in _host._active.duplicate():
		var age := float(node.get_meta("vfx_age", 0.0)) + step
		node.set_meta("vfx_age", age)
		_host._spawner.update_cue_node(node, age)
		var life := float(node.get_meta("vfx_life", 0.0))
		if life > 0.0 and age >= life:
			_host._active.erase(node)
			node.queue_free()
	update_auras()


func advance_hud(delta: float) -> void:
	var _host = _host_ref.get_ref()
	_host.hud_clock += maxf(0.0, delta)
	var cutoff := float(_host.hud_clock) - 2.0
	var kept: Array[Dictionary] = _host.hud_history
	kept = kept.filter(func(cue: Dictionary): return float(cue.get("time", 0.0)) >= cutoff)
	_host.hud_history = kept


func active_count() -> int:
	var _host = _host_ref.get_ref()
	var active: Array[Node2D] = _host._active
	active = active.filter(func(node): return node != null and is_instance_valid(node))
	_host._active = active
	return active.size()


func cleanup_hit_windows() -> void:
	var _host = _host_ref.get_ref()
	var now := float(_host.world_clock)
	for key: int in _host._hit_windows.keys():
		var entry: Dictionary = _host._hit_windows[key]
		if now - float(entry.get("time", 0.0)) > 0.08:
			_host._hit_windows.erase(key)


func target_id_of(target) -> int:
	return target.get_instance_id() if target != null and is_instance_valid(target) else 0


func unit_position(unit) -> Vector2:
	return unit.position if unit != null and is_instance_valid(unit) and "position" in unit else Vector2.ZERO


func unit_facing(unit) -> bool:
	if unit != null and is_instance_valid(unit) and unit.has_method("facing_right"):
		return bool(unit.facing_right())
	return true


func unit_params(unit, offset: Vector2, scale_value: float, rotation: float, z_index: int) -> Dictionary:
	var facing := unit_facing(unit)
	var at := unit_position(unit) + Vector2(offset.x if facing else -offset.x, offset.y)
	if unit != null and is_instance_valid(unit):
		var jump_height = unit.get("jump_height")
		if jump_height != null:
			at.y -= float(jump_height)
	return {
		"position": at,
		"facing": facing,
		"scale": scale_value,
		"rotation": rotation,
		"z_index": z_index,
	}


func is_boss99(unit) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	return String(unit.get("enemy_key")).begins_with("boss99")


func unit_side(unit) -> String:
	if unit != null and is_instance_valid(unit):
		if unit.get("hero_key") == "mika" or unit.is_in_group("player"):
			return "player"
		if unit.has_method("is_boss") or unit.get("enemy_key") != null:
			return "enemy"
	return "player"


func unit_from_id(id: int) -> Node:
	var _host = _host_ref.get_ref()
	if _host == null:
		return null
	var field: Node2D = _host.field
	if field == null:
		return null
	for node in field.get_children():
		if node.get_instance_id() == id:
			return node
	return null


func ensure_aura(unit, side: String, duration: float = -1.0) -> void:
	var _host = _host_ref.get_ref()
	if _host == null or unit == null or not is_instance_valid(unit):
		return
	var field: Node2D = _host.field
	if field == null:
		return
	var id: int = unit.get_instance_id()
	var existing = _host._shield_nodes.get(id)
	if existing != null and is_instance_valid(existing):
		if duration > 0.0:
			existing.set_meta("vfx_expires_at", float(_host.world_clock) + duration)
			existing.set_meta("critical_announced", false)
		existing.set_meta("shield_side", side)
		return
	var cue_id := "shield.aura." + side
	var manifest: Dictionary = _host._cue_table.manifest()
	var mapping: Variant = manifest.get("cue_sheets", {}).get(cue_id, null)
	var aura: Node2D = null
	if mapping != null:
		var asset_id := String(mapping.get("asset_id", "")) if mapping is Dictionary else String(mapping)
		var scale_value := float(mapping.get("render_scale", 0.45)) if mapping is Dictionary else 0.45
		var entry: Dictionary = _host._cue_table.asset_entry(asset_id)
		if not entry.is_empty():
			var sheet := SheetType.new()
			if sheet.setup(entry, 0.0, bool(_host.reduce_flash), scale_value):
				aura = sheet
			else:
				sheet.free()
	if aura == null:
		var player_color: Color = _host.PLAYER_COLOR
		aura = _host._spawner.make_ring(58.0, player_color if side == "player" else Color("#FA7DA2"), 3.0, 32)
		aura.scale = Vector2(1.0, 0.48)
	aura.name = "VFX_ShieldAura"
	aura.position = unit.position + Vector2(0.0, -70.0)
	aura.set_meta("vfx_anchor_offset", aura.anchor_offset if aura is SheetType else Vector2.ZERO)
	aura.set_meta("vfx_base_scale", aura.scale)
	aura.set_meta("unit_id", id)
	aura.set_meta("shield_side", side)
	aura.set_meta("critical_announced", false)
	if duration > 0.0:
		aura.set_meta("vfx_expires_at", float(_host.world_clock) + duration)
	field.add_child(aura)
	_host._shield_nodes[id] = aura


func flash_aura(unit) -> void:
	var _host = _host_ref.get_ref()
	if _host == null or unit == null or not is_instance_valid(unit):
		return
	var aura = _host._shield_nodes.get(unit.get_instance_id())
	if aura != null and is_instance_valid(aura):
		aura.set_meta("flash_until", float(_host.world_clock) + 0.16)


func remove_aura(unit) -> void:
	var _host = _host_ref.get_ref()
	if _host == null or unit == null or not is_instance_valid(unit):
		return
	var aura = _host._shield_nodes.get(unit.get_instance_id())
	if aura != null and is_instance_valid(aura):
		aura.queue_free()
	_host._shield_nodes.erase(unit.get_instance_id())


func update_auras() -> void:
	var _host = _host_ref.get_ref()
	if _host == null:
		return
	var now := float(_host.world_clock)
	for id: int in _host._shield_nodes.keys():
		var aura = _host._shield_nodes[id]
		if aura == null or not is_instance_valid(aura):
			_host._shield_nodes.erase(id)
			continue
		if aura.has_meta("vfx_expires_at") and now >= float(aura.get_meta("vfx_expires_at", -1.0)):
			aura.queue_free()
			_host._shield_nodes.erase(id)
			continue
		var unit = unit_from_id(id)
		if unit == null or not is_instance_valid(unit):
			aura.queue_free()
			_host._shield_nodes.erase(id)
			continue
		var anchor_offset: Vector2 = aura.get_meta("vfx_anchor_offset", Vector2.ZERO)
		aura.position = unit.position + Vector2(0.0, -70.0) + anchor_offset
		if aura is SheetType:
			aura.advance(1.0 / 60.0)
		var base_scale: Vector2 = aura.get_meta("vfx_base_scale", Vector2.ONE)
		var flashing := now < float(aura.get_meta("flash_until", -1.0))
		var critical: bool = aura.has_meta("vfx_expires_at") and float(aura.get_meta("vfx_expires_at")) - now <= float(_host.SHIELD_CRITICAL_LEAD)
		if critical and not bool(aura.get_meta("critical_announced", false)):
			aura.set_meta("critical_announced", true)
			var side := String(aura.get_meta("shield_side", "enemy"))
			play_cue("shield.critical." + side, unit.position + Vector2(0.0, -70.0),
				{"z_index": 17, "scale": 0.82})
		if critical:
			# 低频呼吸，不做闪烁：临界只提示“快没了”，不制造大面积亮度变化。
			var breathe := 0.5 + 0.5 * sin(now * 5.2)
			aura.modulate.a = 0.42 + 0.15 * breathe
			aura.scale = base_scale * Vector2(1.0 + 0.035 * breathe, 1.0 + 0.018 * breathe)
		elif flashing:
			aura.modulate.a = 0.86
			aura.scale = base_scale * Vector2(1.08, 1.08)
		else:
			aura.modulate.a = 0.52
			aura.scale = base_scale
