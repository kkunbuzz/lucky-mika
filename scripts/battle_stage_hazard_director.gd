class_name BattleStageHazardDirector
extends RefCounted
## 关卡轻量 2.5D 地面微机制导演：
##   - 第 1 关雨夜街 / 第 7 关江南水乡：雨水滑步水洼（翻滚冲浪减冷却、踩水涟漪、敌人击退增滑）
##   - 第 2 关水晶魔法洞穴：可碎共鸣晶簇（普攻 2 击 / 重击·终结技·火球·蓄力·敌人撞击 1 击碎裂，棱镜破防溅射 + 12 点短盾）
##   - 第 3 关蘑菇花园：弹性孢子伞垫（踩跳/出招/翻滚/引敌触发，挑空周围敌人并打开米卡空连窗口）
##   - 第 4 关小人国：玩具发条弹簧板（踩板或敌人踏上/撞上即高速横飞弹射，引爆多米诺连撞）
##   - 第 5 关发条天空城 / 第 6 关齿轮工厂：间歇蒸汽格栅（预警红环，喷发对米卡 0 伤害轻托，对敌人破盾高挑空）
##   - 第 8 关胡杨林：金色风沙回旋阵（周期吸附聚怪，对米卡 0 伤害）
##   - 第 9 关医院与第 10 关决战保持 100% 纯净零机关。
##
## 默认 enabled = false（保护既有 50+ 套纯数值单测不受路面微物件干扰）；
## 正式关卡与选关全关预览在 MainLevelDirector.start_level() 中开启。
## host 保持弱类型，派生局部量一律显式标类型。

const StagePropType = preload("res://scripts/battle_stage_prop.gd")

## 两个微物件布置在战区主交火视窗内（默认出生 x=900 两侧，至少 1 个落在中带 lane 1），确保每波一开打就能自然交互。
const SCENE_PROP_LAYOUTS := {
	"rain_street": [
		{"kind": StagePropType.KIND_PUDDLE, "x": 710.0, "lane": 1, "phase": 0.0},
		{"kind": StagePropType.KIND_PUDDLE, "x": 1060.0, "lane": 2, "phase": 1.3},
	],
	"jiangnan_water_town": [
		{"kind": StagePropType.KIND_PUDDLE, "x": 700.0, "lane": 1, "phase": 0.4},
		{"kind": StagePropType.KIND_PUDDLE, "x": 1050.0, "lane": 0, "phase": 1.8},
	],
	"crystal_magic_cave": [
		{"kind": StagePropType.KIND_CRYSTAL, "x": 720.0, "lane": 1, "phase": 0.0},
		{"kind": StagePropType.KIND_CRYSTAL, "x": 1070.0, "lane": 2, "phase": 1.1},
	],
	"mushroom_garden": [
		{"kind": StagePropType.KIND_SPORE_PAD, "x": 710.0, "lane": 1, "phase": 0.0},
		{"kind": StagePropType.KIND_SPORE_PAD, "x": 1060.0, "lane": 2, "phase": 0.9},
	],
	"clockwork_sky_city": [
		{"kind": StagePropType.KIND_STEAM_GRATE, "x": 720.0, "lane": 1, "phase": 0.0},
		{"kind": StagePropType.KIND_STEAM_GRATE, "x": 1060.0, "lane": 0, "phase": 1.9},
	],
	"gear_factory": [
		{"kind": StagePropType.KIND_STEAM_GRATE, "x": 710.0, "lane": 1, "phase": 0.5},
		{"kind": StagePropType.KIND_STEAM_GRATE, "x": 1050.0, "lane": 2, "phase": 2.2},
	],
	"lilliput": [
		{"kind": StagePropType.KIND_SPRING_PAD, "x": 710.0, "lane": 1, "phase": 0.0},
		{"kind": StagePropType.KIND_SPRING_PAD, "x": 1060.0, "lane": 2, "phase": 1.0},
	],
	"poplar_forest": [
		{"kind": StagePropType.KIND_SAND_VORTEX, "x": 730.0, "lane": 1, "phase": 0.0},
		{"kind": StagePropType.KIND_SAND_VORTEX, "x": 1060.0, "lane": 0, "phase": 1.5},
	],
}

## 重击、冲刺斩与连段终结技可直接一击打爆共鸣晶簇；轻击 1~2 段走“开裂→碎裂”两拍节奏。
const CRYSTAL_ONE_SHOT_MOVES := {
	"mika_heavy": true,
	"mika_dash_slash": true,
	"mika_attack_3": true,
	"mika_roundhouse_kick": true,
	"mika_cross_punch_b": true,
	"mika_swoop_kick": true,
}

## 每张主题地图首次进波在右上轻提示槽告知玩家地面机关玩法（不覆盖 Boss 横幅与教学便签）。
const SCENE_INTRO_HINTS := {
	"rain_street": {"text": "地面积水 · 翻滚冲浪 / 敌滑更远", "color": Color("#6AE1CC")},
	"jiangnan_water_town": {"text": "地面积水 · 翻滚冲浪 / 敌滑更远", "color": Color("#6AE1CC")},
	"crystal_magic_cave": {"text": "共鸣晶簇 · 击碎/火球/撞碎得盾", "color": Color("#6AE1CC")},
	"mushroom_garden": {"text": "孢子伞垫 · 踩跳或击敌弹起空连", "color": Color("#F691AE")},
	"lilliput": {"text": "发条弹簧板 · 引敌或踩板高速弹飞", "color": Color("#F2A58E")},
	"clockwork_sky_city": {"text": "蒸汽格栅 · 喷发破敌盾 / 轻托米卡", "color": Color("#FFF9EA")},
	"gear_factory": {"text": "蒸汽格栅 · 喷发破敌盾 / 轻托米卡", "color": Color("#FFF9EA")},
	"poplar_forest": {"text": "风沙回旋阵 · 周期卷怪向中心聚拢", "color": Color("#ECCBAF")},
}

var _host = null
var enabled := false
var props: Array[LuckyBattleStageProp] = []
var _hero_dash_boosted_ids: Dictionary = {}
var _enemy_puddle_slid_ids: Dictionary = {}
var _vortex_burst_ids: Dictionary = {}
var _hero_prev_jump_height := 0.0
var _hero_step_ripple_cd := 0.0
var _vortex_fx_timer := 0.0
var _toast_cooldown := 0.0
var _announced_scene := ""


func initialize(host) -> void:
	_host = host


func set_enabled(flag: bool) -> void:
	enabled = flag
	if not enabled:
		_announced_scene = ""
		clear_field()


func clear_field() -> void:
	for prop in props:
		if prop != null and is_instance_valid(prop):
			prop.queue_free()
	props.clear()
	_hero_dash_boosted_ids.clear()
	_enemy_puddle_slid_ids.clear()
	_vortex_burst_ids.clear()
	_hero_prev_jump_height = 0.0
	_hero_step_ripple_cd = 0.0
	_vortex_fx_timer = 0.0
	_toast_cooldown = 0.0


func spawn_for_wave(_wave_index: int) -> void:
	clear_field()
	if not enabled or _host == null or _host.field == null:
		return
	var cur_level: int = int(_host.level)
	# 梦境连战统一挂在 level=10，但前几战仍沿用各自主题视差场景，需要保留对应地面微机制。
	if cur_level >= 9 and not bool(_host.boss_rush_mode):
		_announced_scene = ""
		return
	var cur_scene: String = String(_host.scene_id)
	if not SCENE_PROP_LAYOUTS.has(cur_scene):
		return
	var specs: Array = SCENE_PROP_LAYOUTS[cur_scene]
	var zone_shift: float = float(_host._stage_advance.zone_offset_x()) if _host._stage_advance != null else 0.0
	for idx in range(specs.size()):
		var spec: Dictionary = specs[idx] as Dictionary
		var lane_idx: int = clampi(int(spec.get("lane", 1)), 0, int(_host.lane_count()) - 1)
		var world_y: float = float(_host.lane_y(lane_idx))
		var world_x: float = float(spec.get("x", 720.0)) + zone_shift
		var prop := StagePropType.new()
		prop.name = "StageProp_%s_%d" % [String(spec.get("kind", "prop")), idx]
		prop.configure(
			String(spec.get("kind", StagePropType.KIND_PUDDLE)),
			Vector2(world_x, world_y),
			lane_idx,
			float(spec.get("phase", 0.0))
		)
		_host.field.add_child(prop)
		prop.apply_perspective(float(_host._perspective_scale(world_y)))
		props.append(prop)
	if cur_scene != _announced_scene and SCENE_INTRO_HINTS.has(cur_scene):
		_announced_scene = cur_scene
		var hint: Dictionary = SCENE_INTRO_HINTS[cur_scene] as Dictionary
		_show_toast(String(hint.get("text", "")), hint.get("color", Color("#6AE1CC")) as Color, true)


## 蓄力冲击（R）全屏释放时与场上所有未碎晶簇共鸣引爆，避免“大招打不碎水晶”的割裂感。
func on_hero_charge_fired(hero) -> int:
	if not enabled or props.is_empty() or _host == null:
		return 0
	var shattered_count := 0
	for prop in props:
		if prop == null or not is_instance_valid(prop):
			continue
		if prop.kind != StagePropType.KIND_CRYSTAL or prop.is_broken:
			continue
		prop.hit_cooldown = 0.0
		if _apply_crystal_hit(prop, hero, 2):
			shattered_count += 1
	return shattered_count


func tick(step: float) -> void:
	if not enabled or props.is_empty() or _host == null:
		return
	_hero_step_ripple_cd = maxf(0.0, _hero_step_ripple_cd - step)
	_toast_cooldown = maxf(0.0, _toast_cooldown - step)
	_vortex_fx_timer = maxf(0.0, _vortex_fx_timer - step)

	var hero = _host.main_hero()
	var hero_valid: bool = hero != null and is_instance_valid(hero) and bool(hero.is_alive)
	var hero_jump_h: float = float(hero.jump_height) if hero_valid else 0.0
	var hero_just_landed: bool = hero_valid and _hero_prev_jump_height > 4.0 and hero_jump_h <= 1.0
	if not hero_valid or not bool(hero.is_dashing()):
		_hero_dash_boosted_ids.clear()

	# 敌人滑退停止后清掉其水洼滑步去重标记，允许下一次被击退再次借力。
	for key in _enemy_puddle_slid_ids.keys():
		var tracked_enemy = _enemy_puddle_slid_ids[key]
		if tracked_enemy == null or not is_instance_valid(tracked_enemy) or absf(float(tracked_enemy.knockback_vel.x)) < 18.0:
			_enemy_puddle_slid_ids.erase(key)

	for prop in props:
		if prop == null or not is_instance_valid(prop):
			continue
		prop.tick_prop(step)
		prop.apply_perspective(float(_host._perspective_scale(prop.position.y)))
		var near_hero: bool = hero_valid and _prop_is_interactive(prop) \
			and _ellipse_distance(prop.position, hero.position, 1.65) <= 185.0
		prop.set_proximity_focus(near_hero)
		match prop.kind:
			StagePropType.KIND_PUDDLE:
				_tick_puddle(prop, hero)
			StagePropType.KIND_CRYSTAL:
				_tick_crystal(prop, hero)
			StagePropType.KIND_SPORE_PAD:
				_tick_spore_pad(prop, hero, hero_just_landed)
			StagePropType.KIND_STEAM_GRATE:
				_tick_steam_grate(prop, hero)
			StagePropType.KIND_SPRING_PAD:
				_tick_spring_pad(prop, hero)
			StagePropType.KIND_SAND_VORTEX:
				_tick_sand_vortex(prop, step)

	_hero_prev_jump_height = hero_jump_h


func _prop_is_interactive(prop: LuckyBattleStageProp) -> bool:
	match prop.kind:
		StagePropType.KIND_CRYSTAL:
			return not prop.is_broken
		StagePropType.KIND_SPORE_PAD, StagePropType.KIND_SPRING_PAD:
			return prop.bounce_cooldown <= 0.0
		StagePropType.KIND_PUDDLE:
			return true
	return false


func _show_toast(text: String, color: Color, force: bool = false) -> void:
	if _host == null or text == "":
		return
	if not force and _toast_cooldown > 0.0:
		return
	_toast_cooldown = 1.6
	if _host.has_method("_show_pickup_toast"):
		_host._show_pickup_toast(text, color)
	elif _host._hud != null and _host._hud.has_method("show_pickup_toast"):
		_host._hud.show_pickup_toast(text, color)


func _spawn_callout(world_pos: Vector2, text: String, color: Color) -> void:
	if _host == null or _host.field == null:
		return
	LuckyBattleFx.callout(_host.field, world_pos, text, color)


func _tick_puddle(prop: LuckyBattleStageProp, hero) -> void:
	var foot := prop.footprint_rect()
	var prop_id: int = prop.get_instance_id()
	if hero != null and is_instance_valid(hero) and bool(hero.is_alive):
		if bool(hero.is_dashing()):
			if not _hero_dash_boosted_ids.has(prop_id) and foot.grow(14.0).has_point(hero.position):
				_hero_dash_boosted_ids[prop_id] = true
				# 水面冲浪借力：翻滚滑行延长约 36%，并返还 0.32s 翻滚冷却，附水花冲击波与短浮字。
				hero._dash_time = float(hero._dash_time) + 0.065
				hero._dash_cooldown = maxf(0.0, float(hero._dash_cooldown) - 0.32)
				prop.trigger_ripple()
				if _host.field != null:
					var dir_x: float = 1.0 if bool(hero.facing_right()) else -1.0
					LuckyBattleFx.shockwave(_host.field, prop.position + Vector2(0.0, -4.0),
						Color("#6AE1CC"), 96.0, 3.5, 0.24, "puddle_dash")
					LuckyBattleFx.burst(_host.field, hero.position + Vector2(0.0, -10.0),
						Color("#9DD8C9"), 10, Vector2(-dir_x, -0.6))
				_spawn_callout(prop.position + Vector2(0.0, -48.0), "水洼滑步 · 冷却-0.3s", Color("#6AE1CC"))
				_show_toast("水洼滑步 · 翻滚增距减冷却", Color("#6AE1CC"))
				_host._sfx("dash")
		elif _hero_step_ripple_cd <= 0.0 and float(hero.jump_height) <= 1.0 and foot.has_point(hero.position):
			# 跑过积水时激起细小涟漪与水珠，让玩家一眼感受到地面积水可交互。
			var moving: bool = (hero.get("move_input") is Vector2) and (hero.get("move_input") as Vector2).length() > 0.1
			if moving:
				_hero_step_ripple_cd = 0.42
				prop.trigger_ripple()
				if _host.field != null:
					LuckyBattleFx.burst(_host.field, hero.position + Vector2(0.0, -6.0),
						Color("#9DD8C9"), 4, Vector2(0.0, -0.8))

	for enemy in _host.enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		var kb_x: float = float(enemy.knockback_vel.x)
		if absf(kb_x) < 36.0:
			continue
		var pair_key := "%d_%d" % [prop_id, enemy.get_instance_id()]
		if _enemy_puddle_slid_ids.has(pair_key):
			continue
		if foot.grow(12.0).has_point(enemy.position):
			_enemy_puddle_slid_ids[pair_key] = enemy
			var max_slide: float = float(enemy.KNOCKBACK_MAX) * 1.35
			enemy.knockback_vel = Vector2(clampf(kb_x * 1.45, -max_slide, max_slide), float(enemy.knockback_vel.y))
			prop.trigger_ripple()
			if _host.field != null:
				LuckyBattleFx.burst(_host.field, enemy.position + Vector2(0.0, -10.0),
					Color("#6AE1CC"), 8, Vector2(signf(kb_x), -0.5))
			_spawn_callout(prop.position + Vector2(0.0, -44.0), "水滑加速！", Color("#9DD8C9"))


func _crystal_melee_hit_power(hero) -> int:
	var move = hero.get("_attack_move")
	if move != null:
		var move_id: String = String(move.get("id"))
		if CRYSTAL_ONE_SHOT_MOVES.has(move_id):
			return 2
	return 1


func _tick_crystal(prop: LuckyBattleStageProp, hero) -> void:
	if prop.is_broken or prop.hit_cooldown > 0.0:
		return
	var hit_power := 0
	var c_body := prop.body_rect()
	var c_foot := prop.footprint_rect()

	# 1. 米卡近战挥击 / 重击 / 冲刺斩打中晶簇（沿用真实 attack_rect，并给贴身挥击兜底防索敌抢转身）
	if hero != null and is_instance_valid(hero) and bool(hero.is_alive):
		if String(hero.attack_state) == "active":
			var depth_tol: float = 46.0
			if hero.has_method("attack_depth"):
				depth_tol = maxf(46.0, float(hero.attack_depth()))
			if absf(float(hero.position.y) - prop.position.y) <= depth_tol:
				var hit_by_melee := false
				if hero.has_method("attack_rect"):
					var atk_rect: Rect2 = hero.attack_rect()
					if atk_rect.grow(18.0).intersects(c_body):
						hit_by_melee = true
				if not hit_by_melee:
					var close_rect := c_body.grow(52.0)
					if close_rect.has_point(Vector2(float(hero.position.x), prop.position.y)):
						hit_by_melee = true
				if hit_by_melee:
					hit_power = _crystal_melee_hit_power(hero)

	# 2. 米卡火球弹道命中同带晶簇（补齐胸口发射高度 -88~-95px，1 发直接引爆）
	if hit_power == 0:
		for proj in _host.projectiles:
			if proj == null or not is_instance_valid(proj) or bool(proj.hostile):
				continue
			var dx: float = absf(float(proj.position.x) - prop.position.x)
			var chest_match: bool = absf(float(proj.position.y) - (prop.position.y - 90.0)) <= 26.0
			var ground_match: bool = absf(float(proj.position.y) - prop.position.y) <= 26.0
			if dx <= 58.0 and (chest_match or ground_match):
				hit_power = 2
				break

	# 3. 敌人被击退撞上晶簇：直接撞碎（2 击满额）！
	if hit_power == 0:
		for enemy in _host.enemies:
			if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
				continue
			if absf(float(enemy.knockback_vel.x)) >= 42.0 and c_foot.grow(18.0).has_point(enemy.position):
				hit_power = 2
				break

	if hit_power <= 0:
		return
	_apply_crystal_hit(prop, hero, hit_power)


func _apply_crystal_hit(prop: LuckyBattleStageProp, hero, hit_power: int) -> bool:
	var shattered := prop.register_crystal_hit(hit_power)
	if not shattered:
		# 第 1 击开裂也要给足视听手感，让玩家立刻知道再打一下就爆。
		if _host.field != null:
			LuckyBattleFx.burst(_host.field, prop.position + Vector2(0.0, -28.0),
				Color("#6AE1CC"), 10, Vector2(0.0, -0.7))
		_host.add_trauma(0.09)
		_host._sfx("crit_snap")
		_spawn_callout(prop.position + Vector2(0.0, -64.0), "晶簇开裂！", Color("#F691AE"))
		return false

	# 碎裂迸发：对周围 190px 敌人造成棱镜破防溅射伤害 + 硬直击退，并为米卡赋予 12 点折射短盾。
	var blast_pos := prop.position + Vector2(0.0, -24.0)
	_host.feedback(BattleConfig.FX_MEDIUM, blast_pos, BattleConfig.COLOR_CYAN, "shield_break")
	if _host.field != null:
		LuckyBattleFx.shockwave(_host.field, prop.position + Vector2(0.0, -10.0),
			Color("#6AE1CC"), 190.0, 5.5, 0.30, "crystal_shatter")
		LuckyBattleFx.burst(_host.field, blast_pos, Color("#FFF9EA"), 14, Vector2(0.0, -0.6))
	if _host._feedback != null:
		_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_LIGHT)
	_host.add_trauma(0.22)
	var hero_valid: bool = hero != null and is_instance_valid(hero) and bool(hero.is_alive)
	var splash_dmg := 16
	if hero_valid:
		hero.grant_shield(12, 28, 7.0, "stage_crystal")
		splash_dmg = maxi(16, roundi(float(hero.atk_melee) * 1.25))
	var hit_enemies := 0
	for enemy in _host.enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		if _ellipse_distance(prop.position, enemy.position, 1.65) <= 190.0:
			enemy.take_damage(splash_dmg, hero, {"hitstun": 0.48, "knockback": 165.0, "guard_break": true})
			hit_enemies += 1
	if hit_enemies > 0 and _host.has_method("_add_combo"):
		_host._add_combo(1)
	_spawn_callout(prop.position + Vector2(0.0, -68.0), "棱镜碎裂 · 护盾+12", Color("#6AE1CC"))
	_show_toast("共鸣晶簇 · 护盾 +12 / 棱镜破防", Color("#6AE1CC"))
	return true


func _has_enemy_within(center: Vector2, radius: float, y_squash: float = 1.65) -> bool:
	for enemy in _host.enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		if _ellipse_distance(center, enemy.position, y_squash) <= radius:
			return true
	return false


func _tick_spore_pad(prop: LuckyBattleStageProp, hero, hero_just_landed: bool) -> void:
	if prop.bounce_cooldown > 0.0:
		return
	var foot := prop.footprint_rect()
	var triggered := false
	var hero_trampoline := false
	var hero_valid: bool = hero != null and is_instance_valid(hero) and bool(hero.is_alive)

	if hero_valid:
		var on_pad: bool = foot.grow(10.0).has_point(hero.position)
		if on_pad and (String(hero.attack_state) == "active" or bool(hero.is_dashing())):
			triggered = true
		elif on_pad and hero_just_landed:
			# 从空中跳落到蘑菇伞垫直接弹起，无论周围有没有怪都立刻有弹性反馈。
			triggered = true
			hero_trampoline = true
		elif foot.has_point(hero.position) and _has_enemy_within(prop.position, 155.0):
			# 带怪跑过伞垫自动引爆孢子气浪挑空敌人，无需刻意卡出招帧。
			triggered = true

	if not triggered:
		for enemy in _host.enemies:
			if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
				continue
			if (absf(float(enemy.knockback_vel.x)) >= 36.0 or float(enemy.hitstun) > 0.0) \
					and foot.grow(10.0).has_point(enemy.position):
				triggered = true
				break

	if not triggered:
		return
	prop.trigger_bounce()
	_host._sfx("jump")
	_host.add_trauma(0.14)
	if _host.field != null:
		LuckyBattleFx.shockwave(_host.field, prop.position + Vector2(0.0, -6.0),
			Color("#F691AE"), 150.0, 4.5, 0.26, "spore_bounce")
		LuckyBattleFx.burst(_host.field, prop.position + Vector2(0.0, -14.0),
			Color("#FCEAE1"), 12, Vector2(0.0, -1.0))

	var launched_any := false
	for enemy in _host.enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		if _ellipse_distance(prop.position, enemy.position, 1.65) <= 155.0:
			enemy.take_damage(8, hero, {"hitstun": 0.42, "launch": 520.0})
			launched_any = true
	if hero_valid:
		if launched_any:
			# 打开米卡 1.45s 空连追击窗口，按 J 即可自动跃起接 A5 空中三连！
			hero._launch_air_followup_timer = maxf(float(hero._launch_air_followup_timer), 1.45)
			_spawn_callout(prop.position + Vector2(0.0, -60.0), "孢子挑空！按J空连", Color("#F691AE"))
			_show_toast("孢子伞垫 · 挑空敌人接空连", Color("#F691AE"))
		elif hero_trampoline and String(hero.attack_state) == "" and not bool(hero._charge_holding):
			hero._jump_velocity = maxf(float(hero._jump_velocity), 560.0)
			if hero.actor != null:
				hero.actor.play_jump()
			_spawn_callout(prop.position + Vector2(0.0, -56.0), "弹性起跳！", Color("#F691AE"))
		else:
			_spawn_callout(prop.position + Vector2(0.0, -56.0), "孢子弹跳！", Color("#F691AE"))


func _tick_steam_grate(prop: LuckyBattleStageProp, hero) -> void:
	if prop.steam_state != StagePropType.STEAM_ERUPT or prop.steam_erupt_dispatched:
		return
	prop.steam_erupt_dispatched = true
	_host._sfx("swing_heavy")
	_host.add_trauma(0.16)
	if _host.field != null:
		LuckyBattleFx.shockwave(_host.field, prop.position + Vector2(0.0, -4.0),
			Color("#FFF9EA"), 125.0, 4.5, 0.28, "steam_erupt")
		LuckyBattleFx.burst(_host.field, prop.position + Vector2(0.0, -18.0),
			Color("#9DD8C9"), 14, Vector2(0.0, -1.0))

	var foot := prop.footprint_rect()
	var hero_valid: bool = hero != null and is_instance_valid(hero) and bool(hero.is_alive)
	var lifted_hero := false
	# 对米卡绝对 0 伤害、不清连击：仅在无蓄力/非翻滚贴地站立时给予轻柔热气托举小跳。
	if hero_valid:
		if foot.grow(10.0).has_point(hero.position) and not bool(hero.is_invulnerable) \
				and not bool(hero._charge_holding) and float(hero.jump_height) <= 1.0:
			hero._jump_velocity = maxf(float(hero._jump_velocity), 380.0)
			if hero.actor != null:
				hero.actor.play_jump()
			lifted_hero = true

	# 对格栅上的敌人造成 22 蒸汽伤害 + 高挑空 + 直接冲破守卫 41 号正面盾 / 减伤护盾。
	var blasted_enemies := 0
	for enemy in _host.enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		if _ellipse_distance(prop.position, enemy.position, 1.70) <= 125.0:
			enemy.take_damage(22, hero, {"hitstun": 0.52, "launch": 540.0, "guard_break": true})
			blasted_enemies += 1

	if blasted_enemies > 0:
		_host._sfx("shield_break")
		if hero_valid:
			hero._launch_air_followup_timer = maxf(float(hero._launch_air_followup_timer), 1.15)
		_spawn_callout(prop.position + Vector2(0.0, -64.0), "蒸汽破盾挑空！", Color("#FFF9EA"))
		_show_toast("蒸汽格栅 · 敌人破盾挑空", Color("#FFF9EA"))
	elif lifted_hero:
		_host._sfx("jump")
		_spawn_callout(prop.position + Vector2(0.0, -56.0), "热气托举！", Color("#9DD8C9"))


## 第 4 关小人国玩具发条弹簧板：踩板出招、带怪踏板或敌人走上/撞上板均高速横飞弹射，极易触发多米诺连撞！
func _tick_spring_pad(prop: LuckyBattleStageProp, hero) -> void:
	if prop.bounce_cooldown > 0.0:
		return
	var foot := prop.footprint_rect()
	var triggered := false
	var launch_dir := 1.0
	var hero_valid: bool = hero != null and is_instance_valid(hero) and bool(hero.is_alive)
	if hero_valid:
		launch_dir = 1.0 if bool(hero.facing_right()) else -1.0
		var on_pad: bool = foot.grow(10.0).has_point(hero.position)
		if on_pad and (String(hero.attack_state) == "active" or bool(hero.is_dashing())):
			triggered = true
		elif foot.has_point(hero.position) and _has_enemy_within(prop.position, 155.0):
			triggered = true
	if not triggered:
		for enemy in _host.enemies:
			if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
				continue
			if foot.grow(10.0).has_point(enemy.position):
				triggered = true
				var kb_x: float = float(enemy.knockback_vel.x)
				if absf(kb_x) >= 30.0:
					launch_dir = signf(kb_x)
				elif hero_valid:
					launch_dir = 1.0 if float(enemy.position.x) >= float(hero.position.x) else -1.0
				break
	if not triggered:
		return
	prop.trigger_bounce()
	_host._sfx("hit_heavy")
	_host.add_trauma(0.16)
	if _host.field != null:
		LuckyBattleFx.shockwave(_host.field, prop.position + Vector2(0.0, -4.0),
			Color("#F2A58E"), 148.0, 4.5, 0.26, "spring_launch")
		LuckyBattleFx.burst(_host.field, prop.position + Vector2(0.0, -12.0),
			Color("#6AE1CC"), 12, Vector2(launch_dir, -0.35))
	var launched_count := 0
	for enemy in _host.enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		if _ellipse_distance(prop.position, enemy.position, 1.65) <= 155.0:
			enemy.take_damage(10, hero, {"hitstun": 0.48})
			enemy.knockback_vel = Vector2(launch_dir * 440.0, 0.0)
			launched_count += 1
	if launched_count > 0:
		_spawn_callout(prop.position + Vector2(0.0, -60.0), "发条弹射！", Color("#F2A58E"))
		_show_toast("发条弹簧板 · 敌方高速弹飞连撞", Color("#F2A58E"))
	else:
		_spawn_callout(prop.position + Vector2(0.0, -54.0), "弹簧蓄势！", Color("#6AE1CC"))


## 第 8 关胡杨林金色风沙回旋阵：周期性将 250px 内的敌人向中心强力吸附聚怪（对米卡 0 伤害）。
func _tick_sand_vortex(prop: LuckyBattleStageProp, step: float) -> void:
	var prop_id: int = prop.get_instance_id()
	if not prop.vortex_active:
		_vortex_burst_ids.erase(prop_id)
		return
	var pulled_any := false
	for enemy in _host.enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		if String(enemy.tier) == "boss":
			continue
		var dist := _ellipse_distance(prop.position, enemy.position, 1.5)
		if dist <= 250.0 and dist > 20.0:
			var pull_vec: Vector2 = (prop.position - enemy.position).normalized()
			enemy.position.x += pull_vec.x * 235.0 * step
			enemy.position.y = move_toward(enemy.position.y, prop.position.y, 115.0 * step)
			pulled_any = true
	if _vortex_fx_timer <= 0.0 and _host.field != null:
		_vortex_fx_timer = 0.28
		LuckyBattleFx.burst(_host.field, prop.position + Vector2(0.0, -10.0),
			Color("#ECCBAF"), 6, Vector2(0.0, -0.8))
	if pulled_any and not _vortex_burst_ids.has(prop_id):
		_vortex_burst_ids[prop_id] = true
		_host._sfx("dash")
		_host.add_trauma(0.08)
		if _host.field != null:
			LuckyBattleFx.shockwave(_host.field, prop.position + Vector2(0.0, -4.0),
				Color("#F2A58E"), 175.0, 4.0, 0.30, "sand_vortex_pull")
		_spawn_callout(prop.position + Vector2(0.0, -60.0), "风沙聚怪！", Color("#ECCBAF"))
		_show_toast("风沙回旋阵 · 敌人卷向中心", Color("#ECCBAF"))


static func _ellipse_distance(center: Vector2, point: Vector2, y_squash: float = 1.65) -> float:
	var dx := point.x - center.x
	var dy := (point.y - center.y) * y_squash
	return sqrt(dx * dx + dy * dy)
