class_name LuckyStartupIntro
extends Control
## 启动动画（docs/026 §1）。
##
## 玩家自己的游戏，没有厂商 Logo —— 放一段自己的动画。
## 正式动画资源还没出，这里先用一个占位：黑底 → 标题纸牌淡入 → 淡出。
##
## 正式帧序列通过 res://assets/art/ui_intro/intro.json 接入；
## 清单不存在或帧为空时，继续播放内置标题卡。外层调用方式不变。

signal finished()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const StitchType = preload("res://scripts/ui/journal_stitch_overlay.gd")
const TapeType = preload("res://scripts/ui/journal_tape.gd")
const INTRO_DIR := "res://assets/art/ui_intro"
const INTRO_MANIFEST_PATH := "res://assets/art/ui_intro/intro.json"
const ART_FADE_IN := 0.22
const ART_FADE_OUT := 0.32

## 占位时长（秒）。正式动画到位后这个值就不用了。
const PLACEHOLDER_DURATION := 2.35

var _plate: PanelContainer = null
var _plate_decor: Control = null
var _art: TextureRect = null
var _video_holder: AspectRatioContainer = null
var _video_player: VideoStreamPlayer = null
var _video_stream: VideoStream = null
var _intro_frames: Array[Texture2D] = []
var _intro_fps := 12.0
var _playing := false
var _active_tween: Tween = null
var _touch_skip_guard_until_ms := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 启动页必须完整盖住菜单背景，不受同级 Control 的绘制顺序影响。
	z_index = 20
	_build()


func _build() -> void:
	theme = ThemeType.build_theme()
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = ThemeType.COLOR_INK_DEEP
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var field := ColorRect.new()
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	field.color = Color(0.10, 0.30, 0.36, 0.28)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(field)

	var vignette_top := ColorRect.new()
	vignette_top.anchor_right = 1.0
	vignette_top.offset_bottom = 140.0
	vignette_top.color = Color(0.01, 0.03, 0.04, 0.48)
	vignette_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette_top)
	var vignette_bottom := ColorRect.new()
	vignette_bottom.anchor_top = 1.0
	vignette_bottom.anchor_right = 1.0
	vignette_bottom.anchor_bottom = 1.0
	vignette_bottom.offset_top = -160.0
	vignette_bottom.color = Color(0.01, 0.03, 0.04, 0.52)
	vignette_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette_bottom)

	_art = TextureRect.new()
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.visible = false
	add_child(_art)

	# 16:9 容器承载流畅动漫 OP 视频，配合线性过滤避免被项目默认 Nearest 像素采样拉出锯齿。
	_video_holder = AspectRatioContainer.new()
	_video_holder.name = "IntroVideoHolder"
	_video_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_holder.ratio = 16.0 / 9.0
	_video_holder.stretch_mode = AspectRatioContainer.STRETCH_FIT
	_video_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_holder.visible = false
	add_child(_video_holder)

	_video_player = VideoStreamPlayer.new()
	_video_player.name = "IntroVideoPlayer"
	_video_player.expand = true
	_video_player.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if AudioServer.get_bus_index("BGM") >= 0:
		_video_player.bus = "BGM"
	_video_player.finished.connect(_on_video_finished)
	_video_holder.add_child(_video_player)

	_intro_frames = _load_intro_frames()

	_plate = PanelContainer.new()
	_plate.name = "IntroPlate"
	_plate.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 30.0))
	_plate.anchor_left = 0.5
	_plate.anchor_top = 0.5
	_plate.anchor_right = 0.5
	_plate.anchor_bottom = 0.5
	_plate.offset_left = -390.0
	_plate.offset_top = -205.0
	_plate.offset_right = 390.0
	_plate.offset_bottom = 205.0
	add_child(_plate)

	var decor := Control.new()
	_plate_decor = decor
	decor.name = "PlateDecor"
	decor.anchor_left = 0.5
	decor.anchor_top = 0.5
	decor.anchor_right = 0.5
	decor.anchor_bottom = 0.5
	decor.offset_left = -390.0
	decor.offset_top = -205.0
	decor.offset_right = 390.0
	decor.offset_bottom = 205.0
	decor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(decor)

	var stitch := StitchType.new()
	stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stitch.stitch_color = ThemeType.COLOR_THREAD
	stitch.inset = 15.0
	stitch.corner_radius = 28.0
	stitch.dash_length = 13.0
	stitch.gap_length = 8.0
	stitch.stitch_width = 2.4
	decor.add_child(stitch)
	var left_tape := TapeType.new()
	left_tape.position = Vector2(-18.0, -17.0)
	left_tape.size = Vector2(164.0, 42.0)
	left_tape.rotation_degrees = -13.0
	decor.add_child(left_tape)
	var right_tape := TapeType.new()
	right_tape.anchor_left = 1.0
	right_tape.anchor_right = 1.0
	right_tape.offset_left = -150.0
	right_tape.offset_top = -13.0
	right_tape.offset_right = 0.0
	right_tape.offset_bottom = 29.0
	right_tape.rotation_degrees = 9.0
	decor.add_child(right_tape)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_bottom", 26)
	_plate.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)

	var year_lbl := ThemeType.make_label("2079",
		ThemeType.FONT_BODY, ThemeType.COLOR_MUTED)
	year_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(year_lbl)

	var logo := ThemeType.make_logo(300.0)
	logo.name = "IntroLogo"
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(logo)

	var rule := HSeparator.new()
	rule.custom_minimum_size = Vector2(0.0, 10.0)
	column.add_child(rule)
	var hint_panel := PanelContainer.new()
	hint_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hint_panel.add_theme_stylebox_override("panel",
		ThemeType.badge_style("mint", 10.0))
	column.add_child(hint_panel)
	var hint := ThemeType.make_label("按任意键 · 翻开手帐", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_INK)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_panel.add_child(hint)


func _load_intro_frames() -> Array[Texture2D]:
	var result: Array[Texture2D] = []
	var file := FileAccess.open(INTRO_MANIFEST_PATH, FileAccess.READ)
	if file == null:
		return result
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("启动动画清单不是有效 JSON 对象")
		return result
	var manifest: Dictionary = parsed
	var raw_video := String(manifest.get("video", "")).strip_edges()
	if not raw_video.is_empty():
		var video_path := raw_video
		if not raw_video.begins_with("res://") and not raw_video.begins_with("user://"):
			video_path = INTRO_DIR.path_join(raw_video)
		_video_stream = _load_video_stream(video_path)
	_intro_fps = clampf(float(manifest.get("fps", 12.0)), 1.0, 60.0)
	var entries: Variant = manifest.get("frames", [])
	if typeof(entries) != TYPE_ARRAY:
		push_warning("启动动画清单缺少 frames 数组")
		return result
	for entry in entries:
		var raw_path := String(entry)
		var path := raw_path
		if not raw_path.begins_with("res://") and not raw_path.begins_with("user://"):
			path = INTRO_DIR.path_join(raw_path)
		var texture := _load_texture(path)
		if texture != null:
			result.append(texture)
		else:
			push_warning("启动动画帧不存在或无法读取：%s" % path)
	return result


func _load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var imported := ResourceLoader.load(path) as Texture2D
		if imported != null:
			return imported
	if not FileAccess.file_exists(path):
		return null
	# Web .pck 虚拟文件系统下 globalize_path 不指向真实文件，优先从字节流解码。
	var bytes := FileAccess.get_file_as_bytes(path)
	if not bytes.is_empty():
		var buf_img := Image.new()
		var ext := path.get_extension().to_lower()
		var err := buf_img.load_webp_from_buffer(bytes) if ext == "webp" \
			else (buf_img.load_jpg_from_buffer(bytes) if (ext == "jpg" or ext == "jpeg") \
			else buf_img.load_png_from_buffer(bytes))
		if err == OK and not buf_img.is_empty():
			return ImageTexture.create_from_image(buf_img)
	if OS.has_feature("web"):
		return null
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		var global_path := ProjectSettings.globalize_path(path)
		if global_path != path:
			image = Image.load_from_file(global_path)
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


func _load_video_stream(path: String) -> VideoStream:
	if ResourceLoader.exists(path):
		var imported := ResourceLoader.load(path) as VideoStream
		if imported != null:
			return imported
	var has_virtual := FileAccess.file_exists(path)
	var global_check := "" if OS.has_feature("web") else ProjectSettings.globalize_path(path)
	var has_global := (not global_check.is_empty()) and global_check != path and FileAccess.file_exists(global_check)
	if not has_virtual and not has_global:
		# Web 瘦身包会刻意裁剪 .ogv 以节省移动流量，缺片时静默回退内置标题卡，不刷控制台警告。
		if not OS.has_feature("web"):
			push_warning("启动动画视频不存在：%s" % path)
		return null
	var theora := VideoStreamTheora.new()
	# 导出包内 .ogv 打包在 .pck（res://）里，优先使用 res:// 虚拟路径确保发给朋友也能播放 OP。
	theora.file = path if has_virtual else global_check
	return theora


## 优先播放 OP 视频，其次正式帧序列；均未配置时回退内置占位动画。三种模式都会发 finished。
func play() -> void:
	if _playing:
		return
	_playing = true
	visible = true
	modulate.a = 0.0
	if _video_stream != null:
		_plate.visible = false
		if _plate_decor != null:
			_plate_decor.visible = false
		_art.visible = false
		_video_holder.visible = true
		_play_video_sequence()
		return
	if not _intro_frames.is_empty():
		_plate.visible = false
		if _plate_decor != null:
			_plate_decor.visible = false
		_video_holder.visible = false
		_art.visible = true
		_play_art_sequence()
		return
	_play_placeholder_sequence()


func _exit_tree() -> void:
	_kill_active_tween()
	if _video_player != null and _video_player.is_playing():
		_video_player.stop()


func _kill_active_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null


func _play_placeholder_sequence() -> void:
	_plate.visible = true
	if _plate_decor != null:
		_plate_decor.visible = true
	_video_holder.visible = false
	_art.visible = false
	_kill_active_tween()
	var tween := create_tween()
	_active_tween = tween
	tween.tween_property(self, "modulate:a", 1.0, 0.40)
	tween.tween_interval(PLACEHOLDER_DURATION)
	tween.tween_property(self, "modulate:a", 0.0, 0.52)
	tween.tween_callback(_finish)


func _play_video_sequence() -> void:
	_video_player.stream = _video_stream
	_video_player.play()
	if not _video_player.is_playing():
		# 浏览器端若 .ogv 解码失败或流不可读，立刻切回帧序列/内置标题卡，绝不黑屏卡死。
		_video_holder.visible = false
		if not _intro_frames.is_empty():
			_art.visible = true
			_play_art_sequence()
		else:
			_play_placeholder_sequence()
		return
	_kill_active_tween()
	var fade_in := create_tween()
	_active_tween = fade_in
	fade_in.tween_property(self, "modulate:a", 1.0, 0.14)


func _on_video_finished() -> void:
	if not _playing:
		return
	_finish()


func _play_art_sequence() -> void:
	_kill_active_tween()
	var fade_in := create_tween()
	_active_tween = fade_in
	fade_in.tween_property(self, "modulate:a", 1.0, ART_FADE_IN)
	await fade_in.finished
	if not _playing or not is_inside_tree():
		return
	var frame_time := 1.0 / _intro_fps
	for texture in _intro_frames:
		if not _playing or not is_inside_tree():
			return
		_art.texture = texture
		var tree := get_tree()
		if tree == null:
			return
		await tree.create_timer(frame_time).timeout
	if not _playing or not is_inside_tree():
		return
	_kill_active_tween()
	var fade_out := create_tween()
	_active_tween = fade_out
	fade_out.tween_property(self, "modulate:a", 0.0, ART_FADE_OUT)
	await fade_out.finished
	if _playing and is_inside_tree():
		_finish()


func _finish() -> void:
	if not _playing:
		return
	_playing = false
	_kill_active_tween()
	visible = false
	if _video_player != null and _video_player.is_playing():
		_video_player.stop()
	if _video_holder != null:
		_video_holder.visible = false
	if _plate != null:
		_plate.visible = false
	if _plate_decor != null:
		_plate_decor.visible = false
	if _art != null:
		_art.visible = false
	finished.emit()


func has_video_stream() -> bool:
	return _video_stream != null


func loaded_frame_count() -> int:
	return _intro_frames.size()


## 任意键 / 点击 / 触屏跳过。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var guard_mouse := event as InputEventMouseButton
		# 触屏跳过后吞掉同一帧由 Godot 合成的模拟鼠标点击，防止误穿透点中下层主菜单按钮。
		if guard_mouse.device == InputEvent.DEVICE_ID_EMULATION \
				and Time.get_ticks_msec() <= _touch_skip_guard_until_ms:
			get_viewport().set_input_as_handled()
			return
	if not _playing:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touch_skip_guard_until_ms = Time.get_ticks_msec() + 260
			_finish()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key := event as InputEventKey
		# 忽略系统修饰键与截图功能键，防止切屏/截屏意外跳过开场 OP。
		if key.pressed and not key.echo and not (key.keycode in [
			KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK,
			KEY_F11, KEY_F12, KEY_PRINT,
		]):
			_finish()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed:
			_finish()
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		var joy := event as InputEventJoypadButton
		if joy.pressed:
			_finish()
			get_viewport().set_input_as_handled()
