extends SceneTree
## 键鼠操控回归测试：
## 1. 默认火球键由 K 迁至左手 E（含 v1→v2 旧设置迁移，保留玩家自定义键位）
## 2. 战斗与木桩练习支持鼠标左键攻击（同 J）、右键重击（同 L），忽略触屏模拟鼠标事件
## 3. 真实 Viewport.push_input 验证 HUD / 训练信息纸不吞鼠标点击、训练按钮不误触攻击、家中按 E 进木桩不误发火球
## 4. 对话/微对白/过场停顿期拦截鼠标左右键，防止误出招；设置页正确显示左键/右键与 E 键且无裁切

const SettingsType = preload("res://scripts/ui/game_settings.gd")
const SettingsPanelType = preload("res://scripts/ui/settings_panel.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")
const HomeType = preload("res://scripts/ui/mika_home.gd")

const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	# 无头默认视口只有 64×64，拉齐到 1920×1080（与 project.godot 同尺寸 1:1）让真实 GUI 拾取全屏生效。
	root.size = Vector2i(1920, 1080)
	await process_frame
	_test_default_bindings_and_migration()
	await _test_battle_mouse_and_throw_key()
	await _test_dialogue_and_banter_block_mouse_attacks()
	await _test_training_mouse_and_home_e_no_leak()
	await _test_settings_panel_mouse_display()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _make_mouse_event(button: MouseButton, pressed: bool, pos: Vector2 = Vector2(640.0, 360.0),
		device_id: int = 0) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	ev.device = device_id
	return ev


func _make_key_event(keycode: Key, pressed: bool = true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = pressed
	return ev


func _test_default_bindings_and_migration() -> void:
	_check(int(SettingsType.DEFAULT_BINDINGS["attack"]) == KEY_J, "默认攻击键盘仍为 J")
	_check(int(SettingsType.DEFAULT_BINDINGS["heavy"]) == KEY_L, "默认重击键盘仍为 L")
	_check(int(SettingsType.DEFAULT_BINDINGS["throw"]) == KEY_E, "默认火球投掷改为左手 E")
	_check(int(SettingsType.DEFAULT_BINDINGS["charge"]) == KEY_R, "默认蓄力改为左手 R")

	var v1_default := SettingsType.resolve_loaded_bindings({"bindings": {"throw": KEY_K}})
	_check(int(v1_default["throw"]) == KEY_E, "v1 旧配置中的默认 K 自动迁移到左手 E")

	var v1_custom := SettingsType.resolve_loaded_bindings({"bindings": {"throw": KEY_V}})
	_check(int(v1_custom["throw"]) == KEY_V, "v1 玩家手动改过的自定义火球键保持不变")

	var v2_explicit_k := SettingsType.resolve_loaded_bindings({
		"bindings_version": 2,
		"bindings": {"throw": KEY_K, "charge": KEY_U},
	})
	_check(int(v2_explicit_k["throw"]) == KEY_K, "v2 显式改回 K 时不再强制覆盖")
	_check(int(v2_explicit_k["charge"]) == KEY_R, "v2 旧配置中的默认 U 自动迁移到左手 R")

	var v2_custom_charge := SettingsType.resolve_loaded_bindings({
		"bindings_version": 2,
		"bindings": {"charge": KEY_C},
	})
	_check(int(v2_custom_charge["charge"]) == KEY_C, "v2 玩家自定义的蓄力键保持不变")

	var v3_explicit_u := SettingsType.resolve_loaded_bindings({
		"bindings_version": 3,
		"bindings": {"charge": KEY_U},
	})
	_check(int(v3_explicit_u["charge"]) == KEY_U, "v3 显式改回 U 时不再强制覆盖")


func _test_battle_mouse_and_throw_key() -> void:
	var saved_throw := SettingsType.key_code("throw")
	var saved_attack := SettingsType.key_code("attack")
	var saved_heavy := SettingsType.key_code("heavy")
	SettingsType.set_key_code("throw", KEY_E)
	SettingsType.set_key_code("attack", KEY_J)
	SettingsType.set_key_code("heavy", KEY_L)

	var battle = BattleType.new()
	battle.size = Vector2(1280.0, 720.0)
	root.add_child(battle)
	await process_frame
	await process_frame
	battle.set_process(false)
	battle.set_onboarding_enabled(true)
	battle.set_level(1)
	await process_frame

	var hero = battle.main_hero()
	_check(hero != null, "战斗主角已就绪")
	_check(battle._hud._throw_label.text.contains("投掷 E"), "战斗 HUD 技能栏显示火球新键 E")
	_check(battle._hud._heavy_label.text.contains("右键"), "战斗 HUD 技能栏提示重击支持右键")
	var hint_labels: Array = battle._hud._hint_wrapper.find_children("*", "Label", true, false)
	_check(not hint_labels.is_empty() and (hint_labels[0] as Label).text.contains("左键"),
		"战斗底部提示条包含左键攻击说明")

	# 新手便签同步展示左键、右键与 E 火球。
	var wave1_body := String(battle._onboarding._text_for_step("wave1_combo").get("body", ""))
	var wave2_body := String(battle._onboarding._text_for_step("wave2_guard_break").get("body", ""))
	var wave3_body := String(battle._onboarding._text_for_step("wave3_fireball").get("body", ""))
	_check(wave1_body.contains("左键"), "第 1 波教学便签提示左键攻击")
	_check(wave2_body.contains("右键"), "第 2 波教学便签提示右键重击")
	_check(wave3_body.contains("E"), "第 3 波教学便签提示 E 发射火球")

	# 1) 触屏模拟鼠标事件必须被忽略。
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, true, Vector2(640.0, 360.0), InputEvent.DEVICE_ID_EMULATION))
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, false, Vector2(640.0, 360.0), InputEvent.DEVICE_ID_EMULATION))
	_check(hero.attack_state == "", "触屏模拟左键不会触发桌面鼠标普攻")
	root.push_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, true, Vector2(640.0, 360.0), InputEvent.DEVICE_ID_EMULATION))
	root.push_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, false, Vector2(640.0, 360.0), InputEvent.DEVICE_ID_EMULATION))
	_check(hero.attack_state == "", "触屏模拟右键不会触发桌面鼠标重击")

	# 2) 真实鼠标左键（含点击在左上角 HUD 区域）正常触发普攻，且松开不重复出招。
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, true, Vector2(90.0, 90.0)))
	_check(hero.attack_state != "" and hero.combo_index == 1, "鼠标左键（即使落在 HUD 角落）触发普攻第一段")
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, false, Vector2(90.0, 90.0)))
	_check(hero.combo_index == 1, "左键抬起不触发额外连段")

	# 3) 攻击 startup 期间按右键写入 heavy 缓冲，切回空闲后右键直接施放重击。
	root.push_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, true, Vector2(1150.0, 600.0)))
	root.push_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, false, Vector2(1150.0, 600.0)))
	_check(hero.buffered_action() == "heavy", "攻击起手期右键写入 heavy 动作缓冲")

	battle.restart()
	hero = battle.main_hero()
	root.push_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, true, Vector2(1150.0, 600.0)))
	root.push_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, false, Vector2(1150.0, 600.0)))
	_check(hero.current_move_id() == "mika_heavy", "鼠标右键（即使落在右下技能栏区）触发独立重击 mika_heavy")

	# 4) 左手 E 键直接发射火球。
	battle.restart()
	hero = battle.main_hero()
	var proj_before: int = battle.projectiles.size()
	root.push_input(_make_key_event(KEY_E, true))
	_check(battle.projectiles.size() > proj_before and not hero.throw_ready(), "按左手 E 键成功发射火球并进入冷却")

	battle.queue_free()
	await process_frame
	SettingsType.set_key_code("throw", saved_throw)
	SettingsType.set_key_code("attack", saved_attack)
	SettingsType.set_key_code("heavy", saved_heavy)


func _test_dialogue_and_banter_block_mouse_attacks() -> void:
	var battle = BattleType.new()
	battle.size = Vector2(1280.0, 720.0)
	root.add_child(battle)
	await process_frame
	await process_frame
	battle.set_process(false)
	battle.set_final_encounter_enabled(true)
	battle.set_level(10)
	await process_frame

	var hero = battle.main_hero()
	_check(battle._final_encounter.is_blocking_combat(), "第 10 关入场对话阻塞战斗")
	battle._unhandled_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, true))
	_check(hero.attack_state == "", "第 10 关对话期间右键不会挥出重击")
	battle._unhandled_input(_make_mouse_event(MOUSE_BUTTON_LEFT, true))
	_check(hero.attack_state == "", "第 10 关对话期间左键不会误挥拳")

	# 过场停顿期（无对话条但仍阻塞战斗）同样吞掉鼠标左右键。
	battle._final_encounter.dialogue_bar.close_immediately()
	battle._final_encounter.stage = battle._final_encounter.STAGE_DIALOGUE_2_SETTLE
	battle._unhandled_input(_make_mouse_event(MOUSE_BUTTON_LEFT, true))
	battle._unhandled_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, true))
	_check(hero.attack_state == "", "第 10 关转阶段停顿期左右键均被安全拦截")

	# 小 Boss 微对白期间右键不误出重击。
	battle.set_final_encounter_enabled(false)
	battle.set_banter_enabled(true)
	battle.set_level(2)
	await process_frame
	battle._banter.on_wave_started(2)
	hero = battle.main_hero()
	_check(battle._banter.is_blocking_combat(), "第 2 关第 3 波小 Boss 微对白阻塞战斗")
	battle._unhandled_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, true))
	_check(hero.attack_state == "", "小 Boss 微对白期间右键不触发重击")
	battle._banter.close_immediately()

	battle.queue_free()
	await process_frame


func _test_training_mouse_and_home_e_no_leak() -> void:
	var saved_throw := SettingsType.key_code("throw")
	SettingsType.set_key_code("throw", KEY_E)

	var host := Control.new()
	host.size = Vector2(1280.0, 720.0)
	root.add_child(host)
	var home = HomeType.new()
	home.size = Vector2(1280.0, 720.0)
	host.add_child(home)
	await process_frame
	await process_frame

	# 走到木桩前按 E 进入练习：不得把这次 E 透传成进场即放火球。
	home.hero_x = home.size.x * 0.48
	home.lane_index = HomeType.HERO_START_LANE
	root.push_input(_make_key_event(KEY_E, true))
	await process_frame
	_check(home.is_training_active(), "家中木桩前按 E 正常打开木桩练习")
	var training = home._training
	training.set_process(false)
	_check(training._projectiles.is_empty() and training._hero.throw_ready(),
		"家中按 E 进入木桩练习时不会误触发第一发火球")

	# 练习场内真实点击场地中央与信息纸角落，左右键分别触发普攻与重击。
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, true, Vector2(640.0, 420.0)))
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, false, Vector2(640.0, 420.0)))
	_check(training._hero.attack_state != "" and training._hero.combo_index == 1,
		"木桩练习点击场地左键触发普攻")

	training._reset_training()
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, true, Vector2(120.0, 120.0)))
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, false, Vector2(120.0, 120.0)))
	_check(training._hero.attack_state != "" and training._hero.combo_index == 1,
		"木桩练习点击左上信息纸区不吞左键攻击")

	training._reset_training()
	root.push_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, true, Vector2(640.0, 420.0)))
	root.push_input(_make_mouse_event(MOUSE_BUTTON_RIGHT, false, Vector2(640.0, 420.0)))
	_check(training._hero.current_move_id() == "mika_heavy", "木桩练习点击右键触发重击")

	# 练习场内按左手 E 发射火球。
	training._reset_training()
	root.push_input(_make_key_event(KEY_E, true))
	_check(training._projectiles.size() == 1 and not training._hero.throw_ready(),
		"木桩练习按左手 E 发射火球")

	# 触屏模拟鼠标在木桩练习同样被忽略。
	training._reset_training()
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, true, Vector2(640.0, 420.0), InputEvent.DEVICE_ID_EMULATION))
	root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, false, Vector2(640.0, 420.0), InputEvent.DEVICE_ID_EMULATION))
	_check(training._hero.attack_state == "", "木桩练习忽略触屏模拟鼠标事件")

	# 点击右上「重置木桩」按钮只触发重置，不会顺带挥拳。
	training._combo_count = 7
	var actions_panel := training.find_child("TrainingActions", true, false) as Control
	var reset_btn: Button = null
	if actions_panel != null:
		for child in actions_panel.find_children("*", "Button", true, false):
			var btn := child as Button
			if btn != null and btn.text == "重置木桩":
				reset_btn = btn
				break
	_check(reset_btn != null, "木桩练习右上角存在重置按钮")
	if reset_btn != null:
		var btn_pos := reset_btn.get_global_rect().get_center()
		var mm := InputEventMouseMotion.new()
		mm.position = btn_pos
		mm.global_position = btn_pos
		root.push_input(mm)
		var hovered := root.gui_get_hovered_control()
		root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, true, btn_pos))
		root.push_input(_make_mouse_event(MOUSE_BUTTON_LEFT, false, btn_pos))
		await process_frame
		_check(training._combo_count == 0 and training._hero.attack_state == "",
			"点击「重置木桩」按钮正常重置且不触发左键攻击")

	training.close()
	host.queue_free()
	await process_frame
	SettingsType.set_key_code("throw", saved_throw)


func _test_settings_panel_mouse_display() -> void:
	var saved_throw := SettingsType.key_code("throw")
	var saved_attack := SettingsType.key_code("attack")
	var saved_heavy := SettingsType.key_code("heavy")
	SettingsType.set_key_code("throw", KEY_E)
	SettingsType.set_key_code("attack", KEY_J)
	SettingsType.set_key_code("heavy", KEY_L)

	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var panel = SettingsPanelType.new()
	host.add_child(panel)
	await process_frame
	panel._tab_container.current_tab = 2
	await process_frame

	var values: Array[String] = []
	for lbl_node in panel.find_children("Value", "Label", true, false):
		var lbl := lbl_node as Label
		if lbl != null and lbl.is_visible_in_tree():
			values.append(lbl.text)
	_check(values.has("J / 左键"), "设置页攻击行显示 J / 左键")
	_check(values.has("L / 右键"), "设置页重击行显示 L / 右键")
	_check(values.has("E"), "设置页投掷行显示 E")

	host.queue_free()
	await process_frame
	SettingsType.set_key_code("throw", saved_throw)
	SettingsType.set_key_code("attack", saved_attack)
	SettingsType.set_key_code("heavy", saved_heavy)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
