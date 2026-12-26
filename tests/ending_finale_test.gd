extends SceneTree
## 第 10 关 16 秒方案 B Pop-Noir 终幕收尾大片 + 06:12 放晴「米卡的家」专项测试。
#
# 跑法：
#   Godot --headless --path . --script res://tests/ending_finale_test.gd

const FinaleType = preload("res://scripts/ui/ending_finale_panel.gd")
const HomeType = preload("res://scripts/ui/mika_home.gd")
const MainType = preload("res://scripts/main_v2.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_finale_shots_and_journal_overlay()
	await _test_fallback_and_layout_bounds()
	await _test_sunny_home_and_replay_loop()
	await _test_preview_level10_ending_no_save_pollution()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_finale_shots_and_journal_overlay() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var panel = FinaleType.new()
	host.add_child(panel)
	await process_frame
	await process_frame

	_check(is_equal_approx(panel.total_duration(), 16.0), "终幕收尾大片总时长为 16.0 秒")
	_check(FinaleType.SHOTS.size() == 4, "终幕收尾大片固定为 4 镜结构")
	_check(panel.has_video_stream(), "默认挂载方案 B 无字 .ogv 视频流")

	var finished_counter := {"count": 0}
	panel.finished.connect(func() -> void: finished_counter["count"] += 1)

	panel.start()
	_check(panel.visible and panel.current_shot_id() == "hand_core", "启动后进入镜 1 手覆核心")
	_check(not panel._journal_overlay.visible, "镜 1 期间不显示镜 4 手帐叠层")
	for _frame_idx in range(12):
		await process_frame
	var live_tex: Texture2D = panel._video_player.get_video_texture()
	_check(panel._video_player.is_playing() and live_tex != null
		and is_equal_approx(live_tex.get_size().x, 1280.0)
		and is_equal_approx(live_tex.get_size().y, 720.0),
		"VideoStreamTheora 真实解码输出 1280x720 视频帧纹理")

	panel.seek_to_time(5.2)
	_check(panel.current_shot_id() == "ten_layers_off" and not panel._journal_overlay.visible,
		"5.2s 推进至镜 2 十层解封")

	panel.seek_to_time(9.4)
	_check(panel.current_shot_id() == "dawn_0612" and not panel._journal_overlay.visible,
		"9.4s 推进至镜 3 06:12 清晨放晴")

	panel.seek_to_time(12.05)
	_check(panel.current_shot_id() == "journal_face" and panel._journal_overlay.visible,
		"12.05s 进入镜 4 并激活原生矢量手帐叠层")
	_check(panel.final_face_progress() < 0.05, "镜 4 刚切入时无脸小人尚为空白")

	panel.seek_to_time(13.6)
	_check(panel.final_face_progress() > 0.25 and panel.final_face_progress() < 0.85,
		"镜 4 中段钢笔正在逐笔添画带泪弯嘴角表情")

	panel.seek_to_time(15.4)
	_check(is_equal_approx(panel.final_face_progress(), 1.0), "镜 4 后段完成无脸小人带泪微笑表情添画")
	_check(panel._final_line.text == "今天，没有人被修好。" and panel._final_line.modulate.a > 0.9,
		"镜 4 右下安全区清晰浮现点题句")
	_check(panel._final_greeting.text == "早安，新京城。" and panel._final_greeting.modulate.a > 0.9,
		"镜 4 右下安全区清晰浮现早安新京城")

	# 右上跳过按钮不得遮挡镜 4 右下文字安全区
	await process_frame
	var skip_rect: Rect2 = panel._skip_button.get_global_rect()
	var text_rect: Rect2 = panel._text_safe_box.get_global_rect()
	_check(not skip_rect.intersects(text_rect), "右上跳过按钮与右下手帐文字安全区零交叠")

	panel.set_autoplay(true)
	panel._process(1.0)
	_check(not panel.visible and int(finished_counter["count"]) == 1, "播满 16.0s 自动收起并发出一次 finished")
	panel.finish_now()
	_check(int(finished_counter["count"]) == 1, "重复收尾不会重复触发 finished")

	panel.seek_to_time(-5.0)
	_check(is_zero_approx(panel.current_time()) and panel.current_shot_id() == "hand_core",
		"负时间边界钳制到 0.0s 镜 1")
	panel.seek_to_time(99.0)
	_check(is_equal_approx(panel.current_time(), 16.0) and panel.current_shot_id() == "journal_face",
		"超界时间边界钳制到 16.0s 镜 4")

	# 快速重入：刚开场立刻 Esc 跳过并二次启动，Tween 不冲突、不误提前结束
	panel.start()
	panel.handle_cancel()
	panel.start()
	_check(panel.visible and is_zero_approx(panel.current_time()), "快速 Esc 后立即二次播放状态干净")
	panel.finish_now()

	host.queue_free()
	await process_frame


func _test_fallback_and_layout_bounds() -> void:
	for sz in [Vector2(1280.0, 720.0), Vector2(1920.0, 1080.0)]:
		var host := Control.new()
		host.size = sz
		root.add_child(host)
		var panel = FinaleType.new()
		host.add_child(panel)
		await process_frame
		await process_frame

		panel.start("__FALLBACK__")
		_check(panel.is_fallback_active() and not panel._video_player.visible,
			"%dx%d 无视频流时无缝回退内置 Pop-Noir 矢量舞台" % [int(sz.x), int(sz.y)])
		panel.seek_to_time(15.2)
		await process_frame
		_check(is_equal_approx(panel._journal_overlay.pivot_offset.x, sz.x * 0.5)
			and is_equal_approx(panel._journal_overlay.pivot_offset.y, sz.y * 0.5),
			"%dx%d 镜 4 运镜缩放锚点严格居中而非左上 (0,0)" % [int(sz.x), int(sz.y)])
		_check(panel._fallback_stage.scale.is_equal_approx(panel._journal_overlay.scale)
			and panel._video_player.scale.is_equal_approx(panel._journal_overlay.scale),
			"%dx%d 镜 4 底片与手帐矢量叠层同步微推缩放不漂移" % [int(sz.x), int(sz.y)])
		var sketch_rect: Rect2 = panel._sketch_mount.get_global_rect()
		var text_rect: Rect2 = panel._text_safe_box.get_global_rect()
		_check(sketch_rect.position.x >= 0.0 and sketch_rect.end.x <= sz.x + 1.0
			and sketch_rect.position.y >= 0.0 and sketch_rect.end.y <= sz.y + 1.0,
			"%dx%d 镜 4 旧蜡笔画完整落在视口内" % [int(sz.x), int(sz.y)])
		_check(text_rect.position.x >= 0.0 and text_rect.end.x <= sz.x + 1.0
			and text_rect.position.y >= 0.0 and text_rect.end.y <= sz.y + 1.0,
			"%dx%d 镜 4 右下文字安全区完整落在视口内" % [int(sz.x), int(sz.y)])
		_check(not sketch_rect.intersects(text_rect),
			"%dx%d 左页旧蜡笔画与右页文字安全区互不挤压" % [int(sz.x), int(sz.y)])
		if is_equal_approx(sz.x, 1920.0):
			host.size = Vector2(1280.0, 720.0)
			await process_frame
			await process_frame
			panel.seek_to_time(15.2)
			await process_frame
			var shrunk_text_rect: Rect2 = panel._text_safe_box.get_global_rect()
			_check(shrunk_text_rect.position.x >= 0.0 and shrunk_text_rect.end.x <= 1281.0
				and shrunk_text_rect.position.y >= 0.0 and shrunk_text_rect.end.y <= 721.0,
				"1920x1080 实时缩窗至 1280x720 后镜 4 右下文字安全区收缩回视口内")
		panel.handle_cancel()
		_check(not panel.visible, "%dx%d Esc/取消可立即收起面板" % [int(sz.x), int(sz.y)])
		host.queue_free()
		await process_frame


func _test_sunny_home_and_replay_loop() -> void:
	var main = MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	main.intro.visible = false
	main.game.start_new_run()
	main._show_state(MainType.STATE_HOME)
	await process_frame

	var home = main.home
	_check(not home.is_morning_clear(), "通关前米卡的家默认为雨夜状态")
	_check(home._rain != null and home._rain.visible, "通关前窗外正常落雨")
	_check(home._sunbeam != null and not home._sunbeam.visible, "通关前不显示清晨阳光束")

	# 模拟通关第 10 关后回到米卡的家
	main.game.cleared_levels.append(10)
	main.game.record_ending_seen("2026-12-17 06:12:00")
	main._refresh_home()
	await process_frame

	_check(home.is_morning_clear(), "第 10 关通关后米卡的家进入 06:12 清晨放晴态")
	_check(not home._rain.visible, "放晴后窗玻璃雨痕停止显示")
	_check(home._sunbeam.visible, "放晴后左窗斜射入奶油金晨光束")
	_check(home._status_label.text.contains("06:12 晴朗的清晨")
		and not home._status_label.text.contains("今天，没有人被修好"),
		"放晴大厅信息卡显示 06:12 清晨状态且不重复终局台词")

	# 窗景浮层切换为 06:12 晴空底景、自动聚焦“重温结局”按钮并支持键盘/手柄直按
	home._open_window_view()
	await process_frame
	var sunny_sky := home._window_overlay.find_child("SunnyMorningSky", true, false) as Control
	_check(sunny_sky != null and sunny_sky.visible, "放晴后推窗看景切换为 06:12 晴空晨光天际底景")
	var replay_btn := home._window_overlay.find_child("ReplayEndingButton", true, false) as Button
	_check(replay_btn != null and replay_btn.visible, "放晴后推窗看景提供重温结局按钮")
	_check(replay_btn != null and replay_btn.has_focus(), "打开放晴窗景自动聚焦重温结局按钮，支持纯键盘/手柄触发")
	replay_btn.pressed.emit()
	await process_frame
	_check(not home._window_overlay.visible and main.ending_finale_panel.visible,
		"点击重温结局关闭窗景并播放 16 秒收尾大片")
	_check(home._ui_frozen, "重温结局期间冻结大厅米卡走动")

	# 全屏重温期间方向键 / Tab 焦点必须锁死在跳过按钮自身，绝不逃逸到下层大厅按钮
	var skip_btn: Button = main.ending_finale_panel._skip_button
	_check(skip_btn.find_valid_focus_neighbor(SIDE_LEFT) == skip_btn
		and skip_btn.find_valid_focus_neighbor(SIDE_RIGHT) == skip_btn
		and skip_btn.find_valid_focus_neighbor(SIDE_TOP) == skip_btn
		and skip_btn.find_valid_focus_neighbor(SIDE_BOTTOM) == skip_btn
		and skip_btn.find_next_valid_focus() == skip_btn
		and skip_btn.find_prev_valid_focus() == skip_btn,
		"重温结局期间跳过按钮四向与 Tab 焦点严格自闭环，不逃逸至下层大厅按钮")
	var home_tab := InputEventKey.new()
	home_tab.pressed = true
	home_tab.keycode = KEY_TAB
	main._input(home_tab)
	_check(skip_btn.has_focus(), "大厅重温结局期间按 Tab 仍保持跳过按钮焦点")

	# 重温结局期间若顶层确认弹窗取消关闭，大厅必须继续保持冻结
	main._request_quit()
	main._on_confirm_cancelled()
	_check(home._ui_frozen and main.ending_finale_panel.visible,
		"重温结局期间关闭确认框不会解除大厅米卡冻结")

	main._handle_cancel()
	await process_frame
	_check(not main.ending_finale_panel.visible and main.state == MainType.STATE_HOME,
		"重温结局按 Esc 结束后直接回到放晴的米卡的家，不误弹战绩结算页")
	_check(not main.results_panel.visible and not home._ui_frozen,
		"重温结局结束后恢复大厅自由走动且不弹结算框")

	# 撕掉手帐“重开”新周目第 1 章（即便在重温结局播片中途确认重开，也必须立刻停播并恢复雨夜大厅与剧情 BGM）
	main._on_home_replay_ending()
	await process_frame
	main._pending_confirm_action = "new_game"
	main._on_confirm_accepted()
	await process_frame
	_check(not main.ending_finale_panel.visible and not home._ui_frozen,
		"重温结局中途确认重开新周目立即停播终幕大片并解除大厅冻结")
	_check(not home.is_morning_clear() and home._rain.visible,
		"新开局回到第 1 章时恢复雨夜大厅氛围")
	main.game.level = 10
	main._refresh_home()
	_check(not home.is_morning_clear(),
		"二周目尚未打通第 10 关（或仅预览第 10 关）时绝不提前剧透 06:12 放晴大厅")

	main.queue_free()
	await process_frame


func _test_preview_level10_ending_no_save_pollution() -> void:
	var main = MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	main.intro.visible = false
	main.game.start_new_run()

	main.level_select.set_preview_mode(true)
	main._on_level_chosen(10)
	await process_frame
	main._on_battle_finished(true)
	await process_frame

	_check(main.ending_finale_panel.visible, "全关预览打赢第 10 关同样可观看 16 秒终幕收尾大片")
	var tab_key := InputEventKey.new()
	tab_key.pressed = true
	tab_key.keycode = KEY_TAB
	main._input(tab_key)
	_check(not main.build_overview.visible, "终幕收尾大片播放期间按 Tab 不会在背后误开构筑总览")
	_check(main.game.cleared_levels.is_empty() and not main.game.game_cleared and not main.game.has_seen_ending(),
		"全关预览播放终幕收尾大片绝不污染真实通关存档")
	main.ending_finale_panel.finish_now()
	await process_frame
	_check(main.ending_panel.visible and main.ending_panel.is_credits_visible(),
		"全关预览看完收尾大片后直通制作人员表预览")
	main.ending_panel._on_view_results()
	await process_frame
	_check(main.results_panel.visible and main.results_panel._title.text == "全篇通关",
		"全关预览从制作人员表切换可查看全篇通关预览结算")

	main.queue_free()
	await process_frame

	# 入树前预先 set_morning_clear(true) 边界测试
	var pre_home = HomeType.new()
	pre_home.set_morning_clear(true)
	root.add_child(pre_home)
	await process_frame
	_check(pre_home.is_morning_clear() and not pre_home._rain.visible and pre_home._sunbeam.visible,
		"入树前预先调用 set_morning_clear(true) 在 _ready 后依然正确生效")
	pre_home.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
