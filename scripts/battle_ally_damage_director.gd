class_name BattleAllyDamageDirector
extends RefCounted

## 米卡受击导演：伤害结算、受击打断、倒地与起身整体搬迁。
## host 保持弱类型，避免和 LuckyBattleAlly 形成循环类型依赖。

const HERO_HITSTUN := 0.08
const KNOCKDOWN_TIME := 1.35
const GETUP_INVULNERABLE_TIME := 0.55
const FOOT_OFFSET := 196.0
const KNOCKDOWN_GRAVITY := 1350.0
const KNOCKDOWN_AIR_DRAG := 320.0
const KNOCKDOWN_GROUND_DRAG := 760.0

var _host


func _init(host) -> void:
	_host = host


func take_damage(amount: int, source = null, hit_options: Dictionary = {}) -> void:
	if not _host.is_alive or _host.is_invulnerable or _host.is_knocked_down or _host.getup_invulnerable_timer > 0.0:
		return
	var raw_amount: int = maxi(0, amount)
	if raw_amount > 0 and int(_host.flat_damage_reduction) > 0:
		# 「软垫护甲」：固定减伤，最低保留 1 点伤害避免完全免疫。
		raw_amount = maxi(1, raw_amount - int(_host.flat_damage_reduction))
	var dealt: int = _host.absorb_shield_damage(raw_amount)
	var force_knockdown: bool = bool(hit_options.get("knockdown", false))
	var has_valid_source: bool = source != null and is_instance_valid(source) and source is Node2D
	var dir_x: float = -1.0 if bool(_host._facing_right) else 1.0
	if has_valid_source:
		var source_node: Node2D = source as Node2D
		dir_x = -1.0 if source_node.position.x >= _host.position.x else 1.0
	_host.last_hit_dir_x = dir_x
	if dealt > 0 or force_knockdown:
		_host._cancel_follow()
		if _host.attack_state != "":
			# 受击打断普通出招，避免“动画在挨打、逻辑还在砍”的双状态，并解锁转身。
			_host._cancel_attack()
		if bool(_host.is_charging()):
			# 实血受击同步打断蓄力，避免米卡站着播挨打/待机却暗中继续蓄满发波。
			_host._cancel_charge()
		if has_valid_source:
			_host._set_facing(dir_x < 0.0)
		# 玩家硬直只有 0.08s（T2）：够"顿一下"，不至于打断走位节奏。
		_host.hitstun = maxf(_host.hitstun, HERO_HITSTUN)
	elif has_valid_source:
		_host._set_facing(dir_x < 0.0)
	_host.damage_taken += dealt
	# Boss 强普攻不会把米卡打死：生命最低留 1，改成倒地博弈。
	_host.hp = maxi(1 if force_knockdown else 0, _host.hp - dealt)
	if _host.actor != null:
		if String(_host.hero_key) == "mika" and (dealt > 0 or force_knockdown) and _host.hp > 0:
			_host._foot_hp_reveal = float(_host.FOOT_HP_REVEAL_TIME)
			_host.actor.set_hp_only_visible(true, 1.0)
		_host.actor.set_hp(_host.hp, _host.max_hp)
	if force_knockdown:
		begin_knockdown()
	elif _host.hp <= 0:
		# 战败倒地赋予沉重击退抛物线，is_knocked_down 保持 false 以遵守失败判定白盒契约。
		_host._cancel_charge()
		_host._launch_air_followup_timer = 0.0
		_host._dash_time = 0.0
		_host._push_slide_vel_x = 0.0
		_host._kd_vel_x = float(_host.last_hit_dir_x) * 230.0
		_host._kd_air_vel = 195.0 if float(_host.jump_height) <= 2.0 else maxf(float(_host._jump_velocity), 90.0)
		_host._kd_bounces = 0
		_host._jump_velocity = 0.0
		_host._die()
	elif _host.actor != null:
		_host.actor.play_hit(maxf(0.12, HERO_HITSTUN))


func begin_knockdown() -> void:
	_host._cancel_follow()
	_host.is_knocked_down = true
	_host.is_invulnerable = false
	_host.knockdown_timer = KNOCKDOWN_TIME
	_host.knockdown_count += 1
	_host.hitstun = 0.0
	_host.getup_invulnerable_timer = 0.0
	_host._restore_getup_blink()
	_host.release_charge()
	_host._launch_air_followup_timer = 0.0
	_host._dash_time = 0.0
	_host._push_slide_vel_x = 0.0
	_host._cancel_attack()
	# 横版街机击飞抛物线：地面跃起约 32px，空中被击中则保留当前高度加速砸向地面。
	_host._kd_vel_x = float(_host.last_hit_dir_x) * 275.0
	if float(_host.jump_height) <= 2.0:
		_host._kd_air_vel = 225.0
	else:
		_host._kd_air_vel = minf(float(_host._jump_velocity), 60.0)
	_host._jump_velocity = 0.0
	_host._kd_bounces = 0
	_sync_air_visuals()
	if _host.actor != null:
		_host.actor.play_knockdown(KNOCKDOWN_TIME)
	_host.knocked_down.emit(_host)


## 推进倒地/战败的水平滑行与一次触地小弹跳；返回本帧是否发生了首次砸地反弹。
func tick_knockdown_motion(delta: float) -> bool:
	if delta <= 0.0:
		return false
	var airborne: bool = float(_host.jump_height) > 0.0 or float(_host._kd_air_vel) != 0.0 or int(_host._kd_bounces) < 2
	if absf(float(_host._kd_vel_x)) > 0.01:
		_host.position.x = clampf(
			float(_host.position.x) + float(_host._kd_vel_x) * delta,
			float(_host.min_x),
			float(_host.max_x),
		)
		var drag: float = KNOCKDOWN_AIR_DRAG if airborne else KNOCKDOWN_GROUND_DRAG
		_host._kd_vel_x = move_toward(float(_host._kd_vel_x), 0.0, drag * delta)
	var slammed: bool = false
	if int(_host._kd_bounces) < 2 and (float(_host.jump_height) > 0.0 or float(_host._kd_air_vel) != 0.0):
		_host._kd_air_vel = float(_host._kd_air_vel) - KNOCKDOWN_GRAVITY * delta
		_host.jump_height = float(_host.jump_height) + float(_host._kd_air_vel) * delta
		if float(_host.jump_height) <= 0.0:
			_host.jump_height = 0.0
			if int(_host._kd_bounces) == 0:
				_host._kd_air_vel = 105.0
				_host._kd_bounces = 1
				_apply_bounce_squash()
				slammed = true
			else:
				_host._kd_air_vel = 0.0
				_host._kd_bounces = 2
	elif float(_host.jump_height) <= 0.0:
		_host.jump_height = 0.0
		_host._kd_air_vel = 0.0
		_host._kd_bounces = 2
	_sync_air_visuals()
	return slammed


func _apply_bounce_squash() -> void:
	if _host.actor == null or not is_instance_valid(_host.actor):
		return
	var actor_node: LuckyBattleActor = _host.actor
	var prev_tween: Tween = null
	if actor_node.has_meta("kd_bounce_tween"):
		prev_tween = actor_node.get_meta("kd_bounce_tween") as Tween
	if prev_tween != null and prev_tween.is_valid():
		prev_tween.kill()
	actor_node.pivot_offset = Vector2(actor_node.size.x * 0.5, FOOT_OFFSET)
	actor_node.scale = Vector2(1.18, 0.82)
	var tween: Tween = actor_node.create_tween()
	tween.tween_property(actor_node, "scale", Vector2.ONE, 0.14) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if actor_node.sprite != null and is_instance_valid(actor_node.sprite):
		var base_scale: Vector2 = actor_node.sprite.scale
		actor_node.sprite.scale = Vector2(base_scale.x * 1.12, base_scale.y * 0.88)
		actor_node.sprite.rotation = float(_host.last_hit_dir_x) * 0.07
		tween.parallel().tween_property(actor_node.sprite, "scale", base_scale, 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(actor_node.sprite, "rotation", 0.0, 0.14) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	actor_node.set_meta("kd_bounce_tween", tween)


func _sync_air_visuals() -> void:
	var height: float = maxf(0.0, float(_host.jump_height))
	if _host.actor != null:
		_host.actor.position.y = -FOOT_OFFSET - height
	if _host._shadow != null:
		var air: float = clampf(height / 140.0, 0.0, 1.0)
		_host._shadow.scale = Vector2(1.0 - air * 0.48, 1.0 - air * 0.48)
		_host._shadow.modulate = Color(1.0, 1.0, 1.0, 1.0 - air * 0.72)


func get_up() -> void:
	if not _host.is_knocked_down:
		return
	_host.is_knocked_down = false
	_host.knockdown_timer = 0.0
	_host._kd_vel_x = 0.0
	_host._kd_air_vel = 0.0
	_host._kd_bounces = 2
	_host.jump_height = 0.0
	_sync_air_visuals()
	_host.getup_invulnerable_timer = GETUP_INVULNERABLE_TIME
	if _host.actor != null:
		_host.actor.scale = Vector2.ONE
		_host.actor.play_getup(GETUP_INVULNERABLE_TIME)
	_host.got_up.emit(_host)
