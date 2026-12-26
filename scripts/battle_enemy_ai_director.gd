class_name BattleEnemyAiDirector
extends RefCounted
## 敌方 AI 状态机：每帧 tick 的状态分发（复活 / 浮空 / 硬直 / 起身锁 / 前摇 / 能力），
## 以及朝向、停位、强普攻判定、起手与结算、攻击名额与围攻等位。
#
# 不持有状态：全部字段与常量都属于宿主 battle_enemy.gd，本类只经 _host 读写。
# 宿主不做强类型，经 _host 取到的值都是 Variant，派生局部量一律显式标类型（不能 :=）。
# 数值与判定阈值全部沿用宿主常量，本模块不改任何数值。

const TacticsType = preload("res://scripts/battle_enemy_tactics.gd")

## 战区内边距：远程/投弹停位始终留在米卡可近战接触的区间内，不贴空气墙外沿。
const ZONE_INNER_MARGIN := 28.0

var _host
## 攻击后的战术呼吸步法（不污染宿主字段，受击即取消）。
var _footwork_timer: float = 0.0
var _footwork_dir_x: float = 0.0
## 间谍机斜向拉扯时的目标纵深带 y。
var _retreat_lane_y: float = 0.0
var _has_retreat_lane: bool = false
## 外圈等位与冷却期真实踱步状态（彻底杜绝原地太空步与站桩发呆）。
var _pace_dir_x: float = 1.0
var _pace_step_timer: float = 0.0
var _pace_pause_timer: float = 0.25
## 动态绕背评估计时：周期性根据米卡朝向与站位重分配包夹方向。
var _flank_eval_timer: float = 0.65
## 近战普攻起手末段前踏步剩余距离（强普攻不踏步，保证半圆预警严丝合缝）。
var _step_in_left: float = 0.0
## 远程/投弹靠墙被贴脸时的换带脱身状态。
var _escape_lane_timer: float = 0.0
var _escape_lane_y: float = 0.0
## 蛛卫 84 号突进前主动对齐纵深带的寻位计时。
var _lunge_seek_timer: float = 0.0
## Boss 受压反制计数（连吃多段近战后略微加速强普攻就绪，防止无脑站桩平 A）。
var _recent_hits: int = 0
var _hit_pressure_timer: float = 0.0


func _init(host) -> void:
	_host = host
	_pace_dir_x = 1.0 if randf() >= 0.5 else -1.0
	_pace_pause_timer = randf_range(0.15, 0.45)
	_flank_eval_timer = randf_range(0.55, 1.05)


func _profile() -> Dictionary:
	return TacticsType.profile_for(String(_host.enemy_key), String(_host.role), String(_host.tier))


## 供受击导演回调：受击硬直立刻取消步法/寻位，并为 Boss 累积受压反制计数。
func on_melee_hit_received() -> void:
	_footwork_timer = 0.0
	_has_retreat_lane = false
	_step_in_left = 0.0
	_lunge_seek_timer = 0.0
	if float(_host.strong_attack_interval) <= 0.0 or bool(_host._strong_attack_active):
		return
	_recent_hits += 1
	_hit_pressure_timer = TacticsType.BOSS_PRESSURE_DECAY_TIME
	if _recent_hits >= TacticsType.BOSS_PRESSURE_HIT_THRESHOLD:
		var cur_timer: float = float(_host._strong_attack_timer)
		if cur_timer > TacticsType.BOSS_PRESSURE_MIN_TIMER:
			_host._strong_attack_timer = maxf(
				TacticsType.BOSS_PRESSURE_MIN_TIMER,
				cur_timer - TacticsType.BOSS_PRESSURE_SHAVE)


## 安全解包可能已 queue_free() 释放的目标引用，避免把 freed 实例赋给强类型 Node2D 触发运行期错误。
func _valid_node2d(value) -> Node2D:
	if value == null or not is_instance_valid(value):
		return null
	return value as Node2D


## 由战场每帧调用（宿主 tick 的薄委托）。
func tick(delta: float) -> void:
	if not _host.is_alive:
		return
	if _tick_timers_and_status(delta):
		return
	if _tick_action_locks(delta):
		return
	var target_node: Node2D = _valid_node2d(_host.current_target)
	if _host.ability != "":
		var ability_timer: float = _host._ability_timer - delta
		_host._ability_timer = ability_timer
		if ability_timer <= 0.0:
			if TacticsType.should_trigger_ability(_host, target_node):
				_lunge_seek_timer = 0.0
				_host._ability_timer = _host.ability_interval
				_host.ability_used.emit(_host, _host.ability)
			elif String(_host.ability) == "lunge" and target_node != null:
				# 蛛卫 84 号：先快速对齐米卡所在带再扑击，不再隔着两条带白扑空气。
				if _lunge_seek_timer <= 0.0:
					_lunge_seek_timer = 1.4
				_host._ability_timer = 0.05
			else:
				# 其余能力不满足战术条件时短轮询重试，不白白浪费整轮长冷却。
				_host._ability_timer = 0.55
	if target_node == null:
		_host.current_target = null
		_host._set_anim("idle")
		return
	update_facing(target_node)
	if _lunge_seek_timer > 0.0:
		if _tick_lunge_seek(delta, target_node):
			return
	if _host.role == _host.ROLE_MELEE and not has_space_token():
		release_attack_slot()
		tick_space_queue(delta, target_node)
		return
	if can_start_strong_attack(target_node):
		# 强普攻也走同一个攻击名额：贴身预算之外，起手最多同时两个。
		if acquire_attack_slot() and can_begin_windup():
			_footwork_timer = 0.0
			start_attack(target_node, true)
			return
		_host._set_anim("idle")
		return
	_tick_approach_and_attack(delta, target_node)


## 冷却、破防、破绽硬直与减伤盾倒计时；返回 true 表示本帧停在破绽或复活演出中不再行动。
func _tick_timers_and_status(delta: float) -> bool:
	var reveal: float = _host._identity_reveal
	if reveal > 0.0:
		_host._identity_reveal = maxf(0.0, reveal - delta)
		_host._sync_identity_chrome()
	var cooldown: float = _host._cooldown_left
	_host._cooldown_left = maxf(0.0, cooldown - delta)
	if _host.strong_attack_interval > 0.0:
		var strong_timer: float = _host._strong_attack_timer
		_host._strong_attack_timer = maxf(0.0, strong_timer - delta)
	var invulnerable: float = _host.invulnerable_timer
	_host.invulnerable_timer = maxf(0.0, invulnerable - delta)
	var guard_broken: float = _host.guard_broken_timer
	_host.guard_broken_timer = maxf(0.0, guard_broken - delta)
	if _hit_pressure_timer > 0.0:
		_hit_pressure_timer = maxf(0.0, _hit_pressure_timer - delta)
		if _hit_pressure_timer <= 0.0:
			_recent_hits = 0
	if _escape_lane_timer > 0.0:
		_escape_lane_timer = maxf(0.0, _escape_lane_timer - delta)
	var stagger_left: float = _host.stagger_timer
	if stagger_left > 0.0:
		var next_stagger: float = maxf(0.0, stagger_left - delta)
		_host.stagger_timer = next_stagger
		if _host.actor != null and _host.actor.sprite != null:
			if next_stagger > 0.0:
				var pulse: float = 0.5 + 0.5 * sin(next_stagger * 26.0)
				_host.actor.sprite.modulate = Color(1.0 + 0.25 * pulse, 0.92 + 0.15 * pulse, 0.72, 1.0)
			else:
				_host.actor.sprite.modulate = Color.WHITE
		if next_stagger > 0.0:
			_host._set_anim("idle")
			return true
	var shield_timer: float = _host._shield_timer
	if shield_timer > 0.0:
		var next_shield: float = maxf(0.0, shield_timer - delta)
		_host._shield_timer = next_shield
		if next_shield <= 0.0:
			_host.damage_reduction = 0.0
			_host.shield_broken.emit(_host)
	if _host._reviving:
		# 倒地复活演出：不位移、不出手、不吃攻击，倒计时结束换形态站起。
		var revive_timer: float = _host._revive_timer
		_host._revive_timer = maxf(0.0, revive_timer - delta)
		if _host._revive_timer <= 0.0:
			_host._finish_revive()
		else:
			_host._tick_revive(delta)
		return true
	return false


## 浮空 / 硬直 / 起身锁 / 攻击前摇 / 突进扑击 / 游击后撤步；返回 true 表示本帧由锁态接管。
func _tick_action_locks(delta: float) -> bool:
	_host._tick_air(delta)
	if _host.air_height > 0.0:
		# 浮空优先于硬直（T5）：被挑起来的这段时间完全不能行动 ——
		# 这就是"挑空"作为控制的价值，也是浮空追击的窗口。
		return true
	if _host.hitstun > 0.0:
		# 硬直优先于一切 AI（T2）：前摇已经在 take_damage 里被打断了，
		# 这段时间它只能被击退推着走 —— 这就是"0.2 秒内不还手"。
		_host._tick_hitstun(delta)
		return true
	if _host._getup_lock > 0.0:
		# 起身锁（击飞收尾）：硬直结束后继续按住 AI，把条带的爬起帧播完，
		# 避免"边爬边出拳"。不位移、不抢攻击名额；期间再挨打仍会正常进硬直。
		var getup_lock: float = _host._getup_lock
		_host._getup_lock = maxf(0.0, getup_lock - delta)
		return true
	if _host._attack_phase > 0.0:
		# 攻击前摇中：普攻末段附带小幅前踏步，增强出招压迫感；强普攻原地定住保持半圆预警精准。
		var attack_phase: float = _host._attack_phase - delta
		_host._attack_phase = attack_phase
		if not bool(_host._strong_attack_active) and _host.role == _host.ROLE_MELEE \
				and _step_in_left > 0.0 and attack_phase <= 0.12:
			_apply_attack_step_in(delta)
		if attack_phase <= 0.0:
			_step_in_left = 0.0
			_host._resolve_attack()
		return true
	# 蛛卫 84 号突进扑击状态机：0.65s 直线红警蓄力 → 0.34s 高速冲刺 → 0.45s 破绽。
	if _tick_lunge(delta):
		return true
	# 间谍机 12 号游击后撤步：挥完一爪斜向滑步拉远，鼓励玩家用追猎或火球拦截。
	if float(_host._retreat_timer) > 0.0:
		_host._retreat_timer = maxf(0.0, float(_host._retreat_timer) - delta)
		var min_x: float = _host.min_x
		var max_x: float = _host.max_x
		_host.position.x = clampf(_host.position.x + float(_host._retreat_dir_x) * 340.0 * delta, min_x, max_x)
		if _has_retreat_lane:
			_host.position.y = move_toward(_host.position.y, _retreat_lane_y, 165.0 * delta)
		if float(_host._retreat_timer) <= 0.0:
			_has_retreat_lane = false
		_host._set_anim("walk")
		return true
	return false


## 常规走位、抢名额、等位绕圈与普通攻击起手。
func _tick_approach_and_attack(delta: float, target_node: Node2D) -> void:
	var profile: Dictionary = _profile()
	# 打完后的战术呼吸步法（受击即取消，不阻挡强普攻）：打破“打完站桩发呆”。
	if _footwork_timer > 0.0:
		_tick_post_attack_footwork(delta, profile)
		return
	# 攻击名额（T3）：近战贴上来之前先向战场要名额，要不到就退到外圈绕着走。
	var pressing: bool = true
	var attack_range: float = _host.attack_range
	var gap: float = absf(_host.position.x - target_node.position.x)
	if _host.role == _host.ROLE_MELEE:
		if _host._cooldown_left <= 0.0 and gap <= attack_range * 1.8:
			pressing = acquire_attack_slot()
		elif gap > attack_range * 2.2:
			# 目标跑远了：主动把名额还回去，别占着不打（超时兜底之外的第二道保险）。
			release_attack_slot()
	var holds_slot: bool = _holds_attack_slot()
	var wanted_x: float = desired_x(target_node, pressing)
	var dx: float = wanted_x - _host.position.x
	var lane_speed: float = _host.LANE_SPEED
	var moved_y: float = 0.0
	if _host.role != _host.ROLE_RANGED and _host.role != _host.ROLE_ARTILLERY:
		# 默认守自己的出生带；拿到攻击名额切入交战时提速换带，避免挪太慢把 1.5s 名额耗超时。
		var lane: float = engagement_lane_y(target_node, pressing)
		var y_speed: float = float(profile.get("commit_lane_speed", lane_speed)) \
			if (_host.role == _host.ROLE_MELEE and pressing and holds_slot) else lane_speed
		if float(_host.move_speed) <= 0.0:
			y_speed = 0.0
		var before_y: float = _host.position.y
		_host.position.y = move_toward(before_y, lane, y_speed * delta)
		moved_y = absf(_host.position.y - before_y)
	else:
		moved_y = _tick_ranged_lane_logic(delta, target_node, gap, profile)
	if absf(dx) > 6.0:
		var move_speed: float = _host.move_speed
		var step_speed: float = move_speed
		if _host.role == _host.ROLE_MELEE and pressing and holds_slot and gap <= attack_range * 1.8:
			step_speed *= float(profile.get("commit_x_scale", 1.10))
		elif _host.role == _host.ROLE_RANGED or _host.role == _host.ROLE_ARTILLERY:
			var step_distance: float = minf(move_speed * delta, absf(dx))
			var next_x: float = _host.position.x + signf(dx) * step_distance
			if absf(next_x - target_node.position.x) > absf(_host.position.x - target_node.position.x):
				step_speed *= _host.RETREAT_SPEED_SCALE
		var before_x: float = _host.position.x
		_host.position.x += signf(dx) * minf(step_speed * delta, absf(dx))
		var moved_x: float = absf(_host.position.x - before_x)
		_host._set_anim("walk" if (moved_x > 0.25 or moved_y > 0.25) else "idle")
		return
	if _host._cooldown_left > 0.0:
		# 冷却期小幅踱步，不再像木桩一样定死原地。
		var paced: bool = _tick_pacing_step(delta, wanted_x, profile, 0.55)
		_host._set_anim("walk" if (paced or moved_y > 0.25) else "idle")
		return
	if _host.role == _host.ROLE_MELEE and not pressing:
		circle_drift(delta, target_node)
		return
	if _host.role == _host.ROLE_MELEE and absf(target_node.position.y - _host.position.y) > _host.MELEE_ALIGN_DEPTH:
		# 纵深没对齐就继续滑向目标带，不许隔着两条带白抬手（近战结算不复查纵深）。
		_host._set_anim("walk" if moved_y > 0.25 else "idle")
		return
	if not can_begin_windup():
		_host._set_anim("idle")
		return
	start_attack(target_node)


## 朝向：始终面向当前目标。美术朝右画，引擎负责翻。
func update_facing(target_node: Node2D) -> void:
	var right: bool = target_node.position.x >= _host.position.x
	if right == _host._facing_right:
		return
	_host._facing_right = right
	if _host.actor != null:
		_host.actor.set_facing_right(right)


## 停位：近战贴脸、远程停在开火距离、投弹机原地不动只保持距离。
##
## side 是"敌人站在目标的哪一侧"：敌人从右边进场，所以通常是 +1。
## 玩家绕过敌人之后 side 变 -1，敌人就会站到目标的左边去 —— 它不会
## 傻站在原地，也不会穿过玩家。
func desired_x(target_node: Node2D, pressing: bool = true) -> float:
	var side: float = 1.0 if _host.position.x >= target_node.position.x else -1.0
	# 绕后（T3）：被指派到背后那一批，只有在另一条带上时才包过去 ——
	# 绕路，不是从玩家身上穿过去。同一条带上仍然按原来的相对位置站。
	if _host.flank_side < 0.0 and absf(_host.position.y - target_node.position.y) > _host.FLANK_LANE_GAP:
		side = -1.0
	var attack_range: float = _host.attack_range
	var wanted: float
	if _host.role == _host.ROLE_ARTILLERY:
		# 投弹机不压上：太近往后撤，站在自己的开火距离上 lob。
		var gap: float = absf(_host.position.x - target_node.position.x)
		if gap < attack_range * 0.8:
			wanted = _host.position.x - side * 60.0
		elif gap > attack_range:
			# 太远要压上来：它出生在屏幕外 1720px，而米卡射程只有 620 ——
			# 原地不动的话就是一个永远打不到的狙击手，波次清不掉（T3 实测踩到）。
			wanted = target_node.position.x + side * attack_range
		else:
			wanted = _host.position.x
	else:
		# 没排到名额就退到外圈（T3）：内圈留给正在出手的那一两个。
		var standoff: float = attack_range if pressing else attack_range + _host.CIRCLE_BACKOFF
		wanted = target_node.position.x + side * standoff + _host.formation_offset * side
	# 夹进当前可交战区域：远程兵和投弹机绝不允许躲在米卡右边界之外放冷枪。
	return _clamp_to_playable_x(wanted)


func _clamp_to_playable_x(x_value: float) -> float:
	var battle = _host.battle
	if battle == null or not is_instance_valid(battle) or not battle.has_method("playable_x_bounds"):
		return x_value
	var pb: Vector2 = Vector2(battle.call("playable_x_bounds"))
	var lo: float = pb.x + ZONE_INNER_MARGIN
	var hi: float = pb.y - ZONE_INNER_MARGIN
	if lo > hi:
		return (pb.x + pb.y) * 0.5
	return clampf(x_value, lo, hi)


func can_start_strong_attack(target_node: Node2D) -> bool:
	if _host.strong_attack_interval <= 0.0 or _host._strong_attack_timer > 0.0 or _host._attack_phase > 0.0:
		return false
	if absf(target_node.position.x - _host.position.x) > _host.attack_range * 1.2:
		return false
	return absf(target_node.position.y - _host.position.y) <= _host.MELEE_ALIGN_DEPTH


func start_attack(target_node: Node2D, strong: bool = false) -> void:
	_host._attack_target = target_node
	_host._strong_attack_active = strong
	_host._last_strong_whiffed = false
	if target_node != null and is_instance_valid(target_node):
		update_facing(target_node)
	# 起手瞬间锁死朝向：0.72s 蓄力期间 Boss 不再转身跟枪，米卡可走位或翻滚穿到它身后躲开。
	_host._attack_facing_right = bool(_host._facing_right)
	if strong:
		_host._strong_attack_timer = _host.strong_attack_interval
	var role: String = _host.role
	var profile: Dictionary = _profile()
	_step_in_left = 0.0
	if role == _host.ROLE_ARTILLERY:
		# 抛射的前摇更长：给玩家看到抬手、看到预警圈。
		_host._attack_windup = float(profile.get("windup", 0.62))
	elif strong:
		# 强普攻有独立的长前摇；这段时间不会因为吃普通攻击而被打断。
		_host._attack_windup = 0.72
	elif role == _host.ROLE_RANGED:
		_host._attack_windup = float(profile.get("windup", 0.42))
	else:
		_host._attack_windup = float(profile.get("windup", 0.28))
		_step_in_left = float(profile.get("step_in", 16.0))
	if strong:
		_host.strong_attack_started.emit(_host)
	_host._last_attack_used_second = false
	if _host.actor != null:
		if _host.actor.has_method("play_telegraph_flash"):
			_host.actor.play_telegraph_flash(minf(0.45, _host._attack_windup), strong)
		if strong:
			# 第一下固定 push，之后 push / heavy 交替；轮到的条带缺失时尝试另一个，
			# 两套都缺才回退普攻。命中的 knockdown 机制在 resolve_attack，与表现层无关。
			var use_push: bool = _host._strong_push_next
			_host._strong_push_next = not _host._strong_push_next
			var strong_ok: bool = false
			var used_heavy: bool = false
			if use_push:
				strong_ok = _host.actor.play_push()
				if not strong_ok:
					strong_ok = _host.actor.play_heavy()
					used_heavy = strong_ok
			else:
				strong_ok = _host.actor.play_heavy()
				used_heavy = strong_ok
				if not strong_ok:
					strong_ok = _host.actor.play_push()
					used_heavy = false
			if not strong_ok:
				_host.actor.play_attack()
			_host._last_attack_used_second = used_heavy
		elif role == _host.ROLE_MELEE:
			# 普攻在主 attack / attack_2 间交替；没有 attack_2 的（如 gunner）自动回退。
			var alt_ok: bool = false
			if _host._attack_alt_toggle:
				alt_ok = _host.actor.play_attack_2()
			_host._attack_alt_toggle = not _host._attack_alt_toggle
			if not alt_ok:
				_host.actor.play_attack()
			_host._last_attack_used_second = alt_ok
		else:
			_host.actor.play_cast()
	_host._attack_phase = _host._attack_windup
	var attack_target: Node2D = _valid_node2d(_host._attack_target)
	if not strong and _host.burst > 1 and role != _host.ROLE_MELEE and attack_target != null:
		# 0.55s 扇面预兆：仅远程连发单位在普攻起手亮扇面，近战（如 99B）不再误弹弹幕预警框。
		var telegraph_dir: Vector2 = (attack_target.position - _host.position)
		if telegraph_dir.length() < 1.0:
			telegraph_dir = Vector2.LEFT
		_host.telegraph_started.emit(_host, "barrage", attack_target.position, telegraph_dir.normalized(), 0.55)


func resolve_attack() -> void:
	# 这一下已经打出去了，名额还回池子（T3），同时归零前摇避免外部直接调用时残留锁态。
	_host._attack_phase = 0.0
	_step_in_left = 0.0
	release_attack_slot()
	var target_node: Node2D = _valid_node2d(_host._attack_target)
	_host._attack_target = null
	var strong: bool = _host._strong_attack_active
	_host._strong_attack_active = false
	var used_second: bool = _host._last_attack_used_second
	_host._last_attack_used_second = false
	var profile: Dictionary = _profile()
	_host._cooldown_left = TacticsType.jittered_cooldown(float(_host.attack_cooldown), profile)
	var role: String = _host.role
	# 挥击判定时刻：无论命中、挥空或被翻滚无敌帧躲掉，都触发近战/强普攻挥出特效。
	if strong:
		_host.attack_vfx_requested.emit(_host, true, used_second)
	elif role == _host.ROLE_MELEE:
		_host.attack_vfx_requested.emit(_host, false, used_second)
	if target_node == null or not is_instance_valid(target_node):
		if strong:
			# 召唤物中途消失/死亡不算米卡完美闪避，按挥空处理。
			_host._last_strong_whiffed = true
			_host.strong_attack_resolved.emit(_host, false)
		return
	if strong:
		# 前方 2.5D 半圆判定：起手锁死朝向后，米卡位移/翻滚绕到 Boss 身后或跑出前方半圆弧外均可躲避；
		# 仅当主控米卡主动翻滚无敌帧闪避时触发完美闪避奖励（倒地/起身保护与召唤物不白嫖完美闪避）。
		var is_player_hero: bool = target_node.get("is_player_controlled") == true
		var iframe_dodged: bool = is_player_hero and bool(target_node.get("is_invulnerable")) \
			and not bool(target_node.get("is_knocked_down")) \
			and float(target_node.get("getup_invulnerable_timer")) <= 0.0
		var in_semicircle: bool = is_in_strong_semicircle(target_node)
		if not in_semicircle:
			_host._last_strong_whiffed = true
			_host.strong_attack_resolved.emit(_host, false)
			return
		_host._last_strong_whiffed = false
		if target_node.has_method("take_damage"):
			target_node.call("take_damage", _host.atk, _host, {"knockdown": true, "strong_attack": true})
		_host.strong_attack_resolved.emit(_host, iframe_dodged)
		return
	if _host.role == _host.ROLE_MELEE:
		# 复查存活、横纵射程、朝向与跳跃高度：起手后若米卡换带、绕背、远走或高跳，普通近战不再“蓝牙隔空命中”。
		if not bool(target_node.get("is_alive")):
			return
		var dx_hit: float = target_node.position.x - _host.position.x
		var dy_hit: float = absf(target_node.position.y - _host.position.y)
		if absf(dx_hit) > float(_host.attack_range) * 1.15:
			return
		if dy_hit > float(_host.MELEE_ALIGN_DEPTH):
			return
		var melee_fwd: float = 1.0 if bool(_host._attack_facing_right) else -1.0
		if dx_hit * melee_fwd < -12.0:
			return
		if target_node.get("jump_height") != null and float(target_node.get("jump_height")) >= 55.0:
			return
		if bool(target_node.get("is_invulnerable")):
			if target_node.has_method("trigger_graze_dodge"):
				target_node.call("trigger_graze_dodge")
		elif target_node.has_method("take_damage"):
			target_node.call("take_damage", _host.atk, _host)
		# 间谍机 12 号打完就退：触发 0.32s 斜向快速后撤步；其余近战按性格走战术呼吸步。
		if String(_host.enemy_key) == "enemy_scout":
			_host._retreat_timer = 0.32
			_host._retreat_dir_x = 1.0 if _host.position.x >= target_node.position.x else -1.0
			_pick_scout_retreat_lane(target_node)
		else:
			_begin_post_attack_footwork(target_node, profile)
		return
	# 远程 / 投弹：只生成弹道，伤害由弹道命中时结算；射后做轻微重定位步法。
	_begin_post_attack_footwork(target_node, profile)
	var burst: int = _host.burst
	if burst <= 1:
		_host.fired.emit(_host, target_node, _host.atk, 0.0)
		return
	# 连发（军队机器人）：每发偏移一点角度，形成扇形。
	var spread: float = deg_to_rad(_host.burst_spread)
	for index in range(burst):
		var ratio: float = 0.0 if burst == 1 else (float(index) / float(burst - 1)) * 2.0 - 1.0
		_host.fired.emit(_host, target_node, _host.atk, ratio * spread * 0.5)


## 向战场要一个攻击名额（T3）。每帧都问，不在本地记镜像 ——
## 战场那边有超时回收，本地镜像一旦和池子脱钩，敌人就会绕过名额直接出手。
## 没有战场引用时不设限：单独测试一个敌人时行为和改动前一样。
func acquire_attack_slot() -> bool:
	var battle = _host.battle
	if battle == null or not is_instance_valid(battle) or not battle.has_method("request_attack_slot"):
		return true
	return bool(battle.request_attack_slot(_host))


func can_begin_windup() -> bool:
	var battle = _host.battle
	if battle == null or not is_instance_valid(battle) or not battle.has_method("try_begin_enemy_windup"):
		return true
	return bool(battle.try_begin_enemy_windup())


## 近战必须先拿到贴身空间预算才能申请攻击名额；远程/投弹不占贴身预算。
func has_space_token() -> bool:
	if _host.role != _host.ROLE_MELEE:
		return true
	var battle = _host.battle
	if battle == null or not is_instance_valid(battle) or not battle.has_method("enemy_has_space"):
		return true
	return bool(battle.enemy_has_space(_host))


## 没拿到贴身预算：去画面边缘按侧排队；轮到时再沿带走进来，不瞬移。
func tick_space_queue(delta: float, target_node: Node2D) -> void:
	var battle = _host.battle
	if battle == null or not is_instance_valid(battle) or not battle.has_method("enemy_queue_goal"):
		_host._set_anim("idle")
		return
	var goal: Vector2 = battle.enemy_queue_goal(_host)
	var moved: bool = false
	var move_speed: float = _host.move_speed
	var queue_speed: float = _host.SPACE_QUEUE_SPEED_SCALE
	var dx: float = goal.x - _host.position.x
	if absf(dx) > 4.0:
		_host.position.x += signf(dx) * minf(move_speed * queue_speed * delta, absf(dx))
		moved = true
	var dy: float = goal.y - _host.position.y
	if absf(dy) > 1.0:
		var lane_speed: float = _host.LANE_SPEED
		_host.position.y = move_toward(_host.position.y, goal.y, lane_speed * delta)
		moved = true
	update_facing(target_node)
	_host._set_anim("walk" if moved else "idle")


func release_attack_slot() -> void:
	var battle = _host.battle
	if battle != null and is_instance_valid(battle) and battle.has_method("release_attack_slot"):
		battle.release_attack_slot(_host)


## 外圈等位（T3）：守住分配到的带并做真实水平试探踱步与动态绕背，杜绝原地太空步。
func circle_drift(delta: float, target_node: Node2D) -> void:
	var profile: Dictionary = _profile()
	_evaluate_dynamic_flank(delta, target_node, profile)
	var lane: float = target_lane_y(target_node)
	var lane_speed: float = _host.LANE_SPEED
	var before_y: float = _host.position.y
	_host.position.y = move_toward(before_y, lane, lane_speed * delta)
	var moved_y: float = absf(_host.position.y - before_y)
	var anchor_x: float = desired_x(target_node, false)
	var paced: bool = _tick_pacing_step(delta, anchor_x, profile, 1.0)
	_host._set_anim("walk" if (paced or moved_y > 0.25) else "idle")


func _holds_attack_slot() -> bool:
	var battle = _host.battle
	return battle != null and is_instance_valid(battle) \
		and battle.has_method("enemy_holds_attack_slot") \
		and bool(battle.enemy_holds_attack_slot(_host))


## 近战普攻末段小幅前踏步：让挥击有前冲压迫感，且永不穿透目标或越出战区边界。
func _apply_attack_step_in(delta: float) -> void:
	var forward_x: float = 1.0 if bool(_host._attack_facing_right) else -1.0
	var step_speed: float = 210.0
	var move_dx: float = minf(_step_in_left, step_speed * delta)
	if move_dx <= 0.0:
		return
	var next_x: float = float(_host.position.x) + forward_x * move_dx
	var target_node: Node2D = _valid_node2d(_host._attack_target)
	if target_node != null:
		var rel_x: float = target_node.position.x - float(_host.position.x)
		# 仅当目标仍在面朝方向前方时才做防穿模止步；目标已绕背时绝不把敌人反推回背后。
		if rel_x * forward_x > 0.0:
			var min_sep: float = maxf(44.0, float(_host.attack_range) * 0.42)
			var limit_x: float = target_node.position.x - forward_x * min_sep
			if forward_x > 0.0:
				next_x = minf(next_x, maxf(float(_host.position.x), limit_x))
			else:
				next_x = maxf(next_x, minf(float(_host.position.x), limit_x))
	next_x = clampf(next_x, float(_host.min_x), float(_host.max_x))
	var actual_dx: float = absf(next_x - float(_host.position.x))
	_host.position.x = next_x
	_step_in_left = maxf(0.0, _step_in_left - maxf(actual_dx, move_dx * 0.5))


func _begin_post_attack_footwork(target_node: Node2D, profile: Dictionary) -> void:
	var retreat_time: float = float(profile.get("post_retreat_time", 0.0))
	if retreat_time <= 0.0 or target_node == null:
		return
	_footwork_timer = retreat_time
	_footwork_dir_x = 1.0 if float(_host.position.x) >= target_node.position.x else -1.0


func _tick_post_attack_footwork(delta: float, profile: Dictionary) -> void:
	_footwork_timer = maxf(0.0, _footwork_timer - delta)
	var spd: float = float(profile.get("post_retreat_speed", 100.0))
	var before_x: float = float(_host.position.x)
	var next_x: float = _clamp_to_playable_x(before_x + _footwork_dir_x * spd * delta)
	next_x = clampf(next_x, float(_host.min_x), float(_host.max_x))
	_host.position.x = next_x
	var moved: bool = absf(next_x - before_x) > 0.25
	_host._set_anim("walk" if moved else "idle")


func _pick_scout_retreat_lane(target_node: Node2D) -> void:
	_has_retreat_lane = false
	var battle = _host.battle
	if battle == null or not is_instance_valid(battle) or not battle.has_method("lane_index_of_y") \
			or not battle.has_method("lane_y") or not battle.has_method("lane_count"):
		return
	var cur_lane: int = int(battle.lane_index_of_y(_host.position.y))
	var tgt_lane: int = int(battle.lane_index_of_y(target_node.position.y))
	var esc_lane: int = TacticsType.pick_escape_lane(cur_lane, tgt_lane, int(battle.lane_count()))
	_retreat_lane_y = float(battle.lane_y(esc_lane))
	_has_retreat_lane = true


## 远程/投弹纵深智能：炮兵低速对齐射击带，被贴脸逼到墙角时主动换带脱身；投弹机被近身时换带撤离。
func _tick_ranged_lane_logic(delta: float, target_node: Node2D, gap: float, profile: Dictionary) -> float:
	var battle = _host.battle
	if battle == null or not is_instance_valid(battle) or not battle.has_method("lane_index_of_y") \
			or not battle.has_method("lane_y") or not battle.has_method("lane_count"):
		return 0.0
	var attack_range: float = float(_host.attack_range)
	var before_y: float = float(_host.position.y)
	var near_wall: bool = float(_host.position.x) <= float(_host.min_x) + 64.0 \
		or float(_host.position.x) >= float(_host.max_x) - 64.0
	if _escape_lane_timer > 0.0:
		var esc_speed: float = float(profile.get("escape_lane_speed", 130.0))
		_host.position.y = move_toward(before_y, _escape_lane_y, esc_speed * delta)
		return absf(float(_host.position.y) - before_y)
	var need_escape: bool = gap < attack_range * 0.55 and (_host.role == _host.ROLE_ARTILLERY or near_wall)
	if need_escape:
		var cur_lane: int = int(battle.lane_index_of_y(before_y))
		var tgt_lane: int = int(battle.lane_index_of_y(target_node.position.y))
		var esc_lane: int = TacticsType.pick_escape_lane(cur_lane, tgt_lane, int(battle.lane_count()))
		if esc_lane != cur_lane:
			_escape_lane_y = float(battle.lane_y(esc_lane))
			_escape_lane_timer = 0.75
			var esc_speed: float = float(profile.get("escape_lane_speed", 130.0))
			_host.position.y = move_toward(before_y, _escape_lane_y, esc_speed * delta)
			return absf(float(_host.position.y) - before_y)
	var align_speed: float = float(profile.get("ranged_align_speed", 0.0))
	if _host.role == _host.ROLE_RANGED and align_speed > 0.0 and gap <= attack_range * 1.45:
		var target_lane_y_val: float = float(battle.lane_y(battle.lane_index_of_y(target_node.position.y)))
		_host.position.y = move_toward(before_y, target_lane_y_val, align_speed * delta)
		return absf(float(_host.position.y) - before_y)
	return 0.0


## 真实水平踱步：在锚点左右做“迈步 → 短停 → 换向”的呼吸循环，返回本帧是否产生实际位移。
func _tick_pacing_step(delta: float, anchor_x: float, profile: Dictionary, amp_scale: float) -> bool:
	var amp: float = float(profile.get("pace_amplitude", 26.0)) * amp_scale
	if amp <= 2.0:
		return false
	if _pace_pause_timer > 0.0:
		_pace_pause_timer = maxf(0.0, _pace_pause_timer - delta)
		if _pace_pause_timer <= 0.0:
			_pace_step_timer = randf_range(0.42, 0.72)
		return false
	_pace_step_timer = maxf(0.0, _pace_step_timer - delta)
	var target_x: float = _clamp_to_playable_x(anchor_x + _pace_dir_x * amp)
	target_x = clampf(target_x, float(_host.min_x), float(_host.max_x))
	var spd: float = float(_host.move_speed) * float(profile.get("pace_speed_scale", 0.44))
	var before_x: float = float(_host.position.x)
	_host.position.x = move_toward(before_x, target_x, spd * delta)
	var moved: bool = absf(float(_host.position.x) - before_x) > 0.25
	if _pace_step_timer <= 0.0 or absf(float(_host.position.x) - target_x) <= 2.0:
		_pace_dir_x = -_pace_dir_x
		_pace_pause_timer = randf_range(0.24, 0.48)
	return moved


## 动态包夹：外圈近战在邻带时观察米卡朝向，若米卡正背对自己或正忙着连招，则按兵种倾向切到背后包夹。
func _evaluate_dynamic_flank(delta: float, target_node: Node2D, profile: Dictionary) -> void:
	_flank_eval_timer -= delta
	if _flank_eval_timer > 0.0:
		return
	_flank_eval_timer = randf_range(0.85, 1.35)
	if absf(float(_host.position.y) - target_node.position.y) <= float(_host.FLANK_LANE_GAP):
		return
	var bias: float = float(profile.get("flank_bias", 0.45))
	if bias <= 0.2:
		# 重装守卫偏好守正面，不轻易绕后。
		_host.flank_side = 1.0
		return
	var hero_facing_right: bool = true
	if target_node.has_method("facing_right"):
		hero_facing_right = bool(target_node.call("facing_right"))
	var enemy_on_right: bool = float(_host.position.x) >= target_node.position.x
	var hero_facing_me: bool = (hero_facing_right and enemy_on_right) or (not hero_facing_right and not enemy_on_right)
	if hero_facing_me and randf() < bias:
		_host.flank_side = -1.0
	elif not hero_facing_me and randf() < 0.35:
		_host.flank_side = 1.0


## 蛛卫 84 号扑击前主动对齐米卡所在带与中距起跳位，避免隔带空扑。
func _tick_lunge_seek(delta: float, target_node: Node2D) -> bool:
	_lunge_seek_timer = maxf(0.0, _lunge_seek_timer - delta)
	var battle = _host.battle
	var target_y: float = target_node.position.y
	if battle != null and is_instance_valid(battle) and battle.has_method("lane_index_of_y") and battle.has_method("lane_y"):
		target_y = float(battle.lane_y(battle.lane_index_of_y(target_node.position.y)))
	var before_y: float = float(_host.position.y)
	_host.position.y = move_toward(before_y, target_y, 195.0 * delta)
	var side: float = 1.0 if float(_host.position.x) >= target_node.position.x else -1.0
	var ideal_x: float = _clamp_to_playable_x(target_node.position.x + side * 250.0)
	var before_x: float = float(_host.position.x)
	_host.position.x = move_toward(before_x, ideal_x, float(_host.move_speed) * 1.15 * delta)
	var moved: bool = absf(float(_host.position.x) - before_x) > 0.25 or absf(float(_host.position.y) - before_y) > 0.25
	_host._set_anim("walk" if moved else "idle")
	if TacticsType.should_trigger_ability(_host, target_node):
		_lunge_seek_timer = 0.0
		_host._ability_timer = _host.ability_interval
		_host.ability_used.emit(_host, _host.ability)
		return true
	if _lunge_seek_timer <= 0.0:
		_host._ability_timer = 0.8
		return false
	return true


## 离散带目标：出生带 + 分配到的围攻偏移，夹在合法带索引内。
## 没有战场引用（独立单测）时原地守带，不做连续 y 漂移。
func target_lane_y(_target_node: Node2D) -> float:
	var battle = _host.battle
	if battle != null and is_instance_valid(battle) and battle.has_method("lane_y"):
		var lane_index: int = _host.home_lane_index + int(round(_host.lane_offset))
		var lane_count: int = battle.lane_count()
		var index: int = clampi(lane_index, 0, lane_count - 1)
		return battle.lane_y(index)
	return _host.position.y


## 交战带：真正拿到攻击名额且贴近目标的近战才换到目标当前带；排队等位的
## 继续守出生带，避免全军挤到米卡带上叠图。远程/投弹不走这里（tick 里根本
## 不做纵深移动），它们站在自己的带上开火。
func engagement_lane_y(target_node: Node2D, pressing: bool) -> float:
	var attack_range: float = _host.attack_range
	var close_enough: bool = absf(_host.position.x - target_node.position.x) <= attack_range * 1.5
	var battle = _host.battle
	var holds_slot: bool = battle != null and is_instance_valid(battle) \
		and battle.has_method("enemy_holds_attack_slot") \
		and battle.enemy_holds_attack_slot(_host)
	if _host.role == _host.ROLE_MELEE and pressing and holds_slot and close_enough:
		var lane: float = battle.lane_y(battle.lane_index_of_y(target_node.position.y))
		return lane
	return target_lane_y(target_node)


## 强普攻击退/击倒的前方 2.5D 半圆半径（x 横向射程，y 路面纵深），供逻辑判定与地面预警共用。
func strong_semicircle_radii() -> Vector2:
	var rx: float = maxf(165.0, float(_host.attack_range) * 1.18)
	var ry: float = maxf(68.0, float(_host.MELEE_ALIGN_DEPTH) * 1.25)
	return Vector2(rx, ry)


## 判断目标是否落在起手锁定的前方 2.5D 半圆内：位移越过脚底中线到 Boss 身后即安全躲避。
func is_in_strong_semicircle(target_node: Node2D) -> bool:
	if target_node == null or not is_instance_valid(target_node):
		return false
	var forward_x: float = 1.0 if bool(_host._attack_facing_right) else -1.0
	var rel: Vector2 = target_node.position - _host.position
	if rel.x * forward_x < 0.0:
		return false
	var radii: Vector2 = strong_semicircle_radii()
	var nx: float = rel.x / maxf(1.0, radii.x)
	var ny: float = rel.y / maxf(1.0, radii.y)
	return (nx * nx + ny * ny) <= 1.0


## 蛛卫 84 号突进扑击推进：返回 true 表示本帧由突进状态机接管。
func _tick_lunge(delta: float) -> bool:
	if float(_host._lunge_windup) > 0.0:
		_host._lunge_windup = maxf(0.0, float(_host._lunge_windup) - delta)
		if float(_host._lunge_windup) <= 0.0:
			_host._lunge_time = 0.34
			_host._lunge_hit_done = false
			if _host.actor != null:
				if not _host.actor.play_attack_2():
					_host.actor.play_attack()
		return true
	if float(_host._lunge_time) > 0.0:
		_host._lunge_time = maxf(0.0, float(_host._lunge_time) - delta)
		var min_x: float = _host.min_x
		var max_x: float = _host.max_x
		_host.position.x = clampf(_host.position.x + float(_host._lunge_dir_x) * 940.0 * delta, min_x, max_x)
		var target_node: Node2D = _valid_node2d(_host.current_target)
		if not bool(_host._lunge_hit_done) and target_node != null:
			var dx: float = absf(target_node.position.x - float(_host.position.x))
			var dy: float = absf(target_node.position.y - float(_host.position.y))
			var jump_h: float = float(target_node.get("jump_height")) if target_node.get("jump_height") != null else 0.0
			if dx <= 64.0 and dy <= 42.0 and jump_h < 36.0:
				if bool(target_node.get("is_invulnerable")) and target_node.has_method("trigger_graze_dodge"):
					target_node.call("trigger_graze_dodge")
				elif target_node.has_method("take_damage"):
					var dmg: int = maxi(1, int(round(float(_host.atk) * 1.4)))
					target_node.call("take_damage", dmg, _host)
				_host._lunge_hit_done = true
		if float(_host._lunge_time) <= 0.0:
			_host._lunge_recovery = 0.45
			_host._set_anim("idle")
		return true
	if float(_host._lunge_recovery) > 0.0:
		_host._lunge_recovery = maxf(0.0, float(_host._lunge_recovery) - delta)
		_host._set_anim("idle")
		return true
	return false
