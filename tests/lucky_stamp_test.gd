extends SceneTree
## 幸运印章（Lucky Stamp）无头测试。
#
# 跑法：
#   godot --headless --script res://tests/lucky_stamp_test.gd
#
# 覆盖：获取上限、每波触发去重、无伤清波、跨波保留、3 枚封顶、
#       1 枚重掷、2 枚改面、预览点数、不能重复消费、0 印章跳过、
#       商店余额显示、1280/1920 布局。

const BattleLuckType = preload("res://scripts/battle_luck.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")
const PanelType = preload("res://scripts/ui/lucky_stamp_panel.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const MainType = preload("res://scripts/main_v2.gd")
const DiceType = preload("res://scripts/dice_v2.gd")

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_award_rules()
	_test_wave_caps_and_retention()
	_test_combo_event()
	await _test_panel_spend_and_preview()
	await _test_panel_insufficient_and_single_spend()
	_test_shop_stamp_line()
	await _test_main_flow()
	await _test_layout()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _points(faces: Array) -> int:
	var dice := DiceType.new()
	var sorted := faces.duplicate()
	sorted.sort()
	sorted.reverse()
	var top: Array = sorted.slice(0, mini(3, sorted.size()))
	return int(dice.evaluate(top).get("points", 0))


# ── 获取规则：三种来源、每波最多 2 枚 ─────────────────────────────

func _test_award_rules() -> void:
	var luck = BattleLuckType.new()
	luck.reset_run()
	_check(luck.stamps == 0, "新局印章从 0 开始")
	_check(luck.award_perfect_dodge(), "完美闪避获得 1 枚")
	_check(luck.stamps == 1, "闪避后持有 1 枚")
	_check(not luck.award_perfect_dodge(), "同一波第二次完美闪避不重复给")
	_check(luck.stamps == 1, "第二次闪避不改变余额")
	_check(luck.award_combo_milestone(), "20 连击获得 1 枚")
	_check(luck.stamps == 2, "闪避 + 连击 = 2 枚")
	_check(not luck.award_clean_wave(), "本波已达 2 枚上限，无伤清波不再给")
	_check(luck.stamps == 2, "每波 2 枚上限生效")

	luck.reset_wave()
	_check(luck.stamps == 2, "换波后印章仍保留")
	luck.wave_damage = 0
	_check(luck.award_clean_wave(), "下一波无伤清波获得 1 枚")
	_check(luck.stamps == 3, "跨波累计到 3 枚")
	luck.reset_wave()
	_check(not luck.award_perfect_dodge(), "持有 3 枚封顶后不再获得")
	_check(luck.stamps == 3, "封顶后余额不变")

	# 有伤的一波不算无伤。
	var hurt = BattleLuckType.new()
	hurt.reset_run()
	hurt.wave_damage = 7
	_check(not hurt.award_clean_wave(), "本波受过伤不算无伤清波")
	_check(hurt.stamps == 0, "有伤不产印章")
	hurt.reset_wave()
	hurt.wave_damage = 0
	_check(hurt.award_clean_wave(), "下一波无伤可以拿")


func _test_wave_caps_and_retention() -> void:
	var luck = BattleLuckType.new()
	luck.reset_run()
	# 三种来源都触发，但每波只发 2 枚。
	_check(luck.award_perfect_dodge(), "波内来源 1：闪避")
	_check(luck.award_combo_milestone(), "波内来源 2：连击")
	_check(not luck.award_clean_wave(), "波内来源 3 被每波 2 枚上限挡住")
	_check(luck.stamps_awarded_this_wave == 2, "本波已发 2 枚")
	luck.reset_wave()
	_check(luck.stamps_awarded_this_wave == 0, "换波清空本波发放计数")
	_check(luck.stamps == 2, "换波不清空持有")
	_check(luck.award_clean_wave(), "新波可以继续拿")
	_check(luck.stamps == 3, "跨波保留并叠加")
	# 三枚封顶后，即使新波也只返回 false。
	luck.reset_wave()
	var before: int = luck.stamps
	_check(not luck.award_perfect_dodge(), "封顶后闪避不给")
	_check(not luck.award_combo_milestone(), "封顶后连击不给")
	_check(not luck.award_clean_wave(), "封顶后无伤清波不给")
	_check(luck.stamps == before, "封顶后余额保持不变")


# ── 战斗事件接线：20 连击真的会触发印章与盖章 HUD ────────────────

func _test_combo_event() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.set_process(false)
	battle.restart()
	battle._add_combo(19)
	_check(battle.stamp_count() == 0, "19 连击还不给印章")
	battle._add_combo(1)
	_check(battle.stamp_count() == 1, "到 20 连击获得 1 枚")
	_check(battle._hud._stamp_feed.visible, "获得印章时 HUD 出现短促盖章")
	battle._add_combo(5)
	_check(battle.stamp_count() == 1, "同一波继续连击不重复给")
	battle.restart()
	_check(battle.stamp_count() == 0, "重开一局清空印章")
	battle.queue_free()


# ── 面板：1 枚重掷、2 枚改面、预览点数、同步真实钱包 ─────────────

func _test_panel_spend_and_preview() -> void:
	var panel = PanelType.new()
	root.add_child(panel)
	panel.size = Vector2(1280.0, 720.0)
	var wallet := {"stamps": 3}
	var spend := func(cost: int) -> bool:
		if int(wallet["stamps"]) < cost:
			return false
		wallet["stamps"] = int(wallet["stamps"]) - cost
		return true
	panel.open([1, 2, 3], int(wallet["stamps"]), _points, spend)
	await process_frame
	await process_frame
	_check(panel.visible, "有印章时面板打开")
	_check(panel._keep_button.has_focus(), "默认焦点在保留印章")

	# 预览点数：三同 6 明显高于蛇眼 1/1/1。
	_check(panel._points_of([6, 6, 6]) == 24, "预览计算复用 evaluate：三同 6 = 24")
	_check(panel._points_of([1, 1, 1]) == 0, "预览计算保留蛇眼作废规则")

	panel._select_die(0)
	_check(panel._selected == 0, "可以点选第 1 颗骰")
	panel.force_next_roll = 6
	panel._do_reroll()
	_check(int(panel.faces[0]) == 6, "1 枚印章把第 1 颗重掷成 6")
	_check(panel.stamps == 2 and int(wallet["stamps"]) == 2, "重掷扣 1 印章并同步真实钱包")
	_check(String(panel._preview_label.text).contains("当前"), "重掷后显示新点数")

	# 指定骰面：先把第 2 颗改成 6，形成双 6。
	panel._select_die(1)
	panel._enter_face_mode()
	_check(panel._face_mode and panel._face_row.visible, "指定骰面展开 1-6")
	panel._preview_face_at(6)
	_check(String(panel._preview_label.text).contains("预计"), "指定骰面前实时显示预计点数")
	panel._apply_face(6)
	_check(int(panel.faces[1]) == 6, "2 枚印章把第 2 颗指定为 6")
	_check(panel.stamps == 0 and int(wallet["stamps"]) == 0, "改面扣 2 印章并同步真实钱包")
	_check(not panel._face_mode, "改面后退出骰面选择")

	var emitted := {"count": 0, "faces": [], "stamps": -1}
	panel.finished.connect(func(faces: Array, stamps_left: int) -> void:
		emitted["count"] = int(emitted["count"]) + 1
		emitted["faces"] = faces
		emitted["stamps"] = stamps_left)
	panel._keep_stamps()
	_check(not panel.visible and int(emitted["count"]) == 1, "保留印章关闭面板且只发一次完成信号")
	_check(int(emitted["stamps"]) == 0, "关闭时带回剩余印章 0")
	panel._keep_stamps()
	_check(int(emitted["count"]) == 1, "重复点保留不会重复结算")
	panel.queue_free()


func _test_panel_insufficient_and_single_spend() -> void:
	var panel = PanelType.new()
	root.add_child(panel)
	panel.size = Vector2(1280.0, 720.0)
	panel.open([2, 3, 4], 1, _points)
	await process_frame
	panel._select_die(0)
	panel.force_next_roll = 5
	panel._do_reroll()
	_check(int(panel.faces[0]) == 5 and panel.stamps == 0, "1 枚印章足够重掷一次")
	var face_after := int(panel.faces[0])
	panel._do_reroll()
	_check(int(panel.faces[0]) == face_after and panel.stamps == 0, "0 印章时不能再次重掷")
	panel._enter_face_mode()
	_check(not panel._face_mode, "0 印章时不能进入指定骰面")

	# 2 枚改面后不能重复改同一颗。
	panel.open([2, 3, 4], 2, _points)
	await process_frame
	panel._select_die(0)
	panel._enter_face_mode()
	panel._apply_face(5)
	_check(int(panel.faces[0]) == 5 and panel.stamps == 0, "2 枚印章改面成功")
	panel._apply_face(6)
	_check(int(panel.faces[0]) == 5, "改面后重复点击不会再次改面")

	# 真实钱包拒绝消费时，面板也不改骰面。
	var deny := func(_cost: int) -> bool:
		return false
	panel.open([2, 3, 4], 2, _points, deny)
	await process_frame
	panel._select_die(0)
	panel.force_next_roll = 6
	panel._do_reroll()
	_check(int(panel.faces[0]) == 2 and panel.stamps == 2, "钱包拒绝时不改骰面、不扣面板余额")
	panel.queue_free()


# ── 商店：幸运明细旁显示剩余印章 ─────────────────────────────────

func _test_shop_stamp_line() -> void:
	var shop = ShopType.new()
	root.add_child(shop)
	shop.size = Vector2(1280.0, 720.0)
	shop.open([], 9, [6, 5, 4], "测试骰面", 0, {}, Callable(), 2)
	var line: Label = shop.find_child("StampLine", true, false)
	_check(line != null, "商店有印章余额行")
	_check(line != null and line.text.contains("2"), "商店显示剩余印章 2")
	shop.open([], 9, [6, 5, 4], "测试骰面", 0, {}, Callable(), 0)
	_check(line != null and line.text.contains("0"), "商店显示 0 印章")
	_check(shop._luck_strip.visible, "没有幸运明细时印章行仍然可见")
	shop.queue_free()


# ── 主流程：印章面板 → 商店；0 印章跳过；防重复结算 ───────────────

func _test_main_flow() -> void:
	var main = MainType.new()
	root.add_child(main)
	await process_frame
	await process_frame
	var rtb = main.realtime_battle
	_check(main.lucky_stamp_panel != null, "main_v2 建好了印章面板")
	# 用真实事件拿 2 枚：完美闪避 + 20 连击。
	_check(rtb._luck.award_perfect_dodge(), "主流程前置：闪避给 1 枚")
	rtb._add_combo(20)
	_check(rtb.stamp_count() == 2, "主流程前置：持有 2 枚")
	main._on_battle_wave_cleared(0, false)
	_check(main.lucky_stamp_panel.visible, "有印章时先弹印章面板")
	_check(not main.battle_shop.visible, "印章面板打开时商店不抢焦点")
	_check(main.lucky_stamp_panel.stamps == 2, "面板读到 2 枚印章")
	# 重复发波末事件不应重复弹/重复发。
	main._on_battle_wave_cleared(0, false)
	_check(main.lucky_stamp_panel.stamps == 2, "重复波末事件不重复发印章")

	# 在面板里花 1 枚重掷，再保留。
	main.lucky_stamp_panel._select_die(0)
	main.lucky_stamp_panel.force_next_roll = 6
	main.lucky_stamp_panel._do_reroll()
	_check(rtb.stamp_count() == 1, "面板消费同步到战场状态")
	main.lucky_stamp_panel._keep_stamps()
	await process_frame
	_check(not main.lucky_stamp_panel.visible, "保留后面板关闭")
	_check(main.battle_shop.visible, "面板关闭后进入商店")
	var line: Label = main.battle_shop.find_child("StampLine", true, false)
	_check(line != null and line.text.contains("1"), "商店显示剩余 1 枚印章")
	# 商店已开时再来波末事件不应重开。
	main._on_battle_wave_cleared(0, false)
	_check(main.battle_shop.visible, "商店打开时重复波末事件被忽略")
	main.queue_free()
	await process_frame

	# 0 印章：不弹空窗，直接进商店。
	var main2 = MainType.new()
	root.add_child(main2)
	await process_frame
	await process_frame
	main2.realtime_battle._luck.reset_run()
	main2._on_battle_wave_cleared(0, false)
	_check(not main2.lucky_stamp_panel.visible, "0 印章不弹印章面板")
	_check(main2.battle_shop.visible, "0 印章直接进商店")
	main2.queue_free()
	await process_frame


# ── 布局：1280×720 与 1920×1080 不越界 ───────────────────────────

func _test_layout() -> void:
	for target in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var panel = PanelType.new()
		root.add_child(panel)
		panel.size = Vector2(target)
		panel.open([6, 5, 4, 3, 2], 3, _points)
		await process_frame
		await process_frame
		panel._fit_shell_to_viewport()
		var shell_rect: Rect2 = panel._shell.get_global_rect()
		_check(shell_rect.position.x >= -1.0 and shell_rect.position.y >= -1.0,
			"%s 印章纸左上不越界" % target)
		_check(shell_rect.end.x <= target.x + 1.0 and shell_rect.end.y <= target.y + 1.0,
			"%s 印章纸右下不越界" % target)
		var keep_rect: Rect2 = panel._keep_button.get_global_rect()
		_check(keep_rect.end.x <= target.x and keep_rect.end.y <= target.y,
			"%s 保留印章按钮在画布内" % target)
		_check(keep_rect.position.x >= shell_rect.position.x - 1.0
			and keep_rect.end.x <= shell_rect.end.x + 1.0
			and keep_rect.position.y >= shell_rect.position.y - 1.0
			and keep_rect.end.y <= shell_rect.end.y + 1.0,
			"%s 保留印章按钮在纸内" % target)
		var dice_rect: Rect2 = panel._dice_row.get_global_rect()
		_check(dice_rect.size.x > 0.0 and dice_rect.end.x <= target.x,
			"%s 骰子行在画布内" % target)
		_check(dice_rect.position.y >= shell_rect.position.y - 1.0
			and dice_rect.end.y <= shell_rect.end.y + 1.0,
			"%s 骰子行在纸内" % target)
		# 展开 1-6 骰面后，整张纸仍要把「保留」按钮包住。
		panel._select_die(0)
		panel._enter_face_mode()
		await process_frame
		await process_frame
		shell_rect = panel._shell.get_global_rect()
		keep_rect = panel._keep_button.get_global_rect()
		_check(keep_rect.end.y <= shell_rect.end.y + 1.0,
			"%s 展开骰面后保留按钮仍在纸内" % target)
		panel.queue_free()

		var shop = ShopType.new()
		root.add_child(shop)
		shop.size = Vector2(target)
		shop.open([], 9, [6, 5, 4], "测试骰面", 30, {"combo": 10}, Callable(), 2)
		await process_frame
		await process_frame
		shop._fit_shell_to_viewport()
		var shop_rect: Rect2 = shop._shell.get_global_rect()
		_check(shop_rect.position.x >= -1.0 and shop_rect.position.y >= -1.0,
			"%s 商店纸左上不越界" % target)
		_check(shop_rect.end.x <= target.x + 1.0 and shop_rect.end.y <= target.y + 1.0,
			"%s 商店纸右下不越界" % target)
		shop.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
