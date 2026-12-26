class_name LuckyMainMenu
extends Control
## C4「冒险手帐」主菜单。
#
# 只改主菜单视觉与基础组件；信号和难度开关接口保持不变，选关、战斗、
# 商店等界面仍使用旧纸片主题，待各自步骤验收后再迁移。

signal start_pressed()
signal continue_pressed()
signal achievements_pressed()
signal settings_pressed()
signal quit_pressed()
signal difficulty_changed(difficulty: String)

const JournalThemeType = preload("res://scripts/ui/journal_theme.gd")
const StitchType = preload("res://scripts/ui/journal_stitch_overlay.gd")
const TapeType = preload("res://scripts/ui/journal_tape.gd")

var difficulty := "simple"

var _continue_button: Button = null
var _easy_button: Button = null
var _hard_button: Button = null
var _first_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = JournalThemeType.build_theme()
	_build_title_plate()
	_build_menu_plate()
	_build_footer()
	_build_note()
	_refresh_difficulty()


func _build_title_plate() -> void:
	var shell := _make_panel_shell(
		"TitlePlate",
		Vector2(742.0, 340.0),
		JournalThemeType.panel_style(JournalThemeType.TEX_PANEL_CREAM, 34.0),
		JournalThemeType.COLOR_THREAD,
		17.0,
		28.0,
		13.0,
		8.0,
		2.5
	)
	var block: Control = shell["wrapper"]
	var plate: PanelContainer = shell["panel"]
	block.position = Vector2(72.0, 70.0)
	block.size = Vector2(742.0, 340.0)
	add_child(block)

	var content := Control.new()
	content.name = "TitleContent"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(content)

	# 标题区：上面一行年份，下面是双行可爱 logo（LUCKY / 缩进的 MIKA）。
	# 这一屏不用中文，也不要英文纯文本标题。
	var year := JournalThemeType.make_label(
		"2079", JournalThemeType.FONT_BODY, JournalThemeType.COLOR_MUTED
	)
	year.name = "Year"
	year.anchor_left = 0.0
	year.anchor_right = 1.0
	year.offset_left = 0.0
	year.offset_right = 0.0
	year.offset_top = 2.0
	year.offset_bottom = 30.0
	year.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	year.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	content.add_child(year)

	var logo := JournalThemeType.make_logo(360.0)
	logo.name = "Logo"
	logo.anchor_left = 0.0
	logo.anchor_right = 1.0
	logo.offset_left = 0.0
	logo.offset_right = 0.0
	logo.offset_top = 34.0
	logo.offset_bottom = 254.0
	content.add_child(logo)

	_add_tape(block, Vector2(-14.0, -20.0), Vector2(170.0, 44.0), -16.0)


func _build_menu_plate() -> void:
	var shell := _make_panel_shell(
		"MenuPlate",
		Vector2(604.0, 650.0),
		JournalThemeType.panel_style(JournalThemeType.TEX_PANEL_CREAM, 34.0),
		JournalThemeType.COLOR_THREAD,
		17.0,
		28.0,
		13.0,
		8.0,
		2.5
	)
	var block: Control = shell["wrapper"]
	block.anchor_left = 1.0
	block.anchor_top = 0.0
	block.anchor_right = 1.0
	block.anchor_bottom = 0.0
	block.offset_left = -692.0
	block.offset_top = 148.0
	block.offset_right = -88.0
	block.offset_bottom = 798.0
	add_child(block)

	var plate: PanelContainer = shell["panel"]
	var column := VBoxContainer.new()
	column.name = "MenuColumn"
	column.add_theme_constant_override("separation", 14)
	plate.add_child(column)

	var head_shell := _make_panel_shell(
		"DifficultyPanel",
		Vector2(0.0, 108.0),
		JournalThemeType.panel_style(JournalThemeType.TEX_PANEL_DARK, 18.0, 30.0),
		JournalThemeType.COLOR_THREAD_LIGHT,
		10.0,
		22.0,
		10.0,
		6.0,
		2.0
	)
	var head: Control = head_shell["wrapper"]
	head.custom_minimum_size = Vector2(0.0, 108.0)
	column.add_child(head)
	var head_panel: PanelContainer = head_shell["panel"]
	var difficulty_row := HBoxContainer.new()
	difficulty_row.add_theme_constant_override("separation", 10)
	head_panel.add_child(difficulty_row)

	var diff_tag := JournalThemeType.make_label(
		"难度", JournalThemeType.FONT_BODY, JournalThemeType.COLOR_CREAM_LIGHT
	)
	diff_tag.custom_minimum_size = Vector2(74.0, 0.0)
	diff_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	difficulty_row.add_child(diff_tag)

	_easy_button = _make_menu_button(
		"简单", "mint", JournalThemeType.FONT_BODY, 70.0
	)
	_easy_button.name = "EasyButton"
	_easy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_easy_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_easy_button.custom_minimum_size = Vector2(170.0, 70.0)
	_easy_button.pressed.connect(func() -> void: set_difficulty("simple"))
	difficulty_row.add_child(_easy_button)

	_hard_button = _make_menu_button(
		"困难", "cream", JournalThemeType.FONT_BODY, 70.0
	)
	_hard_button.name = "HardButton"
	_hard_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hard_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hard_button.custom_minimum_size = Vector2(170.0, 70.0)
	_hard_button.pressed.connect(func() -> void: set_difficulty("hard"))
	difficulty_row.add_child(_hard_button)

	var start_button := _make_menu_button(
		"开始游戏", "mint", JournalThemeType.FONT_HEAD, 82.0
	)
	start_button.name = "StartButton"
	start_button.pressed.connect(func() -> void: start_pressed.emit())
	column.add_child(start_button)
	_first_button = start_button

	_continue_button = _make_menu_button(
		"继续游戏", "cream", JournalThemeType.FONT_HEAD, 68.0
	)
	_continue_button.name = "ContinueButton"
	_continue_button.pressed.connect(func() -> void: continue_pressed.emit())
	column.add_child(_continue_button)

	var achievement_button := _make_menu_button(
		"成就", "cream", JournalThemeType.FONT_HEAD, 68.0
	)
	achievement_button.name = "AchievementsButton"
	achievement_button.pressed.connect(func() -> void: achievements_pressed.emit())
	column.add_child(achievement_button)

	var settings_button := _make_menu_button(
		"设置", "cream", JournalThemeType.FONT_HEAD, 68.0
	)
	settings_button.name = "SettingsButton"
	settings_button.pressed.connect(func() -> void: settings_pressed.emit())
	column.add_child(settings_button)

	var quit_button := _make_menu_button(
		"退出游戏", "coral", JournalThemeType.FONT_HEAD, 68.0
	)
	quit_button.name = "QuitButton"
	quit_button.pressed.connect(func() -> void: quit_pressed.emit())
	column.add_child(quit_button)

	_add_tape(block, Vector2(-6.0, -21.0), Vector2(170.0, 44.0), 11.0)


func _build_footer() -> void:
	var shell := _make_panel_shell(
		"BuildBadge",
		Vector2(430.0, 52.0),
		JournalThemeType.panel_style(
			JournalThemeType.TEX_PANEL_LABEL, 14.0, 24.0
		),
		JournalThemeType.COLOR_THREAD,
		8.0,
		18.0,
		8.0,
		5.0,
		1.8
	)
	var block: Control = shell["wrapper"]
	block.anchor_left = 0.0
	block.anchor_top = 1.0
	block.anchor_right = 0.0
	block.anchor_bottom = 1.0
	block.offset_left = 72.0
	block.offset_top = -92.0
	block.offset_right = 502.0
	block.offset_bottom = -40.0
	add_child(block)
	var panel: PanelContainer = shell["panel"]
	var version := JournalThemeType.make_label(
		"VER 1.0 // 幸运米卡",
		JournalThemeType.FONT_CAPTION,
		JournalThemeType.COLOR_INK_BG
	)
	version.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(version)


func _build_note() -> void:
	var shell := _make_panel_shell(
		"AdventureNote",
		Vector2(320.0, 136.0),
		JournalThemeType.panel_style(
			JournalThemeType.TEX_PANEL_LABEL, 20.0, 26.0
		),
		JournalThemeType.COLOR_THREAD,
		9.0,
		20.0,
		8.0,
		5.0,
		2.0
	)
	var note: Control = shell["wrapper"]
	note.anchor_left = 1.0
	note.anchor_top = 1.0
	note.anchor_right = 1.0
	note.anchor_bottom = 1.0
	note.offset_left = -430.0
	note.offset_top = -260.0
	note.offset_right = -110.0
	note.offset_bottom = -124.0
	note.rotation_degrees = 4.0
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(note)
	var panel: PanelContainer = shell["panel"]
	var label := JournalThemeType.make_label(
		"明天继续冒险", JournalThemeType.FONT_BODY, JournalThemeType.COLOR_INK
	)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(label)


func _make_panel_shell(node_name: String, panel_size: Vector2,
		style: StyleBox, stitch_color: Color, stitch_inset: float,
		stitch_radius: float, dash: float, gap: float, width: float) -> Dictionary:
	var wrapper := Control.new()
	wrapper.name = node_name
	wrapper.custom_minimum_size = panel_size
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", style)
	wrapper.add_child(panel)
	var stitch := StitchType.new()
	stitch.name = "Stitch"
	stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stitch.stitch_color = stitch_color
	stitch.inset = stitch_inset
	stitch.corner_radius = stitch_radius
	stitch.dash_length = dash
	stitch.gap_length = gap
	stitch.stitch_width = width
	wrapper.add_child(stitch)
	return {"wrapper": wrapper, "panel": panel}


func _make_menu_button(text_value: String, kind: String, font_size: int,
		min_height: float) -> Button:
	var button := JournalThemeType.make_button(text_value, kind, font_size)
	button.custom_minimum_size = Vector2(0.0, min_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_raise_button_stitch_padding(button)
	return button


func _add_tape(parent: Control, position_value: Vector2, tape_size: Vector2,
		angle: float) -> void:
	var tape := TapeType.new()
	tape.name = "MintTape"
	tape.position = position_value
	tape.size = tape_size
	tape.rotation_degrees = angle
	parent.add_child(tape)


func _kraft_tag_style() -> StyleBoxFlat:
	var style := JournalThemeType.flat_panel_style(
		JournalThemeType.COLOR_KRAFT,
		JournalThemeType.COLOR_INK,
		4,
		18
	)
	style.set_content_margin_all(8.0)
	return style


## 切换难度（全局，影响后续所有战斗）。
func set_difficulty(value: String) -> void:
	if value != "simple" and value != "hard":
		return
	difficulty = value
	_refresh_difficulty()
	difficulty_changed.emit(value)


func _refresh_difficulty() -> void:
	if _easy_button == null or _hard_button == null:
		return
	var easy_active := difficulty == "simple"
	var easy_kind := "mint" if easy_active else "cream"
	var hard_kind := "cream" if easy_active else "mint"
	for state in ["normal", "hover", "pressed"]:
		_easy_button.add_theme_stylebox_override(
			state,
			JournalThemeType.button_style(easy_kind)
		)
		_hard_button.add_theme_stylebox_override(
			state,
			JournalThemeType.button_style(hard_kind)
		)
	_raise_button_stitch_padding(_easy_button)
	_raise_button_stitch_padding(_hard_button)


func _raise_button_stitch_padding(button: Button) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state) as StyleBoxTexture
		if style != null:
			style.content_margin_top = maxf(style.content_margin_top, 12.0)
			style.content_margin_bottom = maxf(style.content_margin_bottom, 12.0)


## 有存档才能"继续游戏"。
func set_continue_enabled(enabled: bool) -> void:
	if _continue_button != null:
		_continue_button.disabled = not enabled


## 打开界面时把焦点交给第一个按钮（键盘 / 手柄都能直接选）。
func focus_first() -> void:
	if _first_button != null:
		_first_button.grab_focus()
