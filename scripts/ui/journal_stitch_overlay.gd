class_name JournalStitchOverlay
extends Control
## 按控件最终尺寸绘制圆角虚线缝边。
##
## 不依赖九宫格横向拉伸：窗口尺寸、按钮宽度或面板高度变化后都按当前
## `size` 重新采样圆角路径，因此针脚长度与间隔保持一致。

@export var stitch_color: Color = Color("#b78d5f")
@export_range(0.0, 80.0, 1.0) var inset: float = 14.0
@export_range(0.0, 80.0, 1.0) var corner_radius: float = 22.0
@export_range(1.0, 40.0, 1.0) var dash_length: float = 12.0
@export_range(1.0, 40.0, 1.0) var gap_length: float = 8.0
@export_range(1.0, 8.0, 0.5) var stitch_width: float = 2.0
@export_range(2, 32, 1) var corner_steps: int = 10


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	resized.connect(queue_redraw)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var points := _build_round_rect_path()
	if points.size() < 2:
		return
	_draw_dashed_path(points)


func _build_round_rect_path() -> PackedVector2Array:
	var points := PackedVector2Array()
	var inset_x := minf(inset, size.x * 0.5 - 1.0)
	var inset_y := minf(inset, size.y * 0.5 - 1.0)
	var left := maxf(0.0, inset_x)
	var top := maxf(0.0, inset_y)
	var width := size.x - left * 2.0
	var height := size.y - top * 2.0
	if width <= 1.0 or height <= 1.0:
		return points

	var radius := minf(corner_radius, minf(width, height) * 0.5)
	var right := left + width
	var bottom := top + height
	points.append(Vector2(left + radius, top))
	points.append(Vector2(right - radius, top))
	_append_arc(points, Vector2(right - radius, top + radius), radius, -90.0, 0.0)
	points.append(Vector2(right, bottom - radius))
	_append_arc(points, Vector2(right - radius, bottom - radius), radius, 0.0, 90.0)
	points.append(Vector2(left + radius, bottom))
	_append_arc(points, Vector2(left + radius, bottom - radius), radius, 90.0, 180.0)
	points.append(Vector2(left, top + radius))
	_append_arc(points, Vector2(left + radius, top + radius), radius, 180.0, 270.0)
	return points


func _append_arc(points: PackedVector2Array, center: Vector2, radius: float,
		start_degrees: float, end_degrees: float) -> void:
	if radius <= 0.1:
		return
	var start_radians := deg_to_rad(start_degrees)
	var end_radians := deg_to_rad(end_degrees)
	var steps := maxi(corner_steps, 2)
	for index in range(1, steps + 1):
		var weight := float(index) / float(steps)
		var angle := lerpf(start_radians, end_radians, weight)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)


func _draw_dashed_path(points: PackedVector2Array) -> void:
	var dash := maxf(dash_length, 1.0)
	var gap := maxf(gap_length, 1.0)
	var period := dash + gap
	var distance := 0.0
	for index in range(1, points.size()):
		var from_point := points[index - 1]
		var to_point := points[index]
		var delta := to_point - from_point
		var segment_length := delta.length()
		if segment_length <= 0.001:
			continue
		var direction := delta / segment_length
		var cursor := 0.0
		while cursor < segment_length:
			var phase := fmod(distance + cursor, period)
			if phase < dash:
				var run := minf(dash - phase, segment_length - cursor)
				var dash_start := from_point + direction * cursor
				var dash_end := from_point + direction * (cursor + run)
				draw_line(dash_start, dash_end, stitch_color, stitch_width, true)
				cursor += run
			else:
				cursor += period - phase
		distance += segment_length
