class_name LuckyStoryPanel
extends Control
## 关卡前剧情卡：左侧梦境插画，右侧米卡手帐 + 系统手帐。
##
## A 是米卡第一人称。B 纸张渐进揭示：1～4 关与 A 同为奶油纸，
## 第 5 关变蓝色“未知手稿”，第 7 关变“系统报错手帐”，第 9 关揭示 99 号。

signal finished()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const LibraryType = preload("res://scripts/story_library.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const GlitchType = preload("res://scripts/ui/story_glitch_overlay.gd")

var _pages: Array = []
var _index := 0

var _panel: PanelContainer = null
var _decor: Control = null
var _kicker: Label = null
var _title: Label = null
var _image_column: VBoxContainer = null
var _image_slot: PanelContainer = null
var _image: TextureRect = null
var _image_caption: Label = null
var _mika_paper: PanelContainer = null
var _mika_body: Label = null
var _system_paper: PanelContainer = null
var _system_header: Label = null
var _system_mode: Label = null
var _system_accent: ColorRect = null
var _system_body: Label = null
var _system_poem: Label = null
var _hand_font: Font = null
var _system_font: Font = null
var _indicator: Label = null
var _skip_button: Button = null
var _next_button: Button = null
var _page_badge: PanelContainer = null
var _glitch = null
var _glitch_active := false
var _story_id := ""
var _touch_guard_until_ms := 0

## 测试可覆盖减少闪光设置；为空时读取全局设置。
var reduce_flash_override: Variant = null
## 由 main_v2 注入；无头测试中保持空 Callable 即静音。
var sfx: Callable = Callable()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	resized.connect(_fit_panel_to_viewport)
	_build()
	_glitch = GlitchType.new()
	_glitch.name = "StoryGlitch"
	_glitch.z_index = 140
	add_child(_glitch)
	_glitch.finished.connect(_on_glitch_finished)


func _build() -> void:
	theme = ThemeType.build_theme()
	_hand_font = ThemeType.make_story_hand_font()
	_system_font = ThemeType.make_story_system_font()
	add_child(ThemeType.make_dim(0.80))

	_panel = PanelContainer.new()
	_panel.name = "StorySheet"
	_panel.anchor_left = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_bottom = 0.5
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.clip_contents = true
	_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 30.0))
	_panel.resized.connect(_fit_panel_to_viewport)
	add_child(_panel)
	_decor = Control.new()
	_decor.name = "StoryDecor"
	_decor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_decor)

	var stitch := JournalStitchOverlay.new()
	stitch.name = "Stitch"
	stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stitch.stitch_color = ThemeType.COLOR_THREAD
	stitch.inset = 15.0
	stitch.corner_radius = 28.0
	stitch.dash_length = 13.0
	stitch.gap_length = 8.0
	stitch.stitch_width = 2.4
	_decor.add_child(stitch)

	var left_tape := JournalTape.new()
	left_tape.name = "MintTapeLeft"
	left_tape.position = Vector2(-18.0, -18.0)
	left_tape.size = Vector2(168.0, 44.0)
	left_tape.rotation_degrees = -13.0
	_decor.add_child(left_tape)
	var right_tape := JournalTape.new()
	right_tape.name = "MintTapeRight"
	right_tape.anchor_left = 1.0
	right_tape.anchor_right = 1.0
	right_tape.offset_left = -156.0
	right_tape.offset_top = -14.0
	right_tape.offset_right = 0.0
	right_tape.offset_bottom = 30.0
	right_tape.rotation_degrees = 9.0
	_decor.add_child(right_tape)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_bottom", 24)
	_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	column.add_child(header)
	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", 0)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	_kicker = ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_CORAL)
	title_column.add_child(_kicker)
	_title = ThemeType.make_label("", ThemeType.FONT_HEAD, ThemeType.COLOR_INK)
	title_column.add_child(_title)
	_page_badge = ThemeType.make_badge("PAGE 01", "gold", ThemeType.FONT_CAPTION)
	_page_badge.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(_page_badge)

	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 20)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content)

	_image_column = VBoxContainer.new()
	_image_column.custom_minimum_size = Vector2(920.0, 0.0)
	_image_column.add_theme_constant_override("separation", 7)
	_image_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_image_column)

	_image_slot = PanelContainer.new()
	_image_slot.name = "StoryImageSlot"
	_image_slot.custom_minimum_size = Vector2(920.0, 518.0)
	_image_slot.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 10.0, 26.0))
	_image_column.add_child(_image_slot)

	_image = TextureRect.new()
	_image.custom_minimum_size = Vector2(900.0, 498.0)
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_image.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.visible = false
	_image_slot.add_child(_image)
	_image.set_meta("slot", _image_slot)

	_image_caption = ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_image_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_image_column.add_child(_image_caption)

	var paper_column := VBoxContainer.new()
	paper_column.custom_minimum_size = Vector2(510.0, 0.0)
	paper_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper_column.add_theme_constant_override("separation", 10)
	content.add_child(paper_column)

	_mika_paper = _make_paper(false)
	_mika_paper.name = "MikaJournalPaper"
	_mika_paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper_column.add_child(_mika_paper)
	var mika_column := VBoxContainer.new()
	mika_column.add_theme_constant_override("separation", 6)
	_mika_paper.add_child(mika_column)
	var mika_header_row := HBoxContainer.new()
	mika_header_row.add_theme_constant_override("separation", 8)
	mika_column.add_child(mika_header_row)
	var mika_thread := ColorRect.new()
	mika_thread.custom_minimum_size = Vector2(28.0, 3.0)
	mika_thread.color = ThemeType.COLOR_CORAL
	mika_thread.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mika_header_row.add_child(mika_thread)
	var mika_header := ThemeType.make_label("米卡的手帐", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL)
	mika_header.add_theme_font_override("font", _hand_font)
	mika_header_row.add_child(mika_header)
	var mika_mode := ThemeType.make_label("亲笔", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	mika_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mika_mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mika_header_row.add_child(mika_mode)
	_mika_body = _make_story_body(_hand_font,
		ThemeType.FONT_STORY_MIKA, ThemeType.COLOR_INK)
	mika_column.add_child(_mika_body)

	_system_paper = _make_paper(false)
	_system_paper.name = "SystemJournalPaper"
	_system_paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper_column.add_child(_system_paper)
	var system_column := VBoxContainer.new()
	system_column.add_theme_constant_override("separation", 6)
	_system_paper.add_child(system_column)
	var system_header_row := HBoxContainer.new()
	system_header_row.add_theme_constant_override("separation", 8)
	system_column.add_child(system_header_row)
	_system_accent = ColorRect.new()
	_system_accent.custom_minimum_size = Vector2(8.0, 8.0)
	_system_accent.color = ThemeType.COLOR_MINT
	_system_accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	system_header_row.add_child(_system_accent)
	_system_header = ThemeType.make_label("手帐 · 第二页", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL)
	_system_header.add_theme_font_override("font", _system_font)
	system_header_row.add_child(_system_header)
	_system_mode = ThemeType.make_label("续页", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	_system_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_system_mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	system_header_row.add_child(_system_mode)
	_system_body = _make_story_body(_system_font,
		ThemeType.FONT_STORY_SYSTEM, ThemeType.COLOR_SYSTEM_INK)
	system_column.add_child(_system_body)
	_system_poem = _make_story_body(_hand_font,
		ThemeType.FONT_STORY_POEM, ThemeType.COLOR_SYSTEM_INK)
	_system_poem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_system_poem.size_flags_vertical = Control.SIZE_SHRINK_END
	system_column.add_child(_system_poem)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	_indicator = ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_indicator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_indicator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_indicator)

	_skip_button = ThemeType.make_button("跳过", "cream", ThemeType.FONT_BODY)
	_skip_button.custom_minimum_size = Vector2(132, 48)
	_skip_button.pressed.connect(_on_skip)
	footer.add_child(_skip_button)

	_next_button = ThemeType.make_button("继续", "mint", ThemeType.FONT_BODY)
	_next_button.custom_minimum_size = Vector2(164, 48)
	_next_button.pressed.connect(_on_next)
	footer.add_child(_next_button)


func _make_paper(system_paper: bool) -> PanelContainer:
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel",
		_system_paper_style("unknown") if system_paper else _cream_paper_style())
	return paper


func _cream_paper_style() -> StyleBox:
	return ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 14.0)


func _system_paper_style(stage: String) -> StyleBox:
	if stage == "journal":
		return _cream_paper_style()
	var border := ThemeType.COLOR_SYSTEM_BORDER
	var width := 2
	if stage == "revealed":
		border = ThemeType.COLOR_GOLD
		width = 3
	var style := ThemeType.flat_panel_style(
		ThemeType.COLOR_SYSTEM_PAPER, border, width, 12)
	style.set_content_margin_all(14.0)
	style.shadow_color = Color(0.05, 0.15, 0.17, 0.16)
	style.shadow_size = 3
	style.shadow_offset = Vector2(2.0, 3.0)
	return style


func _line_spacing_for(font: Font, font_size: int) -> int:
	if font == null:
		return 4
	return maxi(0, int(round(1.6 * float(font_size) - font.get_height(font_size))))


func _make_story_body(font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", _line_spacing_for(font, font_size))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## 打开一段剧情。story_id 形如 "before_1"。
func open(story_id: String) -> void:
	_story_id = story_id
	_glitch_active = false
	if _glitch != null:
		_glitch.stop()
	if _next_button != null:
		_next_button.disabled = false
	_pages = LibraryType.pages_for(story_id)
	_index = 0
	if _pages.is_empty():
		visible = false
		finished.emit()
		return
	visible = true
	if sfx.is_valid() and story_id != "before_5":
		sfx.call("page_turn")
		if story_id in ["before_9", "before_10"]:
			sfx.call("voice_99a_low")
	_render()
	if _next_button != null:
		_next_button.grab_focus()


func _render() -> void:
	if _index < 0 or _index >= _pages.size():
		return
	var page = _pages[_index]
	_kicker.text = String(page.kicker)
	_title.text = String(page.title)
	_mika_body.text = String(page.mika_body)
	_system_header.text = String(page.system_label)
	_system_body.text = String(page.system_body)
	_system_poem.text = String(page.system_poem)
	_apply_system_style(String(page.system_style))
	_system_body.visible = not _system_body.text.is_empty()
	_system_poem.visible = not _system_poem.text.is_empty()
	_image_caption.text = String(page.kicker)
	_indicator.text = "%d / %d" % [_index + 1, _pages.size()]
	if _page_badge != null:
		var badge_label := _page_badge.get_child(0) as Label
		if badge_label != null:
			badge_label.text = "PAGE %02d / %02d" % [_index + 1, _pages.size()]
	_next_button.text = "继续" if _index + 1 < _pages.size() else "合上手帐"
	_apply_page_image(String(page.image_path))
	_maybe_play_glitch()


func _apply_system_style(stage: String) -> void:
	_system_paper.add_theme_stylebox_override("panel", _system_paper_style(stage))
	var hand_font := _hand_font
	var system_font := _system_font
	if stage == "journal":
		_system_header.add_theme_font_override("font", hand_font)
		_system_header.add_theme_color_override("font_color", ThemeType.COLOR_CORAL)
		_system_mode.text = "续页"
		_system_mode.add_theme_color_override("font_color", ThemeType.COLOR_MUTED)
		_system_accent.color = ThemeType.COLOR_MINT
		_system_body.add_theme_font_override("font", hand_font)
		_system_body.add_theme_font_size_override("font_size", ThemeType.FONT_STORY_MIKA)
		_system_body.add_theme_constant_override("line_spacing",
			_line_spacing_for(hand_font, ThemeType.FONT_STORY_MIKA))
		_system_body.add_theme_color_override("font_color", ThemeType.COLOR_INK)
		_system_poem.add_theme_color_override("font_color", ThemeType.COLOR_INK)
	else:
		_system_header.add_theme_font_override("font", system_font)
		_system_body.add_theme_font_override("font", system_font)
		_system_body.add_theme_font_size_override("font_size", ThemeType.FONT_STORY_SYSTEM)
		_system_body.add_theme_constant_override("line_spacing",
			_line_spacing_for(system_font, ThemeType.FONT_STORY_SYSTEM))
		_system_body.add_theme_color_override("font_color", ThemeType.COLOR_SYSTEM_INK)
		_system_poem.add_theme_color_override("font_color", ThemeType.COLOR_SYSTEM_INK)
		_system_accent.color = ThemeType.COLOR_SYSTEM_BORDER
		_system_header.add_theme_color_override("font_color", ThemeType.COLOR_SYSTEM_INK)
		_system_mode.add_theme_color_override("font_color", ThemeType.COLOR_SYSTEM_MUTED)
		if stage == "unknown":
			_system_mode.text = "来源未知"
		elif stage == "system":
			_system_mode.text = "系统日志"
		else:
			_system_mode.text = "99 号"
			_system_header.add_theme_color_override("font_color", ThemeType.COLOR_GOLD)
			_system_accent.color = ThemeType.COLOR_GOLD


func _set_panel_size(has_image: bool) -> void:
	if _panel == null:
		return
	if has_image:
		_panel.offset_left = -760.0
		_panel.offset_right = 760.0
		_panel.offset_top = -420.0
		_panel.offset_bottom = 420.0
	else:
		_panel.offset_left = -520.0
		_panel.offset_right = 520.0
		_panel.offset_top = -390.0
		_panel.offset_bottom = 390.0
	_sync_decor_geometry()
	_fit_panel_to_viewport()
	call_deferred("_fit_panel_to_viewport")


func _sync_decor_geometry() -> void:
	if _panel == null or _decor == null:
		return
	_decor.anchor_left = 0.5
	_decor.anchor_top = 0.5
	_decor.anchor_right = 0.5
	_decor.anchor_bottom = 0.5
	_decor.offset_left = _panel.offset_left
	_decor.offset_top = _panel.offset_top
	_decor.offset_right = _panel.offset_right
	_decor.offset_bottom = _panel.offset_bottom


## 1280×720 或 125% UI 缩放（1536×864）等较小逻辑画布下整张缩放剧情纸，不重排正文。
func _fit_panel_to_viewport() -> void:
	if _panel == null:
		return
	var offset_size := Vector2(
		_panel.offset_right - _panel.offset_left,
		_panel.offset_bottom - _panel.offset_top)
	var panel_size := _panel.size if (_panel.size.x > 0.0 and _panel.size.y > 0.0) else offset_size
	var actual_size := Vector2(
		maxf(offset_size.x, panel_size.x),
		maxf(offset_size.y, panel_size.y))
	if actual_size.x <= 0.0 or actual_size.y <= 0.0:
		return
	var available := size
	if available.x <= 0.0 or available.y <= 0.0:
		available = get_viewport_rect().size
	available -= Vector2(56.0, 56.0)
	var factor := minf(1.0, minf(available.x / actual_size.x, available.y / actual_size.y))
	factor = maxf(factor, 0.1)
	_panel.pivot_offset = panel_size * 0.5
	_panel.scale = Vector2(factor, factor)
	if _decor != null:
		var decor_size := _decor.size if (_decor.size.x > 0.0 and _decor.size.y > 0.0) else offset_size
		_decor.pivot_offset = decor_size * 0.5
		_decor.scale = Vector2(factor, factor)


## 图片路径存在且能解码时显示插画；任何失败都静默回退为双纸正文。
func _apply_page_image(path: String) -> void:
	var texture := _load_story_texture(path)
	var valid := texture != null
	_image.texture = texture if valid else null
	_image.visible = valid
	if _image_column != null:
		_image_column.visible = valid
	_set_panel_size(valid)


func _load_story_texture(path: String) -> Texture2D:
	var clean := path.strip_edges()
	if clean == "":
		return null
	var candidates: Array[String] = [clean]
	if not clean.begins_with("res://") and not clean.begins_with("user://") and not clean.begins_with("/"):
		candidates.append("res://" + clean)
	for candidate in candidates:
		if ResourceLoader.exists(candidate):
			var imported := ResourceLoader.load(candidate) as Texture2D
			if imported != null:
				return imported
		if FileAccess.file_exists(candidate):
			# Web 导出包内插画位于 .pck 虚拟文件系统，优先从字节流解码而非依赖 globalize_path。
			var bytes := FileAccess.get_file_as_bytes(candidate)
			if not bytes.is_empty():
				var buf_img := Image.new()
				var ext := candidate.get_extension().to_lower()
				var err := buf_img.load_webp_from_buffer(bytes) if ext == "webp" \
					else (buf_img.load_jpg_from_buffer(bytes) if (ext == "jpg" or ext == "jpeg") \
					else buf_img.load_png_from_buffer(bytes))
				if err == OK and not buf_img.is_empty():
					return ImageTexture.create_from_image(buf_img)
			if OS.has_feature("web"):
				continue
			var image := Image.load_from_file(candidate)
			if image == null or image.is_empty():
				var global_path := ProjectSettings.globalize_path(candidate)
				if global_path != candidate:
					image = Image.load_from_file(global_path)
			if image != null and not image.is_empty():
				return ImageTexture.create_from_image(image)
	return null


func _maybe_play_glitch() -> void:
	# 只在第 5 关首屏播放一次：旧代码边境城的入口故障。
	if _index != 0 or _story_id != "before_5" or _glitch == null or _glitch_active:
		return
	_glitch_active = true
	if _next_button != null:
		_next_button.disabled = true
	_glitch.play(_panel, _reduced_flash(), sfx)


func _reduced_flash() -> bool:
	if reduce_flash_override != null:
		return bool(reduce_flash_override)
	return SettingsType.reduce_flash()


func is_glitching() -> bool:
	return _glitch_active


func _on_glitch_finished() -> void:
	_glitch_active = false
	if _next_button != null:
		_next_button.disabled = false
	_fit_panel_to_viewport()


func _on_next() -> void:
	if _glitch_active:
		return
	if sfx.is_valid():
		sfx.call("page_turn")
	_index += 1
	if _index >= _pages.size():
		visible = false
		finished.emit()
		return
	_render()


func _on_skip() -> void:
	if _glitch != null:
		_glitch.stop()
	_glitch_active = false
	if _next_button != null:
		_next_button.disabled = false
	visible = false
	finished.emit()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var guard_mouse := event as InputEventMouseButton
		# 触屏翻页或跳过后屏蔽同帧模拟鼠标事件，避免单次轻触触发 Button.pressed 导致连翻两页。
		if guard_mouse.device == InputEvent.DEVICE_ID_EMULATION \
				and Time.get_ticks_msec() <= _touch_guard_until_ms:
			get_viewport().set_input_as_handled()
			return
	if not visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			return
		_touch_guard_until_ms = Time.get_ticks_msec() + 260
		if _skip_button != null and _skip_button.visible \
				and _skip_button.get_global_rect().grow(12.0).has_point(touch.position):
			_on_skip()
		else:
			_on_next()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_accept"):
		_on_next()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		_on_skip()
		get_viewport().set_input_as_handled()
