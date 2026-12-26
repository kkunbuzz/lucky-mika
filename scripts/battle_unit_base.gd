class_name LuckyBattleUnit
extends Node2D
## 战场单位的公共部分：血量、硬直计时、待机/走位动画状态、死亡收尾。
#
# 迁移自 battle_ally / battle_enemy 里逐字重复的那几段，行为保持不变。
# 差异留给子类钩子：
#   · _anim_locked() —— 出招期间不许切 idle（米卡用）；
#   · _before_death() —— 归还攻击名额 / 收拾空中姿态（敌人用）；
#   · body_rect(lift) —— 各自的离地高度（jump_height / air_height）。

signal died(unit)
signal shield_changed(current: int)

var hp := 1
var max_hp := 1
var is_alive := true
var hitstun := 0.0
## 护盾按来源分层：翻滚盾、猫盾、击杀盾共用这一套吸收与过期逻辑。
var shield := 0
var actor: LuckyBattleActor = null
## 战场引用（生成时指派）。不写类型：battle_<->realtime_battle 会循环依赖。
var battle = null
## 死亡后是否延迟 1.4 秒自动销毁节点；主米卡关闭它以保留实体躺地与结算数据。
var auto_free_on_death: bool = true

var _anim_state := ""
var _shield_layers := {}


## 以脚底为原点的竖直判定盒；lift 是离地高度。
func body_rect(lift: float = 0.0) -> Rect2:
	return Rect2(position.x - 32.0, position.y - 132.0 - lift, 64.0, 132.0)


func apply_heal(amount: int) -> void:
	if not is_alive or amount <= 0:
		return
	hp = mini(max_hp, hp + amount)
	if actor != null:
		actor.set_hp(hp, max_hp)


## 获得或刷新一层护盾。duration <= 0 表示持续到被打碎；同来源不会重复叠满。
func grant_shield(amount: int, cap: int, duration: float = 0.0, source_id: String = "default") -> int:
	if amount <= 0 or cap <= 0:
		return shield
	var layer: Dictionary = _shield_layers.get(source_id, {})
	var current := int(layer.get("amount", 0))
	var next_amount := mini(cap, current + amount)
	if duration > 0.0:
		# 周期盾只刷新，不随每次触发继续往上叠。
		next_amount = mini(cap, amount)
	layer["amount"] = next_amount
	layer["time_left"] = duration
	_shield_layers[source_id] = layer
	_sync_shield()
	return shield


## 返回打穿护盾后真正落到生命值上的伤害。
func absorb_shield_damage(amount: int) -> int:
	var remaining := maxi(0, amount)
	while remaining > 0 and not _shield_layers.is_empty():
		var source_id := _first_shield_source()
		if source_id == "":
			break
		var layer: Dictionary = _shield_layers[source_id]
		var layer_amount := int(layer.get("amount", 0))
		var absorbed := mini(remaining, layer_amount)
		remaining -= absorbed
		layer_amount -= absorbed
		if layer_amount <= 0:
			_shield_layers.erase(source_id)
		else:
			layer["amount"] = layer_amount
			_shield_layers[source_id] = layer
	_sync_shield()
	return remaining


func shield_total() -> int:
	return shield


func _tick_shield(delta: float) -> void:
	if _shield_layers.is_empty():
		return
	var expired: Array[String] = []
	for source_id in _shield_layers.keys():
		var layer: Dictionary = _shield_layers[source_id]
		var time_left := float(layer.get("time_left", 0.0))
		if time_left <= 0.0:
			continue
		time_left -= delta
		if time_left <= 0.0:
			expired.append(String(source_id))
		else:
			layer["time_left"] = time_left
			_shield_layers[source_id] = layer
	for source_id in expired:
		_shield_layers.erase(source_id)
	if not expired.is_empty():
		_sync_shield()


## 优先消耗会过期的盾，常驻盾留到后面，避免周期盾白白过期。
func _first_shield_source() -> String:
	var timed_source := ""
	var timed_left := INF
	var persistent_source := ""
	for source_id in _shield_layers.keys():
		var layer: Dictionary = _shield_layers[source_id]
		var time_left := float(layer.get("time_left", 0.0))
		if time_left > 0.0 and time_left < timed_left:
			timed_left = time_left
			timed_source = String(source_id)
		elif persistent_source == "":
			persistent_source = String(source_id)
	return timed_source if timed_source != "" else persistent_source


func _sync_shield() -> void:
	var total := 0
	for layer in _shield_layers.values():
		total += int(layer.get("amount", 0))
	if total == shield:
		return
	shield = total
	shield_changed.emit(shield)


## 受击硬直计时。翻滚在 ally.dash() 里直接清零；敌人另有击退衰减。
func _tick_hitstun(delta: float) -> void:
	if hitstun > 0.0:
		hitstun = maxf(0.0, hitstun - delta)


## 只区分走/待机两态；受击和倒地由 actor 自己收尾。
## 同时兜底校验 actor 的实际期望走位与播放状态，防止外部直调 play_idle() 或动作收尾导致 _anim_state 脱节滑步。
func _set_anim(state: String) -> void:
	if _anim_locked():
		return
	var target_loco: StringName = &"walk" if state == "walk" else &"idle"
	var desynced := false
	if actor != null and actor.sprite != null and actor.sprite.sprite_frames != null:
		if actor._desired_locomotion != target_loco:
			desynced = true
		elif actor._active_action == &"" and not actor.is_pose_locked():
			if actor.sprite.animation != actor._desired_animation or not actor.sprite.is_playing():
				desynced = true
	if state == _anim_state and not desynced:
		return
	_anim_state = state
	if actor == null:
		return
	if state == "walk":
		actor.play_walk()
	else:
		actor.play_idle()


## 子类可以锁住自动待机切换（米卡出招期间用）。
func _anim_locked() -> bool:
	return false


func _die() -> void:
	if not is_alive:
		return
	is_alive = false
	_before_death()
	if actor != null:
		_play_death_down()
	died.emit(self)
	if auto_free_on_death and get_tree() != null:
		var timer := get_tree().create_timer(1.4, false)
		timer.timeout.connect(queue_free)


## 子类可重写的死亡倒地动画钩子；默认走通用下沉淡出。
func _play_death_down() -> void:
	if actor != null:
		actor.play_down()


## 子类死亡前的额外收尾。
func _before_death() -> void:
	pass
