extends SceneTree
## 局内召唤物 v3 条带：尺寸、帧表、动作布局与非空帧。

const ActorType = preload("res://scripts/battle_actor.gd")
const LAYOUT_PATH := "res://assets/art/cast/enemy_action_layouts.json"
const KEYS := ["cat", "dog", "shark"]
const EXPECTED_FRAMES := 31

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var layouts := _layouts()
	for key in KEYS:
		var path: String = String(layouts.get(key, {}).get("sheet", ""))
		_check(path != "", key + " 有布局清单")
		if path == "":
			continue
		var tex := load("res://" + path) as Texture2D
		_check(tex != null, key + " 条带可加载")
		if tex == null:
			continue
		_check(tex.get_width() == EXPECTED_FRAMES * 160 and tex.get_height() == 160,
			"%s 条带尺寸 %d×160" % [key, EXPECTED_FRAMES * 160])
		var img := tex.get_image()
		var empty := 0
		for i in range(EXPECTED_FRAMES):
			var frame := img.get_region(Rect2i(i * 160, 0, 160, 160))
			if frame.get_used_rect().size == Vector2i.ZERO:
				empty += 1
		_check(empty == 0, key + " 没有空帧")

		var actor := ActorType.new()
		root.add_child(actor)
		actor.configure(key, key, false, 1.0, false)
		_check(actor._uses_enemy_action_layout, key + " 使用逐角色动作布局")
		_check(not actor._base_art_faces_right, key + " 使用西南原图，运行时翻成东南")
		_check(actor.sprite.flip_h, key + " 初始朝东南")
		var anims: Dictionary = layouts[key]["animations"]
		for action in ["idle", "walk", "attack", "hurt", "down"]:
			var expected := int(anims[action]["frames"])
			var count := 0
			if actor.sprite.sprite_frames.has_animation(StringName(action)):
				count = actor.sprite.sprite_frames.get_frame_count(StringName(action))
			_check(count == expected, "%s %s %d 帧" % [key, action, expected])
		actor.queue_free()

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _layouts() -> Dictionary:
	var file := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return (parsed as Dictionary).get("characters", {})


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	push_error("FAIL: " + label)
