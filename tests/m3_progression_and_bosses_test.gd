extends SceneTree
## M3 横版推进、10 关手工阵容、8 关全地形机关、5 小 Boss 二阶段与局内微对白验收。
#
# 跑法：
#   godot --headless --script res://tests/m3_progression_and_bosses_test.gd

const BattleType = preload("res://scripts/realtime_battle.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const StagePropType = preload("res://scripts/battle_stage_prop.gd")

var checks := 0
var failures := 0
var _host: Node


func _init() -> void:
	_host = Node.new()
	_host.name = "M3TestRoot"
	get_root().add_child(_host)
	call_deferred("_run")


func _run() -> void:
	_test_go_three_zone_progression_and_crate()
	_test_curated_10_stage_rosters()
	_test_spring_pad_and_sand_vortex()
	_test_five_miniboss_phase2_escalations()
	_test_miniboss_wave3_banter()
	print("M3 TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _new_battle() -> BattleType:
	var battle := BattleType.new()
	_host.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	return battle


func _test_go_three_zone_progression_and_crate() -> void:
	var battle := _new_battle()
	battle.set_level(1)
	battle.set_scene("rain_street")
	battle.set_stage_hazards_enabled(true)
	battle.set_stage_advance_enabled(true)
	battle.restart()
	var hero = battle.main_hero()
	_check(battle._stage_advance.zone_index == 0 and not battle._stage_advance.advancing,
		"开局位于第 1 战区（Zone 0）")
	var z0_bounds: Vector2 = battle._stage_advance.hero_x_bounds()
	_check(z0_bounds.x == 140.0 and z0_bounds.y == 1540.0, "Zone 0 横向锁在 [140, 1540]")

	# 模拟第 1 波商店关闭：触发 GO ▸ 走廊推进 + 街角补给箱
	battle.state = "intermission"
	battle.resume_next_wave()
	_check(battle._stage_advance.advancing and battle._stage_advance.pending_wave_index == 1,
		"第 1 波商店后进入前进 GO ▸ 推进段，等待米卡跑入第 2 战区")
	_check(battle.wave_index == 0, "尚未到达触发线前不提前刷第 2 波")
	_check(battle._pickups.crates.size() == 1, "走廊中途刷出 1 只可击碎街角补给箱")
	_check(not battle.is_wave_cleared(), "推进途中不误判清波")

	# 敲碎街角补给箱并拾取回血糖
	var crate_pos: Vector2 = battle._pickups.crates[0]["pos"]
	hero.hp = 120
	hero.position = crate_pos - Vector2(36.0, 0.0)
	hero._facing_right = true
	var broken: int = battle._pickups.hit_nearby_crates(hero)
	_check(broken == 1 and battle._pickups.crates.is_empty(), "米卡挥击打碎街角补给箱")
	_check(battle._pickups.pickups.size() == 1, "补给箱碎裂掉出回血糖果")
	hero.position = crate_pos + Vector2(18.0, 0.0)
	battle._pickups.tick(0.05)
	_check(int(hero.hp) == 138, "拾取街角回血糖果回复 18 生命")

	# 跨越 Zone 1 触发线（x >= 1620）：锁定第 2 战区 + 刷第 2 波 + 地面水洼随区右移
	hero.position.x = 1650.0
	battle._stage_advance.tick(0.05)
	_check(not battle._stage_advance.advancing and battle._stage_advance.zone_index == 1,
		"跨越触发线后自动锁定第 2 战区（Zone 1）")
	_check(battle.wave_index == 1, "进入 Zone 1 自动开启第 2 波")
	var prop_list: Array = battle.stage_props()
	_check(not prop_list.is_empty() and float(prop_list[0].position.x) > 1400.0,
		"新区地面机关随战区中心右移落位（x=%.0f）" % (float(prop_list[0].position.x) if not prop_list.is_empty() else 0.0))
	battle.queue_free()


func _test_curated_10_stage_rosters() -> void:
	# 第 1 关渐进教学：W1 无远程/守卫，W2 引入守卫，W3 出现炮兵/投弹
	var l1_waves := RosterType.default_waves("", 1)
	var l1_w1_keys: Array[String] = []
	for e in l1_waves[0]:
		l1_w1_keys.append(String(e.get("key", "")))
	_check(not l1_w1_keys.has("enemy_gunner") and not l1_w1_keys.has("enemy_mortar") and not l1_w1_keys.has("enemy_guard"),
		"第 1 关第 1 波为纯轻近战热身（无远程/厚盾）")
	var l1_w2_keys: Array[String] = []
	for e in l1_waves[1]:
		l1_w2_keys.append(String(e.get("key", "")))
	_check(l1_w2_keys.has("enemy_guard"), "第 1 关第 2 波渐进引入厚盾守卫 41 号")
	var l1_w3_keys: Array[String] = []
	for e in l1_waves[2]:
		l1_w3_keys.append(String(e.get("key", "")))
	_check(l1_w3_keys.has("enemy_gunner") and l1_w3_keys.has("enemy_mortar"),
		"第 1 关第 3 波引入远程炮兵与投弹机")

	# 不同关卡的第 1 波阵容存在鲜明主题差异（第 5 关远程主导 vs 第 6 关重甲主导）
	var l5_w1: Array = RosterType.default_waves("", 5)[0]
	var l6_w1: Array = RosterType.default_waves("", 6)[0]
	var l5_ranged := 0
	for e in l5_w1:
		if String(e.get("key", "")) in ["enemy_gunner", "enemy_mortar"]:
			l5_ranged += 1
	var l6_guards := 0
	for e in l6_w1:
		if String(e.get("key", "")) == "enemy_guard":
			l6_guards += 1
	_check(l5_ranged >= 4, "第 5 关发条天空城远程火力密集（%d 名远程/投弹）" % l5_ranged)
	_check(l6_guards >= 3, "第 6 关齿轮工厂重甲守卫方阵（%d 名守卫）" % l6_guards)


func _test_spring_pad_and_sand_vortex() -> void:
	# 第 4 关小人国：发条弹簧板高速横飞弹射
	var b4 := _new_battle()
	b4.set_level(4)
	b4.set_scene("lilliput")
	b4.set_stage_hazards_enabled(true)
	b4.restart()
	_check(b4.stage_props().size() == 2 and String(b4.stage_props()[0].kind) == StagePropType.KIND_SPRING_PAD,
		"第 4 关小人国生成 2 块玩具发条弹簧板")
	var pad: LuckyBattleStageProp = b4.stage_props()[0]
	var worker = b4._spawn_enemy({"key": "enemy_worker", "lane": pad.position.y})
	worker.position = pad.position
	worker.knockback_vel = Vector2(90.0, 0.0)
	b4._stage_hazards.tick(0.05)
	_check(absf(worker.knockback_vel.x) >= 350.0, "发条弹簧板将撞上的敌人高速横飞弹射（%.0f）" % absf(worker.knockback_vel.x))
	b4.queue_free()

	# 第 8 关胡杨林：金色风沙回旋阵周期聚怪
	var b8 := _new_battle()
	b8.set_level(8)
	b8.set_scene("poplar_forest")
	b8.set_stage_hazards_enabled(true)
	b8.restart()
	_check(b8.stage_props().size() == 2 and String(b8.stage_props()[0].kind) == StagePropType.KIND_SAND_VORTEX,
		"第 8 关胡杨林生成 2 座金色风沙回旋阵")
	var vortex: LuckyBattleStageProp = b8.stage_props()[0]
	vortex.vortex_active = true
	vortex.vortex_timer = 1.0
	var gunner = b8._spawn_enemy({"key": "enemy_gunner", "lane": vortex.position.y})
	gunner.position = vortex.position + Vector2(140.0, 0.0)
	var dist_before: float = gunner.position.distance_to(vortex.position)
	b8._stage_hazards.tick(0.25)
	_check(gunner.position.distance_to(vortex.position) < dist_before - 20.0,
		"风沙回旋阵激活期将附近敌人吸附聚拢")
	b8.queue_free()


func _test_five_miniboss_phase2_escalations() -> void:
	var battle := _new_battle()
	for boss_key in ["boss_v3_crystal", "boss_lilliput_spider", "boss_v3_foreman", "boss_v3_poplar", "boss_v3_surgeon"]:
		var boss = battle._spawn_enemy({"key": boss_key, "lane": 0.0})
		_check(boss.phases.size() == 2 and boss.phase_index == 0,
			"%s 具备二阶段配置且满血在一阶段" % boss_key)
		var drop_dmg: int = int(ceil(float(boss.max_hp) * 0.55))
		boss.take_damage(drop_dmg, null)
		_check(boss.phase_index == 1 and boss.display_name.contains("·"),
			"%s 半血以下自动切入过载二阶段（%s）" % [boss_key, boss.display_name])
		if boss_key == "boss_v3_poplar":
			_check(int(boss.burst) == 7, "胡杨看守机二阶段升格为 7 发扇形弹幕")
		boss.queue_free()
	battle.enemies.clear()
	battle.queue_free()


func _test_miniboss_wave3_banter() -> void:
	var battle := _new_battle()
	battle.set_level(2)
	battle.set_banter_enabled(true)
	battle.restart()
	_check(not battle._banter.is_blocking_combat(), "第 1 波不弹出小 Boss 微对白")
	battle._start_wave(2)
	_check(battle._banter.is_blocking_combat(), "第 2 关第 3 波小 Boss 登场弹出 2 句局内微对白")
	_check(battle._banter.dialogue_bar.line_count() == 2, "第 2 关微对白为紧凑 2 句不拖节奏")
	_check((battle._banter.BANTER_BY_LEVEL[9] as Array).size() == 1, "第 9 关仅 97 号单句宣言，米卡静默不发言")
	# 快速翻过两句（补全+翻页 ×2）
	for _i in range(4):
		if battle._banter.is_blocking_combat():
			battle._banter.dialogue_bar.advance_request()
	_check(not battle._banter.is_blocking_combat(), "按确认键流畅结束微对白并立即开打")
	battle.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
