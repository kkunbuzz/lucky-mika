extends SceneTree
## 剧情收集册：锁定/已收集状态、进度文案、点击信号与 Esc 关闭。
#
# 跑法：
#   godot --headless --script res://tests/story_collection_test.gd

const PanelType = preload("res://scripts/ui/story_collection_panel.gd")
const LibraryType = preload("res://scripts/story_library.gd")

var failures := 0
var checks := 0
var _host: Node


func _init() -> void:
	_host = Control.new()
	_host.name = "Host"
	_host.size = Vector2(1920.0, 1080.0)
	get_root().add_child(_host)
	call_deferred("_run")


func _run() -> void:
	var panel = PanelType.new()
	_host.add_child(panel)
	await process_frame
	await process_frame

	_check(panel.find_child("StoryGrid", true, false) != null, "收集册有剧情网格")
	_check(panel._cards.size() == 10, "收集册列出十页剧情")
	var grid := panel.find_child("StoryGrid", true, false) as GridContainer
	_check(grid != null and grid.columns == 5, "网格保持 5 列布局")

	# 初始全锁。
	panel.set_seen([])
	var locked_count := 0
	for level_index in range(1, 11):
		var entry: Dictionary = panel._cards[level_index]
		var hit: Button = entry["button"]
		var lock_label: Label = entry["lock"]
		var title_label: Label = entry["title"]
		if hit.disabled and lock_label.visible and title_label.text == "未收集的梦":
			locked_count += 1
	_check(locked_count == 10, "无收集记录时十页全部锁定且显示未收集")
	_check(panel._progress_label.text == "已收集 0 / 10 页", "进度文案从 0 / 10 起步")

	# 解锁两页。
	panel.set_seen(["before_1", "before_10"])
	var first: Dictionary = panel._cards[1]
	var last: Dictionary = panel._cards[10]
	var middle: Dictionary = panel._cards[5]
	_check(not (first["button"] as Button).disabled, "第 1 页解锁后可点击")
	_check(not (last["button"] as Button).disabled, "第 10 页解锁后可点击")
	_check((middle["button"] as Button).disabled, "未解锁页仍禁用")
	_check((first["lock"] as Label).visible == false, "已收集页隐藏锁定占位")
	_check(String(first["title"].text) == LibraryType.level_title(1),
		"已收集页显示章节名：%s" % LibraryType.level_title(1))
	_check(String(last["title"].text) == LibraryType.level_title(10),
		"已收集页显示章节名：%s" % LibraryType.level_title(10))
	_check(panel._progress_label.text == "已收集 2 / 10 页", "进度更新为 2 / 10")

	# 点击信号：已解锁发对应 story_id，锁定页不发。
	var picked: Array[String] = []
	panel.story_chosen.connect(func(story_id: String) -> void: picked.append(story_id))
	(first["button"] as Button).emit_signal("pressed")
	_check(picked.size() == 1 and picked[0] == "before_1", "点击第 1 页请求重读 before_1")
	# 禁用按钮在真实输入下吞掉点击（emit_signal 会绕过禁用态，故只校验禁用属性）。
	_check((middle["button"] as Button).disabled, "锁定页按钮保持禁用，玩家点不开")
	(last["button"] as Button).emit_signal("pressed")
	_check(picked.size() == 2 and picked[1] == "before_10", "点击第 10 页请求重读 before_10")

	# 关闭按钮与 closed 信号。
	var closed: Array = []
	panel.closed.connect(func() -> void: closed.append(1))
	var close_hit := _find_button_by_text(panel, "合上册子")
	_check(close_hit != null, "面板提供合上册子按钮")
	if close_hit != null:
		close_hit.emit_signal("pressed")
	_check(closed.size() == 1, "合上册子按钮发出 closed")

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _find_button_by_text(root: Node, text_value: String) -> Button:
	for node in root.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == text_value:
			return button
	return null


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
