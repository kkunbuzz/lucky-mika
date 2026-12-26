class_name GameProgressStore
extends RefCounted
## 存档与进度：落盘/读档、关卡检查点、通关标记、成就、剧情已读、结局记录与难度。
#
# host（scripts/game_model.gd）保留全部字段、常量与同名薄委托，白盒测试接口不变。
# host 不做强类型：字段/常量/方法一律经 _host.XXX 访问，返回 Variant，
# 派生局部量必须显式标类型（不能写 :=）。
# 强类型数组字段（Array[int] / Array[String]）不能直接赋裸 []，
# 否则运行时报 Invalid assignment of property；必须先建同类型局部量再赋。

const AchievementsType = preload("res://scripts/achievements.gd")
const EnemyRosterType = preload("res://scripts/enemy_roster.gd")
const BattleRankType = preload("res://scripts/battle_rank.gd")
const SUMMON_ALLY_KEYS := ["shark", "dog", "cat"]

var _host_ref: WeakRef = null
var _host:
	get:
		return _host_ref.get_ref() if _host_ref != null else null


func initialize(host) -> void:
	# 用 WeakRef 打破 LuckyMikaGame(RefCounted) 与子模块之间的循环引用，避免退出时泄漏 ObjectDB。
	_host_ref = weakref(host) if host != null else null


func to_save() -> Dictionary:
	var pending_checkpoint: bool = bool(_host.level_checkpoint_pending) and not _host.level_checkpoint.is_empty()
	var cp_traits: Variant = _host.level_checkpoint.get("owned_traits", [])
	var saved_traits: Array = (cp_traits as Array).duplicate() \
		if (pending_checkpoint and cp_traits is Array) else _host.owned_traits.duplicate()
	var saved_stamps: int = clampi(_as_int(_host.level_checkpoint.get("stamps", 0), 0), 0, 3) \
		if pending_checkpoint else clampi(int(_host.stamps), 0, 3)
	return {
		"version": _host.SAVE_VERSION,
		"phase": "roll" if _host.phase in ["battle", "level_story"] else _host.phase,
		"level": _host.level,
		"cleared_levels": _host.cleared_levels.duplicate(),
		"wave": _host.wave,
		"chips": _host.chips,
		"overload": _host.overload,
		"overload_ready": _host.overload_ready,
		"points": _host.points,
		"stats": _host.stats.duplicate(true),
		"invested": _host.invested.duplicate(true),
		"unlocked": _host.unlocked.duplicate(true),
		"story_seen": _host.story_seen.duplicate(),
		"level1_outro_seen": _host.level1_outro_seen,
		"boss99_memory_seen": _host.boss99_memory_seen,
		"ending_seen": _host.ending_seen,
		"ending_play_count": _host.ending_play_count,
		"game_cleared": _host.game_cleared,
		"game_cleared_at": _host.game_cleared_at,
		"permanent_shield": _host.permanent_shield,
		"permanent_rerolls": _host.permanent_rerolls,
		"permanent_overload_seed": _host.permanent_overload_seed,
		"owned_traits": saved_traits,
		"stamps": saved_stamps,
		"level_checkpoint": _host.level_checkpoint.duplicate(true),
		"level_checkpoint_pending": pending_checkpoint,
		"difficulty": _host.difficulty,
		"unlocked_achievements": _host.unlocked_achievements.duplicate(),
		"codex_seen": _host.codex_seen.duplicate(),
		"training_completed": _host.training_completed,
		"summoned_allies": _host.summoned_allies.duplicate(),
		"level_ranks": _host.level_ranks.duplicate(true),
		"level_best_times": _host.level_best_times.duplicate(true),
		"boss_rush_best_rank": _host.boss_rush_best_rank,
		"boss_rush_best_time": _host.boss_rush_best_time,
		"boss_rush_clears": _host.boss_rush_clears,
	}


func load_from_save(data: Dictionary) -> bool:
	var version := _as_int(data.get("version", 0), 0)
	var save_version: int = _host.SAVE_VERSION
	var max_level: int = _host.MAX_LEVEL
	var max_overload: int = _host.MAX_OVERLOAD
	# v1 没有 cleared_levels。旧档按「当前关卡之前都通关」迁移，保持旧档可继续玩。
	if version < 1 or version > save_version:
		return false
	_host.phase = _as_str(data.get("phase", "roll"), "roll")
	if _host.phase in ["game_over", "win", ""]:
		_host.phase = "roll"
	var level: int = clampi(_as_int(data.get("level", 1), 1), 1, max_level)
	_host.level = level
	var cleared: Array[int] = []
	var saved_cleared: Variant = data.get("cleared_levels", null)
	if version >= 2 and saved_cleared is Array:
		for value in saved_cleared:
			var index := _as_int(value, -1)
			if index >= 1 and index <= max_level and not cleared.has(index):
				cleared.append(index)
		cleared.sort()
	else:
		for index in range(1, level):
			cleared.append(index)
	_host.cleared_levels = cleared
	_host.wave = clampi(_as_int(data.get("wave", 1), 1), 1, 3)
	_host.chips = maxi(0, _as_int(data.get("chips", 0), 0))
	_host.overload = clampi(_as_int(data.get("overload", 0), 0), 0, max_overload)
	_host.overload_ready = _as_bool(data.get("overload_ready", false), false)
	_host.points = maxi(0, _as_int(data.get("points", 0), 0))
	_host.stats = int_dictionary(data.get("stats", _host.stats))
	_host.invested = int_dictionary(data.get("invested", _host.invested))
	_host.unlocked = _merge_unlocked(data.get("unlocked", null))
	_host.permanent_shield = maxi(0, _as_int(data.get("permanent_shield", 0), 0))
	_host.permanent_rerolls = clampi(_as_int(data.get("permanent_rerolls", 0), 0), 0, 2)
	_host.permanent_overload_seed = clampi(_as_int(data.get("permanent_overload_seed", 0), 0), 0, 2)
	var traits: Array[String] = []
	if version >= 3:
		var saved_traits: Variant = data.get("owned_traits", [])
		if saved_traits is Array:
			for value in saved_traits:
				if value != null:
					var tid := String(value)
					if tid != "":
						traits.append(tid)
	_host.owned_traits = traits
	_host.stamps = clampi(_as_int(data.get("stamps", 0), 0), 0, 3)
	_host.difficulty = _as_str(data.get("difficulty", "simple"), "simple")
	var difficulty_table: Dictionary = _host.DIFFICULTY_TABLE
	if not difficulty_table.has(_host.difficulty):
		_host.difficulty = "simple"
	var achievements: Array[String] = []
	var saved_achievements: Variant = data.get("unlocked_achievements", [])
	if saved_achievements is Array:
		for achievement_id in saved_achievements:
			if achievement_id != null:
				var aid := String(achievement_id)
				if aid != "" and not achievements.has(aid):
					achievements.append(aid)
	_host.unlocked_achievements = achievements
	var codex: Array[String] = []
	var saved_codex: Variant = data.get("codex_seen", [])
	if saved_codex is Array:
		for enemy_key in saved_codex:
			if enemy_key == null:
				continue
			var k := String(enemy_key)
			if EnemyRosterType.CODEX_KEYS.has(k) and not codex.has(k):
				codex.append(k)
	# 老存档无缝回填：根据已通关关卡自动点亮对应主线必定遭遇的机器人图鉴
	for cleared_lv in _host.cleared_levels:
		for auto_key in EnemyRosterType.enemies_for_cleared_level(int(cleared_lv)):
			if not codex.has(auto_key):
				codex.append(auto_key)
	_host.codex_seen = codex
	_host.training_completed = _as_bool(data.get("training_completed", achievements.has("training_master")), achievements.has("training_master"))
	var summoned: Array[String] = []
	var saved_summoned: Variant = data.get("summoned_allies", null)
	if saved_summoned is Array:
		for ally_key in saved_summoned:
			if ally_key == null:
				continue
			var ak := String(ally_key)
			if SUMMON_ALLY_KEYS.has(ak) and not summoned.has(ak):
				summoned.append(ak)
	elif achievements.has("allies_ready"):
		# 兼容已解锁「热闹客厅」的旧档，自动补齐三位常驻伙伴。
		for ak in SUMMON_ALLY_KEYS:
			summoned.append(ak)
	_host.summoned_allies = summoned
	var saved_ranks: Variant = data.get("level_ranks", {})
	var clean_ranks: Dictionary = {}
	if saved_ranks is Dictionary:
		for k in (saved_ranks as Dictionary).keys():
			var r := _as_str((saved_ranks as Dictionary)[k], "").to_upper()
			if BattleRankType.rank_weight(r) > 0:
				clean_ranks[String(k)] = r
	_host.level_ranks = clean_ranks
	var saved_times: Variant = data.get("level_best_times", {})
	var clean_times: Dictionary = {}
	if saved_times is Dictionary:
		for k in (saved_times as Dictionary).keys():
			var t := _as_float((saved_times as Dictionary)[k], 0.0)
			if t > 0.0:
				clean_times[String(k)] = t
	_host.level_best_times = clean_times
	var br_rank := _as_str(data.get("boss_rush_best_rank", ""), "").to_upper()
	_host.boss_rush_best_rank = br_rank if BattleRankType.rank_weight(br_rank) > 0 else ""
	_host.boss_rush_best_time = maxf(0.0, _as_float(data.get("boss_rush_best_time", 0.0), 0.0))
	_host.boss_rush_clears = maxi(0, _as_int(data.get("boss_rush_clears", 0), 0))
	var stories: Array[String] = []
	var saved_stories: Variant = data.get("story_seen", [])
	if saved_stories is Array:
		for story_id in saved_stories:
			if story_id != null:
				stories.append(String(story_id))
	_host.story_seen = stories
	_host.level1_outro_seen = _as_bool(data.get("level1_outro_seen", false), false)
	_host.boss99_memory_seen = _as_bool(data.get("boss99_memory_seen", false), false)
	_host.ending_seen = _as_bool(data.get("ending_seen", false), false)
	_host.ending_play_count = maxi(0, _as_int(data.get("ending_play_count", 0), 0))
	_host.game_cleared = _as_bool(data.get("game_cleared", _host.ending_seen), _host.ending_seen)
	_host.game_cleared_at = _as_str(data.get("game_cleared_at", ""), "")
	var raw_cp: Variant = data.get("level_checkpoint", {})
	_host.level_checkpoint = (raw_cp as Dictionary).duplicate(true) if raw_cp is Dictionary else {}
	_host.level_checkpoint_pending = _as_bool(data.get("level_checkpoint_pending", false), false)
	if _host.level_checkpoint_pending and not _host.level_checkpoint.is_empty():
		# 关内未通关前发生强退/重开，读档后立刻回滚至进关前检查点。
		restore_level_checkpoint()
		_host.level_checkpoint_pending = false
	elif _host.owned_traits.is_empty() and _host.level_checkpoint.get("owned_traits", null) is Array:
		for value in _host.level_checkpoint.get("owned_traits", []):
			if value != null:
				_host.owned_traits.append(String(value))
	_host._apply_story_unlocks()
	_host._begin_roll_phase()
	if _host.phase == "title":
		_host.phase = "roll"
	_host.changed.emit()
	return true


func capture_level_checkpoint() -> void:
	_host.level_checkpoint = {
		"level": _host.level,
		"wave": 1,
		"chips": _host.chips,
		"overload": _host.overload,
		"overload_ready": _host.overload_ready,
		"stats": _host.stats.duplicate(true),
		"invested": _host.invested.duplicate(true),
		"unlocked": _host.unlocked.duplicate(true),
		"story_seen": _host.story_seen.duplicate(),
		"permanent_shield": _host.permanent_shield,
		"permanent_rerolls": _host.permanent_rerolls,
		"permanent_overload_seed": _host.permanent_overload_seed,
		"owned_traits": _host.owned_traits.duplicate(),
		"stamps": clampi(int(_host.stamps), 0, 3),
	}


func restore_level_checkpoint() -> void:
	if _host.level_checkpoint.is_empty():
		return
	var checkpoint: Dictionary = _host.level_checkpoint
	var max_level: int = _host.MAX_LEVEL
	var max_overload: int = _host.MAX_OVERLOAD
	_host.level = clampi(_as_int(checkpoint.get("level", 1), 1), 1, max_level)
	_host.wave = clampi(_as_int(checkpoint.get("wave", 1), 1), 1, 3)
	_host.chips = maxi(0, _as_int(checkpoint.get("chips", 0), 0))
	_host.overload = clampi(_as_int(checkpoint.get("overload", 0), 0), 0, max_overload)
	_host.overload_ready = _as_bool(checkpoint.get("overload_ready", false), false)
	_host.stats = int_dictionary(checkpoint.get("stats", {}))
	_host.invested = int_dictionary(checkpoint.get("invested", {}))
	_host.unlocked = _merge_unlocked(checkpoint.get("unlocked", null))
	_host.permanent_shield = maxi(0, _as_int(checkpoint.get("permanent_shield", 0), 0))
	_host.permanent_rerolls = clampi(_as_int(checkpoint.get("permanent_rerolls", 0), 0), 0, 2)
	_host.permanent_overload_seed = clampi(_as_int(checkpoint.get("permanent_overload_seed", 0), 0), 0, 2)
	var traits: Array[String] = []
	var cp_traits: Variant = checkpoint.get("owned_traits", [])
	if cp_traits is Array:
		for value in cp_traits:
			if value != null:
				traits.append(String(value))
	_host.owned_traits = traits
	_host.stamps = clampi(_as_int(checkpoint.get("stamps", 0), 0), 0, 3)
	_host.points = 0
	var dice_values: Array[int] = []
	var locked_indices: Array[int] = []
	_host.dice_values = dice_values
	_host.locked_indices = locked_indices
	_host.last_result = {}
	_host.won_last = false
	_host.pending_shield = 0
	_host.pending_heal = 0
	_host.pending_locks = 0


func int_dictionary(source: Variant) -> Dictionary:
	var result := {}
	if source is Dictionary:
		for key in source.keys():
			result[key] = _as_int(source[key], 0)
	return result


func _as_int(value: Variant, fallback: int = 0) -> int:
	if value is int or value is float:
		return int(value)
	if value is String and (value as String).is_valid_int():
		return int(value)
	return fallback


func _as_float(value: Variant, fallback: float = 0.0) -> float:
	if value is float or value is int:
		return float(value)
	if value is String and (value as String).is_valid_float():
		return float(value)
	return fallback


func _as_bool(value: Variant, fallback: bool = false) -> bool:
	if value is bool:
		return value
	return fallback


func _as_str(value: Variant, fallback: String = "") -> String:
	if value is String:
		return value
	return fallback


func _merge_unlocked(raw: Variant) -> Dictionary:
	var merged := {"mika": true, "dog": false, "cat": false, "shark": false}
	if raw is Dictionary:
		for key in merged.keys():
			if (raw as Dictionary).has(key) and (raw as Dictionary)[key] is bool:
				merged[key] = bool((raw as Dictionary)[key])
	merged["mika"] = true
	return merged


## 难度：simple 过剧情，hard 用来挑战。
func set_difficulty(value: String) -> void:
	var difficulty_table: Dictionary = _host.DIFFICULTY_TABLE
	if not difficulty_table.has(value) or value == _host.difficulty:
		return
	_host.difficulty = value
	_host.changed.emit()


func is_hard_difficulty() -> bool:
	return _host.difficulty == "hard"


## 标记一关通关。只应由战斗胜利流程调用；失败、退出、读档都不算通关。
func mark_level_cleared(level_index: int) -> void:
	var max_level: int = _host.MAX_LEVEL
	var index := clampi(level_index, 1, max_level)
	var cleared: Array[int] = _host.cleared_levels
	if not cleared.has(index):
		cleared.append(index)
		cleared.sort()
	record_codex_batch(EnemyRosterType.enemies_for_cleared_level(index))
	_host.changed.emit()


func is_level_cleared(level_index: int) -> bool:
	var max_level: int = _host.MAX_LEVEL
	var cleared: Array[int] = _host.cleared_levels
	return cleared.has(clampi(level_index, 1, max_level))


## 可选关卡数 = 已通关最高关 + 1（至少第 1 关）。第 10 关通关后仍停在 10。
func highest_unlocked() -> int:
	var max_level: int = _host.MAX_LEVEL
	var cleared: Array[int] = _host.cleared_levels
	var highest_cleared := 0
	for index in cleared:
		highest_cleared = maxi(highest_cleared, index)
	return clampi(highest_cleared + 1, 1, max_level)


## 解锁一个成就。返回是否是新解锁的。
func unlock_achievement(achievement_id: String) -> bool:
	var unlocked_achievements: Array[String] = _host.unlocked_achievements
	if unlocked_achievements.has(achievement_id):
		return false
	unlocked_achievements.append(achievement_id)
	var item: Dictionary = AchievementsType.by_id(achievement_id)
	_host.notice.emit("成就解锁：%s" % String(item.get("name", achievement_id)), "success")
	_host.changed.emit()
	return true


## 一场战斗结束后检查成就。返回新解锁的 id 列表。
func check_achievements(context: Dictionary) -> Array[String]:
	var fresh: Array[String] = []
	var already_unlocked: Array[String] = _host.unlocked_achievements
	for achievement_id in AchievementsType.evaluate(context, already_unlocked):
		if unlock_achievement(achievement_id):
			fresh.append(achievement_id)
	return fresh


func mark_story_seen(story_id: String) -> void:
	var story_seen: Array[String] = _host.story_seen
	if not story_seen.has(story_id):
		story_seen.append(story_id)
	_host.changed.emit()


func is_story_seen(story_id: String) -> bool:
	var story_seen: Array[String] = _host.story_seen
	return story_seen.has(story_id)


## 结局演出完整看完（或二周目主动跳过）后记录。跨周目保留，
## 只影响第 10 关结局是否强制完整播放，不清空关卡进度。
## 第 1 关插页播完（或被跳过）后写入：同一轮冒险不再自动重播。
func record_level1_outro_seen() -> void:
	_host.level1_outro_seen = true


func has_seen_level1_outro() -> bool:
	return _host.level1_outro_seen


## 第 9 关《第 99 号病房》插页播完（或跳过）后写入：同一轮冒险不再自动重播。
func record_boss99_memory_seen() -> void:
	_host.boss99_memory_seen = true


func has_seen_boss99_memory() -> bool:
	return _host.boss99_memory_seen


func record_ending_seen(cleared_at: String = "") -> void:
	_host.ending_seen = true
	_host.game_cleared = true
	_host.ending_play_count = int(_host.ending_play_count) + 1
	if cleared_at != "":
		_host.game_cleared_at = cleared_at
	_host.changed.emit()


func has_seen_ending() -> bool:
	return _host.ending_seen


func record_codex_seen(enemy_key: String) -> bool:
	var key := String(enemy_key)
	if not EnemyRosterType.CODEX_KEYS.has(key):
		return false
	var codex: Array[String] = _host.codex_seen
	if codex.has(key):
		return false
	codex.append(key)
	_host.changed.emit()
	return true


func record_codex_batch(keys: Array) -> int:
	var added := 0
	for k in keys:
		if record_codex_seen(String(k)):
			added += 1
	return added


func record_training_completed() -> bool:
	if bool(_host.training_completed):
		return false
	_host.training_completed = true
	_host.changed.emit()
	return true


func record_ally_summoned(ally_key: String) -> bool:
	var key := String(ally_key)
	if not SUMMON_ALLY_KEYS.has(key):
		return false
	var list: Array[String] = _host.summoned_allies
	if list.has(key):
		return false
	list.append(key)
	_host.changed.emit()
	return true


func has_all_allies_summoned() -> bool:
	var list: Array[String] = _host.summoned_allies
	for key in SUMMON_ALLY_KEYS:
		if not list.has(key):
			return false
	return true


## 记录关卡最佳火漆评级与最快通关时间；返回 true 表示刷新了最佳评级。
func record_level_rank(level_index: int, rank: String, duration: float) -> bool:
	var key := str(clampi(level_index, 1, int(_host.MAX_LEVEL)))
	var ranks: Dictionary = _host.level_ranks
	var times: Dictionary = _host.level_best_times
	var prev_rank := String(ranks.get(key, ""))
	var is_new_best := BattleRankType.is_better(rank, prev_rank)
	if is_new_best:
		ranks[key] = rank.to_upper()
	if duration > 0.0:
		var prev_time := float(times.get(key, 0.0))
		if prev_time <= 0.0 or duration < prev_time:
			times[key] = duration
	_host.changed.emit()
	return is_new_best


func best_rank_for_level(level_index: int) -> String:
	var ranks: Dictionary = _host.level_ranks
	return String(ranks.get(str(level_index), ""))


## 记录梦境连战（Boss Rush）战绩；返回 true 表示刷新了最佳火漆评级。
func record_boss_rush_result(rank: String, duration: float) -> bool:
	var prev_rank: String = String(_host.boss_rush_best_rank)
	var is_new_best := BattleRankType.is_better(rank, prev_rank)
	if is_new_best:
		_host.boss_rush_best_rank = rank.to_upper()
	if duration > 0.0:
		var prev_time: float = float(_host.boss_rush_best_time)
		if prev_time <= 0.0 or duration < prev_time:
			_host.boss_rush_best_time = duration
	_host.boss_rush_clears = int(_host.boss_rush_clears) + 1
	_host.changed.emit()
	return is_new_best
