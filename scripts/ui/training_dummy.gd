class_name LuckyTrainingDummy
extends Node2D
## 家中的练习木桩：无限血、无 AI、保留挑空/击退/硬直，给连招和浮空追击用。

signal hit_received(amount: int, options: Dictionary)

const SettingsType = preload("res://scripts/ui/game_settings.gd")

const MAX_HP := 1_000_000
const AIR_GRAVITY := 1500.0
const HITSTUN_NORMAL := 0.18
const KNOCKBACK_DECAY := 0.16
const KNOCKBACK_MAX := 420.0
const BODY_WIDTH := 96.0
const BODY_HEIGHT := 210.0
const ART_PATH := "res://assets/art/home/home_prop_training_dummy.png"
const ART_SIZE := Vector2(180.0, 286.0)

var hp := MAX_HP
var max_hp := MAX_HP
var is_alive := true
var air_height := 0.0
var hitstun := 0.0
var knockback_vel := 0.0

var _air_velocity := 0.0
var _flash := 0.0
var _home_position := Vector2.ZERO
var _min_x := 0.0
var _max_x := 1000.0
var _art: Sprite2D = null
var _art_base_position := Vector2.ZERO


func _ready() -> void:
	_build_art()


## 使用客厅已验收的正式木桩贴图；缺图时继续走程序化占位。
func _build_art() -> void:
	if not ResourceLoader.exists(ART_PATH):
		return
	var texture := load(ART_PATH) as Texture2D
	if texture == null:
		return
	var texture_size := Vector2(float(texture.get_width()), float(texture.get_height()))
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var fit := minf(ART_SIZE.x / texture_size.x, ART_SIZE.y / texture_size.y)
	var display_size := texture_size * fit
	_art = Sprite2D.new()
	_art.name = "Art"
	_art.centered = false
	_art.texture = texture
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_art.scale = Vector2.ONE * fit
	_art_base_position = Vector2(-display_size.x * 0.5, -display_size.y)
	_art.position = _art_base_position
	add_child(_art)
	_refresh_art_tint()


func has_art() -> bool:
	return _art != null


func setup_at(foot_position: Vector2, left_x: float, right_x: float) -> void:
	_home_position = foot_position
	_min_x = left_x
	_max_x = right_x
	reset()


func reset() -> void:
	hp = max_hp
	is_alive = true
	air_height = 0.0
	hitstun = 0.0
	knockback_vel = 0.0
	_air_velocity = 0.0
	_flash = 0.0
	if has_meta("squash_tween"):
		var prev := get_meta("squash_tween") as Tween
		if prev != null and prev.is_valid():
			prev.kill()
	scale = Vector2.ONE
	rotation = 0.0
	position = _home_position
	_refresh_art_tint()
	queue_redraw()


func set_horizontal_bounds(left_x: float, right_x: float) -> void:
	_min_x = left_x
	_max_x = right_x


func get_display_name() -> String:
	return "练习木桩"


func body_rect(_lift: float = 0.0) -> Rect2:
	return Rect2(
		position.x - BODY_WIDTH * 0.5,
		position.y - BODY_HEIGHT - air_height,
		BODY_WIDTH,
		BODY_HEIGHT
	)


func is_airborne() -> bool:
	return air_height > 0.0


func is_aerial_attack_target() -> bool:
	return is_airborne()


func take_damage(amount: int, source = null, hit_options: Dictionary = {}) -> void:
	if not is_alive:
		return
	var dealt := maxi(1, amount)
	hp = maxi(1, hp - dealt)
	hitstun = maxf(hitstun, float(hit_options.get("hitstun", HITSTUN_NORMAL)))
	var force := float(hit_options.get("knockback", 0.0))
	if force > 0.0:
		var direction := 1.0
		if source != null and is_instance_valid(source) and source is Node2D:
			direction = 1.0 if position.x >= (source as Node2D).position.x else -1.0
		knockback_vel = clampf(knockback_vel + direction * force,
			-KNOCKBACK_MAX, KNOCKBACK_MAX)
	var launch := float(hit_options.get("launch", 0.0))
	if launch > 0.0:
		_air_velocity = maxf(_air_velocity, launch)
	var slam := float(hit_options.get("slam", 0.0))
	if slam > 0.0 and air_height > 0.0:
		_air_velocity = -slam
	_flash = 0.085
	_refresh_art_tint()
	hit_received.emit(dealt, hit_options)
	queue_redraw()


## 受击弹性挤压 + 重击后仰顿挫：与正式战斗敌人一致。
func squash(tier: int = 1) -> void:
	if not is_inside_tree():
		return
	if has_meta("squash_tween"):
		var previous := get_meta("squash_tween") as Tween
		if previous != null and previous.is_valid():
			previous.kill()
	scale = Vector2(1.24, 0.79) if tier >= 2 else Vector2(1.15, 0.87)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2.ONE, 0.16 if tier >= 2 else 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if tier >= 2:
		rotation = 0.08 if tier >= 3 else 0.055
		tween.parallel().tween_property(self, "rotation", 0.0, 0.15) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	set_meta("squash_tween", tween)


func tick(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		_refresh_art_tint()
		queue_redraw()
	_tick_air(delta)
	if air_height > 0.0:
		return
	if hitstun > 0.0:
		hitstun = maxf(0.0, hitstun - delta)
		if knockback_vel != 0.0:
			knockback_vel *= exp(-delta / KNOCKBACK_DECAY)
			position.x = clampf(position.x + knockback_vel * delta, _min_x, _max_x)
			if absf(knockback_vel) < 6.0:
				knockback_vel = 0.0
			queue_redraw()
		if hitstun <= 0.0:
			knockback_vel = 0.0
			queue_redraw()


func _tick_air(delta: float) -> void:
	if air_height <= 0.0 and _air_velocity <= 0.0:
		return
	_air_velocity -= AIR_GRAVITY * delta
	air_height = maxf(0.0, air_height + _air_velocity * delta)
	if air_height <= 0.0:
		air_height = 0.0
		_air_velocity = 0.0
	_refresh_art_tint()
	queue_redraw()


func _draw() -> void:
	# 影子永远留在地面；木桩本体随浮空高度抬起。
	var shadow := _ellipse_points(Vector2(50.0, 15.0), 24)
	draw_colored_polygon(shadow, Color(0.02, 0.04, 0.05, 0.35))
	if _art != null:
		return
	var body_color := Color("#b47a52")
	var head_color := Color("#d49a68")
	var band_color := Color("#7c4938")
	if _flash > 0.0:
		body_color = body_color.lightened(0.28)
		head_color = head_color.lightened(0.24)
		band_color = band_color.lightened(0.18)
	var lift := -air_height
	# 底座、立柱、横梁和圆头。
	draw_rect(Rect2(-56.0, lift - 18.0, 112.0, 18.0), Color("#3d302b"))
	draw_rect(Rect2(-12.0, lift - 128.0, 24.0, 112.0), body_color)
	draw_circle(Vector2(0.0, lift - 150.0), 58.0, body_color)
	draw_circle(Vector2(0.0, lift - 150.0), 40.0, head_color)
	draw_rect(Rect2(-48.0, lift - 154.0, 96.0, 8.0), band_color)
	draw_rect(Rect2(-44.0, lift - 108.0, 88.0, 7.0), band_color)
	draw_circle(Vector2(0.0, lift - 150.0), 16.0, Color("#f0d39d"))
	draw_circle(Vector2(0.0, lift - 150.0), 7.0, Color("#8f5a44"))


func _refresh_art_tint() -> void:
	if _art == null:
		return
	_art.position = _art_base_position + Vector2(0.0, -air_height)
	if _flash > 0.0:
		_art.modulate = Color(1.42, 1.16, 1.16) if SettingsType.reduce_flash() else Color(2.15, 2.15, 2.15)
	else:
		_art.modulate = Color.WHITE


func _ellipse_points(radius: Vector2, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		points.append(Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	return points
