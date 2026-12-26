class_name BattleWaveDirector
extends RefCounted
## 波次编排：关卡 → 波次表 → 按时间轴吐出入场 spec。
#
# 只管"第几波、几点刷谁"，节点生成和数值补正仍由 realtime_battle 负责。

var waves: Array = []
var index := 0
var clock := 0.0
var spawn_index := 0
var current: Array = []
var level := 1
var endless := false
var target_seconds := 0.0
var _refill_batch := 0


func rebuild(next_level: int) -> void:
	level = maxi(1, next_level)
	waves = LuckyEnemyRoster.default_waves(
		LuckyEnemyRoster.boss_for_level(level), level)
	endless = LuckyEnemyRoster.is_endless_level(level)
	target_seconds = LuckyEnemyRoster.wave_duration_for_level(level)
	_refill_batch = 0


## 载入自定义波次表（如梦境连战 6 场纯 1v1 Boss 车轮战）。
func load_custom_waves(custom_waves: Array, virtual_level: int = 10) -> void:
	level = maxi(1, virtual_level)
	waves = custom_waves.duplicate(true)
	endless = false
	target_seconds = 0.0
	_refill_batch = 0


func start(new_index: int, difficulty: String) -> void:
	index = new_index
	clock = 0.0
	spawn_index = 0
	_refill_batch = 0
	current = entries(index, difficulty)


## 一波的敌人名单。困难难度每波多加两个（1 近战 + 1 远程）。
func entries(wave_index: int, difficulty: String) -> Array:
	var wave: Array = waves[wave_index].duplicate(true)
	# 纯 Boss 波不允许困难难度再塞杂兵，也不允许后续补怪破坏单挑。
	if difficulty == "hard" and not _is_boss_only(wave):
		for extra in LuckyEnemyRoster.hard_extras():
			wave.append(extra)
	return wave


func _is_boss_only(wave: Array) -> bool:
	if wave.is_empty():
		return false
	for spec in wave:
		var key := String((spec as Dictionary).get("key", ""))
		var tier := String(LuckyEnemyRoster.unit(key).get("tier", "minion"))
		if tier == "minion":
			return false
	return true


func advance(delta: float) -> void:
	clock += delta


## 时间轴到点的下一个 spec；没到点或已刷完返回空字典。
## 一次只吐一个，战场用 spawn_index 给敌人命名，和原实现一致。
func next_due() -> Dictionary:
	if spawn_index >= current.size():
		return {}
	var spec: Dictionary = current[spawn_index]
	if float(spec.get("t", 0.0)) > clock:
		return {}
	spawn_index += 1
	return spec


func all_spawned() -> bool:
	return spawn_index >= current.size()


## 兼容保留：限时与补怪已取消，有限波次下 endless 永远为 false，直接返回 false。
func refill_endless(living_count: int, difficulty: String) -> bool:
	if not endless or clock >= target_seconds or living_count > 0 or not all_spawned():
		return false
	var start_time := maxf(clock, float(current[maxi(0, current.size() - 1)].get("t", clock)))
	var batch: Array = LuckyEnemyRoster.endless_refill_entries(level, _refill_batch + 3, start_time)
	if difficulty == "hard":
		for extra in LuckyEnemyRoster.hard_extras():
			var retimed: Dictionary = extra.duplicate(true)
			retimed["t"] = start_time + float(retimed.get("t", 0.0))
			batch.append(retimed)
	_refill_batch += 1
	current.append_array(batch)
	return true


## 有限波次：本波全部刷完且场上清空即允许过关，没有时长门槛。
func can_clear(living_count: int) -> bool:
	if not all_spawned() or living_count > 0:
		return false
	return not endless or clock >= target_seconds


func has_next() -> bool:
	return index + 1 < waves.size()
