class_name EndingSequenceBuilder
extends RefCounted
## 结局演出的节点装配：双纸外壳、左页舞台层（插图 / 遮罩 / 核心 / 裂缝 / 手 / 晨光 / 终页卡）、
## 右页米卡手帐 + 系统日志、页脚进度条与跳过按钮，以及跳过确认浮层。
# 节点仍挂在宿主（LuckyEndingPanel）下，层级与绘制顺序不变；
# 宿主不做强类型：字段 / 常量 / 方法一律经 _host.XXX 访问，返回 Variant，派生局部量不写 :=。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const StoryLibraryType = preload("res://scripts/story_library.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func build_sequence() -> void:
	_host.theme = ThemeType.build_theme()
	_host.add_child(ThemeType.make_dim(0.88))
	var sheet: Dictionary = ThemeType.make_sheet(_host.SHEET_SIZE, 28.0)
	_host._sheet_root = sheet["shell"]
	_host._sheet_root.name = "EndingSequence"
	_host.add_child(_host._sheet_root)
	var content: VBoxContainer = sheet["content"]

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	content.add_child(header)
	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", 1)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	_host._phase_kicker = ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_CORAL)
	title_column.add_child(_host._phase_kicker)
	_host._phase_title = ThemeType.make_label("", ThemeType.FONT_TITLE, ThemeType.COLOR_INK)
	title_column.add_child(_host._phase_title)
	var badge := ThemeType.make_badge("ENDING 010", "gold", ThemeType.FONT_CAPTION)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(badge)
	_host._phase_clock = ThemeType.make_label("00.0 / %04.1fs" % float(_host.TOTAL_DURATION),
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_host._phase_clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_host._phase_clock)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)

	_host._visual_stage = PanelContainer.new()
	_host._visual_stage.name = "EndingVisualStage"
	_host._visual_stage.clip_contents = true
	_host._visual_stage.custom_minimum_size = Vector2(980.0, 0.0)
	_host._visual_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host._visual_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var stage_style := ThemeType.flat_panel_style(Color("#0c1518"), Color("#33585d"), 2, 18)
	stage_style.set_content_margin_all(0.0)
	_host._visual_stage.add_theme_stylebox_override("panel", stage_style)
	body.add_child(_host._visual_stage)

	_host._stage_control = Control.new()
	_host._stage_control.name = "StageLayer"
	_host._stage_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._stage_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._stage_control.clip_contents = true
	_host._visual_stage.add_child(_host._stage_control)
	_host._stage_control.resized.connect(Callable(_host, "_layout_stage_fx"))

	_host._level_image = TextureRect.new()
	_host._level_image.name = "Level10Illustration"
	_host._level_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._level_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_host._level_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_host._level_image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_host._level_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._level_image.texture = load_texture(StoryLibraryType.image_path_for_level(10))
	_host._stage_control.add_child(_host._level_image)

	_host._scene_dim = ColorRect.new()
	_host._scene_dim.name = "SceneDim"
	_host._scene_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._scene_dim.color = Color(0.015, 0.025, 0.03, 0.55)
	_host._scene_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._stage_control.add_child(_host._scene_dim)

	_host._directive_tint = ColorRect.new()
	_host._directive_tint.name = "DirectiveWarningTint"
	_host._directive_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._directive_tint.color = Color(0.58, 0.08, 0.13, 0.0)
	_host._directive_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._stage_control.add_child(_host._directive_tint)

	_host._clock_ghost = ThemeType.make_label("22:00", 74, Color(0.91, 0.54, 0.58, 1.0))
	_host._clock_ghost.name = "TimeLockGhost"
	_host._clock_ghost.position = Vector2(36.0, 26.0)
	_host._clock_ghost.add_theme_font_override("font", _host._system_font)
	_host._clock_ghost.modulate.a = 0.0
	_host._stage_control.add_child(_host._clock_ghost)

	_host._pulse_cables.clear()
	for cable_idx in range(10):
		var cable := Line2D.new()
		cable.name = "PulseCable%d" % cable_idx
		cable.width = 2.8 if cable_idx % 2 == 0 else 2.2
		cable.default_color = Color("#c94f5e")
		cable.antialiased = true
		cable.modulate.a = 0.0
		_host._stage_control.add_child(cable)
		_host._pulse_cables.append(cable)

	_host._shell_sketch = build_crayon_sketch(Vector2(216.0, 122.0), true)
	_host._shell_sketch.name = "ShellRelicSketch"
	_host._shell_sketch.anchor_left = 0.5
	_host._shell_sketch.anchor_top = 0.5
	_host._shell_sketch.anchor_right = 0.5
	_host._shell_sketch.anchor_bottom = 0.5
	_host._shell_sketch.offset_left = -336.0
	_host._shell_sketch.offset_top = 34.0
	_host._shell_sketch.offset_right = -120.0
	_host._shell_sketch.offset_bottom = 156.0
	_host._shell_sketch.pivot_offset = Vector2(108.0, 61.0)
	_host._shell_sketch.rotation_degrees = -7.5
	_host._shell_sketch.modulate = Color(0.92, 0.89, 0.84, 0.0)
	_host._stage_control.add_child(_host._shell_sketch)

	_host._shutdown_mask = ColorRect.new()
	_host._shutdown_mask.name = "ShutdownMask"
	_host._shutdown_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._shutdown_mask.color = Color(0.01, 0.014, 0.018, 0.0)
	_host._shutdown_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._stage_control.add_child(_host._shutdown_mask)

	_host._warm_wash = ColorRect.new()
	_host._warm_wash.name = "MorningWash"
	_host._warm_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._warm_wash.color = Color(0.93, 0.75, 0.47, 0.0)
	_host._warm_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._stage_control.add_child(_host._warm_wash)

	_host._core_warm = make_circle(172.0, Color(0.92, 0.71, 0.36, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0)
	_host._core_warm.name = "WarmCoreGlow"
	place_centered(_host._core_warm, 172.0)
	_host._stage_control.add_child(_host._core_warm)

	_host._core = make_circle(142.0, Color(0.48, 0.08, 0.12, 0.95), Color("#c94f5e"), 4)
	_host._core.name = "BossCore"
	place_centered(_host._core, 142.0)
	_host._core_label = ThemeType.make_label("99", ThemeType.FONT_HEAD, ThemeType.COLOR_CREAM_LIGHT)
	_host._core_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._core_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_host._core.add_child(_host._core_label)
	_host._stage_control.add_child(_host._core)

	for index in range(7):
		var crack := Line2D.new()
		crack.name = "Crack%d" % index
		crack.width = 3.0 if index % 2 == 0 else 2.0
		crack.default_color = Color(0.93, 0.91, 0.84, 0.0)
		crack.antialiased = true
		_host._stage_control.add_child(crack)
		_host._cracks.append(crack)

	_host._hand = build_hand()
	_host._stage_control.add_child(_host._hand)

	_host._sun = make_circle(118.0, Color(1.0, 0.86, 0.56, 0.0), Color(1.0, 0.94, 0.75, 0.0), 0)
	_host._sun.name = "MorningSun"
	_host._sun.anchor_left = 1.0
	_host._sun.anchor_top = 0.0
	_host._sun.anchor_right = 1.0
	_host._sun.anchor_bottom = 0.0
	_host._sun.offset_left = -190.0
	_host._sun.offset_top = 48.0
	_host._sun.offset_right = -72.0
	_host._sun.offset_bottom = 166.0
	_host._stage_control.add_child(_host._sun)

	_host._final_card = PanelContainer.new()
	_host._final_card.name = "FinalJournalLine"
	_host._final_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._final_card.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 34.0))
	_host._final_card.visible = false
	_host._stage_control.add_child(_host._final_card)
	var final_box := VBoxContainer.new()
	final_box.alignment = BoxContainer.ALIGNMENT_CENTER
	final_box.add_theme_constant_override("separation", 12)
	_host._final_card.add_child(final_box)
	var final_kicker := ThemeType.make_label("米卡的手帐 · 最后一页", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL)
	final_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	final_kicker.add_theme_font_override("font", _host._hand_font)
	final_box.add_child(final_kicker)
	var sketch_mount := build_final_sketch_mount()
	final_box.add_child(sketch_mount)
	_host._final_line = ThemeType.make_label("今天，没有人被修好。", 42, ThemeType.COLOR_INK)
	_host._final_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._final_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host._final_line.add_theme_font_override("font", _host._hand_font)
	final_box.add_child(_host._final_line)
	_host._final_greeting = ThemeType.make_label("早安，新京城。", ThemeType.FONT_BODY,
		ThemeType.COLOR_INK)
	_host._final_greeting.name = "FinalMorningGreeting"
	_host._final_greeting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._final_greeting.add_theme_font_override("font", _host._hand_font)
	final_box.add_child(_host._final_greeting)
	var final_sub := ThemeType.make_label("END OF CHAPTER 10  ·  LUCKY MIKA",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	final_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	final_box.add_child(final_sub)

	var paper_column := VBoxContainer.new()
	paper_column.custom_minimum_size = Vector2(570.0, 0.0)
	paper_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper_column.add_theme_constant_override("separation", 10)
	body.add_child(paper_column)

	var mika_paper := PanelContainer.new()
	mika_paper.name = "EndingMikaPaper"
	mika_paper.custom_minimum_size = Vector2(0.0, 212.0)
	mika_paper.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 15.0))
	paper_column.add_child(mika_paper)
	var mika_box := VBoxContainer.new()
	mika_box.add_theme_constant_override("separation", 7)
	mika_paper.add_child(mika_box)
	var mika_head := HBoxContainer.new()
	mika_head.add_theme_constant_override("separation", 8)
	mika_box.add_child(mika_head)
	var thread := ColorRect.new()
	thread.custom_minimum_size = Vector2(28.0, 3.0)
	thread.color = ThemeType.COLOR_CORAL
	thread.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mika_head.add_child(thread)
	var mika_title := ThemeType.make_label("米卡的手帐", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL)
	mika_title.add_theme_font_override("font", _host._hand_font)
	mika_head.add_child(mika_title)
	var mika_mode := ThemeType.make_label("FINAL PAGE", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	mika_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mika_mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mika_head.add_child(mika_mode)
	_host._mika_body = ThemeType.make_label("", ThemeType.FONT_STORY_MIKA, ThemeType.COLOR_INK)
	_host._mika_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host._mika_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_host._mika_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host._mika_body.add_theme_font_override("font", _host._hand_font)
	_host._mika_body.add_theme_constant_override("line_spacing", 4)
	mika_box.add_child(_host._mika_body)

	var system_paper := PanelContainer.new()
	system_paper.name = "EndingSystemPaper"
	system_paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var system_style := ThemeType.flat_panel_style(
		ThemeType.COLOR_SYSTEM_PAPER, ThemeType.COLOR_SYSTEM_BORDER, 2, 12)
	system_style.set_content_margin_all(15.0)
	system_paper.add_theme_stylebox_override("panel", system_style)
	paper_column.add_child(system_paper)
	var system_box := VBoxContainer.new()
	system_box.add_theme_constant_override("separation", 7)
	system_paper.add_child(system_box)
	var system_head := HBoxContainer.new()
	system_head.add_theme_constant_override("separation", 8)
	system_box.add_child(system_head)
	var system_dot := ColorRect.new()
	system_dot.custom_minimum_size = Vector2(8.0, 8.0)
	system_dot.color = ThemeType.COLOR_CORAL
	system_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	system_head.add_child(system_dot)
	var system_title := ThemeType.make_label("VOLTKES // SYSTEM LOG", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_SYSTEM_INK)
	system_title.add_theme_font_override("font", _host._system_font)
	system_head.add_child(system_title)
	var system_live := ThemeType.make_label("LIVE", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL)
	system_live.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	system_live.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	system_live.add_theme_font_override("font", _host._system_font)
	system_head.add_child(system_live)
	_host._system_body = RichTextLabel.new()
	_host._system_body.bbcode_enabled = true
	_host._system_body.fit_content = true
	_host._system_body.scroll_active = false
	_host._system_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host._system_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host._system_body.add_theme_font_override("normal_font", _host._system_font)
	_host._system_body.add_theme_font_size_override("normal_font_size", ThemeType.FONT_CAPTION)
	_host._system_body.add_theme_color_override("default_color", ThemeType.COLOR_SYSTEM_INK)
	system_box.add_child(_host._system_body)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	content.add_child(footer)
	var footer_note := ThemeType.make_label("AUTO  %ds" % int(round(float(_host.TOTAL_DURATION))),
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	footer_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(footer_note)
	_host._progress_bar = ProgressBar.new()
	_host._progress_bar.custom_minimum_size = Vector2(520.0, 10.0)
	_host._progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host._progress_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_host._progress_bar.show_percentage = false
	_host._progress_bar.max_value = _host.TOTAL_DURATION
	_host._progress_bar.value = 0.0
	_host._progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._progress_bar.add_theme_stylebox_override("background",
		ThemeType.flat_panel_style(ThemeType.COLOR_CREAM_SHADE, ThemeType.COLOR_THREAD, 1, 5))
	_host._progress_bar.add_theme_stylebox_override("fill",
		ThemeType.flat_panel_style(ThemeType.COLOR_CORAL, ThemeType.COLOR_CORAL, 0, 5))
	footer.add_child(_host._progress_bar)
	_host._skip_button = ThemeType.make_button("跳过结局（需确认）", "cream", ThemeType.FONT_BODY)
	_host._skip_button.custom_minimum_size = Vector2(232.0, 48.0)
	_host._skip_button.pressed.connect(Callable(_host, "_request_skip"))
	footer.add_child(_host._skip_button)


func build_confirm() -> void:
	_host._confirm_overlay = Control.new()
	_host._confirm_overlay.name = "EndingSkipConfirm"
	_host._confirm_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._confirm_overlay.visible = false
	_host._confirm_overlay.z_index = 30
	_host.add_child(_host._confirm_overlay)
	_host._confirm_overlay.add_child(ThemeType.make_dim(0.72))
	var paper := PanelContainer.new()
	paper.anchor_left = 0.5
	paper.anchor_top = 0.5
	paper.anchor_right = 0.5
	paper.anchor_bottom = 0.5
	paper.offset_left = -330.0
	paper.offset_top = -150.0
	paper.offset_right = 330.0
	paper.offset_bottom = 150.0
	paper.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 28.0))
	_host._confirm_overlay.add_child(paper)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	paper.add_child(box)
	var title := ThemeType.make_label("跳过结局？", ThemeType.FONT_HEAD, ThemeType.COLOR_INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_host._confirm_message = ThemeType.make_label("", ThemeType.FONT_BODY, ThemeType.COLOR_MUTED)
	_host._confirm_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._confirm_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_host._confirm_message)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	_host._confirm_cancel_button = ThemeType.make_button("继续观看", "mint", ThemeType.FONT_BODY)
	_host._confirm_cancel_button.custom_minimum_size = Vector2(170.0, 52.0)
	_host._confirm_cancel_button.pressed.connect(Callable(_host, "_close_skip_confirm"))
	row.add_child(_host._confirm_cancel_button)
	_host._confirm_button = ThemeType.make_button("确认跳过", "coral", ThemeType.FONT_BODY)
	_host._confirm_button.custom_minimum_size = Vector2(170.0, 52.0)
	_host._confirm_button.pressed.connect(Callable(_host, "_on_skip_confirmed"))
	row.add_child(_host._confirm_button)


func make_circle(diameter: float, fill: Color, border: Color, border_width: int) -> PanelContainer:
	var circle := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(int(diameter * 0.5))
	style.shadow_color = Color(0.78, 0.16, 0.2, 0.34)
	style.shadow_size = 18
	circle.add_theme_stylebox_override("panel", style)
	circle.custom_minimum_size = Vector2(diameter, diameter)
	circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return circle


func place_centered(control: Control, diameter: float) -> void:
	control.anchor_left = 0.5
	control.anchor_top = 0.5
	control.anchor_right = 0.5
	control.anchor_bottom = 0.5
	control.offset_left = -diameter * 0.5
	control.offset_top = -diameter * 0.5
	control.offset_right = diameter * 0.5
	control.offset_bottom = diameter * 0.5


func build_hand() -> Control:
	var hand := Control.new()
	hand.name = "MikaHand"
	hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand.size = Vector2(180.0, 220.0)
	hand.anchor_left = 0.5
	hand.anchor_top = 0.5
	hand.anchor_right = 0.5
	hand.anchor_bottom = 0.5
	hand.offset_left = 80.0
	hand.offset_top = -104.0
	hand.offset_right = 260.0
	hand.offset_bottom = 116.0
	hand.rotation_degrees = -17.0
	hand.modulate = Color(1, 1, 1, 0)

	var palm := PanelContainer.new()
	palm.position = Vector2(48.0, 76.0)
	palm.size = Vector2(92.0, 104.0)
	var palm_style := StyleBoxFlat.new()
	palm_style.bg_color = Color(0.97, 0.91, 0.8, 0.94)
	palm_style.border_color = Color(0.46, 0.31, 0.24, 0.6)
	palm_style.set_border_width_all(2)
	palm_style.set_corner_radius_all(40)
	palm.add_theme_stylebox_override("panel", palm_style)
	hand.add_child(palm)
	var finger_sizes := [42, 50, 52, 46, 36]
	for index in range(5):
		var finger := PanelContainer.new()
		finger.position = Vector2(50.0 + index * 18.0, 64.0 - float(finger_sizes[index]) * 0.45)
		finger.size = Vector2(15.0, float(finger_sizes[index]))
		var finger_style := StyleBoxFlat.new()
		finger_style.bg_color = Color(0.97, 0.91, 0.8, 0.94)
		finger_style.border_color = Color(0.46, 0.31, 0.24, 0.5)
		finger_style.set_border_width_all(2)
		finger_style.set_corner_radius_all(8)
		finger.add_theme_stylebox_override("panel", finger_style)
		hand.add_child(finger)
	var thumb := PanelContainer.new()
	thumb.position = Vector2(24.0, 94.0)
	thumb.size = Vector2(38.0, 16.0)
	var thumb_style := StyleBoxFlat.new()
	thumb_style.bg_color = Color(0.97, 0.91, 0.8, 0.94)
	thumb_style.border_color = Color(0.46, 0.31, 0.24, 0.5)
	thumb_style.set_border_width_all(2)
	thumb_style.set_corner_radius_all(8)
	thumb.add_theme_stylebox_override("panel", thumb_style)
	hand.add_child(thumb)
	return hand


func build_crayon_sketch(canvas_size: Vector2, compact: bool) -> Control:
	var sketch := CrayonSketchCanvas.new()
	sketch.custom_minimum_size = canvas_size
	sketch.size = canvas_size
	sketch.compact_mode = compact
	sketch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sketch


func build_final_sketch_mount() -> Control:
	var holder := Control.new()
	holder.name = "FinalSketchMount"
	holder.custom_minimum_size = Vector2(504.0, 290.0)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sketch := build_crayon_sketch(Vector2(476.0, 268.0), false)
	sketch.name = "FinalCrayonSketch"
	sketch.position = Vector2(14.0, 12.0)
	sketch.pivot_offset = Vector2(238.0, 134.0)
	sketch.rotation_degrees = -1.3
	holder.add_child(sketch)
	_host._final_sketch = sketch

	# 两段半透明手帐胶带把旧蜡笔画固定在终页中央，呼应“把那张画夹进手帐”。
	var tape_left := make_washi_tape(Vector2(74.0, 20.0), Color(0.51, 0.78, 0.76, 0.74), -18.0)
	tape_left.name = "TapeLeft"
	tape_left.position = Vector2(4.0, 8.0)
	holder.add_child(tape_left)

	var tape_right := make_washi_tape(Vector2(74.0, 20.0), Color(0.78, 0.61, 0.40, 0.72), 16.0)
	tape_right.name = "TapeRight"
	tape_right.position = Vector2(424.0, 6.0)
	holder.add_child(tape_right)
	return holder


func make_washi_tape(tape_size: Vector2, tint: Color, angle_deg: float) -> PanelContainer:
	var tape := PanelContainer.new()
	tape.size = tape_size
	tape.custom_minimum_size = tape_size
	tape.pivot_offset = tape_size * 0.5
	tape.rotation_degrees = angle_deg
	tape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.border_color = Color(1.0, 0.97, 0.90, 0.42)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	tape.add_theme_stylebox_override("panel", style)
	return tape


func load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null and not image.is_empty():
			return ImageTexture.create_from_image(image)
	return null


class CrayonSketchCanvas extends Control:
	## 病房遗留的“全城笑脸方盒 + 角落无脸小人”旧蜡笔画：
	## 第 1 段作为裂壳内壁遗物出现（face_progress=0），第 6 段由米卡用深青墨笔逐笔添上带泪微笑的脸。
	const BASE_W := 476.0
	const BASE_H := 268.0
	const COL_PAPER := Color("#fbf2df")
	const COL_PAPER_EDGE := Color("#d2be9c")
	const COL_GRID := Color(0.84, 0.77, 0.65, 0.44)
	const COL_CREASE := Color(0.76, 0.67, 0.53, 0.36)
	const COL_CRAYON_RED := Color("#c94f5e")
	const COL_CRAYON_CHILD := Color("#cc7a4b")
	const COL_CRAYON_GOLD := Color("#d3a84e")
	const COL_GOWN_FILL := Color("#d2e1e4")
	const COL_GOWN_LINE := Color("#6f9297")
	const COL_HEAD_FILL := Color("#fff6e3")
	const COL_HEAD_LINE := Color("#7b6a58")
	const COL_PEN_INK := Color("#183b4a")
	const COL_TEAR_FILL := Color("#83c8c1")
	const COL_TEAR_HIGHLIGHT := Color("#fff6e3")
	const COL_BLUSH := Color("#e98993")

	var face_progress := 0.0
	var compact_mode := false

	func set_face_progress(value: float) -> void:
		var clamped := clampf(value, 0.0, 1.0)
		if is_equal_approx(face_progress, clamped):
			return
		face_progress = clamped
		queue_redraw()

	func _draw() -> void:
		if size.x <= 1.0 or size.y <= 1.0:
			return
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(size.x / BASE_W, size.y / BASE_H))
		_draw_frayed_paper()
		_draw_smiley_boxes()
		_draw_ward_corner_figure()
		if face_progress > 0.001:
			_draw_mika_ink_face()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_frayed_paper() -> void:
		draw_rect(Rect2(6.0, 8.0, BASE_W - 8.0, BASE_H - 10.0), Color(0.09, 0.23, 0.29, 0.15), true)
		var pts := PackedVector2Array([
			Vector2(4.0, 5.0), Vector2(68.0, 3.0), Vector2(138.0, 6.0), Vector2(224.0, 3.5),
			Vector2(310.0, 5.5), Vector2(396.0, 3.0), Vector2(471.0, 5.0),
			Vector2(473.0, 74.0), Vector2(470.5, 138.0), Vector2(473.0, 206.0), Vector2(471.0, 263.0),
			Vector2(398.0, 265.0), Vector2(304.0, 262.0), Vector2(218.0, 265.0), Vector2(124.0, 263.0),
			Vector2(48.0, 265.0), Vector2(4.0, 262.5),
			Vector2(2.5, 194.0), Vector2(5.0, 134.0), Vector2(3.0, 68.0),
		])
		draw_colored_polygon(pts, COL_PAPER)
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		draw_polyline(closed, COL_PAPER_EDGE, 2.0, true)

		# 方格纸底纹与折痕，呼应第 3 动画里在方格纸上复刻的梦境盒。
		var gx := 24.0
		while gx < BASE_W - 14.0:
			draw_line(Vector2(gx, 10.0), Vector2(gx, BASE_H - 10.0), COL_GRID, 1.0)
			gx += 22.0
		var gy := 22.0
		while gy < BASE_H - 12.0:
			draw_line(Vector2(10.0, gy), Vector2(BASE_W - 10.0, gy), COL_GRID, 1.0)
			gy += 22.0
		draw_line(Vector2(304.0, 8.0), Vector2(302.0, BASE_H - 8.0), COL_CREASE, 1.6)
		draw_line(Vector2(10.0, 136.0), Vector2(BASE_W - 10.0, 134.0), COL_CREASE, 1.2)

	func _draw_smiley_boxes() -> void:
		var box_w := 54.0
		var gap_x := 13.0
		var gap_y := 15.0
		var ox := 24.0
		var oy := 36.0
		# 中央偏上留一轮歪扭小太阳，体现最初病童只画了童趣开头。
		var sun_c := Vector2(124.0, 21.0)
		draw_arc(sun_c, 7.5, 0.0, TAU, 18, COL_CRAYON_GOLD, 2.0, true)
		for ray in range(7):
			var ang := -PI + float(ray) * (PI / 6.0)
			var dir := Vector2(cos(ang), sin(ang))
			draw_line(sun_c + dir * 10.0, sun_c + dir * 14.5, COL_CRAYON_GOLD, 1.6)

		for row in range(3):
			for col in range(4):
				var bx := ox + float(col) * (box_w + gap_x)
				var by := oy + float(row) * (box_w + gap_y)
				var is_child_origin := (row == 1 and (col == 1 or col == 2))
				var erased_tear_box := (row == 2 and col == 2)
				var rect := Rect2(bx, by, box_w, box_w)
				if is_child_origin:
					draw_rect(rect.grow(-1.0), Color(0.98, 0.92, 0.80, 0.55), true)
					_draw_wobbly_box(rect, COL_CRAYON_CHILD, 1.8)
					if col == 1:
						var roof := PackedVector2Array([
							Vector2(bx - 2.0, by + 1.0),
							Vector2(bx + box_w * 0.5, by - 10.0),
							Vector2(bx + box_w + 2.0, by + 1.5),
						])
						draw_polyline(roof, COL_CRAYON_CHILD, 2.0, true)
					_draw_box_smiley(rect.get_center(), COL_CRAYON_CHILD, false)
				else:
					draw_rect(rect, Color(0.96, 0.86, 0.83, 0.42), true)
					if erased_tear_box:
						# 一处被橡皮擦毛又重涂红笑脸的痕迹，暗合伏笔②“擦掉眼泪涂成大笑”。
						draw_circle(rect.get_center() + Vector2(6.0, 4.0), 14.0, Color(0.91, 0.83, 0.72, 0.85))
					draw_rect(rect, COL_CRAYON_RED, false, 2.2)
					draw_rect(rect.grow(-1.2), Color(COL_CRAYON_RED.r, COL_CRAYON_RED.g, COL_CRAYON_RED.b, 0.38), false, 1.2)
					_draw_box_smiley(rect.get_center(), COL_CRAYON_RED, erased_tear_box)

	func _draw_wobbly_box(r: Rect2, col: Color, wobble: float) -> void:
		var poly := PackedVector2Array([
			r.position + Vector2(-wobble * 0.5, wobble * 0.4),
			Vector2(r.end.x + wobble * 0.4, r.position.y - wobble * 0.3),
			r.end + Vector2(-wobble * 0.3, wobble * 0.5),
			Vector2(r.position.x + wobble * 0.4, r.end.y - wobble * 0.2),
			r.position + Vector2(-wobble * 0.5, wobble * 0.4),
		])
		draw_polyline(poly, col, 2.2, true)

	func _draw_box_smiley(c: Vector2, col: Color, heavy: bool) -> void:
		var w := 2.8 if heavy else 2.1
		draw_circle(c + Vector2(-9.0, -6.0), 2.4, col)
		draw_circle(c + Vector2(9.0, -6.0), 2.4, col)
		draw_arc(c + Vector2(0.0, -1.0), 12.0, 0.22, PI - 0.22, 14, col, w, true)

	func _draw_ward_corner_figure() -> void:
		# 右下病房一角：浅灰蓝蜡笔框出孤零零的小隔间与雨丝。
		var frame := PackedVector2Array([
			Vector2(318.0, 242.0), Vector2(318.0, 34.0), Vector2(454.0, 34.0), Vector2(454.0, 242.0),
		])
		draw_polyline(frame, Color(COL_GOWN_LINE.r, COL_GOWN_LINE.g, COL_GOWN_LINE.b, 0.62), 2.0, true)
		for rain_i in range(4):
			var rx := 330.0 + float(rain_i) * 14.0
			var ry := 44.0 + float(rain_i % 2) * 8.0
			draw_line(Vector2(rx, ry), Vector2(rx - 5.0, ry + 11.0), Color(0.56, 0.71, 0.74, 0.55), 1.5)

		var cx := 388.0
		# 脚下淡投影与宽大旧病号服（袖口垂落遮住小手）。
		_draw_oval(Vector2(cx, 232.0), Vector2(36.0, 6.5), Color(0.42, 0.54, 0.57, 0.22))
		var gown := PackedVector2Array([
			Vector2(cx - 21.0, 148.0),
			Vector2(cx + 21.0, 148.0),
			Vector2(cx + 41.0, 206.0),
			Vector2(cx + 31.0, 226.0),
			Vector2(cx - 31.0, 226.0),
			Vector2(cx - 41.0, 206.0),
		])
		draw_colored_polygon(gown, COL_GOWN_FILL)
		var gown_outline := PackedVector2Array(gown)
		gown_outline.append(gown[0])
		draw_polyline(gown_outline, COL_GOWN_LINE, 2.4, true)
		# 宽大病号服领口、前襟线与两侧下垂长袖折线。
		draw_polyline(PackedVector2Array([
			Vector2(cx - 9.0, 150.0), Vector2(cx, 162.0), Vector2(cx + 9.0, 150.0)
		]), COL_GOWN_LINE, 1.8, true)
		draw_line(Vector2(cx, 162.0), Vector2(cx, 224.0), Color(COL_GOWN_LINE.r, COL_GOWN_LINE.g, COL_GOWN_LINE.b, 0.55), 1.5)
		draw_line(Vector2(cx - 22.0, 166.0), Vector2(cx - 29.0, 212.0), COL_GOWN_LINE, 1.8)
		draw_line(Vector2(cx + 22.0, 166.0), Vector2(cx + 29.0, 212.0), COL_GOWN_LINE, 1.8)

		# 小人圆脑袋：默认留出一整片干净空白，与左侧 12 个千篇一律的红笑脸形成反差。
		var head_c := Vector2(cx, 112.0)
		var head_r := 39.0
		draw_circle(head_c, head_r, COL_HEAD_FILL)
		draw_arc(head_c, head_r, 0.0, TAU, 40, COL_HEAD_LINE, 2.6, true)
		draw_arc(head_c + Vector2(0.8, -0.6), head_r - 0.6, 0.2, TAU - 0.3, 36,
			Color(COL_HEAD_LINE.r, COL_HEAD_LINE.g, COL_HEAD_LINE.b, 0.42), 1.4, true)

	func _draw_mika_ink_face() -> void:
		var cx := 388.0
		var head_c := Vector2(cx, 112.0)
		var pen_tip := head_c
		var pen_active := false

		# 第 1 笔：左眼柔和微弯墨线。
		var eye_l := PackedVector2Array([
			Vector2(cx - 23.0, 109.5), Vector2(cx - 18.0, 106.2),
			Vector2(cx - 13.0, 106.4), Vector2(cx - 9.0, 109.8),
		])
		var p_eye_l := clampf(face_progress / 0.24, 0.0, 1.0)
		if p_eye_l > 0.0:
			pen_tip = _draw_partial_polyline(eye_l, p_eye_l, COL_PEN_INK, 3.1)
			pen_active = p_eye_l < 1.0

		# 第 2 笔：右眼柔和微弯墨线。
		var eye_r := PackedVector2Array([
			Vector2(cx + 9.0, 109.8), Vector2(cx + 13.5, 106.4),
			Vector2(cx + 18.5, 106.2), Vector2(cx + 23.5, 110.2),
		])
		var p_eye_r := clampf((face_progress - 0.22) / 0.24, 0.0, 1.0)
		if p_eye_r > 0.0:
			pen_tip = _draw_partial_polyline(eye_r, p_eye_r, COL_PEN_INK, 3.1)
			pen_active = p_eye_r < 1.0

		# 第 3 笔：嘴角轻轻向右上微弯的释然微笑（区别于左侧方盒的夸张大笑）。
		var smile := PackedVector2Array([
			Vector2(cx - 13.5, 127.5), Vector2(cx - 6.0, 131.2),
			Vector2(cx + 2.5, 131.0), Vector2(cx + 10.5, 127.2),
			Vector2(cx + 14.5, 123.6),
		])
		var p_smile := clampf((face_progress - 0.44) / 0.30, 0.0, 1.0)
		if p_smile > 0.0:
			pen_tip = _draw_partial_polyline(smile, p_smile, COL_PEN_INK, 3.1)
			pen_active = p_smile < 1.0

		# 第 4 笔：右眼外眼角挂着的一滴晶莹小泪珠。
		var p_tear := clampf((face_progress - 0.72) / 0.28, 0.0, 1.0)
		if p_tear > 0.0:
			var tear_top := Vector2(cx + 24.0, 114.0)
			var tear_outline := PackedVector2Array([
				tear_top,
				Vector2(cx + 28.5, 120.5),
				Vector2(cx + 29.2, 125.2),
				Vector2(cx + 26.5, 128.6),
				Vector2(cx + 22.2, 128.6),
				Vector2(cx + 19.8, 125.0),
				Vector2(cx + 20.6, 120.4),
				tear_top,
			])
			var fill_alpha := clampf((p_tear - 0.25) / 0.75, 0.0, 1.0)
			if fill_alpha > 0.0:
				var tear_poly := PackedVector2Array()
				for idx in range(tear_outline.size() - 1):
					tear_poly.append(tear_outline[idx])
				draw_colored_polygon(tear_poly, Color(COL_TEAR_FILL.r, COL_TEAR_FILL.g, COL_TEAR_FILL.b, 0.88 * fill_alpha))
				draw_circle(Vector2(cx + 23.2, 124.2), 1.6,
					Color(COL_TEAR_HIGHLIGHT.r, COL_TEAR_HIGHLIGHT.g, COL_TEAR_HIGHLIGHT.b, 0.92 * fill_alpha))
			pen_tip = _draw_partial_polyline(tear_outline, p_tear, COL_PEN_INK, 2.3)
			pen_active = p_tear < 1.0

		# 脸颊两抹极淡暖意，让被画上表情的小人真正“活过来”。
		var blush_alpha := clampf((face_progress - 0.66) / 0.34, 0.0, 1.0) * 0.26
		if blush_alpha > 0.001:
			_draw_oval(Vector2(cx - 24.0, 120.5), Vector2(6.5, 3.6),
				Color(COL_BLUSH.r, COL_BLUSH.g, COL_BLUSH.b, blush_alpha))
			_draw_oval(Vector2(cx + 15.0, 119.5), Vector2(5.5, 3.2),
				Color(COL_BLUSH.r, COL_BLUSH.g, COL_BLUSH.b, blush_alpha))

		if not compact_mode and face_progress > 0.02 and face_progress < 0.985 and (pen_active or face_progress < 0.985):
			var nib_alpha := clampf((0.985 - face_progress) / 0.08, 0.0, 1.0)
			_draw_pen_nib(pen_tip, nib_alpha)

	func _draw_partial_polyline(pts: PackedVector2Array, progress: float, col: Color, width: float) -> Vector2:
		if pts.size() < 2:
			return Vector2.ZERO
		var total_len := 0.0
		for i in range(pts.size() - 1):
			total_len += pts[i].distance_to(pts[i + 1])
		var target_len := total_len * clampf(progress, 0.0, 1.0)
		var out := PackedVector2Array([pts[0]])
		var acc := 0.0
		var last_pt := pts[0]
		for i in range(pts.size() - 1):
			var seg_a := pts[i]
			var seg_b := pts[i + 1]
			var seg_len := seg_a.distance_to(seg_b)
			if acc + seg_len <= target_len + 0.001:
				out.append(seg_b)
				last_pt = seg_b
				acc += seg_len
			else:
				var remain := maxf(0.0, target_len - acc)
				var t := remain / maxf(0.001, seg_len)
				last_pt = seg_a.lerp(seg_b, t)
				out.append(last_pt)
				break
		if out.size() >= 2:
			draw_polyline(out, col, width, true)
		else:
			draw_circle(pts[0], width * 0.5, col)
		return last_pt

	func _draw_pen_nib(tip: Vector2, alpha: float) -> void:
		var dir := Vector2(0.74, -0.67).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var nib_base := tip + dir * 16.0
		var nib := PackedVector2Array([
			tip,
			tip + dir * 10.0 + nrm * 4.2,
			nib_base + nrm * 3.4,
			nib_base - nrm * 3.4,
			tip + dir * 10.0 - nrm * 4.2,
		])
		draw_colored_polygon(nib, Color(COL_CRAYON_GOLD.r, COL_CRAYON_GOLD.g, COL_CRAYON_GOLD.b, 0.94 * alpha))
		var barrel := PackedVector2Array([
			nib_base + nrm * 4.6,
			nib_base + dir * 38.0 + nrm * 5.6,
			nib_base + dir * 38.0 - nrm * 5.6,
			nib_base - nrm * 4.6,
		])
		draw_colored_polygon(barrel, Color(COL_PEN_INK.r, COL_PEN_INK.g, COL_PEN_INK.b, 0.94 * alpha))
		draw_line(tip, tip + dir * 8.5, Color(COL_PEN_INK.r, COL_PEN_INK.g, COL_PEN_INK.b, 0.9 * alpha), 1.3)

	func _draw_oval(center: Vector2, radii: Vector2, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in range(18):
			var ang := float(i) * TAU / 18.0
			pts.append(center + Vector2(cos(ang) * radii.x, sin(ang) * radii.y))
		draw_colored_polygon(pts, col)
