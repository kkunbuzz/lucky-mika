class_name HomeBackdrop
extends RefCounted
## 房间底图与氛围：房间壳、2.5D 世界父节点、低对比浮尘、窗玻璃雨痕，
## 以及成品房间壳缺图时的 blockout 房间自绘。
#
# 节点仍挂在 host 下（层级不变）；blockout 自绘由 host 的 _draw() 回调进来。
# host 不做强类型，避免类引用环；host 常量/属性访问返回 Variant，派生局部量显式标类型。

var _host = null
var room_backdrop: TextureRect = null
var world: Node2D = null
var dust: CPUParticles2D = null
var rain = null
var window_sky: Control = null
var sunbeam: Control = null


func initialize(host) -> void:
	_host = host


func build_backdrop() -> void:
	if not ResourceLoader.exists(_host.HOME_ROOM_SHELL):
		return
	var texture := load(_host.HOME_ROOM_SHELL) as Texture2D
	if texture == null:
		return
	room_backdrop = TextureRect.new()
	room_backdrop.name = "HomeRoomBackdrop"
	room_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	room_backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	room_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 不能设负 z：共享的城市 Backdrop 在同一 CanvasLayer 的 z=0，
	# 负值会把整个房间壳压到它下面，画面只剩雨街背景（“没有家”）。
	# 房间壳靠“先添加”压在共享背景上，再靠 world 的 z=10 压在家具和米卡下。
	room_backdrop.z_index = 0
	room_backdrop.texture = texture
	_host.add_child(room_backdrop)


func build_world() -> void:
	world = Node2D.new()
	world.name = "HomeWorld"
	world.y_sort_enabled = true
	world.z_index = 10
	_host.add_child(world)


## 只做低对比浮尘，模拟窗光和台灯下的空气感；不盖 HUD，不影响点击。
func build_ambient() -> void:
	dust = CPUParticles2D.new()
	dust.name = "HomeDust"
	dust.z_index = 12
	dust.amount = 22
	dust.lifetime = 9.0
	dust.preprocess = 7.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.direction = Vector2(0.08, -1.0)
	dust.spread = 24.0
	dust.gravity = Vector2(0.0, -2.0)
	dust.initial_velocity_min = 4.0
	dust.initial_velocity_max = 14.0
	dust.scale_amount_min = 0.45
	dust.scale_amount_max = 1.15
	dust.color = Color(1.0, 0.91, 0.76, 0.20)
	dust.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dust.texture = _make_dust_texture()
	_host.add_child(dust)


func _make_dust_texture() -> Texture2D:
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.set_pixel(1, 1, Color(1, 1, 1, 0.55))
	image.set_pixel(2, 1, Color(1, 1, 1, 0.55))
	image.set_pixel(1, 2, Color(1, 1, 1, 0.55))
	image.set_pixel(2, 2, Color(1, 1, 1, 0.55))
	return ImageTexture.create_from_image(image)


func build_window_rain() -> void:
	rain = HomeRainLayer.new()
	rain.name = "WindowRain"
	rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rain.z_index = 13
	_host.add_child(rain)


func build_morning_sunbeam() -> void:
	# 窗框内的 06:12 清晨天空放在 z=2（压过雨夜底图、位于前景家具与米卡之后）。
	window_sky = HomeMorningWindowSky.new()
	window_sky.name = "MorningWindowSky"
	window_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window_sky.z_index = 2
	window_sky.visible = false
	_host.add_child(window_sky)

	sunbeam = HomeMorningSunbeam.new()
	sunbeam.name = "MorningSunbeam"
	sunbeam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sunbeam.z_index = 11
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	sunbeam.material = add_mat
	sunbeam.visible = false
	_host.add_child(sunbeam)


func place_morning_sunbeam() -> void:
	var host_size: Vector2 = _host.size
	if window_sky != null:
		window_sky.position = Vector2.ZERO
		window_sky.size = host_size
		window_sky.queue_redraw()
	if sunbeam != null:
		sunbeam.position = Vector2.ZERO
		sunbeam.size = host_size
		sunbeam.queue_redraw()


func set_morning_clear(cleared: bool) -> void:
	# 保留 rain 的尺寸与 _drops 数据不动，仅切换显隐，兼容全部布局与白盒单测。
	if rain != null:
		rain.visible = not cleared
	if window_sky != null:
		window_sky.visible = cleared
		window_sky.queue_redraw()
	if sunbeam != null:
		sunbeam.visible = cleared
		sunbeam.queue_redraw()
	if room_backdrop != null:
		room_backdrop.modulate = Color(1.13, 1.07, 0.96, 1.0) if cleared else Color.WHITE
	if dust != null:
		dust.color = Color(1.0, 0.94, 0.76, 0.36) if cleared else Color(1.0, 0.91, 0.76, 0.20)


func place_window_rain() -> void:
	if rain == null:
		return
	var host_size: Vector2 = _host.size
	var top_ratio: float = _host.RAIN_TOP_RATIO
	var left_ratio: float = _host.RAIN_LEFT_RATIO
	var right_ratio: float = _host.RAIN_RIGHT_RATIO
	var bottom_ratio: float = _host.RAIN_BOTTOM_RATIO
	var info_panel: PanelContainer = _host._info_panel
	var top := host_size.y * top_ratio
	if info_panel != null:
		top = maxf(top, info_panel.position.y + info_panel.size.y + 10.0)
	var left := host_size.x * left_ratio
	var right := host_size.x * right_ratio
	var bottom := host_size.y * bottom_ratio
	rain.position = Vector2(left, top)
	rain.size = Vector2(maxf(24.0, right - left), maxf(24.0, bottom - top))
	rain.resized_layer()


func draw_fallback_room(canvas: CanvasItem) -> void:
	if room_backdrop != null:
		return
	var host_size: Vector2 = _host.size
	var w := host_size.x
	var h := host_size.y
	if w <= 1.0 or h <= 1.0:
		return
	var wall_bottom := h * 0.56
	var ground_ratio: float = _host.GROUND_RATIO
	var ground_y := h * ground_ratio

	# 后墙与墙脚。
	canvas.draw_rect(Rect2(0.0, 0.0, w, wall_bottom), Color("#18343d"))
	canvas.draw_rect(Rect2(0.0, 0.0, w, h * 0.20), Color("#102831"))
	canvas.draw_rect(Rect2(0.0, wall_bottom - 12.0, w, 12.0), Color("#0e222a"))
	for index in range(1, 9):
		var x := w * float(index) / 9.0
		canvas.draw_line(Vector2(x, 0.0), Vector2(x, wall_bottom - 12.0),
			Color(0.24, 0.45, 0.49, 0.26), 2.0)

	# 地板：后窄前宽，给换带留出真实的纵深。
	var floor_poly := PackedVector2Array([
		Vector2(0.0, wall_bottom),
		Vector2(w, wall_bottom),
		Vector2(w + 72.0, h),
		Vector2(-72.0, h),
	])
	canvas.draw_colored_polygon(floor_poly, Color("#684b3b"))
	canvas.draw_line(Vector2(0.0, wall_bottom), Vector2(w, wall_bottom),
		Color("#c49a66"), 5.0)
	for index in range(1, 12):
		var t := float(index) / 12.0
		var board_x := lerpf(-30.0, w + 30.0, t)
		canvas.draw_line(Vector2(board_x, wall_bottom), Vector2(board_x, h),
			Color(0.18, 0.10, 0.08, 0.22), 2.0)

	# 中央地毯，让木桩练习区有清楚的地面边界。
	var rug := PackedVector2Array([
		Vector2(w * 0.36, ground_y - 70.0),
		Vector2(w * 0.60, ground_y - 70.0),
		Vector2(w * 0.64, ground_y + 72.0),
		Vector2(w * 0.32, ground_y + 72.0),
	])
	canvas.draw_colored_polygon(rug, Color(0.13, 0.31, 0.31, 0.72))
	canvas.draw_line(Vector2(w * 0.36, ground_y - 70.0), Vector2(w * 0.60, ground_y - 70.0),
		Color(0.45, 0.78, 0.70, 0.45), 3.0)

	# 3 条换带：虚线 + 中段刻度，先把空间读懂。
	for index in range(_host.LANE_COUNT):
		var lane_y := ground_y + float(_host.LANE_Y[index])
		canvas.draw_line(Vector2(w * 0.04, lane_y), Vector2(w * 0.96, lane_y),
			Color(0.86, 0.73, 0.53, 0.22), 2.0)
		canvas.draw_line(Vector2(w * 0.50 - 44.0, lane_y), Vector2(w * 0.50 + 44.0, lane_y),
			Color(0.86, 0.73, 0.53, 0.42), 3.0)

	# 左侧窗。
	var is_clear: bool = bool(_host._morning_clear)
	var window_rect := Rect2(w * 0.08, h * 0.13, w * 0.24, h * 0.33)
	canvas.draw_rect(window_rect, Color("#1a2b34") if is_clear else Color("#0b1a22"))
	var inner := window_rect.grow(-10.0)
	canvas.draw_rect(inner, Color("#8ecad6") if is_clear else Color("#3c7582"))
	canvas.draw_rect(Rect2(inner.position.x, inner.position.y, inner.size.x, inner.size.y * 0.44),
		Color("#fff2d2") if is_clear else Color("#5b9eaa"))
	for skyline in range(7):
		var tower_w := inner.size.x * (0.07 + float(skyline % 3) * 0.025)
		var tower_h := inner.size.y * (0.17 + float((skyline * 3) % 5) * 0.045)
		var tower_x := inner.position.x + inner.size.x * float(skyline) / 7.0
		canvas.draw_rect(Rect2(tower_x, inner.end.y - tower_h, tower_w, tower_h),
			Color(0.04, 0.10, 0.14, 0.72))
	canvas.draw_line(Vector2(inner.position.x + inner.size.x * 0.5, inner.position.y),
		Vector2(inner.position.x + inner.size.x * 0.5, inner.end.y),
		Color("#163039"), 6.0)
	canvas.draw_line(Vector2(inner.position.x, inner.position.y + inner.size.y * 0.5),
		Vector2(inner.end.x, inner.position.y + inner.size.y * 0.5),
		Color("#163039"), 6.0)
	canvas.draw_rect(window_rect, Color("#b58a5f"), false, 6.0)
	canvas.draw_rect(Rect2(window_rect.position.x - 18.0, window_rect.end.y + 2.0,
		window_rect.size.x + 36.0, 12.0), Color("#9b714d"))


## 浮尘跟随窗口尺寸：位置在画面中右，范围覆盖大半个房间。
func place_ambient() -> void:
	if dust == null:
		return
	var host_size: Vector2 = _host.size
	dust.position = Vector2(host_size.x * 0.56, host_size.y * 0.58)
	dust.emission_rect_extents = Vector2(host_size.x * 0.46, host_size.y * 0.28)


## 窗玻璃雨痕层：只在自身矩形内画短线，避免粒子溢出窗框。
class HomeRainLayer:
	extends Control

	var _drops: Array[Dictionary] = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(true)

	func resized_layer() -> void:
		_drops.clear()
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261204
		var count := clampi(int(size.x / 14.0), 10, 34)
		for _index in range(count):
			_drops.append({
				"x": rng.randf() * size.x,
				"y": rng.randf() * size.y,
				"len": rng.randf_range(7.0, 18.0),
				"speed": rng.randf_range(50.0, 105.0),
				"alpha": rng.randf_range(0.09, 0.20),
			})
		queue_redraw()

	func _process(delta: float) -> void:
		if _drops.is_empty():
			return
		for drop in _drops:
			drop["y"] = float(drop["y"]) + float(drop["speed"]) * delta
			if float(drop["y"]) > size.y + 6.0:
				drop["y"] = -6.0
		queue_redraw()

	func _draw() -> void:
		for drop in _drops:
			var x := float(drop["x"])
			var y := float(drop["y"])
			var length := float(drop["len"])
			var alpha := float(drop["alpha"])
			var end_y := minf(y + length, size.y)
			if end_y <= y:
				continue
			draw_line(Vector2(x, y), Vector2(x + 1.5, end_y),
				Color(0.78, 0.90, 0.94, alpha), 1.2)
			draw_line(Vector2(x + 1.0, y + 2.0),
				Vector2(x + 2.0, minf(y + length * 0.62, size.y)),
				Color(0.90, 0.98, 1.0, alpha * 0.5), 0.8)


## 按 STRETCH_KEEP_ASPECT_COVERED 精确反算 1376x768 房间底图在当前画布上的真实目标矩形，
## 确保窗景与光斑在不同分辨率/比例下与原窗框 0px 对齐。
static func _covered_room_rect(host_size: Vector2) -> Rect2:
	var src_w := 1376.0
	var src_h := 768.0
	var scale := maxf(host_size.x / src_w, host_size.y / src_h)
	var draw_w := src_w * scale
	var draw_h := src_h * scale
	var ox := (host_size.x - draw_w) * 0.5
	var oy := (host_size.y - draw_h) * 0.5
	return Rect2(ox, oy, draw_w, draw_h)


## 06:12 通关放晴窗景层：精确嵌在原雨夜玻璃开口 (154, 62, 434, 208) 内，不覆盖任何绿/红窗框与窗台。
class HomeMorningWindowSky:
	extends Control

	const WINDOW_TEX_PATH := "res://assets/art/home/home_window_morning.png"
	const SRC_W := 1376.0
	const SRC_H := 768.0
	# 实测 home_room_shell.png 玻璃内框开口像素矩形（严格避开内外绿/青窗框与黑边）。
	const GLASS_X := 154.0
	const GLASS_Y := 62.0
	const GLASS_W := 434.0
	const GLASS_H := 208.0

	var _tex: Texture2D = null

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if ResourceLoader.exists(WINDOW_TEX_PATH):
			_tex = load(WINDOW_TEX_PATH) as Texture2D

	func _draw() -> void:
		if size.x <= 2.0 or size.y <= 2.0:
			return
		var room_rect := HomeBackdrop._covered_room_rect(size)
		var sx := room_rect.size.x / SRC_W
		var sy := room_rect.size.y / SRC_H
		var win := Rect2(
			room_rect.position.x + GLASS_X * sx,
			room_rect.position.y + GLASS_Y * sy,
			GLASS_W * sx,
			GLASS_H * sy
		)
		if _tex != null:
			draw_texture_rect(_tex, win, false)
		else:
			draw_rect(win, Color(0.55, 0.79, 0.86, 0.90))
		# 细窗棂十字线：横向放在上空偏高位置（y=0.38）避开中景主建筑，颜色贴合原窗暗青轮廓。
		var mullion_col := Color(0.16, 0.24, 0.28, 0.82)
		var mx := roundf(win.position.x + win.size.x * 0.50)
		var my := roundf(win.position.y + win.size.y * 0.38)
		draw_line(Vector2(mx, win.position.y), Vector2(mx, win.end.y), mullion_col, 3.0)
		draw_line(Vector2(win.position.x, my), Vector2(win.end.x, my), mullion_col, 2.5)


## 06:12 通关放晴晨光层：加亮混合模式（BLEND_MODE_ADD）绘制地板 2x2 暖奶油窗格光斑与窗台柔光，不发灰不挡点击。
class HomeMorningSunbeam:
	extends Control

	const BEAM_TEX_PATH := "res://assets/art/home/home_morning_beam.png"
	var _tex: Texture2D = null

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if ResourceLoader.exists(BEAM_TEX_PATH):
			_tex = load(BEAM_TEX_PATH) as Texture2D

	func _draw() -> void:
		if size.x <= 2.0 or size.y <= 2.0:
			return
		if _tex != null:
			var room_rect := HomeBackdrop._covered_room_rect(size)
			draw_texture_rect(_tex, room_rect, false)
