class_name HomeHeroView
extends RefCounted
## 客厅里的展示米卡：锚点 / 影子 / Actor 的建造、脚点排版、朝向与待机、
## 纵深透视缩放与分辨率补偿。
#
# 只负责“画成什么样”，不走动也不换带（那在 HomeMovement）。
# host 不做强类型，避免类引用环；host 常量/属性访问返回 Variant，派生局部量显式标类型。

const ActorType = preload("res://scripts/battle_actor.gd")

var _host = null
var anchor: Node2D = null
var actor = null
var shadow: Polygon2D = null
var facing_right := true


func initialize(host) -> void:
	_host = host


func build() -> void:
	anchor = Node2D.new()
	anchor.name = "MikaHomeHero"
	var world: Node2D = _host._world
	world.add_child(anchor)

	shadow = Polygon2D.new()
	shadow.name = "Shadow"
	var points: PackedVector2Array = _host._ellipse_points(Vector2(60.0, 18.0), 32)
	shadow.polygon = points
	shadow.color = Color(0.02, 0.04, 0.05, 0.38)
	shadow.position = Vector2(0.0, -3.0)
	anchor.add_child(shadow)

	var actor_size: Vector2 = _host.ACTOR_SIZE
	var foot_offset: float = _host.FOOT_OFFSET
	var visual_scale: float = _host.HERO_VISUAL_SCALE
	actor = ActorType.new()
	actor.name = "Actor_mika"
	actor.size = actor_size
	actor.position = Vector2(-actor_size.x * 0.5, -foot_offset)
	anchor.add_child(actor)
	actor.configure("mika", "米卡", false, visual_scale, false)
	actor.name_label.visible = false
	actor.hp_bar.visible = false
	actor.play_idle()


func place() -> void:
	if anchor == null:
		return
	var hero_x: float = _host.hero_x
	var lane_index: int = _host.lane_index
	var ground_y: float = _host._ground_y
	var lane_y: float = _host.LANE_Y[lane_index]
	anchor.position = Vector2(hero_x, ground_y + lane_y)
	var scale_value := resolution_scale()
	if actor != null:
		actor.set_perspective_scale(perspective_scale(lane_y) * scale_value, true)
	if shadow != null:
		shadow.scale = Vector2.ONE * scale_value


## 以 1280×720 的米卡/家具比例为基准：家具被放大多少，米卡也放大多少。
func resolution_scale() -> float:
	var art_scale: float = _host._home_art_scale()
	var reference: float = _host.HERO_REFERENCE_ART_SCALE
	return clampf(art_scale / reference, 1.0, 2.0)


func perspective_scale(depth_y: float) -> float:
	var lanes: Array = _host.LANE_Y
	var lane_count: int = _host.LANE_COUNT
	var back_y := float(lanes[0])
	var front_y := float(lanes[lane_count - 1])
	return lerpf(0.86, 1.14, clampf((depth_y - back_y) / (front_y - back_y), 0.0, 1.0))


func set_facing(right: bool) -> void:
	if facing_right == right:
		return
	facing_right = right
	if actor != null:
		actor.set_facing_right(right)


func set_idle() -> void:
	if actor != null:
		actor.play_idle()
