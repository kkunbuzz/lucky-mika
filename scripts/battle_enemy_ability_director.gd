class_name EnemyAbilityDirector
extends RefCounted
## 敌方能力编排：开火与炮击预警、召唤/治疗/护盾、Boss 形态与生命、警戒朝向、护盾可视化。
#
# 不持有节点：field / vfx / hud / enemies 都属于战斗控制器 host，本类只簿记计时状态
# （地面预警圈、待入场召唤、单位护盾快照）。host 不做强类型，避免类引用环。

const Boss99HazardType = preload("res://scripts/battle_boss99_hazard_director.gd")
const TacticsType = preload("res://scripts/battle_enemy_tactics.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

var _host = null
## 地面预警圈（投弹机的落点提示）。
var telegraphs: Array[Dictionary] = []
## 已触发、等待预亮结束再入场的召唤。
var pending_summons: Array[Dictionary] = []
## 已蓄能预亮、等待前摇到期连发射出的扇形弹幕（如 99B 三连裂核脉冲弹）。
var pending_barrages: Array[Dictionary] = []
## 99 号专属场域招式导演（快乐方盒 / 22:00 跳躲脉冲波 / 全城红线扫射）。
var _boss99_hazards := Boss99HazardType.new()
## 兼容旧白盒字段访问（tests/m2_combat_and_synergy_test.gd 等）。
var pending_hazards: Array[Dictionary]:
	get: return _boss99_hazards.pending_hazards
	set(value): _boss99_hazards.pending_hazards = value
## 单位护盾数值快照（instance id → 当前护盾），驱动获得/吸收/破碎三态可视化。
var _shield_snapshot: Dictionary = {}
## 99 号上一轮选用的招式编号（instance id → pattern），防止连续两轮复读同一招。
var _boss99_last_pattern: Dictionary = {}


func initialize(host) -> void:
	_host = host
	_boss99_hazards.initialize(host)


## 重开一场：待入场召唤、待发射弹幕、99 号场域事件与护盾快照归零。
func reset_run() -> void:
	pending_summons.clear()
	pending_barrages.clear()
	_boss99_hazards.clear_field()
	_shield_snapshot.clear()
	_boss99_last_pattern.clear()


## 清场：释放全部预警圈节点、待发射弹幕与 99 号场域招式节点。
func clear_field() -> void:
	for entry in telegraphs:
		var node = entry.get("node")
		if node != null and is_instance_valid(node):
			node.queue_free()
	telegraphs.clear()
	pending_barrages.clear()
	_boss99_hazards.clear_field()
	_boss99_last_pattern.clear()


func on_enemy_fired(enemy, target_node, damage, aim_angle: float = 0.0, extra_spec: Dictionary = {}) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var spec: Dictionary = extra_spec
	var actual_damage: int = 0
	if damage is Dictionary:
		spec = damage
		actual_damage = int(spec.get("damage", int(enemy.atk)))
	else:
		actual_damage = int(damage)
	if enemy.is_artillery() and spec.is_empty():
		_launch_artillery(enemy, target_node, actual_damage)
		return
	var from: Vector2 = enemy.position + Vector2(0.0, -95.0)
	var resolved_target = target_node
	if (resolved_target == null or not is_instance_valid(resolved_target)) and _host != null and _host.has_method("main_hero"):
		resolved_target = _host.main_hero()
	var targets: Array = []
	if resolved_target != null and is_instance_valid(resolved_target):
		targets = [resolved_target]
	# 敌弹朝"开火那一刻"的目标位置直飞：玩家可以靠走位躲开，
	# 连发时每发再偏一点角度，形成扇形。
	var aim: Vector2 = Vector2.LEFT
	if spec.has("direction") and spec["direction"] is Vector2 and (spec["direction"] as Vector2).length() > 0.01:
		var spec_dir: Vector2 = spec["direction"]
		aim = spec_dir.normalized()
	elif not targets.is_empty():
		aim = (resolved_target.position + Vector2(0.0, -95.0)) - from
	if aim.length() < 0.01:
		aim = Vector2.LEFT
	aim = aim.normalized().rotated(aim_angle)
	_host._spawn_projectile(from, targets, actual_damage, true, aim, spec)
	if _host.vfx != null:
		_host.vfx.play_projectile_fired(true, "bolt", from, aim)
	if not bool(spec.get("silent_log", false)):
		_host._log_event("%s 开火。" % enemy.display_name, BattleConfig.COLOR_YELLOW)


## 投弹机的抛射：先在落点画预警圈，再让炸弹按抛物线飞过去。
## 预警圈就是给玩家的"读招窗口"——没有它，范围伤害就是耍赖。
func _launch_artillery(enemy, target_node, damage) -> void:
	var flight := maxf(0.4, float(enemy.flight_time))
	var start: Vector2 = enemy.position + Vector2(0.0, -95.0)
	var impact: Vector2 = enemy.position + Vector2(-160.0, -20.0)
	if target_node != null and is_instance_valid(target_node):
		var lead_x: float = TacticsType.artillery_lead_offset_x(target_node)
		var aim_x: float = float(target_node.position.x) + lead_x
		if _host != null and _host.has_method("playable_x_bounds"):
			var pb: Vector2 = Vector2(_host.call("playable_x_bounds"))
			aim_x = clampf(aim_x, pb.x + 28.0, pb.y - 28.0)
		impact = Vector2(aim_x, float(target_node.position.y) - 20.0)
	var gravity := 1100.0
	var launch := (impact - start) / flight - Vector2(0.0, 0.5 * gravity * flight)
	var r := maxf(28.0, enemy.blast_radius)
	var ry := r * 0.56
	# 统一预警语言：半透明红色实心底 + pink_hot 亮边 + 从中心向外填满的进度区，填满即落地爆炸。
	var marker := _make_ground_warning_zone(r, ry)
	marker.position = impact + Vector2(0.0, 8.0)
	marker.z_index = 8
	_host.field.add_child(marker)
	telegraphs.append({
		"node": marker,
		"fill": marker.get_node_or_null("ProgressFill"),
		"rim": marker,
		"life": flight,
		"total": flight,
	})
	var projectile := LuckyBattleProjectile.new()
	projectile.hostile = true
	projectile.damage = damage
	projectile.target = null
	projectile.target_point = impact
	projectile.gravity = gravity
	projectile.launch_velocity = launch
	projectile.flight_time = flight
	projectile.impact_radius = enemy.blast_radius
	projectile.telegraph = marker
	projectile.homing = false
	projectile.z_index = 10
	projectile.position = start
	_host.field.add_child(projectile)
	_host.projectiles.append(projectile)
	projectile.impact.connect(func(_victim, dealt: int) -> void:
		_host._on_projectile_impact(projectile, dealt))
	_host._log_event("%s 抛出了炸弹。" % enemy.display_name, BattleConfig.COLOR_YELLOW)


## 预警圈与蓄能弹幕推进：投弹圈越接近落地越小越亮；蓄能弹幕到期后向米卡扇形齐射。
func tick_telegraphs(step: float) -> void:
	var alive: Array[Dictionary] = []
	for entry in telegraphs:
		entry["life"] = float(entry["life"]) - step
		var node = entry["node"]
		if node == null or not is_instance_valid(node) or float(entry["life"]) <= 0.0:
			if node != null and is_instance_valid(node):
				node.queue_free()
			continue
		var total := maxf(0.01, float(entry["total"]))
		var t := clampf(1.0 - float(entry["life"]) / total, 0.0, 1.0)
		var fill_node := entry.get("fill") as Polygon2D
		if fill_node != null and is_instance_valid(fill_node):
			var fill_scale := lerpf(0.06, 1.0, t)
			fill_node.scale = Vector2(fill_scale, fill_scale)
			var ring_node := node as Line2D
			if ring_node != null:
				ring_node.default_color = Color("#FFF9EA", 0.96) if t >= 0.88 else Color("#FB4F83", lerpf(0.78, 0.98, t))
		else:
			var ring := node as Line2D
			if ring != null:
				ring.scale = Vector2.ONE * lerpf(1.3, 0.85, t)
				ring.default_color = Color(BattleConfig.VFX_WARNING_COLOR.r, BattleConfig.VFX_WARNING_COLOR.g, BattleConfig.VFX_WARNING_COLOR.b, lerpf(0.30, 0.95, t))
		alive.append(entry)
	telegraphs = alive
	_boss99_hazards.tick(step)
	if pending_barrages.is_empty():
		return
	var remaining_barrages: Array[Dictionary] = []
	for barrage in pending_barrages:
		var left: float = float(barrage.get("left", 0.0)) - step
		barrage["left"] = left
		if left > 0.0:
			remaining_barrages.append(barrage)
			continue
		_fire_pending_barrage(barrage)
	pending_barrages = remaining_barrages


## Boss / 小 boss 的专属能力（docs/025）。远程连发单位普攻已在开火时打出扇形，近战 barrage（如 99B）在此蓄能齐射。
func on_ability_used(enemy, ability: String) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	match ability:
		"summon":
			_do_summon(enemy)
		"heal":
			_do_heal(enemy)
		"shield":
			_do_shield(enemy)
		"barrage":
			_do_barrage(enemy)
		"lunge":
			_do_lunge(enemy)
		_:
			pass


## 蛛卫 84 号直线突进扑击：先在前方铺设 0.65s 地面红警通道，再由 AI 导演高速冲刺。
func _do_lunge(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
		return
	var target = enemy.current_target
	if (target == null or not is_instance_valid(target)) and _host != null and _host.has_method("main_hero"):
		target = _host.main_hero()
	var dir_x: float = -1.0
	if target != null and is_instance_valid(target):
		dir_x = 1.0 if float(target.position.x) >= float(enemy.position.x) else -1.0
	enemy._facing_right = dir_x > 0.0
	if enemy.actor != null:
		enemy.actor.set_facing_right(enemy._facing_right)
		enemy.actor.play_cast()
	enemy._lunge_dir_x = dir_x
	enemy._lunge_windup = 0.65
	enemy._lunge_time = 0.0
	enemy._lunge_recovery = 0.0
	enemy._lunge_hit_done = false
	var line := Line2D.new()
	line.width = 24.0
	line.default_color = Color(BattleConfig.VFX_WARNING_COLOR.r, BattleConfig.VFX_WARNING_COLOR.g, BattleConfig.VFX_WARNING_COLOR.b, 0.72)
	line.points = PackedVector2Array([Vector2.ZERO, Vector2(dir_x * 320.0, 0.0)])
	line.position = enemy.position + Vector2(0.0, -8.0)
	line.z_index = 8
	_host.field.add_child(line)
	telegraphs.append({"node": line, "life": 0.65, "total": 0.65})
	_host._sfx("combo")
	_host._log_event("%s 蓄力准备直线突进！" % enemy.display_name, BattleConfig.COLOR_YELLOW)


func _do_barrage(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive) or bool(enemy._reviving):
		return
	# 远程连发单位（如胡杨 95 号）已在普通开火时走 burst 扇形，此处只驱动近战 Boss（99B）的专属招式循环。
	if enemy.is_ranged():
		return
	if String(enemy.enemy_key) == "boss99":
		var step_idx: int = int(enemy._boss99_pattern_step)
		enemy._boss99_pattern_step = step_idx + 1
		var hero_b = _host.main_hero() if _host != null and _host.has_method("main_hero") else null
		var gap_b: float = absf(float(hero_b.position.x) - float(enemy.position.x)) \
			if (hero_b != null and is_instance_valid(hero_b)) else 260.0
		var boss_id_b: int = enemy.get_instance_id()
		var last_b: int = int(_boss99_last_pattern.get(boss_id_b, -1))
		var pat_b: int = TacticsType.pick_boss99_pattern(1, gap_b, last_b, step_idx)
		_boss99_last_pattern[boss_id_b] = pat_b
		match pat_b:
			1:
				trigger_boss99_red_cable_sweep(enemy)
				return
			2:
				trigger_boss99_ground_wave(enemy)
				return
			_:
				pass
	if enemy.actor != null:
		enemy.actor.play_cast()
	var dir: Vector2 = warning_direction(enemy)
	var target_pos: Vector2 = enemy.position + dir * 260.0
	var hero = _host.main_hero() if _host != null and _host.has_method("main_hero") else null
	if hero != null and is_instance_valid(hero):
		target_pos = hero.position
	on_telegraph_started(enemy, "barrage", target_pos, dir, 0.50)
	if _host.vfx != null and _host.vfx.has_method("play_boss99_charge") and String(enemy.enemy_key) == "boss99":
		_host.vfx.play_boss99_charge(enemy, "barrage")
	_host._sfx("charge_start")
	pending_barrages.append({
		"enemy": enemy,
		"left": 0.50,
		"dir": dir,
	})


func _fire_pending_barrage(barrage: Dictionary) -> void:
	var enemy = barrage.get("enemy")
	if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive) or bool(enemy._reviving):
		return
	var target_hero = enemy.current_target
	if (target_hero == null or not is_instance_valid(target_hero)) and _host != null and _host.has_method("main_hero"):
		target_hero = _host.main_hero()
	var from_pos: Vector2 = enemy.position + Vector2(0.0, -95.0)
	var base_dir: Vector2 = Vector2.LEFT
	if barrage.has("dir") and barrage["dir"] is Vector2:
		var cached_dir: Vector2 = barrage["dir"]
		if cached_dir.length() > 0.01:
			base_dir = cached_dir.normalized()
	if target_hero != null and is_instance_valid(target_hero):
		var toward: Vector2 = (target_hero.position + Vector2(0.0, -95.0)) - from_pos
		if toward.length() > 1.0:
			base_dir = toward.normalized()
	var count: int = maxi(3, int(enemy.burst))
	# 99B 半血以下狂暴升级：3 枚扇形升格为 5 枚裂核弹幕！
	if String(enemy.enemy_key) == "boss99" and int(enemy.hp) * 2 <= maxi(1, int(enemy.max_hp)):
		count = maxi(count, 5)
	var spread_deg: float = float(enemy.burst_spread)
	if spread_deg <= 0.0:
		spread_deg = 34.0
	if count >= 5:
		spread_deg = maxf(spread_deg, 52.0)
	var spread_rad: float = deg_to_rad(spread_deg)
	var orb_kind: String = "boss99_orb" if String(enemy.enemy_key) == "boss99" else "orb"
	var orb_damage: int = maxi(6, int(round(float(enemy.atk) * 0.85)))
	for idx in range(count):
		var ratio: float = 0.0 if count <= 1 else (float(idx) / float(count - 1)) * 2.0 - 1.0
		var shot_dir: Vector2 = base_dir.rotated(ratio * spread_rad * 0.5)
		on_enemy_fired(enemy, target_hero, {
			"kind": orb_kind,
			"direction": shot_dir,
			"speed": 320.0,
			"damage": orb_damage,
			"radius": 18.0,
			"silent_log": idx > 0,
		})
	_host._sfx("fireball_cast")


func _do_summon(enemy) -> void:
	# 99 号无论在第 10 关还是梦境连战都严格零杂兵，按 3 招循环演绎陪护外壳主题招式：
	# 0=病房主脑脉冲，1=快乐方盒落雨，2=22:00 跳躲贴地脉冲波。
	if enemy != null and is_instance_valid(enemy) and String(enemy.enemy_key) == "boss99":
		if not bool(enemy.is_alive) or bool(enemy._reviving):
			return
		var step_idx: int = int(enemy._boss99_pattern_step)
		enemy._boss99_pattern_step = step_idx + 1
		var hero_s = _host.main_hero() if _host != null and _host.has_method("main_hero") else null
		var gap_s: float = absf(float(hero_s.position.x) - float(enemy.position.x)) \
			if (hero_s != null and is_instance_valid(hero_s)) else 260.0
		var boss_id_s: int = enemy.get_instance_id()
		var last_s: int = int(_boss99_last_pattern.get(boss_id_s, -1))
		var pat_s: int = TacticsType.pick_boss99_pattern(0, gap_s, last_s, step_idx)
		_boss99_last_pattern[boss_id_s] = pat_s
		match pat_s:
			1:
				trigger_boss99_happiness_boxes(enemy)
				return
			2:
				trigger_boss99_ground_wave(enemy)
				return
			_:
				pass
		if enemy.actor != null:
			enemy.actor.play_cast()
		if _host.vfx != null and _host.vfx.has_method("play_boss99_pulse"):
			_host.vfx.play_boss99_pulse(enemy)
		var target_hero = enemy.current_target
		if (target_hero == null or not is_instance_valid(target_hero)) and _host.has_method("main_hero"):
			target_hero = _host.main_hero()
		var from_pos: Vector2 = enemy.position + Vector2(0.0, -95.0)
		var pulse_dir: Vector2 = warning_direction(enemy)
		if target_hero != null and is_instance_valid(target_hero):
			var toward: Vector2 = (target_hero.position + Vector2(0.0, -95.0)) - from_pos
			if toward.length() > 1.0:
				pulse_dir = toward.normalized()
		on_enemy_fired(enemy, target_hero, {
			"kind": "boss99_orb",
			"direction": pulse_dir,
			"speed": 255.0,
			"damage": maxi(5, int(enemy.atk)),
			"radius": 16.0,
		})
		_host._sfx("fireball_cast")
		return
	if _host.level >= 10 and not bool(_host.boss_rush_mode):
		return
	if enemy.summon_key == "" or enemy.summon_count <= 0:
		return
	# docs/027 §5.6：传送门预亮 0.45s，单位再出现；召唤能力本身的触发计时不变。
	var pending := {"t": 0.0, "lead": 0.45, "entries": []}
	for index in range(enemy.summon_count):
		var offset := Vector2(-130.0 - float(index) * 90.0, 0.0)
		var at: Vector2 = enemy.position + offset
		if _host.vfx != null:
			_host.vfx.play_summon_portal(at, true)
		pending["entries"].append({"spec": {"key": enemy.summon_key}, "at": at})
	_host._sfx("summon")
	pending_summons.append(pending)


func tick_pending_summons(step: float) -> void:
	if pending_summons.is_empty():
		return
	var finished: Array[Dictionary] = []
	for pending in pending_summons:
		pending["t"] = float(pending["t"]) + step
		if float(pending["t"]) >= float(pending["lead"]):
			for entry in pending["entries"]:
				_host._spawn_extra_enemy(entry["spec"], entry["at"])
			finished.append(pending)
	for pending in finished:
		pending_summons.erase(pending)


func _do_heal(enemy) -> void:
	var target: LuckyBattleEnemy = null
	var missing := 0
	if enemy.heal_radius <= 0.0:
		return
	for other in _host.enemies:
		if not is_instance_valid(other) or not other.is_alive:
			continue
		if other.position.distance_to(enemy.position) > enemy.heal_radius:
			continue
		var gap: int = other.max_hp - other.hp
		if gap > missing:
			missing = gap
			target = other
	if target != null:
		target.apply_heal(enemy.heal_amount)
		LuckyBattleFx.burst(_host.field, target.position + Vector2(0.0, -80.0), BattleConfig.COLOR_SUCCESS, 10)
		if _host.vfx != null:
			_host.vfx.play_heal(enemy, target)
		_host._log_event("%s 修复了 %s。" % [enemy.display_name, target.display_name], BattleConfig.COLOR_SUCCESS)


func _do_shield(enemy) -> void:
	for other in _host.enemies:
		if not is_instance_valid(other) or not other.is_alive:
			continue
		if other.position.distance_to(enemy.position) > enemy.shield_radius:
			continue
		other.apply_shield(enemy.shield_reduction, enemy.shield_duration)
		if _host.vfx != null:
			_host.vfx.play_shield_aura(other, "enemy", enemy.shield_duration)
			_host.vfx.play_cue("shield.gain.enemy", other.position + Vector2(0.0, -80.0))
	_host._log_event("%s 给周围单位罩上了护盾。" % enemy.display_name, BattleConfig.COLOR_CYAN)


## Boss 切形态：给玩家看清楚"它变了"；99 号破壳第三幕叠加爆发停顿、低频爆破音与无伤气浪推离。
func on_phase_changed(enemy, phase: Dictionary) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var label := String(phase.get("name", enemy.display_name))
	_host._log_event("%s 进入了新形态。" % label, BattleConfig.COLOR_DANGER)
	_host._show_banner(label, Color(1.0, 0.35, 0.55))
	_host._sfx("phase_shift")
	if _host.vfx != null:
		_host.vfx.play_boss_phase(enemy)
	if String(enemy.enemy_key) == "boss99":
		_host._sfx("charge_release")
		_host._feedback.request_hit_stop(0.09)
		_host.add_trauma(0.82)
		for hero in _host.heroes:
			if hero == null or not is_instance_valid(hero) or not bool(hero.is_alive):
				continue
			if absf(hero.position.x - enemy.position.x) <= 230.0:
				if hero.has_method("apply_shockwave_push"):
					hero.apply_shockwave_push(enemy.position, 360.0)
				if _host.vfx != null:
					_host.vfx.play_cue("jump.land", hero.position, {"z_index": 9, "scale": 0.95})
	else:
		_host.add_trauma(0.55)


## 99 号第一条命倒下（破壳第一幕）：终结定格 + 外壳崩裂声 + 奶油/柔粉碎甲飞溅。
func on_boss_life_lost(enemy, _lives_left: int) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	# 无论主线第 10 关还是梦境连战第 6 战，99A 倒地转阶段瞬间统一清空残留弹幕与地面陷阱，防止复活期间误伤。
	if _host._projectiles != null:
		_host._projectiles.clear_field()
	clear_field()
	_host._log_event("%s 倒下了，核心正在重新启动……" % enemy.display_name, BattleConfig.COLOR_DANGER)
	if _host._hud != null:
		_host._hud.show_banner("99 号倒下了……还没有结束", Color(1.0, 0.35, 0.55))
	_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_KILL)
	_host._sfx("kill_thud")
	_host._sfx("shield_break")
	_host.add_trauma(0.72)
	if _host.vfx != null and _host.vfx.has_method("play_boss99_shell_crack"):
		_host.vfx.play_boss99_shell_crack(enemy)
	if _host.field != null:
		LuckyBattleFx.burst(_host.field, enemy.position + Vector2(0.0, -76.0), Color(1.0, 0.96, 0.90), 18)
		LuckyBattleFx.burst(_host.field, enemy.position + Vector2(0.0, -72.0), Color(1.0, 0.62, 0.74), 12)


## 99 号倒地复活第二幕的两段蓄压节拍（stage 1: 0.58s 核心重启；stage 2: 1.24s 坍缩临界预警）。
func on_boss_revive_beat(enemy, stage: int) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var center: Vector2 = enemy.position + Vector2(0.0, -72.0)
	if stage == 1:
		_host._sfx("charge_start")
		_host.add_trauma(0.16)
		if _host.vfx != null and _host.vfx.has_method("play_boss99_charge"):
			_host.vfx.play_boss99_charge(enemy, "reboot")
		if _host.field != null:
			LuckyBattleFx.shockwave(_host.field, center, Color(0.98, 0.31, 0.51, 0.85), 88.0, 5.0, 0.28)
	elif stage == 2:
		_host.add_trauma(0.26)
		if _host.vfx != null and _host.vfx.has_method("play_boss99_charge"):
			_host.vfx.play_boss99_charge(enemy, "strong")
		if _host.field != null:
			LuckyBattleFx.shockwave(_host.field, center, Color(1.0, 0.68, 0.24, 0.92), 132.0, 6.0, 0.22)
			LuckyBattleFx.shockwave(_host.field, enemy.position + Vector2(0.0, -8.0), Color(0.98, 0.28, 0.46, 0.88), 168.0, 5.0, 0.24)


## 敌方近战/强普攻挥出时的招式专属特效路由（99A 袖风弧/推掌震爆、99B 裂核爪弧/重砸穹顶）。
func on_enemy_attack_vfx_requested(enemy, is_strong: bool, is_second: bool) -> void:
	if enemy == null or not is_instance_valid(enemy) or _host.vfx == null:
		return
	if String(enemy.enemy_key) == "boss99" and _host.vfx.has_method("play_boss99_attack"):
		_host.vfx.play_boss99_attack(enemy, is_strong, is_second)


## 投弹 2.5D 椭圆预警区：暗色描边防浅背景消失 + 半透明红底 + 从中心向外填充的亮粉进度。
func _make_ground_warning_zone(rx: float, ry: float) -> Line2D:
	var pts := PackedVector2Array()
	var rim_pts := PackedVector2Array()
	for idx in range(32):
		var ang := TAU * float(idx) / 32.0
		var pt := Vector2(cos(ang) * rx, sin(ang) * ry)
		pts.append(pt)
		rim_pts.append(pt)
	rim_pts.append(rim_pts[0])
	var outer := Line2D.new()
	outer.points = rim_pts
	outer.width = 3.5
	outer.default_color = Color("#FB4F83", 0.92)
	outer.joint_mode = Line2D.LINE_JOINT_ROUND
	var ink_rim := Line2D.new()
	ink_rim.points = rim_pts
	ink_rim.width = 6.5
	ink_rim.default_color = Color("#0D0C0E", 0.72)
	ink_rim.z_index = -2
	ink_rim.joint_mode = Line2D.LINE_JOINT_ROUND
	outer.add_child(ink_rim)
	var base_fill := Polygon2D.new()
	base_fill.name = "BaseFill"
	base_fill.polygon = pts
	base_fill.color = Color("#CD3C63", 0.28)
	base_fill.z_index = -1
	outer.add_child(base_fill)
	var progress_fill := Polygon2D.new()
	progress_fill.name = "ProgressFill"
	progress_fill.polygon = pts
	progress_fill.color = Color("#FB4F83", 0.34)
	progress_fill.scale = Vector2(0.06, 0.06)
	progress_fill.z_index = -1
	outer.add_child(progress_fill)
	return outer


## 扇形弹幕 0.55s 视觉预兆：只负责画面，弹道仍按敌人原 windup 结算。
func on_telegraph_started(enemy, kind, _target_position, direction: Vector2, duration: float) -> void:
	if enemy == null or not is_instance_valid(enemy) or _host.vfx == null:
		return
	_host.vfx.play_warning(kind, enemy, enemy.position + Vector2(0.0, -70.0), duration,
		{"direction": direction, "radius": 320.0})


## 世界空间警戒区朝向：优先当前目标，否则敌人默认朝左（玩家方向）。
func warning_direction(enemy) -> Vector2:
	var target = enemy.current_target if enemy != null and is_instance_valid(enemy) else null
	if target != null and is_instance_valid(target):
		var toward: Vector2 = target.position - enemy.position
		if toward.length() > 1.0:
			return toward.normalized()
	return Vector2.LEFT


## 单位护盾数值变化（battle_unit_base.shield_changed）：获得 / 吸收 / 破碎三态可视化。
func on_unit_shield_changed(current: int, unit) -> void:
	if unit == null or not is_instance_valid(unit) or _host.vfx == null:
		return
	var unit_id: int = unit.get_instance_id()
	var before := int(_shield_snapshot.get(unit_id, 0))
	_shield_snapshot[unit_id] = current
	if current == 0:
		_shield_snapshot.erase(unit_id)
	if current == before:
		return
	_host.vfx.play_shield_changed(unit, before, current, unit.position + Vector2(0.0, -80.0))
	if current < before:
		# HUD cue 走真实时间；吸收与破碎都给一层屏幕内可读反馈。
		_host.vfx.play_cue("hud.shield", Vector2.ZERO)
	if current == 0 and before > 0:
		_host._sfx("shield_break")


## 敌人减伤盾：吸收命中给波纹反馈（docs/027 §5.7）。
func on_enemy_shield_absorbed(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy) or _host.vfx == null:
		return
	_host.vfx.play_cue("shield.absorb.enemy", enemy.position + Vector2(0.0, -80.0))
	_host.vfx.flash_shield_aura(enemy)


## 敌人减伤盾到期：独立破碎爆发并撤掉光环。
func on_enemy_shield_broken(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy) or _host.vfx == null:
		return
	_host.vfx.play_cue("shield.break.enemy", enemy.position + Vector2(0.0, -80.0))
	_host.vfx.clear_shield_aura(enemy)
	_host._sfx("shield_break")


## Boss 强普攻起手：地面标出锁定的前方 2.5D 半圆危险区，玩家可绕到身后躲避或靠翻滚无敌帧完美闪避。
func on_strong_attack_started(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if _host._hud != null:
		_host._hud.show_banner("强袭！绕后或翻滚", BattleConfig.COLOR_YELLOW)
	_host.feedback(BattleConfig.FX_MEDIUM, enemy.position + Vector2(0.0, -90.0), BattleConfig.COLOR_YELLOW, "combo")
	if _host.vfx != null:
		var facing_dir: Vector2 = Vector2.RIGHT if bool(enemy.get("_attack_facing_right")) else Vector2.LEFT
		var radii: Vector2 = enemy.strong_semicircle_radii() \
			if enemy.has_method("strong_semicircle_radii") \
			else Vector2(maxf(165.0, float(enemy.attack_range) * 1.18), 103.0)
		_host.vfx.play_warning("strong", enemy, enemy.position + Vector2(0.0, -4.0), 0.72,
			{"direction": facing_dir, "radius": radii.x, "radius_y": radii.y, "z_index": 8})
		if String(enemy.enemy_key) == "boss99" and _host.vfx.has_method("play_boss99_charge"):
			_host.vfx.play_boss99_charge(enemy, "strong")
	_host._log_event("%s 准备强普攻。" % enemy.display_name, BattleConfig.COLOR_YELLOW)


## Boss 强普攻结算：完美闪避奖赏 / 绕后挥空 / 命中强反馈。
func on_strong_attack_resolved(enemy, dodged: bool) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if dodged:
		if _host._hud != null:
			_host._hud.show_banner("完美闪避 · 反击强化", BattleConfig.COLOR_SUCCESS)
		var hero = _host.main_hero()
		if _host.vfx != null and hero != null and is_instance_valid(hero):
			_host.vfx.play_perfect_dodge(hero)
		if hero != null and is_instance_valid(hero):
			# 完美闪避瞬时回报：0.18s 子弹时间 + 返还 50% 翻滚冷却 + 2.5s 反击强化（下一击必暴 ×1.5）。
			hero._dash_cooldown = maxf(0.0, float(hero._dash_cooldown) - float(hero.dash_cooldown_total()) * 0.5)
			if hero.has_method("grant_counter_buff"):
				hero.grant_counter_buff(2.5)
			if hero.get("has_dodge_reset_heavy") == true:
				hero._heavy_cooldown = 0.0
				var drh_star: int = hero.star_of("dodge_reset_heavy") if hero.has_method("star_of") else 1
				if drh_star >= 2:
					hero.dodge_heavy_buff_timer = TraitsType.dodge_reset_heavy_buff_duration()
			if hero.get("has_dodge_luck_drop") == true and _host._pickups != null:
				var drop_offset := Vector2(-42.0 if bool(hero.facing_right()) else 42.0, 0.0)
				_host._pickups.spawn_pickup(hero.position + drop_offset, "lucky_die")
		_host._feedback.request_slow_motion(0.18, 0.25)
		_host.add_trauma(0.08)
		_host._sfx("crit_snap")
		_host._log_event("翻滚无敌帧躲过强普攻，获得反击强化。", BattleConfig.COLOR_SUCCESS)
		_host._luck_facade.award_perfect_dodge()
		_host._hero_events.try_guardian_synergy_summon("完美闪避")
		return
	if bool(enemy.get("_last_strong_whiffed")):
		# 米卡位移绕到 Boss 身后或脱离前方半圆：Boss 朝前砸空，不在米卡身上播误导受击火花。
		_host._sfx("swing_heavy")
		_host.add_trauma(0.14)
		_host._log_event("位移绕开强普攻前方半圆。", BattleConfig.COLOR_CYAN)
		return
	var target = _host.main_hero()
	var hit_pos: Vector2 = LuckyBattleFx.contact_point(enemy, target, -72.0) \
		if (target != null and is_instance_valid(target)) \
		else (enemy.position + Vector2(0.0, -50.0))
	_host.feedback(BattleConfig.FX_LARGE, hit_pos, BattleConfig.COLOR_DANGER, "bad")
	if _host.vfx != null and target != null and is_instance_valid(target):
		_host.vfx.play_hit(target, 2, hit_pos, {"variant": "enemy"})


# ── M2.3：99 号专属 5 招决战编排（实现收在 BattleBoss99HazardDirector，此处保留薄委托）──


func trigger_boss99_happiness_boxes(enemy) -> void:
	_boss99_hazards.trigger_happiness_boxes(enemy)


func trigger_boss99_ground_wave(enemy) -> void:
	_boss99_hazards.trigger_ground_wave(enemy)


func trigger_boss99_red_cable_sweep(enemy) -> void:
	_boss99_hazards.trigger_red_cable_sweep(enemy)
