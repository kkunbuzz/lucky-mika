extends SceneTree
## M4 手帐火漆评级（S/A/B/C）、v5 存档迁移、选关勋章与 06:12「梦境连战（Boss Rush）」专项验收。
#
# 跑法：
#   godot --headless --script res://tests/m4_rank_and_boss_rush_test.gd

const BattleRankType = preload("res://scripts/battle_rank.gd")
const BossRushType = preload("res://scripts/boss_rush_director.gd")
const GameType = preload("res://scripts/game_model.gd")
const MainType = preload("res://scripts/main_v2.gd")
const ResultsType = preload("res://scripts/ui/results_panel.gd")
const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

var checks := 0
var failures := 0
var _host: Control


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_host = Control.new()
	_host.size = Vector2(1920, 1080)
	root.add_child(_host)

	_test_battle_rank_scoring()
	_test_v5_rank_persistence_and_v4_compat()
	await _test_results_wax_seal_and_level_select_medals()
	await _test_boss_rush_unlock_and_gauntlet_flow()

	_host.queue_free()
	await process_frame
	print("M4 TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_battle_rank_scoring() -> void:
	var s_res := BattleRankType.evaluate({
		"won": true, "duration": 62.0, "damage_taken": 0, "max_combo": 32, "difficulty": "simple",
	})
	_check(String(s_res["rank"]) == "S" and int(s_res["score"]) >= 88,
		"高速无伤高连击评定为 S 火漆（score=%d）" % int(s_res["score"]))

	var a_res := BattleRankType.evaluate({
		"won": true, "duration": 90.0, "damage_taken": 40, "max_combo": 18, "difficulty": "simple",
	})
	_check(String(a_res["rank"]) == "A", "稳健通关评定为 A 火漆（score=%d）" % int(a_res["score"]))

	var c_res := BattleRankType.evaluate({
		"won": true, "duration": 240.0, "damage_taken": 140, "max_combo": 4, "difficulty": "simple",
	})
	_check(String(c_res["rank"]) == "C", "超时重伤低连击评定为 C 火漆（score=%d）" % int(c_res["score"]))

	var loss_res := BattleRankType.evaluate({"won": false, "duration": 20.0, "damage_taken": 0, "max_combo": 50})
	_check(String(loss_res["rank"]) == "", "战败不颁发火漆评级")

	var hard_boost := BattleRankType.evaluate({
		"won": true, "duration": 100.0, "damage_taken": 40, "max_combo": 22, "difficulty": "hard",
	})
	_check(int(hard_boost["score"]) >= 85, "困难模式给予 +10 加分鼓励冲 S（score=%d）" % int(hard_boost["score"]))


func _test_v5_rank_persistence_and_v4_compat() -> void:
	var game := GameType.new()
	game.start_new_run()
	_check(game.record_level_rank(1, "A", 74.5), "首次通关第 1 关记录 A 为新最佳")
	_check(not game.record_level_rank(1, "B", 82.0), "更低评级 B 不覆盖历史 A")
	_check(game.best_rank_for_level(1) == "A", "历史最高评级保持 A")
	_check(game.record_level_rank(1, "S", 68.0), "更高评级 S 刷新历史最佳")
	_check(game.record_boss_rush_result("S", 185.0), "梦境连战最佳火漆评级 S 写入成功")

	var snap: Dictionary = game.to_save()
	_check(int(snap.get("version", 0)) == 4, "存档沿用兼容 v4 版本并无缝附加评级与连战字段")
	var restored := GameType.new()
	_check(restored.load_from_save(snap), "含火漆评级与连战记录的存档完整读取成功")
	_check(restored.best_rank_for_level(1) == "S", "读档恢复关卡 S 火漆评级")
	_check(restored.boss_rush_best_rank == "S" and restored.boss_rush_clears == 1,
		"读档恢复梦境连战历史最佳 S 与通关次数")

	# 向后兼容老 v4 存档
	var legacy_v4 := snap.duplicate(true)
	legacy_v4["version"] = 4
	legacy_v4.erase("level_ranks")
	legacy_v4.erase("boss_rush_best_rank")
	var legacy_game := GameType.new()
	_check(legacy_game.load_from_save(legacy_v4), "兼容读取旧版 v4 存档零报错")
	_check(legacy_game.level_ranks.is_empty(), "旧版 v4 存档评级字段默认空表")


func _test_results_wax_seal_and_level_select_medals() -> void:
	var panel := ResultsType.new()
	_host.add_child(panel)
	await process_frame
	await process_frame
	panel.show_result(true,
		{"用时": "01:02", "受到伤害": "0", "剩余生命": "180 / 180", "词条": "6", "难度": "简单"},
		[], false, {"rank": "S", "new_best": true}, false)
	_check(panel._wax_seal.visible and panel._wax_rank_label.text == "S",
		"胜利结算页盖出 S 火漆评级印章")
	_check(panel._wax_best_label.visible, "刷新最佳时亮出 NEW 标签")

	panel.show_result(true,
		{"用时": "03:05", "受到伤害": "28", "剩余生命": "152 / 180", "词条": "8", "难度": "困难"},
		[], false, {"rank": "A", "new_best": false}, true)
	_check(panel._title.text == "梦境连战制霸", "梦境连战胜利标题正确")
	_check(panel._retry_button.text == "再战连战" and not panel._next_button.visible,
		"梦境连战结算按钮切换为再战连战且隐藏下一关")
	panel.queue_free()
	await process_frame

	var ls := LevelSelectType.new()
	_host.add_child(ls)
	await process_frame
	await process_frame
	ls.set_progress(4, [1, 2, 3], {"1": "S", "2": "A"})
	var medal_1 := ls._cards[0].find_child("RankMedal", true, false) as PanelContainer
	var medal_2 := ls._cards[1].find_child("RankMedal", true, false) as PanelContainer
	var medal_3 := ls._cards[2].find_child("RankMedal", true, false) as PanelContainer
	_check(medal_1 != null and medal_1.visible and (medal_1.get_child(0) as Label).text == "S",
		"选关第 1 章封面右上角展示 S 火漆勋章")
	_check(medal_2 != null and medal_2.visible and (medal_2.get_child(0) as Label).text == "A",
		"选关第 2 章封面右上角展示 A 火漆勋章")
	_check(medal_3 != null and not medal_3.visible, "未记录评级的章节不误显火漆勋章")
	ls.queue_free()
	await process_frame


func _test_boss_rush_unlock_and_gauntlet_flow() -> void:
	var prev_shortcut := SettingsType.show_preview_shortcut()
	SettingsType.set_value("show_preview_shortcut", false)

	var main := MainType.new()
	main.save_enabled = false
	_host.add_child(main)
	await process_frame
	await process_frame
	main.intro.visible = false
	main.game.start_new_run()
	main._show_state("home")
	await process_frame

	_check(not BossRushType.is_unlocked(main.game), "未通关第 10 关前梦境连战未解锁")
	_check(not main.home._hud.boss_rush_panel.visible, "雨夜未通关家中隐藏梦境连战入口")

	# 通关第 10 关进入 06:12 清晨放晴态：自动解锁梦境连战！
	main.game.mark_level_cleared(10)
	main._refresh_home()
	_check(BossRushType.is_unlocked(main.game), "通关第 10 关进入 06:12 放晴后自动解锁梦境连战")
	_check(main.home._hud.boss_rush_panel.visible, "放晴大厅自动显现金色「梦境连战」入口")

	# 启动梦境连战：6 场纯 1v1 Boss 车轮战 + 动态切场景 + 5 骰超级商店
	main._start_boss_rush()
	await process_frame
	_check(main.state == "battle" and main.realtime_battle.boss_rush_mode,
		"点击入口成功启动梦境连战模式")
	_check(main.realtime_battle.WAVES.size() == 6, "梦境连战包含全部 6 位首领（87→84→92→95→97→99）")
	_check(main.realtime_battle.scene_id == "crystal_magic_cave",
		"第 1 战水晶守卫机自动切换至水晶洞穴视差场景")
	_check(main.realtime_battle.resolve_current_music_kind() == "miniboss",
		"前 5 战播放小 Boss 战配乐")

	# 模拟第 1 战清空：打开 5 颗优势骰超级波间商店！
	main.realtime_battle.state = "intermission"
	main._on_battle_wave_cleared(0, false)
	_check(main.battle_shop.visible, "梦境连战击破首领后打开波间商店")
	_check(main.battle_shop._dice_faces.size() == 5, "梦境连战商店固定奖励 5 颗优势骰！")
	main.battle_shop._on_skip()

	# 切到第 6 战（99 号终极对决）
	main.realtime_battle._start_wave(5)
	_check(main.realtime_battle.scene_id == "city", "第 6 战 99 号自动切换至都市终局场景")
	_check(main.realtime_battle.resolve_current_music_kind() == "boss99_p1",
		"第 6 战切换至 99 号专属终局配乐")

	# 梦境连战胜利：直接弹出梦境连战制霸结算（不重放主线第 10 关 16 秒结局大片）并记录最佳火漆
	main.realtime_battle.battle_clock = 150.0
	main._on_battle_finished(true)
	_check(main.results_panel.visible and main.results_panel._title.text == "梦境连战制霸",
		"梦境连战通关直接进入专属制霸结算页")
	_check(not main.ending_finale_panel.visible, "梦境连战通关不误播主线结局大片")
	_check(main.game.boss_rush_clears == 1 and main.game.boss_rush_best_rank != "",
		"梦境连战战绩与最佳火漆正确写入进度（%s）" % main.game.boss_rush_best_rank)

	main.queue_free()
	await process_frame
	SettingsType.set_value("show_preview_shortcut", prev_shortcut)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
