extends SceneTree
## Batch G1 验收测试：全 UI 胶带数量 <= 2、无冗余英文角标、无内层虚线缝线、设置页紧凑四页签。

const MainMenuType = preload("res://scripts/ui/main_menu.gd")
const PauseType = preload("res://scripts/ui/pause_menu.gd")
const ConfirmType = preload("res://scripts/ui/confirm_dialog.gd")
const SettingsType = preload("res://scripts/ui/settings_panel.gd")
const BuildType = preload("res://scripts/ui/build_overview.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const StoryCollectionType = preload("res://scripts/ui/story_collection_panel.gd")
const AchievementsType = preload("res://scripts/ui/achievements_panel.gd")
const ResultsType = preload("res://scripts/ui/results_panel.gd")
const TapeType = preload("res://scripts/ui/journal_tape.gd")
const StitchType = preload("res://scripts/ui/journal_stitch_overlay.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")

var checks := 0
var failures := 0
var _host: Control = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_host = Control.new()
	_host.size = Vector2(1920.0, 1080.0)
	root.add_child(_host)
	await process_frame

	await _test_main_menu()
	await _test_pause_and_confirm()
	await _test_confirm_dialog()
	await _test_settings()
	await _test_battle_shop()
	await _test_level_select()
	await _test_results()
	await _test_build_overview()
	await _test_story_collection()
	await _test_achievements()

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _mount(panel: Control) -> void:
	_host.add_child(panel)
	await process_frame
	await process_frame


func _unmount(panel: Control) -> void:
	if panel != null and is_instance_valid(panel):
		panel.queue_free()
	await process_frame


func _count_visible_tapes(node: Node) -> int:
	var count := 0
	if node is Control and node.get_script() == TapeType and (node as Control).is_visible_in_tree():
		count += 1
	for child in node.get_children():
		count += _count_visible_tapes(child)
	return count


func _collect_visible_labels(node: Node, out: Array[String]) -> void:
	if node is Label and (node as Label).is_visible_in_tree():
		out.append((node as Label).text)
	for child in node.get_children():
		_collect_visible_labels(child, out)


func _has_stitch_child(node: Node) -> bool:
	for child in node.get_children():
		if child.get_script() == StitchType:
			return true
		if _has_stitch_child(child):
			return true
	return false


func _check_badge_text_fits(root_node: Node, screen_name: String) -> void:
	var checked := 0
	var overflows: Array[String] = []
	for node in root_node.find_children("*", "PanelContainer", true, false):
		var badge := node as PanelContainer
		if badge == null or not badge.is_visible_in_tree():
			continue
		if not bool(badge.get_meta("is_journal_badge", false)):
			continue
		var style := badge.get_theme_stylebox("panel") as StyleBoxTexture
		var label := badge.get_child(0) as Label if badge.get_child_count() > 0 else null
		if style == null or label == null:
			continue
		checked += 1
		var inner_w := badge.size.x - style.content_margin_left - style.content_margin_right
		var text_w := label.get_combined_minimum_size().x
		if style.content_margin_left < 12.0 or style.content_margin_right < 12.0 or text_w > inner_w + 1.0:
			overflows.append("%s(text=%.1f,inner=%.1f,pad=%.0f/%.0f)" % [
				label.text, text_w, inner_w, style.content_margin_left, style.content_margin_right
			])
	if checked > 0:
		_check(overflows.is_empty(), "%s 全部 %d 枚徽章文字未超出可用宽度%s" % [
			screen_name, checked, "" if overflows.is_empty() else "：" + ", ".join(overflows)
		])


func _test_main_menu() -> void:
	var panel := MainMenuType.new()
	await _mount(panel)
	var tapes := _count_visible_tapes(panel)
	_check(tapes <= 2, "主菜单可见胶带 <= 2（实际 %d）" % tapes)
	var button_stitches := 0
	for btn in panel.find_children("*", "Button", true, false):
		if _has_stitch_child(btn):
			button_stitches += 1
	_check(button_stitches == 0, "主菜单按钮内层虚线已清空（实际 %d）" % button_stitches)
	await _unmount(panel)


func _test_pause_and_confirm() -> void:
	var panel := PauseType.new()
	await _mount(panel)
	panel.set_context(7, "hard", 8, 2, 3)
	await process_frame
	var tapes := _count_visible_tapes(panel)
	_check(tapes <= 2, "暂停页可见胶带 <= 2（实际 %d）" % tapes)
	var labels: Array[String] = []
	_collect_visible_labels(panel, labels)
	_check(not labels.has("FIELD NOTE"), "暂停页移除 FIELD NOTE 角标")
	_check(labels.has("PAUSED"), "暂停页保留 PAUSED 角标")
	_check(not labels.has("PAUSED  ·  战斗暂记"), "暂停页页眉不再重复 PAUSED")
	_check_badge_text_fits(panel, "暂停页")

	panel._open_confirm("restart", "重打本关？", "确定重打本关吗？")
	await process_frame
	var stacked_tapes := _count_visible_tapes(panel)
	_check(stacked_tapes <= 2, "暂停页+二次确认叠层可见胶带 <= 2（实际 %d）" % stacked_tapes)
	var confirm_labels: Array[String] = []
	_collect_visible_labels(panel._confirm_overlay, confirm_labels)
	_check(not confirm_labels.has("CHECK"), "暂停页二次确认移除 CHECK 角标")
	await _unmount(panel)


func _test_confirm_dialog() -> void:
	var panel := ConfirmType.new()
	await _mount(panel)
	panel.open("返回主菜单？", "未保存进度将丢失。", true)
	await process_frame
	var tapes := _count_visible_tapes(panel)
	_check(tapes == 0, "独立确认弹窗不额外贴胶带（实际 %d）" % tapes)
	var labels: Array[String] = []
	_collect_visible_labels(panel, labels)
	_check(not labels.has("CHECK"), "独立确认弹窗移除 CHECK 角标")
	await _unmount(panel)


func _test_settings() -> void:
	var panel := SettingsType.new()
	await _mount(panel)
	var tapes := _count_visible_tapes(panel)
	_check(tapes <= 2, "设置页可见胶带 <= 2（实际 %d）" % tapes)
	_check(panel._tab_container.get_tab_count() == 4, "设置页保留 4 个页签")
	var sheet := panel.find_child("JournalSheet", true, false) as Control
	_check(sheet != null and sheet.size.y < 680.0,
		"设置页手账纸高度已收紧（实际 %.1f）" % (sheet.size.y if sheet != null else -1.0))

	var banned := ["VIEW", "ON/OFF", "AUDIO", "TOUCH", "ASSIST", "NOTE", "KEY"]
	for idx in range(4):
		panel._tab_container.current_tab = idx
		await process_frame
		var page := panel._tab_container.get_tab_control(idx)
		var min_y := page.get_combined_minimum_size().y
		_check(min_y <= page.size.y + 4.0,
			"设置第 %d 页内容不裁切（min=%.1f <= size=%.1f）" % [idx, min_y, page.size.y])
		if sheet != null and panel._close_button != null:
			_check(sheet.get_global_rect().grow(2.0).encloses(panel._close_button.get_global_rect()),
				"设置第 %d 页底栏完成按钮留在纸张内" % idx)
		var labels: Array[String] = []
		_collect_visible_labels(panel, labels)
		for tag in banned:
			_check(not labels.has(tag), "设置第 %d 页不含英文行标 %s" % [idx, tag])
		_check(labels.has("PC") or labels.has("WEB"), "设置第 %d 页保留页眉平台徽章" % idx)
	_check_badge_text_fits(panel, "设置页")
	await _unmount(panel)


func _test_battle_shop() -> void:
	var panel := ShopType.new()
	await _mount(panel)
	var sample_cards := [
		TraitsType.card_by_id("melee_damage"),
		TraitsType.card_by_id("summon_cat"),
		TraitsType.card_by_id("crit_damage"),
	]
	sample_cards[2] = sample_cards[2].duplicate(true)
	sample_cards[2]["tier"] = 3
	panel.open(sample_cards, 14, [6, 5, 3], "大吉", 84, {"combo": 30, "combo_score": 55, "speed_score": 12},
		Callable(), 10, ["melee_damage"], 0, "simple")
	await process_frame
	var tapes := _count_visible_tapes(panel)
	_check(tapes <= 2, "商店可见胶带 <= 2（实际 %d）" % tapes)
	_check(panel.find_child("CardStitch", true, false) == null, "商店词条卡移除 CardStitch 内虚线")
	_check(panel.find_child("RareBorder", true, false) == null, "商店稀有卡移除叠加 RareBorder")
	_check(not _has_stitch_child(panel._reroll_button), "商店刷新按钮移除内虚线")
	_check(not _has_stitch_child(panel._continue_button), "商店继续按钮移除内虚线")
	var labels: Array[String] = []
	_collect_visible_labels(panel, labels)
	_check(not labels.has("LUCK"), "商店移除 LUCK 英文角标")
	_check(not labels.has("幸运值"), "商店移除重复的「幸运值」徽章")
	_check_badge_text_fits(panel, "商店")
	await _unmount(panel)


func _test_level_select() -> void:
	var panel := LevelSelectType.new()
	await _mount(panel)
	panel.set_progress(7, [1, 2, 3, 4, 5, 6])
	await process_frame
	var tapes := _count_visible_tapes(panel)
	_check(tapes <= 2, "选关页可见胶带 <= 2（实际 %d）" % tapes)
	var labels: Array[String] = []
	_collect_visible_labels(panel, labels)
	_check(not labels.has("DREAM LOG"), "选关页移除 DREAM LOG 英文角标")
	await _unmount(panel)


func _test_results() -> void:
	var panel := ResultsType.new()
	await _mount(panel)
	panel.show_result(
		true,
		{"用时": "01:24", "受到伤害": "12", "最高连击": "42", "剩余生命": "48 / 60", "词条": "8", "难度": "困难"},
		["初战告捷"],
		false,
		{"rank": "S", "new_best": true},
		false
	)
	await process_frame
	var tapes := _count_visible_tapes(panel)
	_check(tapes <= 2, "结算页可见胶带 <= 2（实际 %d）" % tapes)
	var labels: Array[String] = []
	_collect_visible_labels(panel, labels)
	for tag in ["NEW STAMPS", "TIME", "HURT", "COMBO", "HP", "BUILD", "MODE", "NOTE", "STAR"]:
		_check(not labels.has(tag), "结算页不含英文角标 %s" % tag)
	_check(labels.has("CLEAR"), "结算页保留 CLEAR 状态徽章")
	_check(panel._wax_seal != null and panel._wax_seal.visible, "结算页保留火漆 S 评级章")
	_check_badge_text_fits(panel, "结算页")
	await _unmount(panel)


func _test_build_overview() -> void:
	var panel := BuildType.new()
	await _mount(panel)
	panel.set_build(["melee_damage", "melee_speed", "summon_cat"], 48, 60, "simple")
	await process_frame
	var tapes := _count_visible_tapes(panel)
	_check(tapes <= 2, "构筑一览可见胶带 <= 2（实际 %d）" % tapes)
	_check_badge_text_fits(panel, "构筑一览")
	await _unmount(panel)


func _test_story_collection() -> void:
	var panel := StoryCollectionType.new()
	await _mount(panel)
	panel.set_seen(["level_01", "level_02"])
	panel.set_codex_seen(RosterType.codex_keys().slice(0, 5))
	await process_frame
	var tapes_story := _count_visible_tapes(panel)
	_check(tapes_story <= 2, "收集册手帐页可见胶带 <= 2（实际 %d）" % tapes_story)
	_check_badge_text_fits(panel, "收集册手帐页")
	panel.switch_tab(StoryCollectionType.TAB_CODEX)
	await process_frame
	var tapes_codex := _count_visible_tapes(panel)
	_check(tapes_codex <= 2, "收集册图鉴页可见胶带 <= 2（实际 %d）" % tapes_codex)
	_check_badge_text_fits(panel, "收集册图鉴页")
	await _unmount(panel)


func _test_achievements() -> void:
	var panel := AchievementsType.new()
	await _mount(panel)
	panel.set_unlocked(["first_clear", "swift"])
	await process_frame
	var tapes := _count_visible_tapes(panel)
	_check(tapes <= 2, "成就页可见胶带 <= 2（实际 %d）" % tapes)
	_check_badge_text_fits(panel, "成就页")
	await _unmount(panel)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
