class_name LuckyPostLevelAnimPanel
extends Control
## 关后无配音过场插页：胜利 → 插页（可跳过）→ 结算。
##
## 默认配置为第 1 关后 10 秒插页（保持原有 SHOTS / ART_DIR / TOTAL_DURATION 常量兼容），
## 同时可通过 configure_sequence("boss99_memory") 切换为第 9 关后 15.5 秒混合破壁版《第 99 号病房》
## （优先播放无字底片 .ogv + 原生高分矢量字幕牌面叠层；无视频流时自动回退内置混合破壁矢量动态舞台）。
## 全程无配音，只有屏幕文字与专属八音盒破壁音轨 / 可选 BGM。

signal finished()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")

const SEQUENCE_LEVEL1_OUTRO := "level1_outro"
const SEQUENCE_BOSS99_MEMORY := "boss99_memory"

const TOTAL_DURATION := 10.0
const ART_DIR := "res://assets/art/anim/level1_outro/"

const BOSS99_TOTAL_DURATION := 15.5
const BOSS99_ART_DIR := "res://assets/art/anim/boss99_memory/"
const BOSS99_PRIMARY_VIDEO_PATH := "res://assets/art/anim/boss99_memory/boss99_memory.ogv"
const BOSS99_CANDIDATE_VIDEO_PATHS := [
	"res://review/boss99_memory_veo_2026-12-18/boss99_memory_notext_v1.ogv",
]

## 分镜表：与 docs/剧情分镜_第一关后动画_2026-12-11.md 一一对应。
## image / duration / caption（屏幕文字）/ signs（画面内牌面）/ tint（暗化）/ camera。
const SHOTS := [
	{
		"id": "city_night",
		"image": "shot_a_city.png",
		"duration": 2.0,
		"caption": "",
		"signs": [],
		"corner": "",
		"tint": Color(1, 1, 1, 1),
		"zoom_from": 1.03, "zoom_to": 1.11,
		"pan_from": Vector2(0, 0), "pan_to": Vector2(-22, -12),
	},
	{
		"id": "metro_gate",
		"image": "shot_b_metro.png",
		"duration": 1.8,
		"caption": "18:00 新京城下班",
		"signs": [],
		"corner": "",
		"tint": Color(1, 1, 1, 1),
		"zoom_from": 1.06, "zoom_to": 1.0,
		"pan_from": Vector2(30, 0), "pan_to": Vector2(-26, 6),
	},
	{
		"id": "city_dark",
		"image": "shot_a_city.png",
		"duration": 2.2,
		"caption": "22:00 全城入睡",
		"signs": [],
		"corner": "",
		"tint": Color(0.42, 0.48, 0.62, 1),
		"zoom_from": 1.12, "zoom_to": 1.02,
		"pan_from": Vector2(0, -14), "pan_to": Vector2(0, 10),
	},
	{
		"id": "dream_bubbles",
		"image": "shot_c_room.png",
		"duration": 2.2,
		"caption": "快乐被装进统一大小的盒子",
		"signs": [],
		"corner": "",
		"tint": Color(1, 1, 1, 1),
		"zoom_from": 1.0, "zoom_to": 1.08,
		"pan_from": Vector2(0, 8), "pan_to": Vector2(-14, -6),
	},
	{
		"id": "empty_street",
		"image": "shot_d_street.png",
		"duration": 1.8,
		"caption": "",
		"signs": [
			{"text": "伏特克斯城 · 幸福指数世界第一",
				"rect": Rect2(0.5, 0.16, 0.38, 0.12), "kind": "sign"},
		],
		"corner": "层 01 · 梦境人口 0",
		"tint": Color(0.92, 0.95, 1.0, 1),
		"zoom_from": 1.14, "zoom_to": 1.0,
		"pan_from": Vector2(0, -18), "pan_to": Vector2(0, 6),
	},
]

## 第 9 关胜利后《第 99 号病房》混合破壁 15.5s 演出（4 镜长镜头底片 × 6 段原生字幕/牌面节拍点）：
## 0.0–3.6s 镜1水彩空廊冷餐 → 3.6–7.8s 镜2雨窗一镜下摇移焦方盒画（上下两拍字幕）→
## 7.8–11.5s 镜3雨滴泪痕与红灯偏执擦除 → 11.5–15.5s 镜4 22:00卡带撕纸破壁转 Pop-Noir 全城主脑呼吸。
const BOSS99_SHOTS := [
	{
		"id": "corridor_shadow",
		"image": "shot_1_corridor.png",
		"duration": 3.6,
		"caption": "",
		"caption_style": "default",
		"signs": [
			{"text": "099 陪护室",
				"rect": Rect2(0.228, 0.305, 0.118, 0.082), "kind": "plaque"},
		],
		"corner": "阿卡汉姆 · 唯一受赞助病房",
		"corner_style": "default",
		"flash_red": false,
		"tint": Color(1, 1, 1, 1),
		"zoom_from": 1.00, "zoom_to": 1.08,
		"pan_from": Vector2(0, 0), "pan_to": Vector2(-12, -6),
	},
	{
		"id": "secondhand_world",
		"image": "shot_2_window.png",
		"duration": 2.05,
		"caption": "他从没出过这扇门\n只能用旧书和窗外的雨，拼凑外面的世界",
		"caption_style": "default",
		"signs": [],
		"corner": "",
		"corner_style": "default",
		"flash_red": false,
		"tint": Color(1, 1, 1, 1),
		"zoom_from": 1.04, "zoom_to": 1.04,
		"pan_from": Vector2(18, 0), "pan_to": Vector2(-18, 0),
	},
	{
		"id": "smiley_boxes",
		"image": "shot_3_boxes.png",
		"duration": 2.15,
		"caption": "他画了一座城\n城里的每个盒子里，都在笑",
		"caption_style": "default",
		"signs": [],
		"corner": "",
		"corner_style": "default",
		"flash_red": false,
		"tint": Color(1, 1, 1, 1),
		"zoom_from": 1.02, "zoom_to": 1.10,
		"pan_from": Vector2(6, 4), "pan_to": Vector2(-18, -14),
	},
	{
		"id": "erase_tears",
		"image": "shot_4_erase.png",
		"duration": 3.7,
		"caption": "不哭了。只要一直快乐，就不会有人离开",
		"caption_style": "broadcast",
		"signs": [],
		"corner": "[难过 = 离开 · 已擦除]",
		"corner_style": "seep",
		"flash_red": true,
		"tint": Color(1.0, 0.94, 0.95, 1),
		"zoom_from": 1.03, "zoom_to": 1.11,
		"pan_from": Vector2(0, 4), "pan_to": Vector2(-10, -8),
	},
	{
		"id": "memory_loop",
		"image": "shot_5_loop.png",
		"duration": 1.6,
		"caption": "",
		"caption_style": "default",
		"signs": [
			{"text": "22:00",
				"rect": Rect2(0.575, 0.135, 0.095, 0.068), "kind": "clock"},
		],
		"corner": "",
		"corner_style": "default",
		"flash_red": false,
		"tint": Color(0.92, 0.96, 1.0, 1),
		"zoom_from": 1.10, "zoom_to": 1.02,
		"pan_from": Vector2(-10, -8), "pan_to": Vector2(8, 6),
	},
	{
		"id": "mastermind_pulse",
		"image": "shot_6_mastermind.png",
		"duration": 2.4,
		"caption": "我把最好的梦都借给你……别醒过来。",
		"caption_style": "handwriting_99",
		"signs": [],
		"corner": "[检测到唯一未入梦者：维修师米卡]",
		"corner_style": "system",
		"flash_red": false,
		"tint": Color(1, 1, 1, 1),
		"zoom_from": 1.12, "zoom_to": 1.00,
		"pan_from": Vector2(-14, 10), "pan_to": Vector2(10, -8),
	},
]

var _sequence_id := SEQUENCE_LEVEL1_OUTRO
var _active_shots: Array = SHOTS
var _active_art_dir := ART_DIR
var _active_duration := TOTAL_DURATION

var _playing := false
var _finished := false
var _time := 0.0
var _startup_wait_elapsed := 0.0
var _shot_index := -1
var _shot_start := 0.0
var _resolved_video_path := ""
var _touch_skip_guard_until_ms := 0
var _last_bg_tap_ms := -10000

var _backdrop: ColorRect = null
var _stage: Control = null
var _cam: Control = null
var _image: TextureRect = null
var _video_aspect: AspectRatioContainer = null
var _video_stage: Control = null
var _boss99_fallback: Boss99HybridFallbackCanvas = null
var _video_player: VideoStreamPlayer = null
var _video_stream: VideoStream = null
var _red_flash_overlay: ColorRect = null
var _overlay: Control = null
var _caption: Label = null
var _corner_pill: PanelContainer = null
var _corner: Label = null
var _sign_nodes: Array[Control] = []
var _progress_bg: ColorRect = null
var _progress_fill: ColorRect = null
var _skip_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	resized.connect(_sync_overlay_rect)
	if _video_stage != null:
		_video_stage.resized.connect(_sync_overlay_rect)
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or (what == NOTIFICATION_VISIBILITY_CHANGED and not visible):
		if _video_player != null:
			_video_player.paused = false
			if _video_player.is_playing():
				_video_player.stop()


func _build() -> void:
	theme = ThemeType.build_theme()
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color("#05090c")
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	_stage = Control.new()
	_stage.name = "Stage"
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	# 运镜层：底图放在 cam 里，按缩放与位移手动摆放，父级裁切出画幅。
	_cam = Control.new()
	_cam.name = "Camera"
	_cam.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cam.clip_contents = true
	_cam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_cam)

	_image = TextureRect.new()
	_image.name = "ShotImage"
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cam.add_child(_image)

	# 第 9 关《第 99 号病房》混合破壁 16:9 视频与矢量兜底舞台（无字 .ogv 底片优先，上面叠排原生高分字幕牌面）
	_video_aspect = AspectRatioContainer.new()
	_video_aspect.name = "VideoAspect16x9"
	_video_aspect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_aspect.ratio = 16.0 / 9.0
	_video_aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	_video_aspect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_aspect.visible = false
	_stage.add_child(_video_aspect)

	_video_stage = Control.new()
	_video_stage.name = "VideoStage"
	_video_stage.clip_contents = true
	_video_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_aspect.add_child(_video_stage)

	_boss99_fallback = Boss99HybridFallbackCanvas.new()
	_boss99_fallback.name = "Boss99HybridFallback"
	_boss99_fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss99_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_stage.add_child(_boss99_fallback)

	_video_player = VideoStreamPlayer.new()
	_video_player.name = "Boss99VideoPlayer"
	_video_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_player.expand = true
	_video_player.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if AudioServer.get_bus_index("BGM") >= 0:
		_video_player.bus = "BGM"
	_video_stage.add_child(_video_player)

	# 镜 4 走廊顶灯暗红广播微闪层：只做低对比暗红呼吸，避免刺眼白闪。
	_red_flash_overlay = ColorRect.new()
	_red_flash_overlay.name = "RedFlashOverlay"
	_red_flash_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_red_flash_overlay.color = Color(0.68, 0.14, 0.21, 0.0)
	_red_flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_red_flash_overlay)

	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_overlay)

	_caption = ThemeType.make_label("", ThemeType.FONT_HEAD, ThemeType.COLOR_CREAM_LIGHT)
	_caption.name = "Caption"
	_caption.anchor_left = 0.0
	_caption.anchor_top = 1.0
	_caption.anchor_right = 0.8
	_caption.anchor_bottom = 1.0
	_caption.offset_left = 54.0
	_caption.offset_top = -128.0
	_caption.offset_right = -40.0
	_caption.offset_bottom = -38.0
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_caption.add_theme_color_override("font_outline_color", Color("#0e1224"))
	_caption.add_theme_constant_override("outline_size", 6)
	_caption.add_theme_color_override("font_shadow_color", Color(0.055, 0.071, 0.141, 0.88))
	_caption.add_theme_constant_override("shadow_offset_x", 2)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_caption.add_theme_constant_override("shadow_outline_size", 4)
	_overlay.add_child(_caption)

	_corner_pill = PanelContainer.new()
	_corner_pill.name = "CornerPill"
	_corner_pill.anchor_left = 1.0
	_corner_pill.anchor_top = 0.0
	_corner_pill.anchor_right = 1.0
	_corner_pill.anchor_bottom = 0.0
	_corner_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_corner_pill.offset_left = -40.0
	_corner_pill.offset_top = 28.0
	_corner_pill.offset_right = -40.0
	_corner_pill.offset_bottom = 60.0
	_corner_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = Color(0.055, 0.082, 0.135, 0.76)
	pill_style.border_color = Color(0.92, 0.88, 0.78, 0.38)
	pill_style.set_border_width_all(1)
	pill_style.set_corner_radius_all(6)
	pill_style.content_margin_left = 12.0
	pill_style.content_margin_right = 12.0
	pill_style.content_margin_top = 4.0
	pill_style.content_margin_bottom = 4.0
	_corner_pill.add_theme_stylebox_override("panel", pill_style)
	_corner_pill.visible = false
	_overlay.add_child(_corner_pill)

	_corner = ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_CREAM_LIGHT)
	_corner.name = "CornerNote"
	_corner.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_corner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_corner_pill.add_child(_corner)

	var progress_row := Control.new()
	progress_row.name = "Progress"
	progress_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	progress_row.offset_top = -8.0
	progress_row.offset_bottom = -4.0
	progress_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(progress_row)

	_progress_bg = ColorRect.new()
	_progress_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_progress_bg.color = Color(1, 1, 1, 0.14)
	_progress_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_row.add_child(_progress_bg)

	_progress_fill = ColorRect.new()
	_progress_fill.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_progress_fill.anchor_right = 0.0
	_progress_fill.color = ThemeType.COLOR_MINT
	_progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_row.add_child(_progress_fill)

	_skip_button = ThemeType.make_button("跳过", "cream", ThemeType.FONT_CAPTION)
	_skip_button.name = "SkipButton"
	_skip_button.anchor_left = 1.0
	_skip_button.anchor_top = 1.0
	_skip_button.anchor_right = 1.0
	_skip_button.anchor_bottom = 1.0
	_skip_button.offset_left = -136.0
	_skip_button.offset_top = -74.0
	_skip_button.offset_right = -40.0
	_skip_button.offset_bottom = -30.0
	_skip_button.pressed.connect(_on_skip_pressed)
	add_child(_skip_button)


func _process(delta: float) -> void:
	if not _playing or _finished:
		return
	var next_time := minf(_active_duration, _time + delta)
	if _sequence_id == SEQUENCE_BOSS99_MEMORY and _video_player != null and _video_player.visible \
			and _video_player.is_playing() and not _video_player.paused:
		var vpos := float(_video_player.stream_position)
		if vpos > 0.02:
			next_time = clampf(maxf(_time, vpos), 0.0, _active_duration)
		elif _time < 0.15 and delta < 0.5:
			_startup_wait_elapsed += delta
			if _startup_wait_elapsed < 1.0:
				next_time = minf(next_time, 0.08)
	_time = next_time
	_update_progress()
	if _boss99_fallback != null and _boss99_fallback.visible:
		_boss99_fallback.set_playback_time(_time)
	if _time >= _active_duration:
		_finish()
		return
	_advance_shots()


## 按预设名切换过场配置；默认保持 level1_outro 以兼容既有调用与测试。
func configure_sequence(sequence_id: String) -> void:
	if sequence_id == SEQUENCE_BOSS99_MEMORY:
		configure_custom(BOSS99_SHOTS, BOSS99_ART_DIR, SEQUENCE_BOSS99_MEMORY)
		return
	configure_custom(SHOTS, ART_DIR, SEQUENCE_LEVEL1_OUTRO)


## 支持直接注入任意分镜数组与资源目录，面板自身只认数据。
func configure_custom(shots: Array, art_dir: String, sequence_id: String = "custom") -> void:
	_sequence_id = sequence_id
	_active_shots = shots
	_active_art_dir = art_dir
	var sum := 0.0
	for entry in _active_shots:
		var shot: Dictionary = entry
		sum += maxf(0.01, float(shot.get("duration", 1.0)))
	_active_duration = maxf(0.01, sum)


func sequence_id() -> String:
	return _sequence_id


func active_duration() -> float:
	return _active_duration


func has_video_stream() -> bool:
	return _sequence_id == SEQUENCE_BOSS99_MEMORY and _video_stream != null


func resolved_video_path() -> String:
	return _resolved_video_path


func _resolve_boss99_video_stream() -> VideoStream:
	var paths: Array[String] = [BOSS99_PRIMARY_VIDEO_PATH]
	for cand in BOSS99_CANDIDATE_VIDEO_PATHS:
		paths.append(String(cand))
	for p: String in paths:
		var s := _load_video_stream(p)
		if s != null:
			_resolved_video_path = p
			return s
	_resolved_video_path = ""
	return null


func _load_video_stream(path: String) -> VideoStream:
	if path.is_empty():
		return null
	if ResourceLoader.exists(path):
		var imported := ResourceLoader.load(path) as VideoStream
		if imported != null:
			return imported
	var has_virtual := FileAccess.file_exists(path)
	var global_path := "" if OS.has_feature("web") else ProjectSettings.globalize_path(path)
	var has_global := (not global_path.is_empty()) and global_path != path and FileAccess.file_exists(global_path)
	if not has_virtual and not has_global:
		return null
	var theora := VideoStreamTheora.new()
	# 与 startup_intro 对齐：导出包与 Web .pck 内的 .ogv 位于 res:// 虚拟路径，优先使用 res://。
	theora.file = path if has_virtual else global_path
	return theora


func start_sequence(sequence_id: String, override_video_path: String = "") -> void:
	configure_sequence(sequence_id)
	start(override_video_path)


func start(override_video_path: String = "") -> void:
	_playing = true
	_finished = false
	_time = 0.0
	_startup_wait_elapsed = 0.0
	_shot_index = -1
	_shot_start = 0.0
	_last_bg_tap_ms = -10000
	visible = true
	_clear_signs()
	if _red_flash_overlay != null:
		_red_flash_overlay.color.a = 0.0

	if _video_player != null:
		_video_player.paused = false
		if _video_player.is_playing():
			_video_player.stop()

	if _sequence_id == SEQUENCE_BOSS99_MEMORY:
		if _backdrop != null:
			_backdrop.color = Color("#10162f")
		if _cam != null:
			_cam.visible = false
		if _video_aspect != null:
			_video_aspect.visible = true
		if override_video_path == "__FALLBACK__":
			_video_stream = null
			_resolved_video_path = ""
		elif not override_video_path.is_empty():
			_video_stream = _load_video_stream(override_video_path)
			_resolved_video_path = override_video_path if _video_stream != null else ""
		else:
			_video_stream = _resolve_boss99_video_stream()
		if _video_stream != null and _video_player != null:
			_video_player.visible = true
			if _boss99_fallback != null:
				_boss99_fallback.visible = false
			_video_player.stream = _video_stream
			_video_player.play()
			if not _video_player.is_playing():
				# Web 端若流解码失败则静默切回内置混合破壁矢量动态舞台，保证演出不断链。
				_video_stream = null
				_resolved_video_path = ""
				_video_player.visible = false
				if _boss99_fallback != null:
					_boss99_fallback.visible = true
					_boss99_fallback.set_playback_time(0.0)
		else:
			if _video_player != null:
				_video_player.visible = false
			if _boss99_fallback != null:
				_boss99_fallback.visible = true
				_boss99_fallback.set_playback_time(0.0)
	else:
		_video_stream = null
		_resolved_video_path = ""
		if _backdrop != null:
			_backdrop.color = Color("#05090c")
		if _cam != null:
			_cam.visible = true
		if _video_aspect != null:
			_video_aspect.visible = false

	_sync_overlay_rect()
	_advance_shots()
	_update_progress()


func _sync_overlay_rect() -> void:
	if _overlay == null or _stage == null:
		return
	if _sequence_id == SEQUENCE_BOSS99_MEMORY and _video_stage != null and _video_stage.size.x > 2.0 and _video_stage.size.y > 2.0:
		# 16:9 视频播放态将字幕/挂钟叠层对齐至 16:9 画面区，防止 16:10 / 21:9 屏幕出现坐标漂移。
		_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_overlay.position = _video_stage.position
		_overlay.size = _video_stage.size
	else:
		_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func seek_to_time(target_time: float) -> void:
	_time = clampf(target_time, 0.0, _active_duration)
	if _video_player != null and _video_player.visible and _video_player.is_playing():
		_video_player.paused = true
	if _boss99_fallback != null and _boss99_fallback.visible:
		_boss99_fallback.set_playback_time(_time)
	_sync_overlay_rect()
	_advance_shots()
	_update_progress()


func stop_immediately() -> void:
	_finished = true
	_playing = false
	visible = false
	if _video_player != null and _video_player.is_playing():
		_video_player.stop()
	_clear_signs()


func finish_now() -> void:
	if _finished:
		return
	_finish()


func _advance_shots() -> void:
	if _active_shots.is_empty():
		return
	var index := _shot_index_at(_time)
	if index != _shot_index:
		_shot_index = index
		_shot_start = _shot_start_at(index)
		_apply_shot(index)
	var shot_duration := maxf(float(_active_shots[_shot_index]["duration"]), 0.01)
	var ratio := (_time - _shot_start) / shot_duration
	_apply_camera(_shot_index, ratio)
	_apply_flash(_shot_index, ratio)
	_update_dynamic_signs(_shot_index, ratio)


## 当前时间落在第几段。
func _shot_index_at(time: float) -> int:
	for index in range(_active_shots.size()):
		if time < _shot_start_at(index) + float(_active_shots[index]["duration"]):
			return index
	return _active_shots.size() - 1


## 第 index 段的起始时间。
func _shot_start_at(index: int) -> float:
	var cursor := 0.0
	for i in range(mini(index, _active_shots.size())):
		cursor += float(_active_shots[i]["duration"])
	return cursor


func _apply_shot(index: int) -> void:
	var shot: Dictionary = _active_shots[index]
	var texture := _load_texture(String(shot["image"]))
	_image.texture = texture
	_image.modulate = shot["tint"]
	_caption.text = String(shot["caption"])
	_apply_caption_style(String(shot.get("caption_style", "default")))
	_corner.text = String(shot["corner"])
	if _corner_pill != null:
		_corner_pill.visible = not _corner.text.is_empty()
	_apply_corner_style(String(shot.get("corner_style", "default")))
	_clear_signs()
	_build_signs(shot["signs"])


func _apply_caption_style(style_name: String) -> void:
	if _caption == null:
		return
	var color := ThemeType.COLOR_CREAM_LIGHT
	if style_name == "broadcast":
		color = Color("#ffd6dc")
	elif style_name == "handwriting_99":
		color = Color("#baeaf0")
	_caption.add_theme_color_override("font_color", color)


func _apply_corner_style(style_name: String) -> void:
	if _corner == null:
		return
	var color := ThemeType.COLOR_CREAM_LIGHT
	if style_name == "seep":
		color = Color("#ffb3bc")
	elif style_name == "system":
		color = Color("#b8f0ec")
	_corner.add_theme_color_override("font_color", color)


func _apply_flash(index: int, ratio: float) -> void:
	if _red_flash_overlay == null:
		return
	var shot: Dictionary = _active_shots[index]
	if not bool(shot.get("flash_red", false)) or _video_stream != null:
		# 真实 .ogv 底片已内置克制的乌云压暗与画外门缝微影，不再外叠平涂红幕避免出戏
		_red_flash_overlay.color.a = 0.0
		return
	var r := clampf(ratio, 0.0, 1.0)
	var d1 := (r - 0.18) / 0.08
	var d2 := (r - 0.42) / 0.09
	var pulse := maxf(exp(-d1 * d1), exp(-d2 * d2) * 0.8)
	_red_flash_overlay.color.a = 0.12 * pulse


func _update_dynamic_signs(index: int, ratio: float) -> void:
	if _sequence_id != SEQUENCE_BOSS99_MEMORY or _sign_nodes.is_empty():
		return
	if index == 4:
		# 镜 4A (11.5–13.1s)：在 12.85s 对角撕纸破壁之前平滑淡出 22:00 挂钟签，绝不浮在红色撕裂口上。
		var t_local4 := clampf(ratio, 0.0, 1.0) * float(_active_shots[index]["duration"])
		var clock_holder := _sign_nodes[0]
		var fade_in4 := smoothstep(0.05, 0.25, t_local4)
		var fade_out4 := 1.0 - smoothstep(1.06, 1.32, t_local4)
		clock_holder.modulate.a = clampf(fade_in4 * fade_out4, 0.0, 1.0)
		return
	if index != 0:
		return
	# 真视频底片（.ogv）已用单应矩阵将 099 陪护室直接透视烘焙进左墙白板，此处隐藏平面节点防止重影/飘移；
	# 仅在无视频流矢量回退舞台（Web / 测试）下展示动态牌面。
	var holder := _sign_nodes[0]
	if _video_stream != null:
		holder.visible = false
		return
	holder.visible = true
	var t_local := clampf(ratio, 0.0, 1.0) * 3.6
	var cx := 0.289
	var cy := 0.347
	if t_local <= 0.80:
		cx = lerpf(0.289, 0.275, t_local / 0.80)
		cy = lerpf(0.347, 0.342, t_local / 0.80)
	elif t_local <= 1.60:
		var u1 := (t_local - 0.80) / 0.80
		cx = lerpf(0.275, 0.199, u1)
		cy = lerpf(0.342, 0.324, u1)
	else:
		var u2 := clampf((t_local - 1.60) / 0.95, 0.0, 1.0)
		cx = lerpf(0.199, 0.032, u2)
		cy = lerpf(0.324, 0.312, u2)
	var hw := 0.059
	var hh := 0.041
	holder.anchor_left = cx - hw
	holder.anchor_right = cx + hw
	holder.anchor_top = cy - hh
	holder.anchor_bottom = cy + hh
	var fade_in := smoothstep(0.05, 0.38, t_local)
	var fade_out := 1.0 - smoothstep(2.10, 2.52, t_local)
	holder.modulate.a = clampf(fade_in * fade_out, 0.0, 1.0)


func _apply_camera(index: int, ratio: float) -> void:
	var shot: Dictionary = _active_shots[index]
	var clamped := clampf(ratio, 0.0, 1.0)
	var eased := clamped * clamped * (3.0 - 2.0 * clamped)
	var zoom_from := float(shot["zoom_from"])
	var zoom_to := float(shot["zoom_to"])
	var zoom := lerpf(zoom_from, zoom_to, eased)
	var pan_from: Vector2 = shot["pan_from"]
	var pan_to: Vector2 = shot["pan_to"]
	var pan := pan_from.lerp(pan_to, eased)
	var cam_size := _cam.size
	if cam_size.x <= 0.0 or cam_size.y <= 0.0:
		return
	var drawn := cam_size * zoom
	_image.size = drawn
	_image.position = (cam_size - drawn) * 0.5 + pan


func _update_progress() -> void:
	if _progress_fill == null:
		return
	var ratio := clampf(_time / maxf(_active_duration, 0.01), 0.0, 1.0)
	_progress_fill.anchor_right = ratio
	_progress_fill.offset_right = 0.0


func _clear_signs() -> void:
	for node in _sign_nodes:
		node.queue_free()
	_sign_nodes.clear()


func _build_signs(signs: Array) -> void:
	for entry in signs:
		var data: Dictionary = entry
		var rect: Rect2 = data["rect"]
		var kind := String(data.get("kind", "sign"))
		var holder := PanelContainer.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.anchor_left = rect.position.x
		holder.anchor_top = rect.position.y
		holder.anchor_right = rect.position.x + rect.size.x
		holder.anchor_bottom = rect.position.y + rect.size.y
		holder.offset_left = 0.0
		holder.offset_top = 0.0
		holder.offset_right = 0.0
		holder.offset_bottom = 0.0
		var style := StyleBoxFlat.new()
		var label_color := Color("#f6dfa6")
		if kind == "plaque":
			if _video_stream != null:
				# 真视频底片已单应透视烘焙 099 陪护室字样，隐藏 Godot 平面占位标签防止飘浮重影。
				holder.visible = false
				style.bg_color = Color(0, 0, 0, 0)
				style.border_color = Color(0, 0, 0, 0)
				label_color = Color(0.18, 0.27, 0.31, 0.88)
			else:
				style.bg_color = Color(0.965, 0.953, 0.922, 0.93)
				style.border_color = Color("#9cb0b6")
				label_color = Color("#243d44")
		elif kind == "clock":
			style.bg_color = Color(0.055, 0.094, 0.125, 0.84)
			style.border_color = Color("#83c8c1")
			label_color = Color("#e0f4f2")
		else:
			style.bg_color = Color(0.04, 0.07, 0.1, 0.86)
			style.border_color = Color("#e6c06a")
		style.set_border_width_all(2)
		style.set_corner_radius_all(6)
		style.content_margin_left = 14.0
		style.content_margin_right = 14.0
		style.content_margin_top = 8.0
		style.content_margin_bottom = 8.0
		holder.add_theme_stylebox_override("panel", style)
		var label := ThemeType.make_label(String(data["text"]), ThemeType.FONT_CAPTION,
			label_color)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		holder.add_child(label)
		_overlay.add_child(holder)
		_sign_nodes.append(holder)
		if kind == "sign":
			continue


func _load_texture(file_name: String) -> Texture2D:
	var path := _active_art_dir + file_name
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null


func _on_skip_pressed() -> void:
	_finish()


func _finish() -> void:
	if _finished:
		return
	_finished = true
	_playing = false
	visible = false
	if _video_player != null and _video_player.is_playing():
		_video_player.stop()
	_clear_signs()
	finished.emit()


func handle_cancel() -> bool:
	if not visible:
		return false
	_finish()
	return true


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var guard_mouse := event as InputEventMouseButton
		# 触屏跳过后屏蔽同帧模拟鼠标事件，避免双触发或穿透点中下层结算按钮。
		if guard_mouse.device == InputEvent.DEVICE_ID_EMULATION \
				and Time.get_ticks_msec() <= _touch_skip_guard_until_ms:
			get_viewport().set_input_as_handled()
			return
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		handle_cancel()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			return
		var now_ms := Time.get_ticks_msec()
		# 点按跳过按钮（含触屏容错热区）立即跳过；点画面其它区域连续轻触两次同样可跳过。
		if _skip_button != null and _skip_button.visible \
				and _skip_button.get_global_rect().grow(24.0).has_point(touch.position):
			_touch_skip_guard_until_ms = now_ms + 260
			handle_cancel()
			get_viewport().set_input_as_handled()
			return
		if now_ms - _last_bg_tap_ms <= 1600:
			_touch_skip_guard_until_ms = now_ms + 260
			handle_cancel()
			get_viewport().set_input_as_handled()
			return
		_last_bg_tap_ms = now_ms
		_touch_skip_guard_until_ms = now_ms + 260
		if _skip_button != null:
			_skip_button.modulate.a = 1.0
		get_viewport().set_input_as_handled()


class Boss99HybridFallbackCanvas extends Control:
	## 无头测试或 .ogv 未就位时的轻量混合破壁矢量动态舞台：
	## 0.0–12.85s 温暖毛边水彩绘本色调 → 12.85–13.55s 对角撕纸破壁 → 13.55–15.5s 深群青+暗红脉冲线 Pop-Noir 舞台。
	var _t := 0.0

	func set_playback_time(value: float) -> void:
		if is_equal_approx(_t, value):
			return
		_t = value
		queue_redraw()

	func _draw() -> void:
		if size.x <= 2.0 or size.y <= 2.0:
			return
		var w := size.x
		var h := size.y
		var tear_p := clampf((_t - 12.85) / 0.70, 0.0, 1.0)

		# Pop-Noir 底层 (#182042 深群青 + #D92B2B 朱红脉冲线，绝不用 #000000 死黑)
		if tear_p > 0.001:
			draw_rect(Rect2(Vector2.ZERO, size), Color("#182042"), true)
			var breath := 0.5 + 0.5 * sin((_t - 12.6) * 5.2)
			var vp := Vector2(w * 0.5, h * 0.44)
			for i in range(15):
				var frac := (float(i) / 14.0) * 2.0 - 1.0
				var p0 := Vector2(vp.x + frac * w * 0.07, vp.y + h * 0.14)
				var p1 := Vector2(vp.x + frac * w * 0.62, h)
				draw_line(p0, p1, Color(0.85, 0.17, 0.17, 0.45 + 0.45 * breath), 3.0, true)

		# 水彩绘本顶层（随 tear_p 向两侧对角剥落）
		if tear_p < 0.999:
			var half_gap := lerpf(0.0, w * 0.75, tear_p * tear_p)
			var wc_bg := Color("#d8e2e6") if _t < 3.6 or _t >= 11.5 else Color("#d6b48c")
			if half_gap <= 1.0:
				draw_rect(Rect2(Vector2.ZERO, size), wc_bg, true)
			else:
				var cx := w * 0.52
				draw_rect(Rect2(0.0, 0.0, maxf(0.0, cx - half_gap), h), wc_bg, true)
				draw_rect(Rect2(minf(w, cx + half_gap), 0.0, maxf(0.0, w - (cx + half_gap)), h), wc_bg, true)
				draw_line(Vector2(cx - half_gap, 0.0), Vector2(cx - half_gap - w * 0.06, h), Color("#fbf3e2"), 4.0)
				draw_line(Vector2(cx + half_gap, 0.0), Vector2(cx + half_gap - w * 0.06, h), Color("#fbf3e2"), 4.0)
			# 水彩毛边画框
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.976, 0.945, 0.886, 1.0 - tear_p), false, 14.0)
