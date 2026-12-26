class_name BattleActorHitDown
extends RefCounted
## 受击与倒地表现：受击条带/红闪、死亡下沉淡出、Boss 强普攻击倒、起身。
#
# 不持有节点：sprite、补间句柄与全部字段都属于宿主 battle_actor.gd，本类只经 _host 读写。
# 宿主不做强类型，经 _host 取到的值都是 Variant，派生局部量一律显式标类型（不能 :=）。

var _host = null


func initialize(host) -> void:
	_host = host


func play_hit(duration: float = 0.42) -> void:
	if _host.sprite == null or _host.sprite.sprite_frames == null:
		return
	var choice: Dictionary = _host._choose_directional_action("mika_hurt")
	var independent: bool = not choice.is_empty()
	var wait_for_animation: bool = false
	if independent:
		_host._play_independent(
			StringName(choice["action"]),
			duration,
			int(choice["art_faces_right"]),
		)
	else:
		wait_for_animation = _host._uses_enemy_action_layout and _host.sprite.sprite_frames.has_animation(&"hurt")
		_host._active_action = &"hurt" if wait_for_animation else &""
		_host._set_base_flip()
		if duration > 0.0 and wait_for_animation:
			_host._set_independent_speed(&"hurt", duration)
		_host.sprite.play("hurt")
	if _host._hit_tween != null and _host._hit_tween.is_valid():
		_host._hit_tween.kill()
	_host._hit_tween = _host.create_tween()
	_host._hit_tween.tween_property(_host, "modulate", Color(1.0, 0.45, 0.5, 1.0), 0.06)
	_host._hit_tween.tween_property(_host, "modulate", Color.WHITE, 0.14)
	_host._hit_tween.tween_callback(func() -> void:
		if not independent and not wait_for_animation and is_instance_valid(_host.sprite) and _host.sprite.animation == "hurt":
			_host.sprite.play("idle")
	)


func play_down() -> void:
	_host._active_action = &""
	_host.modulate = Color(0.55, 0.55, 0.65, 0.8)
	if _host.sprite == null:
		return
	# 受击/攻击补间可能还在跑，不收掉会把死亡淡出改回白色。
	# Godot 4.7 没有 Node.kill_tweens()（4.8 引入），逐个收掉跟踪的补间。
	if _host._attack_tween != null and _host._attack_tween.is_valid():
		_host._attack_tween.kill()
	if _host._hit_tween != null and _host._hit_tween.is_valid():
		_host._hit_tween.kill()
	if _host.sprite.sprite_frames != null and _host.sprite.sprite_frames.has_animation(&"down"):
		_host._set_base_flip()
		_host.sprite.play("down")
	# 部分敌人（如守卫）的源死亡帧没有真正躺下，统一补一段下沉+淡出兜底，
	# 让「被击溃」在任何素材上都读得出来；节点 1.4 秒后才回收，时间足够。
	var death_tween: Tween = _host.create_tween().set_parallel(true)
	death_tween.tween_property(_host.sprite, "position:y", _host.sprite.position.y + 10.0, 0.45)
	death_tween.tween_property(_host, "modulate", Color(0.55, 0.55, 0.65, 0.45), 0.7)
	_host._hit_tween = death_tween


## 主角米卡战败倒地：刺白→亮红受击高光后落回清晰可见躺地色调，绝不半透明淡出或下沉入地。
func play_hero_down() -> void:
	if _host._attack_tween != null and _host._attack_tween.is_valid():
		_host._attack_tween.kill()
	if _host._hit_tween != null and _host._hit_tween.is_valid():
		_host._hit_tween.kill()
	if _host.sprite != null:
		_host.sprite.position.x = _host._base_sprite_x
		_host.sprite.modulate = Color.WHITE
	var resting_tint := Color(0.86, 0.84, 0.90, 1.0)
	_host.modulate = Color(1.85, 1.85, 1.85, 1.0)
	_host._hit_tween = _host.create_tween()
	_host._hit_tween.tween_property(_host, "modulate", Color(1.0, 0.42, 0.50, 1.0), 0.06)
	_host._hit_tween.tween_property(_host, "modulate", resting_tint, 0.16)
	if _host.sprite == null:
		return
	# 锁定姿态：1.05 秒摔倒躺平播完停在末帧躺地姿态，避免 animation_finished 自动切回站立 idle。
	_host._pose_locked = true
	if _host.play_action(&"mika_knockdown", 1.05, 0):
		return
	_host._active_action = &"down"
	if _host.sprite.sprite_frames != null and _host.sprite.sprite_frames.has_animation(&"down"):
		_host._set_base_flip()
		_host.sprite.play("down")


## 多命 Boss 破壳前倒地（如 99A 第一条命耗尽）：保持 100% 不透明与原位高度，防止二阶段继承死尸滤镜。
func play_revive_down() -> void:
	_host._active_action = &""
	if _host._attack_tween != null and _host._attack_tween.is_valid():
		_host._attack_tween.kill()
	if _host._hit_tween != null and _host._hit_tween.is_valid():
		_host._hit_tween.kill()
	if _host.sprite != null:
		_host.sprite.position.x = _host._base_sprite_x
	_host.modulate = Color(1.85, 1.85, 1.85, 1.0)
	_host._hit_tween = _host.create_tween()
	_host._hit_tween.tween_property(_host, "modulate", Color.WHITE, 0.08)
	if _host.sprite == null:
		return
	if _host.sprite.sprite_frames != null and _host.sprite.sprite_frames.has_animation(&"down"):
		_host._set_base_flip()
		_host.sprite.play("down")


## Boss 强普攻击倒。西南倒地条带在朝右时镜像；缺图时回退 down 槽。
func play_knockdown(duration: float = 1.35) -> void:
	if _host._attack_tween != null and _host._attack_tween.is_valid():
		_host._attack_tween.kill()
	if _host._hit_tween != null and _host._hit_tween.is_valid():
		_host._hit_tween.kill()
	if _host.play_action(&"mika_knockdown", duration, 0):
		_host._hit_tween = _host.create_tween()
		_host._hit_tween.tween_property(_host, "modulate", Color(1.8, 1.8, 1.8, 1.0), 0.05)
		_host._hit_tween.tween_property(_host, "modulate", Color(1.0, 0.45, 0.52, 1.0), 0.09)
		_host._hit_tween.tween_property(_host, "modulate", Color.WHITE, 0.14)
		return
	play_down()


## 起身。优先使用当前朝向的独立条带，缺图时回 idle。
func play_getup(duration: float = 0.65) -> void:
	if _host._hit_tween != null and _host._hit_tween.is_valid():
		_host._hit_tween.kill()
	_host._pose_locked = false
	_host.modulate = Color.WHITE
	if _host._play_directional("mika_getup", duration):
		return
	_host._active_action = &""
	_host._desired_locomotion = &"idle"
	_host._refresh_desired_locomotion()
	if _host.sprite != null and _host.sprite.sprite_frames != null:
		_host._play_desired_locomotion()
