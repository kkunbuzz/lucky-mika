extends SceneTree
## Batch G2 验收测试：全 UI 四档字号统一（17/21/28/48）、零源码偏移、125% 零裁切、剧情页 1.6x 行高与 G1.1 附带三修。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const LibraryType = preload("res://scripts/story_library.gd")
const PauseType = preload("res://scripts/ui/pause_menu.gd")
const SettingsType = preload("res://scripts/ui/settings_panel.gd")
const BuildType = preload("res://scripts/ui/build_overview.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const StoryCollectionType = preload("res://scripts/ui/story_collection_panel.gd")
const AchievementsType = preload("res://scripts/ui/achievements_panel.gd")
const ResultsType = preload("res://scripts/ui/results_panel.gd")
const StoryPanelType = preload("res://scripts/ui/story_panel.gd")
const HudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")
const HomeType = preload("res://scripts/ui/mika_home.gd")
const TrainingType = preload("res://scripts/ui/mika_training.gd")
const DialogueBarType = preload("res://scripts/ui/battle_dialogue_bar.gd")
const PostLevelAnimType = preload("res://scripts/ui/post_level_anim_panel.gd")
const EndingPanelType = preload("res://scripts/ui/ending_panel.gd")
const EndingFinaleType = preload("res://scripts/ui/ending_finale_panel.gd")
const StartupIntroType = preload("res://scripts/ui/startup_intro.gd")
const LuckyStampType = preload("res://scripts/ui/lucky_stamp_panel.gd")
const DiceType = preload("res://scripts/dice_v2.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")

const ALLOWED_TIERS := [17, 21, 28, 48]
const WHITELIST_SIZES := [19, 52] # 19: story system/poem; 52: wax seal / combo big num

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_source_no_font_offsets()
	_test_theme_constants()
	await _test_runtime_screens(Vector2(1920.0, 1080.0), "100%")
	await _test_runtime_screens(Vector2(1536.0, 864.0), "125%")
	await _test_story_panel_line_height_and_fit()

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_theme_constants() -> void:
	_check(ThemeType.FONT_TITLE == 48, "FONT_TITLE == 48")
	_check(ThemeType.FONT_HEAD == 28, "FONT_HEAD == 28")
	_check(ThemeType.FONT_BODY == 21, "FONT_BODY == 21")
	_check(ThemeType.FONT_CAPTION == 17, "FONT_CAPTION == 17")
	_check(ThemeType.FONT_VALUE == 28, "FONT_VALUE 向后兼容别名")
	_check(ThemeType.FONT_TINY == 17, "FONT_TINY 向后兼容别名")


func _test_source_no_font_offsets() -> void:
	var rx := RegEx.new()
	rx.compile("FONT_(TITLE|HEAD|BODY|VALUE|TINY|CAPTION)\\s*[+-]\\s*\\d")
	var hits: Array[String] = []
	var scan_dirs: Array[String] = ["res://scripts/ui", "res://scripts"]
	for dir_path in scan_dirs:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.ends_with(".gd") and fname != "paper_theme.gd":
				var check_file: bool = (dir_path == "res://scripts/ui") or fname.begins_with("battle_shop")
				if check_file:
					var full: String = dir_path + "/" + fname
					var txt := FileAccess.get_file_as_string(full)
					var lineno := 0
					for line in txt.split("\n"):
						lineno += 1
						if line.strip_edges().begins_with("#"):
							continue
						if rx.search(line) != null:
							hits.append("%s:%d" % [fname, lineno])
			fname = dir.get_next()
		dir.list_dir_end()
	_check(hits.is_empty(), "源码无 FONT_* ± N 偏移写法%s" % [
		"" if hits.is_empty() else "：" + ", ".join(hits)
	])


func _test_runtime_screens(vp_size: Vector2, tag: String) -> void:
	var host := Control.new()
	host.size = vp_size
	root.add_child(host)
	await process_frame

	# 1. Build Overview
	var build := BuildType.new()
	host.add_child(build)
	await process_frame
	build.set_build(["melee_damage", "melee_damage", "melee_speed", "max_hp",
		"summon_cat", "dash_shield", "crit_damage", "kill_shield", "heavy_damage"], 48, 60, "simple")
	await process_frame
	await process_frame
	_check_screen_fonts_and_fit(build, "%s 构筑一览" % tag)
	build.queue_free()
	await process_frame

	# 2. Battle Shop
	var shop := ShopType.new()
	host.add_child(shop)
	await process_frame
	var sample_cards := [
		TraitsType.card_by_id("melee_damage"),
		TraitsType.card_by_id("summon_cat"),
		TraitsType.card_by_id("crit_damage"),
	]
	sample_cards[2] = sample_cards[2].duplicate(true)
	sample_cards[2]["tier"] = 3
	shop.open(sample_cards, 14, [6, 5, 3], "大吉", 84, {"combo": 30, "combo_score": 55, "speed_score": 12},
		Callable(), 10, ["melee_damage"], 0, "simple")
	await process_frame
	await process_frame
	_check_screen_fonts_and_fit(shop, "%s 商店" % tag)
	shop.queue_free()
	await process_frame

	# 3. Story Collection + Codex
	var codex := StoryCollectionType.new()
	host.add_child(codex)
	await process_frame
	codex.set_seen(["level_01", "level_02", "level_03"])
	codex.set_codex_seen(RosterType.codex_keys().slice(0, 7))
	codex.switch_tab(StoryCollectionType.TAB_CODEX)
	await process_frame
	await process_frame
	_check_screen_fonts_and_fit(codex, "%s 图鉴" % tag)
	codex.queue_free()
	await process_frame

	# 4. Achievements
	var ach := AchievementsType.new()
	host.add_child(ach)
	await process_frame
	ach.set_unlocked(["first_clear", "combo_30", "untouched", "swift"])
	await process_frame
	await process_frame
	_check_screen_fonts_and_fit(ach, "%s 成就页" % tag)
	ach.queue_free()
	await process_frame

	# 5. Settings (all 4 tabs + hidden _scale_value check)
	var settings := SettingsType.new()
	host.add_child(settings)
	await process_frame
	await process_frame
	if tag == "100%":
		_check(settings._scale_value != null and not settings._scale_value.visible,
			"设置页隐藏重复的界面缩放 100% 数值标签")
	for idx in range(4):
		settings._tab_container.current_tab = idx
		await process_frame
		_check_screen_fonts_and_fit(settings, "%s 设置页T%d" % [tag, idx])
	settings.queue_free()
	await process_frame

	# 6. Level Select
	var levels := LevelSelectType.new()
	host.add_child(levels)
	await process_frame
	levels.set_progress(7, [1, 2, 3, 4, 5, 6])
	await process_frame
	await process_frame
	_check_screen_fonts_and_fit(levels, "%s 选关页" % tag)
	levels.queue_free()
	await process_frame

	# 7. Results
	var results := ResultsType.new()
	host.add_child(results)
	await process_frame
	results.show_result(true,
		{"用时": "01:24", "受到伤害": "12", "最高连击": "42", "剩余生命": "48 / 60", "词条": "8", "难度": "困难"},
		["初战告捷", "连击达人"], false, {"rank": "S", "new_best": true}, false)
	await process_frame
	await process_frame
	_check_screen_fonts_and_fit(results, "%s 结算页" % tag)
	results.queue_free()
	await process_frame

	# 8. Pause
	var pause := PauseType.new()
	host.add_child(pause)
	await process_frame
	pause.set_context(7, "hard", 8, 2, 3)
	await process_frame
	await process_frame
	_check_screen_fonts_and_fit(pause, "%s 暂停页" % tag)
	pause.queue_free()
	await process_frame

	# 9. Battle HUD L1 & L8/Boss
	var hud := HudType.new()
	host.add_child(hud)
	await process_frame
	hud.set_level(1)
	hud.set_wave(2, 3)
	hud.set_timer(83.4, 90.0)
	hud.set_health(48, 180)
	hud.set_shield(25, 60)
	hud.set_traits(["melee_damage", "melee_damage", "move_speed", "max_hp", "dash_shield", "crit_damage"])
	hud.set_dash(0.35, 1.0)
	hud.set_throw(1.8, 6.0)
	hud.set_heavy(2.0, 4.0)
	hud.set_charge_shot(true, true, 0.55, 0.0, 12.0)
	hud.set_combo(38, 0.7)
	hud.show_banner("第 2 / 3 波 · 警卫增援来袭！", Color("#d85a4a"))
	hud.show_pickup_toast("拾取：幸运能量块 +25 护盾", Color("#f3c220"))
	await process_frame
	await process_frame
	_check_screen_fonts_and_fit(hud, "%s 战斗HUD-L1" % tag)
	hud.set_level(8)
	hud.set_boss("蛛卫 84 号", 1280, 2000)
	await process_frame
	await process_frame
	_check_screen_fonts_and_fit(hud, "%s 战斗HUD-Boss" % tag)
	hud.queue_free()
	await process_frame

	# 10. Home HUD & Window Overlay
	var home := HomeType.new()
	host.add_child(home)
	await process_frame
	await process_frame
	home.set_process(false)
	home.use_input_override = true
	_check_screen_fonts_and_fit(home, "%s 米卡的家HUD" % tag)
	home._open_window_view()
	await process_frame
	_check_screen_fonts_and_fit(home, "%s 客厅窗景弹窗" % tag)
	home.queue_free()
	await process_frame

	# 11. Training UI
	var training := TrainingType.new()
	host.add_child(training)
	await process_frame
	await process_frame
	training.open(vp_size.y * 0.78, vp_size.x * 0.5, 100.0, vp_size.x - 100.0)
	training.set_process(false)
	await process_frame
	_check_screen_fonts_and_fit(training, "%s 木桩训练" % tag)
	training.queue_free()
	await process_frame

	# 12. Battle Dialogue Bar
	var dbar := DialogueBarType.new()
	host.add_child(dbar)
	await process_frame
	dbar.open_sequence("g2_1_test", [
		{"speaker": "boss99", "speaker_title": "99号病房 · 情绪校准终端",
		 "text": "检测到异常情感波动——维修师米卡，请立即停止抗拒，接受第 99 号标准修复程序！"}
	], true)
	for _i in range(80):
		dbar.tick_bar(1.0 / 60.0)
	await process_frame
	_check_screen_fonts_and_fit(dbar, "%s 战斗对话条" % tag)
	dbar.queue_free()
	await process_frame

	# 13. Post-Level Anim Panel
	var anim := PostLevelAnimType.new()
	host.add_child(anim)
	await process_frame
	await process_frame
	anim.start()
	anim._time = 9.0
	anim._advance_shots()
	await process_frame
	_check_screen_fonts_and_fit(anim, "%s 关后动画" % tag)
	anim.queue_free()
	await process_frame

	# 14. Ending Credits
	var ending := EndingPanelType.new()
	host.add_child(ending)
	await process_frame
	await process_frame
	var archive := {"date": "2079-12-24 06:12", "difficulty": "困难", "time": "24:18",
		"damage": "142", "hp": "165 / 220", "traits": "10 / 10 槽"}
	ending.start(false, archive)
	ending.set_autoplay(false)
	ending._fit_sheets()
	ending._finish_sequence_now()
	await process_frame
	_check_screen_fonts_and_fit(ending, "%s 片尾字幕留档" % tag)
	ending.queue_free()
	await process_frame

	# 15. Ending Finale Panel
	var finale := EndingFinaleType.new()
	host.add_child(finale)
	await process_frame
	await process_frame
	finale.start("__FALLBACK__")
	finale.set_autoplay(false)
	finale.seek_to_time(15.4)
	await process_frame
	_check_screen_fonts_and_fit(finale, "%s 终局留档页" % tag)
	finale.queue_free()
	await process_frame

	# 16. Startup Intro (fallback title plate)
	var intro := StartupIntroType.new()
	host.add_child(intro)
	await process_frame
	intro._video_stream = null
	intro._intro_frames.clear()
	intro.play()
	await process_frame
	_check_screen_fonts_and_fit(intro, "%s 启动页" % tag)
	intro.queue_free()
	await process_frame

	# 17. Lucky Stamp Panel (5 dice + face preview)
	var stamp := LuckyStampType.new()
	host.add_child(stamp)
	await process_frame
	var pts := func(faces: Array) -> int:
		var d := DiceType.new()
		var s := faces.duplicate()
		s.sort()
		s.reverse()
		return int(d.evaluate(s.slice(0, mini(3, s.size()))).get("points", 0))
	stamp.open([6, 5, 4, 2, 1], 4, pts, func(_c: int) -> bool: return true)
	await process_frame
	stamp._select_die(1)
	stamp._enter_face_mode()
	stamp._preview_face_at(6)
	await process_frame
	_check_screen_fonts_and_fit(stamp, "%s 火漆章面板" % tag)
	stamp.queue_free()
	await process_frame

	host.queue_free()
	await process_frame


func _test_story_panel_line_height_and_fit() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	await process_frame

	var story := StoryPanelType.new()
	host.add_child(story)
	await process_frame
	var hand_font := ThemeType.make_story_hand_font()
	var mika_ls: int = story._mika_body.get_theme_constant("line_spacing")
	var mika_ratio: float = (hand_font.get_height(ThemeType.FONT_STORY_MIKA) + float(mika_ls)) / float(ThemeType.FONT_STORY_MIKA)
	_check(mika_ratio >= 1.50 and mika_ratio <= 1.72,
		"剧情米卡手帐行高比接近 1.6x（实测 %.3fx, ls=%d）" % [mika_ratio, mika_ls])

	for lvl in range(1, 11):
		story.open(LibraryType.story_id_for_level(lvl))
		await process_frame
		await process_frame
		_check_text_fits(story, "剧情页 L%d" % lvl)

	story.queue_free()
	host.queue_free()
	await process_frame


func _check_screen_fonts_and_fit(panel: Control, label: String) -> void:
	var bad_sizes: Array[String] = []
	for type_name in ["Label", "Button"]:
		for node in panel.find_children("*", type_name, true, false):
			var ctrl := node as Control
			if ctrl == null or not ctrl.is_visible_in_tree():
				continue
			var txt := String(ctrl.get("text"))
			if txt.strip_edges() == "":
				continue
			var fs := ctrl.get_theme_font_size("font_size")
			if ctrl.name == "StackBadge" and fs == 13:
				continue
			if ctrl.name in ["FinalLine", "FinalGreeting", "FinalTimestamp"]:
				continue # 终局过场手帐画布按画框比例动态缩放字号，属过场画面例外
			if fs < 16 or (not ALLOWED_TIERS.has(fs) and not WHITELIST_SIZES.has(fs)):
				bad_sizes.append("%s:%d(%s)" % [ctrl.name, fs, txt.left(8)])
	_check(bad_sizes.is_empty(), "%s 全部可见文字落入四档/白名单且>=16px%s" % [
		label, "" if bad_sizes.is_empty() else "：" + ", ".join(bad_sizes)
	])
	_check_text_fits(panel, label)


func _check_text_fits(panel: Control, label: String) -> void:
	var overflow: Array[String] = []
	for node in panel.find_children("*", "Label", true, false):
		var text_node := node as Label
		if text_node == null or not text_node.is_visible_in_tree():
			continue
		var minimum := text_node.get_combined_minimum_size()
		if minimum.x > text_node.size.x + 10.0 or minimum.y > text_node.size.y + 10.0:
			overflow.append("%s(min=%.0fx%.0f,sz=%.0fx%.0f)" % [
				text_node.text.left(10), minimum.x, minimum.y, text_node.size.x, text_node.size.y
			])
	_check(overflow.is_empty(), "%s 无运行时文字裁切%s" % [label,
		"" if overflow.is_empty() else "：" + ", ".join(overflow)])


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
