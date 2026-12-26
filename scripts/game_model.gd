class_name LuckyMikaGame
extends RefCounted

signal changed
signal notice(message: String, tone: String)
signal story_event(story_id: String)

const DiceType = preload("res://scripts/dice_v2.gd")
const ProgressType = preload("res://scripts/game_progress_store.gd")
const LevelTableType = preload("res://scripts/game_level_table.gd")
const DiceEconomyType = preload("res://scripts/game_dice_economy.gd")
const BattleSimType = preload("res://scripts/game_battle_sim.gd")
## v3 增加 owned_traits：失败重打/回早期关卡刷分时，已买的卡永久保留。
## v4 增加结局记录、编号图鉴、手帐火漆评级与梦境连战最佳记录（向后兼容 v1~v4）。
const SAVE_VERSION := 4
const MAX_OVERLOAD := 4
const MAX_LEVEL := 10

var dice = DiceType.new()
var rng := RandomNumberGenerator.new()

var phase := "title"
var level := 1
## 已真正通关的关卡号（只在战斗胜利时写入，失败不解锁下一关）。
var cleared_levels: Array[int] = []
var wave := 1
var chips := 0
var overload := 0
var overload_ready := false
var current_roll_uses_overload := false
var points := 0
var dice_values: Array[int] = []
var locked_indices: Array[int] = []
var lock_limit := 1
var rerolls_left := 0
var last_result: Dictionary = {}
var won_last := false
var pending_shield := 0
var pending_heal := 0
var pending_locks := 0
var permanent_shield := 0
var permanent_rerolls := 0
var permanent_overload_seed := 0
## 实时战斗里已购买的词条与持有的幸运印章；跨关与通关快照从这里同步，失败回滚到 level_checkpoint。
var owned_traits: Array[String] = []
var stamps := 0

var stats := {
	"mika_atk": 1,
	"shark_atk": 1,
	"shark_def": 0,
	"dog_atk": 1,
	"cat_heal": 1,
}
var invested := {
	"mika": 0,
	"shark": 0,
	"dog": 0,
	"cat": 0,
}
var unlocked := {
	"mika": true,
	"shark": false,
	"dog": false,
	"cat": false,
}
var story_seen: Array[String] = []
## 第 1 关通关后的 10 秒插页：每轮冒险只播一次（重开新档会重播）。
var level1_outro_seen := false
## 第 9 关通关后的《第 99 号病房》插页：每轮冒险只播一次（重开新档会重播）。
var boss99_memory_seen := false
## 跨周目保留的结局记录：看过一次后，第 10 关再通关不再强制完整播放。
var ending_seen := false
var ending_play_count := 0
var game_cleared := false
var game_cleared_at := ""
var reward_options: Array[Dictionary] = []
var battle_log: Array[String] = []
var party_state: Array[Dictionary] = []
var enemy_state: Array[Dictionary] = []
var level_checkpoint: Dictionary = {}
## 正在进行的关卡尝试尚未通关结算；若中途强退或切关，下次读档/进关自动回滚至进关前检查点。
var level_checkpoint_pending := false
## 难度：simple 过剧情，hard 用来挑战（加敌人 + 加数值）。
var difficulty := "simple"
## 已解锁的成就 id。
var unlocked_achievements: Array[String] = []
## 已在主线遭遇/记录的伏特克斯编号机器人 key（跨周目保留，跟成就/图鉴收集一致）。
var codex_seen: Array[String] = []
## 客厅木桩 5 项出招签注是否已全满盖章（跨周目保留）。
var training_completed := false
## 累计在实战中召唤过的伙伴 key（shark / dog / cat，跨周目保留，用于解锁客厅常驻陪伴与「热闹客厅」成就）。
var summoned_allies: Array[String] = []
## 各关卡历史最佳火漆评级（"1".."10" -> "S"/"A"/"B"/"C"）与最佳用时（跨周目保留）。
var level_ranks: Dictionary = {}
var level_best_times: Dictionary = {}
## 梦境连战（Boss Rush）历史最佳评级、最快用时与通关次数（跨周目保留）。
var boss_rush_best_rank := ""
var boss_rush_best_time := 0.0
var boss_rush_clears := 0

## 存档与进度模块（scripts/game_progress_store.gd）。
var _progress = null
## 关卡表模块（scripts/game_level_table.gd）。
var _level_table = null
## 词条与骰子模块（scripts/game_dice_economy.gd）。
var _dice_economy = null
## 旧回合制战斗模拟模块（scripts/game_battle_sim.gd）。
var _battle_sim = null

const DIFFICULTY_TABLE := {
	"simple": {"enemy_hp": 1.0, "enemy_atk": 1.0, "extra_enemies": 0},
	"hard": {"enemy_hp": 1.6, "enemy_atk": 1.35, "extra_enemies": 2},
}

## 关卡 → 视差场景（背景分层）。十关各对应一套独立场景。
const LEVEL_SCENES := {
	1: "rain_street",
	2: "crystal_magic_cave",
	3: "mushroom_garden",
	4: "lilliput",
	5: "clockwork_sky_city",
	6: "gear_factory",
	7: "jiangnan_water_town",
	8: "poplar_forest",
	9: "hospital",
	10: "city",
}


func scene_for_level(level_index: int) -> String:
	return _level_table.scene_for_level(level_index)

const STAT_HERO := {
	"mika_atk": "mika",
	"shark_atk": "shark",
	"shark_def": "shark",
	"dog_atk": "dog",
	"cat_heal": "cat",
}

const ALLOC_LABELS := {
	"mika_atk": "米卡攻击",
	"shark_atk": "鲨鲨攻击",
	"shark_def": "鲨鲨防御",
	"dog_atk": "哈士奇攻击",
	"cat_heal": "小白猫回复",
}

## 普通敌人的名字不再单独维护，统一走 LuckyEnemyRoster（编号制，docs/025）。


func _init() -> void:
	_progress = ProgressType.new()
	_progress.initialize(self)
	_level_table = LevelTableType.new()
	_level_table.initialize(self)
	_dice_economy = DiceEconomyType.new()
	_dice_economy.initialize(self)
	_battle_sim = BattleSimType.new()
	_battle_sim.initialize(self)
	rng.randomize()
	_reset_run_state()


func start_new_run() -> void:
	_reset_run_state()
	phase = "roll"
	_capture_level_checkpoint()
	changed.emit()


func _reset_run_state() -> void:
	phase = "title"
	level = 1
	cleared_levels = []
	wave = 1
	chips = 0
	overload = 0
	overload_ready = false
	current_roll_uses_overload = false
	points = 0
	dice_values = []
	locked_indices = []
	lock_limit = 1
	rerolls_left = 0
	last_result = {}
	won_last = false
	pending_shield = 0
	pending_heal = 0
	pending_locks = 0
	permanent_shield = 0
	permanent_rerolls = 0
	permanent_overload_seed = 0
	owned_traits = []
	stamps = 0
	level1_outro_seen = false
	boss99_memory_seen = false
	stats = {
		"mika_atk": 1,
		"shark_atk": 1,
		"shark_def": 0,
		"dog_atk": 1,
		"cat_heal": 1,
	}
	invested = {"mika": 0, "shark": 0, "dog": 0, "cat": 0}
	unlocked = {"mika": true, "shark": false, "dog": false, "cat": false}
	story_seen = []
	reward_options = []
	battle_log = []
	party_state = []
	enemy_state = []
	level_checkpoint = {}
	level_checkpoint_pending = false


func _dice_count() -> int:
	return _dice_economy.dice_count()


func roll_dice() -> bool:
	return _dice_economy.roll_dice()


func toggle_lock(index: int) -> bool:
	return _dice_economy.toggle_lock(index)


func reroll_dice() -> bool:
	return _dice_economy.reroll_dice()


func accept_roll() -> bool:
	return _dice_economy.accept_roll()


func allocate(stat_key: String) -> bool:
	return _dice_economy.allocate(stat_key)


func add_all_points(stat_key: String) -> bool:
	return _dice_economy.add_all_points(stat_key)


func exchange(kind: String) -> bool:
	return _dice_economy.exchange(kind)


func start_battle() -> bool:
	if phase != "alloc":
		return false
	phase = "battle"
	points = 0
	var result := _simulate_battle()
	battle_log = result.get("log", [])
	won_last = bool(result.get("won", false))
	party_state = result.get("party", [])
	enemy_state = result.get("enemies", [])
	pending_shield = 0
	pending_heal = 0
	if won_last:
		phase = "battle_done"
		notice.emit("战斗胜利！", "success")
	else:
		phase = "game_over"
		notice.emit("队伍被击溃。可以重试本关。", "danger")
	changed.emit()
	return won_last


func advance_wave() -> bool:
	if phase != "battle_done" or not won_last:
		return false
	if wave < 3:
		wave += 1
		_begin_roll_phase()
		return true
	phase = "level_story"
	changed.emit()
	return true


func complete_level_after_story() -> void:
	if phase != "level_story":
		return
	if level >= MAX_LEVEL:
		phase = "win"
		changed.emit()
		return
	reward_options = _make_reward_options()
	phase = "level_clear"
	changed.emit()


func apply_reward(index: int) -> bool:
	if phase != "level_clear" or index < 0 or index >= reward_options.size():
		return false
	var option: Dictionary = reward_options[index]
	match String(option.get("kind", "")):
		"stat":
			var stat_key := String(option.get("stat", "mika_atk"))
			stats[stat_key] = int(stats[stat_key]) + 2
		"shield":
			permanent_shield += 8
		"overload":
			permanent_overload_seed = mini(2, permanent_overload_seed + 1)
		"reroll":
			permanent_rerolls = mini(2, permanent_rerolls + 1)
	level += 1
	wave = 1
	_apply_story_unlocks()
	_begin_roll_phase()
	_capture_level_checkpoint()
	return true


func remember_trait(trait_id: String) -> void:
	_dice_economy.remember_trait(trait_id)


func retry_level() -> void:
	if level_checkpoint.is_empty():
		start_new_run()
		return
	_restore_level_checkpoint()
	level_checkpoint_pending = false
	_begin_roll_phase()


func finish_game() -> void:
	phase = "win"
	changed.emit()


func prepare_title() -> void:
	phase = "title"
	changed.emit()


func set_difficulty(value: String) -> void:
	_progress.set_difficulty(value)


func is_hard_difficulty() -> bool:
	return _progress.is_hard_difficulty()


func mark_level_cleared(level_index: int) -> void:
	_progress.mark_level_cleared(level_index)


func is_level_cleared(level_index: int) -> bool:
	return _progress.is_level_cleared(level_index)


func highest_unlocked() -> int:
	return _progress.highest_unlocked()


func unlock_achievement(achievement_id: String) -> bool:
	return _progress.unlock_achievement(achievement_id)


func check_achievements(context: Dictionary) -> Array[String]:
	return _progress.check_achievements(context)


func mark_story_seen(story_id: String) -> void:
	_progress.mark_story_seen(story_id)


func is_story_seen(story_id: String) -> bool:
	return _progress.is_story_seen(story_id)


func record_level1_outro_seen() -> void:
	_progress.record_level1_outro_seen()


func has_seen_level1_outro() -> bool:
	return _progress.has_seen_level1_outro()


func record_boss99_memory_seen() -> void:
	_progress.record_boss99_memory_seen()


func has_seen_boss99_memory() -> bool:
	return _progress.has_seen_boss99_memory()


func record_ending_seen(cleared_at: String = "") -> void:
	_progress.record_ending_seen(cleared_at)


func has_seen_ending() -> bool:
	return _progress.has_seen_ending()


func record_codex_seen(enemy_key: String) -> bool:
	return _progress.record_codex_seen(enemy_key)


func record_codex_batch(keys: Array) -> int:
	return _progress.record_codex_batch(keys)


func record_training_completed() -> bool:
	return _progress.record_training_completed()


func record_ally_summoned(ally_key: String) -> bool:
	return _progress.record_ally_summoned(ally_key)


func has_all_allies_summoned() -> bool:
	return _progress.has_all_allies_summoned()


func get_story_id_for_level() -> String:
	return _level_table.get_story_id_for_level()


func get_boss_story_id() -> String:
	return _level_table.get_boss_story_id()


func get_alloc_label(stat_key: String) -> String:
	return _dice_economy.get_alloc_label(stat_key)


func get_ability_summary() -> String:
	return _dice_economy.get_ability_summary()


func get_team_synergy_summary() -> String:
	return _dice_economy.get_team_synergy_summary()


func _begin_roll_phase() -> void:
	phase = "roll"
	points = 0
	dice_values = []
	locked_indices = []
	last_result = {}
	won_last = false
	pending_shield = 0
	pending_heal = 0
	overload = maxi(overload, permanent_overload_seed)
	if bool(unlocked["dog"]) and bool(unlocked["cat"]) and bool(unlocked["shark"]):
		overload = mini(MAX_OVERLOAD, overload + 1)
	changed.emit()


func _apply_story_unlocks() -> void:
	_level_table.apply_story_unlocks()


func _capture_level_checkpoint() -> void:
	_progress.capture_level_checkpoint()


func _restore_level_checkpoint() -> void:
	_progress.restore_level_checkpoint()


func _int_dictionary(source: Variant) -> Dictionary:
	return _progress.int_dictionary(source)


func _build_party() -> Array[Dictionary]:
	return _battle_sim.build_party()


func _make_enemies() -> Array[Dictionary]:
	return _level_table.make_enemies()


func _simulate_battle() -> Dictionary:
	return _battle_sim.simulate_battle()


func _apply_boss_round_start(boss: Dictionary, round_number: int, log: Array[String], _enemies: Array, _party: Array) -> void:
	_battle_sim.apply_boss_round_start(boss, round_number, log, _enemies, _party)


func _apply_boss_round_attack(boss: Dictionary, round_number: int, log: Array[String], _enemies: Array, _party: Array) -> void:
	_battle_sim.apply_boss_round_attack(boss, round_number, log, _enemies, _party)


func _attack_enemy(unit: Dictionary, enemy: Dictionary, log: Array[String], scale: float = 1.0, prefix: String = "") -> void:
	_battle_sim.attack_enemy(unit, enemy, log, scale, prefix)


func _attack_party(enemy: Dictionary, party: Array, log: Array[String]) -> void:
	_battle_sim.attack_party(enemy, party, log)


func _heal_party(healer: Dictionary, party: Array, log: Array[String]) -> void:
	_battle_sim.heal_party(healer, party, log)


func _first_alive_enemy_index(enemies: Array) -> int:
	return _battle_sim.first_alive_enemy_index(enemies)


func _remove_defeated(units: Array, log: Array[String]) -> void:
	_battle_sim.remove_defeated(units, log)


func _make_reward_options() -> Array[Dictionary]:
	return _level_table.make_reward_options()


func to_save() -> Dictionary:
	return _progress.to_save()


func load_from_save(data: Dictionary) -> bool:
	return _progress.load_from_save(data)


func record_level_rank(level_index: int, rank: String, duration: float) -> bool:
	return _progress.record_level_rank(level_index, rank, duration)


func best_rank_for_level(level_index: int) -> String:
	return _progress.best_rank_for_level(level_index)


func record_boss_rush_result(rank: String, duration: float) -> bool:
	return _progress.record_boss_rush_result(rank, duration)
