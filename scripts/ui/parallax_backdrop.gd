class_name LuckyParallaxBackdrop
extends Control
## 菜单背景：视差场景慢慢横移（docs/025 §5 主菜单动态背景）。
#
# 只用视差包的三层贴图做背景，速度比战场慢很多，不抢菜单的注意力。
# 上面压一层暗色蒙皮，让奶油纸的界面从背景里浮出来。

const SceneType = preload("res://scripts/parallax_scenes.gd")

## 每秒横移的像素（乘以每层自己的 rate）。
const SCROLL_SPEED := 16.0

var scene_id := "rain_street"
var _scroll := 0.0
var _layers: Array[Dictionary] = []
var _scrim: ColorRect = null
var _built := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not _built:
		_build()
	resized.connect(_layout)


func _process(delta: float) -> void:
	if _layers.is_empty():
		return
	_scroll = fmod(_scroll + SCROLL_SPEED * delta, 1000000.0)
	for layer in _layers:
		var rate := float(layer["rate"])
		var tile_w := float(layer["tile_w"])
		if tile_w <= 0.0:
			continue
		var offset := fmod(_scroll * rate, tile_w)
		var copies: Array = layer["copies"]
		for index in range(copies.size()):
			var rect: TextureRect = copies[index]
			rect.position.x = float(index) * tile_w - offset


## 换场景（主菜单会按关卡进度换底图）。
func set_scene(new_scene_id: String) -> void:
	if not SceneType.has(new_scene_id):
		return
	scene_id = new_scene_id
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_layers.clear()

	var info := SceneType.get_scene(scene_id)
	var dir := String(info.get("dir", ""))
	for layer_info in info.get("layers", []):
		var file_name := String(layer_info.get("file", ""))
		var path := dir + "/" + file_name
		if not ResourceLoader.exists(path):
			continue
		var texture := load(path) as Texture2D
		if texture == null:
			continue
		var layer := {
			"file": file_name,
			"rate": float(layer_info.get("rate", 0.1)),
			"tile_w": 0.0,
			"copies": [],
		}
		for index in range(2):
			var rect := TextureRect.new()
			rect.texture = texture
			rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			rect.stretch_mode = TextureRect.STRETCH_SCALE
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(rect)
			(layer["copies"] as Array).append(rect)
		_layers.append(layer)

	_scrim = ColorRect.new()
	_scrim.name = "Scrim"
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = Color(0.016, 0.043, 0.055, 0.52)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)

	_built = true
	_layout()


func _layout() -> void:
	var view := size
	if view.x <= 0.0 or view.y <= 0.0:
		return
	for layer in _layers:
		var copies: Array = layer["copies"]
		if copies.is_empty():
			continue
		var texture: Texture2D = (copies[0] as TextureRect).texture
		if texture == null:
			continue
		# 铺满宽度（至少一张），底部对齐。
		var scale_factor := maxf(view.x / float(texture.get_width()), view.y / float(texture.get_height()))
		var tile_w := float(texture.get_width()) * scale_factor
		var tile_h := float(texture.get_height()) * scale_factor
		var top := view.y - tile_h
		for index in range(copies.size()):
			var rect: TextureRect = copies[index]
			rect.size = Vector2(tile_w, tile_h)
			rect.position = Vector2(float(index) * tile_w, top)
		layer["tile_w"] = tile_w
