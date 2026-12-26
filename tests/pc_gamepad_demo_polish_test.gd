extends SceneTree
## 试玩版 PC 与手柄代码优化回归测试。
##
## 覆盖：摇杆径向死区与防误换带、设置改键 Esc/B 取消与 LB/RB 切页、
## 静音与恢复默认、商店/印章/结算/确认/图鉴/成就/构筑全链路焦点与手柄操作、
## 窗口失焦与手柄断连自动暂停。

const InputReaderType = preload("res://scripts/battle_input_reader.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const SettingsPanelType = preload("res://scripts/ui/settings_panel.gd")
const ConfirmType = preload("res://scripts/ui/confirm_dialog.gd")
const ResultsType = preload("res://scripts/ui/results_panel.gd")
const AchievementsType = preload("res://scripts/ui/achievements_panel.gd")
const CollectionType = preload("res://scripts/ui/story_collection_panel.gd")
const BuildOverviewType = preload("res://scripts/ui/build_overview.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const StampType = preload("res://scripts/ui/lucky_stamp_panel.gd")
const MainScene = preload("res://scenes/Main2.tscn")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_analog_stick_helpers()
	await _test_audio_mute_and_settings_panel()
	await _test_ui_focus_and_gamepad_controls()
	await _test_main_autopause_and_gamepad_overlays()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_analog_stick_helpers() -> void:
	var inside := InputReaderType.rescale_stick(Vector2(0.18, 0.10), 0.28)
	_check(inside == Vector2.ZERO, "死区内摇杆输出归零")

	var edge := InputReaderType.rescale_stick(Vector2(0.352, 0.0), 0.28)
	_check(edge.x > 0.05 and edge.x < 0.15, "刚出死区时径向重映射平滑起步（无 0->0.28 跳变）")

	var full := InputReaderType.rescale_stick(Vector2(1.0, 0.0), 0.28)
	_check(is_equal_approx(full.x, 1.0) and is_equal_approx(full.y, 0.0), "满推摇杆输出 1.0")

	_check(InputReaderType.stick_lane_intent(Vector2(0.95, 0.32), 0.28) == 0,
		"横向推摇杆带轻微向下偏移不触发误换带")
	_check(InputReaderType.stick_lane_intent(Vector2(-0.92, -0.35), 0.28) == 0,
		"横向推摇杆带轻微向上偏移不触发误换带")
	_check(InputReaderType.stick_lane_intent(Vector2(0.0, -0.60), 0.28) == -1,
		"明确向上推摇杆触发上换带")
	_check(InputReaderType.stick_lane_intent(Vector2(0.0, 0.60), 0.28) == 1,
		"明确向下推摇杆触发下换带")
	_check(InputReaderType.stick_lane_intent(Vector2(0.40, 0.65), 0.28) == 1,
		"明显斜下推摇杆允许换带")
	await process_frame


func _test_audio_mute_and_settings_panel() -> void:
	var saved_sfx := float(SettingsType.get_value("volume_sfx", 90.0))
	var saved_shake := float(SettingsType.get_value("shake_strength", 0.8))
	var saved_flash := bool(SettingsType.get_value("reduce_flash", false))
	var saved_attack := SettingsType.key_code("attack")

	SettingsType.set_value("volume_sfx", 0.0)
	SettingsType.apply_audio()
	var sfx_idx := AudioServer.get_bus_index("SFX")
	_check(sfx_idx >= 0 and AudioServer.is_bus_mute(sfx_idx), "音量为 0% 时真实静音音频总线")

	SettingsType.set_value("volume_sfx", saved_sfx)
	SettingsType.apply_audio()
	_check(not AudioServer.is_bus_mute(sfx_idx), "恢复音量后取消静音")

	var panel = SettingsPanelType.new()
	root.add_child(panel)
	await process_frame
	panel.focus_first()
	_check(panel._close_button != null and panel._close_button.has_focus(), "设置面板打开可聚焦完成按钮")

	# 模拟手柄 RB / LB 切换页签
	_check(panel._tab_container.current_tab == 0, "设置默认停在第 1 页签")
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb.pressed = true
	panel._input(rb)
	_check(panel._tab_container.current_tab == 1, "手柄 RB 切到下一页签")
	var lb := InputEventJoypadButton.new()
	lb.button_index = JOY_BUTTON_LEFT_SHOULDER
	lb.pressed = true
	panel._input(lb)
	_check(panel._tab_container.current_tab == 0, "手柄 LB 切回上一页签")

	# 改键期间按 Esc 取消改键，不得把 Esc 绑定到攻击键
	var dummy_row := PanelContainer.new()
	panel._begin_rebind("attack", dummy_row)
	_check(panel.is_rebinding(), "开始改键进入等待状态")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	panel._input(esc)
	_check(not panel.is_rebinding(), "改键期间按 Esc 取消改键")
	_check(SettingsType.key_code("attack") == saved_attack, "Esc 取消改键后原键位不变")

	# 改键期间按手柄 B 同样取消改键
	panel._begin_rebind("attack", dummy_row)
	var pad_b := InputEventJoypadButton.new()
	pad_b.button_index = JOY_BUTTON_B
	pad_b.pressed = true
	panel._input(pad_b)
	_check(not panel.is_rebinding(), "改键期间按手柄 B 取消改键")
	dummy_row.free()

	# 全部恢复默认包含震屏和减少闪光
	SettingsType.set_value("shake_strength", 0.2)
	SettingsType.set_value("reduce_flash", true)
	var scale_emitted := [false]
	panel.ui_scale_changed.connect(func(_v: float) -> void: scale_emitted[0] = true)
	panel._on_reset_all()
	_check(is_equal_approx(SettingsType.shake_strength(), 0.8), "恢复默认会重置震屏强度")
	_check(not SettingsType.reduce_flash(), "恢复默认会重置减少闪光")
	_check(bool(scale_emitted[0]), "恢复默认会广播界面缩放变更信号")

	# 恢复测试前设置，不污染本机配置
	SettingsType.set_value("shake_strength", saved_shake)
	SettingsType.set_value("reduce_flash", saved_flash)
	SettingsType.set_key_code("attack", saved_attack)
	panel.queue_free()
	await process_frame


func _test_ui_focus_and_gamepad_controls() -> void:
	# 确认弹窗：先显示再聚焦取消按钮
	var confirm = ConfirmType.new()
	confirm.visible = false
	root.add_child(confirm)
	await process_frame
	confirm.open("确认", "测试弹窗", true)
	_check(confirm.visible and confirm._cancel_button.has_focus(), "确认弹窗打开后默认焦点落在取消按钮")
	confirm.queue_free()

	# 结算面板：胜利聚焦下一关，失败聚焦重打本关
	var results = ResultsType.new()
	root.add_child(results)
	await process_frame
	results.show_result(false, {"用时": "10s"}, [])
	_check(results._retry_button != null and results._retry_button.has_focus(), "失败结算默认聚焦重打本关")
	results.show_result(true, {"用时": "10s"}, [])
	_check(results._next_button != null and results._next_button.has_focus(), "胜利结算默认聚焦下一关")
	results.queue_free()

	# 成就 / 构筑面板 focus_first
	var ach = AchievementsType.new()
	root.add_child(ach)
	await process_frame
	ach.focus_first()
	_check(ach._close_button != null and ach._close_button.has_focus(), "成就面板可聚焦关闭按钮")
	ach.queue_free()

	var build_panel = BuildOverviewType.new()
	root.add_child(build_panel)
	await process_frame
	build_panel.focus_first()
	_check(build_panel._close_button != null and build_panel._close_button.has_focus(), "构筑面板可聚焦关闭按钮")
	build_panel.queue_free()

	# 收集册：focus_first + 手柄 LB/RB 切页
	var coll = CollectionType.new()
	root.add_child(coll)
	await process_frame
	coll.set_seen(["before_1"])
	coll.focus_first()
	var card1_btn: Button = coll._cards[1]["button"]
	_check(card1_btn != null and card1_btn.has_focus(), "收集册打开优先聚焦已解锁剧情卡")
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb.pressed = true
	coll._unhandled_input(rb)
	_check(coll._active_tab == CollectionType.TAB_CODEX, "收集册手柄 RB 切到编号图鉴")
	var lb := InputEventJoypadButton.new()
	lb.button_index = JOY_BUTTON_LEFT_SHOULDER
	lb.pressed = true
	coll._unhandled_input(lb)
	_check(coll._active_tab == CollectionType.TAB_STORY, "收集册手柄 LB 切回梦境手帐")
	coll.queue_free()

	# 波间商店：打开自动聚焦可买卡，Start 可直接继续
	var shop = ShopType.new()
	root.add_child(shop)
	await process_frame
	shop.open(
		[
			{"id": "melee_damage", "name": "锋刃", "desc": "伤害+20%", "price": 5, "tier": 1},
			{"id": "dash_attack", "name": "翻滚斩", "desc": "翻滚后追击", "price": 6, "tier": 1},
			{"id": "max_hp", "name": "体力", "desc": "生命+20", "price": 7, "tier": 1},
		],
		12, [4, 4, 4], "豹子 12 点"
	)
	await process_frame
	var buy0 := shop._card_nodes[0].find_child("Buy", true, false) as Button
	_check(buy0 != null and buy0.has_focus(), "波间商店展开后自动聚焦第一张可买卡")
	var shop_closed := [false]
	shop.shop_closed.connect(func() -> void: shop_closed[0] = true)
	var pad_start := InputEventJoypadButton.new()
	pad_start.button_index = JOY_BUTTON_START
	pad_start.pressed = true
	shop._input(pad_start)
	_check(bool(shop_closed[0]) and not shop.visible, "波间商店支持手柄 Start 确认并继续")
	shop.queue_free()

	# 幸运印章：指定骰面模式下 handle_cancel 只退回选骰不关面板
	var stamp = StampType.new()
	root.add_child(stamp)
	await process_frame
	stamp.open([2, 3, 4], 2, func(v: Array) -> int: return int(v[0]) + int(v[1]) + int(v[2]), func(_c: int) -> bool: return true)
	stamp._select_die(0)
	stamp._enter_face_mode()
	_check(stamp._face_mode and stamp._face_row.visible, "印章面板进入指定骰面模式")
	var handled: bool = stamp.handle_cancel()
	_check(handled and not stamp._face_mode and stamp.visible, "指定骰面下取消只退回选骰，不关闭印章面板")
	stamp.queue_free()
	await process_frame


func _test_main_autopause_and_gamepad_overlays() -> void:
	var main = MainScene.instantiate()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	main._on_intro_finished()
	await process_frame

	# 进入战斗运行态
	main._start_level(1)
	await process_frame
	_check(main.state == main.STATE_BATTLE and not main.pause_menu.visible, "进入战斗运行态")

	# 1. 窗口失焦（Alt-Tab）自动暂停并松开蓄力
	var hero = main.realtime_battle.main_hero()
	_check(hero.has_charge_shot and main.realtime_battle.begin_charge_shot(), "蓄力开局自带解锁且可开始蓄力")
	_check(hero.is_charging(), "蓄力中状态为真")
	main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(main.pause_menu.visible, "战斗中窗口失焦自动打开暂停菜单")
	_check(main.realtime_battle.process_mode == Node.PROCESS_MODE_DISABLED, "失焦暂停冻结战斗树")
	_check(not hero.is_charging(), "暂停时自动松开蓄力状态")

	# 2. 从暂停进设置，改键期间按 Esc 不关设置
	main._open_settings()
	_check(main.settings_panel.visible, "从暂停打开设置面板")
	var row := PanelContainer.new()
	main.settings_panel._begin_rebind("attack", row)
	main._handle_cancel()
	_check(main.settings_panel.visible and not main.settings_panel.is_rebinding(),
		"设置改键期间 Esc 只取消改键，不关闭设置面板")
	row.free()
	main._handle_cancel()
	_check(not main.settings_panel.visible and main.pause_menu.visible, "再次 Esc 关闭设置回到暂停菜单")

	# 3. 恢复战斗后，手柄断连自动暂停
	main._close_pause()
	_check(not main.pause_menu.visible and main.realtime_battle.process_mode == Node.PROCESS_MODE_INHERIT,
		"关闭暂停恢复战斗")
	main._on_joy_connection_changed(0, false)
	_check(main.pause_menu.visible, "战斗中手柄断开连接自动暂停")
	main._close_pause()

	# 4. 手柄 Back / Select 键在战斗中开关构筑一览
	var pad_back := InputEventJoypadButton.new()
	pad_back.button_index = JOY_BUTTON_BACK
	pad_back.pressed = true
	main._input(pad_back)
	_check(main.build_overview.visible, "战斗中手柄 Back 键打开构筑一览")
	main._input(pad_back)
	_check(not main.build_overview.visible, "再次按手柄 Back 键关闭构筑一览")

	main.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
