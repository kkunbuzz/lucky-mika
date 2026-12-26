class_name JournalTape
extends Control
## 轻薄薄荷胶带：运行时矢量绘制，保持缩放清晰且不额外增加贴图。

@export var tape_color: Color = Color("#83c8c1")
@export var edge_color: Color = Color("#5c9f99")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	resized.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	var width := size.x
	var height := size.y
	if width < 8.0 or height < 4.0:
		return
	var notch := minf(7.0, height * 0.2)
	var points := PackedVector2Array([
		Vector2(0.0, height * 0.18),
		Vector2(width * 0.985, height * 0.04),
		Vector2(width, height * 0.23),
		Vector2(width - notch, height * 0.52),
		Vector2(width, height * 0.82),
		Vector2(width * 0.985, height * 0.96),
		Vector2(0.0, height * 0.82),
		Vector2(notch, height * 0.52),
	])
	var fill := tape_color
	fill.a = 0.88
	draw_colored_polygon(points, fill)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(edge_color, 0.45), 1.0, true)
	draw_line(
		Vector2(width * 0.08, height * 0.43),
		Vector2(width * 0.92, height * 0.31),
		Color(1.0, 1.0, 1.0, 0.16),
		maxf(1.0, height * 0.07),
		true
	)
