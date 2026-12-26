class_name BattleSpaceBudget
extends RefCounted
## 同屏贴身心智预算：限制贴身大型敌人的“视觉占位”，与攻击名额分开。
#
# 预算点按档位计：普通杂兵 1、小 Boss 2、大 Boss 3，总容量 4。
# 远程/投弹不占贴身预算；它们本来就在自己的开火距离。
# 正在起手的敌人是强制保留项，不能被预算刷新挤走。

const CAPACITY := 4
const RECONCILE_INTERVAL := 0.12
const TIER_COST := {
	"minion": 1,
	"mini_boss": 2,
	"boss": 3,
}

var capacity := CAPACITY
var _holders: Dictionary = {}
var _wait_started: Dictionary = {}
var _queue_rank: Dictionary = {}
var _clock := 0.0
var _next_reconcile := -1.0
var _known_count := -1


func clear() -> void:
	_holders.clear()
	_wait_started.clear()
	_queue_rank.clear()
	_clock = 0.0
	_next_reconcile = -1.0
	_known_count = -1


func is_allowed(enemy) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	return _holders.has(enemy.get_instance_id())


func point_used() -> int:
	var used := 0
	for enemy in _holders.keys():
		var node = instance_from_id(int(enemy))
		used += cost_for(node)
	return used


func queue_rank(enemy) -> int:
	if enemy == null or not is_instance_valid(enemy):
		return -1
	return int(_queue_rank.get(enemy.get_instance_id(), -1))


func cost_for(enemy) -> int:
	if enemy == null or not is_instance_valid(enemy):
		return 0
	if String(enemy.get("role")) != "melee":
		return 0
	return int(TIER_COST.get(_tier_of(enemy), 1))


## 每个逻辑帧推进；候选集变化时立即重算，其余时间按固定间隔稳定刷新。
func tick(enemies: Array, hero: Node2D, step: float, locked_target = null) -> void:
	_clock += maxf(step, 0.0)
	_prune(enemies)
	if enemies.size() != _known_count:
		_known_count = enemies.size()
		_next_reconcile = -1.0
	if _clock < _next_reconcile:
		_refresh_queue_ranks(enemies, hero)
		return
	_next_reconcile = _clock + RECONCILE_INTERVAL
	_reconcile(enemies, hero, locked_target)
	_refresh_queue_ranks(enemies, hero)


func _prune(enemies: Array) -> void:
	var living := {}
	for enemy in enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.get("is_alive")):
			continue
		if cost_for(enemy) <= 0:
			continue
		living[enemy.get_instance_id()] = true
	for key in _holders.keys():
		if not living.has(key):
			_holders.erase(key)
	for key in _wait_started.keys():
		if not living.has(key):
			_wait_started.erase(key)
	for key in _queue_rank.keys():
		if not living.has(key):
			_queue_rank.erase(key)


func _reconcile(enemies: Array, hero: Node2D, locked_target) -> void:
	var ranked: Array = []
	for enemy in enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.get("is_alive")):
			continue
		if cost_for(enemy) <= 0:
			continue
		ranked.append({"enemy": enemy, "rank": _rank(enemy, hero, locked_target)})
	ranked.sort_custom(func(a, b) -> bool: return _rank_before(a["rank"], b["rank"]))

	var next_holders := {}
	var used := 0
	var lane_used := {}
	for entry in ranked:
		var enemy = entry["enemy"]
		var cost := cost_for(enemy)
		if used + cost > capacity:
			continue
		var lane_key := _lane_key(enemy, hero)
		var committed := _is_committed(enemy)
		if lane_used.has(lane_key) and not committed:
			continue
		next_holders[enemy.get_instance_id()] = true
		used += cost
		lane_used[lane_key] = true

	_holders = next_holders
	for entry in ranked:
		var enemy = entry["enemy"]
		var key: int = enemy.get_instance_id()
		if _holders.has(key):
			_wait_started.erase(key)
		elif not _wait_started.has(key):
			_wait_started[key] = _clock


func _refresh_queue_ranks(enemies: Array, hero: Node2D) -> void:
	var left: Array = []
	var right: Array = []
	for enemy in enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.get("is_alive")):
			continue
		if cost_for(enemy) <= 0 or is_allowed(enemy):
			continue
		if hero != null and enemy.position.x >= hero.position.x:
			right.append(enemy)
		else:
			left.append(enemy)
	var lists := [left, right]
	_queue_rank.clear()
	for side_list in lists:
		side_list.sort_custom(func(a, b) -> bool: return _queue_before(a, b))
		for index in range(side_list.size()):
			_queue_rank[side_list[index].get_instance_id()] = index


func _rank(enemy, hero: Node2D, locked_target) -> Array:
	var key: int = enemy.get_instance_id()
	var forced_rank := 0 if _is_committed(enemy) else 1
	var tier_rank: int = int({"boss": 0, "mini_boss": 1, "minion": 2}.get(
		_tier_of(enemy), 3))
	var lock_rank := 0 if locked_target != null and enemy == locked_target else 1
	var held_rank := 0 if _holders.has(key) else 1
	var distance := 99999.0
	if hero != null:
		distance = enemy.position.distance_to(hero.position)
	var wait := _clock - float(_wait_started.get(key, _clock))
	return [forced_rank, tier_rank, lock_rank, held_rank, distance, -wait, key]


func _queue_before(a, b) -> bool:
	var a_id: int = a.get_instance_id()
	var b_id: int = b.get_instance_id()
	var a_wait := float(_wait_started.get(a_id, _clock))
	var b_wait := float(_wait_started.get(b_id, _clock))
	if not is_equal_approx(a_wait, b_wait):
		return a_wait < b_wait
	return a_id < b_id


func _rank_before(a: Array, b: Array) -> bool:
	for index in range(a.size()):
		if a[index] == b[index]:
			continue
		return a[index] < b[index]
	return false


func _tier_of(enemy) -> String:
	var tier := String(enemy.get("tier"))
	return tier if tier != "" else "minion"


func _lane_key(enemy, hero: Node2D) -> Vector2i:
	var lane := 0
	if enemy.has_method("space_lane_index"):
		lane = int(enemy.call("space_lane_index"))
	else:
		lane = int(enemy.get("home_lane_index"))
	var side := 1
	if hero != null and enemy.position.x < hero.position.x:
		side = -1
	return Vector2i(lane, side)


func _is_committed(enemy) -> bool:
	if enemy != null and is_instance_valid(enemy) and enemy.has_method("is_attack_committed"):
		return bool(enemy.call("is_attack_committed"))
	return false
