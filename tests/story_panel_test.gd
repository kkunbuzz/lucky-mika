extends SceneTree
## 新剧情双纸 + 插图槽无头测试。
#
# 跑法：
#   godot --headless --script res://tests/story_panel_test.gd
#
# 覆盖：米卡纸/系统纸正文、系统纸头揭示、诗句显隐、有效插图、
# 缺图回退双纸纯文字、翻页时图片与两套文案同步切换。

const PanelType = preload("res://scripts/ui/story_panel.gd")
const StoryPageType = preload("res://scripts/story_page.gd")
const ThemeType = preload("res://scripts/ui/journal_theme.gd")

var failures := 0
var checks := 0
var _paths: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var stamp := "%d" % Time.get_ticks_usec()
	var red := _make_image(_temp_png("story_red", stamp), Color(0.9, 0.2, 0.3, 1.0))
	var blue := _make_image(_temp_png("story_blue", stamp), Color(0.2, 0.4, 0.9, 1.0))
	_paths = [red, blue]

	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var panel = PanelType.new()
	host.add_child(panel)
	panel._pages = [
		StoryPageType.new(
			"第一页", "第 1 关前", "米卡第一人称正文，必须保持可读。",
			"同一本手帐续页正文。", "第一页诗句。", "手帐 · 第二页", red,
			"journal"),
		StoryPageType.new(
			"第二页", "第 5 关前", "米卡第二页正文，也必须保持可读。",
			"来源未知的手稿正文。", "", "未知手稿",
			OS.get_temp_dir().path_join("mika_story_missing_%s.png" % stamp),
			"unknown"),
		StoryPageType.new(
			"第三页", "第 9 关前", "米卡第三页正文。",
			"99 号手帐第一页：童年。", "第三页诗句。", "99 号的手帐", blue,
			"revealed"),
	]
	panel._index = 0
	panel.visible = true
	panel._render()

	_check(panel._image.visible, "有效图片路径显示剧情插图")
	_check(panel._image.texture != null, "有效图片成功加载成 Texture2D")
	_check(panel._mika_body.visible and panel._mika_body.text != "", "米卡纸正文可见")
	_check(panel._system_body.visible and panel._system_body.text != "", "第二张纸正文可见")
	_check(panel._system_header.text == "手帐 · 第二页", "前 4 关第二张纸伪装成同款手帐")
	_check(panel._system_mode.text == "续页", "前 4 关不暴露第三人称身份")
	_check(panel._system_poem.visible, "有诗句时第二张纸显示诗句")
	_check(panel._system_paper.get_theme_stylebox("panel") is StyleBoxTexture,
		"第 1～4 关第二张纸使用奶油纸张")
	_check(panel._panel.offset_right - panel._panel.offset_left >= 1500.0,
		"有插图时卡片足够宽，双纸不挤压")
	var texture_first = panel._image.texture

	panel._on_next()
	_check(not panel._image.visible, "缺图时回退为双纸纯文字")
	_check(not panel._image_column.visible, "缺图时收起整列插图")
	_check(panel._image.texture == null, "缺图时清空旧图，不残留上一页插图")
	_check(panel._mika_body.text.contains("第二页"), "翻页后米卡纸正文同步切换")
	_check(panel._system_body.text.contains("未知"), "翻页后第二张纸正文同步切换")
	_check(panel._system_header.text == "未知手稿", "第 5 关显示未知手稿")
	_check(panel._system_mode.text == "来源未知", "第 5 关仍未揭示作者")
	var unknown_style := panel._system_paper.get_theme_stylebox("panel") as StyleBoxFlat
	_check(unknown_style != null and unknown_style.bg_color == ThemeType.COLOR_SYSTEM_PAPER,
		"第 5 关第二张纸切换为蓝色")
	_check(not panel._system_poem.visible, "无诗句时隐藏诗句区域")
	_check(panel._panel.offset_right - panel._panel.offset_left <= 1080.0,
		"纯双纸时卡片收回较窄尺寸")

	panel._on_next()
	_check(panel._image.visible, "翻到下一页后重新显示剧情插图")
	_check(panel._image.texture != null and panel._image.texture != texture_first,
		"翻页时插图随页面切换")
	_check(panel._mika_body.text.contains("第三页"), "第三页米卡纸正文同步")
	_check(panel._system_header.text == "99 号的手帐", "第 9 关揭示 99 号手帐纸头")
	_check(panel._system_mode.text == "99 号", "第 9 关副标切换为 99 号")
	var revealed_style := panel._system_paper.get_theme_stylebox("panel") as StyleBoxFlat
	_check(revealed_style != null and revealed_style.border_color == ThemeType.COLOR_GOLD,
		"第 9 关纸张边框变为揭示金")
	_check(panel._system_poem.visible, "第三页诗句重新显示")

	var finished := {"count": 0}
	panel.finished.connect(func() -> void: finished["count"] += 1)
	panel._on_next()
	_check(finished["count"] == 1, "最后一页继续仍然发出 finished 信号")
	_check(not panel.visible, "剧情结束后隐藏面板")

	# 1280×720：整张纸缩放，不能越出窗口。
	host.size = Vector2(1280.0, 720.0)
	panel.visible = true
	panel._render()
	await process_frame
	await process_frame
	var fitted: Rect2 = panel._panel.get_global_rect()
	_check(panel._panel.scale.x < 1.0, "1280×720 下剧情纸自动缩放")
	_check(fitted.position.x >= -1.0 and fitted.position.y >= -1.0
		and fitted.end.x <= 1280.0 + 1.0 and fitted.end.y <= 720.0 + 1.0,
		"1280×720 下整张剧情纸完整落在窗口内")

	_cleanup()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _temp_png(name: String, stamp: String) -> String:
	return OS.get_temp_dir().path_join("mika_%s_%s.png" % [name, stamp])


func _make_image(path: String, color: Color) -> String:
	var image := Image.create(320, 180, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var err := image.save_png(path)
	_check(err == OK, "测试插图写入成功：%s" % path)
	return path


func _cleanup() -> void:
	for path in _paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
