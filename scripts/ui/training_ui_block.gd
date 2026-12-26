class_name TrainingUiBlock
extends RefCounted
## 练习模式 HUD 区块：左上信息纸（连击 / 最高 / 累计伤害 / 当前招式 / 姿态 / 技能冷却）、
## 右上操作纸条（重置木桩 / 结束练习）、底部按键提示条，以及全部标签刷新。
# 节点仍挂在宿主（LuckyMikaTraining）下，层级与绘制顺序不变；文案与配色原样搬运。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

var _host = null
var _checklist_header: Label = null
var _checklist_rows: Dictionary = {}


func initialize(host) -> void:
	_host = host


func build() -> void:
	var dim := ColorRect.new()
	dim.name = "TrainingBackdrop"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.015, 0.045, 0.055, 0.30)
	# 底层遮罩维持 STOP 阻止点击穿透回米卡的家，同时把鼠标左右键转给练习输入读取器。
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_backdrop_gui_input.bind(dim))
	_host.add_child(dim)

	var info := PanelContainer.new()
	info.name = "TrainingInfo"
	info.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK, 16.0, 28.0))
	info.position = Vector2(24.0, 24.0)
	info.size = Vector2(510.0, 286.0)
	info.z_index = 40
	_host.add_child(info)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	info.add_child(column)
	column.add_child(ThemeType.make_label("TRAINING CORNER  ·  2.5D", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED_ON_DARK))
	column.add_child(ThemeType.make_label("木桩练习", ThemeType.FONT_HEAD,
		ThemeType.COLOR_CREAM_LIGHT))
	_host._combo_label = ThemeType.make_label("连击 0", ThemeType.FONT_TITLE,
		ThemeType.COLOR_CREAM_LIGHT)
	column.add_child(_host._combo_label)
	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 22)
	column.add_child(stats_row)
	_host._max_label = ThemeType.make_label("最高 0", ThemeType.FONT_BODY,
		ThemeType.COLOR_MUTED_ON_DARK)
	stats_row.add_child(_host._max_label)
	_host._damage_label = ThemeType.make_label("累计伤害 0", ThemeType.FONT_BODY,
		ThemeType.COLOR_MUTED_ON_DARK)
	stats_row.add_child(_host._damage_label)
	_host._move_label = ThemeType.make_label("当前：等待起手", ThemeType.FONT_BODY,
		ThemeType.COLOR_CREAM_LIGHT)
	column.add_child(_host._move_label)
	_host._route_label = ThemeType.make_label("姿态：拳 · 浮空快攻（Q / LT 切换）", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED_ON_DARK)
	column.add_child(_host._route_label)
	_host._ability_label = ThemeType.make_label("", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CREAM_LIGHT)
	column.add_child(_host._ability_label)
	update_ability_label()
	_ignore_mouse_recursive(info)

	var actions := PanelContainer.new()
	actions.name = "TrainingActions"
	actions.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 12.0, 24.0))
	actions.anchor_left = 1.0
	actions.anchor_right = 1.0
	actions.offset_left = -322.0
	actions.offset_top = 24.0
	actions.offset_right = -24.0
	actions.offset_bottom = 150.0
	actions.z_index = 40
	_host.add_child(actions)
	var action_column := VBoxContainer.new()
	action_column.add_theme_constant_override("separation", 7)
	actions.add_child(action_column)
	action_column.add_child(ThemeType.make_label("练习中不会受伤，也不会进入战斗。",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED_ON_DARK))
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	action_column.add_child(action_row)
	var reset_button := ThemeType.make_button("重置木桩", "cream", ThemeType.FONT_CAPTION)
	reset_button.custom_minimum_size = Vector2(132.0, 44.0)
	# 练习场里 Space / 手柄 A 是跳跃，按钮不抢键盘/手柄焦点避免跳跃误点退出或重置。
	reset_button.focus_mode = Control.FOCUS_NONE
	reset_button.pressed.connect(_on_reset_pressed)
	action_row.add_child(reset_button)
	var exit_button := ThemeType.make_button("结束练习", "coral", ThemeType.FONT_CAPTION)
	exit_button.custom_minimum_size = Vector2(132.0, 44.0)
	exit_button.focus_mode = Control.FOCUS_NONE
	exit_button.pressed.connect(_on_exit_pressed)
	action_row.add_child(exit_button)

	var checklist := PanelContainer.new()
	checklist.name = "TrainingChecklist"
	checklist.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM_BAND, 12.0, 22.0))
	checklist.anchor_left = 1.0
	checklist.anchor_right = 1.0
	checklist.offset_left = -322.0
	checklist.offset_top = 160.0
	checklist.offset_right = -24.0
	checklist.offset_bottom = 394.0
	checklist.z_index = 40
	_host.add_child(checklist)
	var check_col := VBoxContainer.new()
	check_col.add_theme_constant_override("separation", 5)
	checklist.add_child(check_col)
	_checklist_header = ThemeType.make_label("出招签注  ·  0 / 5", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL)
	_checklist_header.name = "ChecklistHeader"
	check_col.add_child(_checklist_header)
	_checklist_rows.clear()
	for spec in _host.CHECKLIST_SPECS:
		var item_dict: Dictionary = spec as Dictionary
		var item_id := String(item_dict.get("id", ""))
		var row_lbl := ThemeType.make_label("□  %s" % String(item_dict.get("label", "")),
			ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
		row_lbl.name = "CheckItem_%s" % item_id
		check_col.add_child(row_lbl)
		_checklist_rows[item_id] = {"label": row_lbl, "title": String(item_dict.get("label", ""))}
	update_checklist()
	_ignore_mouse_recursive(checklist)

	var hint_panel := PanelContainer.new()
	hint_panel.name = "TrainingHint"
	hint_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 10.0, 22.0))
	hint_panel.anchor_left = 0.5
	hint_panel.anchor_top = 1.0
	hint_panel.anchor_right = 0.5
	hint_panel.anchor_bottom = 1.0
	hint_panel.offset_left = -540.0
	hint_panel.offset_top = -92.0
	hint_panel.offset_right = 540.0
	hint_panel.offset_bottom = -30.0
	hint_panel.z_index = 40
	_host.add_child(hint_panel)
	var atk_key := SettingsType.key_name(SettingsType.key_code("attack"))
	var heavy_key := SettingsType.key_name(SettingsType.key_code("heavy"))
	var throw_key := SettingsType.key_name(SettingsType.key_code("throw"))
	var charge_key := SettingsType.key_name(SettingsType.key_code("charge"))
	var stance_key := SettingsType.key_name(SettingsType.key_code("stance"))
	var hint := ThemeType.make_label(
		"WASD 移动 · %s/左键 攻击 · %s/右键 重击 · %s 火球 · %s 切姿 · 长按 %s 蓄力 · Space 跳 · Shift 滚 · F5 重置 · Esc 返回" % [
			atk_key, heavy_key, throw_key, stance_key, charge_key
		],
		ThemeType.FONT_CAPTION, ThemeType.COLOR_INK)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_panel.add_child(hint)
	_ignore_mouse_recursive(hint_panel)


func _ignore_mouse_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse_recursive(child)


func _on_backdrop_gui_input(event: InputEvent, dim: Control) -> void:
	if event is InputEventMouseButton:
		_host._input.handle_event(event)
		dim.accept_event()


func _on_reset_pressed() -> void:
	_host._reset_training()


func _on_exit_pressed() -> void:
	_host.close()


func update_ability_label() -> void:
	if _host._ability_label == null or _host._hero == null:
		return
	var throw_key := SettingsType.key_name(SettingsType.key_code("throw"))
	var charge_key := SettingsType.key_name(SettingsType.key_code("charge"))
	var throw_text := "就绪"
	var throw_left: float = _host._hero.throw_cooldown_left()
	if throw_left > 0.0:
		throw_text = "%.1fs" % throw_left
	var charge_text := "就绪"
	if _host._hero.is_charging():
		charge_text = "蓄力 %d%%" % int(round(_host._hero.charge_progress() * 100.0))
	else:
		var charge_left: float = _host._hero.charge_cooldown_left()
		if charge_left > 0.0:
			charge_text = "%.1fs" % charge_left
	var text := "%s 火球 %s   ·   %s 蓄力 %s" % [throw_key, throw_text, charge_key, charge_text]
	if text != _host._ability_text:
		_host._ability_text = text
		_host._ability_label.text = text


func update_labels() -> void:
	if _host._combo_label == null:
		return
	_host._combo_label.text = "连击 %d" % _host._combo_count
	_host._max_label.text = "最高 %d" % _host._max_combo
	_host._damage_label.text = "累计伤害 %d" % _host._total_damage
	var move_label := String(_host.MOVE_LABELS.get(_host._last_move_id, "等待起手")) if _host._last_move_id != "" else "等待起手"
	_host._move_label.text = "当前：%s" % move_label
	var route := "脚 · 破防踢技"
	if _host._hero == null or String(_host._hero.combat_stance) == "A":
		route = "拳 · 浮空快攻"
	_host._route_label.text = "姿态：%s" % route
	update_ability_label()
	update_checklist()


func update_checklist() -> void:
	if _checklist_header == null or _host == null:
		return
	var done_map: Dictionary = _host._checklist_done
	var total: int = _host.CHECKLIST_SPECS.size()
	var count: int = done_map.size()
	if count >= total:
		_checklist_header.text = "★ 热身完毕  ·  %d / %d" % [count, total]
		_checklist_header.add_theme_color_override("font_color", ThemeType.COLOR_MOSS)
	else:
		_checklist_header.text = "出招签注  ·  %d / %d" % [count, total]
		_checklist_header.add_theme_color_override("font_color", ThemeType.COLOR_CORAL)
	for item_id in _checklist_rows.keys():
		var entry: Dictionary = _checklist_rows[item_id]
		var lbl: Label = entry["label"]
		var title := String(entry["title"])
		var ok := done_map.has(item_id)
		lbl.text = ("%s  %s" % ["✓" if ok else "□", title])
		lbl.add_theme_color_override("font_color", ThemeType.COLOR_MOSS if ok else ThemeType.COLOR_MUTED)
