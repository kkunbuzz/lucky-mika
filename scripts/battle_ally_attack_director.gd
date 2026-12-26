class_name BattleAllyAttackDirector
extends RefCounted

## 米卡手动/自动攻击导演：招式状态机、判定与命中反馈整体搬迁。
## host 保持弱类型，避免和 LuckyBattleAlly 形成循环类型依赖。

const AllyMoveDirector = preload("res://scripts/battle_ally_move_director.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

const COMBO_VARIANT_A := AllyMoveDirector.COMBO_VARIANT_A
const COMBO_VARIANT_B := AllyMoveDirector.COMBO_VARIANT_B
const COMBO_CORE_END := AllyMoveDirector.COMBO_CORE_END
const COMBO_A_AIR_START := AllyMoveDirector.COMBO_A_AIR_START
const MOVE_DASH_SLASH := AllyMoveDirector.MOVE_DASH_SLASH
const MOVE_HEAVY := AllyMoveDirector.MOVE_HEAVY
const HEAVY_COOLDOWN := 4.0
const COMBO_WINDOW := 0.28
const ATTACK_REACH := 118.0
const ATTACK_DEPTH := 46.0
const ASSIST_TRIGGER_RANGE := 230.0
const ASSIST_TRIGGER_DEPTH := 48.0
const ASSIST_HIT_MARGIN := 0.5
const DEFAULT_ASSIST_STEP := 26.0
const CLEAVE_DEPTH_BONUS := 58.0
const LIFESTEAL_AMOUNT := 2
const LIFESTEAL_INTERVAL := 1.60

var _host


func _init(host) -> void:
	_host = host

func attack_input() -> void:
	# 任何主动出招都优先于追猎，按键当帧就把控制权交回玩家。
	_host._cancel_follow()
	if not _host.is_alive or _host.is_knocked_down or _host.hitstun > 0.0 or _host._charge_holding or _host.combo_a_moves.is_empty():
		return
	if _host.attack_state != "":
		# A3 或重击把敌人挑空进入后摇时（或持「浮空追击」面对 Boss），按 J 立刻取消剩余后摇起跳打 A5 空中三连。
		if can_recovery_cancel("aerial_followup"):
			var launch_target = _host._airborne_target(true, 230.0)
			if launch_target == null and bool(_host.has_aerial_followup):
				launch_target = _host._airborne_target(false, 230.0)
			if launch_target != null and _host._aerial_move != null:
				_host._launch_air_followup_timer = 0.0
				_host._cancel_attack()
				_host._start_special(_host._aerial_move, launch_target)
				return
		# 正在出招：记住这一按，收招时接下一段。
		_host._attack_buffered = true
		return
	# 冲刺斩（T5）：翻滚中按攻击 → 变成带位移的斩击，翻滚当场结束。
	# 没解锁这张卡时，翻滚中按 J 还是老行为（缓冲成普通段），所以"没买到就按不出来"。
	if _host.has_dash_attack and _host._dash_move != null and _host.is_dashing():
		_host._dash_time = 0.0
		_host.is_invulnerable = false
		_host._start_special(_host._dash_move)
		return
	# 没买冲刺斩时，翻滚中按 J 先记下来，落地切完姿态后自动接新姿态第一段。
	if _host.is_dashing():
		_host._roll_attack_buffered = true
		return
	var airborne = _host._airborne_target()
	var actual_airborne = _host._airborne_target(true, 230.0)
	# A3/A4 的空中追击由当前 A 链完成；其他挑空来源仍由「浮空追击」卡提供入口。
	# 小 boss 即使贴地也可以作为招式卡的主动追击目标，但不能触发普通 A4/A5。
	if actual_airborne != null and _host.combo_variant == COMBO_VARIANT_A \
			and _host.combo_index >= COMBO_CORE_END and _host.combo_index < 5:
		var air_next: int = _host._next_combo_index()
		if air_next > 0:
			_host._launch_air_followup_timer = 0.0
			_host._start_attack_segment(air_next, false, COMBO_VARIANT_A, actual_airborne)
			return
	# 持有「浮空追击」时，A3 打中不可挑空 Boss 也能在连招窗内直接起跳追击 A5 空中三连。
	if bool(_host.has_aerial_followup) and _host._aerial_move != null \
			and _host.combo_variant == COMBO_VARIANT_A and _host.combo_index == COMBO_CORE_END \
			and _host.combo_timer > 0.0 and airborne != null:
		_host._launch_air_followup_timer = 0.0
		_host._clear_combo_state()
		_host._start_special(_host._aerial_move, airborne)
		return
	# 击飞强化追击：A3 或重击刚把敌人打浮空后，下一个 J 自动起跳贴脸打 A5 空中三连砸地；
	# 持有「浮空追击」时对不可挑空的贴地 Boss 同样可直接跃起追打。
	if _host.combo_variant == "" and _host._launch_air_followup_timer > 0.0 and _host._aerial_move != null:
		var followup_target = actual_airborne if actual_airborne != null else (airborne if bool(_host.has_aerial_followup) else null)
		if followup_target != null:
			_host._launch_air_followup_timer = 0.0
			_host._start_special(_host._aerial_move, followup_target)
			return
	if airborne != null and _host.combo_variant == "" and _host.has_aerial_followup \
			and _host._aerial_move != null:
		_host._start_special(_host._aerial_move, airborne)
		return
	# 跳跃滞空期间按 J 主动打出空中俯冲下劈，让 Space 具备进攻价值。
	if float(_host.jump_height) > 18.0 and _host._swoop_move != null:
		_host._air_dive_active = true
		_host._jump_velocity = minf(float(_host._jump_velocity), -480.0)
		_host._start_special(_host._swoop_move)
		return
	var next := 1
	if _host.combo_variant != "" and _host.combo_index > 0 and _host.combo_timer > 0.0:
		# 还在同一条链的连招窗口里 → 接下一段。
		next = _host._next_combo_index()
		if next <= 0:
			_host._clear_combo_state()
	_host._start_attack_segment(next)


## 二期 2A：重击由 RB/L 单独触发。它是独立招式，不读也不改 A/B 连招段数。
## 普攻命中进入收招后允许提前取消接重击，消除连段发涩感。
func heavy_input() -> bool:
	_host._cancel_follow()
	if not _host.heavy_ready():
		return false
	if _host.attack_state != "":
		if not can_recovery_cancel("heavy"):
			return false
		_host._cancel_attack()
	if _host._heavy_move == null:
		return false
	_host._heavy_cooldown = HEAVY_COOLDOWN
	_host._start_special(_host._heavy_move)
	return true


## 收招取消判定：普攻/重击命中进入 recovery 后，或走到收招后 60% 窗口时，
## 允许重击/火球/跳跃提前取消后摇；挑空后摇允许直接取消接 A5 空中追击。
func can_recovery_cancel(action: String) -> bool:
	if _host.attack_state != "recovery" or _host._attack_move == null:
		return false
	if action == "aerial_followup":
		if _host._aerial_move == null:
			return false
		if float(_host._launch_air_followup_timer) > 0.0 and _host._airborne_target(true, 230.0) != null:
			return true
		return bool(_host.has_aerial_followup) and _host._airborne_target(false, 230.0) != null \
			and ((_host.combo_variant == COMBO_VARIANT_A and _host.combo_index == COMBO_CORE_END) \
				or String(_host._attack_move.id) == MOVE_HEAVY)
	if action in ["heavy", "throw", "jump"]:
		if bool(_host._attack_hit_landed_this_segment):
			return true
		var total_rec: float = maxf(0.01, _host._move_time(float(_host._attack_move.recovery)))
		var elapsed_ratio: float = 1.0 - (float(_host._attack_phase) / total_rec)
		return elapsed_ratio >= 0.40
	return false


func heavy_ready() -> bool:
	return _host.is_alive and not _host.is_knocked_down and _host.hitstun <= 0.0 \
		and not _host._charge_holding and _host._heavy_cooldown <= 0.0


func heavy_cooldown_left() -> float:
	return _host._heavy_cooldown


func heavy_cooldown_total() -> float:
	return HEAVY_COOLDOWN


func _start_attack_segment(index: int, is_auto := false, variant := "", face_target = null) -> void:
	if _host.combo_a_moves.is_empty() or _host.combo_b_moves.is_empty():
		return
	_host._attack_uses_combo = not is_auto
	if is_auto:
		# 自动挥击永远用最轻的第一段，而且不碰连招状态 ——
		# _host.combo_index / _host.combo_timer 是玩家的手在管的，AI 不许动。
		_host._attack_move = _host.combo_a_moves[0]
	else:
		if variant in [COMBO_VARIANT_A, COMBO_VARIANT_B]:
			_host.combo_variant = variant
		elif _host.combo_variant == "" or _host.combo_index <= 0 or index <= 1:
			_host.combo_variant = _host._pick_combo_variant()
		if _host.combo_index <= 0 or index <= 1:
			_host._combo_target = _host.current_target if _host._target_is_alive(_host.current_target) else null
		if _host.combo_variant != "":
			_host.moves = _host.combo_b_moves if _host.combo_variant == COMBO_VARIANT_B else _host.combo_a_moves
		_host.combo_index = clampi(index, 1, _host.moves.size())
		_host._attack_move = _host.moves[_host.combo_index - 1]
		_host.combo_timer = 0.0
		_host._cooldown_left = maxf(_host._cooldown_left, _host.attack_cooldown)
	_host._begin_attack(face_target)


## 当前路线的下一段。0 = 这条路线已经结束，不应自动续接。
func _next_combo_index() -> int:
	if _host.combo_variant == COMBO_VARIANT_A:
		if _host.combo_index < COMBO_CORE_END:
			return _host.combo_index + 1
		if _host.combo_index == COMBO_CORE_END and _host._airborne_target(true, 230.0) != null:
			return COMBO_A_AIR_START
		if _host.combo_index == COMBO_A_AIR_START and _host._airborne_target(true, 230.0) != null:
			return _host.combo_index + 1
		return 0
	if _host.combo_variant == COMBO_VARIANT_B:
		# 脚姿态三段打完即止，不接空中派生（空中追击是拳套 A 链专属）。
		return _host.combo_index + 1 if _host.combo_index < COMBO_CORE_END else 0
	return 0


func _target_is_alive(target) -> bool:
	return target != null and is_instance_valid(target) and bool(target.get("is_alive"))


## 招式卡出招（T5）：不走连招段数，直接用这张卡的帧数据。
## 它既不占用也不清空 _host.combo_index —— 打完还能接着连普攻。
func _start_special(move, face_target = null) -> void:
	if move == null:
		return
	_host._attack_move = move
	_host._attack_uses_combo = false
	# 出招期间自动攻击要让路，和手动普攻同一条规则。
	_host._cooldown_left = maxf(_host._cooldown_left, _host.attack_cooldown)
	_host._begin_attack(face_target)


## 进入起手状态。手动普攻、自动挥击、招式卡三条路都汇到这里。
func _begin_attack(face_target = null) -> void:
	_host._attack_phase = _host._move_time(float(_host._attack_move.startup))
	_host._attack_hit_ids = {}
	_host._attack_sub_hits = 0
	_host._attack_sub_timer = 0.0
	_host._attack_buffered = false
	_host._attack_hit_landed_this_segment = false
	# 先转身再进出招状态：进去之后朝向就锁死了（见 _host._set_facing）。
	var aim = _host.current_target
	if face_target != null:
		aim = face_target
	elif _host._target_is_alive(_host._combo_target):
		aim = _host._combo_target
	if aim != null and is_instance_valid(aim):
		var dx: float = aim.position.x - _host.position.x
		if absf(dx) > 8.0:
			_host._set_facing(dx > 0.0)
	# 目标感知垫步和冲刺斩/重击的 advance 取较大值，避免叠乘成超长前冲。
	_host._attack_advance_total = maxf(float(_host._attack_move.advance), _host._target_assist_step())
	_host._attack_advance_left = _host._attack_advance_total
	_host.attack_state = "startup"
	# 占住动画状态：出招期间 _host._set_anim 不生效，收招时清空让它重新接管。
	_host._anim_state = "attack"
	# 浮空追击要跟上去：把自己抬起来加一段滞空初速，空中三连才打得完不提前落地。
	var hop := float(_host._attack_move.hop)
	if hop > 0.0 and _host.jump_height <= 0.0 and _host._jump_velocity <= 0.0:
		_host.jump_height = hop
		_host._jump_velocity = 180.0 if String(_host._attack_move.id) == AllyMoveDirector.MOVE_AERIAL else 0.0
	var move_id := String(_host._attack_move.id) if _host._attack_move != null else ""
	if _host.actor != null:
		# 当前招式 id 直接驱动表现：有独立条带就播独立条带，
		# 没图时 battle_actor 自动退回 24 帧总条带的 attack 槽（索引不变）。
		var pose := String(_host._attack_move.pose_direction) if _host._attack_move != null else ""
		# 视觉帧数和战斗阶段同步：招式帧多就按总时长铺满，不会刚播几帧就被下一段打断。
		_host.actor.play_attack(move_id, pose, _host._move_time(_host._attack_move.total_time()))
	_host.attack_started.emit(_host, move_id)


func _tick_attack(delta: float) -> void:
	if _host.attack_state == "":
		if _host.combo_timer > 0.0:
			_host.combo_timer = maxf(0.0, _host.combo_timer - delta)
			if _host.combo_timer <= 0.0:
				# 窗口过了：连招断掉，下一次从第一段开始。
				_host._clear_combo_state()
		return
	_host._attack_phase -= delta
	_host._tick_advance(delta)
	match _host.attack_state:
		"startup":
			if _host._attack_phase <= 0.0:
				if _host._attack_move == null:
					_host._end_attack_segment()
					return
				_host.attack_state = "active"
				_host._attack_phase = _host._move_time(float(_host._attack_move.active))
				# 进判定的这一帧就扫一次：开了倍速时 step 可能比判定窗口还长。
				_host._tick_sub_hits(0.0)
		"active":
			_host._tick_sub_hits(delta)
			# 命中可能触发第 10 关转阶段/终局对话并调用 _cancel_attack() 清空招式，不能再进收招。
			if _host.attack_state != "active" or _host._attack_move == null:
				return
			if _host._attack_phase <= 0.0:
				_host.attack_state = "recovery"
				_host._attack_phase = _host._move_time(float(_host._attack_move.recovery))
		"recovery":
			if _host._attack_phase <= 0.0:
				_host._end_attack_segment()


## 多段判定（T5）：把判定窗口平均切成 hits 份，每份重新允许命中同一个目标。
## hits = 1 时和普通普攻完全一致（每帧扫，同一目标只吃一次），所以老招式没变化。
func _tick_sub_hits(delta: float) -> void:
	var move = _host._attack_move
	if move == null:
		return
	var total := maxi(1, int(move.hits))
	if _host._attack_sub_hits < total:
		_host._attack_sub_timer -= delta
		if _host._attack_sub_timer <= 0.0:
			_host._attack_sub_hits += 1
			_host.attack_sub_hit_started.emit(_host, String(move.id), _host._attack_sub_hits)
			if _host._attack_move != move:
				return
			_host._attack_sub_timer = _host._move_time(float(move.active)) / float(total)
			_host._attack_hit_ids = {}
	_host._scan_attack_hits()


## 出招位移：在起手 + 判定这两段里把实际位移均匀走完，收招不再前进。
func _tick_advance(delta: float) -> void:
	if _host._attack_advance_left <= 0.0 or _host.attack_state == "recovery" or _host._attack_move == null:
		return
	var window: float = _host._move_time(float(_host._attack_move.startup) + float(_host._attack_move.active))
	var speed: float = _host._attack_advance_total / maxf(0.001, window)
	var step := minf(_host._attack_advance_left, speed * delta)
	_host._attack_advance_left -= step
	var direction := 1.0 if _host._facing_right else -1.0
	_host.position.x = clampf(_host.position.x + direction * step, _host.min_x, _host.max_x)


## 出招瞬间只给正前方、近同纵深的目标补一小步；目标已在判定距离内则不位移。
func _target_assist_step() -> float:
	# 招式资源可以写更大的专属前冲；没写时也给所有普攻一个很短的默认垫步。
	var cap := maxf(float(_host._attack_move.assist_step), DEFAULT_ASSIST_STEP)
	var hit_distance: float = float(_host._attack_move.reach) + _host.melee_reach_bonus + 32.0
	var direction := 1.0 if _host._facing_right else -1.0
	var best_gap := INF
	var candidates: Array = _host._enemy_list()
	if _host._target_is_alive(_host._combo_target):
		candidates = [_host._combo_target]
	for target in candidates:
		if target == null or not is_instance_valid(target) or not bool(target.get("is_alive")):
			continue
		var signed_dx: float = (target.position.x - _host.position.x) * direction
		if signed_dx <= 0.0 or signed_dx > ASSIST_TRIGGER_RANGE:
			continue
		if absf(target.position.y - _host.position.y) > ASSIST_TRIGGER_DEPTH:
			continue
		best_gap = minf(best_gap, signed_dx - hit_distance)
	if is_inf(best_gap) or best_gap <= 0.0:
		return 0.0
	# 加半像素安全边，避免身体边缘恰好擦到 Rect2 边界时仍判空。
	return minf(cap, best_gap + ASSIST_HIT_MARGIN)


func _end_attack_segment() -> void:
	var uses_combo: bool = _host._attack_uses_combo
	var next_index: int = _host._next_combo_index() if uses_combo and _host.combo_variant != "" else 0
	_host._attack_uses_combo = true
	_host.attack_state = ""
	_host._attack_move = null
	_host._attack_hit_ids = {}
	_host._attack_advance_total = 0.0
	# 清空动画状态：下一帧 _host._set_anim 才会重新播走位/待机。
	_host._anim_state = ""
	if not uses_combo:
		# 自动挥击和招式卡都不进连招窗口：玩家的段数一点没被动过，
		# 所以随时按 J 都还是从自己那一段接上。
		if _host._attack_buffered:
			_host._attack_buffered = false
			_host.attack_input()
		return
	if next_index <= 0:
		var buffered_restart: bool = bool(_host._attack_buffered)
		_host._clear_combo_state()
		_host._attack_buffered = false
		# 末段收招期提前按下的攻击键直接续开下一轮第一段，避免最后一下吞键。
		if buffered_restart and bool(_host.is_alive) and not bool(_host.is_knocked_down) \
				and float(_host.hitstun) <= 0.0 and not bool(_host._charge_holding):
			_host._start_attack_segment(1)
		return
	_host.combo_timer = COMBO_WINDOW
	if _host._attack_buffered:
		_host._attack_buffered = false
		_host._start_attack_segment(next_index)


## 自动攻击只处理已经进入近战距离的目标；够不着就交给玩家走位接近。
func _auto_attack(target_node: Node2D) -> void:
	if not _host._in_melee_reach(target_node):
		return
	if _host.hero_key == "mika" and not _host.moves.is_empty() and _host._in_melee_reach(target_node):
		_host._cooldown_left = _host._attack_interval()
		_host._start_attack_segment(1, true)
		return
	_host._attack(target_node)


## 够不够得着挥一下：横向落在判定盒可及距离内，纵向在同一条带上。
func _in_melee_reach(target_node: Node2D) -> bool:
	if target_node == null or not is_instance_valid(target_node):
		return false
	var reach: float = ATTACK_REACH
	if not _host.moves.is_empty():
		reach = float(_host.moves[0].reach) + _host.melee_reach_bonus
	# 判定盒从身体中心往前伸 reach，目标身体自己还有半宽 32，
	# 两个加起来才是"中心到中心"的真实可及距离（和 _host.attack_rect 的相交条件一致）。
	if absf(target_node.position.x - _host.position.x) > reach + 32.0:
		return false
	return absf(target_node.position.y - _host.position.y) <= _host.attack_depth()


## 够得着的浮空追击目标。普通敌人必须先被挑空；
## 小 boss 也吃挑空（LAUNCH_MINI_BOSS），但米卡仍可主动跳起打它们。找不到就走普通段。
func _airborne_target(require_actual_airborne := false, reach_override: float = -1.0):
	var reach: float = ATTACK_REACH
	if _host._attack_move != null:
		reach = maxf(float(_host._attack_move.reach), ATTACK_REACH) + _host.melee_reach_bonus
	elif _host.combo_variant != "" and _host.combo_index > 0 and _host.combo_index <= _host.moves.size():
		# 收招后 _host._attack_move 会被清空，但连招窗口仍属于刚打完的这一段。
		# 用当前段射程判断空中目标，避免目标只被轻退几像素就丢失 A4/A5 入口。
		reach = maxf(float(_host.moves[_host.combo_index - 1].reach), ATTACK_REACH) + _host.melee_reach_bonus
	if reach_override > 0.0:
		reach = maxf(reach, reach_override + _host.melee_reach_bonus)
	if _host._target_is_alive(_host._combo_target) and _host._combo_target.has_method("is_aerial_attack_target") \
			and bool(_host._combo_target.is_aerial_attack_target()):
		if (not require_actual_airborne or (
				_host._combo_target.has_method("is_airborne")
				and bool(_host._combo_target.is_airborne()))) \
				and absf(_host._combo_target.position.x - _host.position.x) <= reach + 32.0 \
				and absf(_host._combo_target.position.y - _host.position.y) <= _host.attack_depth():
			return _host._combo_target
	for target in _host._enemy_list():
		if target == null or not is_instance_valid(target) or not bool(target.get("is_alive")):
			continue
		if not (target.has_method("is_aerial_attack_target") and bool(target.is_aerial_attack_target())):
			continue
		if require_actual_airborne and (
				not target.has_method("is_airborne")
				or not bool(target.is_airborne())):
			continue
		if absf(target.position.x - _host.position.x) > reach + 32.0:
			continue
		if absf(target.position.y - _host.position.y) > _host.attack_depth():
			continue
		return target
	return null


## 命中判定：矩形相交 + 纵深容差（决策 D5，不引入 Area2D）。
func _scan_attack_hits() -> void:
	var move = _host._attack_move
	if move == null:
		return
	var rect: Rect2 = _host.attack_rect()
	for target in _host._enemy_list():
		# 命中前一个敌人可能触发 Boss 转阶段对话并取消本次攻击，立即收手不再扫后续目标。
		if _host._attack_move != move:
			break
		if target == null or not is_instance_valid(target):
			continue
		if not bool(target.get("is_alive")):
			continue
		var key: int = target.get_instance_id()
		if _host._attack_hit_ids.has(key):
			# 同一段挥击里，一个目标只吃一次伤害。
			continue
		if absf(float(target.position.y) - _host.position.y) > _host.attack_depth():
			continue
		if target.has_method("is_airborne") and bool(target.is_airborne()) \
				and not bool(move.aerial):
			# 浮空的敌人普攻打不到 —— 这就是「浮空追击」这张卡的价值（T5）。
			continue
		if not rect.intersects(target.body_rect()):
			continue
		_host._attack_hit_ids[key] = true
		_host._deal_melee_hit(target)


func _deal_melee_hit(target) -> void:
	var move = _host._attack_move
	if move == null:
		return
	var crit: bool = randf() < _host.crit_chance_melee
	var counter_active: bool = float(_host.counter_buff_timer) > 0.0
	var surge_active: bool = float(_host.stance_surge_timer) > 0.0
	var flush_active: bool = surge_active and bool(_host.has_stance_flush) and float(_host._stance_flush_cd) <= 0.0
	var damage_scale := float(move.damage_scale)
	if counter_active:
		crit = true
		damage_scale *= 1.5
	if surge_active:
		damage_scale *= 1.25 if flush_active else 1.20
		if flush_active:
			crit = true
	var target_airborne: bool = target.has_method("is_airborne") and bool(target.is_airborne())
	var is_aerial_move: bool = bool(move.aerial) or String(move.id) == "mika_swoop_kick"
	var aerial_syn: int = _host.synergy_level("aerial")
	if aerial_syn >= 2 and target_airborne:
		# 空连共鸣 2 件：浮空目标受击增伤 +25%。
		damage_scale *= 1.25
	if bool(_host.has_aerial_followup) and is_aerial_move:
		# 浮空追击词条额外强化所有空中招式（A4/A5）伤害（★1 +30%，每星 +10%）。
		damage_scale *= TraitsType.aerial_followup_mult(_host.star_of("aerial_followup"))
	if float(_host.air_damage_scale) > 1.0 and (target_airborne or is_aerial_move):
		# 「滞空轻羽」：空中招式与对浮空目标额外增伤（每星 ×1.18）。
		damage_scale *= float(_host.air_damage_scale)
	var brawler_syn: int = _host.synergy_level("brawler")
	if brawler_syn >= 2:
		# 撞击共鸣 2 件：全近战伤害 +15%。
		damage_scale *= 1.15
	if int(_host.combo_surge_stacks) > 0 and _host.battle != null and is_instance_valid(_host.battle):
		# 「越战越勇」：每 10 连击 +4%（每星上限 +16%），鼓励持续压制不断连。
		var cur_combo: int = int(_host.battle.get("combo"))
		var combo_tiers: int = mini(4, maxi(0, cur_combo) / 10)
		if combo_tiers > 0:
			damage_scale *= 1.0 + float(combo_tiers) * 0.04 * float(_host.combo_surge_stacks)
	if _host.has_combo_finisher and _host._attack_uses_combo and _host.combo_index == 3:
		damage_scale *= TraitsType.combo_finisher_mult(_host.star_of("combo_finisher"))
	if String(move.id) == MOVE_DASH_SLASH:
		damage_scale *= _host.dash_slash_damage_scale * TraitsType.dash_attack_star_ratio(_host.star_of("dash_attack"))
	var dodge_heavy_active: bool = String(move.id) == MOVE_HEAVY and float(_host.dodge_heavy_buff_timer) > 0.0 and bool(_host.has_dodge_reset_heavy)
	if String(move.id) == MOVE_HEAVY:
		damage_scale *= _host.heavy_damage_scale
		if dodge_heavy_active:
			damage_scale *= TraitsType.dodge_reset_heavy_damage_mult(_host.star_of("dodge_reset_heavy"))
	var lucky_syn: int = _host.synergy_level("lucky")
	var crit_mult: float = float(_host.melee_crit_multiplier) + (0.35 if lucky_syn >= 3 else 0.0)
	var damage := maxi(1, int(round(float(_host.atk_melee) * damage_scale
		* (crit_mult if crit else 1.0))))
	# 受击反应（T2）由受击方自己算方向，这里只声明力度和硬直。
	var stance_kb_scale: float = 1.15 if _host.combo_variant == COMBO_VARIANT_B else 1.0
	var reaction := {
		"hitstun": 0.34 if int(move.hitstop_tier) >= 2 else 0.22,
		"knockback": float(move.knockback) * _host._knockback_multiplier()
			* _host.melee_knockback_scale * stance_kb_scale,
	}
	# 重击、冲刺斩与脚姿态 B2/B3（及撞击 2 件下所有高停顿强击）自带破防/破盾属性。
	if String(move.id) == MOVE_HEAVY or String(move.id) == MOVE_DASH_SLASH \
			or (_host.combo_variant == COMBO_VARIANT_B and _host.combo_index >= 2) \
			or (brawler_syn >= 2 and int(move.hitstop_tier) >= 2):
		reaction["guard_break"] = true
	# 挑空 / 砸地（T5）：都写在招式的 .tres 里，代码不认识具体是哪一招。
	if float(move.launch) > 0.0:
		reaction["launch"] = float(move.launch)
	if float(move.slam) > 0.0 and _host._attack_sub_hits >= maxi(1, int(move.hits)):
		# 只在最后一击砸：中间那几下要把目标留在空中，不然三连打不完。
		reaction["slam"] = float(move.slam)
	var hp_before: int = int(target.get("hp"))
	if target.has_method("take_damage"):
		target.call("take_damage", damage, _host, reaction)
	if int(target.get("hp")) >= hp_before:
		# Boss 切形态的无敌窗口把这下挡掉了：不算命中，T4 的连击也就不该加。
		return
	_host._attack_hit_landed_this_segment = true
	if counter_active:
		_host.counter_buff_timer = 0.0
		if _host.actor != null and not _host.is_dashing():
			_host.actor.modulate = Color.WHITE
		_host.counter_strike_landed.emit(target, damage)
	if dodge_heavy_active:
		_host.dodge_heavy_buff_timer = 0.0
	if surge_active:
		_host.stance_surge_timer = 0.0
		if flush_active:
			# 顺子切姿内置冷却（★1 2.5s，每星 ×0.88），防止高频切姿无限刷必暴余波。
			var sf_vals: Dictionary = TraitsType.stance_flush_values(_host.star_of("stance_flush"))
			_host._stance_flush_cd = float(sf_vals["cooldown"])
		_host.stance_surge_landed.emit(target, damage, flush_active)
	if aerial_syn >= 3 and (bool(move.aerial) or String(move.id) == "mika_swoop_kick"):
		# 空连共鸣 3 件：空中追击/下劈命中立即缩减重击与火球冷却 1.2s。
		_host._heavy_cooldown = maxf(0.0, float(_host._heavy_cooldown) - 1.2)
		_host._throw_cooldown = maxf(0.0, float(_host._throw_cooldown) - 1.2)
	if bool(_host.has_lucky_six):
		_host._lucky_hit_counter = int(_host._lucky_hit_counter) + 1
		var lucky_req: int = TraitsType.lucky_six_hits_required(_host.star_of("lucky_six"))
		if int(_host._lucky_hit_counter) >= lucky_req:
			_host._lucky_hit_counter = 0
			var min_face: int = 3 if lucky_syn >= 3 else 1
			var die_face: int = randi_range(min_face, 6)
			var bonus_dmg: int = maxi(4, int(round(float(_host.atk_melee) * (0.25 * float(die_face)))))
			_host.lucky_six_triggered.emit(target, die_face, bonus_dmg)
	# take_damage 同步信号可能取消当前攻击（如 99 号转阶段对话），用本地快照继续结算并跳过滞空追击挂起。
	if _host._attack_move == move and float(move.launch) > 0.0 and not bool(move.aerial):
		_host._launch_air_followup_timer = 1.25
	if crit:
		_host.critical_hit.emit(target, damage)
	if _host.has_lifesteal and _host._lifesteal_cooldown <= 0.0:
		var ls_vals: Dictionary = TraitsType.lifesteal_values(_host.star_of("lifesteal"))
		_host.apply_heal(int(ls_vals["heal"]))
		_host._lifesteal_cooldown = float(ls_vals["interval"])
	_host.hit_landed.emit(target, damage)


## 出招判定盒：从身体中心往前伸 reach 像素，高度沿用 _host.body_rect（跳跃时自动抬起）。
## 没在出招时也能调用（测试和 T5 的招式卡要用），此时用默认射程。
func attack_rect() -> Rect2:
	var body: Rect2 = _host.body_rect()
	var reach: float = ATTACK_REACH + _host.melee_reach_bonus
	if _host._attack_move != null:
		reach = float(_host._attack_move.reach) + _host.melee_reach_bonus
	if _host.has_cleave:
		var cleave_bonus: float = TraitsType.cleave_depth_bonus(_host.star_of("cleave"))
		body.position.y -= cleave_bonus
		body.size.y += cleave_bonus * 2.0
	var center_x: float = body.position.x + body.size.x * 0.5
	if _host._facing_right:
		return Rect2(center_x, body.position.y, reach, body.size.y)
	return Rect2(center_x - reach, body.position.y, reach, body.size.y)


## 当前攻击的纵深容差。「扇形斩」扩大判定盒；脚姿态 B 链横扫略宽 +16px 便于清群解围。
func attack_depth() -> float:
	var cleave_bonus: float = TraitsType.cleave_depth_bonus(_host.star_of("cleave")) if _host.has_cleave else 0.0
	var depth: float = ATTACK_DEPTH + cleave_bonus
	if _host.combo_variant == COMBO_VARIANT_B:
		depth += 16.0
	return depth


## 连段攻速压缩整套招式的三个阶段和多段出伤间隔，不改共享的 .tres 资源。
func _move_time(seconds: float) -> float:
	return seconds / maxf(0.01, _host._effective_melee_speed_scale())


## 攻速卡与鲨鲨光环统一在这里乘算；鲨鲨离场后自动恢复。
func _effective_melee_speed_scale() -> float:
	var scale: float = _host.melee_attack_speed_scale
	if _host.hero_key == "mika" and _host._has_active_summon("shark"):
		scale *= 1.20
	return scale


## 正在打（或刚打完）那一段的帧数据：战场按 hitstop_tier 排分级停顿。
func current_move():
	return _host._attack_move


func current_move_id() -> String:
	return String(_host._attack_move.id) if _host._attack_move != null else ""


func attack_hit_index() -> int:
	return _host._attack_sub_hits


## 场上敌人：战场维护，这里只读。
## 用 get() 动态取，避免和 LuckyRealtimeBattle 形成循环脚本依赖。
func _enemy_list() -> Array:
	if _host.battle == null or not is_instance_valid(_host.battle):
		return []
	var list: Variant = _host.battle.get("enemies")
	return list if typeof(list) == TYPE_ARRAY else []
