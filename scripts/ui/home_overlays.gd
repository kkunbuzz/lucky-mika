class_name HomeOverlays
extends RefCounted
## 家中浮层与练习模式：窗景卡片、玄关纸箱故事、木桩练习模式。
#
# 节点仍挂在 host 下（层级/尺寸不变）；开关浮层时回抛 host 的待机与提示刷新。
# host 不做强类型，避免类引用环；host 常量/属性访问返回 Variant，派生局部量显式标类型。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const TrainingType = preload("res://scripts/ui/mika_training.gd")

var _host = null
var window_overlay: Control = null
var boxes_overlay: Control = null
var training = null
var modal_open := false
var _morning_clear := false

var _window_rain_bg: TextureRect = null
var _window_sunny_bg: Control = null
var _window_tint: ColorRect = null
var _window_header_rain: Control = null
var _window_header_clear: Control = null
var _window_body: Label = null
var _replay_ending_button: Button = null
var _window_close_button: Button = null

var _boxes_header_rain: Control = null
var _boxes_header_clear: Control = null
var _boxes_body: Label = null
var _boxes_close_button: Button = null


func initialize(host) -> void:
	_host = host


func build_window_overlay() -> void:
	window_overlay = Control.new()
	window_overlay.name = "WindowViewOverlay"
	window_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	window_overlay.visible = false
	window_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	window_overlay.z_index = 100
	_host.add_child(window_overlay)

	var background := TextureRect.new()
	_window_rain_bg = background
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(_host.WINDOW_VIEW_BG):
		background.texture = load(_host.WINDOW_VIEW_BG) as Texture2D
	window_overlay.add_child(background)

	_window_sunny_bg = HomeSunnyWindowBackdrop.new()
	_window_sunny_bg.name = "SunnyMorningSky"
	_window_sunny_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window_sunny_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_sunny_bg.visible = false
	window_overlay.add_child(_window_sunny_bg)

	var tint := ColorRect.new()
	_window_tint = tint
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.02, 0.08, 0.12, 0.28)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window_overlay.add_child(tint)

	var sheet := ThemeType.make_sheet(Vector2(820.0, 356.0), 28.0)
	var shell: Control = sheet["shell"]
	shell.anchor_left = 0.0
	shell.anchor_top = 1.0
	shell.anchor_right = 0.0
	shell.anchor_bottom = 1.0
	shell.offset_left = 72.0
	shell.offset_top = -426.0
	shell.offset_right = 892.0
	shell.offset_bottom = -70.0
	window_overlay.add_child(shell)
	var content: VBoxContainer = sheet["content"]
	_window_header_rain = ThemeType.make_page_header(
		"WINDOW LOOK  ·  雨夜伏特克斯城",
		"看一会儿窗外",
		"雨落在霓虹上，远处的维修塔还亮着。",
		"STILLNESS", "gold")
	content.add_child(_window_header_rain)
	_window_header_clear = ThemeType.make_page_header(
		"WINDOW LOOK  ·  06:12 放晴的新京城",
		"推开窗，天亮了",
		"漫长的雨夜停了，奶油色的晨光第一次铺满街道。",
		"CLEAR", "mint")
	_window_header_clear.visible = false
	content.add_child(_window_header_clear)
	var body := ThemeType.make_label(
		"窗外的城市没有睡。米卡把手贴在玻璃上，听见雨点轻轻敲着窗框。她可以在这里停一会儿，再决定下一站。",
		ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	_window_body = body
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	content.add_child(footer)
	var hint := ThemeType.make_label("E / Esc 返回房间", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(hint)
	_replay_ending_button = ThemeType.make_button("重温结局 ▸", "cream", ThemeType.FONT_BODY)
	_replay_ending_button.name = "ReplayEndingButton"
	_replay_ending_button.custom_minimum_size = Vector2(170.0, 50.0)
	_replay_ending_button.visible = false
	_replay_ending_button.pressed.connect(_on_replay_ending_pressed)
	footer.add_child(_replay_ending_button)
	var close_button := ThemeType.make_button("回到房间", "mint", ThemeType.FONT_BODY)
	_window_close_button = close_button
	close_button.custom_minimum_size = Vector2(170.0, 50.0)
	close_button.pressed.connect(close_window_view)
	footer.add_child(close_button)


func build_training_mode() -> void:
	training = TrainingType.new()
	training.name = "TrainingMode"
	training.z_index = 80
	training.visible = false
	training.sfx = _host.sfx
	training.closed.connect(on_training_closed)
	training.checklist_completed.connect(func() -> void: _host.training_completed.emit())
	_host.add_child(training)


## 玄关纸箱是家的第一个非功能互动：只讲一小段生活，不接任务、不弹奖励。
func build_boxes_overlay() -> void:
	boxes_overlay = Control.new()
	boxes_overlay.name = "PetBoxesOverlay"
	boxes_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boxes_overlay.visible = false
	boxes_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	boxes_overlay.z_index = 100
	_host.add_child(boxes_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.06, 0.08, 0.58)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boxes_overlay.add_child(dim)

	var sheet_data := ThemeType.make_sheet(Vector2(820.0, 380.0), 28.0)
	var shell: Control = sheet_data["shell"]
	shell.anchor_left = 0.5
	shell.anchor_top = 0.5
	shell.anchor_right = 0.5
	shell.anchor_bottom = 0.5
	shell.offset_left = -410.0
	shell.offset_top = -190.0
	shell.offset_right = 410.0
	shell.offset_bottom = 190.0
	boxes_overlay.add_child(shell)
	var content: VBoxContainer = sheet_data["content"]
	_boxes_header_rain = ThemeType.make_page_header(
		"ENTRY  ·  待送的纸箱", "玄关还没空下来",
		"雨声隔着一层纸箱，听起来闷闷的。", "SMALL THINGS", "mint")
	content.add_child(_boxes_header_rain)
	_boxes_header_clear = ThemeType.make_page_header(
		"ENTRY  ·  雨停后的玄关", "趁着晴天出门吧",
		"06:12 的晨光顺着门缝照在纸箱边，晕开的标签晒干了。", "MORNING", "gold")
	_boxes_header_clear.visible = false
	content.add_child(_boxes_header_clear)
	var body := ThemeType.make_label(
		"两只纸箱靠着墙，一只垫着洗得发白的旧毯子。标签上的名字被雨气晕开了，米卡把它们往里挪了挪，免得挡住门。\n\n等她回来，就送它们去医院。",
		ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	_boxes_body = body
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	content.add_child(footer)
	var hint := ThemeType.make_label("E / Esc 回到房间", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(hint)
	var close_button := ThemeType.make_button("回到房间", "mint", ThemeType.FONT_BODY)
	_boxes_close_button = close_button
	close_button.custom_minimum_size = Vector2(170.0, 50.0)
	close_button.pressed.connect(close_boxes_view)
	footer.add_child(close_button)


func set_morning_clear(cleared: bool) -> void:
	_morning_clear = cleared
	if _window_rain_bg != null:
		_window_rain_bg.visible = not cleared
	if _window_sunny_bg != null:
		_window_sunny_bg.visible = cleared
		_window_sunny_bg.queue_redraw()
	if _window_tint != null:
		_window_tint.color = Color(1.0, 0.94, 0.80, 0.08) if cleared else Color(0.02, 0.08, 0.12, 0.28)
	if _window_header_rain != null:
		_window_header_rain.visible = not cleared
	if _window_header_clear != null:
		_window_header_clear.visible = cleared
	if _window_body != null:
		if cleared:
			_window_body.text = "卡在 22:00 的夜晚终于走到了清晨。楼下醒来的人推开窗看晴空，没有一张脸是一样的。今天，没有人需要被修好。"
		else:
			_window_body.text = "窗外的城市没有睡。米卡把手贴在玻璃上，听见雨点轻轻敲着窗框。她可以在这里停一会儿，再决定下一站。"
	if _replay_ending_button != null:
		_replay_ending_button.visible = cleared
	if _boxes_header_rain != null:
		_boxes_header_rain.visible = not cleared
	if _boxes_header_clear != null:
		_boxes_header_clear.visible = cleared
	if _boxes_body != null:
		if cleared:
			_boxes_body.text = "漫长的雨季终于过去，旧毯子被晨光晒得暖洋洋的。米卡蹲下来拍了拍纸箱，准备趁着好天气出门——这一次不是去修梦境机器，只是去迎接一个普通的早晨。"
		else:
			_boxes_body.text = "两只纸箱靠着墙，一只垫着洗得发白的旧毯子。标签上的名字被雨气晕开了，米卡把它们往里挪了挪，免得挡住门。\n\n等她回来，就送它们去医院。"


func _on_replay_ending_pressed() -> void:
	close_window_view()
	_host.replay_ending_pressed.emit()


func open_window_view() -> void:
	modal_open = true
	window_overlay.visible = true
	_host._set_actor_idle()
	if _morning_clear and _replay_ending_button != null and _replay_ending_button.is_inside_tree():
		_replay_ending_button.grab_focus()
	elif _window_close_button != null and _window_close_button.is_inside_tree():
		_window_close_button.grab_focus()


func open_boxes_view() -> void:
	modal_open = true
	boxes_overlay.visible = true
	_host._set_actor_idle()
	if _boxes_close_button != null and _boxes_close_button.is_inside_tree():
		_boxes_close_button.grab_focus()


func close_boxes_view() -> void:
	boxes_overlay.visible = false
	modal_open = false
	_host._update_prompt()
	if _host != null and _host.is_inside_tree():
		_host.focus_first()


func close_window_view() -> void:
	window_overlay.visible = false
	modal_open = false
	_host._update_prompt()
	if _host != null and _host.is_inside_tree():
		_host.focus_first()


func open_training() -> void:
	if training == null or training.is_active():
		return
	modal_open = true
	if _host._hud != null:
		_host._hud.set_training_hidden(true)
	_host._set_actor_idle()
	var hero_anchor: Node2D = _host._hero_anchor
	hero_anchor.visible = false
	var dummy: Node2D = _host._props.get("TrainingDummy")
	if dummy != null:
		dummy.visible = false
	var host_size: Vector2 = _host.size
	var ground_y: float = _host._ground_y
	var margin: float = _host.HERO_MARGIN
	training.open(ground_y, host_size.x * 0.48, margin, host_size.x - margin)


func on_training_closed() -> void:
	modal_open = false
	if _host._hud != null:
		_host._hud.set_training_hidden(false)
	var hero_anchor: Node2D = _host._hero_anchor
	if hero_anchor != null:
		hero_anchor.visible = true
	var dummy: Node2D = _host._props.get("TrainingDummy")
	if dummy != null:
		dummy.visible = true
	if _host._hud != null:
		_host._hud.active_station = "__FORCE_REFRESH__"
	_host._update_prompt()


func is_training_active() -> bool:
	return training != null and training.is_active()


## 交给 main_v2：Esc 先关掉大厅里的局部浮层，再轮到全局设置。
func handle_cancel() -> bool:
	if boxes_overlay != null and boxes_overlay.visible:
		close_boxes_view()
		return true
	if window_overlay != null and window_overlay.visible:
		close_window_view()
		return true
	if is_training_active():
		training.close()
		return true
	return false


func close_overlays() -> void:
	if boxes_overlay != null:
		boxes_overlay.visible = false
	if window_overlay != null:
		window_overlay.visible = false
	if is_training_active():
		training.close()
	if _host != null and _host._hud != null:
		_host._hud.set_training_hidden(false)
	modal_open = false


## 06:12 通关后推窗晴空底景（Pop-Noir 粉青奶油金破晓天际 + 退散云层 + 晨光新京城剪影）。
class HomeSunnyWindowBackdrop:
	extends Control

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 2.0 or h <= 2.0:
			return
		draw_rect(Rect2(0.0, 0.0, w, h * 0.34), Color("#7ebad0"))
		draw_rect(Rect2(0.0, h * 0.34, w, h * 0.24), Color("#a8d6dc"))
		draw_rect(Rect2(0.0, h * 0.58, w, h * 0.16), Color("#f6d28b"))
		draw_rect(Rect2(0.0, h * 0.74, w, h * 0.26), Color("#2c3858"))

		var sun_c := Vector2(w * 0.68, h * 0.43)
		draw_circle(sun_c, h * 0.28, Color(1.0, 0.96, 0.88, 0.22))
		draw_circle(sun_c, h * 0.16, Color(1.0, 0.96, 0.88, 0.42))
		draw_circle(sun_c, h * 0.085, Color("#fff8e8"))

		var ray_a := PackedVector2Array([
			sun_c + Vector2(-24.0, 0.0),
			sun_c + Vector2(24.0, 0.0),
			Vector2(w * 0.42, h),
			Vector2(w * 0.14, h),
		])
		draw_colored_polygon(ray_a, Color(1.0, 0.96, 0.86, 0.14))
		var ray_b := PackedVector2Array([
			sun_c + Vector2(-18.0, 0.0),
			sun_c + Vector2(30.0, 0.0),
			Vector2(w * 0.94, h),
			Vector2(w * 0.62, h),
		])
		draw_colored_polygon(ray_b, Color(1.0, 0.95, 0.82, 0.12))

		# 左右退散的群青云边与暖杏亮缘
		var cloud_l := PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(w * 0.26, 0.0),
			Vector2(w * 0.18, h * 0.17), Vector2(0.0, h * 0.23),
		])
		draw_colored_polygon(cloud_l, Color(0.20, 0.28, 0.50, 0.82))
		draw_line(Vector2(w * 0.26, 0.0), Vector2(w * 0.18, h * 0.17), Color("#f4976c"), 4.0)
		draw_line(Vector2(w * 0.18, h * 0.17), Vector2(0.0, h * 0.23), Color("#f4976c"), 4.0)

		var cloud_r := PackedVector2Array([
			Vector2(w * 0.78, 0.0), Vector2(w, 0.0),
			Vector2(w, h * 0.21), Vector2(w * 0.85, h * 0.15),
		])
		draw_colored_polygon(cloud_r, Color(0.20, 0.28, 0.50, 0.82))
		draw_line(Vector2(w * 0.78, 0.0), Vector2(w * 0.85, h * 0.15), Color("#f4976c"), 4.0)
		draw_line(Vector2(w * 0.85, h * 0.15), Vector2(w, h * 0.21), Color("#f4976c"), 4.0)

		# 晨光中的新京城远景楼群与金色受光切边
		var horizon_y := h * 0.74
		var towers: Array[Vector3] = [
			Vector3(0.05, 0.08, 0.24), Vector3(0.14, 0.10, 0.31),
			Vector3(0.26, 0.09, 0.21), Vector3(0.37, 0.11, 0.27),
			Vector3(0.50, 0.08, 0.20), Vector3(0.60, 0.09, 0.25),
			Vector3(0.72, 0.11, 0.34), Vector3(0.85, 0.12, 0.29),
		]
		for spec: Vector3 in towers:
			var bx: float = w * spec.x
			var bw: float = w * spec.y
			var bh: float = h * spec.z
			var by: float = horizon_y - bh
			draw_rect(Rect2(bx, by, bw, bh), Color("#46587e"))
			if bx + bw * 0.5 < sun_c.x:
				draw_rect(Rect2(bx + bw - 8.0, by, 8.0, bh), Color(0.96, 0.76, 0.48, 0.82))
			else:
				draw_rect(Rect2(bx, by, 8.0, bh), Color(0.98, 0.84, 0.56, 0.84))
