extends SceneTree
## 五名小兵的完整 PixelLab v2 动作布局与翻转契约。

const ActorType = preload("res://scripts/battle_actor.gd")
const LAYOUT_PATH := "res://assets/art/cast/enemy_action_layouts.json"
const KEYS := [
	"enemy_scout", "enemy_worker", "enemy_guard", "enemy_mortar", "enemy_gunner",
]

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var file := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	_check(file != null, "小兵动作布局清单可读取")
	if file == null:
		_finish()
		return
	var parsed = JSON.parse_string(file.get_as_text())
	_check(typeof(parsed) == TYPE_DICTIONARY, "小兵动作布局 JSON 有效")
	if typeof(parsed) != TYPE_DICTIONARY:
		_finish()
		return
	var characters = parsed.get("characters", {})
	_check(typeof(characters) == TYPE_DICTIONARY, "布局清单包含 characters")
	for key in KEYS:
		_check(characters.has(key), "%s 在布局清单中" % key)
		if characters.has(key):
			_test_character(key, characters[key])
	_finish()


func _test_character(key: String, entry: Dictionary) -> void:
	var cell_size := int(entry.get("frame_size", 160))
	var animations: Dictionary = entry.get("animations", {})
	var expected_total := 0
	for spec in animations.values():
		expected_total += int(spec.get("frames", 0))
	var sheet_path := "res://%s" % String(entry.get("sheet", ""))
	var sheet_size := _image_size(sheet_path)
	_check(sheet_size != Vector2i.ZERO, "%s 主图集可读取" % key)
	if sheet_size != Vector2i.ZERO:
		_check(sheet_size.x == expected_total * cell_size, "%s 主图集宽度对应 %d 帧" % [key, expected_total])
		_check(sheet_size.y == cell_size, "%s 主图集高度 %d" % [key, cell_size])

	var raw_kb := String(entry.get("knockback_sheet", ""))
	if raw_kb != "":
		var knockback_path := "res://%s" % raw_kb
		var knockback_size := _image_size(knockback_path)
		_check(knockback_size != Vector2i.ZERO, "%s 击飞图集可读取" % key)
		if knockback_size != Vector2i.ZERO:
			_check(knockback_size.x == int(entry.get("knockback_frames", 0)) * cell_size,
				"%s 击飞图集宽度正确" % key)
			_check(knockback_size.y == cell_size, "%s 击飞图集高度 %d" % [key, cell_size])

	var actor = ActorType.new()
	root.add_child(actor)
	actor.size = Vector2(160.0, 208.0)
	actor.configure(key, key, true, 1.0, true)
	_check(actor.sprite.sprite_frames != null, "%s 帧表已建立" % key)
	if actor.sprite.sprite_frames == null:
		actor.queue_free()
		return
	for action in animations.keys():
		var expected := int(animations[action].get("frames", 0))
		_check(_count(actor.sprite.sprite_frames, StringName(action)) == expected,
			"%s.%s 完整保留 %d 帧" % [key, action, expected])
	_check(actor._uses_enemy_action_layout, "%s 使用新版动作布局" % key)
	for action in ["idle", "walk", "attack", "hurt", "down"]:
		_check(actor.sprite.sprite_frames.has_animation(StringName(action))
			and actor.sprite.sprite_frames.get_frame_count(StringName(action)) > 0,
			"%s 必需动作 %s 可用" % [key, action])
	if raw_kb != "":
		_check(actor.has_independent_action(StringName(key + "_knockback")),
			"%s 击飞动作已注入" % key)
		_check(actor.action_frame_count(StringName(key + "_knockback")) == int(entry.get("knockback_frames", 0)),
			"%s 击飞帧数完整" % key)

	var sheet_texture := load(sheet_path) as Texture2D
	_check(actor._enemy_layout_is_valid(entry, sheet_texture, cell_size), "%s 布局帧范围有效" % key)
	var broken_layout: Dictionary = entry.duplicate(true)
	var broken_animations: Dictionary = broken_layout.get("animations", {}).duplicate(true)
	broken_animations.erase("down")
	broken_layout["animations"] = broken_animations
	_check(not actor._enemy_layout_is_valid(broken_layout, sheet_texture, cell_size),
		"%s 缺少倒地动作时拒绝布局" % key)
	var oversize_layout: Dictionary = entry.duplicate(true)
	var oversize_animations: Dictionary = oversize_layout.get("animations", {}).duplicate(true)
	oversize_animations["attack"]["frames"] = 999
	oversize_layout["animations"] = oversize_animations
	_check(not actor._enemy_layout_is_valid(oversize_layout, sheet_texture, cell_size),
		"%s 帧范围越界时拒绝布局" % key)

	var art_faces_right := bool(entry.get("art_faces_right", true))
	actor.set_facing_right(true)
	_check(actor.sprite.flip_h == not art_faces_right, "%s 朝右基础翻转正确" % key)
	actor.set_facing_right(false)
	_check(actor.sprite.flip_h == art_faces_right, "%s 朝左基础翻转正确" % key)

	if key == "enemy_gunner":
		_check(actor.unit_cell_size == 256, "EN-78 已升级为 256 格高清图集")
		actor.set_facing_right(true)
		_check(not actor.sprite.flip_h, "EN-78 朝右东向源图不翻转")
		actor.set_facing_right(false)
		_check(actor.sprite.flip_h, "EN-78 朝左时水平镜像")
	actor.queue_free()


func _count(frames: SpriteFrames, animation: StringName) -> int:
	if not frames.has_animation(animation):
		return 0
	return frames.get_frame_count(animation)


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
