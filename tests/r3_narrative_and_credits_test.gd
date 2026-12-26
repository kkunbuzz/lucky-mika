extends SceneTree
## R3（M3）专项回归测试：第 10 关高潮台词、重打跳过、手帐设定纠错、小 Boss 对白同步与头像音色、
## Esc/Tab 输入优先级、图鉴/成就防剧透、"热闹客厅"解锁、结局→制作人员表流程及圣诞礼物署名寄语。

const MainType = preload("res://scripts/main_v2.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")
const EncounterType = preload("res://scripts/battle_final_encounter_director.gd")
const DialogueBarType = preload("res://scripts/ui/battle_dialogue_bar.gd")
const StoryLibraryType = preload("res://scripts/story_library.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const CollectionPanelType = preload("res://scripts/ui/story_collection_panel.gd")
const AchievementsType = preload("res://scripts/achievements.gd")
const AchievementsPanelType = preload("res://scripts/ui/achievements_panel.gd")
const EndingPanelType = preload("res://scripts/ui/ending_panel.gd")
const CreditsBlockType = preload("res://scripts/ui/ending_credits_block.gd")

const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_boss99_dialogue_and_retry_skip()
	_test_story_library_lore_and_typo_fixes()
	await _test_miniboss_banter_sync_portraits_voices_and_inputs()
	await _test_codex_achievements_spoiler_mask_and_allies_ready()
	await _test_finale_to_credits_and_gift_dedication_layout()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_boss99_dialogue_and_retry_skip() -> void:
	# 1. Act 1 ambush_after >= 2.5s；Act 3 恢复「说明你终于不是机器了」且不提前念出「今天，没有人被修好。」
	var last_act1: Dictionary = EncounterType.DIALOGUE_1_LINES[EncounterType.DIALOGUE_1_LINES.size() - 1]
	_check(float(last_act1.get("ambush_after", 0.0)) >= 2.5,
		"第 10 关第一幕突袭读字等待时长 >= 2.5s（当前 %.2fs）" % float(last_act1.get("ambush_after", 0.0)))

	var act3_joined := ""
	var has_warm_index_5 := false
	for idx in range(EncounterType.DIALOGUE_3_LINES.size()):
		var entry: Dictionary = EncounterType.DIALOGUE_3_LINES[idx]
		act3_joined += String(entry.get("text", ""))
		if idx == 5 and String(entry.get("mood", "")) == "warm":
			has_warm_index_5 = true
	_check(act3_joined.contains("说明你终于不是机器了"),
		"第 10 关第三幕恢复原稿核心台词「说明你终于不是机器了」")
	_check(not act3_joined.contains("今天，没有人被修好"),
		"第 10 关第三幕不再提前口头念出「今天，没有人被修好。」")
	_check(has_warm_index_5, "第 10 关第三幕第 6 句保留 warm 暖光破晓转场标记")

	# 2. 战败/重开第 10 关时允许 [Space / Esc / 跳过] 一键跳过已看过幕次
	var battle := BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	battle.set_final_encounter_enabled(true)
	battle.set_level(10)
	await process_frame

	var bar: DialogueBarType = battle._final_encounter.dialogue_bar
	_check(bar != null and bar.is_active() and not bar.is_skippable(),
		"首次进入第 10 关第一幕不开启一键跳过")
	_check(not bar._skip_button.visible, "首次观看第一幕时跳过按钮隐藏")

	# 模拟战败重开
	battle.restart()
	await process_frame
	_check(bar.is_active() and bar.is_skippable(),
		"重打第 10 关第一幕自动解锁跳过选项")
	_check(bar._skip_button.visible and bar._prompt_label.text.contains("[Space / Esc / 跳过]"),
		"重打时对白栏明确显示 [Space / Esc / 跳过] 提示与跳过按钮")

	var space_ev := InputEventKey.new()
	space_ev.pressed = true
	space_ev.keycode = KEY_SPACE
	battle._unhandled_input(space_ev)
	_check(not bar.is_active() and battle._final_encounter.stage == EncounterType.STAGE_AMBUSH_RUSH,
		"重打时按 Space 一键跳过第一幕并立即切入 99 号突袭")

	battle.queue_free()
	await process_frame


func _test_story_library_lore_and_typo_fixes() -> void:
	var p4: StoryPage = StoryLibraryType.pages_for("before_4")[0]
	_check(p4.system_style == "journal" and p4.system_label == "手帐 · 第二页",
		"before_4 保持手帐第二页风格契约")
	_check(not p4.system_body.contains("蓝的孢子") and not p4.system_body.contains("梵高的星空")
		and p4.system_body.contains("小人国"),
		"before_4 修正为小人国发条虫巢 progression，消除蓝孢子星空穿帮")

	var p6: StoryPage = StoryLibraryType.pages_for("before_6")[0]
	_check(not p6.mika_body.contains("马自达") and not p6.mika_body.contains("量子传送门")
		and not p6.system_body.contains("马自达"),
		"before_6 移除 2025 马自达与量子传送门出戏词，对齐检修轨与伏特克斯城设定")

	var p8: StoryPage = StoryLibraryType.pages_for("before_8")[0]
	_check(not p8.mika_body.contains("哪里一定有问题") and p8.mika_body.contains("那里一定有问题"),
		"before_8 修正错别字『哪里一定有问题』→『那里一定有问题』")
	_check(not p8.system_body.contains("圆圆太阳") and p8.system_poem.contains("两册同翻夜"),
		"before_8 修正『圆圆太阳』语病并保留诗句『两册同翻夜』")

	var p10: StoryPage = StoryLibraryType.pages_for("before_10")[0]
	_check(not p10.mika_body.contains("餐盘早就冷透") and not p10.mika_body.contains("22:00")
		and not p10.mika_body.contains("蜡笔画"),
		"before_10 去除与 Boss 99 局内台词三重重复的餐盘/22:00/蜡笔画复述")


func _test_miniboss_banter_sync_portraits_voices_and_inputs() -> void:
	# 1. 第 2/4/6/8/9 关第 3 波小 Boss 在微对白弹出瞬间已真实出生并进入舞台可视区
	for lv in [2, 4, 6, 8, 9]:
		var battle := BattleType.new()
		root.add_child(battle)
		battle.size = Vector2(1280.0, 720.0)
		battle.set_process(false)
		battle.set_banter_enabled(true)
		battle.set_level(lv)
		await process_frame
		battle._start_wave(2)
		var boss_key: String = RosterType.boss_for_level(lv)
		var spawned_boss = null
		for e in battle.enemies:
			if e != null and is_instance_valid(e) and String(e.enemy_key) == boss_key:
				spawned_boss = e
				break
		_check(spawned_boss != null and battle._banter.is_blocking_combat(),
			"第 %d 关第 3 波微对白开启时小 Boss (%s) 已同帧刷出在场" % [lv, boss_key])
		if spawned_boss != null:
			var cam_x: float = battle.camera_focus_x()
			var half_vis: float = (battle.size.x * 0.5) / maxf(0.1, battle.battle_zoom())
			_check(float(spawned_boss.position.x) <= cam_x + half_vis + 2.0,
				"第 %d 关小 Boss 已拉入可视舞台框内再开麦" % lv)
		battle.queue_free()
		await process_frame

	# 2. 对话栏头像优先使用 BattleEnemyRig2D，非米卡音色区分各小 Boss
	var bar := DialogueBarType.new()
	root.add_child(bar)
	await process_frame
	var crystal_tex: Texture2D = bar._portrait_for("boss_v3_crystal")
	var spider_tex: Texture2D = bar._portrait_for("boss_lilliput_spider")
	var foreman_tex: Texture2D = bar._portrait_for("boss_v3_foreman")
	_check(crystal_tex != null and not (crystal_tex is AtlasTexture),
		"水晶守卫机对话头像优先走 BattleEnemyRig2D 部件立绘而非旧条带")
	_check(spider_tex != null and not (spider_tex is AtlasTexture),
		"蛛卫对话头像优先走 BattleEnemyRig2D 部件立绘而非旧条带")
	_check(foreman_tex != null, "压铸监工机对话头像可正常解析")

	var cues := [
		DialogueBarType.voice_cue_for_entry({"speaker": "boss_v3_crystal", "mood": "normal"}),
		DialogueBarType.voice_cue_for_entry({"speaker": "boss_lilliput_spider", "mood": "alert"}),
		DialogueBarType.voice_cue_for_entry({"speaker": "boss_v3_foreman", "mood": "normal"}),
		DialogueBarType.voice_cue_for_entry({"speaker": "boss_v3_poplar", "mood": "warm"}),
		DialogueBarType.voice_cue_for_entry({"speaker": "boss_v3_surgeon", "mood": "alert"}),
	]
	_check(cues[0] == "voice_crystal" and cues[1] == "voice_spider"
		and cues[2] == "voice_foreman" and cues[3] == "voice_poplar" and cues[4] == "voice_surgeon",
		"5 位小 Boss 各自映射独立音色 cue，不再全员共用 voice_99a/99b")
	bar.queue_free()
	await process_frame

	# 3. MainV2 中微对白期间按 Esc 跳过对白且不弹暂停；按 Tab 被拦截不打开构筑总览
	var main := MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	if main.intro != null and main.intro.visible:
		main._on_intro_finished()
	main.game.start_new_run()
	main._preview_run = true
	main._start_level(2)
	main.realtime_battle._start_wave(2)
	await process_frame

	_check(main.realtime_battle._banter.is_active() and main.realtime_battle.is_dialogue_active(),
		"第 2 关第 3 波小 Boss 微对白激活")
	var tab_ev := InputEventKey.new()
	tab_ev.pressed = true
	tab_ev.keycode = KEY_TAB
	main._input(tab_ev)
	_check(not main.build_overview.visible, "微对白期间按 Tab 禁止打开构筑面板")

	var esc_ev := InputEventKey.new()
	esc_ev.pressed = true
	esc_ev.keycode = KEY_ESCAPE
	main._input(esc_ev)
	_check(not main.realtime_battle._banter.is_active() and not main.pause_menu.visible,
		"微对白期间按 Esc 优先跳过微对白且绝不弹出暂停菜单")

	# 第 10 关重打对话期间 Tab 同样被拦截，Esc 跳过已看幕次而不弹暂停
	main._start_level(10)
	await process_frame
	main.realtime_battle.restart()
	await process_frame
	_check(main.realtime_battle._final_encounter.is_dialogue_active(), "第 10 关重打进入第一幕对话")
	main._input(tab_ev)
	_check(not main.build_overview.visible, "第 10 关对话期间按 Tab 禁止打开构筑面板")
	main._input(esc_ev)
	_check(not main.realtime_battle._final_encounter.is_dialogue_active() and not main.pause_menu.visible,
		"第 10 关重打对话期间按 Esc 直接跳过对话且不弹暂停菜单")

	main.queue_free()
	await process_frame


func _test_codex_achievements_spoiler_mask_and_allies_ready() -> void:
	# 1. 图鉴 99 号设定纠错、双阶段真实血量、未解锁遮罩、收集册脚标防剧透
	var roster_99 := RosterType.unit("boss99")
	_check(String(roster_99.get("desc", "")).contains("099 号病房陪护终端")
		and not String(roster_99.get("desc", "")).contains("宠物医院"),
		"99 号图鉴设定已改为『099 号病房陪护终端』")

	var host := Control.new()
	host.size = Vector2(1280.0, 720.0)
	root.add_child(host)
	var album := CollectionPanelType.new()
	host.add_child(album)
	await process_frame
	await process_frame

	album.set_codex_seen(["enemy_scout"])
	album.switch_tab(CollectionPanelType.TAB_CODEX)
	_check(not album._hint_label.text.contains("99 号"),
		"未遭遇 99 号时收集册底部提示隐藏『99 号支持切换双形态』剧透")

	album._codex_block.select_entry("boss99")
	_check(album._codex_block._detail_name_lbl.text == "??? · 未遭遇目标"
		and album._codex_block._detail_badge_lbl.text == "No.??"
		and not album._codex_block._detail_tier_lbl.text.contains("伏特克斯主脑"),
		"未解锁 99 号详情页严密遮罩编号/阶级/名字，不剧透『伏特克斯主脑』或 No.99")
	var locked_card_99: Dictionary = album._codex_block._cards["boss99"]
	_check((locked_card_99["badge_label"] as Label).text == "No.??"
		and (locked_card_99["name"] as Label).text == "??? · 未遭遇目标",
		"未解锁 99 号网格贴纸也隐藏 No.99 编号剧透")

	album.set_codex_seen(["enemy_scout", "boss99"])
	album._codex_block.select_entry("boss99")
	_check(album._hint_label.text.contains("99 号支持切换双形态"),
		"遭遇 99 号后底部恢复切换双形态提示")
	_check(album._codex_block._detail_stats_lbl.text.contains("1252 / 1532 HP（双阶段）")
		and not album._codex_block._detail_stats_lbl.text.contains("100 击 × 2 命"),
		"99 号图鉴血量文本同步为真实『1252 / 1532 HP（双阶段）』")
	host.queue_free()
	await process_frame

	# 2. dawn_0612 成就锁定遮罩
	var ach_host := Control.new()
	ach_host.size = Vector2(1280.0, 720.0)
	root.add_child(ach_host)
	var ach_panel := AchievementsPanelType.new()
	ach_host.add_child(ach_panel)
	ach_panel.set_unlocked([])
	await process_frame
	var locked_texts := _collect_label_texts(ach_panel)
	var locked_joined := "\n".join(locked_texts)
	_check(locked_joined.contains("完成最终黎明结局后解锁") and not locked_joined.contains("06:12 的初晴"),
		"dawn_0612 成就未解锁时遮罩『06:12 的初晴』剧透")
	ach_panel.set_unlocked(["dawn_0612"])
	await process_frame
	var unlocked_joined := "\n".join(_collect_label_texts(ach_panel))
	_check(unlocked_joined.contains("06:12 的初晴"),
		"dawn_0612 成就解锁后正常展示完整说明")
	ach_host.queue_free()
	await process_frame

	# 3. 累计召唤过鲨鲨/哈士奇/小白猫各 1 次即解锁「热闹客厅」成就（旧 unlocked 字段仍兼容维持）
	var main := MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	if main.intro != null and main.intro.visible:
		main._on_intro_finished()
	main.game.start_new_run()
	main.game.level = 3
	main.game.mark_level_cleared(1)
	main.game.mark_level_cleared(2)
	main._preview_run = false
	main._start_level(3)
	await process_frame

	main.game.record_ally_summoned("shark")
	main.game.record_ally_summoned("dog")
	main.realtime_battle.summon("cat")
	var fresh: Array = main._progress.settle_battle(true)
	_check(bool(main.game.unlocked.get("shark", false))
		and bool(main.game.unlocked.get("dog", false))
		and bool(main.game.unlocked.get("cat", false)),
		"通关第 3 关结算当场旧 unlocked 三位伙伴标记同步")
	_check(fresh.has("allies_ready") and main.game.unlocked_achievements.has("allies_ready"),
		"累计召唤齐鲨鲨/哈士奇/小白猫后立即解锁「热闹客厅」成就")
	main.queue_free()
	await process_frame


func _test_finale_to_credits_and_gift_dedication_layout() -> void:
	for sz in [Vector2(1280.0, 720.0), Vector2(1920.0, 1080.0)]:
		var host := Control.new()
		host.size = sz
		root.add_child(host)
		var panel := EndingPanelType.new()
		host.add_child(panel)
		await process_frame
		await process_frame
		panel.start_credits_only({
			"date": "2026-12-23", "difficulty": "简单", "time": "03:21",
			"damage": "18", "hp": "34 / 36", "traits": "7",
		})
		await process_frame
		await process_frame
		var sheet_rect: Rect2 = panel._credits_sheet.get_global_rect()
		var paper: Control = panel._credits_sheet.get_node("Paper")
		_check(sheet_rect.position.x >= -1.0 and sheet_rect.end.x <= sz.x + 1.0
			and sheet_rect.position.y >= -1.0 and sheet_rect.end.y <= sz.y + 1.0,
			"%dx%d 圣诞礼物版制作人员表完整落在窗口内" % [int(sz.x), int(sz.y)])
		_check(paper.size.y <= panel._credits_sheet.size.y + 1.0,
			"%dx%d 制作人员表与寄语折行后不撑破纸张边界" % [int(sz.x), int(sz.y)])
		var ded_lbl := panel._credits_sheet.find_child("CreditsDedication", true, false) as Label
		_check(ded_lbl != null
			and ded_lbl.text == "做游戏一直是我的梦想之一。窗外大雪过，数片片繁花落，祝快乐随君身。"
			and ded_lbl.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART,
			"%dx%d 礼物寄语原文完整展示且启用智能折行" % [int(sz.x), int(sz.y)])
		var view_res_btn := panel._credits_sheet.find_child("ViewResultsButton", true, false) as Button
		_check(view_res_btn != null and view_res_btn.visible,
			"%dx%d 制作人员表底栏提供「查看本局战绩」导航按钮" % [int(sz.x), int(sz.y)])
		host.queue_free()
		await process_frame


func _collect_label_texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	if node is Label:
		out.append(String((node as Label).text))
	for child in node.get_children():
		out.append_array(_collect_label_texts(child))
	return out


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + label)
