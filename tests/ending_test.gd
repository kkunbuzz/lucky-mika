extends SceneTree
## 第 10 关结局：存档字段、触发顺序、跳过规则、Esc 层级与两档布局。
#
# 跑法：
#   godot --headless --script res://tests/ending_test.gd

const PanelType = preload("res://scripts/ui/ending_panel.gd")
const CreditsBlockType = preload("res://scripts/ui/ending_credits_block.gd")
const MainType = preload("res://scripts/main_v2.gd")
const GameType = preload("res://scripts/game_model.gd")
const SaveType = preload("res://scripts/save_manager.gd")
const ThemeType = preload("res://scripts/ui/journal_theme.gd")

var checks := 0
var failures := 0
var _save_existed := false
var _save_text := ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_backup_save()
	_test_save_semantics()
	await _test_panel_playback_and_skip()
	await _test_main_trigger_and_esc()
	_restore_save()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_save_semantics() -> void:
	var game = GameType.new()
	game.start_new_run()
	_check(not game.has_seen_ending(), "新档默认没看过结局")
	_check(game.ending_play_count == 0, "新档结局播放次数为 0")
	_check(not game.game_cleared, "新档未标记全游戏通关")

	game.record_ending_seen("2026-12-05 06:12:00")
	_check(game.has_seen_ending(), "看完结局后 ending_seen=true")
	_check(game.game_cleared and game.ending_play_count == 1, "结局记录写入通关与播放次数")
	_check(game.game_cleared_at.contains("2026-12-05"), "结局记录保存通关时间")

	var snapshot: Dictionary = game.to_save()
	_check(int(snapshot.get("version", 0)) == 4, "存档版本升到 v4")
	var restored = GameType.new()
	_check(restored.load_from_save(snapshot), "v4 存档可读取")
	_check(restored.has_seen_ending() and restored.game_cleared, "读档保留已看结局")
	_check(restored.ending_play_count == 1, "读档保留结局播放次数")

	restored.start_new_run()
	_check(restored.has_seen_ending(), "二周目新开局仍保留已看结局，可跳过")
	_check(restored.ending_play_count == 1, "二周目新开局不清空结局播放次数")

	var legacy: Dictionary = game.to_save()
	legacy["version"] = 3
	legacy.erase("ending_seen")
	legacy.erase("ending_play_count")
	legacy.erase("game_cleared")
	var migrated = GameType.new()
	_check(migrated.load_from_save(legacy), "v3 旧档可迁移")
	_check(not migrated.has_seen_ending() and migrated.ending_play_count == 0,
		"v3 旧档默认结局未看，首次仍完整播放")


func _test_panel_playback_and_skip() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var panel = PanelType.new()
	host.add_child(panel)
	await process_frame
	await process_frame

	_check(is_equal_approx(panel.total_duration(), 40.0),
		"结局总时长定稿为 40 秒")
	var expected_ids := ["shell", "directive", "hand", "shutdown", "dawn", "journal"]
	var actual_ids: Array[String] = []
	for item in panel.PHASES:
		actual_ids.append(String(item["id"]))
	_check(actual_ids == expected_ids, "结局段落顺序为裂壳→报错→放手→关梦→清晨→手帐")
	_check(String(PanelType.PHASES[0]["title"]) == "外壳裂开", "第一段标题为外壳裂开")
	_check(String(PanelType.PHASES[2]["title"]) == "手覆核心", "第三段标题为手覆核心")
	_check(String(PanelType.PHASES[3]["title"]) == "梦境逐层解封", "第四段标题为梦境逐层解封")
	_check(String(PanelType.PHASES[5]["title"]) == "手帐最后一页", "第六段标题为手帐最后一页")

	var archive := {
		"date": "2026-12-12", "difficulty": "简单", "time": "03:21",
		"damage": "18", "hp": "34 / 36", "traits": "7",
	}
	panel.start(true, archive)
	panel.set_autoplay(false)
	_check(panel.visible and panel.current_phase_id() == "shell", "首次播放从外壳裂开开始")
	_check(panel._level_image.texture != null, "左页复用第 10 关插图")
	_check(panel._phase_title.text == "外壳裂开", "段落标题同步渲染")
	_check(panel._mika_body.text.contains("外壳裂开") and panel._mika_body.text.contains("淋湿又晒干"),
		"第 1 段米卡手帐渲染新文案")
	var shell_sys: String = panel._system_body.get_parsed_text()
	_check(shell_sys.contains("陪护外壳完整度 0%") and shell_sys.contains("第 99 号病童"),
		"第 1 段系统日志揭示留守陪护核心与病童遗物画")
	panel.seek_to_phase(0, 0.65)
	_check(panel._shell_sketch != null and panel._shell_sketch.modulate.a > 0.5
		and is_zero_approx(float(panel._shell_sketch.get("face_progress"))),
		"第 1 段舞台露出壳壁内侧空白无脸小人旧蜡笔画")

	panel.seek_to_phase(1, 0.5)
	_check(panel.current_phase_id() == "directive", "可推进到系统指令段")
	var parsed: String = panel._system_body.get_parsed_text()
	_check(parsed.contains("MAKE EVERYONE HAPPY"), "系统日志出现 MAKE EVERYONE HAPPY")
	_check(parsed.contains("SADNESS") and parsed.contains("PAIN")
		and parsed.contains("GOODBYE") and parsed.contains("CHOICE"),
		"系统日志列出 SADNESS/PAIN/GOODBYE/CHOICE 四项报错")
	_check(parsed.contains("只要大家都快乐，就可以了吗？") and parsed.contains("童话、江南和太阳"),
		"第 2 段首次出现核心台词并回收前 8 关造梦遗物")
	_check(panel._clock_ghost != null and panel._clock_ghost.modulate.a > 0.1,
		"第 2 段舞台浮现卡在 22:00 的时间残影")
	_check(not panel._final_card.visible, "系统段不显示最后一句")

	panel.seek_to_phase(2, 0.5)
	_check(panel._hand.modulate.a > 0.0, "手覆核心段落显示手部剪影")
	var hand_sys: String = panel._system_body.get_parsed_text()
	_check(panel._mika_body.text.contains("擦掉眼泪画出来的笑脸")
		and hand_sys.contains("TIME LOCK 22:00 ... RELEASED")
		and hand_sys.contains("终于不是机器了"),
		"第 3 段完成米卡与 99 号双向共鸣并解锁 22:00")

	panel.seek_to_phase(3, 0.5)
	var shutdown_sys: String = panel._system_body.get_parsed_text()
	_check(shutdown_sys.contains("DREAM LAYER 10/10") and shutdown_sys.contains("DREAM LAYER 07/10")
		and shutdown_sys.contains("ALL DREAMS RELEASED"),
		"第 4 段显示十层梦境解封日志")
	_check(panel._pulse_cables.size() == 10
		and panel._pulse_cables[0].modulate.a < panel._pulse_cables[9].modulate.a,
		"第 4 段暗红脉冲线按层序逐根熄灭")

	panel.seek_to_phase(4, 0.6)
	_check(panel._warm_wash.color.a > 0.0, "清晨段出现暖色晨光")
	_check(panel._system_body.get_parsed_text().contains("CITIZENS AWAKE  84,219")
		and panel._mika_body.text.contains("统一大小的盒子里"),
		"第 5 段清晨新京唤醒全城并呼应方盒意象")

	panel.seek_to_phase(5, 0.02)
	_check(panel._final_card.visible, "最后一段显示手帐最后一页")
	_check(is_zero_approx(panel.final_face_progress()), "终页刚切入时角落小人仍为空白无脸")
	panel.seek_to_phase(5, 0.30)
	_check(panel.final_face_progress() > 0.15 and panel.final_face_progress() < 0.85,
		"终页中段正在用墨笔逐笔添画小人表情")
	panel.seek_to_phase(5, 0.75)
	_check(is_equal_approx(panel.final_face_progress(), 1.0),
		"终页后段完成带泪微弯嘴角表情添画")
	_check(panel._final_line.text == "今天，没有人被修好。", "最后一句文案正确")
	_check(panel._final_greeting != null and panel._final_greeting.text == "早安，新京城。",
		"终页底部渲染深青小字早安新京城")
	_check(panel._system_body.get_parsed_text().contains("“早安，新京城。”"),
		"终页右侧日志同步出现早安新京城")

	# 验证自动播放逐帧推进能依次跨过全部六段，不会卡在首段。
	panel.start(false, archive)
	panel._process(7.0)
	_check(panel.current_phase_id() == "directive", "自动播放推进到第 2 段")
	panel._process(8.0)
	_check(panel.current_phase_id() == "hand", "自动播放推进到第 3 段")
	panel._process(21.0)
	_check(panel.current_phase_id() == "journal", "自动播放推进到第 6 段")

	var finished := {"count": 0}
	panel.sequence_finished.connect(func() -> void: finished["count"] += 1)
	panel.start(true, archive)
	panel.set_autoplay(false)
	panel._request_skip()
	_check(panel._confirm_overlay.visible, "首次通关跳过先弹二次确认")
	_check(not panel.is_credits_visible(), "确认前不会进入制作人员表")
	_check(panel.handle_cancel() and not panel._confirm_overlay.visible,
		"Esc 先关闭跳过确认，仍停留在结局")
	_check(panel.visible and not panel.is_credits_visible(), "取消确认后结局继续")
	panel._request_skip()
	panel._on_skip_confirmed()
	_check(panel.is_credits_visible(), "首次确认跳过后进入制作人员表")
	_check(finished["count"] == 1, "跳过只触发一次 sequence_finished")
	panel.finish_sequence_now()
	_check(finished["count"] == 1, "重复完成不会重复记录结局")
	_check(panel.handle_cancel(), "制作人员表层消费 Esc")
	_check(panel.visible, "制作人员表 Esc 不穿透、不关闭")

	panel.start(false, archive)
	panel.set_autoplay(false)
	panel._request_skip()
	_check(panel.is_credits_visible(), "二周目跳过不弹确认")
	_check(finished["count"] == 2, "二周目跳过也记录一次完成")

	var returned := {"count": 0}
	panel.finished.connect(func() -> void: returned["count"] += 1)
	panel._on_return_home()
	_check(not panel.visible and returned["count"] == 1, "制作人员表可回到大厅并发出 finished")

	host.size = Vector2(1280.0, 720.0)
	panel.start(false, archive)
	panel.set_autoplay(false)
	await process_frame
	await process_frame
	panel._fit_sheets()
	var seq_rect: Rect2 = panel._sheet_root.get_global_rect()
	_check(panel._sheet_root.scale.x < 1.0, "1280×720 结局纸自动缩放")
	_check(_inside(seq_rect, 1280.0, 720.0), "1280×720 结局纸完整落在窗口内")
	panel._finish_sequence_now()
	await process_frame
	var credits_rect: Rect2 = panel._credits_sheet.get_global_rect()
	_check(_inside(credits_rect, 1280.0, 720.0), "1280×720 制作人员表完整落在窗口内")
	var credits_paper: Control = panel._credits_sheet.get_node("Paper")
	_check(credits_paper.size.y <= panel._credits_sheet.size.y + 1.0,
		"制作人员表内容不撑破纸张，缝线不穿入正文")
	_check(CreditsBlockType.STAFF_ENTRIES.size() == 8, "制作人员表保留 8 栏正式署名")
	var credit_texts := _collect_label_texts(panel._credits_sheet)
	var credit_joined := "\n".join(credit_texts)
	for expected in [
		"剧本", "小眠",
		"程序", "小眠",
		"美术", "软狗",
		"美术支持", "Max, Meowa, framer",
		"声音", "Gemini",
		"测试", "UCL25届群友",
		"审核", "CC",
		"特别鸣谢", "小埋",
		"做游戏一直是我的梦想之一。窗外大雪过，数片片繁花落，祝快乐随君身。",
		"不快乐不是故障。",
	]:
		_check(credit_joined.find(expected) >= 0, "制作人员表包含「%s」" % expected)
	_check(credit_joined.find("codex and antigravity") < 0
		and credit_joined.find("项目本地音效库") < 0
		and credit_joined.find("全量无头回归") < 0,
		"制作人员表已清除临时工程占位署名")
	_check(credit_joined.find("今天，没有人被修好") < 0,
		"制作人员表与留档卡不再重复『今天，没有人被修好』")
	_check(credit_joined.find("替别人删掉不快乐") < 0, "制作人员表寄语只保留单句，不附第二句")
	var sticker_strip: Node = panel._credits_sheet.find_child("CreditsStickerStrip", true, false)
	_check(sticker_strip != null and sticker_strip.get_child_count() == 4,
		"制作人员表左下贴纸角装配米卡与 3 只伙伴贴纸")

	host.size = Vector2(1920.0, 1080.0)
	panel.start(false, archive)
	panel.set_autoplay(false)
	await process_frame
	await process_frame
	panel._fit_sheets()
	var hd_rect: Rect2 = panel._sheet_root.get_global_rect()
	_check(_inside(hd_rect, 1920.0, 1080.0), "1920×1080 结局纸完整落在窗口内")
	var all_phases_fit := true
	for phase_idx in range(PanelType.PHASES.size()):
		panel.seek_to_phase(phase_idx, 0.7)
		await process_frame
		var seq_paper: Control = panel._sheet_root.get_node("Paper")
		if seq_paper.size.y > PanelType.SHEET_SIZE.y + 1.0:
			all_phases_fit = false
	_check(all_phases_fit, "六段新文案与终页蜡笔画均不撑破 1680×900 结局双纸")
	panel._finish_sequence_now()
	await process_frame
	var hd_credits: Rect2 = panel._credits_sheet.get_global_rect()
	_check(_inside(hd_credits, 1920.0, 1080.0),
		"1920×1080 制作人员表完整落在窗口内")
	_check(credits_paper.size.y <= panel._credits_sheet.size.y + 1.0,
		"1920×1080 制作人员表内容不撑破纸张")
	host.queue_free()
	await process_frame


func _collect_label_texts(node: Node) -> Array[String]:
	var result: Array[String] = []
	if node is Label:
		result.append(String((node as Label).text))
	for child in node.get_children():
		result.append_array(_collect_label_texts(child))
	return result


func _test_main_trigger_and_esc() -> void:
	var main = MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	main.intro.visible = false
	main._show_state("battle")
	main.game.level = 10
	main.game.ending_seen = false
	main.game.difficulty = "simple"
	await process_frame

	_check(main._should_play_final_ending(true), "第 10 关胜利判定为结局触发")
	_check(not main._should_play_final_ending(false), "失败不触发结局")
	_check(main._should_skip_final_wave_shop(true), "第 10 关最终 Boss 后跳过无意义终局商店")
	_check(not main._should_skip_final_wave_shop(false), "非最终波仍正常进波末商店")
	main._route_battle_completion(true)
	_check(main.ending_finale_panel.visible, "第 10 关胜利（对话 3 结束后）先播放 16 秒收尾大片")
	_check(not main.ending_panel.visible, "不自动播放 40s 双纸结局动画")
	_check(not main.results_panel.visible, "16 秒收尾大片播放期间暂不弹战绩结算页")
	_check(main.game.has_seen_ending() and main.game.game_cleared, "通关完成即写入已看结局与通关标记")
	_check(main.game.ending_play_count == 1, "主流程通关留档次数 +1")

	main._handle_cancel()
	_check(not main.ending_finale_panel.visible and main.ending_panel.visible and main.ending_panel.is_credits_visible(),
		"16 秒收尾大片支持 Esc 跳过并直通制作人员表与通关留档")
	_check(not main.ending_panel._sheet_root.visible and not main.pause_menu.visible,
		"直接进入制作人员表与通关留档，跳过 40s 自动播片且不穿透打开暂停")
	_check(main.game.ending_play_count == 1, "打开通关留档页不重复累加次数")

	main._handle_cancel()
	_check(main.ending_panel.visible and main.ending_panel.is_credits_visible(),
		"留档制作人员表层 Esc 被消费，不穿透关闭")
	_check(not main.pause_menu.visible, "留档层 Esc 不会在背后打开暂停")

	main.ending_panel._on_view_results()
	_check(main.results_panel.visible and not main.ending_panel.visible,
		"制作人员表点击查看本局战绩可切至全篇通关战绩页")
	_check(main.results_panel._title.text == "全篇通关", "第 10 关结算标题为全篇通关")
	_check(main.results_panel._next_button.text.contains("通关留档"), "第 10 关结算主按钮为通关留档")

	main._battle_flow.on_next_level()
	_check(not main.results_panel.visible and main.ending_panel.visible and main.ending_panel.is_credits_visible(),
		"战绩结算页点击继续后可回到通关留档/制作人员表")
	_check(main.game.ending_play_count == 1, "往返战绩页与留档页不重复累加次数")

	main.ending_panel._on_return_home()
	_check(main.state == "home" and not main.ending_panel.visible,
		"制作人员表结束后回大厅")
	_check(main.home.is_morning_clear(), "通关回到米卡的家后进入 06:12 清晨放晴态")

	# 显式调用 start_ending 兼容接口时仍保留原跳过语义
	main._show_state("battle")
	main.game.level = 10
	main._start_ending()
	_check(not main._ending_first_view, "已通关后显式打开结局序列可直接跳过")

	main.ending_panel.visible = false
	main._show_state("battle")
	main.game.level = 9
	main.game.boss99_memory_seen = true
	main._route_battle_completion(true)
	_check(not main.ending_panel.visible and not main.boss99_memory_panel.visible and main.results_panel.visible,
		"第 9 关胜利（已看过第 3 动画时）直接进普通战绩结算，不误触发第 10 关终局留档")

	main.queue_free()
	await process_frame


func _inside(rect: Rect2, width: float, height: float) -> bool:
	return rect.position.x >= -1.0 and rect.position.y >= -1.0 \
		and rect.end.x <= width + 1.0 and rect.end.y <= height + 1.0


func _backup_save() -> void:
	_save_existed = FileAccess.file_exists(SaveType.SAVE_PATH)
	if _save_existed:
		_save_text = FileAccess.get_file_as_string(SaveType.SAVE_PATH)


func _restore_save() -> void:
	if _save_existed:
		var file := FileAccess.open(SaveType.SAVE_PATH, FileAccess.WRITE)
		if file != null:
			file.store_string(_save_text)
			file.close()
	elif FileAccess.file_exists(SaveType.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveType.SAVE_PATH))


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
