class_name BattleAllyMobilityDirector
extends RefCounted

## 米卡机动导演：跳跃、翻滚（冲刺）与手/脚姿态切换整体搬迁。
## host 保持弱类型，避免和 LuckyBattleAlly 形成循环类型依赖。

const AllyMoveDirector = preload("res://scripts/battle_ally_move_director.gd")

const COMBO_VARIANT_A := AllyMoveDirector.COMBO_VARIANT_A
const COMBO_VARIANT_B := AllyMoveDirector.COMBO_VARIANT_B
const FOOT_OFFSET := 196.0
const GRAVITY := 1500.0
const JUMP_SPEED := 620.0
const DASH_SPEED := 900.0
const DASH_TIME := 0.18
const DEPTH_SPEED := 0.6

const TraitsType = preload("res://scripts/battle_traits.gd")

var _host


func _init(host) -> void:
	_host = host


## 跳跃：离地高度由代码算，美术帧只负责姿态（docs/022 §1）。
## 收招取消窗口内允许提前起跳，不吞键。
func jump() -> bool:
	_host._cancel_follow()
	if not _host.is_alive or _host.is_knocked_down or _host._charge_holding \
			or _host.is_dashing() or _host.jump_height > 0.0 or _host._jump_velocity > 0.0:
		return false
	if _host.attack_state != "":
		if not _host.can_recovery_cancel("jump"):
			return false
		_host._cancel_attack()
	_host._jump_velocity = JUMP_SPEED
	if _host.actor != null:
		_host.actor.play_jump()
	return true


func tick_jump(delta: float) -> void:
	if _host._jump_velocity == 0.0 and _host.jump_height <= 0.0:
		return
	_host._jump_velocity -= GRAVITY * delta
	_host.jump_height += _host._jump_velocity * delta
	if _host.jump_height <= 0.0:
		_host.jump_height = 0.0
		_host._jump_velocity = 0.0
		# 只在真正落地那一帧发一次：上面那句 early-return 保证了不在空中就不会进来。
		_host.landed.emit(_host)
		if bool(_host._air_dive_active):
			_host._air_dive_active = false
			_host.air_dive_landed.emit(_host)
	if _host.actor != null:
		# 脚底离地：只改精灵的 y，深浅（lane）不动。
		_host.actor.position.y = -FOOT_OFFSET - _host.jump_height
	if _host._shadow != null:
		# 影子留在地面：跳得越高越小越淡（F2）。
		var air: float = clampf(_host.jump_height / 140.0, 0.0, 1.0)
		_host._shadow.scale = Vector2(1.0 - air * 0.48, 1.0 - air * 0.48)
		_host._shadow.modulate = Color(1.0, 1.0, 1.0, 1.0 - air * 0.72)


## 翻滚：位移 + 无敌帧。方向跟着当前输入；无输入时按当前朝向滚（东/西）。
func dash(direction: Vector2 = Vector2.RIGHT) -> bool:
	if not _host.is_alive or _host.is_knocked_down or _host._dash_cooldown > 0.0 or _host._dash_time > 0.0:
		return false
	_host._dash_time = DASH_TIME
	_host._dash_cooldown = dash_cooldown_total()
	_host._roll_attack_buffered = false
	var dir: Vector2 = direction
	# 无方向输入时按当前朝向翻滚：朝右滚东、朝左滚西，不再写死向右。
	if dir.length() < 0.01:
		dir = Vector2.RIGHT if _host._facing_right else Vector2.LEFT
	_host._dash_dir = dir.normalized()
	_host.is_invulnerable = true
	if _host.has_dash_shield:
		var ds_vals: Dictionary = TraitsType.dash_shield_values(_host.star_of("dash_shield"))
		_host.grant_shield(int(ds_vals["amount"]), int(ds_vals["cap"]), 0.0, "dash_shield")
	# 翻滚取消硬直（T2）：动作游戏的基本尊重。
	_host.hitstun = 0.0
	_host._cancel_charge()
	_host._cancel_follow()
	_host._launch_air_followup_timer = 0.0
	# 冲刺也取消整条普攻链，当前招式的判定/位移都立刻作废。
	_host._cancel_attack()
	if _host.actor != null:
		_host.actor.play_roll()
	_host.dashed.emit(_host)
	return true


func tick_dash(delta: float) -> void:
	if _host._dash_time <= 0.0:
		if _host._roll_attack_buffered:
			_host._roll_attack_buffered = false
			# 落地瞬间姿态已切换，缓冲攻击直接走新姿态的第一段。
			_host._start_attack_segment(1, false, _host.combat_stance)
		if _host.actor != null and _host.actor.modulate.a < 1.0:
			_host.actor.modulate = Color.WHITE
		return
	_host._dash_time -= delta
	_host.position.x = clampf(_host.position.x + _host._dash_dir.x * DASH_SPEED * delta, _host.min_x, _host.max_x)
	_host.position.y = clampf(_host.position.y + _host._dash_dir.y * DASH_SPEED * delta * DEPTH_SPEED, _host.min_y, _host.max_y)
	if _host.actor != null:
		_host.actor.modulate = Color(0.65, 0.95, 1.0, 0.65)
	if _host._dash_time <= 0.0:
		# M2：翻滚改为纯闪避与位移，不再强行篡改玩家拳/脚姿态；切姿由主动键 Q / LT 掌控。
		_host.is_invulnerable = false
		_host._just_finished_dash = true
		if _host.actor != null:
			_host.actor.modulate = Color.WHITE


func is_dashing() -> bool:
	return _host._dash_time > 0.0


## 主动拳/脚切姿（Q / 手柄 LT）：瞬切手（拳·浮空）↔ 脚（踢·破防）并赋予 1.5s 换姿势能。
func stance_switch_input() -> bool:
	if not _host.is_alive or _host.is_knocked_down or _host.hitstun > 0.0 \
			or _host._charge_holding or float(_host._stance_cooldown) > 0.0:
		return false
	if _host.attack_state != "":
		if _host.attack_state != "recovery":
			return false
		_host._cancel_attack()
	_host._stance_cooldown = 0.16
	_host.stance_surge_timer = 1.5
	toggle_stance()
	return true


## 切换手/脚姿态，并通知 HUD 与训练场刷新。
func toggle_stance() -> void:
	_host.combat_stance = COMBO_VARIANT_B if _host.combat_stance == COMBO_VARIANT_A else COMBO_VARIANT_A
	_host.stance_changed.emit(_host, _host.combat_stance)


## 训练场重置用：回到上场默认的手姿态（实战由 setup() 重置）。
func reset_stance() -> void:
	_host.combat_stance = COMBO_VARIANT_A


## 翻滚冷却读数：战斗 HUD 要用（docs/025 §3.3）。
func dash_cooldown_left() -> float:
	return _host._dash_cooldown


func dash_cooldown_total() -> float:
	var scale: float = 1.0
	if _host.hero_key == "mika" and _host._has_active_summon("dog"):
		scale = 0.80
	return _host._dash_cooldown_base * scale
