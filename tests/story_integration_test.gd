extends SceneTree
## 新剧情接入的轻量集成回归：章节名、选关缩略图、战斗 HUD 顶栏。

const StoryLibraryType = preload("res://scripts/story_library.gd")
const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const BattleHudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(StoryLibraryType.level_title(2) == "童话", "第 2 关章节名为童话")
	_check(StoryLibraryType.level_title(7) == "江南", "第 7 关章节名为江南")
	_check(StoryLibraryType.level_title(9) == "童年", "第 9 关章节名为童年")
	_check(load("res://scripts/main_v2.gd") != null, "主流程脚本可加载")
	for level_index in range(1, 11):
		var story_id := StoryLibraryType.story_id_for_level(level_index)
		var pages: Array[StoryPage] = StoryLibraryType.pages_for(story_id)
		_check(not pages.is_empty() and ResourceLoader.exists(pages[0].image_path),
			"第 %d 关剧情插图已导入" % level_index)

	var p1: StoryPage = StoryLibraryType.pages_for("before_1")[0]
	_check(p1.mika_body.contains("我是整个城市里唯一不快乐的人。"), "第 1 关新增独白已接入")
	var p4: StoryPage = StoryLibraryType.pages_for("before_4")[0]
	_check(p4.system_style == "journal" and p4.system_label == "手帐 · 第二页",
		"第 4 关第二张纸仍伪装成米卡手帐")
	var p5: StoryPage = StoryLibraryType.pages_for("before_5")[0]
	_check(p5.system_style == "unknown" and p5.system_label == "未知手稿",
		"第 5 关切换为蓝色未知手稿")
	var p7: StoryPage = StoryLibraryType.pages_for("before_7")[0]
	_check(p7.system_style == "system" and p7.system_label == "系统报错手帐",
		"第 7 关切换为系统报错手帐")
	var p8: StoryPage = StoryLibraryType.pages_for("before_8")[0]
	_check(p8.system_poem.contains("两册同翻夜"), "第 8 关诗句已同步")
	var p9: StoryPage = StoryLibraryType.pages_for("before_9")[0]
	_check(p9.system_style == "revealed" and p9.system_label.begins_with("99 号"),
		"第 9 关揭晓 99 号手帐")
	_check(p9.system_body.contains("阿卡汉姆的旧墙"), "第 9 关新增旁观段落已接入")
	_check(p9.system_poem.contains("书页藏几年"), "第 9 关新诗已接入")

	var level_select = LevelSelectType.new()
	root.add_child(level_select)
	await process_frame
	await process_frame
	level_select.set_progress(10, [1, 2, 3, 4, 5, 6, 7, 8, 9])
	var labels: Array[Label] = []
	for node in level_select.find_children("*", "Label", true, false):
		labels.append(node as Label)
	var texts := labels.map(func(label: Label) -> String: return label.text)
	_check(texts.has("童话") and texts.has("江南") and texts.has("童年"),
		"选关卡片显示新章节名")
	level_select.queue_free()
	await process_frame

	var hud = BattleHudType.new()
	root.add_child(hud)
	await process_frame
	hud.set_level(7)
	hud.set_wave(1, 3)
	_check(hud._wave_label.text == "第 2 / 3 波", "战斗 HUD 顶栏显示波次")
	hud.queue_free()
	await process_frame

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		printerr("FAIL: " + label)
