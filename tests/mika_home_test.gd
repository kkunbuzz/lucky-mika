extends SceneTree
## 米卡家 2.5D blockout：换带、移动、三个互动站位、开场入家与 Esc 层级。

const HomeType = preload("res://scripts/ui/mika_home.gd")
const MainType = preload("res://scripts/main_v2.gd")
const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_home_space()
	await _test_layout(2560, 1440)
	await _test_layout(1920, 1080)
	await _test_layout(1536, 864)
	await _test_layout(1280, 720)
	await _test_home_flow()
	await _test_collection_flow()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_home_space() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var home = HomeType.new()
	host.add_child(home)
	await process_frame
	await process_frame
	home.set_process(false)
	home.use_input_override = true

	_check(HomeType.LANE_COUNT == 3, "大厅沿用 3 条纵深带")
	_check(HomeType.LANE_Y == [-37.0, 7.0, 51.0], "大厅换带 y 与战斗一致")
	_check(home._world.y_sort_enabled and home._hero_anchor.get_parent() == home._world,
		"米卡与家具在同一 y-sort 世界中")
	_check(home._room_backdrop != null and home._room_backdrop.texture != null,
		"成品房间壳已加载")
	_check(home._room_backdrop != null and home._room_backdrop.z_index >= 0,
		"房间壳不会再被共享雨街背景盖住")
	for prop_name in ["Sofa", "TrainingDummy", "JournalDesk", "PetCarrierBoxes", "PetNest"]:
		var prop: Node2D = home._props.get(prop_name)
		_check(prop != null and prop.get_node_or_null("Art") != null,
			"%s 已使用成品家具贴图" % prop_name)
	_check(is_equal_approx(float(home._actor._base_visual_scale), HomeType.HERO_VISUAL_SCALE),
		"家中米卡已放大到主视觉比例")
	_check(home.find_child("HomeDust", true, false) != null, "家里有低对比浮尘氛围")
	var nest: Node2D = home._props.get("PetNest")
	_check(nest != null, "猫窝道具存在")
	_check(nest != null and nest.get_node_or_null("Art") != null,
		"猫窝 A 成品贴图已接入")
	_check(home._cat_anchor != null and home._cat_anchor.get_parent() == home._world,
		"家猫与家具在同一 y-sort 世界")
	var has_new_cat := ResourceLoader.exists(HomeType.HOME_CAT_IDLE)
	var cat_idle_frames := 8 if has_new_cat else 4
	_check(home._cat_sprite != null and home._cat_sprite.sprite_frames != null
		and home._cat_sprite.sprite_frames.get_frame_count("idle") == cat_idle_frames,
		"家猫 idle 帧数正确（新版 8 帧 / 旧版 4 帧）")
	_check(home._cat_sprite != null and home._cat_sprite.is_playing(), "家猫 idle 正在播放")
	_check(HomeType.STATION_ORDER.size() == 4 and not HomeType.STATION_ORDER.has("cat"),
		"家猫不新增互动点")
	_check(home._cat_anchor != null and home._cat_anchor.position.x < home.size.x * 0.32,
		"猫窝在窗下生活区")
	var sofa_prop: Node2D = home._props.get("Sofa")
	var sofa_half := 180.0 * clampf(home.size.y / 1080.0, 0.75, 1.5)
	_check(nest != null and sofa_prop != null
		and nest.position.x > sofa_prop.position.x + sofa_half + 20.0,
		"猫窝与沙发留出间隔")
	_check(home._cat_anchor != null
		and absf(home._cat_anchor.position.y - home._ground_y) < 70.0,
		"家猫脚点贴着地面")
	_check(home._rain != null and home._rain.z_index == 13,
		"窗雨层级在浮尘之上、站位标签之下")
	_check(home._rain != null and home._rain.size.x > 20.0 and home._rain.size.y > 20.0,
		"窗雨区域已按窗口铺开")
	_check(home._rain != null and home._rain.get("_drops").size() >= 10,
		"窗雨有实际雨滴数据")
	# 走近时猫的 idle 会加速，只做轻反应，不改任何玩法状态。
	home.hero_x = home._cat_anchor.position.x
	home._tick_cat(0.016)
	_check(home._cat_sprite.speed_scale > 1.5, "米卡靠近时家猫有轻反应")
	home.hero_x = home.size.x * 0.9
	home._tick_cat(0.016)
	_check(is_equal_approx(home._cat_sprite.speed_scale, 1.0), "米卡走远后家猫恢复慢 idle")
	if has_new_cat:
		_check(ResourceLoader.exists(HomeType.HOME_CAT_GROOM)
			and ResourceLoader.exists(HomeType.HOME_CAT_SLEEP),
			"新版家猫三条条带都在正式资源目录")
		_check(home._cat_anims.has("idle") and home._cat_anims.has("groom")
			and home._cat_anims.has("sleep"), "新版家猫三条动画齐全")
		_check(home._cat_sprite.sprite_frames.get_frame_count("groom") == 12,
			"舔毛为 12 帧")
		_check(home._cat_sprite.sprite_frames.get_frame_count("sleep") == 7,
			"睡觉为 7 帧")
		_check(not home._cat_sprite.sprite_frames.get_animation_loop("groom"),
			"舔毛是一次性动画")
		_check(is_equal_approx(home._cat_content_height * home._cat_sprite_scale,
			HomeType.CAT_TARGET_HEIGHT), "新版家猫显示高度正确")
		home._set_cat_state("sleep")
		_check(home._cat_state == "sleep", "家猫可进入睡觉循环")
		home.hero_x = home._cat_anchor.position.x
		home._tick_cat(0.016)
		_check(home._cat_state == "idle", "米卡靠近会叫醒家猫")
		home._set_cat_state("groom")
		_check(home._cat_state == "groom", "家猫可进入舔毛")
		home._on_cat_animation_finished()
		_check(home._cat_state == "idle", "舔毛结束回 idle")
	home.hero_x = home.size.x * 0.35
	home._place_hero()
	_check(is_equal_approx(home.hero_x, home.size.x * 0.35), "米卡默认站在房间中左、避开木桩")

	var start_x: float = home.hero_x
	home.input_override = Vector2.RIGHT
	home._process(0.20)
	home.input_override = Vector2.ZERO
	_check(home.hero_x > start_x, "D / 右方向能向右走")

	var start_lane: int = home.lane_index
	home.input_override = Vector2(0.0, 1.0)
	home._process(FRAME)
	home.input_override = Vector2.ZERO
	_check(home.lane_index == start_lane + 1, "点按 S / 下只换一条带")
	for _frame in range(20):
		home._process(FRAME)
	_check(absf(home._hero_anchor.position.y
		- (home._ground_y + float(HomeType.LANE_Y[home.lane_index]))) < 0.6,
		"换带滑步最终精确落到带中心")

	home.hero_x = 0.0
	home.input_override = Vector2.LEFT
	home._process(2.0)
	home.input_override = Vector2.ZERO
	_check(home.hero_x >= HomeType.HERO_MARGIN - 0.01, "向左走有房间边界")

	home.lane_index = 0
	home.hero_x = home.size.x * 0.055
	_check(home._station_at_hero() == HomeType.STATION_BOXES, "玄关纸箱站位可识别")
	home._interact()
	_check(home._boxes_overlay.visible and home._modal_open, "玄关纸箱故事能打开")
	_check(home.handle_cancel() and not home._boxes_overlay.visible,
		"Esc 关闭纸箱故事并回到房间")

	home.lane_index = 0
	home.hero_x = home.size.x * 0.20
	_check(home._station_at_hero() == HomeType.STATION_WINDOW, "窗边站位可识别")
	home._open_window_view()
	_check(home._window_overlay.visible and home._modal_open, "窗景占位能打开并锁住移动")
	_check(home.handle_cancel(), "Esc 先关闭窗景")
	_check(not home._window_overlay.visible, "窗景关闭后回到房间")

	home.lane_index = 2
	home.hero_x = home.size.x * 0.48
	_check(home._station_at_hero() == HomeType.STATION_DUMMY, "木桩站位可识别")
	home._interact()
	_check(home._training.visible and home._training.is_active(),
		"木桩练习模式能打开")
	_check(not home._hero_anchor.visible, "进入练习后隐藏客厅里的展示米卡")
	_check(home.handle_cancel() and not home._training.visible,
		"Esc 关闭练习并回到房间")
	_check(home._hero_anchor.visible, "退出练习后恢复客厅米卡")

	home.hero_x = home.size.x * 0.82
	_check(home._station_at_hero() == HomeType.STATION_DESK, "书桌手帐站位可识别")

	var desk_prop: Node2D = home._props.get("JournalDesk")
	var desk_half: float = HomeType.DESK_BLOCK_HALF_W \
		* clampf(home.size.y / 1080.0, 0.75, 1.5)
	_check(desk_prop != null and desk_prop.position.y
		< home._ground_y + float(HomeType.LANE_Y[HomeType.LANE_COUNT - 1]),
		"书桌脚点在最前带之后，站到桌前时画在桌子前面")
	home.lane_index = 0
	home.hero_x = desk_prop.position.x - desk_half - 40.0
	home.input_override = Vector2.RIGHT
	for _i in range(120):
		home._process(FRAME)
	home.input_override = Vector2.ZERO
	_check(home.hero_x <= desk_prop.position.x - desk_half + 0.5,
		"后带向右会被书桌挡在左桌沿外")
	home.lane_index = 2
	home.hero_x = desk_prop.position.x - desk_half - 40.0
	home.input_override = Vector2.RIGHT
	for _i in range(240):
		home._process(FRAME)
	home.input_override = Vector2.ZERO
	_check(home.hero_x > desk_prop.position.x + desk_half,
		"最前带可以从书桌前面走过")
	home.lane_index = 2
	home.hero_x = desk_prop.position.x
	home.input_override = Vector2.UP
	home._process(FRAME)
	home.input_override = Vector2.ZERO
	_check(home.lane_index == 2, "站在书桌前不会直接退到桌子下面")

	host.queue_free()
	await process_frame


func _test_layout(width: int, height: int) -> void:
	var host := Control.new()
	host.size = Vector2(width, height)
	root.add_child(host)
	var home = HomeType.new()
	host.add_child(home)
	await process_frame
	await process_frame

	var info: Control = home.find_child("HomeInfoPanel", true, false)
	var top: Control = home.find_child("HomeTopButtons", true, false)
	var prompt: Control = home.find_child("HomePrompt", true, false)
	var hint: Control = home.find_child("HomeControlHint", true, false)
	var diff: Control = home.find_child("HomeDifficulty", true, false)
	for entry in [["信息卡", info], ["顶部按钮", top], ["互动提示", prompt],
			["操作提示", hint], ["难度条", diff]]:
		var rect: Rect2 = (entry[1] as Control).get_rect()
		_check(rect.position.x >= 0.0 and rect.position.y >= 0.0
			and rect.end.x <= width + 0.5 and rect.end.y <= height + 0.5,
			"%dx%d：%s 在画布内" % [width, height, entry[0]])
	_check(not info.get_rect().intersects(top.get_rect()),
		"%dx%d：信息卡与顶部按钮不重叠" % [width, height])
	_check(not prompt.get_rect().intersects(hint.get_rect()),
		"%dx%d：互动提示与操作提示不重叠" % [width, height])
	_check(not prompt.get_rect().intersects(diff.get_rect()),
		"%dx%d：互动提示与难度条不重叠" % [width, height])

	var rain_rect := Rect2(home._rain.position, home._rain.size)
	_check(rain_rect.position.x >= 0.0 and rain_rect.position.y >= 0.0
		and rain_rect.end.x <= width + 0.5 and rain_rect.end.y <= height + 0.5,
		"%dx%d：雨痕区域在画布内" % [width, height])
	_check(rain_rect.end.y <= height * 0.5, "%dx%d：雨痕只在窗玻璃上半部" % [width, height])
	_check(rain_rect.position.y >= info.get_rect().end.y,
		"%dx%d：雨痕不压信息卡" % [width, height])
	_check(not rain_rect.intersects(info.get_rect()),
		"%dx%d：雨痕与信息卡无交叠" % [width, height])
	var cat_pos: Vector2 = home._cat_anchor.position
	_check(cat_pos.x > 0.0 and cat_pos.x < width and cat_pos.y > 0.0 and cat_pos.y < height,
		"%dx%d：家猫脚点在画布内" % [width, height])
	_check(is_equal_approx(home._cat_anchor.scale.x,
		clampf(float(height) / 1080.0, 0.75, 1.5)),
		"%dx%d：家猫随分辨率缩放" % [width, height])
	var art_scale := clampf(float(height) / 1080.0, 0.75, 1.5)
	var expected_actor_scale := clampf(
		art_scale / HomeType.HERO_REFERENCE_ART_SCALE, 1.0, 2.0)
	home.lane_index = 2
	home._place_hero()
	_check(is_equal_approx(home._home_actor_resolution_scale(), expected_actor_scale),
		"%dx%d：米卡按家具比例补回分辨率缩放" % [width, height])
	_check(is_equal_approx(home._actor.sprite.scale.x,
		home._actor._base_visual_scale
			* home._perspective_scale(float(HomeType.LANE_Y[HomeType.LANE_COUNT - 1]))
			* expected_actor_scale),
		"%dx%d：米卡实际显示比例包含分辨率补偿" % [width, height])
	_check(is_equal_approx(home._shadow.scale.x, expected_actor_scale),
		"%dx%d：米卡影子与分辨率补偿同步" % [width, height])
	var sprite_foot: float = home._actor.sprite.position.y \
		+ (home._actor._cell_size * 0.5 - 6.0) * home._actor.sprite.scale.y
	_check(is_equal_approx(sprite_foot, home._actor.size.y - 12.0),
		"%dx%d：放大米卡后脚点仍贴地" % [width, height])
	var hero_rect := Rect2(home._hero_anchor.position - Vector2(70.0, 215.0),
		Vector2(140.0, 215.0))
	_check(not rain_rect.intersects(hero_rect), "%dx%d：雨痕不盖米卡" % [width, height])
	for entry in [["沙发", "Sofa", Vector2(180.0, 252.0)],
			["木桩", "TrainingDummy", Vector2(90.0, 286.0)],
			["书桌", "JournalDesk", Vector2(180.0, 250.0)],
			["纸箱", "PetCarrierBoxes", Vector2(105.0, 210.0)]]:
		var prop: Node2D = home._props.get(entry[1])
		var half: Vector2 = entry[2] * art_scale
		var prop_rect := Rect2(prop.position - Vector2(half.x, half.y), half * 2.0)
		_check(not rain_rect.intersects(prop_rect),
			"%dx%d：雨痕不盖%s" % [width, height, entry[0]])

	home._open_window_view()
	await process_frame
	var window_sheet: Control = home._window_overlay.find_child("JournalSheet", true, false)
	var window_rect := window_sheet.get_global_rect()
	_check(window_rect.position.y >= 0.0 and window_rect.end.y <= height + 0.5,
		"%dx%d：窗景卡片在画布内" % [width, height])
	home._close_window_view()
	home._open_boxes_view()
	await process_frame
	var boxes_sheet: Control = home._boxes_overlay.find_child("JournalSheet", true, false)
	var boxes_rect := boxes_sheet.get_global_rect()
	_check(boxes_rect.position.x >= 0.0 and boxes_rect.position.y >= 0.0
		and boxes_rect.end.x <= width + 0.5 and boxes_rect.end.y <= height + 0.5,
		"%dx%d：纸箱故事卡片在画布内" % [width, height])
	home._close_boxes_view()
	home._open_training()
	await process_frame
	for panel_name in ["TrainingInfo", "TrainingActions", "TrainingHint"]:
		var panel: Control = home._training.find_child(panel_name, true, false)
		var panel_rect := panel.get_global_rect()
		_check(panel_rect.position.x >= 0.0 and panel_rect.position.y >= 0.0
			and panel_rect.end.x <= width + 0.5 and panel_rect.end.y <= height + 0.5,
			"%dx%d：%s 在画布内" % [width, height, panel_name])
	home._training.close()

	host.queue_free()
	await process_frame


func _test_home_flow() -> void:
	var main = MainType.new()
	root.add_child(main)
	await process_frame
	await process_frame
	main.intro.visible = false
	main._on_intro_finished()
	await process_frame

	_check(main.state == MainType.STATE_HOME, "启动动画结束后直接进入米卡的家")
	_check(main.home.visible, "家作为主界面显示")
	_check(not main.main_menu.visible, "旧主菜单不再挡在家前面")

	main._show_state(MainType.STATE_LEVELS)
	main._handle_cancel()
	_check(main.state == MainType.STATE_HOME, "选关 Esc 返回家")

	main._handle_cancel()
	_check(main.settings_panel.visible and main.home._ui_frozen, "家中 Esc 打开设置并冻结走动")
	_check(main.settings_panel.z_index > maxi(main.home._world.z_index, main.home._window_overlay.z_index),
		"设置纸面压在家具、米卡和窗景浮层之上，不穿模")
	_check(main.achievements_panel.z_index > main.home._window_overlay.z_index
		and main.confirm_dialog.z_index > main.achievements_panel.z_index,
		"成就与确认框同属大厅高层，确认框最高")
	main._handle_cancel()
	_check(not main.settings_panel.visible and not main.home._ui_frozen, "关闭设置后恢复大厅走动")

	main.home._open_window_view()
	main._handle_cancel()
	_check(main.state == MainType.STATE_HOME and not main.home._window_overlay.visible,
		"大厅浮层先于全局设置消费 Esc")

	main.queue_free()
	await process_frame


func _test_collection_flow() -> void:
	var main = MainType.new()
	root.add_child(main)
	await process_frame
	await process_frame
	main.intro.visible = false
	main._on_intro_finished()
	await process_frame

	# 家顶部多了「收集册」按钮。
	var collection_button: Button = null
	for node in main.home.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == "收集册":
			collection_button = button
	_check(collection_button != null, "家中顶部提供收集册按钮")

	var before_count := 0
	for story_id in main.game.story_seen:
		if String(story_id).begins_with("before_"):
			before_count += 1
	main._open_collection()
	_check(main.story_collection.visible and main.home._ui_frozen,
		"打开收集册时显示浮层并冻结家中走动")
	_check(main.story_collection._progress_label.text == "已收集 %d / 10 页" % before_count,
		"收集册按存档显示已收集页数")
	_check(main.story_collection.z_index == MainType.MODAL_Z,
		"收集册与其他大厅浮层同层级")

	# 从收集册重读剧情：阅读纸压在收集册之上，合纸后回到收集册。
	main._open_story_from_collection("before_1")
	_check(not main.story_collection.visible and main.story_panel.visible,
		"重读剧情时收集册让位给阅读纸")
	_check(main.story_panel.z_index > main.story_collection.z_index,
		"阅读纸层级高于收集册，不会被盖住")
	main.story_panel.finished.emit()
	_check(main.story_collection.visible and not main.story_panel.visible,
		"合纸后回到收集册而不是进关卡")

	main._handle_cancel()
	_check(not main.story_collection.visible and not main.home._ui_frozen,
		"Esc 合上册子并恢复家中走动")

	# 书桌手帐（选关页）里也有同一个入口。
	main._show_state(MainType.STATE_LEVELS)
	main.level_select.collection_pressed.emit()
	_check(main.story_collection.visible, "选关页可打开剧情收集册")
	main._close_collection()
	_check(not main.story_collection.visible, "关闭后回到选关页")

	main.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
