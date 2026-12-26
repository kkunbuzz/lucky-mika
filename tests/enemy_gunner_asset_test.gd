extends SceneTree
## 78号医院炮兵的贴图契约测试。

const ActorType = preload("res://scripts/battle_actor.gd")
const EnemyType = preload("res://scripts/battle_enemy.gd")
const SHEET_PATH := "res://assets/art/cast/enemy_gunner_sheet.png"
const KNOCKBACK_PATH := "res://assets/art/cast/enemy_gunner_knockback.png"

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var sheet_size := _image_size(SHEET_PATH)
	_check(sheet_size != Vector2i.ZERO, "78号图集可读取")
	_check(sheet_size == Vector2i(10240, 256), "78号图集尺寸 10240×256（40帧×256）")
	var knockback_size := _image_size(KNOCKBACK_PATH)
	_check(knockback_size != Vector2i.ZERO, "78号旧击飞备用图集仍存在可读取")

	var actor = ActorType.new()
	root.add_child(actor)
	actor.size = Vector2(256.0, 256.0)
	actor.configure("enemy_gunner", "炮兵 78 号", true, 1.0, true)
	var frames: SpriteFrames = actor.sprite.sprite_frames
	_check(frames != null, "78号帧表已建立")
	if frames != null:
		_check(_count(frames, &"idle") == 8, "idle 8 帧")
		_check(_count(frames, &"walk") == 8, "walk 8 帧")
		_check(_count(frames, &"attack") == 8, "attack 8 帧")
		_check(_count(frames, &"hurt") == 8, "hurt 8 帧")
		_check(_count(frames, &"down") == 8, "down 8 帧")
		_check(_count(frames, &"idle") + _count(frames, &"walk")
			+ _count(frames, &"attack") + _count(frames, &"hurt")
			+ _count(frames, &"down") == 40,
			"总帧数 40")
	_check(actor.unit_cell_size == 256, "78号单帧格 256")
	# EN-78 v2 256 为东向（朝右）源图：初始朝左进场时水平翻转，朝右时恢复源图朝向
	_check(actor.sprite.flip_h, "78号东向源图初始朝左时水平镜像")
	actor.set_facing_right(true)
	_check(not actor.sprite.flip_h, "78号转向右侧时恢复源图朝向")
	actor.set_facing_right(false)
	_check(actor.sprite.flip_h, "78号转回左侧时水平镜像")

	var enemy = EnemyType.new()
	root.add_child(enemy)
	enemy.setup({"key": "enemy_gunner", "hp": 30, "atk": 4})
	enemy.take_damage(1, null, {"launch": 460.0})
	_check(enemy._air_velocity > 0.0, "挑空命中赋予 78 号浮空速度")
	_check(enemy.actor.sprite.flip_h, "78号受击浮空保持朝左镜像基准")
	actor.queue_free()
	enemy.queue_free()

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _count(frames: SpriteFrames, animation: StringName) -> int:
	if not frames.has_animation(animation):
		return 0
	return frames.get_frame_count(animation)


func _last_cast_region(frames: SpriteFrames) -> Rect2:
	var texture := frames.get_frame_texture(&"cast", frames.get_frame_count(&"cast") - 1)
	if texture is AtlasTexture:
		return (texture as AtlasTexture).region
	return Rect2()


func _image_size(path: String) -> Vector2i:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return Vector2i.ZERO
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK:
		return Vector2i.ZERO
	return image.get_size()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
