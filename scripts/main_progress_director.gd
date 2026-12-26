class_name MainProgressDirector
extends RefCounted
## 存档读写与成就结算：落盘、读档、通关标记、成就判定与结局留档。
#
# game 与 save_enabled 仍归 host（白盒测试直接读写）；这里只管"什么时候存、存什么"。
# host 保留 _save_progress / _load_latest_home_session 等薄委托。
# host 不做强类型，派生局部量一律显式标类型。

const SettingsType = preload("res://scripts/ui/game_settings.gd")
const SaveType = preload("res://scripts/save_manager.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func save_progress() -> void:
	if not _host.save_enabled:
		return
	_host.game.phase = "roll" if _host.state == _host.STATE_BATTLE else "title"
	SaveType.save_game(_host.game.to_save())


## 启动视频结束后先恢复存档；没有存档就保持新手帐状态，等玩家翻页时再开局。
func load_latest_session() -> void:
	if _host.game.phase != "title" or not SaveType.has_save():
		return
	var data: Dictionary = SaveType.load_game()
	if data.is_empty() or not _host.game.load_from_save(data):
		return
	_host._home_has_session = true
	SettingsType.set_difficulty(_host.game.difficulty)


## 「继续游戏」读档：成功返回 true；存档无效返回 false，由调用方决定怎么提示。
func continue_from_save() -> bool:
	var data: Dictionary = SaveType.load_game()
	if data.is_empty() or not _host.game.load_from_save(data):
		return false
	_host._home_has_session = true
	SettingsType.set_difficulty(_host.game.difficulty)
	return true


## 战斗结束后的进度结算：通关标记、图鉴收集、成就判定与落盘。返回本局新解锁的成就 id。
func settle_battle(won: bool) -> Array:
	if _host.realtime_battle != null:
		_host.game.record_codex_batch(_host.realtime_battle.encountered_enemies)
		for ally_key in _host.realtime_battle.summoned_allies_this_run:
			_host.game.record_ally_summoned(String(ally_key))
	if won:
		_host.game.mark_level_cleared(_host.game.level)
		_host.game._apply_story_unlocks()
	var context := build_achievement_context(won)
	var fresh: Array = _host.game.check_achievements(context)
	save_progress()
	return fresh


func settle_meta_achievements() -> Array:
	var context := build_achievement_context(false)
	context["allow_meta_only"] = true
	var fresh: Array = _host.game.check_achievements(context)
	if not fresh.is_empty():
		save_progress()
	return fresh


func build_achievement_context(won: bool) -> Dictionary:
	# 「热闹客厅」按跨周目累计召唤齐鲨鲨/哈士奇/小白猫各 1 次判定（不再走旧回合制自动解锁）。
	var all_allies: bool = bool(_host.game.has_all_allies_summoned())
	var max_combo := 0
	var max_luck := int(_host._wave_luck)
	var dmg_taken := 1
	var duration := 999.0
	var diff := String(_host.game.difficulty)
	var trait_cnt: int = _host.game.owned_traits.size()
	var can_read_battle: bool = _host.realtime_battle != null \
		and not bool(_host._preview_run) \
		and not bool(_host.realtime_battle.boss_rush_mode) \
		and (won or String(_host.state) == String(_host.STATE_BATTLE))
	if can_read_battle:
		max_combo = int(_host.realtime_battle.run_max_combo())
		max_luck = maxi(max_luck, int(_host.realtime_battle.run_max_luck()))
		dmg_taken = int(_host.realtime_battle.total_damage_taken())
		duration = float(_host.realtime_battle.battle_clock)
		diff = String(_host.realtime_battle.difficulty)
		trait_cnt = maxi(trait_cnt, _host.realtime_battle.owned_traits.size())
	if not all_allies and _host.realtime_battle != null and not bool(_host._preview_run):
		# 兜底校验本局已召唤过的伙伴集合（含梦境连战跨周目召唤），保证同局凑齐也能当场判定。
		var combined := {}
		for k in _host.game.summoned_allies:
			combined[String(k)] = true
		for k in _host.realtime_battle.summoned_allies_this_run:
			combined[String(k)] = true
		all_allies = combined.has("shark") and combined.has("dog") and combined.has("cat")
	return {
		"won": won,
		"level": int(_host.game.level),
		"cleared_levels": _host.game.cleared_levels.duplicate(),
		"difficulty": diff,
		"damage_taken": dmg_taken,
		"duration": duration,
		"max_combo": max_combo,
		"max_luck": max_luck,
		"trait_count": trait_cnt,
		"codex_count": _host.game.codex_seen.size(),
		"all_allies_unlocked": all_allies,
		"training_completed": bool(_host.game.training_completed),
	}


## 结局播完即留档：写入已看结局时间并落盘。
func record_ending_seen() -> void:
	_host.game.record_ending_seen(Time.get_datetime_string_from_system(false, true))
	save_progress()
