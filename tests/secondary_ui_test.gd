extends SceneTree
## C4 次级界面布局与状态回归。
#
# 跑法：
#   godot --headless --script res://tests/secondary_ui_test.gd
#
# 覆盖：暂停/设置四页/结算胜负/构筑/成就/剧情/确认弹窗的 C4 主题、
# 1920×1080 内的纸张边界、动态文字与按钮状态；不读图片。

const PauseType = preload("res://scripts/ui/pause_menu.gd")
const SettingsType = preload("res://scripts/ui/settings_panel.gd")
const ResultsType = preload("res://scripts/ui/results_panel.gd")
const BuildType = preload("res://scripts/ui/build_overview.gd")
const AchievementsType = preload("res://scripts/ui/achievements_panel.gd")
const StoryType = preload("res://scripts/ui/story_panel.gd")
const ConfirmType = preload("res://scripts/ui/confirm_dialog.gd")

var checks := 0
var failures := 0
var _host: Control


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_host = Control.new()
	_host.size = Vector2(1920, 1080)
	root.add_child(_host)

	await _test_pause()
	await _test_settings()
	await _test_results()
	await _test_build()
	await _test_achievements()
	await _test_story()
	await _test_confirm()

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _mount(panel: Control) -> void:
	_host.add_child(panel)
	await process_frame
	await process_frame


func _unmount(panel: Control) -> void:
	panel.queue_free()
	await process_frame


func _sheet_rect(panel: Control, sheet_name: String = "JournalSheet") -> Control:
	return panel.find_child(sheet_name, true, false) as Control


func _check_sheet_inside(panel: Control, sheet_name: String = "JournalSheet") -> void:
	var sheet := _sheet_rect(panel, sheet_name)
	_check(sheet != null, "%s 有手帐纸张" % panel.name)
	if sheet == null:
		return
	var rect := Rect2(sheet.position, sheet.size)
	_check(rect.position.x >= -1.0 and rect.position.y >= -1.0
		and rect.end.x <= 1920.0 + 1.0 and rect.end.y <= 1080.0 + 1.0,
		"%s 纸张完整落在 1920×1080 内" % panel.name)


func _check_c4_button(button: Button, label: String) -> void:
	_check(button != null and button.focus_mode == Control.FOCUS_ALL,
		"%s 可聚焦" % label)
	if button == null:
		return
	var normal := button.get_theme_stylebox("normal") as StyleBoxTexture
	_check(normal != null and normal.texture != null,
		"%s 使用 C4 贴图按钮" % label)


func _test_pause() -> void:
	var panel = PauseType.new()
	panel.name = "PauseTest"
	await _mount(panel)
	panel.set_context(7, "hard", 8, 2, 3)
	_check(panel._level_label.text.contains("07") and panel._level_label.text.contains("2/3"),
		"暂停页显示关卡与波次")
	_check(panel._difficulty_label.text.contains("困难"), "暂停页显示当前难度")
	_check(panel._build_label.text.contains("8"), "暂停页显示本局词条数")
	_check_c4_button(panel._first_button, "继续战斗按钮")
	_check_sheet_inside(panel)
	_check_text_fits(panel, "暂停页")
	await _unmount(panel)


func _test_settings() -> void:
	var panel = SettingsType.new()
	panel.name = "SettingsTest"
	await _mount(panel)
	_check(panel._tab_container.get_tab_count() == 4, "设置固定四页")
	_check(panel._scale_buttons.size() == 3, "界面缩放提供 75 / 100 / 125 三档")
	var expected := ["画面", "音频", "按键", "辅助"]
	for index in range(4):
		_check(panel._tab_container.get_tab_title(index) == expected[index],
			"设置第 %d 页为 %s" % [index + 1, expected[index]])
		panel._tab_container.current_tab = index
		await process_frame
		var page: Control = panel._tab_container.get_tab_control(index)
		_check(page != null and page.get_combined_minimum_size().y <= page.size.y + 4.0,
			"设置%s页内容未被纵向裁切" % expected[index])
		_check_settings_rows(page, expected[index])
	_check_sheet_inside(panel)
	var sheet: Control = panel.find_child("JournalSheet", true, false)
	if sheet != null:
		var sheet_rect := sheet.get_global_rect().grow(2.0)
		for row_node in panel.find_children("*", "PanelContainer", true, false):
			var row := row_node as PanelContainer
			if row == null or not row.is_visible_in_tree() or row == sheet.find_child("Paper", true, false):
				continue
			_check(sheet_rect.encloses(row.get_global_rect()),
				"设置控件行留在手账纸张内：%s" % row.get_parent().name)
	_check_text_fits(panel, "设置页")
	await _unmount(panel)


func _test_results() -> void:
	var panel = ResultsType.new()
	panel.name = "ResultsTest"
	await _mount(panel)
	panel.show_result(true,
		{"用时": "01:24", "受到伤害": "12", "剩余生命": "48 / 60", "词条": "8", "难度": "困难"},
		["初战告捷", "挑战者"])
	_check(panel._title.text == "关卡完成", "胜利结算标题正确")
	_check(panel._next_button.visible and not panel._levels_button.visible,
		"胜利时显示下一关、隐藏返回选关")
	_check(panel._stats_column.get_child_count() == 5, "结算展示五项战绩")
	_check(panel._achievements_column.get_child_count() == 2, "结算列出两项新成就")
	_check_sheet_inside(panel)
	_check_text_fits(panel, "胜利结算")
	panel.show_result(false,
		{"用时": "00:51", "受到伤害": "60", "剩余生命": "0 / 60", "词条": "4", "难度": "困难"}, [])
	_check(panel._title.text == "挑战失败", "失败结算标题正确")
	_check(not panel._next_button.visible and panel._levels_button.visible,
		"失败时隐藏下一关、显示返回选关")
	_check_text_fits(panel, "失败结算")
	await _unmount(panel)


func _test_build() -> void:
	var panel = BuildType.new()
	panel.name = "BuildTest"
	await _mount(panel)
	var ids := ["melee_damage", "melee_speed", "max_hp", "summon_cat",
		"dash_shield", "crit_damage", "kill_shield", "heavy_damage"]
	panel.set_build(ids, 48, 60)
	_check(panel._list.get_child_count() == ids.size(), "构筑一览列出全部 8 个词条")
	_check(panel._hint.text.contains("8 个词条"), "构筑一览页脚显示总数")
	_check_sheet_inside(panel)
	_check_text_fits(panel, "构筑一览")
	await _unmount(panel)


func _test_achievements() -> void:
	var panel = AchievementsType.new()
	panel.name = "AchievementsTest"
	await _mount(panel)
	panel.set_unlocked(["first_clear", "swift"])
	_check(panel._list.get_child_count() == 1, "成就分为三栏容器")
	var columns := panel._list.get_child(0) as HBoxContainer
	_check(columns != null and columns.get_child_count() == 3, "成就展示战斗/收集/挑战三组")
	_check(panel._progress_label.text.contains("2 / 12"), "成就进度显示 2 / 12")
	_check_sheet_inside(panel)
	_check_text_fits(panel, "成就页")
	await _unmount(panel)


func _test_story() -> void:
	var panel = StoryType.new()
	panel.name = "StoryTest"
	await _mount(panel)
	for level_index in range(1, 11):
		panel.open("before_%d" % level_index)
		await process_frame
		_check(panel.visible and panel._mika_body.visible and panel._mika_body.text != "",
			"剧情页 L%d 米卡纸正文可见可读" % level_index)
		_check(panel._system_body.visible and panel._system_body.text != "",
			"剧情页 L%d 系统纸正文可见可读" % level_index)
		_check(panel._image.visible, "剧情页 L%d 插图槽显示正式插画" % level_index)
		_check(panel._page_badge.get_child(0).text.contains("01"), "剧情页 L%d 显示页码徽章" % level_index)
		_check_sheet_inside(panel, "StorySheet")
		_check_text_fits(panel, "剧情页 L%d" % level_index)
	await _unmount(panel)


func _test_confirm() -> void:
	var panel = ConfirmType.new()
	panel.name = "ConfirmTest"
	await _mount(panel)
	panel.open("返回主菜单？", "本局未保存的战斗进度会丢失。", true)
	_check(panel._title_label.text == "返回主菜单？", "确认弹窗显示实际操作标题")
	_check(panel._message_label.text.contains("进度"), "确认弹窗显示危险说明")
	_check(panel._confirm_button.text == "确认", "危险确认使用确认文案")
	_check_sheet_inside(panel)
	_check_text_fits(panel, "确认弹窗")
	await _unmount(panel)


func _check_settings_rows(page: Control, tab_name: String) -> void:
	for slot_node in page.find_children("ControlSlot", "HBoxContainer", true, false):
		var slot := slot_node as HBoxContainer
		if slot == null or not slot.is_visible_in_tree():
			continue
		var row := slot.get_parent()
		var title_label: Label = null
		for child in row.get_children():
			if child is Label:
				title_label = child as Label
				break
		if title_label != null:
			_check(title_label.get_global_rect().end.x <= slot.get_global_rect().position.x + 1.0,
				"设置%s页控件槽不遮挡标题「%s」" % [tab_name, title_label.text])
		var slot_rect := slot.get_global_rect().grow(2.0)
		for control in slot.get_children():
			if control is Control and control.is_visible_in_tree():
				_check(slot_rect.encloses((control as Control).get_global_rect()),
					"设置%s页「%s」控件留在槽内" % [tab_name, control.name])


func _check_text_fits(panel: Control, label: String) -> void:
	var overflow: Array[String] = []
	for node in panel.find_children("*", "Label", true, false):
		var text_node := node as Label
		if text_node == null or not text_node.is_visible_in_tree():
			continue
		var minimum := text_node.get_combined_minimum_size()
		if minimum.x > text_node.size.x + 10.0 or minimum.y > text_node.size.y + 10.0:
			overflow.append(text_node.text.left(12))
	_check(overflow.is_empty(), "%s 无运行时文字裁切%s" % [label,
		"" if overflow.is_empty() else "：" + ", ".join(overflow)])


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
