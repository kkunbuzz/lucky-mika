class_name LuckyPauseMenu
extends Control
## 暂停菜单（docs/026 §3）。
##
## 在线/动作游戏不真暂停，这里只冻结战斗状态并弹面板。
## Esc 的层级规则：弹窗 → 暂停菜单 → 上一层，绝不一按就退出游戏。

signal resume_pressed()
signal settings_pressed()
signal restart_pressed()
signal menu_pressed()
signal quit_pressed()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const StoryType = preload("res://scripts/story_library.gd")

var _first_button: Button = null
var _restart_button: Button = null
var _menu_button: Button = null
var _level_label: Label = null
var _difficulty_label: Label = null
var _build_label: Label = null
var _note_body: Label = null
var _confirm_overlay: Control = null
var _confirm_title: Label = null
var _confirm_message: Label = null
var _confirm_ok_button: Button = null
var _confirm_cancel_button: Button = null
var _pending_confirm_action := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _build() -> void:
	theme = ThemeType.build_theme()
	add_child(ThemeType.make_dim(0.72))

	var sheet := ThemeType.make_sheet(Vector2(1060.0, 650.0), 32.0)
	var shell: Control = sheet["shell"]
	add_child(shell)
	var content: VBoxContainer = sheet["content"]

	content.add_child(ThemeType.make_page_header(
		"战斗暂记",
		"暂 停",
		"战斗已冻结。翻完这一页，再决定继续、改设置或离开。",
		"PAUSED", "coral"
	))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)

	var menu_column := VBoxContainer.new()
	menu_column.add_theme_constant_override("separation", 10)
	menu_column.custom_minimum_size = Vector2(590.0, 0.0)
	menu_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(menu_column)

	var resume_button := ThemeType.make_button("继续战斗", "mint", ThemeType.FONT_HEAD)
	resume_button.custom_minimum_size = Vector2(0, 66)
	resume_button.pressed.connect(func() -> void: resume_pressed.emit())
	menu_column.add_child(resume_button)
	_first_button = resume_button

	var settings_button := ThemeType.make_button("设置", "cream", ThemeType.FONT_HEAD)
	settings_button.custom_minimum_size = Vector2(0, 58)
	settings_button.pressed.connect(func() -> void: settings_pressed.emit())
	menu_column.add_child(settings_button)

	var restart_button := ThemeType.make_button("重打本关", "cream", ThemeType.FONT_HEAD)
	restart_button.name = "RestartButton"
	restart_button.custom_minimum_size = Vector2(0, 58)
	restart_button.pressed.connect(func() -> void:
		_open_confirm("restart", "重打本关？", "当前这一关的未固化构筑与进度会回到进关前快照，确定重打本关吗？")
	)
	menu_column.add_child(restart_button)
	_restart_button = restart_button

	var menu_button := ThemeType.make_button("返回主菜单", "cream", ThemeType.FONT_HEAD)
	menu_button.name = "ReturnMenuButton"
	menu_button.custom_minimum_size = Vector2(0, 58)
	menu_button.pressed.connect(func() -> void:
		_open_confirm("menu", "返回主菜单？", "离开当前战斗后，本关未通关的进度不会保留，确定返回米卡的家吗？")
	)
	menu_column.add_child(menu_button)
	_menu_button = menu_button

	var quit_gap := Control.new()
	quit_gap.custom_minimum_size = Vector2(0.0, 14.0)
	quit_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_column.add_child(quit_gap)

	var quit_button := _make_quiet_quit_button("退出游戏")
	quit_button.name = "QuitButton"
	quit_button.custom_minimum_size = Vector2(0, 50)
	quit_button.pressed.connect(func() -> void: quit_pressed.emit())
	menu_column.add_child(quit_button)

	var hint := ThemeType.make_label("Esc 返回战斗 · Start 关闭暂停页",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_column.add_child(hint)

	var note := PanelContainer.new()
	note.custom_minimum_size = Vector2(350.0, 0.0)
	note.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK, 18.0, 28.0))
	body.add_child(note)
	var note_column := VBoxContainer.new()
	note_column.add_theme_constant_override("separation", 9)
	note.add_child(note_column)
	note_column.add_child(ThemeType.make_label("本局记录", ThemeType.FONT_HEAD,
		ThemeType.COLOR_CREAM_LIGHT))
	_level_label = ThemeType.make_label("关卡  —", ThemeType.FONT_BODY,
		ThemeType.COLOR_MINT_LIGHT)
	note_column.add_child(_level_label)
	_difficulty_label = ThemeType.make_label("难度  —", ThemeType.FONT_BODY,
		ThemeType.COLOR_MINT_LIGHT)
	note_column.add_child(_difficulty_label)
	_build_label = ThemeType.make_label("构筑  0 个词条", ThemeType.FONT_BODY,
		ThemeType.COLOR_MINT_LIGHT)
	note_column.add_child(_build_label)

	# 默认 HSeparator 会露出灰色引擎线，且正好落在画面中线；用留白分隔。
	var divider_gap := Control.new()
	divider_gap.custom_minimum_size = Vector2(0.0, 8.0)
	divider_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_column.add_child(divider_gap)
	_note_body = ThemeType.make_label(
		"这一页只是暂停，不会丢进度。
离开战斗或重打本关前，会再让你确认一次。",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED_ON_DARK
	)
	_note_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	note_column.add_child(_note_body)

	_build_confirm_overlay()


func _build_confirm_overlay() -> void:
	_confirm_overlay = Control.new()
	_confirm_overlay.name = "PauseConfirmOverlay"
	_confirm_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_overlay.visible = false
	_confirm_overlay.z_index = 10
	add_child(_confirm_overlay)
	_confirm_overlay.add_child(ThemeType.make_dim(0.76))

	var confirm_sheet := ThemeType.make_sheet(Vector2(720.0, 360.0), 28.0, false)
	var confirm_shell: Control = confirm_sheet["shell"]
	_confirm_overlay.add_child(confirm_shell)
	var confirm_content: VBoxContainer = confirm_sheet["content"]

	var confirm_header := ThemeType.make_page_header(
		"二次确认",
		"请再确认一次",
		"防止手快误触丢失当前战局。",
		"", "coral"
	)
	confirm_content.add_child(confirm_header)
	var header_col := confirm_header.get_child(0) as VBoxContainer
	if header_col != null and header_col.get_child_count() > 1:
		_confirm_title = header_col.get_child(1) as Label

	var msg_panel := PanelContainer.new()
	msg_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	msg_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 14.0, 22.0))
	confirm_content.add_child(msg_panel)
	_confirm_message = ThemeType.make_label("", ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	_confirm_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_confirm_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_panel.add_child(_confirm_message)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	confirm_content.add_child(row)

	_confirm_cancel_button = ThemeType.make_button("取消", "cream", ThemeType.FONT_BODY)
	_confirm_cancel_button.name = "PauseConfirmCancel"
	_confirm_cancel_button.custom_minimum_size = Vector2(180, 52)
	_confirm_cancel_button.pressed.connect(_on_confirm_cancelled)
	row.add_child(_confirm_cancel_button)

	_confirm_ok_button = ThemeType.make_button("确认", "coral", ThemeType.FONT_BODY)
	_confirm_ok_button.name = "PauseConfirmOk"
	_confirm_ok_button.custom_minimum_size = Vector2(180, 52)
	_confirm_ok_button.add_theme_color_override("font_color", ThemeType.COLOR_CREAM_LIGHT)
	_confirm_ok_button.add_theme_color_override("font_hover_color", ThemeType.COLOR_CREAM_LIGHT)
	_confirm_ok_button.add_theme_color_override("font_pressed_color", ThemeType.COLOR_CREAM_LIGHT)
	_confirm_ok_button.add_theme_color_override("font_focus_color", ThemeType.COLOR_CREAM_LIGHT)
	_confirm_ok_button.pressed.connect(_on_confirm_accepted)
	row.add_child(_confirm_ok_button)


func _open_confirm(action: String, title: String, message: String) -> void:
	_pending_confirm_action = action
	if _confirm_title != null:
		_confirm_title.text = title
	if _confirm_message != null:
		_confirm_message.text = message
	if _confirm_overlay != null:
		_confirm_overlay.visible = true
	if _confirm_cancel_button != null and _confirm_cancel_button.is_inside_tree():
		_confirm_cancel_button.grab_focus()


func _on_confirm_accepted() -> void:
	var action := _pending_confirm_action
	_pending_confirm_action = ""
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	if action == "restart":
		restart_pressed.emit()
	elif action == "menu":
		menu_pressed.emit()


func _on_confirm_cancelled() -> void:
	_pending_confirm_action = ""
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	focus_first()


func is_confirm_open() -> bool:
	return _confirm_overlay != null and bool(_confirm_overlay.visible)


func handle_cancel() -> bool:
	if is_confirm_open():
		_on_confirm_cancelled()
		return true
	return false


## 暂停页右侧的战斗摘要；不传时保留占位文字，旧调用点无需修改。
func set_context(level: int, difficulty: String, trait_count: int,
		wave: int = 0, total_waves: int = 0, is_boss_rush: bool = false) -> void:
	if _level_label != null:
		if is_boss_rush:
			var stage_total := maxi(maxi(wave, total_waves), 6)
			_level_label.text = "梦境连战  ·  第 %d/%d 战" % [maxi(1, wave), stage_total]
		else:
			var wave_text := ""
			if wave > 0:
				wave_text = "  ·  第 %d/%d 波" % [wave, maxi(wave, total_waves)]
			_level_label.text = "关卡  %02d · %s%s" % [level, StoryType.level_title(level), wave_text]
	if _difficulty_label != null:
		_difficulty_label.text = "难度  %s" % ("困难" if difficulty == "hard" else "简单")
	if _build_label != null:
		_build_label.text = "构筑  %d 个词条" % trait_count


func focus_first() -> void:
	if is_confirm_open() and _confirm_cancel_button != null:
		_confirm_cancel_button.grab_focus()
		return
	if _first_button != null:
		_first_button.grab_focus()


## 退出游戏降权为线框红字次级按钮，避免大面积实心红块抢夺视觉焦点。
func _make_quiet_quit_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", ThemeType.make_system_font())
	btn.add_theme_font_size_override("font_size", ThemeType.FONT_BODY)
	var text_normal := Color("#a83832")
	var text_hover := Color("#8a231e")
	btn.add_theme_color_override("font_color", text_normal)
	btn.add_theme_color_override("font_hover_color", text_hover)
	btn.add_theme_color_override("font_focus_color", text_hover)
	btn.add_theme_color_override("font_pressed_color", text_hover)
	btn.add_theme_stylebox_override("normal",
		_quit_box_style(Color(0.95, 0.90, 0.84, 0.14), Color(0.70, 0.25, 0.22, 0.56), 2))
	btn.add_theme_stylebox_override("hover",
		_quit_box_style(Color(0.78, 0.24, 0.20, 0.10), Color(0.78, 0.24, 0.20, 0.85), 2))
	btn.add_theme_stylebox_override("focus",
		_quit_box_style(Color(0.78, 0.24, 0.20, 0.12), Color(0.78, 0.24, 0.20, 0.92), 2))
	btn.add_theme_stylebox_override("pressed",
		_quit_box_style(Color(0.78, 0.24, 0.20, 0.18), Color(0.70, 0.20, 0.18, 0.95), 2))
	return btn


func _quit_box_style(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(12)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	return box
