class_name BattleAllyLocomotionDirector
extends RefCounted

## 米卡/召唤物走位导演：四方向移动、召唤物牵绳接敌与回槽整体搬迁。
## host 保持弱类型，避免和 LuckyBattleAlly 形成循环类型依赖。

const ROLE_HEALER := "healer"
const DEPTH_SPEED := 0.6
## 回槽用比米卡更快的速度，保证米卡跑步时队形也不会被甩散。
const SUMMON_FOLLOW_SPEED := 260.0
## 召唤物落位死区与走路姿态缓冲：避免米卡 60/120/144Hz 连续跑动或命中顿帧期间，
## 单帧步长小于死区导致反复闪回 idle、看似“待机漂移”。
const SLOT_STOP_EPSILON := 0.12
const WALK_ANIM_HOLD_TIME := 0.16
## 追敌停步/续追滞回带：防止贴着射程边缘追移动敌人时每帧在 walk(第0帧) 与 idle 之间震荡。
const CHASE_STOP_RATIO := 0.88
const CHASE_RESUME_RATIO := 0.96

var _host
var _walk_hold_timer := 0.0
## 召唤物普攻踏步锁：与 0.22s 出伤延迟和 0.26s 挥击补间对齐，出招瞬间原地站稳不滑步。
var _summon_attack_lock := 0.0
var _was_chasing := false
var _has_last_leader_pos := false
var _last_leader_pos := Vector2.ZERO
var _leader_moved_this_frame := false


func _init(host) -> void:
	_host = host


func reset() -> void:
	_walk_hold_timer = 0.0
	_summon_attack_lock = 0.0
	_was_chasing = false
	_has_last_leader_pos = false
	_last_leader_pos = Vector2.ZERO
	_leader_moved_this_frame = false


func notify_summon_attack(lock_duration: float) -> void:
	_summon_attack_lock = maxf(_summon_attack_lock, lock_duration)
	_walk_hold_timer = 0.0
	_was_chasing = false


## 召唤物 AI：治疗位全程守槽；战斗位牵绳内接敌、牵绳外归位。
func tick_summon(delta: float) -> void:
	_sample_leader_motion()
	if _summon_attack_lock > 0.0:
		_summon_attack_lock = maxf(0.0, _summon_attack_lock - delta)
		return
	var target = _host.current_target
	if _host.role == ROLE_HEALER or target == null or not is_instance_valid(target):
		_was_chasing = false
		steer_to_slot(delta)
		return
	var to_target: Vector2 = target.position - _host.position
	var distance: float = to_target.length()
	var depth_limit: float = float(_host.attack_depth()) * 0.9
	var chase_ratio: float = CHASE_STOP_RATIO if _was_chasing else CHASE_RESUME_RATIO
	var need_move: bool = (not _host._in_melee_reach(target)) or absf(to_target.y) > depth_limit or distance > _host.attack_range * chase_ratio
	var moved := false
	if need_move:
		moved = steer_toward(target.position, delta)
		if moved:
			_was_chasing = true
			_walk_hold_timer = WALK_ANIM_HOLD_TIME
	else:
		_was_chasing = false
	if _host._in_melee_reach(target) and _host._cooldown_left <= 0.0 and _host.attack_state == "":
		_walk_hold_timer = 0.0
		_host._auto_attack(target)
		return
	if not moved:
		if _walk_hold_timer > 0.0:
			_walk_hold_timer = maxf(0.0, _walk_hold_timer - delta)
			_host._set_anim("walk")
		else:
			_host._set_anim("idle")


## 回到跟班槽位；极小死区内停步，带短促走路缓冲防止米卡连续奔跑时宠物闪回待机。
func steer_to_slot(delta: float) -> void:
	var slot: Vector2 = _host.slot_target
	var dist: float = slot.distance_to(_host.position)
	if dist > SLOT_STOP_EPSILON:
		if steer_toward(slot, delta, SUMMON_FOLLOW_SPEED):
			_walk_hold_timer = WALK_ANIM_HOLD_TIME
			return
	if _walk_hold_timer > 0.0:
		_walk_hold_timer = maxf(0.0, _walk_hold_timer - delta)
	# 米卡持续走动（含 GO ▸、F 追猎、翻滚、换带滑步）且未顶墙静止时，宠物即使紧贴槽位也维持跑动姿态。
	if _leader_is_moving():
		_walk_hold_timer = WALK_ANIM_HOLD_TIME
		var leader = _main_leader()
		if leader != null and leader.has_method("facing_right"):
			_host._set_facing(bool(leader.facing_right()))
		_release_stale_summon_action()
		_host._set_anim("walk")
		return
	if _walk_hold_timer > 0.0:
		_release_stale_summon_action()
		_host._set_anim("walk")
		return
	_host._set_anim("idle")


## 召唤物专用走位：不走 move_input，直接朝目标点平滑移动；
## 出招踏步、硬直、蓄力期间脚底不滑步；一旦恢复移动则立即释放残余攻击/受击收尾态，杜绝动作漂移。
func steer_toward(point: Vector2, delta: float, steer_speed: float = -1.0) -> bool:
	if _host._charge_holding or _host.hitstun > 0.0 or _host.attack_state != "" or _summon_attack_lock > 0.0:
		return false
	var diff: Vector2 = point - _host.position
	var speed: float = _host.move_speed if steer_speed < 0.0 else steer_speed
	var step: float = speed * delta
	var prev_pos: Vector2 = _host.position
	_host.position.x = clampf(_host.position.x + clampf(diff.x, -step, step), _host.min_x, _host.max_x)
	_host.position.y = clampf(
		_host.position.y + clampf(diff.y, -step * DEPTH_SPEED, step * DEPTH_SPEED), _host.min_y, _host.max_y)
	if absf(diff.x) > 0.2:
		_host._set_facing(diff.x >= 0.0)
	var moved: bool = _host.position.distance_squared_to(prev_pos) > 0.00001
	if moved:
		_release_stale_summon_action()
		_host._set_anim("walk")
	return moved


## 召唤物结束硬直/挥击踏步锁并开始位移时，提前释放尚未播完尾帧的 attack/hurt 占位，
## 防止精灵卡在攻击或受击末帧滑行。
func _release_stale_summon_action() -> void:
	if int(_host.follow_slot) < 0 or _host.actor == null:
		return
	if _summon_attack_lock > 0.0 or float(_host.hitstun) > 0.0:
		return
	var active_act: StringName = _host.actor._active_action
	if active_act == &"attack" or active_act == &"hurt":
		_host.actor._active_action = &""


func _sample_leader_motion() -> void:
	var leader = _main_leader()
	if leader == null or leader == _host:
		_has_last_leader_pos = false
		_leader_moved_this_frame = false
		return
	var pos: Vector2 = leader.position
	if _has_last_leader_pos:
		_leader_moved_this_frame = pos.distance_squared_to(_last_leader_pos) > 0.0001
	else:
		_leader_moved_this_frame = false
	_last_leader_pos = pos
	_has_last_leader_pos = true


func _main_leader():
	var battle = _host.battle
	if battle == null or not is_instance_valid(battle) or not battle.has_method("main_hero"):
		return null
	var hero = battle.call("main_hero")
	if hero == null or not is_instance_valid(hero) or not bool(hero.get("is_alive")):
		return null
	return hero


func _leader_is_moving() -> bool:
	var leader = _main_leader()
	if leader == null or leader == _host:
		return false
	if bool(leader.get("is_knocked_down")) or float(leader.get("hitstun")) > 0.0:
		return false
	if _leader_moved_this_frame:
		return true
	if bool(leader.get("_charge_holding")) or String(leader.get("attack_state")) != "":
		return false
	if leader.has_method("is_dashing") and bool(leader.call("is_dashing")):
		return true
	if leader.has_method("is_following") and bool(leader.call("is_following")):
		return true
	var leader_input: Vector2 = leader.get("move_input")
	return leader_input != Vector2.ZERO or bool(leader.get("lane_sliding"))


## 四方向移动：左右沿路跑，前后换带。移动中照样可以开火。
func apply_movement(delta: float) -> void:
	var input: Vector2 = _host.move_input
	if input == Vector2.ZERO:
		return
	if _host._charge_holding:
		return
	if _host.hitstun > 0.0:
		# 被击中短暂僵直（T2）：走位冻住 0.08s，翻滚能立刻取消。
		return
	if _host.attack_state != "":
		# 出招只保留招式自带的前冲，不允许脚底继续滑步。
		return
	var step: float = _host.move_speed * delta
	_host.position.x = clampf(_host.position.x + input.x * step, _host.min_x, _host.max_x)
	_host.position.y = clampf(_host.position.y + input.y * step * DEPTH_SPEED, _host.min_y, _host.max_y)
	if absf(input.x) > 0.01:
		_host._set_facing(input.x >= 0.0)
	_host._set_anim("walk")
