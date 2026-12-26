class_name BattleActorPlayback
extends RefCounted
## 动画播放调度：方向条带选择、翻转、一次性独立动作、走位状态（idle/walk）与挥击/施法补间。
#
# 不持有节点：sprite、补间句柄与全部字段都属于宿主 battle_actor.gd，本类只经 _host 读写。
# 宿主不做强类型，经 _host 取到的值都是 Variant，派生局部量一律显式标类型（不能 :=）。

var _host = null


func initialize(host) -> void:
	_host = host


## 动作条带方向成对命名：SE/SW 为斜向，E/W 为横踢/回身。
func direction_suffixes(pose_direction: String) -> Array[String]:
	var pose: String = pose_direction.to_upper()
	if pose == "E" or pose == "W":
		return ["e", "w"]
	return ["se", "sw"]


func action_art_faces_right(action_name: String) -> int:
	if action_name.ends_with("_se") or action_name.ends_with("_e"):
		return 1
	if action_name.ends_with("_sw") or action_name.ends_with("_w"):
		return 0
	if _host.ACTION_ART_FACES_RIGHT.has(action_name):
		return 1 if bool(_host.ACTION_ART_FACES_RIGHT[action_name]) else 0
	return -1


func apply_action_flip(action_name: String, art_faces_right: int = -1) -> void:
	var orientation: int = art_faces_right
	if orientation < 0:
		orientation = action_art_faces_right(action_name)
	if orientation < 0 and _host._uses_enemy_action_layout:
		orientation = 1 if _host._base_art_faces_right else 0
	if orientation >= 0:
		_host.sprite.flip_h = _host.facing_right != (orientation == 1)
	else:
		_host.sprite.flip_h = not _host.facing_right


func set_base_flip() -> void:
	if _host.sprite != null:
		_host.sprite.flip_h = _host.facing_right != _host._base_art_faces_right


## 优先精确方向；缺一侧时镜像另一侧；最后才回退不带方向后缀的旧条带。
func choose_directional_action(base: String, pose_direction: String = "") -> Dictionary:
	var suffixes: Array[String] = direction_suffixes(pose_direction)
	var preferred_suffix: String = suffixes[0] if _host.facing_right else suffixes[1]
	var opposite_suffix: String = suffixes[1] if _host.facing_right else suffixes[0]
	var preferred: StringName = StringName("%s_%s" % [base, preferred_suffix])
	if _host.has_independent_action(preferred):
		return {"action": preferred, "art_faces_right": 1 if _host.facing_right else 0}
	var opposite: StringName = StringName("%s_%s" % [base, opposite_suffix])
	if _host.has_independent_action(opposite):
		return {"action": opposite, "art_faces_right": 0 if _host.facing_right else 1}
	var generic: StringName = StringName(base)
	if _host.has_independent_action(generic):
		return {
			"action": generic,
			"art_faces_right": action_art_faces_right(base),
		}
	return {}


func set_independent_speed(action: StringName, duration: float = 0.0) -> void:
	if duration <= 0.0 or _host.sprite.sprite_frames == null:
		return
	var count: int = _host.sprite.sprite_frames.get_frame_count(action)
	if count > 0:
		_host.sprite.sprite_frames.set_animation_speed(action, float(count) / duration)


func play_independent(action: StringName, duration: float = 0.0, art_faces_right: int = -1) -> void:
	_host._active_action = action
	set_independent_speed(action, duration)
	apply_action_flip(String(action), art_faces_right)
	_host.sprite.play(action)


func play_attack(move_id: String = "", pose_direction: String = "", duration: float = 0.0) -> void:
	if _host.sprite == null or _host.sprite.sprite_frames == null:
		return
	if _host._attack_tween != null and _host._attack_tween.is_valid():
		_host._attack_tween.kill()
	var visual_id: String = String(_host.MOVE_VISUAL_ALIASES.get(move_id, move_id))
	var choice: Dictionary = choose_directional_action(visual_id, pose_direction)
	var independent: bool = not choice.is_empty()
	var wait_for_animation: bool = false
	if independent:
		play_independent(
			StringName(choice["action"]),
			duration,
			int(choice["art_faces_right"]),
		)
	else:
		wait_for_animation = _host._uses_enemy_action_layout and _host.sprite.sprite_frames.has_animation(&"attack")
		_host._active_action = &"attack" if wait_for_animation else &""
		set_base_flip()
		if duration > 0.0 and _host.sprite.sprite_frames.has_animation(&"attack"):
			var attack_count: int = _host.sprite.sprite_frames.get_frame_count(&"attack")
			_host.sprite.sprite_frames.set_animation_speed(&"attack", float(attack_count) / duration)
		_host.sprite.play("attack")
	_host._attack_tween = _host.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var direction: float = 1.0 if _host.facing_right else -1.0
	_host._attack_tween.tween_property(_host.sprite, "position:x", _host._base_sprite_x + direction * 22.0, 0.12)
	_host._attack_tween.tween_property(_host.sprite, "position:x", _host._base_sprite_x, 0.14)
	_host._attack_tween.tween_callback(func() -> void:
		# 独立条带由 animation_finished 自己收尾；这里的挥击位移回调不能抢跑切 idle。
		if not independent and not wait_for_animation and is_instance_valid(_host.sprite) and _host.sprite.animation == "attack":
			_host.sprite.play("idle")
	)


## 敌人第二普攻：条带按当前贴图键解析（boss99 切形态后 _sheet_key 为 boss99_p1/p2）。
## 没有专属条带时返回 false，由调用方回退主 attack。
func play_attack_2(duration: float = 0.0) -> bool:
	return play_enemy_strip_action("attack_2", duration)


## 强攻击重击视觉；命中与击倒机制在 battle_enemy 里，与表现层无关。
func play_heavy(duration: float = 0.0) -> bool:
	return play_enemy_strip_action("heavy", duration)


## 强攻击击退视觉，与 heavy 由调用方交替选用。
func play_push(duration: float = 0.0) -> bool:
	return play_enemy_strip_action("push", duration)


## 敌人专属独立条带的公共播放路径：22px 挥击垫步与 play_attack 一致，
## 动作结束由 animation_finished 自动回 idle/walk，这里不抢跑切回。
func play_enemy_strip_action(suffix: String, duration: float) -> bool:
	if _host.sprite == null or _host.sprite.sprite_frames == null:
		return false
	var action: StringName = StringName("%s_%s" % [_host._sheet_key, suffix])
	if not _host.has_independent_action(action) and _host._requested_sheet_key != _host._sheet_key:
		# 占位回退时 _sheet_key 会变成 "boss"，但条带是按请求键（boss99_p1 等）注入的。
		action = StringName("%s_%s" % [_host._requested_sheet_key, suffix])
	if not _host.has_independent_action(action):
		return false
	if _host._attack_tween != null and _host._attack_tween.is_valid():
		_host._attack_tween.kill()
	# v3 三台源图朝左、其余朝右；显式传朝向，不能走 -1 的「默认朝右」分支。
	play_independent(action, duration, 1 if _host._base_art_faces_right else 0)
	_host._attack_tween = _host.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var direction: float = 1.0 if _host.facing_right else -1.0
	_host._attack_tween.tween_property(_host.sprite, "position:x", _host._base_sprite_x + direction * 22.0, 0.12)
	_host._attack_tween.tween_property(_host.sprite, "position:x", _host._base_sprite_x, 0.14)
	return true


## 跳跃 / 翻滚的独立条带入口。没有图就返回 false，调用方保持原有逻辑。
func play_jump() -> bool:
	return play_directional("mika_jump", 0.45)


func play_roll() -> bool:
	return play_directional("mika_roll", 0.18)


func play_directional(base: String, duration: float = 0.0, pose_direction: String = "") -> bool:
	var choice: Dictionary = choose_directional_action(base, pose_direction)
	if choice.is_empty():
		return false
	play_independent(
		StringName(choice["action"]),
		duration,
		int(choice["art_faces_right"]),
	)
	return true


## 被挑空时优先播放角色自己的击飞条带；没有图的角色返回 false。
func play_knockback() -> bool:
	return play_action(StringName(_host.unit_key + "_knockback"))


## 播放一次性独立动作；只有该动作真的存在时才占用精灵。
func play_action(action: StringName, duration: float = 0.0, art_faces_right: int = -1) -> bool:
	if not _host.has_independent_action(action):
		return false
	play_independent(action, duration, art_faces_right)
	return true


func on_animation_finished() -> void:
	if _host.sprite == null or _host._active_action == &"":
		return
	if _host.sprite.animation != _host._active_action:
		# 旧动作被新动作替换后，迟到的 finished 不能把新动作切走。
		return
	if _host.is_pose_locked():
		# 姿态锁（浮空）：停在最后一帧，不回走位 —— 空中走路是穿帮。
		return
	_host._active_action = &""
	refresh_desired_locomotion()
	play_desired_locomotion()


func refresh_desired_locomotion() -> void:
	var choice: Dictionary = choose_directional_action("mika_" + String(_host._desired_locomotion))
	if not choice.is_empty():
		_host._desired_animation = StringName(choice["action"])
	else:
		_host._desired_animation = _host._desired_locomotion


func play_desired_locomotion() -> void:
	if _host.sprite == null or _host.sprite.sprite_frames == null:
		return
	var action: StringName = _host._desired_animation
	if _host.has_independent_action(action):
		apply_action_flip(String(action))
		_host.sprite.play(action)
		return
	set_base_flip()
	if _host.sprite.sprite_frames.has_animation(action):
		_host.sprite.play(action)
	elif _host.sprite.sprite_frames.has_animation(&"idle"):
		_host.sprite.play("idle")


## K 火球：使用 2026-12-09 的独立 SE/SW 条带；缺图时由调用方回退 play_cast。
func play_fireball(duration: float = 0.32) -> bool:
	return play_directional("mika_fireball", duration)


## cast 槽同时供投掷和蓄力使用。duration > 0 时把 9 帧铺满整段施法时间。
func play_cast(duration: float = 0.0) -> void:
	if _host.sprite == null or _host.sprite.sprite_frames == null:
		return
	if not _host.sprite.sprite_frames.has_animation(&"cast"):
		return
	if _host._attack_tween != null and _host._attack_tween.is_valid():
		_host._attack_tween.kill()
	_host._active_action = &"cast"
	if duration > 0.0:
		set_independent_speed(&"cast", duration)
	elif not _host._uses_enemy_action_layout:
		# 蓄力会临时改 cast 帧速；之后的投掷必须恢复基础 12fps。
		_host.sprite.sprite_frames.set_animation_speed(&"cast", float(_host.MIKA_BASE_LAYOUT["cast"]["speed"]))
	set_base_flip()
	_host.sprite.play("cast")
	_host._attack_tween = _host.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var direction: float = 1.0 if _host.facing_right else -1.0
	_host._attack_tween.tween_property(_host.sprite, "position:x", _host._base_sprite_x + direction * 12.0, 0.14)
	_host._attack_tween.tween_property(_host.sprite, "position:x", _host._base_sprite_x, 0.18)
	if duration > 0.0:
		_host._attack_tween.tween_interval(maxf(0.0, duration - 0.32))
	if not _host._uses_enemy_action_layout:
		_host._attack_tween.tween_callback(func() -> void:
			if is_instance_valid(_host.sprite) and _host.sprite.animation == "cast":
				_host._active_action = &""
				play_desired_locomotion()
		)


## 提前松开蓄力时立刻退出 cast，不留下半截抬手动作。
func cancel_cast() -> void:
	if _host._attack_tween != null and _host._attack_tween.is_valid():
		_host._attack_tween.kill()
	if _host._active_action == &"cast":
		_host._active_action = &""
		if is_instance_valid(_host.sprite):
			_host.sprite.position.x = _host._base_sprite_x
		play_desired_locomotion()


## 实时战斗用：走位动画（帧表里的 walk 6 帧）。
func play_walk() -> void:
	_host._desired_locomotion = &"walk"
	refresh_desired_locomotion()
	if _host.sprite == null or _host.sprite.sprite_frames == null or _host._active_action != &"":
		return
	if _host.sprite.animation == _host._desired_animation and _host.sprite.is_playing():
		return
	play_desired_locomotion()


## 实时战斗用：站定待机。
func play_idle() -> void:
	_host._desired_locomotion = &"idle"
	refresh_desired_locomotion()
	if _host.sprite == null or _host.sprite.sprite_frames == null or _host._active_action != &"":
		return
	if _host.sprite.animation == _host._desired_animation and _host.sprite.is_playing():
		return
	play_desired_locomotion()


## 朝向：敌人固定朝左，主角按移动方向翻转。
func set_facing_right(right: bool) -> void:
	_host.facing_right = right
	if _host.sprite == null:
		return
	refresh_desired_locomotion()
	if _host._active_action != &"":
		return
	if _host.sprite.sprite_frames != null:
		play_desired_locomotion()
	else:
		_host.sprite.flip_h = not right
