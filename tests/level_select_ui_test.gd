extends SceneTree
## 第 5 步选关卡：C4 纸张、10 张卡、状态与长标题。

const LevelSelectType = preload("res://scripts/ui/level_select.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var host := Control.new()
	host.size = Vector2(1920, 1080)
	root.add_child(host)
	var select = LevelSelectType.new()
	host.add_child(select)
	select.set_progress(7, [1, 2, 3, 4, 5, 6])
	await process_frame
	await process_frame

	_check(select._grid != null and select._grid.columns == 5, "选关使用 5 列手账索引")
	_check(select._cards.size() == 10, "选关保持 10 张关卡卡")
	_check(select._progress_label.text.contains("6 / 10"), "选关显示通关进度")

	var card: PanelContainer = select._cards[6]
	var hit := card.find_child("CardButton", true, false) as Button
	var title := card.find_child("ChapterTitle", true, false) as Label
	_check(title.text == "江南", "章节标题来自新剧情章节名")
	_check(hit != null and not hit.disabled, "最新解锁关卡可操作")
	_check(_style_path(card).contains("card_common"), "普通卡使用 C4 普通卡框")

	select._set_card_state(card, "hover")
	_check(_style_path(card).contains("card_common"), "hover 保持普通卡框")
	_check(card.modulate != Color.WHITE, "hover 有可见提亮")
	select._set_card_state(card, "focus")
	_check(_style_path(card).contains("card_rare"), "focus 切到金边稀有卡框")
	select._set_card_state(card, "normal")
	hit.button_down.emit()
	_check(card.scale.x < 1.0, "pressed 有轻微下压")
	hit.button_up.emit()
	_check(is_equal_approx(card.scale.x, 1.0), "pressed 松开后回弹")

	var locked: PanelContainer = select._cards[8]
	var locked_hit := locked.find_child("CardButton", true, false) as Button
	_check(locked_hit.disabled and locked_hit.focus_mode == Control.FOCUS_NONE,
		"未解锁卡禁用且不参与焦点")
	_check(_style_path(locked).contains("slot_cream"), "禁用卡使用灰奶油纸")
	_check(locked.find_child("OpenHint", true, false).visible == false,
		"禁用卡隐藏“翻开”提示")

	var preview_events := [0]
	select.preview_mode_changed.connect(func(_enabled: bool) -> void: preview_events[0] += 1)
	select.set_preview_mode(true)
	_check(select.is_preview_mode(), "全关预览模式可开启")
	_check(not locked_hit.disabled, "预览模式临时解锁所有关卡")
	_check(select._progress_label.text.contains("预览模式"), "预览模式有明确进度提示")
	_check(select._preview_button.text == "退出预览", "预览按钮切换为退出预览")
	var last_hit := select._cards[9].find_child("CardButton", true, false) as Button
	select.focus_default()
	_check(last_hit.has_focus(), "预览模式默认聚焦最后一关")
	select.set_preview_mode(false)
	_check(not select.is_preview_mode(), "全关预览模式可关闭")
	_check(locked_hit.disabled, "退出预览后恢复真实解锁状态")
	_check(preview_events[0] == 2, "预览模式开关发出两次状态变化")

	select.focus_default()
	_check(hit.has_focus(), "默认焦点落在最新解锁卡")

	select.queue_free()
	await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _style_path(card: PanelContainer) -> String:
	var style := card.get_theme_stylebox("panel") as StyleBoxTexture
	if style == null or style.texture == null:
		return ""
	return style.texture.resource_path


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
