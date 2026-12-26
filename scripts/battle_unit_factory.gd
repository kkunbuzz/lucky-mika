class_name BattleUnitFactory
extends RefCounted
## 战斗单位实例化与信号接线：米卡、波次敌人、词条召唤物，以及召唤光环（猫猫周期护盾）。
#
# 不持有节点：field / heroes / enemies 都属于战斗控制器 host，本类只簿记
# 猫盾刷新计时。host 不做强类型，避免类引用环；host 调用的返回值是 Variant，
# 派生局部量一律显式标类型，不用 := 推断。

const AllyType = preload("res://scripts/battle_ally.gd")
const EnemyType = preload("res://scripts/battle_enemy.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")

var _host = null
## 猫盾（词条“召唤猫猫”）周期性护盾的剩余刷新计时。
var cat_shield_timer: float = 0.0


func initialize(host) -> void:
	_host = host


## 重开一场：猫盾计时归零（场上节点由 host 的 clear_field 释放）。
func reset_run() -> void:
	cat_shield_timer = 0.0


## 米卡：每关开始固定出现在战场中段、起始带上；波次之间不重置（restart 才重建）。
func spawn_hero() -> void:
	var hero := AllyType.new()
	hero.name = "Hero_mika"
	_host.field.add_child(hero)
	hero.setup(BattleConfig.HERO_SPEC)
	hero.position = Vector2(BattleConfig.HERO_START_X, _host.lane_y(BattleConfig.HERO_START_LANE))
	hero.home_x = BattleConfig.HERO_START_X
	# 手动普攻要遍历 enemies 做矩形判定，所以把战场引用交给它。
	hero.battle = _host
	hero.died.connect(_host._on_hero_died)
	hero.healed.connect(_host._on_hero_healed)
	hero.dashed.connect(_host._on_hero_dashed)
	hero.stance_changed.connect(_host._on_hero_stance_changed)
	hero.landed.connect(_host._on_hero_landed)
	hero.knocked_down.connect(_host._on_hero_knocked_down)
	hero.got_up.connect(_host._on_hero_got_up)
	# 信号只带 (目标, 伤害)，出招者用 bind 挂在末尾。
	hero.hit_landed.connect(_host._on_hero_hit_landed.bind(hero))
	hero.critical_hit.connect(_host._on_hero_critical_hit)
	hero.charge_fired.connect(_host._on_hero_charge_fired)
	hero.attack_started.connect(_host._on_hero_attack_started)
	hero.attack_sub_hit_started.connect(_host._on_hero_attack_sub_hit_started)
	hero.follow_started.connect(_host._on_hero_follow_started)
	hero.graze_dodged.connect(_host._on_hero_graze_dodged)
	hero.counter_strike_landed.connect(_host._on_hero_counter_strike_landed)
	hero.air_dive_landed.connect(_host._on_hero_air_dive_landed)
	hero.stance_surge_landed.connect(_host._on_hero_stance_surge_landed)
	hero.lucky_six_triggered.connect(_host._on_hero_lucky_six_triggered)
	hero.shield_changed.connect(_host._on_unit_shield_changed.bind(hero))
	_host.heroes.append(hero)
	if _host.has_method("apply_actor_outline_for_unit"):
		_host.apply_actor_outline_for_unit(hero)
	if _host._hud != null:
		_host._hud.set_stance(hero.combat_stance)


## 波次表到期的怪一次性刷完。
func spawn_due() -> void:
	while true:
		var spec: Dictionary = _host._waves.next_due()
		if spec.is_empty():
			break
		spawn_enemy(spec)


func spawn_enemy(spec: Dictionary) -> LuckyBattleEnemy:
	# 数值与名字全部来自总表，这里只补编排信息（时间 / 带 / 站位）。
	var spawn_spec := _prepare_spawn_spec(spec)
	_apply_mode_stat_scaling(spawn_spec)
	# 编排给的连续 y 统一吸附到 3 条离散带；同带新怪沿 x 排队，不叠在一个点。
	var spawn_lane_y: float = _host.snap_to_lane_y(float(spawn_spec.get("lane", 0.0)))
	spawn_spec["lane"] = spawn_lane_y
	var spawn_side: float = float(spawn_spec.get("side", 1.0))
	var spawn_pos := Vector2(
		_host._spawn_director.next_spawn_x(_host.lane_index_of_y(spawn_lane_y), spawn_side),
		spawn_lane_y)
	var enemy := _make_enemy(
		spawn_spec, spawn_pos, "Enemy_%d_%d" % [_host.wave_index, _host.wave_spawn_index])
	_host._log_event("%s 入场。" % enemy.display_name, BattleConfig.COLOR_DANGER)
	return enemy


## 召唤出来的小兵（不占波次名额，但要算进“清场”）。
func spawn_extra_enemy(spec: Dictionary, at_position: Vector2) -> LuckyBattleEnemy:
	var spawn_spec := _prepare_spawn_spec(spec)
	_apply_mode_stat_scaling(spawn_spec)
	at_position.y = _host.snap_to_lane_y(at_position.y)
	var enemy := _make_enemy(spawn_spec, at_position, "Enemy_extra_%d" % _host.enemies.size())
	_host._log_event("%s 被放出来了。" % enemy.display_name, BattleConfig.COLOR_DANGER)
	return enemy


## 困难模式的敌方全数值缩放（含 Boss 转阶段倍率透传）。
func _apply_mode_stat_scaling(spawn_spec: Dictionary) -> void:
	if _host.difficulty == "hard":
		if String(spawn_spec.get("key", "")) == "boss99":
			spawn_spec["hp"] = int(round(float(spawn_spec.get("hp", 1252)) * 1.4))
			spawn_spec["hard_hp_scale"] = 1.4
		elif not bool(spawn_spec.get("hit_count_mode", false)):
			spawn_spec["hp"] = int(float(spawn_spec.get("hp", 20)) * 1.6)
		spawn_spec["atk"] = maxi(1, roundi(float(spawn_spec.get("atk", 3)) * 1.35))
		# 记录困难攻击倍率供 _apply_phase() 覆盖阶段表时乘算，避免覆盖后掉回普通难度攻击力。
		spawn_spec["hard_atk_scale"] = 1.35


## 总表数值 → 关卡缩放 → 镜头视觉缩放，两条刷怪入口共用。
func _prepare_spawn_spec(spec: Dictionary) -> Dictionary:
	var spawn_spec: Dictionary = RosterType.apply_minion_level_scale(
		RosterType.resolve(spec), _host.level, String(_host.difficulty))
	return with_combat_visual_scale(spawn_spec)


## 小兵立绘比例高于米卡；Boss 再高一档。保留资源里更大的自定义倍率。
func with_combat_visual_scale(spec: Dictionary) -> Dictionary:
	var tuned: Dictionary = spec.duplicate(true)
	# 99 号是小男孩体型：总表显式 0.5（320 格 ×0.5 = 与米卡同高 160px），不套 Boss 放大兜底。
	if String(tuned.get("key", "")) == "boss99":
		return tuned
	var tier: String = String(tuned.get("tier", "minion"))
	var minimum: float = BattleConfig.MINION_VISUAL_SCALE if tier == "minion" else BattleConfig.BOSS_VISUAL_SCALE
	tuned["scale"] = maxf(float(tuned.get("scale", 1.0)), minimum)
	return tuned


## 实例化并接线一个敌人：出生带即默认守带，全部信号统一在这里接。
func _make_enemy(spawn_spec: Dictionary, spawn_pos: Vector2, node_name: String) -> LuckyBattleEnemy:
	var enemy := EnemyType.new()
	enemy.name = node_name
	enemy.position = spawn_pos
	# 出生带就是它的默认守带：敌人沿路推进时守住自己的带，不再全军吸到米卡带上。
	enemy.home_lane_index = _host.lane_index_of_y(spawn_pos.y)
	_host.field.add_child(enemy)
	enemy.setup(spawn_spec)
	enemy.battle = _host
	_host._enemy_space.assign_flank(enemy)
	enemy.died.connect(_host._on_enemy_died)
	enemy.fired.connect(_host._on_enemy_fired)
	enemy.ability_used.connect(_host._on_ability_used)
	enemy.phase_changed.connect(_host._on_phase_changed)
	enemy.life_lost.connect(_host._on_boss_life_lost)
	enemy.landed.connect(_host._on_enemy_landed)
	enemy.strong_attack_started.connect(_host._on_strong_attack_started)
	enemy.strong_attack_resolved.connect(_host._on_strong_attack_resolved)
	enemy.telegraph_started.connect(_host._on_telegraph_started)
	enemy.shield_absorbed.connect(_host._on_enemy_shield_absorbed)
	enemy.shield_broken.connect(_host._on_enemy_shield_broken)
	enemy.attack_vfx_requested.connect(_host._on_enemy_attack_vfx_requested)
	enemy.revive_beat.connect(_host._on_boss_revive_beat)
	_host.enemies.append(enemy)
	if _host.has_method("apply_actor_outline_for_unit"):
		_host.apply_actor_outline_for_unit(enemy)
	if _host.has_method("record_enemy_encountered"):
		_host.record_enemy_encountered(String(enemy.enemy_key))
	return enemy


## 召唤临时助战（词条“召唤鲨鲨”）。
func summon(key: String) -> LuckyBattleAlly:
	var spec: Dictionary = BattleConfig.SUMMON_SPECS.get(key, BattleConfig.SUMMON_SPECS["shark"]).duplicate(true)
	var main_hero = _host.main_hero()
	if main_hero != null and is_instance_valid(main_hero):
		var dmg_scale: float = float(main_hero.get("pet_damage_scale")) if main_hero.get("pet_damage_scale") != null else 1.0
		var spd_scale: float = float(main_hero.get("pet_speed_scale")) if main_hero.get("pet_speed_scale") != null else 1.0
		if dmg_scale > 1.0:
			spec["atk"] = maxi(1, roundi(float(spec.get("atk", 6)) * dmg_scale))
		if spd_scale > 1.0:
			spec["speed"] = float(spec.get("speed", 160.0)) * spd_scale
	var ally := AllyType.new()
	ally.name = "Summon_%s" % key
	_host.field.add_child(ally)
	ally.setup(spec)
	_host._enemy_space.clamp_unit_to_road(ally)
	ally.battle = _host
	ally.died.connect(_host._on_hero_died)
	ally.healed.connect(_host._on_hero_healed)
	ally.hit_landed.connect(_host._on_hero_hit_landed.bind(ally))
	ally.critical_hit.connect(_host._on_hero_critical_hit)
	ally.attack_started.connect(_host._on_hero_attack_started)
	if _host.has_method("apply_actor_outline_for_unit"):
		_host.apply_actor_outline_for_unit(ally)
	ally.attack_sub_hit_started.connect(_host._on_hero_attack_sub_hit_started)
	ally.follow_started.connect(_host._on_hero_follow_started)
	ally.knocked_down.connect(_host._on_hero_knocked_down)
	ally.got_up.connect(_host._on_hero_got_up)
	_host.heroes.append(ally)
	# 入队后再分配槽位（_active_summons 从 heroes 里取），出生即落位，避免长跑穿帮。
	_host._enemy_space.assign_summon_slots()
	if ally.follow_slot >= 0:
		ally.position = ally.slot_target
	_host._enemy_space.clamp_unit_to_road(ally)
	if key == "cat":
		cat_shield_timer = _summon_refresh_interval()
	if _host.get("summoned_allies_this_run") is Array:
		var summoned_list: Array = _host.summoned_allies_this_run
		if not summoned_list.has(key):
			summoned_list.append(key)
	_host._sfx("summon")
	_host._log_event("%s 被召唤出来了。" % ally.display_name, BattleConfig.COLOR_SUCCESS)
	return ally


func has_active_summon(key: String) -> bool:
	for hero in _host.heroes:
		if is_instance_valid(hero) and hero.is_alive and hero.hero_key == key:
			return true
	return false


func _summon_refresh_interval() -> float:
	return 8.0 * (0.80 if has_active_summon("dog") else 1.0)


## 猫猫每 8 秒（狗在场时 6.4 秒）给米卡补一层 20 点、持续 6 秒的护盾。
func tick_summon_auras(step: float) -> void:
	if not has_active_summon("cat"):
		cat_shield_timer = 0.0
		return
	cat_shield_timer -= step
	if cat_shield_timer > 0.0:
		return
	var hero = _host.main_hero()
	if hero != null and hero.is_alive:
		hero.grant_shield(20, 20, 6.0, "summon_cat")
	cat_shield_timer = _summon_refresh_interval()
