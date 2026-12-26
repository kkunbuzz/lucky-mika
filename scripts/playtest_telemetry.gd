class_name PlaytestTelemetry
extends RefCounted
## 轻量本地试玩统计：仅在每关结束时追加一条记录到 user://playtest_stats.json。
## 只写本地文件，不在战斗帧循环里执行任何磁盘 I/O。

const TraitsType = preload("res://scripts/battle_traits.gd")

const DEFAULT_PATH := "user://playtest_stats.json"
const MAX_ENTRIES := 500


static func build_entry(level: int, difficulty: String, won: bool, clear_time: float,
		damage_taken: int, hero_hp: int, hero_max_hp: int, owned_traits: Array,
		is_boss_rush: bool = false) -> Dictionary:
	var safe_max_hp: int = maxi(1, hero_max_hp)
	var safe_dmg: int = maxi(0, damage_taken)
	var core_counts: Dictionary = TraitsType.core_trait_counts(owned_traits)
	var core_count: int = core_counts.size()
	var total_stars := 0
	for cid in core_counts.keys():
		total_stars += int(core_counts.get(cid, 0))
	var avg_stars: float = float(total_stars) / float(core_count) if core_count > 0 else 0.0
	return {
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"level": level,
		"difficulty": difficulty,
		"won": won,
		"is_boss_rush": is_boss_rush,
		"clear_time": snappedf(maxf(0.0, clear_time), 0.01),
		"damage_taken": safe_dmg,
		"damage_taken_pct": snappedf(float(safe_dmg) / float(safe_max_hp) * 100.0, 0.1),
		"ending_hp_ratio": snappedf(clampf(float(hero_hp) / float(safe_max_hp), 0.0, 1.0), 0.001),
		"core_card_count": core_count,
		"avg_core_stars": snappedf(avg_stars, 0.01),
	}


static func load_entries(path: String = DEFAULT_PATH) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if parsed is Array:
		return parsed
	return []


static func append_entry(entry: Dictionary, path: String = DEFAULT_PATH) -> bool:
	var entries: Array = load_entries(path)
	entries.append(entry)
	while entries.size() > MAX_ENTRIES:
		entries.pop_front()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(entries, "\t"))
	f.close()
	return true
