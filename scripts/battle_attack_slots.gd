class_name BattleAttackSlots
extends RefCounted
## 近战敌人的攻击名额池（任务书 T3），从 realtime_battle 抽出。
#
# 同一时刻只允许 limit() 个近战敌人处于"攻击中"，其他的退到外圈绕着走。
# 名额池只管排队和计时，不碰节点；敌人每帧来问，战场负责把 clock 传进来。

## 同屏起手预算固定 2：难度和波次只影响其它数值，不再把更多抬手叠到同一屏。
const BASE := {"simple": 2, "hard": 2}
const PER_WAVE := 0
const CAP := {"simple": 2, "hard": 2}
## 连续发名额的间隔：不让两个敌人在同一帧一起抬手。
const GRANT_INTERVAL := 0.16
## 拿着名额却没打出去（目标跑了、逻辑漏了）就强制收回。
const HOLD_TIMEOUT := 1.5
## 不再来申请了（跑去追别人 / 被打断）→ 从队列里踢掉，别占着排队位置。
const STALE_ASK := 0.4

var _slots: Array = []
var _queue: Array = []
var _wait: Dictionary = {}
var _hold: Dictionary = {}
var _last_ask: Dictionary = {}
var _grant_clock := 0.0
var _last_windup_clock := -1.0


func holds(enemy) -> bool:
	return _slots.has(enemy)


func is_waiting(enemy) -> bool:
	return _queue.has(enemy)


func holder_count() -> int:
	return _slots.size()


func clear() -> void:
	_slots.clear()
	_queue.clear()
	_wait.clear()
	_hold.clear()
	_last_ask.clear()
	_grant_clock = 0.0
	_last_windup_clock = -1.0


## 同一帧抬手门禁：即使两个敌人已先后握有名额、在同一帧同时走入射程或转完冷却，
## 本帧也只允许第一个单位进入抬手，另一个顺延到下一帧，确保绝不会出现同帧双抬手。
func try_begin_windup(clock: float) -> bool:
	if _last_windup_clock >= 0.0 and absf(clock - _last_windup_clock) <= 0.0001:
		return false
	_last_windup_clock = clock
	return true


func limit(difficulty: String, wave_index: int) -> int:
	var base := int(BASE.get(difficulty, 2))
	var cap := int(CAP.get(difficulty, 4))
	return clampi(base + wave_index * PER_WAVE, 1, cap)


## 申请一个名额。返回 true = 现在就可以出手；排不到就进等位队列。
func request(enemy, clock: float, limit_value: int) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	var key: int = enemy.get_instance_id()
	_last_ask[key] = clock
	_prune()
	if _slots.has(enemy):
		return true
	if not _queue.has(enemy):
		_queue.append(enemy)
		_wait[key] = 0.0
	# 只有排在队首的那个能拿到名额：等最久的、Boss 优先，
	# 否则永远是敌人列表里靠前的那两个在打，后面的永远轮不上。
	_queue.sort_custom(_before)
	if _grant_clock <= 0.0 and _slots.size() < limit_value:
		if _queue[0] == enemy:
			_grant(enemy)
			return true
	return false


func release(enemy) -> void:
	_slots.erase(enemy)
	_queue.erase(enemy)
	if enemy == null or not is_instance_valid(enemy):
		return
	var key: int = enemy.get_instance_id()
	_hold.erase(key)
	_wait.erase(key)
	_last_ask.erase(key)


## 每帧推进名额池：计时、超时回收、清理不再申请的、有空位就补发。
func tick(step: float, clock: float, limit_value: int) -> void:
	_grant_clock = maxf(0.0, _grant_clock - step)
	_prune()
	for waiter in _queue.duplicate():
		if not is_instance_valid(waiter):
			_queue.erase(waiter)
			continue
		var key: int = waiter.get_instance_id()
		_wait[key] = float(_wait.get(key, 0.0)) + step
		if clock - float(_last_ask.get(key, clock)) > STALE_ASK:
			release(waiter)
	for holder in _slots.duplicate():
		if not is_instance_valid(holder):
			continue
		var key: int = holder.get_instance_id()
		_hold[key] = float(_hold.get(key, 0.0)) + step
		if float(_hold[key]) > HOLD_TIMEOUT:
			release(holder)
	_prune()
	if _grant_clock > 0.0 or _slots.size() >= limit_value:
		return
	_queue.sort_custom(_before)
	if not _queue.is_empty():
		_grant(_queue[0])


func _grant(enemy) -> void:
	_slots.append(enemy)
	_queue.erase(enemy)
	var key: int = enemy.get_instance_id()
	_hold[key] = 0.0
	_wait.erase(key)
	_grant_clock = GRANT_INTERVAL


## 排队顺序：Boss 优先 → 等得最久 → 离目标最近。
func _before(a, b) -> bool:
	var rank_a := _rank(a)
	var rank_b := _rank(b)
	for index in range(rank_a.size()):
		if rank_a[index] != rank_b[index]:
			return bool(rank_a[index] < rank_b[index])
	return false


func _rank(enemy) -> Array:
	if enemy == null or not is_instance_valid(enemy):
		return [9, 0.0, 99999.0]
	var key: int = enemy.get_instance_id()
	var gap := 99999.0
	var target = enemy.get("current_target")
	if target != null and is_instance_valid(target):
		gap = float(enemy.position.distance_to(target.position))
	# 等待时间取负：sort 是升序，等得越久排越前。
	return [0 if bool(enemy.is_boss()) else 1, -float(_wait.get(key, 0.0)), gap]


## 死掉/已释放的持有者要清出去，不然名额会被尸体占满。
func _prune() -> void:
	for holder in _slots.duplicate():
		if not is_instance_valid(holder) or not bool(holder.get("is_alive")):
			release(holder)
