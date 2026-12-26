class_name HomeProps
extends RefCounted
## 家中家具：沙发 / 训练木桩 / 书桌 / 玄关纸箱 / 猫窝。
#
# 成品图存在就按脚点贴图，缺图回退 blockout 形状，保证美术分批交付时始终可运行。
# host 不做强类型，避免类引用环；host 常量/属性访问返回 Variant，派生局部量显式标类型。

var _host = null
var props: Dictionary = {}
## 仅预览/测试用：指向 review 里的候选猫窝，未验收前不接正式目录。
var pet_nest_override_path := ""
## 仅预览/测试用：指向 review 里的候选训练木桩，未验收前不接正式目录。
var training_dummy_override_path := ""


func initialize(host) -> void:
	_host = host


func build() -> void:
	_make_sofa_prop()
	_make_dummy_prop()
	_make_desk_prop()
	_make_pet_boxes_prop()
	_make_pet_nest_prop()


func place() -> void:
	if props.is_empty():
		return
	var host_size: Vector2 = _host.size
	var ground_y: float = _host._ground_y
	var art_scale: float = _host._home_art_scale()
	var sofa: Node2D = props.get("Sofa")
	if sofa != null:
		sofa.position = Vector2(host_size.x * 0.10, ground_y + 28.0)
		sofa.scale = Vector2.ONE * art_scale
	var dummy: Node2D = props.get("TrainingDummy")
	if dummy != null:
		dummy.position = Vector2(host_size.x * 0.48, ground_y + 12.0)
		dummy.scale = Vector2.ONE * art_scale
	var desk: Node2D = props.get("JournalDesk")
	if desk != null:
		var desk_offset: float = _host.DESK_GROUND_OFFSET
		desk.position = Vector2(host_size.x * 0.82, ground_y + desk_offset)
		desk.scale = Vector2.ONE * art_scale
	var boxes: Node2D = props.get("PetCarrierBoxes")
	if boxes != null:
		boxes.position = Vector2(host_size.x * 0.055, ground_y - 96.0)
		boxes.scale = Vector2.ONE * art_scale
	var nest: Node2D = props.get("PetNest")
	if nest != null:
		var nest_x_ratio: float = _host.PET_NEST_X_RATIO
		var nest_offset: float = _host.PET_NEST_GROUND_OFFSET
		nest.position = Vector2(host_size.x * nest_x_ratio, ground_y + nest_offset)
		nest.scale = Vector2.ONE * art_scale


func _new_prop(prop_name: String) -> Node2D:
	var prop := Node2D.new()
	prop.name = prop_name
	var world: Node2D = _host._world
	world.add_child(prop)
	props[prop_name] = prop
	return prop


func _add_prop_rect(prop: Node2D, x: float, y: float, w: float, h: float,
		color: Color) -> void:
	var shape := Polygon2D.new()
	shape.polygon = PackedVector2Array([
		Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)
	])
	shape.color = color
	prop.add_child(shape)


func _add_prop_circle(prop: Node2D, center: Vector2, radius: float, color: Color) -> void:
	var shape := Polygon2D.new()
	var points: PackedVector2Array = _host._ellipse_points(Vector2(radius, radius), 24)
	shape.polygon = points
	shape.position = center
	shape.color = color
	prop.add_child(shape)


## 素材以底部中心为脚点；缩放只作用在节点上，脚点位置仍由 place() 控制。
func _try_build_prop_sprite(prop: Node2D, texture_path: String,
		target_size: Vector2, shadow_size: Vector2) -> bool:
	if not ResourceLoader.exists(texture_path):
		return false
	var texture := load(texture_path) as Texture2D
	if texture == null:
		return false
	var texture_size := Vector2(float(texture.get_width()), float(texture.get_height()))
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return false
	var fit_scale := minf(target_size.x / texture_size.x,
		target_size.y / texture_size.y)
	var display_size := texture_size * fit_scale
	var sprite := Sprite2D.new()
	sprite.name = "Art"
	sprite.centered = false
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * fit_scale
	sprite.position = Vector2(-display_size.x * 0.5, -display_size.y)
	prop.add_child(sprite)
	_add_prop_shadow(prop, shadow_size)
	return true


func _add_prop_shadow(prop: Node2D, shadow_size: Vector2) -> void:
	var shadow := Polygon2D.new()
	shadow.name = "GroundShadow"
	var points: PackedVector2Array = _host._ellipse_points(shadow_size * 0.5, 28)
	shadow.polygon = points
	shadow.color = Color(0.02, 0.04, 0.05, 0.24)
	shadow.position = Vector2(0.0, -3.0)
	shadow.z_index = -1
	prop.add_child(shadow)


func _make_sofa_prop() -> void:
	var sofa := _new_prop("Sofa")
	var sofa_path: String = _host.HOME_PROP_SOFA
	if _try_build_prop_sprite(sofa, sofa_path, Vector2(360.0, 252.0),
			Vector2(300.0, 42.0)):
		return
	_add_prop_rect(sofa, -140.0, -116.0, 280.0, 54.0, Color("#6f4b56"))
	_add_prop_rect(sofa, -154.0, -80.0, 38.0, 94.0, Color("#513642"))
	_add_prop_rect(sofa, 116.0, -80.0, 38.0, 94.0, Color("#513642"))
	_add_prop_rect(sofa, -132.0, -84.0, 264.0, 66.0, Color("#7d5661"))
	_add_prop_rect(sofa, -112.0, -34.0, 224.0, 34.0, Color("#5d3b48"))


func _make_dummy_prop() -> void:
	var dummy := _new_prop("TrainingDummy")
	var dummy_path: String = _host.HOME_PROP_DUMMY
	if training_dummy_override_path != "":
		dummy_path = training_dummy_override_path
	if _try_build_prop_sprite(dummy, dummy_path, Vector2(180.0, 286.0),
			Vector2(126.0, 30.0)):
		return
	_add_prop_rect(dummy, -56.0, -18.0, 112.0, 18.0, Color("#3d302b"))
	_add_prop_rect(dummy, -12.0, -128.0, 24.0, 112.0, Color("#7a5a44"))
	_add_prop_circle(dummy, Vector2(0.0, -150.0), 58.0, Color("#b47a52"))
	_add_prop_circle(dummy, Vector2(0.0, -150.0), 40.0, Color("#d49a68"))
	_add_prop_rect(dummy, -48.0, -154.0, 96.0, 8.0, Color("#7c4938"))


func _make_desk_prop() -> void:
	var desk := _new_prop("JournalDesk")
	var desk_path: String = _host.HOME_PROP_DESK
	if _try_build_prop_sprite(desk, desk_path, Vector2(360.0, 250.0),
			Vector2(306.0, 44.0)):
		return
	_add_prop_rect(desk, -142.0, -128.0, 284.0, 30.0, Color("#8e5f42"))
	_add_prop_rect(desk, -122.0, -98.0, 22.0, 112.0, Color("#5b3d30"))
	_add_prop_rect(desk, 100.0, -98.0, 22.0, 112.0, Color("#5b3d30"))
	_add_prop_rect(desk, -76.0, -150.0, 152.0, 22.0, Color("#f0dfb8"))
	_add_prop_rect(desk, -66.0, -154.0, 132.0, 6.0, Color("#d9c49c"))


func _make_pet_boxes_prop() -> void:
	var boxes := _new_prop("PetCarrierBoxes")
	var boxes_path: String = _host.HOME_PROP_BOXES
	if _try_build_prop_sprite(boxes, boxes_path, Vector2(210.0, 190.0),
			Vector2(176.0, 30.0)):
		return
	_add_prop_rect(boxes, -76.0, -70.0, 152.0, 70.0, Color("#b98654"))
	_add_prop_rect(boxes, -62.0, -132.0, 124.0, 62.0, Color("#c99a68"))
	_add_prop_rect(boxes, -28.0, -108.0, 56.0, 8.0, Color("#7a5137"))
	_add_prop_rect(boxes, -46.0, -48.0, 92.0, 8.0, Color("#7a5137"))


func _make_pet_nest_prop() -> void:
	var nest := _new_prop("PetNest")
	var nest_path: String = _host.HOME_PROP_PET_NEST
	if pet_nest_override_path != "":
		nest_path = pet_nest_override_path
	var nest_width: float = _host.PET_NEST_WIDTH
	if _try_build_prop_sprite(nest, nest_path, Vector2(nest_width, 70.0),
			Vector2(96.0, 22.0)):
		return
	# 无成品图时的软色小窝：深薄荷外圈 + 奶油内垫 + 玫瑰棕靠枕。
	_add_prop_circle(nest, Vector2(0.0, -12.0), 52.0, Color("#3f7d78"))
	_add_prop_circle(nest, Vector2(0.0, -15.0), 44.0, Color("#9dd8c9"))
	_add_prop_circle(nest, Vector2(0.0, -18.0), 33.0, Color("#fceae1"))
	_add_prop_rect(nest, -44.0, -44.0, 22.0, 20.0, Color("#c68293"))
	_add_prop_shadow(nest, Vector2(104.0, 22.0))
