extends SceneTree
## 66 / 88 / 91 / 96 四套 PixelLab 小 boss 贴图契约测试。
#
# 跑法：
#   godot --headless --script res://tests/boss_pixellab_asset_test.gd
#
# 覆盖：主条带 24×256、击飞条带帧数、独立动作注入、挑空时切击飞动作。
# 这四套是 B 方案（PixelLab 原生色），不走 soft 色板，所以这里只验尺寸和接线。

const ActorType = preload("res://scripts/battle_actor.gd")
const EnemyType = preload("res://scripts/battle_enemy.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const CAST := "res://assets/art/cast/"

const CASES := [
	{"key": "boss_elite", "number": 66, "kb_frames": 8},
	{"key": "boss_tv", "number": 88, "kb_frames": 8},
	{"key": "boss_police", "number": 91, "kb_frames": 7},
	{"key": "boss_military", "number": 96, "kb_frames": 7},
]

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for entry in CASES:
		_check_case(entry)
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check_case(entry: Dictionary) -> void:
	var key := String(entry["key"])
	var number := int(entry["number"])
	var kb_frames := int(entry["kb_frames"])
	var tag := "%d号(%s)" % [number, key]

	var sheet := load(CAST + key + "_sheet.png") as Texture2D
	_check(sheet != null, tag + " 主条带可加载")
	if sheet != null:
		_check(sheet.get_width() == 6144, tag + " 主条带宽 6144（24×256）")
		_check(sheet.get_height() == 256, tag + " 主条带高 256")

	var knockback := load(CAST + key + "_knockback.png") as Texture2D
	_check(knockback != null, tag + " 击飞条带可加载")
	if knockback != null:
		_check(knockback.get_width() == 256 * kb_frames, tag + " 击飞条带宽 %d" % (256 * kb_frames))
		_check(knockback.get_height() == 256, tag + " 击飞条带高 256")

	var actor = ActorType.new()
	root.add_child(actor)
	actor.size = Vector2(136.0, 208.0)
	actor.configure(key, tag, true, 1.0, true)
	var frames: SpriteFrames = actor.sprite.sprite_frames
	_check(frames != null, tag + " 帧表已建立")
	if frames != null:
		_check(_count(frames, &"idle") == 4, tag + " idle 4 帧")
		_check(_count(frames, &"walk") == 6, tag + " walk 6 帧")
		_check(_count(frames, &"attack") == 4, tag + " attack 4 帧")
		_check(_count(frames, &"hurt") == 3, tag + " hurt 3 帧")
		_check(_count(frames, &"down") == 4, tag + " down 4 帧")
		_check(_count(frames, &"cast") == 3, tag + " cast 3 帧")
		_check(_last_region(frames, &"down") == Rect2(20.0 * 256.0, 0.0, 256.0, 256.0),
			tag + " down 末帧索引是 20")
	_check(actor.unit_cell_size == 256, tag + " 单帧格 256")
	_check(actor.sprite.flip_h, tag + " 按敌人规则朝左")
	var action := StringName(key + "_knockback")
	_check(actor.has_independent_action(action), tag + " 击飞动作已注入")
	_check(actor.action_frame_count(action) == kb_frames, tag + " 击飞动作 %d 帧" % kb_frames)

	var enemy = EnemyType.new()
	root.add_child(enemy)
	enemy.setup(RosterType.resolve({"key": key, "hp": 60, "atk": 5}))
	enemy.take_damage(1, null, {"launch": 460.0})
	_check(enemy._air_velocity > 0.0, tag + " 小 boss 也吃挑空")
	_check(String(enemy.actor.sprite.animation) == String(action),
		tag + " 挑空时切击飞条带")


func _count(frames: SpriteFrames, animation: StringName) -> int:
	if not frames.has_animation(animation):
		return 0
	return frames.get_frame_count(animation)


func _last_region(frames: SpriteFrames, animation: StringName) -> Rect2:
	if not frames.has_animation(animation):
		return Rect2()
	var texture := frames.get_frame_texture(animation, frames.get_frame_count(animation) - 1)
	if texture is AtlasTexture:
		return (texture as AtlasTexture).region
	return Rect2()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
