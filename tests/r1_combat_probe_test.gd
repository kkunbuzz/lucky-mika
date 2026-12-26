extends SceneTree
## R1 (M1) 战斗手感、AI 命中盒、按键与动画有效帧率回归探针。
#
# 跑法：
#   godot --headless --script res://tests/r1_combat_probe_test.gd

const BattleType = preload("res://scripts/realtime_battle.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const TrainingType = preload("res://scripts/ui/mika_training.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_enemy_melee_strict_resolve()
	await _test_follow_cross_lane_no_lockup()
	await _test_combo_end_buffer_restart()
	await _test_boss99_ground_wave_point_blank()
	await _test_rt_trigger_and_shop_space_and_training_f5()
	_test_effective_animation_fps()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _make_battle(lv: int = 1) -> Control:
	var b: Control = BattleType.new()
	b.size = Vector2(1280.0, 720.0)
	b.level = lv
	root.add_child(b)
	b.set_process(false)
	b.block_wave_clear = true
	b.set_level(lv)
	return b


func _clear_enemies(b: Control) -> void:
	for e in b.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	b.enemies.clear()
	b._waves.waves = [[]]
	b._waves.current = []


func _test_enemy_melee_strict_resolve() -> void:
	var b := _make_battle(1)
	await process_frame
	_clear_enemies(b)
	var hero = b.main_hero()
	hero.position = Vector2(900.0, b.lane_y(1))
	var worker = b._spawn_extra_enemy({"key": "enemy_worker"}, Vector2(980.0, b.lane_y(1)))
	worker.current_target = hero
	var hp0: int = int(hero.hp)

	# 1. 相邻单带侧移（L1 -> L0 dy=49px，L1 -> L2 dy=48px > MELEE_ALIGN_DEPTH=42）同 X 下近战挥空
	worker._ai_director.start_attack(hero, false)
	hero.position = Vector2(900.0, b.lane_y(0)) # L1(14) -> L0(-35) dy = 49px
	worker.tick(0.32)
	_check(int(hero.hp) == hp0, "同 X 换到邻带 L0（dy=49px > 42）时近战挥空")

	hero.position = Vector2(900.0, b.lane_y(1))
	worker._cooldown_left = 0.0
	worker._ai_director.start_attack(hero, false)
	hero.position = Vector2(900.0, b.lane_y(2)) # L1(14) -> L2(62) dy = 48px
	worker.tick(0.32)
	_check(int(hero.hp) == hp0, "同 X 换到邻带 L2（dy=48px > 42）时近战挥空")

	# 2. 绕背挥空
	worker.position = Vector2(980.0, b.lane_y(1))
	hero.position = Vector2(900.0, b.lane_y(1))
	worker._cooldown_left = 0.0
	worker._ai_director.start_attack(hero, false) # 锁定朝左
	hero.position = Vector2(1020.0, b.lane_y(1)) # 穿到敌人背后
	worker.tick(0.32)
	_check(int(hero.hp) == hp0, "绕到敌人背后时普通近战挥空")

	# 3. 远距离挥空
	hero.position = Vector2(900.0, b.lane_y(1))
	worker.position = Vector2(980.0, b.lane_y(1))
	worker._cooldown_left = 0.0
	worker._ai_director.start_attack(hero, false)
	hero.position = Vector2(720.0, b.lane_y(1)) # dx = 260 > range * 1.15
	worker.tick(0.32)
	_check(int(hero.hp) == hp0, "走出射程后普通近战挥空")

	# 4. 高跳（jump_height >= 55）躲避地面近战
	hero.position = Vector2(930.0, b.lane_y(1))
	worker.position = Vector2(980.0, b.lane_y(1))
	worker._cooldown_left = 0.0
	worker._ai_director.start_attack(hero, false)
	hero.jump()
	for _i in range(20):
		b._process(FRAME)
	_check(int(hero.hp) == hp0, "高跳（jump_height >= 55）躲过地面近战")

	b.queue_free()
	await process_frame


func _test_follow_cross_lane_no_lockup() -> void:
	var b := _make_battle(1)
	await process_frame
	_clear_enemies(b)
	var hero = b.main_hero()
	hero.position = Vector2(900.0, b.lane_y(1))
	b.get("_input").hero_lane_index = 1
	var gunner = b._spawn_extra_enemy({"key": "enemy_gunner"}, Vector2(1150.0, b.lane_y(0)))
	_check(hero.follow_input(), "跨带 F 追猎启动")
	for _i in range(180):
		b._process(FRAME)
	_check(absf(hero.position.y - b.lane_y(0)) <= 4.0, "跨带追猎无 460px/s 回弹拉扯，落到目标带")
	_check(b.get("_input").hero_lane_index == 0, "追猎结束后离散带索引同步到目标带 0")
	_check(not hero.is_following(), "追猎到位后自动结束锁定")
	gunner.queue_free()
	b.queue_free()
	await process_frame


func _test_combo_end_buffer_restart() -> void:
	var b := _make_battle(10)
	await process_frame
	var hero = b.main_hero()
	hero.position = Vector2(900.0, b.lane_y(1))

	# A3 末段收招期缓冲按 J -> 立刻续开 A1
	hero._start_attack_segment(3, false, "A")
	for _i in range(15):
		b._process(FRAME)
	_check(hero.attack_state == "recovery", "A3 进入收招阶段")
	hero.attack_input()
	_check(hero._attack_buffered, "A3 收招期按 J 写入缓冲")
	for _i in range(25):
		b._process(FRAME)
	_check(hero.attack_state != "" and hero.combo_index == 1 and hero.combo_variant == "A",
		"A3 缓冲不吃键，直接续开下一轮 A1")

	# B3 末段收招期缓冲按 J -> 立刻续开 B1
	hero._cancel_attack()
	hero.combat_stance = "B"
	hero._start_attack_segment(3, false, "B")
	for _i in range(15):
		b._process(FRAME)
	_check(hero.attack_state == "recovery", "B3 进入收招阶段")
	hero.attack_input()
	for _i in range(25):
		b._process(FRAME)
	_check(hero.attack_state != "" and hero.combo_index == 1 and hero.combo_variant == "B",
		"B3 缓冲不吃键，直接续开下一轮 B1")

	b.queue_free()
	await process_frame


func _test_boss99_ground_wave_point_blank() -> void:
	var b := _make_battle(10)
	await process_frame
	for _i in range(5):
		b._process(FRAME)
	var hero = b.main_hero()
	var boss = b.enemies[0] if not b.enemies.is_empty() else null
	_check(boss != null, "第 10 关存在 Boss 99")
	if boss != null:
		boss.position = Vector2(950.0, b.lane_y(1))
		hero.position = Vector2(936.0, b.lane_y(1))
		var hp0: int = int(hero.hp)
		b._abilities.trigger_boss99_ground_wave(boss)
		for _i in range(40):
			b._process(FRAME)
		_check(int(hero.hp) < hp0, "Boss 99 贴地波零距离（14px）不漏判")
	b.queue_free()
	await process_frame


func _test_rt_trigger_and_shop_space_and_training_f5() -> void:
	var b := _make_battle(1)
	await process_frame
	var hero = b.main_hero()

	# RT >= 0.55 触发重击，回落 < 0.35 才允许下一次
	var rt_press := InputEventJoypadMotion.new()
	rt_press.axis = JOY_AXIS_TRIGGER_RIGHT
	rt_press.axis_value = 0.75
	b._unhandled_input(rt_press)
	_check(hero.current_move_id() == "mika_heavy", "手柄 RT 触发重击")
	var rt_release := InputEventJoypadMotion.new()
	rt_release.axis = JOY_AXIS_TRIGGER_RIGHT
	rt_release.axis_value = 0.2
	b._unhandled_input(rt_release)
	_check(not b._input_router._rt_pressed, "手柄 RT 回落 0.35 以下重置触发锁")

	# 商店 Space 不关闭商店
	var shop = ShopType.new()
	root.add_child(shop)
	await process_frame
	shop.open([{"id": "melee_damage", "name": "斩击+1", "desc": "test", "price": 2, "tier": 1}], 10, [3, 4, 3], "test")
	await process_frame
	var space_ev := InputEventKey.new()
	space_ev.keycode = KEY_SPACE
	space_ev.pressed = true
	shop._input(space_ev)
	_check(shop.visible, "商店中按 Space 不会误关闭商店")
	shop.queue_free()

	# 训练场 F5 重置，R 蓄力
	var saved_charge := SettingsType.key_code("charge")
	SettingsType.set_key_code("charge", KEY_R)
	var host := Control.new()
	host.size = Vector2(1280.0, 720.0)
	root.add_child(host)
	var training = TrainingType.new()
	host.add_child(training)
	await process_frame
	training.open(850.0, 640.0, 100.0, 1180.0)
	training._combo_count = 5
	var r_ev := InputEventKey.new()
	r_ev.keycode = KEY_R
	r_ev.pressed = true
	training._unhandled_input(r_ev)
	_check(training._hero.is_charging() and training._combo_count == 5, "训练场按 R 开始蓄力且不误触发重置")
	var r_up := InputEventKey.new()
	r_up.keycode = KEY_R
	r_up.pressed = false
	training._unhandled_input(r_up)
	var f5_ev := InputEventKey.new()
	f5_ev.keycode = KEY_F5
	f5_ev.pressed = true
	training._unhandled_input(f5_ev)
	_check(training._combo_count == 0, "训练场按 F5 重置连击")

	# 训练场翻滚期间按住 R，翻滚结束后自动起蓄；蓄满释放后在松手重按前不自动复蓄
	training._hero._dash_cooldown = 0.0
	training._hero._charge_cooldown = 0.0
	training._hero.dash(Vector2.RIGHT)
	training._unhandled_input(r_ev)
	for _i in range(15):
		training._process(FRAME)
	_check(not training._hero.is_dashing() and training._hero.is_charging(), "训练场翻滚期间按住 R，翻滚结束后自动衔接蓄力")
	for _i in range(80):
		training._process(FRAME)
	_check(not training._hero.is_charging() and training._hero.charge_cooldown_left() > 0.0, "蓄满自动释放进入冷却")
	training._hero._charge_cooldown = 0.0
	training._process(FRAME)
	_check(not training._hero.is_charging(), "蓄满释放后不松手重按不会自动无限复蓄")
	training._unhandled_input(r_up)

	training.close()
	host.queue_free()
	SettingsType.set_key_code("charge", saved_charge)
	b.queue_free()
	await process_frame


func _test_effective_animation_fps() -> void:
	var actor_script = preload("res://scripts/battle_actor.gd")
	var actor = actor_script.new()
	root.add_child(actor)
	actor.configure("mika", "米卡", false, 1.0, true)
	var pairs := [
		["mika_aerial_se", 0.43],
		["mika_aerial_sw", 0.43],
		["mika_dash_slash_se", 0.37],
		["mika_jump_se", 0.45],
		["mika_jump_sw", 0.45],
		["mika_roll_se", 0.24],
	]
	for pair in pairs:
		var action := String(pair[0])
		var dur := float(pair[1])
		var frames: int = actor.action_frame_count(StringName(action))
		var eff_fps: float = float(frames) / dur
		_check(eff_fps >= 15.0 and eff_fps <= 36.0,
			"%s 有效帧率在 [15, 36]fps 内（%df / %.2fs = %.1ffps）" % [action, frames, dur, eff_fps])
	actor.queue_free()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
