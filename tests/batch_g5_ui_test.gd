extends SceneTree
## Batch G5 验收测试：主页去除 FIELD NOTES 徽章，通关留档页去除右侧英文行标与冗余英文副标。

const MainMenuType = preload("res://scripts/ui/main_menu.gd")
const EndingPanelType = preload("res://scripts/ui/ending_panel.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_main_menu()
	await _test_ending_credits(Vector2(1920.0, 1080.0), "100%")
	await _test_ending_credits(Vector2(1536.0, 864.0), "125%")
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _collect_visible_labels(node: Node, out: Array[String]) -> void:
	if node is Label and (node as Label).is_visible_in_tree():
		out.append((node as Label).text)
	for child in node.get_children():
		_collect_visible_labels(child, out)


func _test_main_menu() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var menu := MainMenuType.new()
	host.add_child(menu)
	await process_frame
	await process_frame
	_check(menu.find_child("FieldNotesTag", true, false) == null, "主页移除 FieldNotesTag 英文徽章")
	var labels: Array[String] = []
	_collect_visible_labels(menu, labels)
	_check(not labels.has("FIELD NOTES"), "主页不含 FIELD NOTES 文本")
	host.queue_free()
	await process_frame


func _test_ending_credits(vp_size: Vector2, tag: String) -> void:
	var host := Control.new()
	host.size = vp_size
	root.add_child(host)
	var panel := EndingPanelType.new()
	host.add_child(panel)
	await process_frame
	await process_frame
	var archive := {"date": "2079-12-24 06:12", "difficulty": "困难", "time": "24:18",
		"damage": "142", "hp": "165 / 220", "traits": "10 / 10 槽"}
	panel.start(false, archive)
	panel.set_autoplay(false)
	panel._fit_sheets()
	panel._finish_sequence_now()
	await process_frame
	var labels: Array[String] = []
	_collect_visible_labels(panel, labels)
	for banned in ["DATE", "MODE", "TIME", "HURT", "HP", "BUILD", "END", "CREDITS", "STAFF & ARCHIVE  ·  06:12 CLEAR"]:
		_check(not labels.has(banned), "%s 通关留档不含冗余英文标签 %s" % [tag, banned])
	_check(labels.has("GAME CLEAR"), "%s 通关留档保留 GAME CLEAR 状态章" % tag)
	_check(labels.has("制作人员  ·  通关留档"), "%s 通关留档页眉使用纯中文副标" % tag)
	var has_clear_archive := false
	for t in labels:
		if t.contains("CLEAR ARCHIVE"):
			has_clear_archive = true
	_check(not has_clear_archive, "%s 通关留档小字不含 CLEAR ARCHIVE" % tag)
	host.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
