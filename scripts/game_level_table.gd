class_name GameLevelTable
extends RefCounted
## 关卡表：场景表、关前剧情 id、剧情解锁阈值、敌方编成与通关奖励选项。
#
# host（scripts/game_model.gd）保留全部字段、常量与同名薄委托，白盒测试接口不变。
# host 不做强类型：字段/常量/方法一律经 _host.XXX 访问，返回 Variant，
# 派生局部量必须显式标类型（不能写 :=）。

const EnemyRosterType = preload("res://scripts/enemy_roster.gd")

var _host_ref: WeakRef = null
var _host:
	get:
		return _host_ref.get_ref() if _host_ref != null else null


func initialize(host) -> void:
	# 用 WeakRef 打破 LuckyMikaGame(RefCounted) 与子模块之间的循环引用，避免退出时泄漏 ObjectDB。
	_host_ref = weakref(host) if host != null else null


func scene_for_level(level_index: int) -> String:
	var max_level: int = _host.MAX_LEVEL
	var scenes: Dictionary = _host.LEVEL_SCENES
	return String(scenes.get(clampi(level_index, 1, max_level), "city"))


func get_story_id_for_level() -> String:
	var max_level: int = _host.MAX_LEVEL
	var level: int = _host.level
	return "before_%d" % clampi(level, 1, max_level)


## 旧版的 Boss 前插页已并入每关关前剧情。
func get_boss_story_id() -> String:
	return ""


func apply_story_unlocks() -> void:
	var level: int = _host.level
	var cleared: Array[int] = _host.cleared_levels
	var unlocked: Dictionary = _host.unlocked
	# 关卡结算时 level 尚未自增，需同步校验 cleared_levels，否则通第 3 关当场解不开小白猫与「热闹客厅」。
	if level >= 2 or cleared.has(1):
		unlocked["shark"] = true
	if level >= 3 or cleared.has(2):
		unlocked["dog"] = true
	if level >= 4 or cleared.has(3):
		unlocked["cat"] = true


func make_enemies() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var difficulty_table: Dictionary = _host.DIFFICULTY_TABLE
	var difficulty: String = _host.difficulty
	var modifiers: Dictionary = difficulty_table.get(difficulty, difficulty_table["simple"])
	var hp_mult := float(modifiers.get("enemy_hp", 1.0))
	var atk_mult := float(modifiers.get("enemy_atk", 1.0))
	var level: int = _host.level
	var wave: int = _host.wave
	var boss_key := EnemyRosterType.boss_for_level(level)
	if wave == 3 and boss_key != "":
		var boss_unit := EnemyRosterType.unit(boss_key)
		var boss_name := String(boss_unit.get("name", boss_key))
		var boss_kinds := {
			"boss_tv": "tv",
			"boss_police": "police",
			"boss_doctor": "doctor",
			"boss_military": "military",
			"boss_v3_crystal": "police",
			"boss_v3_foreman": "tv",
			"boss_v3_poplar": "military",
			"boss_v3_surgeon": "doctor",
			"boss99": "ninety_two",
		}
		var boss_kind := String(boss_kinds.get(boss_key, "elite"))
		var boss_hp := int(float(boss_unit.get("hp", 38 + level * 16)) * hp_mult)
		var boss_atk := maxi(1, int(float(boss_unit.get("atk", 2 + int(level / 3.0))) * atk_mult))
		var boss_shield := 0
		match boss_key:
			"boss_tv":
				boss_shield = 8
			"boss_police", "boss_v3_crystal":
				boss_shield = 14
			"boss99":
				boss_shield = 12
		result.append({
			"name": boss_name,
			"kind": boss_kind,
			"hp": boss_hp,
			"max_hp": boss_hp,
			"atk": boss_atk,
			"shield": boss_shield,
		})
		return result

	var count := 2 + wave
	count += int(modifiers.get("extra_enemies", 0))
	for i in range(count):
		var hp := int(float(8 + level * 3 + wave * 2 + _host.rng.randi_range(0, 3)) * hp_mult)
		var atk := maxi(1, int(float(1 + int(level / 4.0) + (1 if wave == 2 else 0)) * atk_mult))
		# 名字和身份都来自敌方总表（编号制，docs/025）。
		var unit: Dictionary = EnemyRosterType.pick_minion(_host.rng)
		var name: String = String(unit.get("name", "巡逻机 27 号"))
		result.append({
			"name": name,
			"kind": "normal",
			"hp": hp,
			"max_hp": hp,
			"atk": atk,
			"shield": 0,
		})
	return result


func make_reward_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var unlocked: Dictionary = _host.unlocked
	var hero_stats: Array[String] = ["mika_atk"]
	if bool(unlocked["shark"]):
		hero_stats.append("shark_def")
	if bool(unlocked["dog"]):
		hero_stats.append("dog_atk")
	if bool(unlocked["cat"]):
		hero_stats.append("cat_heal")
	var pick_index: int = _host.rng.randi_range(0, hero_stats.size() - 1)
	var chosen_stat: String = hero_stats[pick_index]
	var labels: Dictionary = _host.ALLOC_LABELS
	options.append({
		"kind": "stat",
		"stat": chosen_stat,
		"title": "%s +2" % labels[chosen_stat],
		"description": "永久强化一名伙伴的定位能力。",
	})
	options.append({
		"kind": "shield",
		"title": "潮汐装甲",
		"description": "之后每场战斗，前排额外获得 8 点护盾。",
	})
	var level: int = _host.level
	var third := "overload" if level % 2 == 1 else "reroll"
	if third == "overload":
		options.append({
			"kind": "overload",
			"title": "预热核心",
			"description": "之后每波开始时过载槽额外 +1，最多叠加 2 次。",
		})
	else:
		options.append({
			"kind": "reroll",
			"title": "稳相芯片",
			"description": "之后每波额外获得 1 次重掷，最多叠加 2 次。",
		})
	return options
