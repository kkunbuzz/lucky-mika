class_name LuckyEndingFinalePanel
extends Control
## 第 10 关终幕和解对话（对话 3）后的 16.0 秒纯情绪与视觉收尾演出（方案 B · Pop-Noir 厚涂风）。
##
## 设计契约：
##   1. 不恢复 40 秒讲设定双纸播片；仅用 4 镜 16.0 秒完成「手覆核心 → 十层解封 → 06:12 清晨放晴 → 手帐画脸与收束」。
##   2. 优先加载无字底片 .ogv（成品目录优先，其次验收候选包），无视频流时自动回退内置 Pop-Noir 矢量动态舞台。
##   3. 视频底片严格 100% 零文字；第 4 镜（12.0–16.0s）由本层按原生视口分辨率实时叠加旧蜡笔画（CrayonSketchCanvas）、
##      四笔深青钢笔添上“挂着一点眼泪、嘴角弯起来的脸”，以及右下安全区手写字句「今天，没有人被修好。 / 早安，新京城。」。
##   4. 跳过按钮固定在右上角，绝不遮挡第 4 镜右下文字安全区；支持按钮与 Esc（ui_cancel）跳过。

signal finished()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const SequenceBuilderType = preload("res://scripts/ui/ending_sequence_builder.gd")

const TOTAL_DURATION := 16.0
const FADE_IN_DURATION := 0.42
const PRIMARY_VIDEO_PATH := "res://assets/art/anim/ending_finale/ending_finale.ogv"
const CANDIDATE_VIDEO_PATHS := [
	"res://review/ending_finale_veo_2026-12-17/ending_finale_notext_v1.ogv",
	"res://review/ending_finale_popnoir_2026-12-17/ending_finale_notext_v1.ogv",
]

const SHOTS := [
	{"id": "hand_core", "start": 0.0, "end": 4.0, "title": "手覆核心"},
	{"id": "ten_layers_off", "start": 4.0, "end": 7.5, "title": "十层解封"},
	{"id": "dawn_0612", "start": 7.5, "end": 12.0, "title": "06:12 清晨放晴"},
	{"id": "journal_face", "start": 12.0, "end": 16.0, "title": "手帐画脸与收束"},
]

var _playing := false
var _finished := false
var _autoplay := true
var _manual_seeked := false
var _using_override_stream := false
var _time := 0.0
var _startup_wait_elapsed := 0.0
var _shot_index := 0
var _resolved_video_path := ""
var _fade_tween: Tween = null
var _touch_skip_guard_until_ms := 0
var _last_bg_tap_ms := -10000

var _backdrop: ColorRect = null
var _aspect_holder: AspectRatioContainer = null
var _stage_16x9: Control = null
var _fallback_stage = null
var _video_player: VideoStreamPlayer = null
var _video_stream: VideoStream = null

var _journal_overlay: Control = null
var _sketch_mount: Control = null
var _sketch_canvas = null
var _tape_left: PanelContainer = null
var _tape_right: PanelContainer = null
var _text_safe_box: VBoxContainer = null
var _final_line: Label = null
var _final_greeting: Label = null
var _final_rule: ColorRect = null
var _final_timestamp: Label = null
var _warm_end_wash: ColorRect = null

var _progress_bg: ColorRect = null
var _progress_fill: ColorRect = null
var _skip_button: Button = null
var _hand_font: Font = null
var _system_font: Font = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hand_font = ThemeType.make_story_hand_font()
	_system_font = ThemeType.make_story_system_font()
	_build()
	_stage_16x9.resized.connect(_layout_journal_overlay)
	visible = false


func _build() -> void:
	theme = ThemeType.build_theme()

	# 两侧或上下留黑条时用深群青底色承接 Pop-Noir 画风，避免纯黑 #000000 割裂画面。
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color("#10162f")
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	_aspect_holder = AspectRatioContainer.new()
	_aspect_holder.name = "FinaleAspectHolder"
	_aspect_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aspect_holder.ratio = 16.0 / 9.0
	_aspect_holder.stretch_mode = AspectRatioContainer.STRETCH_FIT
	_aspect_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_aspect_holder)

	_stage_16x9 = Control.new()
	_stage_16x9.name = "Stage16x9"
	_stage_16x9.clip_contents = true
	_stage_16x9.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aspect_holder.add_child(_stage_16x9)

	_fallback_stage = PopNoirFallbackStage.new()
	_fallback_stage.name = "PopNoirFallbackStage"
	_fallback_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fallback_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_16x9.add_child(_fallback_stage)

	_video_player = VideoStreamPlayer.new()
	_video_player.name = "FinaleVideoPlayer"
	_video_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_player.expand = true
	_video_player.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if AudioServer.get_bus_index("BGM") >= 0:
		_video_player.bus = "BGM"
	_video_player.finished.connect(_on_video_stream_finished)
	_stage_16x9.add_child(_video_player)

	# 第 4 镜（12.0–16.0s）原生矢量手帐画脸与点题文字叠层，与无字底片木桌手帐纸面严格对齐。
	_journal_overlay = Control.new()
	_journal_overlay.name = "JournalShot4Overlay"
	_journal_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_journal_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_journal_overlay.visible = false
	_stage_16x9.add_child(_journal_overlay)

	_sketch_mount = Control.new()
	_sketch_mount.name = "TapedSketchMount"
	_sketch_mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_journal_overlay.add_child(_sketch_mount)

	_sketch_canvas = SequenceBuilderType.CrayonSketchCanvas.new()
	_sketch_canvas.name = "FinaleCrayonSketch"
	_sketch_canvas.compact_mode = false
	_sketch_canvas.rotation_degrees = -1.4
	_sketch_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sketch_mount.add_child(_sketch_canvas)

	_tape_left = _make_washi_tape(Color(0.514, 0.784, 0.757, 0.78), -17.0)
	_tape_left.name = "TapeLeft"
	_sketch_mount.add_child(_tape_left)

	_tape_right = _make_washi_tape(Color(0.808, 0.635, 0.416, 0.75), 15.0)
	_tape_right.name = "TapeRight"
	_sketch_mount.add_child(_tape_right)

	_text_safe_box = VBoxContainer.new()
	_text_safe_box.name = "RightPageSafeZone"
	_text_safe_box.add_theme_constant_override("separation", 8)
	_text_safe_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_journal_overlay.add_child(_text_safe_box)

	_final_line = ThemeType.make_label("今天，没有人被修好。", 34, Color("#183b4a"))
	_final_line.name = "FinalLine"
	_final_line.add_theme_font_override("font", _hand_font)
	_text_safe_box.add_child(_final_line)

	_final_greeting = ThemeType.make_label("早安，新京城。", 24, Color("#2e626c"))
	_final_greeting.name = "FinalGreeting"
	_final_greeting.add_theme_font_override("font", _hand_font)
	_text_safe_box.add_child(_final_greeting)

	_final_rule = ColorRect.new()
	_final_rule.custom_minimum_size = Vector2(220.0, 2.0)
	_final_rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_final_rule.color = Color(0.416, 0.882, 0.800, 0.72)
	_final_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_safe_box.add_child(_final_rule)

	_final_timestamp = ThemeType.make_label("06:12  ·  NEW BEIJING / CLEAR", 14, Color("#7a8a88"))
	_final_timestamp.name = "FinalTimestamp"
	_final_timestamp.add_theme_font_override("font", _system_font)
	_text_safe_box.add_child(_final_timestamp)

	_warm_end_wash = ColorRect.new()
	_warm_end_wash.name = "WarmMorningEndWash"
	_warm_end_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_warm_end_wash.color = Color(1.0, 0.965, 0.890, 0.0)
	_warm_end_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_16x9.add_child(_warm_end_wash)

	var progress_row := Control.new()
	progress_row.name = "ProgressRow"
	progress_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	progress_row.offset_top = -6.0
	progress_row.offset_bottom = -2.0
	progress_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(progress_row)

	_progress_bg = ColorRect.new()
	_progress_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_progress_bg.color = Color(1.0, 1.0, 1.0, 0.14)
	_progress_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_row.add_child(_progress_bg)

	_progress_fill = ColorRect.new()
	_progress_fill.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_progress_fill.anchor_right = 0.0
	_progress_fill.color = ThemeType.COLOR_MINT
	_progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_row.add_child(_progress_fill)

	# 跳过按钮放在右上角，彻底避开第 4 镜右下手帐文字安全区。
	_skip_button = ThemeType.make_button("跳过 ▸", "cream", ThemeType.FONT_CAPTION)
	_skip_button.name = "SkipButton"
	_skip_button.anchor_left = 1.0
	_skip_button.anchor_top = 0.0
	_skip_button.anchor_right = 1.0
	_skip_button.anchor_bottom = 0.0
	_skip_button.offset_left = -136.0
	_skip_button.offset_top = 24.0
	_skip_button.offset_right = -32.0
	_skip_button.offset_bottom = 66.0
	_skip_button.modulate.a = 0.86
	_skip_button.pressed.connect(_on_skip_pressed)
	add_child(_skip_button)
	# 锁定全屏播片期间方向键 / 手柄十字键 / Tab 焦点闭环，杜绝焦点逃逸到下层大厅或战斗隐藏按钮。
	var self_focus := NodePath(".")
	_skip_button.focus_neighbor_left = self_focus
	_skip_button.focus_neighbor_top = self_focus
	_skip_button.focus_neighbor_right = self_focus
	_skip_button.focus_neighbor_bottom = self_focus
	_skip_button.focus_next = self_focus
	_skip_button.focus_previous = self_focus

	_video_stream = _resolve_default_video_stream()


func _make_washi_tape(tint: Color, angle_deg: float) -> PanelContainer:
	var tape := PanelContainer.new()
	tape.rotation_degrees = angle_deg
	tape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.border_color = Color(1.0, 0.97, 0.90, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	tape.add_theme_stylebox_override("panel", style)
	return tape


func _resolve_default_video_stream() -> VideoStream:
	var paths: Array[String] = [PRIMARY_VIDEO_PATH]
	for cand in CANDIDATE_VIDEO_PATHS:
		paths.append(String(cand))
	for p: String in paths:
		var stream := _load_video_stream(p)
		if stream != null:
			_resolved_video_path = p
			return stream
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
	# 与 startup_intro 对齐：Web 与桌面导出包的 .ogv 在 .pck（res://）里，优先走 res:// 虚拟路径。
	theora.file = path if has_virtual else global_path
	return theora


## 启动 16 秒终幕收尾演出；可传入 override_video_path（传 "__FALLBACK__" 可强制走内置矢量舞台便于测试）。
func start(override_video_path: String = "") -> void:
	if override_video_path == "__FALLBACK__":
		_video_stream = null
		_resolved_video_path = ""
		_using_override_stream = true
	elif not override_video_path.is_empty():
		_video_stream = _load_video_stream(override_video_path)
		_resolved_video_path = override_video_path if _video_stream != null else ""
		_using_override_stream = true
	else:
		if _video_stream == null or _using_override_stream:
			_video_stream = _resolve_default_video_stream()
		_using_override_stream = false

	_playing = true
	_finished = false
	_autoplay = true
	_manual_seeked = false
	_time = 0.0
	_startup_wait_elapsed = 0.0
	_shot_index = 0
	_last_bg_tap_ms = -10000
	visible = true
	_kill_fade_tween()
	modulate.a = 0.0

	if _video_player != null:
		_video_player.paused = false
		if _video_player.is_playing():
			_video_player.stop()

	if _video_stream != null and _video_player != null:
		_video_player.visible = true
		if _fallback_stage != null:
			_fallback_stage.visible = false
		_video_player.stream = _video_stream
		_video_player.play()
		if not _video_player.is_playing():
			# 若浏览器或瘦身包中视频解码失败，立刻切回内置 Pop-Noir 矢量动态舞台并保持零报错。
			_video_stream = null
			_resolved_video_path = ""
			_video_player.visible = false
			if _fallback_stage != null:
				_fallback_stage.visible = true
	else:
		if _video_player != null:
			_video_player.visible = false
		if _fallback_stage != null:
			_fallback_stage.visible = true

	if is_inside_tree():
		_fade_tween = create_tween()
		_fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_DURATION)
	else:
		modulate.a = 1.0

	_layout_journal_overlay()
	_update_visuals()
	if _skip_button != null and _skip_button.is_inside_tree():
		_skip_button.grab_focus()


func set_autoplay(enabled: bool) -> void:
	_autoplay = enabled
	if _video_player != null and _video_player.visible and _video_player.is_playing():
		_video_player.paused = not enabled


## 供无头测试与逐帧预览精确跳转时间轴（0.0..16.0s）。
func seek_to_time(target_time: float) -> void:
	_autoplay = false
	_manual_seeked = true
	_kill_fade_tween()
	if _video_player != null and _video_player.visible and _video_player.is_playing():
		_video_player.paused = true
	_time = clampf(target_time, 0.0, TOTAL_DURATION)
	modulate.a = 1.0
	_layout_journal_overlay()
	_update_visuals()


func _process(delta: float) -> void:
	if not visible or not _playing or _finished or not _autoplay:
		return
	var next_time := minf(TOTAL_DURATION, _time + delta)
	# 实机播放时以 VideoStreamPlayer 音频时钟校准：首帧解码缓冲期先按住时间轴，启动后全程单调对齐流进度，杜绝镜 4 手帐叠层提前切入。
	if not _manual_seeked and _video_player != null and _video_player.visible \
			and _video_player.is_playing() and not _video_player.paused:
		var vpos := float(_video_player.stream_position)
		if vpos > 0.02:
			next_time = clampf(maxf(_time, vpos), 0.0, TOTAL_DURATION)
		else:
			_startup_wait_elapsed += delta
			if _startup_wait_elapsed < 1.2:
				next_time = minf(next_time, 0.08)
	_time = next_time
	_update_visuals()
	if _time >= TOTAL_DURATION:
		_finish()


func _stage_16x9_effective_size() -> Vector2:
	if _stage_16x9 != null and _stage_16x9.size.x > 2.0 and _stage_16x9.size.y > 2.0:
		return _stage_16x9.size
	var avail := size
	if (avail.x <= 2.0 or avail.y <= 2.0) and get_parent() is Control:
		avail = (get_parent() as Control).size
	if avail.x <= 2.0 or avail.y <= 2.0:
		return Vector2(1280.0, 720.0)
	var target_ratio := 16.0 / 9.0
	if avail.x / avail.y >= target_ratio:
		return Vector2(avail.y * target_ratio, avail.y)
	return Vector2(avail.x, avail.x / target_ratio)


func _update_visuals() -> void:
	_shot_index = _shot_index_at(_time)
	var ratio := clampf(_time / TOTAL_DURATION, 0.0, 1.0)
	if _progress_fill != null:
		_progress_fill.anchor_right = ratio
		_progress_fill.offset_right = 0.0
		var dawn_blend := clampf((_time - 7.5) / 4.5, 0.0, 1.0)
		_progress_fill.color = ThemeType.COLOR_MINT.lerp(Color("#f6c87a"), dawn_blend)

	if _fallback_stage != null and _fallback_stage.visible:
		_fallback_stage.set_playback_time(_time)

	if _journal_overlay == null or _stage_16x9 == null:
		return

	# 第 4 镜（12.0–16.0s）：手帐旧蜡笔画逐笔添脸 + 右页手写收束字句（底片与矢量叠层同步微推，钉死纸面不漂移）
	if _time >= 12.0:
		var p4 := clampf((_time - 12.0) / 4.0, 0.0, 1.0)
		var eff_sz := _stage_16x9_effective_size()
		_journal_overlay.visible = true
		var cam_eased := _ease_in_out_cubic(p4)
		var cam_zoom := lerpf(1.00, 1.042, cam_eased)
		var zoom_vec := Vector2(cam_zoom, cam_zoom)
		var center_piv := eff_sz * 0.5
		_journal_overlay.pivot_offset = center_piv
		_journal_overlay.scale = zoom_vec
		if _video_player != null:
			_video_player.pivot_offset = center_piv
			_video_player.scale = zoom_vec
		if _fallback_stage != null:
			_fallback_stage.pivot_offset = center_piv
			_fallback_stage.scale = zoom_vec

		var face_p := _smoothstep(0.08, 0.72, p4)
		if _sketch_canvas != null:
			_sketch_canvas.set_face_progress(face_p)

		var line1_a := _smoothstep(0.44, 0.66, p4)
		var line2_a := _smoothstep(0.60, 0.80, p4)
		if _final_line != null:
			_final_line.modulate.a = line1_a
		if _final_greeting != null:
			_final_greeting.modulate.a = line2_a
		if _final_rule != null:
			_final_rule.modulate.a = line2_a
		if _final_timestamp != null:
			_final_timestamp.modulate.a = line2_a * 0.90

		if _warm_end_wash != null:
			_warm_end_wash.color.a = _smoothstep(0.90, 1.0, p4) * 0.24
	else:
		_journal_overlay.visible = false
		_journal_overlay.scale = Vector2.ONE
		if _video_player != null:
			_video_player.scale = Vector2.ONE
		if _fallback_stage != null:
			_fallback_stage.scale = Vector2.ONE
		if _sketch_canvas != null:
			_sketch_canvas.set_face_progress(0.0)
		if _warm_end_wash != null:
			_warm_end_wash.color.a = 0.0


func _uses_flat_popnoir_desk() -> bool:
	return _video_stream != null and _resolved_video_path.contains("ending_finale_popnoir_")


func _layout_journal_overlay() -> void:
	if _stage_16x9 == null or _sketch_mount == null or _text_safe_box == null:
		return
	var eff_sz := _stage_16x9_effective_size()
	var sw := maxf(320.0, eff_sz.x)
	var sh := maxf(180.0, eff_sz.y)
	var scale_k := sw / 1280.0
	var center_piv := Vector2(sw * 0.5, sh * 0.5)
	if _journal_overlay != null:
		_journal_overlay.pivot_offset = center_piv
	if _video_player != null:
		_video_player.pivot_offset = center_piv
	if _fallback_stage != null:
		_fallback_stage.pivot_offset = center_piv

	var flat_desk := _uses_flat_popnoir_desk()
	if flat_desk:
		# 兼容本地纯合成水平手帐候选底片（ending_finale_popnoir_*）
		var sk_w_flat := 410.0 * scale_k
		var sk_h_flat := 231.0 * scale_k
		_sketch_mount.size = Vector2(sk_w_flat, sk_h_flat)
		_sketch_mount.pivot_offset = Vector2(sk_w_flat * 0.5, sk_h_flat * 0.5)
		_sketch_mount.position = Vector2(sw * 0.154, sh * 0.282)
		_sketch_mount.rotation_degrees = 0.0
		if _sketch_canvas != null:
			_sketch_canvas.position = Vector2.ZERO
			_sketch_canvas.size = Vector2(sk_w_flat, sk_h_flat)
			_sketch_canvas.custom_minimum_size = Vector2(sk_w_flat, sk_h_flat)
			_sketch_canvas.pivot_offset = Vector2(sk_w_flat * 0.5, sk_h_flat * 0.5)
			_sketch_canvas.rotation_degrees = -1.4
		var tape_flat := Vector2(71.0 * scale_k, 19.0 * scale_k)
		if _tape_left != null:
			_tape_left.size = tape_flat
			_tape_left.custom_minimum_size = tape_flat
			_tape_left.pivot_offset = tape_flat * 0.5
			_tape_left.position = Vector2(6.0 * scale_k, -4.0 * scale_k)
		if _tape_right != null:
			_tape_right.size = tape_flat
			_tape_right.custom_minimum_size = tape_flat
			_tape_right.pivot_offset = tape_flat * 0.5
			_tape_right.position = Vector2(sk_w_flat - tape_flat.x - 4.0 * scale_k, -6.0 * scale_k)

		_text_safe_box.add_theme_constant_override("separation", maxi(4, int(round(8.0 * scale_k))))
		if _final_line != null:
			_final_line.add_theme_font_size_override("font_size", maxi(16, int(round(32.0 * scale_k))))
		if _final_greeting != null:
			_final_greeting.add_theme_font_size_override("font_size", maxi(13, int(round(22.0 * scale_k))))
		if _final_rule != null:
			_final_rule.custom_minimum_size = Vector2(190.0 * scale_k, maxf(1.5, 2.0 * scale_k))
		if _final_timestamp != null:
			_final_timestamp.add_theme_font_size_override("font_size", maxi(10, int(round(13.0 * scale_k))))
		_text_safe_box.rotation_degrees = 0.0
		_text_safe_box.reset_size()
		var flat_box_sz := Vector2(sw * 0.325, sh * 0.265)
		_text_safe_box.size = flat_box_sz
		_text_safe_box.pivot_offset = flat_box_sz * 0.5
		_text_safe_box.position = Vector2(sw * 0.556, sh * 0.565)
		return

	# 默认对齐云端 Veo 实拍第 4 镜（及内置矢量舞台）逆时针斜放 17.5° 的木桌手帐双联奶油纸面：
	# 左页中心 (0.375, 0.5625) 贴旧蜡笔画 (-16.5°)，右页中心 (0.64375, 0.5472) 落手写收束句 (-17.5°)，
	# 四角 100% 落在纯净奶油纸页内部，绝不压左上薄荷猫耳帽、中缝装订线或右下深棕皮套阴影。
	var sk_w := 248.0 * scale_k
	var sk_h := 140.0 * scale_k
	var sk_sz := Vector2(sk_w, sk_h)
	_sketch_mount.size = sk_sz
	_sketch_mount.pivot_offset = sk_sz * 0.5
	_sketch_mount.position = Vector2(sw * 0.375, sh * 0.5625) - sk_sz * 0.5
	_sketch_mount.rotation_degrees = -16.5

	if _sketch_canvas != null:
		_sketch_canvas.position = Vector2.ZERO
		_sketch_canvas.size = sk_sz
		_sketch_canvas.custom_minimum_size = sk_sz
		_sketch_canvas.pivot_offset = sk_sz * 0.5
		_sketch_canvas.rotation_degrees = 0.0

	var tape_sz := Vector2(54.0 * scale_k, 15.0 * scale_k)
	if _tape_left != null:
		_tape_left.size = tape_sz
		_tape_left.custom_minimum_size = tape_sz
		_tape_left.pivot_offset = tape_sz * 0.5
		_tape_left.position = Vector2(4.0 * scale_k, -5.0 * scale_k)
	if _tape_right != null:
		_tape_right.size = tape_sz
		_tape_right.custom_minimum_size = tape_sz
		_tape_right.pivot_offset = tape_sz * 0.5
		_tape_right.position = Vector2(sk_w - tape_sz.x - 2.0 * scale_k, -6.0 * scale_k)

	_text_safe_box.add_theme_constant_override("separation", maxi(2, int(round(5.0 * scale_k))))
	if _final_line != null:
		_final_line.add_theme_font_size_override("font_size", maxi(13, int(round(24.0 * scale_k))))
	if _final_greeting != null:
		_final_greeting.add_theme_font_size_override("font_size", maxi(11, int(round(17.0 * scale_k))))
	if _final_rule != null:
		_final_rule.custom_minimum_size = Vector2(168.0 * scale_k, maxf(1.5, 2.0 * scale_k))
	if _final_timestamp != null:
		_final_timestamp.add_theme_font_size_override("font_size", maxi(9, int(round(11.0 * scale_k))))
	_text_safe_box.reset_size()
	var box_sz := Vector2(maxf(_text_safe_box.get_combined_minimum_size().x, 268.0 * scale_k), maxf(_text_safe_box.get_combined_minimum_size().y, 110.0 * scale_k))
	_text_safe_box.size = box_sz
	_text_safe_box.pivot_offset = box_sz * 0.5
	_text_safe_box.position = Vector2(sw * 0.64375, sh * 0.54722) - box_sz * 0.5
	_text_safe_box.rotation_degrees = -17.5


func _shot_index_at(t: float) -> int:
	for idx in range(SHOTS.size()):
		var shot: Dictionary = SHOTS[idx]
		if t < float(shot["end"]):
			return idx
	return SHOTS.size() - 1


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _ease_in_out_cubic(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	if t < 0.5:
		return 4.0 * t * t * t
	var u := -2.0 * t + 2.0
	return 1.0 - (u * u * u) * 0.5


func has_video_stream() -> bool:
	return _video_stream != null


func resolved_video_path() -> String:
	return _resolved_video_path


func is_fallback_active() -> bool:
	return _fallback_stage != null and _fallback_stage.visible


func total_duration() -> float:
	return TOTAL_DURATION


func current_time() -> float:
	return _time


func current_shot_index() -> int:
	return _shot_index


func current_shot_id() -> String:
	if _shot_index < 0 or _shot_index >= SHOTS.size():
		return ""
	return String(SHOTS[_shot_index]["id"])


func final_face_progress() -> float:
	if _sketch_canvas == null:
		return 0.0
	return float(_sketch_canvas.face_progress)


func finish_now() -> void:
	_finish()


func handle_cancel() -> bool:
	if not visible:
		return false
	_finish()
	return true


func _on_skip_pressed() -> void:
	_finish()


func _on_video_stream_finished() -> void:
	# 无头哑音频驱动下防早退：只有自然播近片尾时才由流结束回调收束，其余交由 _time 精确走满 16.0s。
	if _playing and not _finished and _time >= TOTAL_DURATION - 0.6:
		_finish()


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


## 供外部状态切换或强退回主菜单时静默停播，确保 VideoStreamPlayer 绝不残留后台音频且不误触发结算。
func stop_immediately() -> void:
	_playing = false
	_finished = true
	_kill_fade_tween()
	if _video_player != null:
		_video_player.paused = false
		if _video_player.is_playing():
			_video_player.stop()
	visible = false


func _finish() -> void:
	if _finished:
		return
	_finished = true
	_playing = false
	_kill_fade_tween()
	if _video_player != null:
		_video_player.paused = false
		if _video_player.is_playing():
			_video_player.stop()
	visible = false
	finished.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or (what == NOTIFICATION_VISIBILITY_CHANGED and not visible):
		_kill_fade_tween()
		if _video_player != null:
			_video_player.paused = false
			if _video_player.is_playing():
				_video_player.stop()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var guard_mouse := event as InputEventMouseButton
		# 触屏跳过后屏蔽随后的模拟鼠标事件，避免双触发或穿透点中下层结算/放晴大厅按钮。
		if guard_mouse.device == InputEvent.DEVICE_ID_EMULATION \
				and Time.get_ticks_msec() <= _touch_skip_guard_until_ms:
			get_viewport().set_input_as_handled()
			return
	if not visible or not _playing:
		return
	if event.is_action_pressed("ui_cancel"):
		handle_cancel()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			return
		var now_ms := Time.get_ticks_msec()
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


class PopNoirFallbackStage extends Control:
	## 当外部 .ogv 视频未挂载时，提供零外部依赖的方案 B Pop-Noir 四镜动态矢量底台，
	## 确保无头测试、纯代码检出与第 4 镜手帐叠层在任何环境下均可完整运行。
	var playback_time := 0.0

	func set_playback_time(t: float) -> void:
		if is_equal_approx(playback_time, t):
			return
		playback_time = t
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 2.0 or h <= 2.0:
			return
		if playback_time < 4.0:
			_draw_shot1(w, h, playback_time / 4.0)
		elif playback_time < 7.5:
			_draw_shot2(w, h, (playback_time - 4.0) / 3.5)
		elif playback_time < 12.0:
			_draw_shot3(w, h, (playback_time - 7.5) / 4.5)
		else:
			_draw_shot4_desk(w, h, (playback_time - 12.0) / 4.0)

	func _draw_shot1(w: float, h: float, p: float) -> void:
		var touch := clampf((p - 0.36) / 0.50, 0.0, 1.0)
		draw_rect(Rect2(0, 0, w, h), Color("#141b38").lerp(Color("#2d223c"), touch * 0.8))
		var c := Vector2(w * 0.49, h * 0.54)
		var core_col := Color("#d92d38").lerp(Color("#f4976c"), touch)
		draw_circle(c, h * (0.24 + 0.05 * touch), Color(core_col.r, core_col.g, core_col.b, 0.24))
		draw_circle(c, h * 0.11, core_col)
		draw_circle(c, h * 0.06, Color("#fff6e3"))
		# 米卡奶油卫衣袖与手掌从右下温柔伸入覆上核心
		var inv_r := 1.0 - clampf(p * 1.4, 0.0, 1.0)
		var reach := 1.0 - inv_r * inv_r * inv_r
		var hand_p := Vector2(w * 0.82, h * 0.88).lerp(c + Vector2(w * 0.03, h * 0.02), reach)
		draw_line(hand_p, Vector2(w * 1.02, h * 1.04), Color("#fcece0"), h * 0.14)
		draw_circle(hand_p, h * 0.068, Color("#fad2c0"))

	func _draw_shot2(w: float, h: float, p: float) -> void:
		draw_rect(Rect2(0, 0, w, h), Color("#121834"))
		var hub := Vector2(w * 0.50, h * 0.25)
		for i in range(10):
			var off := clampf((p - (0.05 + float(i) * 0.08)) / 0.16, 0.0, 1.0)
			var alive := 1.0 - off
			var tx := w * (0.08 + float(i) * 0.093)
			var ty := h * (0.64 + float(i % 3) * 0.12)
			draw_line(hub, Vector2(tx, ty), Color("#1d2952"), 3.0)
			if alive > 0.02:
				draw_line(hub, Vector2(tx, ty), Color(0.85, 0.18, 0.24, 0.85 * alive), 4.0)

	func _draw_shot3(w: float, h: float, p: float) -> void:
		var sun := clampf((p - 0.10) / 0.68, 0.0, 1.0)
		draw_rect(Rect2(0, 0, w, h * 0.68), Color("#1a264c").lerp(Color("#8ecad6"), sun))
		draw_circle(Vector2(w * 0.63, h * (0.54 - 0.09 * sun)), h * 0.16, Color(1.0, 0.96, 0.88, 0.72 * sun))
		draw_rect(Rect2(0, h * 0.68, w, h * 0.32), Color("#182240").lerp(Color("#f6c87a"), sun * 0.55))
		draw_rect(Rect2(0, 0, w * 0.23, h), Color("#182042").lerp(Color("#3a4668"), sun))

	func _draw_shot4_desk(w: float, h: float, _p: float) -> void:
		draw_rect(Rect2(0, 0, w, h), Color("#9e7050"))
		# 与云端 Veo 第 4 镜一致的 -17.5° 斜放手帐双联奶油内页与左上薄荷针织帽角
		draw_circle(Vector2(w * 0.08, h * 0.12), h * 0.18, Color("#5ec4b2"))
		draw_set_transform(Vector2(w * 0.506, h * 0.515), deg_to_rad(-17.5), Vector2.ONE)
		var bw := w * 0.555
		var bh := h * 0.520
		var j_rect := Rect2(-bw * 0.5, -bh * 0.5, bw, bh)
		draw_rect(j_rect.grow(10.0), Color("#563e38"))
		draw_rect(Rect2(j_rect.position.x, j_rect.position.y, bw * 0.496, bh), Color("#f6ebd6"))
		draw_rect(Rect2(j_rect.position.x + bw * 0.504, j_rect.position.y, bw * 0.496, bh), Color("#f9efdb"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
