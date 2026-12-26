extends SceneTree
## 移动端触屏操控系统回归测试（虚拟摇杆 / 多指触控 / 战斗8动作 / 家与木桩 / 自动隐藏与零泄漏）。
#
# 跑法：
#   "$HOME/Downloads/Godot.app/Contents/MacOS/Godot" --headless --path . -s res://tests/mobile_web_touch_test.gd

const TouchInputType = preload("res://scripts/ui/touch_input_state.gd")
const TouchOverlayType = preload("res://scripts/ui/mobile_touch_overlay.gd")
const GameSettingsType = preload("res://scripts/ui/game_settings.gd")
const BattleInputReaderType = preload("res://scripts/battle_input_reader.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")
const HomeType = preload("res://scripts/ui/mika_home.gd")
const TrainingType = preload("res://scripts/ui/mika_training.gd")
const MainScene = preload("res://scenes/Main2.tscn")

const FRAME_DT := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	TouchInputType.reset()
	await _test_input_readers_virtual_stick_and_override_isolation()
	await _test_battle_all_eight_actions_and_multitouch()
	await _test_home_and_training_touch_controls()
	await _test_main_mode_autohide_and_autorelease()
	TouchInputType.reset()
	await process_frame
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check(orphans == 0, "全部触屏测试收尾后零孤立节点泄漏（orphans=%d）" % orphans)
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_input_readers_virtual_stick_and_override_isolation() -> void:
	# 1. BattleInputReader：死区、防横走误换带、明确上下换带、use_input_override 隔离
	var reader := BattleInputReaderType.new()
	TouchInputType.reset()
	_check(reader.read_move_input() == Vector2.ZERO, "BattleInputReader 初始触屏零输入")
	_check(reader.read_lane_intent() == 0, "BattleInputReader 初始换带意图为 0")

	TouchInputType.set_move(Vector2(0.15, 0.08))
	_check(reader.read_move_input() == Vector2.ZERO, "BattleInputReader 死区内触屏摇杆归零")
	_check(reader.read_lane_intent() == 0, "BattleInputReader 死区内触屏摇杆不触发换带")

	TouchInputType.set_move(Vector2(0.95, 0.25))
	var walk_move := reader.read_move_input()
	_check(walk_move.x > 0.70, "BattleInputReader 横推虚拟摇杆产生右移分量（%.2f）" % walk_move.x)
	_check(reader.read_lane_intent() == 0, "BattleInputReader 横走带轻微纵向偏移不误换带")

	TouchInputType.set_move(Vector2(0.0, -0.80))
	_check(reader.read_lane_intent() == -1, "BattleInputReader 明确上推摇杆返回上换带 -1")
	TouchInputType.set_move(Vector2(0.0, 0.80))
	_check(reader.read_lane_intent() == 1, "BattleInputReader 明确下推摇杆返回下换带 +1")

	# use_input_override 必须完全隔离触屏输入，避免破坏现有白盒单测。
	reader.use_input_override = true
	reader.input_override = Vector2.LEFT
	TouchInputType.set_move(Vector2(0.95, 0.85))
	_check(reader.read_move_input() == Vector2.LEFT, "BattleInputReader 开启 use_input_override 后完全忽略触屏移动")
	_check(reader.read_lane_intent() == 0, "BattleInputReader 开启 use_input_override 后完全忽略触屏换带")
	reader.use_input_override = false
	TouchInputType.reset()

	# 2. HomeMovement（真实 MikaHome 实例）
	var home := HomeType.new()
	home.size = Vector2(1920.0, 1080.0)
	root.add_child(home)
	await process_frame
	home._layout_home()
	var start_x: float = home.hero_x
	var start_lane: int = home.lane_index
	TouchInputType.set_move(Vector2(0.92, 0.22))
	for _i in range(10):
		home._process(FRAME_DT)
	_check(home.hero_x > start_x + 20.0, "HomeMovement 虚拟摇杆横推带动米卡在家中右走")
	_check(home.lane_index == start_lane, "HomeMovement 横走轻微纵偏不误换带")

	TouchInputType.set_move(Vector2(0.0, 0.85))
	home._process(FRAME_DT)
	_check(home.lane_index == mini(home.LANE_COUNT - 1, start_lane + 1),
		"HomeMovement 明确下推摇杆可切换到前带")

	home.use_input_override = true
	home.input_override = Vector2.ZERO
	TouchInputType.set_move(Vector2(1.0, -1.0))
	_check(home._read_move_input() == Vector2.ZERO, "HomeMovement 开启 use_input_override 后不受触屏影响")
	_check(home._read_lane_intent() == 0, "HomeMovement 开启 use_input_override 后换带不受触屏影响")
	TouchInputType.reset()
	home.queue_free()
	await process_frame

	# 3. TrainingInputReader（真实 LuckyMikaTraining 实例）
	var training := TrainingType.new()
	training.size = Vector2(1920.0, 1080.0)
	root.add_child(training)
	await process_frame
	training.open(840.0, 960.0, 120.0, 1800.0)
	var train_x0: float = training._hero.position.x
	var train_lane0: int = training._hero_lane_index
	TouchInputType.set_move(Vector2(0.95, -0.20))
	for _i in range(10):
		training._process(FRAME_DT)
	_check(training._hero.position.x > train_x0 + 10.0, "TrainingInputReader 虚拟摇杆横推带动米卡在练习场移动")
	_check(training._hero_lane_index == train_lane0, "TrainingInputReader 横走轻微纵偏不误换带")

	TouchInputType.set_move(Vector2(0.0, -0.85))
	training._process(FRAME_DT)
	_check(training._hero_lane_index == maxi(0, train_lane0 - 1),
		"TrainingInputReader 明确上推摇杆在练习场换到后带")

	training.use_input_override = true
	training.input_override = Vector2.LEFT
	TouchInputType.set_move(Vector2(1.0, 1.0))
	_check(training._read_move_input() == Vector2.LEFT, "TrainingInputReader 开启 use_input_override 后忽略触屏移动")
	_check(training._read_lane_intent() == 0, "TrainingInputReader 开启 use_input_override 后忽略触屏换带")
	TouchInputType.reset()
	training.close()
	training.queue_free()
	await process_frame


func _test_battle_all_eight_actions_and_multitouch() -> void:
	var battle := BattleType.new()
	battle.size = Vector2(1920.0, 1080.0)
	root.add_child(battle)
	await process_frame
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	battle.wave_spawn_index = battle._current_wave.size()
	battle.block_wave_clear = true

	var hero = battle.main_hero()
	hero.position = Vector2(600.0, battle.lane_y(1))
	hero._set_facing(true)
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "side": 1.0})
	enemy.position = Vector2(780.0, battle.lane_y(1))

	var overlay := TouchOverlayType.new()
	root.add_child(overlay)
	await process_frame
	overlay.bind_battle(battle)
	overlay.set_force_enabled(true)
	overlay.set_mode(TouchOverlayType.MODE_BATTLE)
	await process_frame
	_check(overlay.get_active_mode() == TouchOverlayType.MODE_BATTLE and overlay.is_overlay_visible(),
		"触控层切到 battle 模式后可见且生效")

	# 1) 普攻 attack
	_check(overlay.trigger_action_press("attack"), "触发战斗普攻按钮")
	battle._process(FRAME_DT)
	_check(hero.attack_state != "" or hero.combo_index >= 1, "触屏普攻进入出招/连招状态")
	overlay.trigger_action_release("attack")
	for _i in range(45):
		battle._process(FRAME_DT)

	# 2) 跳跃 jump
	_check(overlay.trigger_action_press("jump"), "触发战斗跳跃按钮")
	battle._process(FRAME_DT)
	battle._process(FRAME_DT)
	_check(hero.jump_height > 0.0, "触屏跳跃使米卡离地起跳（%.1f）" % hero.jump_height)
	overlay.trigger_action_release("jump")
	for _i in range(70):
		battle._process(FRAME_DT)

	# 3) 翻滚 dash（携带当前虚拟摇杆方向）
	hero._dash_cooldown = 0.0
	var x_before_dash: float = hero.position.x
	overlay.simulate_stick(Vector2(-1.0, 0.0))
	_check(overlay.trigger_action_press("dash"), "触发战斗翻滚按钮")
	for _i in range(6):
		battle._process(FRAME_DT)
	_check(hero.dash_cooldown_left() > 0.0, "触屏翻滚进入冷却")
	_check(hero.position.x < x_before_dash - 10.0, "触屏翻滚按当前虚拟摇杆向左方向位移")
	overlay.trigger_action_release("dash")
	overlay.simulate_stick(Vector2.ZERO)
	for _i in range(30):
		battle._process(FRAME_DT)

	# 4) 火球 throw
	hero._throw_cooldown = 0.0
	var proj_before: int = battle.projectiles.size()
	_check(overlay.trigger_action_press("throw"), "触发战斗火球按钮")
	_check(battle.projectiles.size() > proj_before or hero.throw_cooldown_left() > 0.0,
		"触屏火球成功投出弹道并进入冷却")
	overlay.trigger_action_release("throw")
	for _i in range(30):
		battle._process(FRAME_DT)

	# 5) 重击 heavy
	hero._heavy_cooldown = 0.0
	_check(overlay.trigger_action_press("heavy"), "触发战斗重击按钮")
	battle._process(FRAME_DT)
	_check(hero.heavy_cooldown_left() > 0.0 or hero.attack_state != "", "触屏重击成功施放")
	overlay.trigger_action_release("heavy")
	for _i in range(45):
		battle._process(FRAME_DT)

	# 6) 蓄力 charge（按住开始蓄力，推进进度，松开释放）
	battle.apply_trait("charge_shot")
	hero._charge_cooldown = 0.0
	_check(overlay.trigger_action_press("charge"), "按下战斗蓄力按钮")
	_check(hero.is_charging(), "按住触屏蓄力按钮后米卡进入蓄力态")
	for _i in range(20):
		battle._process(FRAME_DT)
	_check(hero.charge_progress() > 0.1, "按住蓄力期间进度持续增长（%.2f）" % hero.charge_progress())
	_check(overlay.trigger_action_release("charge"), "松开战斗蓄力按钮")
	_check(not hero.is_charging(), "松开触屏蓄力按钮后 cleanly 结束蓄力")

	# 7) 追猎 follow
	enemy.position = Vector2(hero.position.x + 260.0, hero.position.y)
	_check(overlay.trigger_action_press("follow"), "触发战斗追猎按钮")
	_check(hero.is_following() or hero.attack_state != "", "触屏追猎锁定目标并起追")
	overlay.trigger_action_release("follow")
	hero._cancel_follow()
	for _i in range(30):
		battle._process(FRAME_DT)

	# 8) 切姿 stance（实时切 A ↔ B 且按钮文字同步 拳 ↔ 脚）
	hero.reset_stance()
	hero._stance_cooldown = 0.0
	overlay._refresh_dynamic_visuals()
	_check(overlay.get_button_label("stance") == "拳", "手姿态下切姿按钮显示「拳」")
	_check(overlay.trigger_action_press("stance"), "触发战斗切姿按钮")
	overlay.trigger_action_release("stance")
	_check(String(hero.combat_stance) == "B", "触屏切姿将米卡切换至脚姿态 B")
	overlay._refresh_dynamic_visuals()
	_check(overlay.get_button_label("stance") == "脚", "脚姿态下切姿按钮动态刷新为「脚」")

	# 9) 真多指并发（指0推摇杆 + 指1按普攻 + 过滤模拟鼠标事件不重发）
	var stick_zone := overlay.get_joystick_zone()
	var stick_start := stick_zone.get_center()
	var t0_down := InputEventScreenTouch.new()
	t0_down.index = 0
	t0_down.pressed = true
	t0_down.position = stick_start
	overlay._input(t0_down)

	var t0_drag := InputEventScreenDrag.new()
	t0_drag.index = 0
	t0_drag.position = stick_start + Vector2(120.0, 0.0)
	overlay._input(t0_drag)
	_check(TouchInputType.move_vector.x > 0.7, "多指测试：指 0 拖拽左摇杆输出右移向量")

	var atk_center := overlay.get_button_rect("attack").get_center()
	var t1_down := InputEventScreenTouch.new()
	t1_down.index = 1
	t1_down.pressed = true
	t1_down.position = atk_center
	overlay._input(t1_down)
	battle._process(FRAME_DT)
	_check(hero.attack_state != "" or hero.combo_index >= 1, "多指测试：指 0 按住摇杆同时指 1 点击普攻生效")
	_check(TouchInputType.move_vector.x > 0.7, "多指测试：指 1 点击普攻不打断指 0 摇杆方向")

	var t1_up := InputEventScreenTouch.new()
	t1_up.index = 1
	t1_up.pressed = false
	t1_up.position = atk_center
	overlay._input(t1_up)
	_check(TouchInputType.move_vector.x > 0.7, "多指测试：指 1 抬起后指 0 摇杆仍保持激活")

	var t0_up := InputEventScreenTouch.new()
	t0_up.index = 0
	t0_up.pressed = false
	t0_up.position = stick_start + Vector2(120.0, 0.0)
	overlay._input(t0_up)
	_check(TouchInputType.move_vector == Vector2.ZERO and not TouchInputType.active,
		"多指测试：指 0 抬起后摇杆干净归零")

	# 触屏模拟鼠标事件（device == -1）绝不二次触发切姿
	hero._stance_cooldown = 0.0
	var stance_before := String(hero.combat_stance)
	var emu_mb := InputEventMouseButton.new()
	emu_mb.device = -1
	emu_mb.button_index = MOUSE_BUTTON_LEFT
	emu_mb.pressed = true
	emu_mb.position = overlay.get_button_rect("stance").get_center()
	overlay._input(emu_mb)
	_check(String(hero.combat_stance) == stance_before,
		"忽略 device=-1 触屏模拟鼠标点击，杜绝手机端单点双触发")

	overlay.queue_free()
	battle.queue_free()
	await process_frame


func _test_home_and_training_touch_controls() -> void:
	var home := HomeType.new()
	home.size = Vector2(1920.0, 1080.0)
	root.add_child(home)
	await process_frame
	home._layout_home()

	var overlay := TouchOverlayType.new()
	root.add_child(overlay)
	await process_frame
	overlay.bind_home(home)
	overlay.set_force_enabled(true)
	overlay.set_mode(TouchOverlayType.MODE_HOME)
	await process_frame

	# 确认互动按钮不与家中难度条和顶部按钮重叠
	var interact_rect := overlay.get_button_rect("interact")
	var diff_panel := home.find_child("HomeDifficulty", true, false) as Control
	var top_buttons := home.find_child("HomeTopButtons", true, false) as Control
	_check(diff_panel != null and not interact_rect.intersects(diff_panel.get_global_rect()),
		"家中触屏互动键与右下难度条零重叠")
	_check(top_buttons != null and not interact_rect.intersects(top_buttons.get_global_rect()),
		"家中触屏互动键与右上功能按钮零重叠")

	# 虚拟摇杆走到木桩附近，互动标签动态更新为「木桩」并可一键开启练习场
	home.hero_x = home.size.x * 0.42
	overlay.simulate_stick(Vector2(1.0, 0.0))
	for _i in range(25):
		home._process(FRAME_DT)
	overlay.simulate_stick(Vector2.ZERO)
	overlay._refresh_dynamic_visuals()
	_check(home._station_at_hero() == home.STATION_DUMMY, "家中虚拟摇杆成功走到木桩互动区")
	_check(overlay.get_button_label("interact") == "木桩", "靠近木桩时互动键标签动态刷新为「木桩」")

	_check(overlay.trigger_action_press("interact"), "点击家中互动键触发互动")
	overlay.trigger_action_release("interact")
	_check(home.is_training_active(), "家中触屏互动成功进入木桩练习场")

	# 切到练习模式验证蓄力/切姿/重置胶囊键
	overlay.set_mode(TouchOverlayType.MODE_TRAINING)
	await process_frame
	var training = home._training
	_check(overlay.get_button_ids().has("reset"), "练习模式提供顶部「重置」胶囊键")
	training._hero.reset_stance()
	training._hero._stance_cooldown = 0.0
	overlay.trigger_action_press("stance")
	overlay.trigger_action_release("stance")
	_check(String(training._hero.combat_stance) == "B", "练习模式触屏切姿生效")
	overlay.trigger_action_press("charge")
	_check(training._hero.is_charging(), "练习模式触屏长按蓄力生效")
	overlay.trigger_action_release("charge")
	_check(not training._hero.is_charging(), "练习模式触屏松开蓄力释放生效")
	overlay.trigger_action_press("reset")
	overlay.trigger_action_release("reset")
	_check(String(training._hero.combat_stance) == "A", "练习模式顶部「重置」胶囊键重置木桩与米卡姿态")

	# 退出练习后回到书桌，点击互动触发手帐信号
	training.close()
	overlay.set_mode(TouchOverlayType.MODE_HOME)
	home.hero_x = home.size.x * 0.82
	home._update_prompt()
	overlay._refresh_dynamic_visuals()
	_check(overlay.get_button_label("interact") == "手帐", "靠近书桌时互动键标签动态刷新为「手帐」")
	var journal_emitted := [false]
	home.journal_pressed.connect(func() -> void: journal_emitted[0] = true)
	overlay.trigger_action_press("interact")
	overlay.trigger_action_release("interact")
	_check(bool(journal_emitted[0]), "书桌旁点击家中触屏互动键成功发出 journal_pressed")

	overlay.queue_free()
	home.queue_free()
	await process_frame


func _test_main_mode_autohide_and_autorelease() -> void:
	var main = MainScene.instantiate()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	_check(main.touch_overlay != null, "MainScreenBuilder 成功挂载 MobileTouchOverlay")
	main.touch_overlay.set_force_enabled(true)
	main._sync_touch_overlay()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"启动动画阶段触屏操控自动隐藏")

	# 进入米卡的家 -> home 模式
	main._on_intro_finished()
	await process_frame
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HOME,
		"进入米卡的家后自动切为 home 触控模式")

	# 家中打开窗景 / 纸箱浮层 -> hidden
	main.home._open_window_view()
	main._sync_touch_overlay()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"家中打开窗景浮层时自动隐藏触控层")
	main.home._close_window_view()
	main._sync_touch_overlay()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HOME,
		"关闭窗景浮层后恢复 home 触控模式")

	# 家中进入木桩练习 -> training
	main.home._open_training()
	main._sync_touch_overlay()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_TRAINING,
		"家中进入木桩练习时自动切为 training 触控模式")
	main.home._training.close()
	main._sync_touch_overlay()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HOME,
		"关闭木桩练习后恢复 home 触控模式")

	# 选关页 -> hidden
	main._show_state(main.STATE_LEVELS)
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"选关页面自动隐藏触控层")

	# 进入第 1 关战斗 -> battle
	main._start_level(1)
	await process_frame
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_BATTLE,
		"进入战斗运行态自动切为 battle 触控模式")

	# 战斗中按住摇杆 + 蓄力，点击暂停 -> 自动隐藏 + 摇杆归零 + 松开蓄力
	var hero = main.realtime_battle.main_hero()
	main.realtime_battle.apply_trait("charge_shot")
	main.touch_overlay.simulate_stick(Vector2(1.0, 0.0))
	main.touch_overlay.trigger_action_press("charge")
	_check(TouchInputType.active and hero.is_charging(), "战斗中触屏摇杆与蓄力均处于激活态")
	main.touch_overlay.trigger_action_press("pause")
	_check(main.pause_menu.visible, "触屏顶部暂停胶囊键成功打开暂停菜单")
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"打开暂停菜单时触控层自动隐藏")
	_check(TouchInputType.move_vector == Vector2.ZERO and not TouchInputType.active,
		"暂停隐藏触控层时自动归零 TouchInputState")
	_check(not hero.is_charging(), "暂停隐藏触控层时自动松开蓄力")

	# 关闭暂停回到战斗 -> 顶部构筑胶囊键打开构筑总览并隐藏触控层
	main._close_pause()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_BATTLE,
		"恢复战斗后重新显示 battle 触控层")
	main.touch_overlay.trigger_action_press("build_overview")
	_check(main.build_overview.visible and main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"点击构筑胶囊键打开构筑面板并自动隐藏触控层")
	main._close_build_overview()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_BATTLE,
		"关闭构筑面板恢复 battle 触控层")

	# 波间商店 / 幸运印章 / 剧情纸 / 确认弹窗 / 设置 / 成就 / 结算 -> 全部自动隐藏并清摇杆
	main.touch_overlay.simulate_stick(Vector2(-1.0, 0.0))
	main.realtime_battle.state = "intermission"
	main._open_wave_shop([3, 4, 5])
	_check(main.battle_shop.visible and main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"打开波间商店时自动隐藏触控层")
	_check(TouchInputType.move_vector == Vector2.ZERO, "打开商店隐藏触控层时自动归零摇杆")
	main.battle_shop._animation_generation += 1
	main.battle_shop.visible = false
	main._on_shop_closed()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_BATTLE,
		"关店回到战斗后恢复 battle 触控层")

	# 幸运印章面板打开时隐藏
	main.lucky_stamp_panel.visible = true
	main._sync_touch_overlay()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"幸运印章面板打开时自动隐藏触控层")
	main.lucky_stamp_panel.visible = false
	main._sync_touch_overlay()

	# 设置与成就面板打开时隐藏
	main._open_settings()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"设置面板打开时自动隐藏触控层")
	main._close_settings()
	main._open_achievements()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"成就面板打开时自动隐藏触控层")
	main._close_achievements()

	main.story_panel.open("before_1")
	main._sync_touch_overlay()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"剧情纸打开时自动隐藏触控层")
	main.story_panel.visible = false
	main._sync_touch_overlay()

	main._request_quit()
	_check(main.confirm_dialog.visible and main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"确认弹窗打开时自动隐藏触控层")
	main._on_confirm_cancelled()
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_BATTLE,
		"取消确认弹窗后恢复 battle 触控层")

	# 局内对白（第 2 关小 Boss 微对白 / 第 10 关三幕对话）-> 自动隐藏不挡台词
	main._start_level(2)
	await process_frame
	main.realtime_battle._banter.on_wave_started(2)
	main._sync_touch_overlay()
	_check(main.realtime_battle._banter.is_blocking_combat(),
		"第 2 关第 3 波触发小 Boss 微对白")
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"小 Boss 微对白期间自动隐藏触控层，不挡台词条")

	main._start_level(10)
	await process_frame
	main._sync_touch_overlay()
	_check(main.realtime_battle._final_encounter.is_blocking_combat(),
		"第 10 关开场进入三幕式局内对话")
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"第 10 关局内对话期间自动隐藏触控层，不挡台词条")

	# 失焦自动释放摇杆与蓄力
	main._start_level(1)
	await process_frame
	var h1 = main.realtime_battle.main_hero()
	main.realtime_battle.apply_trait("charge_shot")
	main.touch_overlay.simulate_stick(Vector2(0.8, 0.0))
	main.touch_overlay.trigger_action_press("charge")
	main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(TouchInputType.move_vector == Vector2.ZERO and not h1.is_charging(),
		"窗口失焦时自动归零虚拟摇杆并释放蓄力")
	_check(main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"窗口失焦触发自动暂停后触控层隐藏")

	# 端到端设置联动：SettingsPanel 切 on/off 经 touch_controls_mode_changed 实时驱动触控层显隐
	main._close_pause()
	var prev_touch_mode := GameSettingsType.get_touch_controls_mode()
	main.touch_overlay.clear_force_enabled()
	main.settings_panel._on_touch_mode_selected("on")
	_check(main.touch_overlay.visible and main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_BATTLE,
		"设置页切换触屏操控为开启后，主场景触控层实时显示")
	main.settings_panel._on_touch_mode_selected("off")
	_check(not main.touch_overlay.visible and main.touch_overlay.get_active_mode() == TouchOverlayType.MODE_HIDDEN,
		"设置页切换触屏操控为关闭后，主场景触控层实时隐藏")
	main.settings_panel._on_touch_mode_selected(prev_touch_mode)

	main.queue_free()
	await process_frame
	await process_frame
	_check(TouchInputType.move_vector == Vector2.ZERO and not TouchInputType.active,
		"主场景退出后 TouchInputState 保持干净归零")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
