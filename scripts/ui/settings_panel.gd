class_name LuckySettingsPanel
extends Control
## 设置面板（docs/026 §5）。
##
## 四个页签：画面 / 音频 / 按键 / 辅助。改动立刻生效并写进
## user://lucky_mika_settings.json。
##
## 只做 PC 端（用户拍板）：没有移动端适配项、没有主机认证、没有账号隐私。

signal closed()
## UI 缩放变了要通知外层重建缩放。
signal ui_scale_changed(value: float)
## 保留信号定义兼容外部连接，当前版本统一为简体中文，不再展示虚假语言切换页。
signal language_changed(language: String)
## 触屏操控模式变更时通知外层立即同步虚拟按键叠层显隐。
signal touch_controls_mode_changed(mode: String)

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const TOUCH_MODE_ORDER := ["auto", "on", "off"]

var _tab_container: TabContainer = null
var _rebind_action := ""
var _rebind_row: PanelContainer = null
var _scale_value: Label = null
var _shake_value: Label = null
var _volume_values: Dictionary = {}
var _mode_option: OptionButton = null
var _scale_buttons: Dictionary = {}
var _touch_mode_buttons: Dictionary = {}
var _close_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _build() -> void:
	theme = ThemeType.build_theme()
	add_child(ThemeType.make_dim(0.74))

	var sheet := ThemeType.make_sheet(Vector2(1230.0, 648.0), 30.0)
	var shell: Control = sheet["shell"]
	add_child(shell)
	var content: VBoxContainer = sheet["content"]

	content.add_child(ThemeType.make_page_header(
		"PREFERENCES  ·  冒险手帐",
		"设 置",
		"画面、音频、按键、辅助四页；改动立刻生效并写入本地设置。",
		"WEB" if SettingsType.is_web_or_mobile() else "PC", "mint"
	))

	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_container.tab_alignment = TabBar.ALIGNMENT_CENTER
	_tab_container.clip_tabs = false
	_tab_container.add_theme_constant_override("side_margin", 8)
	content.add_child(_tab_container)
	_build_display_tab()
	_build_audio_tab()
	_build_binding_tab()
	_build_assist_tab()
	_tab_container.current_tab = 0

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	content.add_child(footer)
	var reset_button := ThemeType.make_button("全部恢复默认", "cream", ThemeType.FONT_BODY)
	reset_button.custom_minimum_size = Vector2(0, 52)
	reset_button.pressed.connect(_on_reset_all)
	footer.add_child(reset_button)
	var footer_hint_text := "设置自动保存 · 点击完成返回" if SettingsType.is_web_or_mobile() \
		else "设置自动保存 · Esc 返回上一页"
	var hint := ThemeType.make_label(footer_hint_text,
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_child(hint)
	_close_button = ThemeType.make_button("完成", "mint", ThemeType.FONT_BODY)
	_close_button.custom_minimum_size = Vector2(176, 52)
	_close_button.pressed.connect(_on_close_pressed)
	footer.add_child(_close_button)
	_close_button.grab_focus()


func focus_first() -> void:
	if _close_button != null and _close_button.is_inside_tree():
		_close_button.grab_focus()


func is_rebinding() -> bool:
	return _rebind_action != ""


func cancel_rebind() -> void:
	if _rebind_action == "":
		return
	if _rebind_row != null and is_instance_valid(_rebind_row):
		var value_label := _rebind_row.find_child("Value", true, false) as Label
		if value_label != null:
			value_label.text = SettingsType.action_display_name(_rebind_action)
	_rebind_action = ""
	_rebind_row = null


## ── 画面 ────────────────────────────────────────────────────────────
func _build_display_tab() -> void:
	var column := _make_tab("画面")
	var grid := _make_grid()
	column.add_child(grid)

	var is_web_mobile := SettingsType.is_web_or_mobile()

	var resolution_row := _make_row("gear", "分辨率", "")
	var resolution_option := OptionButton.new()
	resolution_option.focus_mode = Control.FOCUS_ALL
	resolution_option.custom_minimum_size = Vector2(190, 40)
	for index in range(SettingsType.RESOLUTIONS.size()):
		var res: Array = SettingsType.RESOLUTIONS[index]
		resolution_option.add_item("%d × %d" % [int(res[0]), int(res[1])], index)
	resolution_option.selected = clampi(int(SettingsType.get_value("resolution_index", 2)), 0,
		SettingsType.RESOLUTIONS.size() - 1)
	resolution_option.item_selected.connect(_on_resolution_selected)
	_attach_control(resolution_row, resolution_option)
	# Web 与移动端由浏览器和系统接管画布分辨率与全屏模式，隐藏桌面专属显示行避免误导或报错。
	resolution_row.visible = not is_web_mobile
	grid.add_child(resolution_row)

	var mode_row := _make_row("gear", "窗口模式", "")
	var mode_option := OptionButton.new()
	mode_option.focus_mode = Control.FOCUS_ALL
	mode_option.custom_minimum_size = Vector2(190, 40)
	for key in SettingsType.WINDOW_MODES.keys():
		mode_option.add_item(String(SettingsType.WINDOW_MODES[key]))
		var mode_index := mode_option.item_count - 1
		mode_option.set_item_metadata(mode_index, key)
	var current_mode := str(SettingsType.get_value("window_mode", "borderless"))
	for index in range(mode_option.item_count):
		if str(mode_option.get_item_metadata(index)) == current_mode:
			mode_option.select(index)
			break
	mode_option.item_selected.connect(_on_mode_selected)
	_mode_option = mode_option
	_attach_control(mode_row, mode_option)
	mode_row.visible = not is_web_mobile
	grid.add_child(mode_row)

	var vsync_row := _make_row("check", "垂直同步", "")
	var vsync := _make_toggle(bool(SettingsType.get_value("vsync", true)), _on_vsync_toggled)
	_attach_control(vsync_row, vsync)
	vsync_row.visible = not is_web_mobile
	grid.add_child(vsync_row)

	var outline_row := _make_row("check", "角色描边", "")
	var outline_toggle := _make_toggle(bool(SettingsType.get_value("actor_outline", true)),
		_on_actor_outline_toggled)
	outline_toggle.name = "ActorOutlineToggle"
	_attach_control(outline_row, outline_toggle)
	grid.add_child(outline_row)

	var scale_row := _make_row("gear", "界面缩放", "")
	_scale_value = scale_row.find_child("Value", true, false) as Label
	var saved_scale := float(SettingsType.get_value("ui_scale", 1.0))
	var current_scale := _nearest_scale(saved_scale)
	if not is_equal_approx(saved_scale, current_scale):
		SettingsType.set_value("ui_scale", current_scale)
	if _scale_value != null:
		_scale_value.text = "%d%%" % int(round(current_scale * 100.0))
		_scale_value.visible = false
	var scale_buttons := HBoxContainer.new()
	scale_buttons.add_theme_constant_override("separation", 4)
	_scale_buttons.clear()
	for preset in [0.75, 1.0, 1.25]:
		var button := ThemeType.make_button("%d%%" % int(round(preset * 100.0)),
			"mint" if is_equal_approx(preset, current_scale) else "cream",
			ThemeType.FONT_CAPTION)
		button.custom_minimum_size = Vector2(64.0, 40.0)
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(_on_scale_preset.bind(float(preset)))
		scale_buttons.add_child(button)
		_scale_buttons[preset] = button
	_attach_control(scale_row, scale_buttons)
	grid.add_child(scale_row)

	var display_hint := "提示：Web / 移动端画面尺寸由浏览器自适应管理；界面缩放会同时放大 HUD 和菜单。" \
		if is_web_mobile \
		else "提示：界面缩放会同时放大 HUD 和菜单，按 1920×1080 基准适配。"
	var display_hint_lbl := ThemeType.make_label(
		display_hint,
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	display_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(display_hint_lbl)


func _on_resolution_selected(index: int) -> void:
	SettingsType.set_value("resolution_index", index)
	SettingsType.apply_display()


func _on_mode_selected(index: int) -> void:
	if _mode_option == null:
		return
	SettingsType.set_value("window_mode", str(_mode_option.get_item_metadata(index)))
	SettingsType.apply_display()


func _on_vsync_toggled(pressed: bool) -> void:
	SettingsType.set_value("vsync", pressed)
	SettingsType.apply_display()


func _on_actor_outline_toggled(pressed: bool) -> void:
	SettingsType.set_value("actor_outline", pressed)


func _on_shake_changed(value: float) -> void:
	SettingsType.set_value("shake_strength", value)
	if _shake_value != null:
		_shake_value.text = "%d%%" % int(round(value * 100.0))


func _on_reduce_flash_toggled(pressed: bool) -> void:
	SettingsType.set_value("reduce_flash", pressed)


func _nearest_scale(value: float) -> float:
	var clamped := clampf(value, 0.75, 1.25)
	if clamped < 0.875:
		return 0.75
	if clamped < 1.125:
		return 1.0
	return 1.25


func _on_scale_preset(value: float) -> void:
	_on_scale_changed(value)


func _on_scale_changed(value: float) -> void:
	var snapped := _nearest_scale(value)
	SettingsType.set_value("ui_scale", snapped)
	if _scale_value != null:
		_scale_value.text = "%d%%" % int(round(snapped * 100.0))
	for preset in _scale_buttons.keys():
		var button := _scale_buttons[preset] as Button
		if button == null:
			continue
		var kind := "mint" if is_equal_approx(float(preset), snapped) else "cream"
		button.add_theme_stylebox_override("normal", ThemeType.button_style(kind))
		button.add_theme_stylebox_override("hover",
			ThemeType.button_style(kind, 14.0, Color("#fffdf6")))
		button.add_theme_stylebox_override("pressed",
			ThemeType.button_style(kind, 14.0, Color("#eadcc6")))
	ui_scale_changed.emit(snapped)


## ── 音频 ────────────────────────────────────────────────────────────
func _build_audio_tab() -> void:
	var column := _make_tab("音频")
	var grid := _make_grid()
	column.add_child(grid)
	_add_slider(grid, "master", "主音量")
	_add_slider(grid, "bgm", "音乐")
	_add_slider(grid, "sfx", "音效")
	column.add_child(ThemeType.make_label(
		"音量改动立刻生效。", ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))


func _add_slider(container: Control, key: String, title: String) -> void:
	var setting_key := "volume_" + key
	var row := _make_row("energy", title, "%d%%" % int(SettingsType.get_value(setting_key, 80.0)))
	_volume_values[key] = row.find_child("Value", true, false) as Label
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = float(SettingsType.get_value(setting_key, 80.0))
	slider.custom_minimum_size = Vector2(180, 32)
	slider.focus_mode = Control.FOCUS_ALL
	slider.value_changed.connect(_on_volume_changed.bind(key))
	_attach_control(row, slider)
	container.add_child(row)


func _on_volume_changed(value: float, key: String) -> void:
	SettingsType.set_value("volume_" + key, value)
	if _volume_values.has(key):
		var label := _volume_values[key] as Label
		if label != null:
			label.text = "%d%%" % int(round(value))
	SettingsType.apply_audio()


## ── 按键 ────────────────────────────────────────────────────────────
func _build_binding_tab() -> void:
	var column := _make_tab("按键")
	# 触屏操控使用三段独立按钮而非下拉框，手机点按、键鼠与手柄十字键均可一步直达。
	var touch_row := _make_row("touch", "触屏操控", "")
	touch_row.name = "TouchControlsRow"
	var touch_buttons := HBoxContainer.new()
	touch_buttons.name = "TouchModeButtons"
	touch_buttons.add_theme_constant_override("separation", 4)
	_touch_mode_buttons.clear()
	var current_touch_mode := SettingsType.get_touch_controls_mode()
	for mode_key in TOUCH_MODE_ORDER:
		var mode_str := String(mode_key)
		var label_text := String(SettingsType.TOUCH_CONTROLS_MODES.get(mode_str, mode_str))
		var button := ThemeType.make_button(label_text,
			"mint" if mode_str == current_touch_mode else "cream",
			ThemeType.FONT_CAPTION)
		button.name = "TouchMode_%s" % mode_str
		button.custom_minimum_size = Vector2(78.0, 40.0)
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(_on_touch_mode_selected.bind(mode_str))
		touch_buttons.add_child(button)
		_touch_mode_buttons[mode_str] = button
	_attach_control(touch_row, touch_buttons)
	column.add_child(touch_row)

	column.add_child(ThemeType.make_label("点一行再按新按键即可改键；战斗与木桩默认支持鼠标左键攻击、右键重击。",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))
	var key_grid := GridContainer.new()
	key_grid.columns = 3
	key_grid.add_theme_constant_override("h_separation", 10)
	key_grid.add_theme_constant_override("v_separation", 6)
	key_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(key_grid)
	var actions := SettingsType.BINDING_LABELS.keys()
	for index in range(actions.size()):
		var action := String(actions[index])
		var row := _make_key_row(String(SettingsType.BINDING_LABELS[action]),
			SettingsType.action_display_name(action))
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.focus_mode = Control.FOCUS_ALL
		row.gui_input.connect(_on_binding_row_input.bind(action, row))
		key_grid.add_child(row)


func _make_key_row(title: String, key_text: String) -> PanelContainer:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0.0, 44.0)
	row.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 7.0, 24.0))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	row.add_child(box)
	var label := ThemeType.make_label(title, ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(label)
	var value := ThemeType.make_label(key_text, ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	value.name = "Value"
	value.custom_minimum_size = Vector2(124.0, 0.0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(value)
	return row


func _begin_rebind(action: String, row: PanelContainer) -> void:
	if _rebind_action != "":
		cancel_rebind()
	_rebind_action = action
	_rebind_row = row
	var value_label := row.find_child("Value", true, false) as Label
	if value_label != null:
		value_label.text = "按任意键…"


func _on_binding_row_input(event: InputEvent, action: String, row: PanelContainer) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
			return
		_begin_rebind(action, row)
		accept_event()
		return
	if event.is_action_pressed("ui_accept"):
		_begin_rebind(action, row)
		accept_event()


func _on_touch_mode_selected(mode: String) -> void:
	SettingsType.set_touch_controls_mode(mode)
	var applied := SettingsType.get_touch_controls_mode()
	for mode_key in _touch_mode_buttons.keys():
		var button := _touch_mode_buttons[mode_key] as Button
		if button == null:
			continue
		var kind := "mint" if String(mode_key) == applied else "cream"
		button.add_theme_stylebox_override("normal", ThemeType.button_style(kind))
		button.add_theme_stylebox_override("hover",
			ThemeType.button_style(kind, 14.0, Color("#fffdf6")))
		button.add_theme_stylebox_override("pressed",
			ThemeType.button_style(kind, 14.0, Color("#eadcc6")))
		button.add_theme_stylebox_override("focus", ThemeType.focus_ring())
	touch_controls_mode_changed.emit(applied)


## ── 辅助 ────────────────────────────────────────────────────────────
func _build_assist_tab() -> void:
	var column := _make_tab("辅助")
	var grid := _make_grid()
	column.add_child(grid)

	var shake_row := _make_row("gear", "震屏强度", "%d%%" % int(float(SettingsType.get_value("shake_strength", 0.8)) * 100.0))
	_shake_value = shake_row.find_child("Value", true, false) as Label
	var shake_slider := HSlider.new()
	shake_slider.min_value = 0.0
	shake_slider.max_value = 1.0
	shake_slider.step = 0.05
	shake_slider.value = float(SettingsType.get_value("shake_strength", 0.8))
	shake_slider.custom_minimum_size = Vector2(180, 32)
	shake_slider.focus_mode = Control.FOCUS_ALL
	shake_slider.value_changed.connect(_on_shake_changed)
	_attach_control(shake_row, shake_slider)
	grid.add_child(shake_row)

	var flash_row := _make_row("check", "减少闪光", "")
	var flash_toggle := _make_toggle(bool(SettingsType.get_value("reduce_flash", false)),
		_on_reduce_flash_toggled)
	_attach_control(flash_row, flash_toggle)
	grid.add_child(flash_row)

	var preview_row := _make_row("info", "选关显示「全关预览」", "")
	var preview_toggle := _make_toggle(bool(SettingsType.get_value("show_preview_shortcut", false)),
		_on_preview_shortcut_toggled)
	_attach_control(preview_row, preview_toggle)
	grid.add_child(preview_row)

	var assist_hint := ThemeType.make_label(
		"震屏调到 0% 可彻底关掉镜头晃动；减少闪光会把命中白闪换成静态着色。\n" \
		+ "开启「全关预览」后可在选关页临时体验任意章节（不写入存档）；通关第 10 关后也会自动解锁。",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	assist_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(assist_hint)


func _on_preview_shortcut_toggled(pressed: bool) -> void:
	SettingsType.set_value("show_preview_shortcut", pressed)


## ── 通用小工具 ──────────────────────────────────────────────────────

## 建一个页签，返回页签里的 VBoxContainer。
func _make_tab(title: String) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.name = title
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 12)
	_tab_container.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	return column


func _make_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return grid


## 一行设置：名称 | 控件槽 | 数值。
## 控件放进独立槽位，滑杆和下拉不会再伸到名称文字上。
func _make_row(_icon_name: String, title: String, value_text: String) -> PanelContainer:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0.0, 52.0)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 8.0, 24.0))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	row.add_child(box)
	var label := ThemeType.make_label(title, ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(label)
	var control_slot := HBoxContainer.new()
	control_slot.name = "ControlSlot"
	control_slot.custom_minimum_size = Vector2(0.0, 0.0)
	control_slot.size_flags_horizontal = Control.SIZE_SHRINK_END
	control_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control_slot.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(control_slot)
	var value := ThemeType.make_label(value_text, ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	value.name = "Value"
	value.custom_minimum_size = Vector2(56.0, 0.0)
	value.visible = value_text != ""
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(value)
	row.set_meta("control_slot", control_slot)
	return row


func _attach_control(row: PanelContainer, control: Control) -> void:
	var slot := row.get_meta("control_slot") as HBoxContainer
	if slot == null:
		row.add_child(control)
		return
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if control is OptionButton or control is Range:
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		control.size_flags_horizontal = Control.SIZE_SHRINK_END
	slot.add_child(control)


func _make_toggle(initial: bool, on_toggled: Callable) -> Button:
	var toggle := ThemeType.make_button("", "mint", ThemeType.FONT_BODY)
	toggle.toggle_mode = true
	toggle.button_pressed = initial
	toggle.custom_minimum_size = Vector2(112, 42)
	toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_refresh_toggle(toggle, initial)
	toggle.toggled.connect(func(pressed: bool) -> void:
		_refresh_toggle(toggle, pressed)
		on_toggled.call(pressed)
	)
	return toggle


func _refresh_toggle(toggle: Button, pressed: bool) -> void:
	var kind := "mint" if pressed else "cream"
	toggle.text = "开启" if pressed else "关闭"
	toggle.add_theme_stylebox_override("normal", ThemeType.button_style(kind))
	toggle.add_theme_stylebox_override("hover",
		ThemeType.button_style(kind, 14.0, Color("#fffdf6")))
	toggle.add_theme_stylebox_override("pressed",
		ThemeType.button_style(kind, 14.0, Color("#eadcc6")))
	toggle.add_theme_stylebox_override("focus", ThemeType.focus_ring())


func _on_reset_all() -> void:
	cancel_rebind()
	SettingsType.set_value("resolution_index", SettingsType.DEFAULTS["resolution_index"])
	SettingsType.set_value("window_mode", SettingsType.DEFAULTS["window_mode"])
	SettingsType.set_value("vsync", SettingsType.DEFAULTS["vsync"])
	SettingsType.set_value("ui_scale", SettingsType.DEFAULTS["ui_scale"])
	SettingsType.set_value("shake_strength", SettingsType.DEFAULTS["shake_strength"])
	SettingsType.set_value("reduce_flash", SettingsType.DEFAULTS["reduce_flash"])
	SettingsType.set_value("actor_outline", SettingsType.DEFAULTS["actor_outline"])
	SettingsType.set_value("show_preview_shortcut", SettingsType.DEFAULTS["show_preview_shortcut"])
	SettingsType.set_touch_controls_mode(String(SettingsType.DEFAULTS["touch_controls_mode"]))
	SettingsType.set_value("volume_master", SettingsType.DEFAULTS["volume_master"])
	SettingsType.set_value("volume_bgm", SettingsType.DEFAULTS["volume_bgm"])
	SettingsType.set_value("volume_sfx", SettingsType.DEFAULTS["volume_sfx"])
	SettingsType.set_value("language", SettingsType.DEFAULTS["language"])
	for action in SettingsType.DEFAULT_BINDINGS.keys():
		SettingsType.set_key_code(action, int(SettingsType.DEFAULT_BINDINGS[action]))
	SettingsType.apply_display()
	SettingsType.apply_audio()
	ui_scale_changed.emit(float(SettingsType.DEFAULTS["ui_scale"]))
	touch_controls_mode_changed.emit(SettingsType.get_touch_controls_mode())
	# 重建页签，把界面上显示的旧数值刷掉。
	for child in _tab_container.get_children():
		_tab_container.remove_child(child)
		child.queue_free()
	_build_display_tab()
	_build_audio_tab()
	_build_binding_tab()
	_build_assist_tab()


func _on_close_pressed() -> void:
	cancel_rebind()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _rebind_action != "":
		if event is InputEventKey:
			var key := event as InputEventKey
			if not key.pressed or key.echo:
				return
			# Esc 取消改键而不是把 Esc 绑到战斗动作上。
			if key.keycode == KEY_ESCAPE:
				cancel_rebind()
				get_viewport().set_input_as_handled()
				return
			SettingsType.set_key_code(_rebind_action, key.keycode)
			if _rebind_row != null and is_instance_valid(_rebind_row):
				var value_label := _rebind_row.find_child("Value", true, false) as Label
				if value_label != null:
					value_label.text = SettingsType.action_display_name(_rebind_action)
			_rebind_action = ""
			_rebind_row = null
			get_viewport().set_input_as_handled()
			return
		if event is InputEventJoypadButton:
			var pad := event as InputEventJoypadButton
			if pad.pressed and pad.button_index == JOY_BUTTON_B:
				cancel_rebind()
				get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton:
			var mouse := event as InputEventMouseButton
			if mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT:
				cancel_rebind()
				get_viewport().set_input_as_handled()
		return
	# 手柄 LB / RB 在设置四个页签间快速切换。
	if event is InputEventJoypadButton and _tab_container != null and _tab_container.get_tab_count() > 1:
		var pad := event as InputEventJoypadButton
		if not pad.pressed:
			return
		var count := _tab_container.get_tab_count()
		if pad.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_tab_container.current_tab = (count + _tab_container.current_tab - 1) % count
			get_viewport().set_input_as_handled()
		elif pad.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			_tab_container.current_tab = (_tab_container.current_tab + 1) % count
			get_viewport().set_input_as_handled()
