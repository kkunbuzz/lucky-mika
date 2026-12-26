class_name BattleAllySkillDirector
extends RefCounted

## 米卡技能导演：投掷火球（1B）与蓄力冲击的冷却/状态整体搬迁。
## host 保持弱类型，避免和 LuckyBattleAlly 形成循环类型依赖。

const THROW_COOLDOWN := 6.0
const THROW_CAST_LOCK := 0.32
const CHARGE_TIME := 1.2
const CHARGE_TIME_UPGRADED := 0.75
const CHARGE_COOLDOWN := 12.0

const TraitsType = preload("res://scripts/battle_traits.gd")

var _host


func _init(host) -> void:
	_host = host


## 投掷火球（1B）：冷却好了才能扔；出手时播 cast 动作。
func throw_ready() -> bool:
	return _host.is_alive and not _host.is_knocked_down and not _host._charge_holding \
		and _host.attack_state == "" and not _host.is_dashing() and _host._throw_cooldown <= 0.0


func begin_throw() -> bool:
	_host._cancel_follow()
	if _host.attack_state != "" and _host.can_recovery_cancel("throw") \
			and _host.is_alive and not _host.is_knocked_down and not _host._charge_holding \
			and not _host.is_dashing() and _host._throw_cooldown <= 0.0:
		_host._cancel_attack()
	if not throw_ready():
		return false
	_host._throw_cooldown = throw_cooldown_total()
	_host._throw_cast_lock = THROW_CAST_LOCK
	if _host.actor != null:
		if not _host.actor.play_fireball(THROW_CAST_LOCK):
			_host.actor.play_cast()
	return true


func throw_cooldown_left() -> float:
	return _host._throw_cooldown


func throw_cooldown_total() -> float:
	var cd_scale: float = float(_host.get("fireball_cooldown_scale")) if _host.get("fireball_cooldown_scale") != null else 1.0
	return THROW_COOLDOWN * clampf(cd_scale, 0.45, 1.0)


## 蓄力冲击：按住蓄满后自动释放；松手取消，不进入冷却。
func charge_ready() -> bool:
	return _host.has_charge_shot and _host.is_alive and not _host.is_knocked_down and _host.hitstun <= 0.0 \
		and not _host._charge_holding and _host._charge_cooldown <= 0.0 \
		and _host.attack_state == "" and not _host.is_dashing() and _host.jump_height <= 0.0


func _charge_time() -> float:
	var base_time: float = CHARGE_TIME
	if bool(_host.has_charge_shot_upgrade):
		var cs_vals: Dictionary = TraitsType.charge_shot_values(_host.star_of("charge_shot"))
		base_time = float(cs_vals["charge_time"])
	var speed_scale: float = float(_host.get("charge_speed_scale")) if _host.get("charge_speed_scale") != null else 1.0
	return maxf(0.35, base_time / maxf(1.0, speed_scale))


func begin_charge() -> bool:
	if not charge_ready() or _host._throw_cast_lock > 0.0:
		return false
	_host._charge_holding = true
	_host._charge_elapsed = 0.0
	if _host.actor != null:
		_host.actor.play_cast(_charge_time())
	return true


func set_charge_input_held(held: bool) -> void:
	_host._charge_input_held = held
	_host._charge_fired_latch = false


func release_charge() -> void:
	_host._charge_input_held = false
	_host._charge_fired_latch = false
	if _host._charge_holding:
		cancel_charge()


func charge_progress() -> float:
	var elapsed: float = _host._charge_elapsed
	return clampf(elapsed / _charge_time(), 0.0, 1.0)


func is_charging() -> bool:
	return _host._charge_holding


func charge_cooldown_left() -> float:
	return _host._charge_cooldown


func charge_cooldown_total() -> float:
	if _host._charge_cooldown > 0.0:
		return _host._charge_cooldown_total
	var scale: float = 0.80 if _host.hero_key == "mika" and _host._has_active_summon("dog") else 1.0
	return CHARGE_COOLDOWN * scale


func tick_charge(delta: float) -> void:
	if not _host._charge_holding:
		# 翻滚/出招/硬直期间按住蓄力键不吞键：状态一恢复就自动起蓄（已自动释放过需松手重按）。
		if bool(_host._charge_input_held) and not bool(_host._charge_fired_latch) \
				and charge_ready() and float(_host._throw_cast_lock) <= 0.0:
			var battle = _host.battle if _host.battle != null and is_instance_valid(_host.battle) else null
			if battle != null and battle.has_method("begin_charge_shot"):
				battle.begin_charge_shot()
			else:
				begin_charge()
		return
	var target_time: float = _charge_time()
	var elapsed: float = _host._charge_elapsed
	elapsed = minf(target_time, elapsed + delta)
	_host._charge_elapsed = elapsed
	if elapsed >= target_time:
		_fire_charge()


func _fire_charge() -> void:
	if not _host._charge_holding:
		return
	_host._charge_holding = false
	_host._charge_elapsed = 0.0
	_host._charge_fired_latch = true
	_host._charge_cooldown_total = charge_cooldown_total()
	_host._charge_cooldown = _host._charge_cooldown_total
	_host.charge_fired.emit(_host)


func cancel_charge() -> void:
	if not _host._charge_holding:
		return
	_host._charge_holding = false
	_host._charge_elapsed = 0.0
	if _host.actor != null:
		_host.actor.cancel_cast()
