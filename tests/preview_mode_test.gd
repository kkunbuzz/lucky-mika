extends SceneTree
## 选关“全关预览”模式：任意关可直接开战，跳过剧情且不写通关进度。

const MainType = preload("res://scripts/main_v2.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var main = MainType.new()
	root.add_child(main)
	await process_frame
	await process_frame
	main.save_enabled = false

	main.level_select.set_preview_mode(true)
	_check(main._preview_run, "开启全关预览会同步主流程状态")
	main._on_level_chosen(10)
	await process_frame
	_check(main.state == "battle", "预览模式直接进入战斗")
	_check(main.game.level == 10, "预览模式可直选第 10 关")
	_check(not main.story_panel.visible, "预览模式跳过未看过的关前剧情")

	var cleared_before: int = main.game.cleared_levels.size()
	main._on_battle_finished(true)
	_check(main.game.cleared_levels.size() == cleared_before,
		"预览模式胜利不写入通关进度")

	main.queue_free()
	await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
