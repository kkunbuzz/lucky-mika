extends SceneTree
## 新版四套小 boss 的 24 帧契约、导入朝向与待机节拍。

const ActorType = preload("res://scripts/battle_actor.gd")
const MANIFEST_PATH := "res://assets/art/cast/mini_boss_v3_imports.json"
const LAYOUT_PATH := "res://assets/art/cast/enemy_action_layouts.json"
const EXPECTED_KEYS := [
	"boss_v3_foreman", "boss_v3_poplar", "boss_v3_surgeon", "boss_v3_crystal",
]

var checks := 0
var failures := 0
var _layout_characters: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var layout_file := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	if layout_file != null:
		var layout_parsed: Variant = JSON.parse_string(layout_file.get_as_text())
		if typeof(layout_parsed) == TYPE_DICTIONARY:
			_layout_characters = (layout_parsed as Dictionary).get("characters", {})

	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	_check(file != null, "新版小 boss 导入清单可读取")
	if file == null:
		_finish()
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	_check(typeof(parsed) == TYPE_DICTIONARY, "新版小 boss 导入清单是 JSON 对象")
	if typeof(parsed) != TYPE_DICTIONARY:
		_finish()
		return
	var characters: Dictionary = parsed.get("characters", {})
	for key in EXPECTED_KEYS:
		_check(characters.has(key), "%s 已登记" % key)
		if characters.has(key):
			_test_character(key, characters[key])
	_finish()


func _test_character(key: String, entry: Dictionary) -> void:
	var has_v2_layout := _layout_characters.has(key)
	var active_entry: Dictionary = (_layout_characters[key] as Dictionary) if has_v2_layout else entry
	var sheet_path := "res://%s" % String(active_entry.get("sheet", entry.get("sheet", "")))
	var sheet_size := _image_size(sheet_path)
	_check(sheet_size != Vector2i.ZERO, "%s 主条带可读取" % key)

	var actor = ActorType.new()
	root.add_child(actor)
	actor.configure(key, key, true, 1.0, true)
	var frames: SpriteFrames = actor.sprite.sprite_frames
	_check(frames != null and frames.has_animation(&"idle"), "%s 使用自己的正式条带" % key)

	if has_v2_layout:
		var anims: Dictionary = active_entry.get("animations", {})
		var expected_total := 0
		for spec in anims.values():
			expected_total += int((spec as Dictionary).get("frames", 0))
		if sheet_size != Vector2i.ZERO:
			_check(sheet_size.x == expected_total * 256, "%s 主条带宽 %d×256" % [key, expected_total])
			_check(sheet_size.y == 256, "%s 主条带高 256" % key)
		if frames != null:
			for action_name in anims.keys():
				var exp_cnt := int((anims[action_name] as Dictionary).get("frames", 0))
				_check(_count(frames, StringName(action_name)) == exp_cnt,
					"%s %s %d 帧" % [key, action_name, exp_cnt])
	else:
		if sheet_size != Vector2i.ZERO:
			_check(sheet_size.x == 6144, "%s 主条带宽 24×256" % key)
			_check(sheet_size.y == 256, "%s 主条带高 256" % key)
		if frames != null:
			_check(_count(frames, &"idle") == 4, "%s idle 4 帧" % key)
			_check(_count(frames, &"walk") == 6, "%s walk 6 帧" % key)
			_check(_count(frames, &"attack") == 4, "%s attack 4 帧" % key)
			_check(_count(frames, &"hurt") == 3, "%s hurt 3 帧" % key)
			_check(_count(frames, &"down") == 4, "%s down 4 帧" % key)
			_check(_count(frames, &"cast") == 3, "%s cast 3 帧" % key)

	_check(actor.unit_cell_size == 256, "%s 单帧格 256" % key)

	var source_faces_right := bool(active_entry.get("art_faces_right", ActorType.BASE_ART_FACES_RIGHT.get(key, true)))
	if not has_v2_layout and ActorType.BASE_ART_FACES_RIGHT.has(key):
		source_faces_right = bool(ActorType.BASE_ART_FACES_RIGHT[key])
	actor.set_facing_right(false)
	_check(actor.sprite.flip_h == source_faces_right,
		"%s 朝左时按导入朝向翻转" % key)
	actor.set_facing_right(true)
	_check(actor.sprite.flip_h == not source_faces_right,
		"%s 朝右时按导入朝向翻转" % key)
	actor.queue_free()


func _count(frames: SpriteFrames, action: StringName) -> int:
	return frames.get_frame_count(action) if frames.has_animation(action) else 0


func _image_size(path: String) -> Vector2i:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return Vector2i.ZERO
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK:
		return Vector2i.ZERO
	return image.get_size()


func _finish() -> void:
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
