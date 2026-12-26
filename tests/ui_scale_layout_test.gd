extends SceneTree
## 第 5 步：UI 缩放 75/100/125 与长文本边界。
#
# 75% → 逻辑画布 2560×1440；100% → 1920×1080；125% → 1536×864。
# 每档都实例化主菜单、选关、开场、暂停、设置、结算、构筑、成就、剧情、确认弹窗，
# 检查手账纸/卡片不出画布、章节长标题不被裁切。

const MainMenuType = preload("res://scripts/ui/main_menu.gd")
const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const IntroType = preload("res://scripts/ui/startup_intro.gd")
const PauseType = preload("res://scripts/ui/pause_menu.gd")
const SettingsType = preload("res://scripts/ui/settings_panel.gd")
const ResultsType = preload("res://scripts/ui/results_panel.gd")
const BuildType = preload("res://scripts/ui/build_overview.gd")
const AchievementsType = preload("res://scripts/ui/achievements_panel.gd")
const StoryType = preload("res://scripts/ui/story_panel.gd")
const ConfirmType = preload("res://scripts/ui/confirm_dialog.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for factor in [0.75, 1.0, 1.25]:
		var host := Control.new()
		host.name = "ScaleHost%d" % int(round(factor * 100.0))
		host.size = Vector2(1920.0, 1080.0) / factor
		root.add_child(host)
		await process_frame
		await _run_size(host, factor)
		host.queue_free()
		await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _run_size(host: Control, factor: float) -> void:
	var tag := "%d%%" % int(round(factor * 100.0))

	var menu = MainMenuType.new()
	host.add_child(menu)
	await process_frame
	await process_frame
	for panel_name in ["TitlePlate", "MenuPlate"]:
		var block := menu.find_child(panel_name, true, false) as Control
		_check(block != null and _rect_inside(host, block),
			"%s 主菜单 %s 在画布内" % [tag, panel_name])
	menu.queue_free()
	await process_frame

	var levels = LevelSelectType.new()
	host.add_child(levels)
	levels.set_progress(7, [1, 2, 3, 4, 5, 6])
	await process_frame
	await process_frame
	var level_sheet := levels.find_child("ChapterIndexSheet", true, false) as Control
	_check(level_sheet != null and _rect_inside(host, level_sheet),
		"%s 选关手账纸在画布内" % tag)
	if level_sheet != null:
		for card in levels._cards:
			_check(_rect_inside(level_sheet, card), "%s 关卡卡在纸张内：%s" % [
				tag, card.find_child("ChapterTitle", true, false).text])
	_check_text_fits(levels, "%s 选关长章节名" % tag)
	levels.queue_free()
	await process_frame

	var intro = IntroType.new()
	host.add_child(intro)
	await process_frame
	await process_frame
	_check(intro._plate != null and _rect_inside(host, intro._plate),
		"%s 启动页在手账纸内" % tag)
	_check_text_fits(intro, "%s 启动页" % tag)
	intro.queue_free()
	await process_frame

	var pause = PauseType.new()
	host.add_child(pause)
	await process_frame
	await process_frame
	_check(_sheet_inside(host, pause), "%s 暂停页纸张在画布内" % tag)
	pause.queue_free()
	await process_frame

	var settings = SettingsType.new()
	host.add_child(settings)
	await process_frame
	await process_frame
	_check(_sheet_inside(host, settings), "%s 设置页纸张在画布内" % tag)
	_check_text_fits(settings, "%s 设置页" % tag)
	settings.queue_free()
	await process_frame

	var results = ResultsType.new()
	host.add_child(results)
	results.show_result(true, {"用时": "01:24", "受到伤害": "12",
		"剩余生命": "48 / 60", "词条": "8", "难度": "困难"}, ["初战告捷", "挑战者"])
	await process_frame
	await process_frame
	_check(_sheet_inside(host, results), "%s 结算页纸张在画布内" % tag)
	results.queue_free()
	await process_frame

	var build = BuildType.new()
	host.add_child(build)
	build.set_build(["melee_damage", "melee_speed", "max_hp", "summon_cat",
		"dash_shield", "crit_damage", "kill_shield", "heavy_damage"], 48, 60)
	await process_frame
	await process_frame
	_check(_sheet_inside(host, build), "%s 构筑页纸张在画布内" % tag)
	build.queue_free()
	await process_frame

	var achievements = AchievementsType.new()
	host.add_child(achievements)
	achievements.set_unlocked(["first_clear", "swift"])
	await process_frame
	await process_frame
	_check(_sheet_inside(host, achievements), "%s 成就页纸张在画布内" % tag)
	achievements.queue_free()
	await process_frame

	var story = StoryType.new()
	host.add_child(story)
	story.open("before_1")
	await process_frame
	await process_frame
	_check(_sheet_inside(host, story, "StorySheet"), "%s 剧情页纸张在画布内" % tag)
	_check_text_fits(story, "%s 剧情长正文" % tag)
	story.queue_free()
	await process_frame

	var confirm = ConfirmType.new()
	host.add_child(confirm)
	confirm.open("重打本关？", "当前这一局的构筑与战斗进度会清空，但已解锁的成就与关卡记录会保留。", true)
	await process_frame
	await process_frame
	_check(_sheet_inside(host, confirm), "%s 确认弹窗在画布内" % tag)
	confirm.queue_free()
	await process_frame


func _sheet_inside(host: Control, panel: Control, sheet_name: String = "JournalSheet") -> bool:
	var sheet := panel.find_child(sheet_name, true, false) as Control
	return sheet != null and _rect_inside(host, sheet)


func _rect_inside(container: Control, subject: Control) -> bool:
	return container.get_global_rect().grow(2.0).encloses(subject.get_global_rect())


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
