class_name BattleAllyFollowDirector
extends RefCounted

## 米卡追猎导演（F 键锁定目标、贴身位移、到位自动第一击）整体搬迁。
## host 保持弱类型，避免和 LuckyBattleAlly 形成循环类型依赖。

const FOLLOW_MAX_RANGE := 560.0
const FOLLOW_STOP_DISTANCE := 138.0
const FOLLOW_MIN_SPEED := 320.0
const FOLLOW_SPEED_MULTIPLIER := 1.35
const DEPTH_SPEED := 0.6

var _host


func _init(host) -> void:
	_host = host


## F 追猎：锁定攻击范围内最近的存活敌人，快速贴近，到攻击距离后自动打第一段。
func follow_input() -> bool:
	if not _host.is_alive or _host.is_knocked_down or _host.hitstun > 0.0 or _host._charge_holding \
			or _host.attack_state != "" or _host.is_dashing():
		return false
	var target_node: Node2D = nearest_follow_target()
	if target_node == null:
		return false
	_host._follow_target = target_node
	_host._follow_active = true
	_host.current_target = target_node
	_host.follow_started.emit(_host, target_node)
	return true


func is_following() -> bool:
	return _host._follow_active and is_instance_valid(_host._follow_target)


## 当前显式锁定目标（追猎或连段锁定）。普通自动索敌不在这里，避免永远亮一个条。
func display_lock_target() -> Node2D:
	var following: bool = _host._follow_active and is_instance_valid(_host._follow_target)
	if following and bool(_host._follow_target.get("is_alive")):
		return _host._follow_target
	var combo_locked: bool = _host.attack_state != "" or _host.combo_timer > 0.0
	if combo_locked and is_instance_valid(_host._combo_target) and bool(_host._combo_target.get("is_alive")):
		return _host._combo_target
	return null


func nearest_follow_target() -> Node2D:
	var best: Node2D = null
	var best_distance := INF
	for target in _host._enemy_list():
		if target == null or not is_instance_valid(target) or not bool(target.get("is_alive")):
			continue
		var distance: float = _host.position.distance_to(target.position)
		if distance > FOLLOW_MAX_RANGE or distance >= best_distance:
			continue
		best = target
		best_distance = distance
	return best


## 返回 true 表示这一帧由追猎接管，不再走普通移动/自动攻击。
func tick_follow(delta: float) -> bool:
	if _host.is_knocked_down or _host.hitstun > 0.0 or _host.attack_state != "" or _host._charge_holding \
			or _host.is_dashing() or _host.jump_height > 0.0 or _host._jump_velocity > 0.0:
		cancel_follow()
		return false
	if not is_instance_valid(_host._follow_target) \
			or not bool(_host._follow_target.get("is_alive")):
		cancel_follow()
		return false
	_host.current_target = _host._follow_target
	var to_target: Vector2 = _host._follow_target.position - _host.position
	_host._set_facing(to_target.x >= 0.0)

	# 先沿道路追到目标，再换到目标所在纵深。到攻击距离后立刻出第一击。
	var direction: float = 1.0 if to_target.x >= 0.0 else -1.0
	var desired_x: float = _host._follow_target.position.x - direction * FOLLOW_STOP_DISTANCE
	var dx: float = desired_x - _host.position.x
	var dy: float = _host._follow_target.position.y - _host.position.y
	var speed: float = maxf(_host.move_speed * FOLLOW_SPEED_MULTIPLIER, FOLLOW_MIN_SPEED)
	if absf(dx) > 4.0:
		_host.position.x = clampf(_host.position.x + signf(dx) * minf(speed * delta, absf(dx)), _host.min_x, _host.max_x)
	if absf(dy) > 3.0:
		_host.position.y = clampf(_host.position.y + signf(dy) * minf(speed * DEPTH_SPEED * delta, absf(dy)), _host.min_y, _host.max_y)
	_host._set_anim("walk")

	if _host._in_melee_reach(_host._follow_target) and absf(dy) <= minf(_host.attack_depth(), 22.0):
		var raw_reached = _host._follow_target
		cancel_follow()
		if raw_reached != null and is_instance_valid(raw_reached):
			_host.current_target = raw_reached as Node2D
		if _host.attack_state == "":
			_host.attack_input()
	return true


func cancel_follow() -> void:
	if bool(_host._follow_active):
		_host._just_finished_follow = true
	_host._follow_active = false
	_host._follow_target = null
