extends SceneTree
## 第 1 关后 10 秒插页：分镜表、播放/跳过、存档标记与主流程顺序。
#
# 跑法：
#   godot --headless --script res://tests/post_level_anim_test.gd

const PanelType = preload("res://scripts/ui/post_level_anim_panel.gd")
const MainType = preload("res://scripts/main_v2.gd")
const GameType = preload("res://scripts/game_model.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_shot_table()
	_test_boss99_memory_shot_table()
	await _test_panel_playback_and_skip()
	await _test_boss99_memory_playback_and_skip()
	await _test_main_flow_order()
	await _test_boss99_memory_main_flow_order()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_shot_table() -> void:
	_check(PanelType.SHOTS.size() == 5, "插页共 5 段画面")
	var total := 0.0
	for shot in PanelType.SHOTS:
		total += float(shot["duration"])
	_check(absf(total - 10.0) < 0.001, "5 段总时长 10 秒")
	_check(is_equal_approx(PanelType.TOTAL_DURATION, 10.0), "面板总时长常量 10 秒")

	var ids: Array[String] = []
	for shot in PanelType.SHOTS:
		ids.append(String(shot["id"]))
	_check(ids == ["city_night", "metro_gate", "city_dark", "dream_bubbles", "empty_street"],
		"段落顺序为俯瞰→闸机→熄灯→梦泡→空街")

	_check(String(PanelType.SHOTS[1]["caption"]) == "18:00 新京城下班", "第 2 段屏幕文字为下班")
	_check(String(PanelType.SHOTS[2]["caption"]) == "22:00 全城入睡", "第 3 段屏幕文字为入睡")
	_check(String(PanelType.SHOTS[3]["caption"]) == "快乐被装进统一大小的盒子",
		"第 4 段屏幕文字点明成瘾机制")
	_check(String(PanelType.SHOTS[0]["caption"]) == "", "第 1 段无屏幕文字")

	var signs: Array = PanelType.SHOTS[4]["signs"]
	_check(signs.size() == 1, "第 5 段有一块画面内牌面")
	if signs.size() == 1:
		_check(String(signs[0]["text"]) == "伏特克斯城 · 幸福指数世界第一",
			"牌面文字为伏特克斯城幸福指数")
	_check(String(PanelType.SHOTS[4]["corner"]) == "层 01 · 梦境人口 0",
		"第 5 段页角落款为层 01 · 梦境人口 0")

	_check(String(PanelType.SHOTS[2]["image"]) == String(PanelType.SHOTS[0]["image"]),
		"第 3 段复用俯瞰底图，靠压暗表现熄灯")
	_check(PanelType.SHOTS[2]["tint"] != PanelType.SHOTS[0]["tint"], "熄灯段与首段色调不同")


func _test_panel_playback_and_skip() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var panel = PanelType.new()
	host.add_child(panel)
	await process_frame
	await process_frame

	var finished := {"count": 0}
	panel.finished.connect(func() -> void: finished["count"] += 1)

	panel.start()
	_check(panel.visible, "开始播放后插页可见")
	_check(panel._image.texture != null, "首段底图已载入")
	_check(panel._caption.text == "", "首段无屏幕文字")

	panel._time = 2.5
	panel._advance_shots()
	_check(panel._shot_index == 1, "2.5 秒推进到第 2 段（地铁闸机）")
	_check(panel._caption.text == "18:00 新京城下班", "第 2 段字幕渲染")
	_check(panel._image.texture != null, "第 2 段底图已载入")

	panel._time = 4.5
	panel._advance_shots()
	_check(panel._shot_index == 2, "4.5 秒推进到第 3 段（整城熄灯）")
	_check(panel._caption.text == "22:00 全城入睡", "第 3 段字幕渲染")

	panel._time = 7.0
	panel._advance_shots()
	_check(panel._shot_index == 3, "7 秒推进到第 4 段（梦泡）")
	_check(panel._caption.text == "快乐被装进统一大小的盒子", "第 4 段字幕渲染")

	panel._time = 9.0
	panel._advance_shots()
	_check(panel._shot_index == 4, "9 秒推进到第 5 段（空街）")
	_check(panel._sign_nodes.size() == 1, "第 5 段生成画面内牌面节点")
	_check(panel._corner.text == "层 01 · 梦境人口 0", "第 5 段页角落款渲染")

	panel.handle_cancel()
	_check(finished["count"] == 1, "Esc/跳过结束插页并发出一次 finished")
	_check(not panel.visible, "结束后插页隐藏")
	panel.handle_cancel()
	_check(finished["count"] == 1, "结束后重复 Esc 不重复触发")

	panel.start()
	_check(panel.visible, "可重新播放")
	panel.finish_now()
	_check(finished["count"] == 2, "第二次播放结束再发一次 finished")

	host.queue_free()
	await process_frame


func _test_main_flow_order() -> void:
	var game = GameType.new()
	game.start_new_run()
	_check(not game.has_seen_level1_outro(), "新档默认没看过第 1 关插页")
	game.record_level1_outro_seen()
	_check(game.has_seen_level1_outro(), "播完插页写入标记")
	var snapshot: Dictionary = game.to_save()
	_check(bool(snapshot.get("level1_outro_seen", false)), "存档写入插页标记")
	var restored = GameType.new()
	restored.load_from_save(snapshot)
	_check(restored.has_seen_level1_outro(), "读档保留插页标记")
	restored.start_new_run()
	_check(not restored.has_seen_level1_outro(), "重开新局后插页重新会播")

	var main = MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	main.intro.visible = false
	main._show_state("battle")
	main.game.level = 1
	main.game.level1_outro_seen = false
	await process_frame

	_check(not main._should_play_level1_outro(true), "第 1 关后插页已停用（剧情收拢进关前手帐）")
	_check(not main._should_play_level1_outro(false), "失败不触发插页")
	main.game.level = 2
	_check(not main._should_play_level1_outro(true), "其它关卡不触发插页")
	main.game.level = 1

	main.game.level1_outro_seen = false
	main._route_battle_completion(true)
	_check(not main.level1_outro_panel.visible, "第 1 关胜利不再自动弹过场插页")
	_check(main.results_panel.visible, "第 1 关胜利直接进战绩结算")

	# 显式调用兼容接口时仍可正常收尾落标
	main.results_panel.visible = false
	main._battle_flow.start_level1_outro()
	_check(main.level1_outro_panel.visible, "显式启动插页接口保留兼容")
	main._on_level1_outro_finished()
	_check(main.results_panel.visible, "插页结束后进结算")
	_check(main.game.has_seen_level1_outro(), "插页结束后写入已看标记")

	main.queue_free()
	await process_frame


func _test_boss99_memory_shot_table() -> void:
	_check(PanelType.BOSS99_SHOTS.size() == 6, "第 3 动画《第 99 号病房》共 6 段原生字幕节拍（对齐 4 镜 15.5s 混合破壁底片）")
	var total := 0.0
	for shot in PanelType.BOSS99_SHOTS:
		total += float(shot["duration"])
	_check(absf(total - 15.5) < 0.001, "6 段节拍总时长 15.5 秒")
	_check(is_equal_approx(PanelType.BOSS99_TOTAL_DURATION, 15.5), "第 3 动画面板时长常量 15.5 秒")

	var ids: Array[String] = []
	for shot in PanelType.BOSS99_SHOTS:
		ids.append(String(shot["id"]))
	_check(ids == [
		"corridor_shadow",
		"secondhand_world",
		"smiley_boxes",
		"erase_tears",
		"memory_loop",
		"mastermind_pulse",
	], "第 3 动画 6 镜顺序与统一剧本定稿一致")

	var s0_signs: Array = PanelType.BOSS99_SHOTS[0]["signs"]
	_check(s0_signs.size() == 1 and String(s0_signs[0]["text"]) == "099 陪护室",
		"镜 1 门外陶瓷白牌叠字为 099 陪护室")
	_check(String(PanelType.BOSS99_SHOTS[0]["corner"]) == "阿卡汉姆 · 唯一受赞助病房",
		"镜 1 页角小字点明唯一受赞助病房")
	_check(String(PanelType.BOSS99_SHOTS[1]["caption"]).find("旧书和窗外的雨") >= 0,
		"镜 2 字幕回收二手人间旧书与雨")
	_check(String(PanelType.BOSS99_SHOTS[2]["caption"]).find("每个盒子里，都在笑") >= 0,
		"镜 3 字幕呼应笑脸方盒")
	_check(String(PanelType.BOSS99_SHOTS[3]["caption"]).find("只要一直快乐，就不会有人离开") >= 0,
		"镜 4 广播字埋下离别创伤指令")
	_check(String(PanelType.BOSS99_SHOTS[3]["corner"]) == "[难过 = 离开 · 已擦除]",
		"镜 4 纸角渗字为难过=离开·已擦除")
	var s4_signs: Array = PanelType.BOSS99_SHOTS[4]["signs"]
	_check(s4_signs.size() == 1 and String(s4_signs[0]["text"]) == "22:00",
		"镜 5 挂钟旁叠字卡在 22:00")
	_check(String(PanelType.BOSS99_SHOTS[5]["corner"]) == "[检测到唯一未入梦者：维修师米卡]",
		"镜 6 手帐微字点破检测到米卡")
	_check(String(PanelType.BOSS99_SHOTS[5]["caption"]) == "我把最好的梦都借给你……别醒过来。",
		"镜 6 手迹蓝字点破前 8 关造梦真相")

	# 叙事红线：核心问句严格保留给大结局第 2 段首次出现，第 3 动画不得提前使用。
	var leaked_core_line := false
	for shot in PanelType.BOSS99_SHOTS:
		if String(shot["caption"]).find("只要大家都快乐，就可以了吗") >= 0 \
				or String(shot["corner"]).find("只要大家都快乐，就可以了吗") >= 0:
			leaked_core_line = true
	_check(not leaked_core_line, "叙事红线：核心问句未在第 3 动画提前泄露")


func _test_boss99_memory_playback_and_skip() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var panel = PanelType.new()
	host.add_child(panel)
	await process_frame
	await process_frame

	var finished := {"count": 0}
	panel.finished.connect(func() -> void: finished["count"] += 1)

	# 实装无字 .ogv 就位时默认优先挂载成品目录 PRIMARY_VIDEO_PATH 真动态流
	var has_primary := FileAccess.file_exists(ProjectSettings.globalize_path(PanelType.BOSS99_PRIMARY_VIDEO_PATH))
	var has_candidate := FileAccess.file_exists(ProjectSettings.globalize_path(PanelType.BOSS99_CANDIDATE_VIDEO_PATHS[0]))
	if has_primary or has_candidate:
		panel.start_sequence(PanelType.SEQUENCE_BOSS99_MEMORY)
		_check(panel.has_video_stream(), "存在无字 .ogv 底片时默认启用 VideoStreamPlayer 真动态流")
		if has_primary:
			_check(panel.resolved_video_path() == PanelType.BOSS99_PRIMARY_VIDEO_PATH,
				"正式入库后优先挂载 res://assets/art/anim/boss99_memory/boss99_memory.ogv")
		panel.stop_immediately()

	panel.start_sequence(PanelType.SEQUENCE_BOSS99_MEMORY, "__FALLBACK__")
	_check(panel.visible, "第 3 动画开始播放后面板可见")
	_check(panel.sequence_id() == PanelType.SEQUENCE_BOSS99_MEMORY, "序列标识切换为 boss99_memory")
	_check(is_equal_approx(panel.active_duration(), 15.5), "激活总时长切换为 15.5 秒")
	_check(panel._sign_nodes.size() == 1, "镜 1 生成 099 陪护室白牌节点")
	_check(panel._corner.text == "阿卡汉姆 · 唯一受赞助病房", "镜 1 页角小字渲染")

	panel._time = 4.2
	panel._advance_shots()
	_check(panel._shot_index == 1, "4.2 秒推进到镜 2A（二手人间）")
	_check(panel._sign_nodes.is_empty(), "切入镜 2A 时清理镜 1 白牌节点不残留")
	_check(panel._caption.text.find("旧书") >= 0, "镜 2A 字幕正常更新")

	panel._time = 6.2
	panel._advance_shots()
	_check(panel._shot_index == 2, "6.2 秒推进到镜 2B（下摇移焦笑脸方盒）")
	_check(panel._caption.text.find("画了一座城") >= 0, "镜 2B 字幕正常更新")

	panel._time = 8.46
	panel._advance_shots()
	_check(panel._shot_index == 3, "8.46 秒推进到镜 3（雨滴泪痕与偏执擦除）")
	_check(panel._red_flash_overlay.color.a > 0.05, "镜 3 走廊广播暗红微光脉冲生效")
	_check(panel._corner.text == "[难过 = 离开 · 已擦除]", "镜 3 纸角渗字渲染")

	panel._time = 12.1
	panel._advance_shots()
	_check(panel._shot_index == 4, "12.1 秒推进到镜 4A（22:00 记忆卡带与撕纸破壁）")
	_check(is_equal_approx(panel._red_flash_overlay.color.a, 0.0), "离开镜 3 后暗红微光清零")
	_check(panel._sign_nodes.size() == 1, "镜 4A 生成 22:00 挂钟叠字节点")

	panel._time = 14.0
	panel._advance_shots()
	_check(panel._shot_index == 5, "14.0 秒推进到镜 4B（Pop-Noir 主脑呼吸）")
	_check(panel._caption.text == "我把最好的梦都借给你……别醒过来。", "镜 4B 手迹蓝字渲染")

	# 自然播满 15.5 秒自动结束
	panel._process(2.0)
	_check(finished["count"] == 1 and not panel.visible, "播满 15.5 秒自动收起并发出 finished")

	host.queue_free()
	await process_frame


func _test_boss99_memory_main_flow_order() -> void:
	var game = GameType.new()
	game.start_new_run()
	_check(not game.has_seen_boss99_memory(), "新档默认没看过第 9 关后第 3 动画")
	game.record_boss99_memory_seen()
	_check(game.has_seen_boss99_memory(), "播完第 3 动画写入标记")
	var snapshot: Dictionary = game.to_save()
	_check(bool(snapshot.get("boss99_memory_seen", false)), "存档写入 boss99_memory_seen")
	var restored = GameType.new()
	restored.load_from_save(snapshot)
	_check(restored.has_seen_boss99_memory(), "读档保留 boss99_memory_seen")
	restored.start_new_run()
	_check(not restored.has_seen_boss99_memory(), "重开新局重置 boss99_memory_seen")

	var main = MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	main.intro.visible = false
	main._show_state("battle")
	main.game.level = 9
	main.game.boss99_memory_seen = false
	await process_frame

	_check(main._should_play_boss99_memory(true), "第 9 关首通胜利触发《第 99 号病房》混合破壁过场")
	_check(not main._should_play_boss99_memory(false), "第 9 关失败不触发")
	main.game.level = 8
	_check(not main._should_play_boss99_memory(true), "第 8 关不触发第 3 动画")
	main.game.level = 9
	main._preview_run = true
	_check(not main._should_play_boss99_memory(true), "全关预览模式不走主线落标分支（独立无痕预览）")
	main._preview_run = false

	main.game.boss99_memory_seen = false
	main._route_battle_completion(true)
	_check(main.boss99_memory_panel.visible, "第 9 关首通胜利自动打开《第 99 号病房》过场动画")
	_check(not main.level1_outro_panel.visible, "不误开第 1 关插页")
	_check(not main.results_panel.visible, "第 3 动画播放中暂不弹出战绩结算")

	main._overlays.handle_cancel()
	_check(not main.boss99_memory_panel.visible, "Esc 可跳过第 3 动画")
	_check(not main.pause_menu.visible, "Esc 跳过不穿透打开暂停菜单")
	_check(main.results_panel.visible, "第 3 动画结束后进入第 9 关结算面板")
	_check(main.game.has_seen_boss99_memory(), "第 3 动画结束后写入 boss99_memory_seen")

	# 同一轮已看过后再次通关第 9 关，直接进结算不重复播
	main.results_panel.visible = false
	main._route_battle_completion(true)
	_check(not main.boss99_memory_panel.visible and main.results_panel.visible,
		"已看过 boss99_memory 后再通第 9 关直接进结算")

	main.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
