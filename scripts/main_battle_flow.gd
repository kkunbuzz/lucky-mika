class_name MainBattleFlow
extends RefCounted
## 战斗流程：波末幸运结算、印章与商店、战斗结束分流、结局与结算页。
#
# 战斗节点与 _wave_luck / _stamp_flow_active / _last_won 等字段仍归 host；
# host 保留同名薄委托（白盒测试与信号接线不变）。
# host 不做强类型，派生局部量一律显式标类型。

const ThemeType = preload("res://scripts/ui/paper_theme.gd")
const RealtimeBattleType = preload("res://scripts/realtime_battle.gd")
const DiceType = preload("res://scripts/dice_v2.gd")
const BattleTraitsType = preload("res://scripts/battle_traits.gd")
const AchievementsType = preload("res://scripts/achievements.gd")
const BattleRankType = preload("res://scripts/battle_rank.gd")
const PlaytestTelemetryType = preload("res://scripts/playtest_telemetry.gd")
const DEFEAT_SETTLE_DELAY := 1.25

var _host = null
## 战败延迟弹结算的自增序号：切状态、重开或进入新战斗时递增，防止旧计时器误弹结算框。
var _defeat_sequence_id: int = 0
## 标记当前 16 秒收尾大片是否由放晴大厅窗景“重温结局”发起（播完回大厅而不弹结算）。
var _finale_replay_from_home: bool = false


func initialize(host) -> void:
	_host = host


func on_battle_wave_cleared(_wave_index: int, _is_last: bool) -> void:
	_defeat_sequence_id += 1
	if _host.battle_shop == null or _host.realtime_battle == null:
		return
	# 预览局只展示战斗，不进入印章/商店/抽卡，也不写任何进度。
	if _host._preview_run:
		_host.realtime_battle.clear_intermission_vfx()
		_host.realtime_battle.resume_next_wave()
		return
	# 同一波只允许进入一次波末流程，避免重复发放/重复消费。
	if _host._stamp_flow_active or _host.battle_shop.visible or _host.lucky_stamp_panel.visible:
		return
	# 世界 VFX 的 z_index 高于普通 UI；进商店前先清掉冻结中的短命特效。
	_host.realtime_battle.clear_intermission_vfx()
	# 第 10 关最后一波就是最终 Boss：不再开无后续战斗的终局商店，
	# 但仍需结算本波幸运以写入 run_max_luck，避免末波打到 80+ 却漏掉「吉星高照」。
	if should_skip_final_wave_shop(_is_last):
		_host.realtime_battle._calc_luck()
		_host.realtime_battle.resume_next_wave()
		return
	var dice := DiceType.new()
	# ── T4 核心机制：打得好 → 幸运高 → 骰子多 → 卡品质好 ──────────────
	# 幸运按波末结算（连击取本波最高，不取瞬时值），拆解开给商店面板显示。
	var luck: int = _host.realtime_battle._calc_luck()
	var breakdown: Dictionary = _host.realtime_battle.luck_breakdown()
	# 优势骰：0-33 掷 3 颗，34-66 掷 4 颗，67-100 掷 5 颗；
	# 梦境连战每击败一位 Boss 固定奖励 5 颗优势骰超级商店 + 额外 20% 生命补给（合计 35%）。
	var is_rush: bool = bool(_host.realtime_battle.boss_rush_mode)
	var dice_count := 5 if is_rush else RealtimeBattleType.dice_count_for_luck(luck)
	if is_rush:
		_host.realtime_battle.heal_percent(0.20)
	var rolled := dice.roll(dice_count)
	var ordered: Array = RealtimeBattleType.order_roll(rolled)
	_host._wave_luck = luck
	_host._wave_breakdown = breakdown
	# 有印章先开印章面板；0 印章直接沿用原流程进商店，不弹空窗。
	if _host.realtime_battle.stamp_count() > 0:
		_host._stamp_flow_active = true
		_host.lucky_stamp_panel.open(ordered, _host.realtime_battle.stamp_count(),
			Callable(_host, "_points_for_faces"),
			Callable(_host.realtime_battle, "spend_stamps"))
		return
	open_wave_shop(ordered)


## 印章面板关闭后，用最终骰面重新排序、算点数与抽卡品质。
## 方案 3A：所有关卡最后一波打完直接通关结算，不再弹出无后续战斗的空商店。
func should_skip_final_wave_shop(is_last: bool) -> bool:
	return is_last


func on_stamp_finished(faces: Array, _stamps_left: int) -> void:
	if not _host._stamp_flow_active:
		return
	_host._stamp_flow_active = false
	if not _host._preview_run and _host.realtime_battle != null and not bool(_host.realtime_battle.boss_rush_mode):
		_host.game.stamps = clampi(int(_host.realtime_battle.stamp_count()), 0, 3)
	open_wave_shop(faces)


## 印章面板的实时预览与最终结算共用实时商店结算口径（无旧版芯片/过载、蛇眼保底 7 点）。
func points_for_faces(faces: Array) -> int:
	var dice := DiceType.new()
	var ordered: Array = RealtimeBattleType.order_roll(faces)
	var top: Array = ordered.slice(0, mini(3, ordered.size()))
	return int(dice.evaluate_wave_shop(top).get("points", 0))


func open_wave_shop(faces: Array) -> void:
	if _host.battle_shop == null or _host.realtime_battle == null:
		return
	var dice := DiceType.new()
	# 印章可能把后面的优势骰改成高值：重新降序，仍取前 3 颗结算。
	var ordered: Array = RealtimeBattleType.order_roll(faces)
	var top: Array = ordered.slice(0, mini(3, ordered.size()))
	var result := dice.evaluate_wave_shop(top)
	var points := int(result.get("points", 0))
	var description := String(result.get("description", ""))
	if bool(result.get("bonus_stamp", false)) and _host.realtime_battle.stamp_count() == 0:
		if _host.realtime_battle.grant_bonus_stamp():
			description += " · 赠应急印章 +1"
	var quality := BattleTraitsType.roll_quality(points)
	var diff: String = String(_host.realtime_battle.difficulty)
	# 按难度分级上限抽卡：普通 12 槽 5★ / 困难 10 槽 4★，敞开买卡不设单轮核心张数硬限。
	var card_provider := func() -> Array:
		return BattleTraitsType.pick_shop_cards(_host.realtime_battle.owned_traits, 3, quality, diff)
	_host.realtime_battle.heal_percent(0.15)
	var is_rush: bool = bool(_host.realtime_battle.boss_rush_mode)
	if not _host._preview_run and not is_rush:
		_host.game.stamps = clampi(int(_host.realtime_battle.stamp_count()), 0, 3)
	var core_limit := 0
	if not _host.battle_shop.trait_replaced.is_connected(Callable(self, "on_trait_replaced")):
		_host.battle_shop.trait_replaced.connect(Callable(self, "on_trait_replaced"))
	# 传"全部骰子"与当前构筑/难度给商店：点数买得起就敞开买，剩余零头自动转下波护盾。
	_host.battle_shop.open([], points, ordered, description,
		_host._wave_luck, _host._wave_breakdown, card_provider,
		_host.realtime_battle.stamp_count(), _host.realtime_battle.owned_traits, core_limit, diff)


func on_card_bought(card_id: String, _price: int) -> void:
	if _host.realtime_battle != null:
		if _host.realtime_battle.apply_trait(card_id):
			if _host._preview_run:
				# 预览局仅作用于当前战斗，绝不写入任何存档、伙伴解锁或成就。
				_host._refresh_build_overview()
				return
			var is_summon := card_id.begins_with("summon_")
			if is_summon:
				# 召唤伙伴属于跨周目客厅陪伴收集，主线与梦境连战召唤均实时记入。
				_host.game.record_ally_summoned(card_id.substr(7))
			# 梦境连战采用单局独立构筑，不污染主线持久词条存档。
			if not bool(_host.realtime_battle.boss_rush_mode):
				_host.game.remember_trait(card_id)
				_settle_meta_achievements_with_toast()
				_host._save_progress()
			elif is_summon:
				_settle_meta_achievements_with_toast()
				_host._save_progress()
			_host._refresh_build_overview()


func on_trait_replaced(old_id: String, new_id: String, _price: int) -> void:
	if _host.realtime_battle == null:
		return
	if _host.realtime_battle.replace_trait(old_id, new_id):
		if _host._preview_run:
			_host._refresh_build_overview()
			return
		if not bool(_host.realtime_battle.boss_rush_mode):
			var next_owned: Array[String] = []
			for tid in _host.realtime_battle.owned_traits:
				next_owned.append(String(tid))
			_host.game.owned_traits = next_owned
			_settle_meta_achievements_with_toast()
			_host._save_progress()
		_host._refresh_build_overview()


func _settle_meta_achievements_with_toast() -> void:
	var fresh: Array = _host._progress.settle_meta_achievements()
	for achievement_id in fresh:
		var item: Dictionary = AchievementsType.by_id(String(achievement_id))
		var title := String(item.get("name", String(achievement_id)))
		_host._show_toast("手帐印章解锁：%s ★" % title)


func on_shop_closed() -> void:
	if _host.realtime_battle != null:
		if _host.battle_shop != null and int(_host.battle_shop.last_leftover_shield) > 0:
			var bonus_shield: int = int(_host.battle_shop.last_leftover_shield)
			_host.battle_shop.last_leftover_shield = 0
			var hero = _host.realtime_battle.main_hero()
			if hero != null and is_instance_valid(hero) and hero.is_alive:
				hero.grant_shield(bonus_shield, maxi(int(hero.shield) + bonus_shield, 60), 0.0, "shop_leftover")
				_host.realtime_battle._log_event("商店余点化作 +%d 护盾带入下一波。" % bonus_shield, BattleConfig.COLOR_SUCCESS)
		_host.realtime_battle.resume_next_wave()


func on_battle_finished(won: bool) -> void:
	var is_rush: bool = _host.realtime_battle != null and bool(_host.realtime_battle.boss_rush_mode)
	var rank_ctx := {
		"won": won,
		"duration": float(_host.realtime_battle.battle_clock) if _host.realtime_battle != null else 0.0,
		"damage_taken": int(_host.realtime_battle.total_damage_taken()) if _host.realtime_battle != null else 0,
		"max_combo": int(_host.realtime_battle.run_max_combo()) if _host.realtime_battle != null else 0,
		"difficulty": String(_host.realtime_battle.difficulty) if _host.realtime_battle != null else "simple",
		"is_boss_rush": is_rush,
	}
	var rank_info := BattleRankType.evaluate(rank_ctx)
	_host._last_rank_info = rank_info
	if not _host._preview_run and _host.realtime_battle != null:
		var hero = _host.realtime_battle.main_hero()
		var hero_hp: int = int(hero.hp) if (hero != null and is_instance_valid(hero)) else 0
		var hero_max_hp: int = int(hero.max_hp) if (hero != null and is_instance_valid(hero)) else 1
		var lvl: int = int(_host.game.level) if _host.game != null else int(_host.realtime_battle.level)
		var entry := PlaytestTelemetryType.build_entry(
			lvl,
			String(rank_ctx["difficulty"]),
			won,
			float(rank_ctx["duration"]),
			int(rank_ctx["damage_taken"]),
			hero_hp,
			hero_max_hp,
			_host.realtime_battle.owned_traits,
			is_rush)
		PlaytestTelemetryType.append_entry(entry)
	if _host._preview_run:
		_host._last_achievements = []
		_host._last_won = won
		route_battle_completion(won)
		return
	if is_rush:
		if won:
			var new_best: bool = _host.game.record_boss_rush_result(
				String(rank_info.get("rank", "")), float(rank_ctx["duration"]))
			rank_info["new_best"] = new_best
			_host._last_rank_info = rank_info
			_host._save_progress()
		_host._last_achievements = []
		_host._last_won = won
		show_results()
		return
	if won:
		var new_best: bool = _host.game.record_level_rank(
			int(_host.game.level), String(rank_info.get("rank", "")), float(rank_ctx["duration"]))
		rank_info["new_best"] = new_best
		_host._last_rank_info = rank_info
		if _host.realtime_battle != null:
			_host.game.stamps = clampi(int(_host.realtime_battle.stamp_count()), 0, 3)
	_host._last_achievements = _host._progress.settle_battle(won)
	if won:
		# 真正通关本关后清除未结算标记并刷新关卡检查点，使本关购入的核心词条与印章正式固化。
		_host.game.level_checkpoint_pending = false
		_host.game._capture_level_checkpoint()
		_host._save_progress()
	else:
		# 战败立即回滚到进关前检查点并落盘，彻底杜绝“送死刷商店词条”漏洞。
		_host.game.retry_level()
		_host._save_progress()
	_host._last_won = won
	route_battle_completion(won)


## 第 10 关最终胜利（对话 3 结束后）先播放 16 秒纯情绪视觉收尾大片，再弹战绩结算页与通关留档。
func route_battle_completion(won: bool) -> void:
	_defeat_sequence_id += 1
	_host._last_won = won
	if should_play_final_ending(won):
		# 通关完成立即登记第 10 关通关与结局留档，确保当前周目 cleared_levels 含 10；进留档页时防重入不重复累加。
		_host.game.mark_level_cleared(_host.game.level)
		_host._ending_completion_recorded = false
		on_ending_sequence_finished()
		if not _host._preview_run:
			_host._save_progress()
		if should_play_ending_finale(won):
			start_ending_finale(false)
		else:
			show_results()
		return
	if _host._preview_run and should_play_ending_finale(won):
		# 全关预览通关第 10 关：完整体验 16 秒终幕演出与结算留档预览，但不写入任何存档或通关标记。
		start_ending_finale(false)
		return
	if _host._preview_run and won and _host.game != null and _host.game.level == 9 and _host.boss99_memory_panel != null:
		# 全关预览通关第 9 关：完整体验 15.5 秒《第 99 号病房》混合破壁演出，但不写入任何存档标记。
		start_boss99_memory()
		return
	if should_play_level1_outro(won):
		start_level1_outro()
		return
	if should_play_boss99_memory(won):
		start_boss99_memory()
		return
	if not won and _can_delay_defeat_results():
		var seq_id: int = _defeat_sequence_id
		var hero_snap = _host.realtime_battle.main_hero()
		if _host.results_panel != null:
			_host.results_panel.visible = false
		var timer: SceneTreeTimer = _host.get_tree().create_timer(DEFEAT_SETTLE_DELAY)
		timer.timeout.connect(_on_defeat_settle_timeout.bind(seq_id, hero_snap))
		return
	show_results()


func _can_delay_defeat_results() -> bool:
	if _host == null or not is_instance_valid(_host) or not _host.is_inside_tree() or _host.get_tree() == null:
		return false
	if String(_host.state) != String(_host.STATE_BATTLE):
		return false
	if _host.realtime_battle == null or not is_instance_valid(_host.realtime_battle):
		return false
	return bool(_host.realtime_battle.visible) and bool(_host.realtime_battle.is_visible_in_tree())


func _on_defeat_settle_timeout(seq_id: int, hero_snap) -> void:
	if seq_id != _defeat_sequence_id:
		return
	if not _can_delay_defeat_results():
		return
	if String(_host.realtime_battle.state) != "lost":
		return
	if hero_snap != null and _host.realtime_battle.main_hero() != hero_snap:
		return
	if _host.pause_menu != null and bool(_host.pause_menu.visible):
		_host._close_pause()
	show_results()


## 第 1 关后过场插页已停用：关键世界观（22:00 熄灯与量产梦盒）已收拢进关前手帐。
func should_play_level1_outro(_won: bool) -> bool:
	return false


func start_level1_outro() -> void:
	_host.results_panel.visible = false
	_host.level1_outro_panel.start()
	_host._play_music("story")


## 插页播完或被跳过：写标记、落盘，然后照常进结算。
func on_level1_outro_finished() -> void:
	_host.game.record_level1_outro_seen()
	if not _host._preview_run:
		_host._save_progress()
	show_results()


## 第 9 关胜利后《第 99 号病房》15.5 秒混合破壁过场（每轮冒险首通播一次，按钮/Esc 可跳过）。
func should_play_boss99_memory(won: bool) -> bool:
	if not won or _host.game == null or _host.boss99_memory_panel == null:
		return false
	if _host._preview_run:
		return false
	return _host.game.level == 9 and not _host.game.has_seen_boss99_memory()


func cancel_boss99_memory_silently() -> void:
	if _host.boss99_memory_panel != null and _host.boss99_memory_panel.has_method("stop_immediately"):
		_host.boss99_memory_panel.stop_immediately()


func start_boss99_memory() -> void:
	_host.results_panel.visible = false
	_host.boss99_memory_panel.start_sequence("boss99_memory")
	if _host.boss99_memory_panel.has_method("has_video_stream") and bool(_host.boss99_memory_panel.has_video_stream()):
		_host._play_music("silence")
	else:
		_host._play_music("story")


func on_boss99_memory_finished() -> void:
	if not _host._preview_run:
		_host.game.record_boss99_memory_seen()
		_host._save_progress()
	# 播完带音轨的 .ogv 后恢复静谧配乐，避免第 9 关结算页完全静音。
	_host._play_music("home_rain")
	show_results()


func is_final_level_victory(won: bool) -> bool:
	if not won or _host.game == null:
		return false
	var level: int = _host.game.level
	return level >= _host.LEVEL_MAX


func should_play_final_ending(won: bool) -> bool:
	if _host._preview_run:
		return false
	return is_final_level_victory(won)


func should_play_ending_finale(won: bool) -> bool:
	return is_final_level_victory(won) and _host.ending_finale_panel != null


func cancel_ending_finale_silently() -> void:
	_finale_replay_from_home = false
	if _host.ending_finale_panel != null:
		_host.ending_finale_panel.stop_immediately()


func start_ending_finale(from_home_replay: bool = false) -> void:
	_finale_replay_from_home = from_home_replay
	if _host.results_panel != null:
		_host.results_panel.visible = false
	if _host.pause_menu != null:
		_host.pause_menu.visible = false
	if _host.settings_panel != null:
		_host.settings_panel.visible = false
	if _host.achievements_panel != null:
		_host.achievements_panel.visible = false
	if _host.build_overview != null:
		_host.build_overview.visible = false
	if _host.story_panel != null:
		_host.story_panel.visible = false
	if from_home_replay and _host.home != null:
		_host.home.set_frozen(true)
	elif not from_home_replay and _host.realtime_battle != null:
		_host.realtime_battle.process_mode = Node.PROCESS_MODE_DISABLED
	if _host.ending_finale_panel == null:
		on_ending_finale_finished()
		return
	_host.ending_finale_panel.start()
	if bool(_host.ending_finale_panel.has_video_stream()):
		_host._play_music("silence")
	else:
		_host._play_music("story")


func replay_ending_from_home() -> void:
	start_ending_finale(true)


func on_ending_finale_finished() -> void:
	if _finale_replay_from_home:
		_finale_replay_from_home = false
		if _host.state == _host.STATE_HOME and _host.home != null:
			_host.home.set_frozen(false)
			_host.home.focus_first()
		_host._play_music("home_sunny")
		return
	# 第 10 关 16 秒终幕演出结束后直通制作人员表与通关留档，避免玩家在战绩页点返回主页错过鸣谢。
	start_ending_credits()


func _build_ending_archive() -> Dictionary:
	return {
		"date": Time.get_date_string_from_system(),
		"difficulty": "困难" if _host.game.difficulty == "hard" else "简单",
		"time": ThemeType.fmt_time(_host.realtime_battle.battle_clock),
		"damage": ThemeType.fmt_number(_host.realtime_battle.total_damage_taken()),
		"hp": battle_hp_text(),
		"traits": ThemeType.fmt_number(_host.realtime_battle.owned_traits.size()),
	}


func start_ending() -> void:
	cancel_ending_finale_silently()
	_host.results_panel.visible = false
	_host.pause_menu.visible = false
	_host.settings_panel.visible = false
	_host.achievements_panel.visible = false
	_host.build_overview.visible = false
	_host.story_panel.visible = false
	_host._ending_first_view = not _host.game.has_seen_ending()
	_host._ending_completion_recorded = false
	_host.ending_panel.start(_host._ending_first_view, _build_ending_archive())
	_host._play_music("story")


func start_ending_credits() -> void:
	cancel_ending_finale_silently()
	_host.results_panel.visible = false
	_host.pause_menu.visible = false
	_host.settings_panel.visible = false
	_host.achievements_panel.visible = false
	_host.build_overview.visible = false
	_host.story_panel.visible = false
	_host.ending_panel.start_credits_only(_build_ending_archive())
	_host._play_music("home_sunny")


func battle_hp_text() -> String:
	var hero = _host.realtime_battle.main_hero() if _host.realtime_battle != null else null
	if hero == null:
		return "0 / 0"
	return "%d / %d" % [hero.hp, hero.max_hp]


func on_ending_sequence_finished() -> void:
	if _host._preview_run:
		return
	if _host._ending_completion_recorded:
		return
	_host._ending_completion_recorded = true
	_host._progress.record_ending_seen()


func on_ending_finished() -> void:
	_host.ending_panel.visible = false
	_host._ending_completion_recorded = false
	var was_preview: bool = bool(_host._preview_run)
	if was_preview:
		_host._preview_run = false
		if _host._level != null and _host._level.has_method("restore_campaign_level_if_preview"):
			_host._level.restore_campaign_level_if_preview()
	_host._show_state(_host.STATE_HOME)
	_host._refresh_home()
	if not was_preview:
		_host._save_progress()


func show_results() -> void:
	var hero = _host.realtime_battle.main_hero()
	var hp := 0
	var max_hp := 0
	if hero != null:
		hp = hero.hp
		max_hp = hero.max_hp
	var stats := {
		"用时": ThemeType.fmt_time(_host.realtime_battle.battle_clock),
		"受到伤害": ThemeType.fmt_number(_host.realtime_battle.total_damage_taken()),
		"剩余生命": "%d / %d" % [hp, max_hp],
		"词条": ThemeType.fmt_number(_host.realtime_battle.owned_traits.size()),
		"难度": "困难" if _host.realtime_battle.difficulty == "hard" else "简单",
	}
	var names: Array = []
	for achievement_id in _host._last_achievements:
		var info := AchievementsType.by_id(String(achievement_id))
		names.append(String(info.get("name", achievement_id)))
	var is_rush: bool = _host.realtime_battle != null and bool(_host.realtime_battle.boss_rush_mode)
	var is_finale: bool = not is_rush and is_final_level_victory(bool(_host._last_won))
	var rank_info: Dictionary = _host._last_rank_info if _host.get("_last_rank_info") is Dictionary else {}
	_host.results_panel.show_result(_host._last_won, stats, names, is_finale, rank_info, is_rush)
	_host.results_panel.visible = true
	if bool(_host._last_won) and String(rank_info.get("rank", "")) != "":
		_host._play_sfx("stamp")
	if _host.results_panel._next_button != null and bool(_host._last_won) and not is_rush:
		_host.results_panel._next_button.grab_focus()
	elif _host.results_panel._retry_button != null and is_rush:
		_host.results_panel._retry_button.grab_focus()
	elif _host.results_panel._levels_button != null and not bool(_host._last_won):
		_host.results_panel._levels_button.grab_focus()


func on_next_level() -> void:
	_defeat_sequence_id += 1
	_host.results_panel.visible = false
	var level: int = _host.game.level
	if level >= _host.LEVEL_MAX:
		start_ending_credits()
		return
	_host._request_level(level + 1)


func on_retry_level() -> void:
	_defeat_sequence_id += 1
	_host.results_panel.visible = false
	if _host.realtime_battle != null and bool(_host.realtime_battle.boss_rush_mode):
		_host._start_boss_rush()
		return
	if not _host._preview_run:
		_host.game.retry_level()
	var level: int = _host.game.level
	_host._start_level(level)


func on_results_levels() -> void:
	_defeat_sequence_id += 1
	_host.results_panel.visible = false
	_host._show_state(_host.STATE_LEVELS)
	if not _host._preview_run:
		_host._save_progress()


func on_restart_level() -> void:
	_defeat_sequence_id += 1
	_host._close_pause()
	if _host.realtime_battle != null and bool(_host.realtime_battle.boss_rush_mode):
		_host._start_boss_rush()
		return
	if not _host._preview_run:
		_host.game.retry_level()
		_host._save_progress()
	var level: int = _host.game.level
	_host._start_level(level)


func return_to_menu() -> void:
	_defeat_sequence_id += 1
	var aborting_campaign_battle: bool = _host.state == _host.STATE_BATTLE \
		and not _host._preview_run \
		and _host.realtime_battle != null \
		and not bool(_host.realtime_battle.boss_rush_mode) \
		and String(_host.realtime_battle.state) != "won"
	if aborting_campaign_battle:
		_host.game.retry_level()
		_host._save_progress()
	_host.results_panel.visible = false
	_host.pause_menu.visible = false
	_host.settings_panel.visible = false
	_host.build_overview.visible = false
	_host.story_panel.visible = false
	_host.ending_panel.visible = false
	cancel_ending_finale_silently()
	cancel_boss99_memory_silently()
	_host._pending_level = 0
	_host._current_story_id = ""
	if _host._preview_run:
		_host._preview_run = false
		if _host._level != null and _host._level.has_method("restore_campaign_level_if_preview"):
			_host._level.restore_campaign_level_if_preview()
	_host._show_state(_host.STATE_HOME)
