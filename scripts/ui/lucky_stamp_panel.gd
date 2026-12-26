class_name LuckyStampPanel
extends Control
## 波末「幸运印章」面板（C4 冒险手账）。
#
# 战斗里拿到的印章在这里花掉：1 枚重掷任意一颗骰，2 枚指定任意一颗骰面。
# 只改骰面，不改 evaluate()；面板关闭后 main_v2 再排序取前 3 颗结算。
# 默认焦点在「保留印章」，避免手柄误花。

signal finished(faces: Array, stamps_left: int)

const ThemeType = preload("res://scripts/ui/journal_theme.gd")

const DICE_FACE_TEXTURE := "res://assets/art/ui_journal_v4/shop/dice_%d.png"
const DIE_SIZE := 92.0
const SHELL_SIZE := Vector2(1120.0, 650.0)
const OPEN_INPUT_GUARD_TIME := 0.28

var faces: Array = []
var stamps := 0
## 测试钩子：下一次重掷强制为 1-6；0 表示正常随机。
var force_next_roll := 0

var _points_for := Callable()
var _spend_for := Callable()
var _selected := -1
var _face_mode := false
var _closed := false
var _baseline_points := 0
var _preview_face := 0
var _last_delta := 0
var _open_guard_timer := 0.0
var _rng := RandomNumberGenerator.new()

var _shell: Control = null
var _stamp_label: Label = null
var _dice_row: HBoxContainer = null
var _dice_buttons: Array[Button] = []
var _preview_label: Label = null
var _hint_label: Label = null
var _reroll_button: Button = null
var _set_face_button: Button = null
var _keep_button: Button = null
var _face_row: HBoxContainer = null
var _face_buttons: Array[Button] = []
var _face_textures := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	theme = ThemeType.build_theme()
	z_index = 45
	visible = false
	_rng.randomize()
	_build_ui()
	resized.connect(_fit_shell_to_viewport)


func _build_ui() -> void:
	add_child(ThemeType.make_dim(0.72))
	var sheet := ThemeType.make_sheet(SHELL_SIZE, 30.0, true)
	_shell = sheet["shell"]
	add_child(_shell)
	var content: VBoxContainer = sheet["content"]
	content.add_theme_constant_override("separation", 10)

	content.add_child(ThemeType.make_page_header(
		"WAVE CLEARED  ·  幸运印章",
		"幸运印章",
		"把战斗里的漂亮操作换成骰面改写；保留印章则原样进入波间补给。",
		"LUCKY STAMP",
		"coral"
	))

	# 印章余额条：当前持有 + 规则一行说清。
	var strip := PanelContainer.new()
	strip.name = "StampStrip"
	strip.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 10.0, 26.0))
	content.add_child(strip)
	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", 12)
	strip.add_child(strip_row)
	strip_row.add_child(ThemeType.make_badge("STAMP", "gold", ThemeType.FONT_CAPTION))
	_stamp_label = ThemeType.make_label("", ThemeType.FONT_BODY, ThemeType.COLOR_CREAM_LIGHT)
	_stamp_label.name = "StampBalance"
	_stamp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stamp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	strip_row.add_child(_stamp_label)
	strip_row.add_child(ThemeType.make_label(
		"每波最多 2 枚 · 持有上限 3 · 跨波保留",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED_ON_DARK))

	# 骰子舞台：全部骰面都可见，结算时自动降序取前 3 颗。
	var stage := PanelContainer.new()
	stage.name = "DiceStage"
	stage.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK, 14.0, 28.0))
	content.add_child(stage)
	var stage_column := VBoxContainer.new()
	stage_column.add_theme_constant_override("separation", 6)
	stage.add_child(stage_column)
	var stage_title := HBoxContainer.new()
	stage_title.add_theme_constant_override("separation", 12)
	stage_column.add_child(stage_title)
	stage_title.add_child(ThemeType.make_label("本波骰面",
		ThemeType.FONT_BODY, ThemeType.COLOR_CREAM_LIGHT))
	stage_title.add_child(ThemeType.make_label(
		"点一颗骰子选择 · 结算时自动降序取前 3 颗",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED_ON_DARK))
	_dice_row = HBoxContainer.new()
	_dice_row.name = "DiceRow"
	_dice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_dice_row.add_theme_constant_override("separation", 14)
	stage_column.add_child(_dice_row)

	# 点数预览：当前 → 预计，变化量用颜色区分。
	var preview_row := PanelContainer.new()
	preview_row.name = "PreviewStrip"
	preview_row.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 8.0, 22.0))
	content.add_child(preview_row)
	_preview_label = ThemeType.make_label("", ThemeType.FONT_HEAD, ThemeType.COLOR_INK)
	_preview_label.name = "PreviewPoints"
	_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	preview_row.add_child(_preview_label)

	# 骰面 1-6：只在「指定骰面」模式展开。
	_face_row = HBoxContainer.new()
	_face_row.name = "FaceRow"
	_face_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_face_row.add_theme_constant_override("separation", 10)
	_face_row.visible = false
	content.add_child(_face_row)
	for value in range(1, 7):
		var face_button := ThemeType.make_button(str(value), "cream", ThemeType.FONT_BODY)
		face_button.name = "Face%d" % value
		face_button.custom_minimum_size = Vector2(78.0, 46.0)
		face_button.pressed.connect(_apply_face.bind(value))
		face_button.mouse_entered.connect(_preview_face_at.bind(value))
		face_button.focus_entered.connect(_preview_face_at.bind(value))
		_face_row.add_child(face_button)
		_face_buttons.append(face_button)

	# 操作行：重掷 / 指定 / 保留。保留放右侧，默认焦点。
	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 12)
	content.add_child(actions)
	_reroll_button = ThemeType.make_button("重掷选中骰（1 印章）", "mint", ThemeType.FONT_BODY)
	_reroll_button.name = "Reroll"
	_reroll_button.custom_minimum_size = Vector2(300.0, 56.0)
	_reroll_button.pressed.connect(_do_reroll)
	actions.add_child(_reroll_button)
	_set_face_button = ThemeType.make_button("指定骰面（2 印章）", "cream", ThemeType.FONT_BODY)
	_set_face_button.name = "SetFace"
	_set_face_button.custom_minimum_size = Vector2(300.0, 56.0)
	_set_face_button.pressed.connect(_enter_face_mode)
	actions.add_child(_set_face_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	_keep_button = ThemeType.make_button("保留印章，进入补给", "coral", ThemeType.FONT_BODY)
	_keep_button.name = "Keep"
	_keep_button.custom_minimum_size = Vector2(330.0, 56.0)
	_keep_button.pressed.connect(_on_keep_button_pressed)
	actions.add_child(_keep_button)

	_hint_label = ThemeType.make_label(
		"默认保留 · 方向键 / 摇杆选骰 · A / Enter 确认",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_hint_label.name = "Hint"
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_hint_label)


func open(next_faces: Array, stamp_count: int, points_for: Callable,
		spend_for: Callable = Callable()) -> void:
	faces = next_faces.duplicate()
	stamps = maxi(0, stamp_count)
	_points_for = points_for
	_spend_for = spend_for
	_selected = -1
	_face_mode = false
	_closed = false
	_preview_face = 0
	_last_delta = 0
	# 刚清完波次切入面板时可能还按着 Space / Enter，加 0.28s 保护窗防止误点保留，同时保留 _keep_button 默认焦点与直调 _keep_stamps() 兼容性。
	_open_guard_timer = OPEN_INPUT_GUARD_TIME
	_force_reset_baseline()
	visible = true
	_rebuild_dice()
	_refresh()
	_fit_shell_to_viewport()
	# 默认焦点放在保留印章上，手柄不会一进来就误花。
	call_deferred("_focus_keep")


func _focus_keep() -> void:
	if _keep_button != null and _keep_button.is_inside_tree():
		_keep_button.grab_focus()


func _force_reset_baseline() -> void:
	_baseline_points = _points_of(faces)
	_preview_face = 0


func _rebuild_dice() -> void:
	for child in _dice_row.get_children():
		child.queue_free()
	_dice_buttons.clear()
	for index in range(faces.size()):
		var button := Button.new()
		button.name = "Die%d" % (index + 1)
		button.focus_mode = Control.FOCUS_ALL
		button.toggle_mode = true
		button.flat = false
		button.custom_minimum_size = Vector2(DIE_SIZE, DIE_SIZE)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_stylebox_override("focus", ThemeType.focus_ring())
		button.pressed.connect(_select_die.bind(index))
		_dice_row.add_child(button)
		_dice_buttons.append(button)


func _face_texture(face: int) -> Texture2D:
	if not _face_textures.has(face):
		_face_textures[face] = load(DICE_FACE_TEXTURE % clampi(face, 1, 6))
	return _face_textures[face]


func _select_die(index: int) -> void:
	if _closed or index < 0 or index >= faces.size():
		return
	_selected = index
	_face_mode = false
	_preview_face = 0
	_refresh()
	_hint_label.text = "已选第 %d 颗骰 · 重掷 1 枚或指定骰面" % (index + 1)
	# 点选骰子后把焦点留在骰子，方向键可继续换骰。
	_dice_buttons[index].grab_focus()


func _do_reroll() -> void:
	if _closed:
		return
	if _selected < 0:
		_hint_label.text = "先点一颗骰子，再重掷。"
		return
	if not _try_spend(1):
		_hint_label.text = "印章不足：重掷需要 1 枚。"
		_refresh()
		return
	var before := _points_of(faces)
	var new_face := force_next_roll if force_next_roll >= 1 and force_next_roll <= 6 \
		else _rng.randi_range(1, 6)
	force_next_roll = 0
	faces[_selected] = new_face
	_last_delta = _points_of(faces) - before
	_preview_face = 0
	_hint_label.text = "第 %d 颗重掷为 %d 点。" % [_selected + 1, new_face]
	_refresh(true)


func _enter_face_mode() -> void:
	if _closed:
		return
	if _selected < 0:
		_hint_label.text = "先点一颗骰子，再指定骰面。"
		return
	if not _can_spend(2):
		_hint_label.text = "印章不足：指定骰面需要 2 枚。"
		_refresh()
		return
	_face_mode = true
	_face_row.visible = true
	_hint_label.text = "选择 1-6 指定第 %d 颗骰面（2 印章）。" % (_selected + 1)
	call_deferred("_call_focus_first_face")


func _call_focus_first_face() -> void:
	if _face_buttons.size() > 0 and _face_buttons[0].is_inside_tree():
		_face_buttons[0].grab_focus()


func _focus_die(index: int) -> void:
	if index >= 0 and index < _dice_buttons.size() and _dice_buttons[index].is_inside_tree():
		_dice_buttons[index].grab_focus()


func _preview_face_at(value: int) -> void:
	if _closed or not _face_mode or _selected < 0:
		return
	_preview_face = value
	_refresh(false)


func _apply_face(value: int) -> void:
	if _closed or not _face_mode:
		return
	if _selected < 0:
		_hint_label.text = "先点一颗骰子。"
		return
	if not _try_spend(2):
		_hint_label.text = "印章不足：指定骰面需要 2 枚。"
		_face_mode = false
		_face_row.visible = false
		_refresh()
		return
	var before := _points_of(faces)
	faces[_selected] = clampi(value, 1, 6)
	_last_delta = _points_of(faces) - before
	_face_mode = false
	_preview_face = 0
	_face_row.visible = false
	_hint_label.text = "第 %d 颗已指定为 %d 点。" % [_selected + 1, faces[_selected]]
	_refresh(true)
	call_deferred("_focus_die", _selected)


func _process(delta: float) -> void:
	if visible and _open_guard_timer > 0.0:
		_open_guard_timer = maxf(0.0, _open_guard_timer - delta)


func _on_keep_button_pressed() -> void:
	if _open_guard_timer > 0.0:
		return
	_keep_stamps()


func _keep_stamps() -> void:
	if _closed:
		return
	_close()


func _close() -> void:
	if _closed:
		return
	_closed = true
	visible = false
	finished.emit(faces.duplicate(), stamps)


func _can_spend(cost: int) -> bool:
	return stamps >= cost


## 优先把消费同步到真实战斗状态；独立测试时退回本地钱包。
func _try_spend(cost: int) -> bool:
	if not _can_spend(cost):
		return false
	if _spend_for.is_valid():
		var ok := bool(_spend_for.call(cost))
		if not ok:
			return false
	stamps = maxi(0, stamps - cost)
	return true


func _points_of(values: Array) -> int:
	if not _points_for.is_valid():
		return 0
	var result = _points_for.call(values)
	if result is int:
		return int(result)
	if result is float:
		return int(result)
	return 0


func _refresh(after_action := false) -> void:
	if _stamp_label != null:
		_stamp_label.text = "持有印章 ×%d" % stamps
	if _reroll_button != null:
		_reroll_button.disabled = stamps < 1
	if _set_face_button != null:
		_set_face_button.disabled = stamps < 2
	if _dice_buttons.size() == faces.size():
		for index in range(_dice_buttons.size()):
			var button := _dice_buttons[index]
			button.icon = _face_texture(int(faces[index]))
			button.button_pressed = index == _selected
			var selected := index == _selected
			button.add_theme_stylebox_override("normal",
				ThemeType.button_style("moss" if selected else "cream", 8.0))
			button.add_theme_stylebox_override("hover",
				ThemeType.button_style("moss" if selected else "cream", 8.0,
					Color("#fffdf6") if not selected else Color("#d8e6b8")))
			button.add_theme_stylebox_override("pressed",
				ThemeType.button_style("moss", 8.0, Color("#c9d8a6")))
			button.scale = Vector2(1.06, 1.06) if selected else Vector2.ONE
	_update_preview(after_action)


func _update_preview(after_action: bool) -> void:
	if _preview_label == null:
		return
	var current := _points_of(faces)
	var shown_faces: Array = faces
	if _face_mode and _preview_face >= 1 and _selected >= 0:
		shown_faces = faces.duplicate()
		shown_faces[_selected] = _preview_face
	var projected := _points_of(shown_faces) if shown_faces != faces else current
	var delta := projected - current
	var text := "当前骰面 %d 点" % current
	if _face_mode and _preview_face >= 1:
		text = "当前 %d 点  →  指定 %d 后预计 %d 点（%+d）" % [
			current, _preview_face, projected, delta]
	elif after_action and _last_delta != 0:
		text = "当前 %d 点（本次 %+d）" % [current, _last_delta]
	elif after_action:
		text = "当前 %d 点（本次无变化）" % current
	_preview_label.text = text
	var color_delta: int = delta if not after_action else _last_delta
	_preview_label.add_theme_color_override("font_color",
		ThemeType.COLOR_MINT if color_delta > 0 else (ThemeType.COLOR_CORAL if color_delta < 0 else ThemeType.COLOR_INK))


func _fit_shell_to_viewport() -> void:
	if _shell == null:
		return
	var available := size
	if available.x <= 0.0 or available.y <= 0.0:
		return
	var factor := minf(1.0, minf(
		(available.x - 24.0) / SHELL_SIZE.x,
		(available.y - 24.0) / SHELL_SIZE.y))
	_shell.pivot_offset = SHELL_SIZE * 0.5
	_shell.scale = Vector2.ONE * maxf(0.55, factor)


## 指定骰面模式下按 Esc / 手柄 B 只退回选骰子，不关闭印章面板。
func handle_cancel() -> bool:
	if not visible or _closed or not _face_mode:
		return false
	_face_mode = false
	_preview_face = 0
	if _face_row != null:
		_face_row.visible = false
	if _hint_label != null:
		_hint_label.text = "已取消指定骰面；可继续重掷或保留印章。"
	_refresh(false)
	call_deferred("_focus_die", _selected if _selected >= 0 else 0)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _closed or _open_guard_timer > 0.0:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if key.keycode >= KEY_1 and key.keycode <= KEY_6:
			var value := int(key.keycode - KEY_0)
			if _face_mode:
				_apply_face(value)
			elif value - 1 < faces.size():
				_select_die(value - 1)
			get_viewport().set_input_as_handled()
		elif key.keycode == KEY_R:
			_do_reroll()
			get_viewport().set_input_as_handled()
		elif key.keycode == KEY_F:
			_enter_face_mode()
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if not pad.pressed:
			return
		# 手柄 X 快捷重掷，Y / 三角（JOY_BUTTON_Y）快捷进入指定骰面。
		if pad.button_index == JOY_BUTTON_X:
			_do_reroll()
			get_viewport().set_input_as_handled()
		elif pad.button_index == JOY_BUTTON_Y:
			_enter_face_mode()
			get_viewport().set_input_as_handled()
