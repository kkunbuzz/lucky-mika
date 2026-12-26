extends SceneTree
## 次级界面 Esc 层级回归。
#
# 跑法：
#   godot --headless --script res://tests/secondary_esc_test.gd
#
# 覆盖：弹窗 → 设置 → 成就 → 构筑 → 剧情 → 结算 → 暂停 → 战场，
# 商店层 Esc 保留；结算背后不得再开暂停。

const MainType = preload("res://scripts/main_v2.gd")

var checks := 0
var failures := 0
var _main


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_main = MainType.new()
	root.add_child(_main)
	await process_frame
	await process_frame
	_main.intro.visible = false
	_main._show_state("battle")
	await process_frame

	# 确认弹窗只吃掉自己这一层，底下的暂停仍保持。
	_main.pause_menu.visible = true
	_main.confirm_dialog.visible = true
	_main._handle_cancel()
	_check(not _main.confirm_dialog.visible and _main.pause_menu.visible,
		"Esc 先关闭确认弹窗，保留暂停层")

	# 设置从暂停打开，Esc 关闭设置后回到暂停。
	_main._settings_return_to_pause = true
	_main.settings_panel.visible = true
	_main._handle_cancel()
	_check(not _main.settings_panel.visible and _main.pause_menu.visible,
		"Esc 关闭设置后回到暂停页")

	# 暂停本身再按 Esc，回到战斗。
	_main._handle_cancel()
	_check(not _main.pause_menu.visible, "Esc 关闭暂停页")
	_check(_main.realtime_battle.process_mode == Node.PROCESS_MODE_INHERIT,
		"关闭暂停后战斗恢复处理")

	# 成就、构筑、剧情各自只关闭自己。
	_main.achievements_panel.visible = true
	_main._handle_cancel()
	_check(not _main.achievements_panel.visible, "Esc 关闭成就页")

	_main.build_overview.visible = true
	_main._handle_cancel()
	_check(not _main.build_overview.visible, "Esc 关闭构筑一览")

	_main.story_panel.visible = true
	_main._handle_cancel()
	_check(not _main.story_panel.visible, "Esc 关闭剧情页")

	# 结算层不能让暂停在背后打开，Esc 返回选关。
	_main.results_panel.visible = true
	_main._handle_cancel()
	_check(not _main.results_panel.visible and _main.state == "levels",
		"Esc 在结算页返回选关且不打开暂停")
	_check(not _main.pause_menu.visible, "结算页背后没有暂停层")

	# 商店层 Consume Esc：不关闭、不穿透到暂停。
	_main._show_state("battle")
	_main.battle_shop.visible = true
	_main._handle_cancel()
	_check(_main.battle_shop.visible and not _main.pause_menu.visible,
		"商店层 Esc 被消费，不穿透到暂停")

	_main.queue_free()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
