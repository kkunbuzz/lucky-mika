class_name BattleEnemyHitDirector
extends RefCounted
## 敌方受击与击飞：伤害结算（唯一入口 take_damage）、减伤盾、受击反应（硬直 / 击退 /
## 挑空 / 砸地 / 打断前摇）、硬直期间的击退衰减、浮空物理与落地、死亡收尾。
#
# 不持有状态：全部字段与常量都属于宿主 battle_enemy.gd，本类只经 _host 读写。
# 宿主不做强类型，经 _host 取到的值都是 Variant，派生局部量一律显式标类型（不能 :=）。
# 数值（硬直、击退、挑空、重力、起身锁）全部沿用宿主常量，本模块不改任何数值。
# 宿主的 _tick_hitstun 保留 super 调用（基类扣硬直），击退部分委托到 tick_knockback。

var _host


func _init(host) -> void:
	_host = host


## hit_options 只有近战招式会带（{"hitstun":…, "knockback":…}）。
## 子弹不带 —— 追踪弹几乎必中，每发都硬直会把敌人钉在原地，手感反而变差。
func take_damage(amount: int, source = null, hit_options: Dictionary = {}) -> void:
	if not _host.is_alive or _host.invulnerable_timer > 0.0 or _host._reviving:
		return
	var dealt: int = maxi(0, amount)
	var guard_break: bool = bool(hit_options.get("guard_break", false))
	if _host.hit_count_mode:
		# 受击计数制（99 号）：无论原始伤害量（含暴击），一次受击只扣 1 点，
		# 保证每条命至少吃满 100 下，不会被暴击流突然秒掉。
		dealt = 1
	else:
		# 通用破盾：重击 / 蓄力命中带减伤盾的敌人直接碎盾并附带额外硬直。
		if guard_break and float(_host.damage_reduction) > 0.0:
			_host._shield_timer = 0.0
			_host.damage_reduction = 0.0
			_host.hitstun = maxf(float(_host.hitstun), 0.45)
			_host.shield_broken.emit(_host)
		elif float(_host.damage_reduction) > 0.0:
			var reduction: float = _host.damage_reduction
			dealt = maxi(1, int(round(float(dealt) * (1.0 - reduction))))
			if dealt > 0:
				_host.shield_absorbed.emit(_host)
		# 守卫 41 号正面护甲与破防机制：正面减伤 45%，绕背 ×1.25，重击/B 踢/蓄力直接破防 1.5s。
		if String(_host.enemy_key) == "enemy_guard" and dealt > 0:
			if float(_host.guard_broken_timer) > 0.0:
				dealt = maxi(1, int(round(float(dealt) * 1.35)))
			elif guard_break:
				_host.guard_broken_timer = 1.5
				_host.hitstun = maxf(float(_host.hitstun), 0.55)
				_host.shield_broken.emit(_host)
			elif source != null and is_instance_valid(source) and source is Node2D:
				var facing_sign: float = 1.0 if bool(_host._facing_right) else -1.0
				var rel_x: float = (source as Node2D).position.x - float(_host.position.x)
				if rel_x * facing_sign > -8.0:
					dealt = maxi(1, int(round(float(dealt) * 0.55)))
					_host.shield_absorbed.emit(_host)
				else:
					dealt = maxi(1, int(round(float(dealt) * 1.25)))
		# 核心过载破绽易伤：Boss 大招后的破绽期吃 ×1.30 伤害，并同步放宽单击软上限。
		var staggered: bool = float(_host.stagger_timer) > 0.0
		if staggered and dealt > 0:
			dealt = maxi(1, int(round(float(dealt) * 1.30)))
		# 真实血量软上限（99 号）：按最大生命比例封顶单次伤害，暴击/重击仍明显更痛且不会一击秒杀。
		var cap_ratio: float = float(_host.max_hit_ratio)
		if cap_ratio > 0.0 and dealt > 0:
			var effective_ratio: float = cap_ratio * (1.30 if staggered else 1.0)
			var soft_cap: int = maxi(1, int(round(float(_host.max_hp) * effective_ratio)))
			dealt = mini(dealt, soft_cap)
	var hp_before: int = _host.hp
	_host.hp = maxi(0, hp_before - dealt)
	if source != null and is_instance_valid(source) and source.has_method("get_display_name"):
		_host._last_attacker = String(source.call("get_display_name"))
	if _host.actor != null:
		_host.actor.set_hp(_host.hp, _host.max_hp)
	if dealt > 0:
		_host._identity_reveal = _host.IDENTITY_REVEAL_TIME
		_host._sync_identity_chrome()
	if dealt > 0 and not hit_options.is_empty() and not _host._strong_attack_active:
		apply_hit_reaction(source, hit_options)
	if _host.hp <= 0:
		if _host.lives_remaining > 1:
			_host._start_revive()
			return
		_host._die()
		return
	# 多命单位（99 号）的形态切换只走复活流程，不按血量比例提前跳阶段。
	if not _host.hit_count_mode and int(_host.lives_total) <= 1:
		_host._check_phase()
	if _host.actor != null and not _host._strong_attack_active:
		# 受击动作与硬直同步，避免逻辑恢复后还锁在 hurt 姿态里滑步。
		var hitstun_normal: float = _host.HITSTUN_NORMAL
		var hitstun_now: float = _host.hitstun
		_host.actor.play_hit(maxf(hitstun_normal, hitstun_now))
		# 被挑空时用角色自己的完整击飞条带；普通受击仍走 3 帧 hurt。
		if _host._air_velocity > 0.0:
			_host.actor.play_knockback()


## 被罩住：减伤一段时间（警察机器人的护盾光环）。
func apply_shield(reduction: float, duration: float) -> void:
	var current: float = _host.damage_reduction
	_host.damage_reduction = maxf(current, reduction)
	var timer: float = _host._shield_timer
	_host._shield_timer = maxf(timer, duration)


## 受击反应（T2）：硬直 + 击退 + 打断攻击前摇。
func apply_hit_reaction(source, options: Dictionary) -> void:
	var hitstun_now: float = _host.hitstun
	var hitstun_normal: float = _host.HITSTUN_NORMAL
	_host.hitstun = maxf(hitstun_now, float(options.get("hitstun", hitstun_normal)))
	var force: float = float(options.get("knockback", 0.0))
	if force > 0.0:
		# 方向 = 背对攻击者。贴到同一个 x 上时统一往右推（敌人从右边进场）。
		var direction: float = 1.0
		if source != null and is_instance_valid(source) and source is Node2D:
			direction = 1.0 if _host.position.x >= (source as Node2D).position.x else -1.0
		# 叠加而不是覆盖：三段连招接在一起时，退得越来越远。
		var knockback_max: float = _host.KNOCKBACK_MAX
		var velocity: Vector2 = _host.knockback_vel
		if velocity.length() < 10.0:
			_host._domino_hit_ids.clear()
		velocity.x = clampf(velocity.x + direction * force, -knockback_max, knockback_max)
		_host.knockback_vel = velocity
	_host._retreat_timer = 0.0
	if _host._ai_director != null and _host._ai_director.has_method("on_melee_hit_received"):
		_host._ai_director.on_melee_hit_received()
	var launch: float = float(options.get("launch", 0.0))
	# 吃挑空/击飞的单位：杂兵一直吃；小 boss 由 LAUNCH_MINI_BOSS 开关控制。
	# 99 号大 boss 是重装单位，不吃挑空 —— 它吃硬直和横向退让。
	# 没有专属击飞条带的单位走「懒人版」：只把图抬起来 + 锁住受击姿态。
	if launch > 0.0 and _host.can_be_launched():
		# 挑空（T5）：取 max 而不是覆盖，多段技中间那几下不会把它按回地面。
		var air_velocity: float = _host._air_velocity
		_host._air_velocity = maxf(air_velocity, launch)
	var slam: float = float(options.get("slam", 0.0))
	if slam > 0.0 and _host.air_height > 0.0:
		# 砸回地面：负速度 = 加速下落，落地那一下由 tick_air 发反馈。
		_host._air_velocity = -slam
		_host._slam_pending = true
	# 打断前摇：不然它硬直结束的瞬间还会把挨打前那一下打出来。
	if _host._attack_phase > 0.0:
		# 前摇被打断，这一下打不出去了 → 名额立刻还回去，别人才能补上（T3）。
		_host._release_attack_slot()
	_host._attack_phase = 0.0
	_host._attack_target = null


## 硬直期间只做一件事：被击退推着退，指数衰减，退到场地边界就停。
## 宿主的 _tick_hitstun 先调 super（基类扣硬直），再调这里，顺序与搬迁前一致。
func tick_knockback(delta: float) -> void:
	var velocity: Vector2 = _host.knockback_vel
	if velocity != Vector2.ZERO:
		var decay: float = _host.KNOCKBACK_DECAY
		velocity *= exp(-delta / decay)
		var min_x: float = _host.min_x
		var max_x: float = _host.max_x
		_host.position.x = clampf(_host.position.x + velocity.x * delta, min_x, max_x)
		if absf(velocity.x) >= 105.0 and _host.battle != null and is_instance_valid(_host.battle) \
				and _host.battle.has_method("resolve_domino_collision"):
			_host.battle.resolve_domino_collision(_host)
		if velocity.length() < 6.0:
			velocity = Vector2.ZERO
			_host._domino_hit_ids.clear()
		_host.knockback_vel = velocity
	if _host.hitstun <= 0.0:
		_host.knockback_vel = Vector2.ZERO
		_host._domino_hit_ids.clear()
		# 清空动画状态：下一帧 AI 才会重新播走位/待机（hurt 槽自己会收回 idle）。
		_host._anim_state = ""


## 有没有专属击飞条带。杂兵有（enemy_*_knockback），小 boss 没有 →
## 走懒人版击飞（只抬图 + 锁姿态）。
func _has_knockback_strip() -> bool:
	if _host.actor == null:
		return false
	var key: String = String(_host.actor.unit_key)
	if key == "":
		return false
	return _host.actor.has_independent_action(StringName(key + "_knockback"))


## 浮空物理（T5）：和米卡的 _tick_jump 同一套算法，视觉上也一样 ——
## 身体抬起来、影子留在地面并变小变淡。
func tick_air(delta: float) -> void:
	var air_height: float = _host.air_height
	var air_velocity: float = _host._air_velocity
	if air_height <= 0.0 and air_velocity <= 0.0:
		return
	var gravity: float = _host.AIR_GRAVITY
	air_velocity -= gravity * delta
	air_height = maxf(0.0, air_height + air_velocity * delta)
	_host._air_velocity = air_velocity
	_host.air_height = air_height
	var foot_offset: float = _host.FOOT_OFFSET
	if _host.actor != null:
		_host.actor.position.y = -foot_offset - air_height
		if air_height > 0.0 and not _has_knockback_strip():
			# 懒人版击飞：没有专属击飞条带（小 boss）就锁住受击姿态，
			# 否则 hurt 播完会自动回走位 —— 空中走路是穿帮。
			_host.actor.set_pose_lock(true)
	if _host._shadow != null:
		var air: float = clampf(air_height / 140.0, 0.0, 1.0)
		_host._shadow.scale = Vector2(1.0 - air * 0.48, 1.0 - air * 0.48)
		_host._shadow.modulate = Color(1.0, 1.0, 1.0, 1.0 - air * 0.72)
	if air_height > 0.0:
		return
	# 落地：速度归零、精灵和影子回到静止值（反馈必须能回到 rest，不然读不出"落地"）。
	var hard: bool = _host._slam_pending
	_host._slam_pending = false
	_host._air_velocity = 0.0
	if _host.actor != null:
		_host.actor.position.y = -foot_offset
		# 落地解除姿态锁：交回走位控制权。
		_host.actor.set_pose_lock(false)
	if _host._shadow != null:
		_host._shadow.scale = Vector2.ONE
		_host._shadow.modulate = Color.WHITE
	# 落地后统一进入起身锁：别让被挑起来的单位落地瞬间就反手。
	if _host.can_be_launched():
		_host._getup_lock = _host.GETUP_LOCK_TIME
	_host.landed.emit(_host, hard)


## 死亡收尾（基类 _die 调用宿主 _before_death，宿主薄委托到这里）。
func before_death() -> void:
	_host._release_attack_slot()
	_host.identity_locked = false
	_host._identity_reveal = 0.0
	if _host.actor != null:
		_host.actor.set_identity_chrome_visible(false)
	# 空中被打死要把姿态收回来，不然倒地的动画会飘在半空。
	_host.air_height = 0.0
	_host._air_velocity = 0.0
	_host._slam_pending = false
	_host._getup_lock = 0.0
	if _host.actor != null:
		var foot_offset: float = _host.FOOT_OFFSET
		_host.actor.position.y = -foot_offset
		# 姿态锁也要解掉：否则尸体停在最后一帧。
		_host.actor.set_pose_lock(false)
