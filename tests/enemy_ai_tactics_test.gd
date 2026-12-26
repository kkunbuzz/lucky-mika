extends SceneTree

const BattleType = preload("res://scripts/realtime_battle.gd")
const EnemyType = preload("res://scripts/battle_enemy.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const TacticsType = preload("res://scripts/battle_enemy_tactics.gd")

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_archetype_profiles()
	_test_footwork_and_step_in()
	_test_commit_lane_boost()
	_test_circle_drift_no_moonwalk()
	_test_ranged_align_corner_escape_and_artillery_lead()
	_test_boss_ability_gating_and_pressure()
	_test_boss99_distance_patterns()
	_test_final_tier_boost_and_boss_hp()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _make_battle(level: int = 1) -> Control:
	var battle := BattleType.new()
	battle.size = Vector2(1280, 720)
	root.add_child(battle)
	battle.set_process(false)
	battle.set_level(level)
	battle.restart()
	_clear_enemies(battle)
	return battle


func _clear_enemies(battle: Control) -> void:
	for enemy in battle.enemies.duplicate():
		if is_instance_valid(enemy):
			enemy.queue_free()
	battle.enemies.clear()
	battle._enemy_space.clear_field()


func _spawn_enemy(battle: Control, key: String, pos: Vector2) -> Node2D:
	var spec := RosterType.unit(key)
	spec["key"] = key
	var enemy := EnemyType.new()
	battle.field.add_child(enemy)
	enemy.battle = battle
	enemy.setup(spec)
	enemy.position = pos
	enemy.home_lane_index = battle.lane_index_of_y(pos.y)
	enemy.set_bounds(40.0, 2400.0)
	battle.enemies.append(enemy)
	return enemy


func _test_archetype_profiles() -> void:
	var scout := TacticsType.profile_for("enemy_scout", "melee", "minion")
	var worker := TacticsType.profile_for("enemy_worker", "melee", "minion")
	var guard := TacticsType.profile_for("enemy_guard", "melee", "minion")
	_check(float(scout["windup"]) < float(worker["windup"]), "间谍机前摇比巡逻机更快")
	_check(float(guard["windup"]) > float(worker["windup"]), "守卫前摇比巡逻机更重")
	_check(float(guard["post_retreat_time"]) == 0.0, "守卫打完不后撤，坚守正面")
	_check(float(worker["post_retreat_time"]) > 0.0, "巡逻机打完有呼吸后撤步")
	_check(bool(scout["post_retreat_lane_shift"]), "间谍机后撤带换带斜滑")
	for _i in range(20):
		var cd := TacticsType.jittered_cooldown(2.0, worker)
		_check(cd >= 1.70 and cd <= 2.35, "攻击冷却抖动落在合理区间")


func _test_footwork_and_step_in() -> void:
	var battle := _make_battle(1)
	var hero: Node2D = battle.main_hero()
	hero.position = Vector2(700.0, battle.lane_y(1))

	# 1. 巡逻机：普攻末段前踏步 + 打完后撤步 + 受击取消步法
	var worker := _spawn_enemy(battle, "enemy_worker", Vector2(820.0, battle.lane_y(1)))
	worker.current_target = hero
	worker._cooldown_left = 0.0
	var start_x: float = worker.position.x
	worker._start_attack(hero, false)
	_check(worker._ai_director._step_in_left > 0.0, "近战普攻起手配置前踏步距离")
	for _i in range(18):
		worker.tick(0.02)
	_check(worker._attack_phase <= 0.0, "巡逻机普攻完成结算")
	_check(worker._ai_director._footwork_timer > 0.0, "巡逻机打完进入战术呼吸步")
	var after_attack_x: float = worker.position.x
	for _i in range(12):
		worker.tick(0.02)
	_check(worker.position.x > after_attack_x + 4.0, "巡逻机冷却呼吸步确实向后拉开")
	worker.take_damage(4, hero, {"hitstun": 0.2, "knockback": 60.0})
	_check(worker._ai_director._footwork_timer == 0.0, "受击立刻取消战术呼吸步")

	# 2. 守卫 41 号：打完不后撤
	var guard := _spawn_enemy(battle, "enemy_guard", Vector2(835.0, battle.lane_y(1)))
	guard.current_target = hero
	guard._start_attack(hero, false)
	_check(is_equal_approx(guard._attack_windup, 0.36), "守卫 41 号使用 0.36s 重型前摇")
	guard._resolve_attack()
	_check(guard._ai_director._footwork_timer == 0.0, "守卫 41 号打完保持站位不后撤")

	# 3. 间谍机 12 号：打完斜向滑步（X 后撤 + Y 换带）
	var scout := _spawn_enemy(battle, "enemy_scout", Vector2(810.0, battle.lane_y(1)))
	scout.current_target = hero
	scout._start_attack(hero, false)
	_check(is_equal_approx(scout._attack_windup, 0.24), "间谍机 12 号使用 0.24s 快速前摇")
	var scout_y0: float = scout.position.y
	scout._resolve_attack()
	_check(scout._retreat_timer > 0.0 and scout._ai_director._has_retreat_lane, "间谍机打完触发斜向撤退")
	for _i in range(10):
		scout.tick(0.02)
	_check(absf(scout.position.y - scout_y0) > 10.0, "间谍机撤退时同步产生纵深斜移")

	# 4. Boss 强普攻不踏步（保证地面半圆预警精准）
	var boss := _spawn_enemy(battle, "boss_v3_crystal", Vector2(840.0, battle.lane_y(1)))
	boss.current_target = hero
	var boss_x0: float = boss.position.x
	boss._start_attack(hero, true)
	_check(boss._ai_director._step_in_left == 0.0, "Boss 强普攻不附加踏步偏移")
	for _i in range(30):
		boss.tick(0.02)
	_check(is_equal_approx(boss.position.x, boss_x0), "Boss 强普攻蓄力期间原地稳住不偏移")
	battle.queue_free()


func _test_commit_lane_boost() -> void:
	var battle := _make_battle(1)
	var hero: Node2D = battle.main_hero()
	hero.position = Vector2(700.0, battle.lane_y(2))
	var worker := _spawn_enemy(battle, "enemy_worker", Vector2(820.0, battle.lane_y(0)))
	worker.current_target = hero
	worker._cooldown_left = 0.0
	battle._enemy_space.tick_enemy_space(0.016)
	_check(battle.request_attack_slot(worker), "巡逻机拿到攻击名额")
	var y_before: float = worker.position.y
	worker.tick(0.10)
	var dy: float = absf(worker.position.y - y_before)
	_check(dy > worker.LANE_SPEED * 0.10 * 1.6, "持攻击名额切入时纵深换带明显提速（防止 1.5s 名额超时）")
	battle.queue_free()


func _test_circle_drift_no_moonwalk() -> void:
	var battle := _make_battle(1)
	var hero: Node2D = battle.main_hero()
	hero.position = Vector2(700.0, battle.lane_y(1))
	var waiter := _spawn_enemy(battle, "enemy_worker", Vector2(898.0, battle.lane_y(1)))
	waiter.current_target = hero
	waiter._ai_director._pace_pause_timer = 0.4
	waiter._circle_drift(0.05, hero)
	_check(waiter._anim_state == "idle", "外圈等位停顿期播放 idle，不原地太空步")
	waiter._ai_director._pace_pause_timer = 0.0
	waiter._ai_director._pace_step_timer = 0.5
	var x0: float = waiter.position.x
	waiter._circle_drift(0.10, hero)
	_check(absf(waiter.position.x - x0) > 1.0 and waiter._anim_state == "walk",
		"外圈等位迈步期产生真实水平位移并播 walk")
	battle.queue_free()


func _test_ranged_align_corner_escape_and_artillery_lead() -> void:
	var battle := _make_battle(1)
	var hero: Node2D = battle.main_hero()
	hero.position = Vector2(700.0, battle.lane_y(2))

	# 1. 炮兵在射程内主动向米卡纵深带对齐
	var gunner := _spawn_enemy(battle, "enemy_gunner", Vector2(1020.0, battle.lane_y(0)))
	gunner.current_target = hero
	gunner._cooldown_left = 1.0
	var gy0: float = gunner.position.y
	for _i in range(15):
		gunner.tick(0.02)
	_check(gunner.position.y > gy0 + 10.0, "炮兵 78 号主动向米卡所在纵深带对齐射击线")

	# 2. 炮兵靠墙被贴脸时换带脱身
	gunner.position = Vector2(2380.0, battle.lane_y(2))
	hero.position = Vector2(2260.0, battle.lane_y(2))
	gunner._ai_director._escape_lane_timer = 0.0
	var esc_y0: float = gunner.position.y
	for _i in range(10):
		gunner.tick(0.02)
	_check(gunner.position.y < esc_y0 - 8.0, "炮兵靠墙被贴脸时主动换带脱身")

	# 3. 投弹机提前量：静止为 0，向右跑为正向提前量
	hero.move_input = Vector2.ZERO
	_check(is_equal_approx(TacticsType.artillery_lead_offset_x(hero), 0.0), "目标静止时投弹提前量为 0")
	hero.move_input = Vector2(1.0, 0.0)
	var lead: float = TacticsType.artillery_lead_offset_x(hero)
	_check(lead > 20.0 and lead <= TacticsType.ARTILLERY_LEAD_MAX_X, "目标奔跑时投弹给出合理水平提前量")
	battle.queue_free()


func _test_boss_ability_gating_and_pressure() -> void:
	var battle := _make_battle(9)
	var hero: Node2D = battle.main_hero()
	hero.position = Vector2(700.0, battle.lane_y(1))

	# 1. 治疗小 Boss：全员满血不空奶，队友掉血才奶
	var surgeon := _spawn_enemy(battle, "boss_v3_surgeon", Vector2(900.0, battle.lane_y(1)))
	var ally := _spawn_enemy(battle, "enemy_worker", Vector2(960.0, battle.lane_y(1)))
	_check(not TacticsType.should_trigger_ability(surgeon, hero), "全员满血时手术主管不空放治疗")
	ally.hp = maxi(1, ally.max_hp - 12)
	_check(TacticsType.should_trigger_ability(surgeon, hero), "队友受伤后手术主管立刻满足治疗条件")

	# 2. 护盾小 Boss：孤身屏外不空盾，交战距离内开盾
	_clear_enemies(battle)
	var crystal := _spawn_enemy(battle, "boss_v3_crystal", Vector2(1400.0, battle.lane_y(1)))
	_check(not TacticsType.should_trigger_ability(crystal, hero), "孤身远距时水晶守卫不空开护盾")
	crystal.position = Vector2(960.0, battle.lane_y(1))
	_check(TacticsType.should_trigger_ability(crystal, hero), "进入交战距离后水晶守卫允许开盾")

	# 3. 召唤小 Boss：场上人数 >= 6 延缓召唤
	var foreman := _spawn_enemy(battle, "boss_v3_foreman", Vector2(920.0, battle.lane_y(1)))
	_check(TacticsType.should_trigger_ability(foreman, hero), "少人时压铸监工允许召唤")
	for idx in range(5):
		_spawn_enemy(battle, "enemy_worker", Vector2(950.0 + idx * 40.0, battle.lane_y(idx % 3)))
	_check(not TacticsType.should_trigger_ability(foreman, hero), "场上已有 6+ 敌人时延缓召唤防刷屏")

	# 4. 蛛卫 84 号：隔带时不直接空扑，先寻位对齐
	_clear_enemies(battle)
	var spider := _spawn_enemy(battle, "boss_lilliput_spider", Vector2(950.0, battle.lane_y(0)))
	spider.current_target = hero
	hero.position = Vector2(700.0, battle.lane_y(2))
	_check(not TacticsType.should_trigger_ability(spider, hero), "隔着两条带时蛛卫不直接空扑")
	spider._ability_timer = 0.01
	var sy0: float = spider.position.y
	for _i in range(10):
		spider.tick(0.02)
	_check(spider.position.y > sy0 + 20.0, "蛛卫扑击就绪后主动高速对齐米卡纵深带")

	# 5. Boss 受压反制：连吃 4 下近战后缩短强普攻剩余冷却
	spider.position = Vector2(830.0, battle.lane_y(2))
	spider._strong_attack_timer = 5.0
	for _h in range(5):
		spider.take_damage(5, hero, {"hitstun": 0.18, "knockback": 20.0})
	_check(spider._strong_attack_timer < 5.0 and spider._strong_attack_timer >= TacticsType.BOSS_PRESSURE_MIN_TIMER,
		"Boss 连吃多段近战后强普攻冷却加速，打破无脑站桩平 A")
	battle.queue_free()


func _test_boss99_distance_patterns() -> void:
	# 每阶段第 1 招（step_idx == 0）固定保留标志性开场招式 (0)
	_check(TacticsType.pick_boss99_pattern(0, 160.0, -1, 0) == 0, "99A 首招保留标志性病房脉冲")
	_check(TacticsType.pick_boss99_pattern(1, 160.0, -1, 0) == 0, "99B 首招保留标志性三连裂核弹幕")
	# Phase 1 后续按距离选招：近距优先 22:00 脉冲波 (2)，且绝不连续两轮复读同一招
	var p1_close := TacticsType.pick_boss99_pattern(0, 160.0, 0, 1)
	_check(p1_close == 2, "99A 近距离优先 22:00 跳躲脉冲波")
	var p1_next := TacticsType.pick_boss99_pattern(0, 160.0, p1_close, 2)
	_check(p1_next != p1_close, "99A 同距离连续两轮不复读同一招")
	# Phase 2 远距优先全城红线扫射 (1)，近距优先 22:00 脉冲波 (2)
	var p2_far := TacticsType.pick_boss99_pattern(1, 460.0, 0, 1)
	_check(p2_far == 1, "99B 远距离优先全城红线扫射逼走位")
	var p2_close := TacticsType.pick_boss99_pattern(1, 170.0, 0, 1)
	_check(p2_close == 2, "99B 近距离优先 22:00 跳躲脉冲波")
	var p2_next := TacticsType.pick_boss99_pattern(1, 460.0, p2_far, 2)
	_check(p2_next != p2_far, "99B 远距离连续两轮不复读同一招")


func _test_final_tier_boost_and_boss_hp() -> void:
	# 1. 分段强化：L1~L4 +30%，L5~L10 +40%
	_check(is_equal_approx(RosterType.tier_boost_for_level(1), 1.30), "L01 分段强化为 1.30x")
	_check(is_equal_approx(RosterType.tier_boost_for_level(4), 1.30), "L04 分段强化为 1.30x")
	_check(is_equal_approx(RosterType.tier_boost_for_level(5), 1.40), "L05 分段强化为 1.40x")
	_check(is_equal_approx(RosterType.tier_boost_for_level(10), 1.40), "L10 分段强化为 1.40x")
	# 2. 杂兵关键节点数值核对
	var l1_worker := RosterType.apply_minion_level_scale(RosterType.resolve({"key": "enemy_worker"}), 1, "simple")
	var l9_guard := RosterType.apply_minion_level_scale(RosterType.resolve({"key": "enemy_guard"}), 9, "simple")
	_check(int(l1_worker["hp"]) == 81 and int(l1_worker["atk"]) == 4, "L01 巡逻机 27 号为 81 HP / 4 ATK")
	_check(int(l9_guard["hp"]) == 298 and int(l9_guard["atk"]) == 8, "L09 守卫 41 号为 298 HP / 8 ATK")
	# 3. 全部主线 Boss 血量与攻击力核对（L02 不加 300，其余 Boss 新版再 +300 HP，攻击不加）
	_check(int(RosterType.unit("boss_v3_crystal")["hp"]) == 176 and int(RosterType.unit("boss_v3_crystal")["atk"]) == 6,
		"L02 水晶守卫 87 号保持 176 HP / 6 ATK")
	_check(int(RosterType.unit("boss_lilliput_spider")["hp"]) == 540 and int(RosterType.unit("boss_lilliput_spider")["atk"]) == 9,
		"L04 蛛卫 84 号为 540 HP / 9 ATK")
	_check(int(RosterType.unit("boss_v3_foreman")["hp"]) == 622 and int(RosterType.unit("boss_v3_foreman")["atk"]) == 11,
		"L06 压铸监工 92 号为 622 HP / 11 ATK")
	_check(int(RosterType.unit("boss_v3_poplar")["hp"]) == 622 and int(RosterType.unit("boss_v3_poplar")["atk"]) == 8,
		"L08 胡杨看守 95 号为 622 HP / 8 ATK")
	_check(int(RosterType.unit("boss_v3_surgeon")["hp"]) == 664 and int(RosterType.unit("boss_v3_surgeon")["atk"]) == 10,
		"L09 手术主管 97 号为 664 HP / 10 ATK")
	var b99 := RosterType.unit("boss99")
	_check(int(b99["hp"]) == 1252 and int(b99["atk"]) == 11, "L10 99 号 P1 为 1252 HP / 11 ATK")
	var b99_p2: Dictionary = (b99["phases"] as Array)[1]
	_check(int(b99_p2["phase_hp"]) == 1532 and int((b99_p2["overrides"] as Dictionary)["atk"]) == 17,
		"L10 99 号 P2 为 1532 HP / 17 ATK")


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: %s" % label)
