class_name HomeHud
extends RefCounted
## 家中 HUD：信息卡、顶部按钮、互动提示、操作提示、难度条与站位标签。
#
# 节点仍挂在 host 下（层级/尺寸/主题都不变），按钮信号与难度请求回抛给 host。
# host 不做强类型，避免类引用环；host 常量/属性访问返回 Variant，派生局部量显式标类型。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")

var _host = null
var info_panel: PanelContainer = null
var top_buttons: HBoxContainer = null
var hint_panel: PanelContainer = null
var difficulty_panel: PanelContainer = null
var status_label: Label = null
var mood_label: Label = null
var prompt_panel: PanelContainer = null
var prompt_label: Label = null
var easy_button: Button = null
var hard_button: Button = null
var journal_button: Button = null
var reset_save_button: Button = null
var boss_rush_panel: PanelContainer = null
var boss_rush_button: Button = null
var zone_labels: Dictionary = {}
var hotspots: Dictionary = {}
var _hotspot_layer: Control = null
var active_station := ""
var _hovered_station := ""
var _morning_clear := false
var _boss_rush_unlocked := false
var _training_hidden := false
var _has_run := false


func initialize(host) -> void:
	_host = host


func build_zone_labels() -> void:
	# 极简短名标签：平时完全隐藏让客厅画面干净，仅在鼠标悬停或米卡走近时浮现。
	zone_labels[_host.STATION_BOXES] = _make_zone_label("纸箱")
	zone_labels[_host.STATION_WINDOW] = _make_zone_label("窗外")
	zone_labels[_host.STATION_DUMMY] = _make_zone_label("木桩")
	zone_labels[_host.STATION_DESK] = _make_zone_label("手帐")
	for label in zone_labels.values():
		var lbl := label as Label
		lbl.visible = false
		lbl.modulate = Color(1.0, 1.0, 1.0, 0.96)
	_build_hotspots()


func _build_hotspots() -> void:
	if _hotspot_layer != null:
		return
	_hotspot_layer = Control.new()
	_hotspot_layer.name = "HomeHotspots"
	_hotspot_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hotspot_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotspot_layer.z_index = 12
	_host.add_child(_hotspot_layer)
	for station_key in [_host.STATION_BOXES, _host.STATION_WINDOW, _host.STATION_DUMMY, _host.STATION_DESK, _host.STATION_CAT, _host.STATION_DOG, _host.STATION_SHARK]:
		var station := String(station_key)
		var spot := _StationHotspot.new()
		spot.name = "Hotspot_%s" % station
		spot.station_id = station
		spot.mouse_filter = Control.MOUSE_FILTER_STOP
		spot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		spot.focus_mode = Control.FOCUS_NONE
		spot.mouse_entered.connect(_on_hotspot_hover.bind(station, true))
		spot.mouse_exited.connect(_on_hotspot_hover.bind(station, false))
		spot.gui_input.connect(_on_hotspot_input.bind(station))
		_hotspot_layer.add_child(spot)
		hotspots[station] = spot
	sync_companion_hotspots()


func sync_companion_hotspots() -> void:
	for key in [_host.STATION_DOG, _host.STATION_SHARK]:
		var k := String(key)
		var spot := hotspots.get(k) as Control
		if spot != null and _host != null and _host.has_method("is_companion_present"):
			spot.visible = bool(_host.is_companion_present(k))


func _on_hotspot_hover(station: String, entered: bool) -> void:
	if entered and (_host._ui_frozen or _host._modal_open):
		return
	_hovered_station = station if entered else ("" if _hovered_station == station else _hovered_station)
	if hotspots.has(station):
		var spot := hotspots[station] as _StationHotspot
		if spot != null:
			spot.hovered = entered
			spot.queue_redraw()
	_refresh_zone_label_states()


func _on_hotspot_input(event: InputEvent, station: String) -> void:
	if _host._ui_frozen or _host._modal_open:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			if _host.has_method("walk_to_station"):
				_host.walk_to_station(station, true)
			elif _host.has_method("_activate_station"):
				_host._activate_station(station)
			_host.get_viewport().set_input_as_handled()


func _make_zone_label(text_value: String) -> Label:
	var label := ThemeType.make_label(text_value, ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CREAM_LIGHT)
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.09, 0.11, 0.92))
	label.z_index = 14
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(label)
	return label


func build() -> void:
	# 极简左上信息卡：标题与极短进度共两行，留出更多客厅窗景与画面呼吸感。
	info_panel = PanelContainer.new()
	info_panel.name = "HomeInfoPanel"
	info_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 12.0, 22.0))
	info_panel.position = Vector2(24.0, 24.0)
	info_panel.size = Vector2(316.0, 82.0)
	info_panel.z_index = 40
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(info_panel)
	var info_column := VBoxContainer.new()
	info_column.add_theme_constant_override("separation", 2)
	info_panel.add_child(info_column)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	info_column.add_child(title_row)
	var home_title := ThemeType.make_label("米卡的家", ThemeType.FONT_HEAD,
		ThemeType.COLOR_CREAM_LIGHT)
	title_row.add_child(home_title)
	var city_tag := ThemeType.make_label("2079 NEW BEIJING",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED_ON_DARK)
	city_tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	title_row.add_child(city_tag)
	status_label = ThemeType.make_label("雨夜 · 0 / 10 章",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED_ON_DARK)
	info_column.add_child(status_label)
	mood_label = null

	top_buttons = HBoxContainer.new()
	top_buttons.name = "HomeTopButtons"
	top_buttons.anchor_left = 1.0
	top_buttons.anchor_right = 1.0
	top_buttons.offset_left = -568.0
	top_buttons.offset_top = 24.0
	top_buttons.offset_right = -24.0
	top_buttons.offset_bottom = 78.0
	top_buttons.add_theme_constant_override("separation", 8)
	top_buttons.z_index = 40
	_host.add_child(top_buttons)

	journal_button = ThemeType.make_button("开始冒险", "mint", ThemeType.FONT_CAPTION)
	journal_button.name = "HomePrimaryCta"
	journal_button.custom_minimum_size = Vector2(128.0, 48.0)
	journal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_button.pressed.connect(func() -> void: _host.journal_pressed.emit())
	top_buttons.add_child(journal_button)
	var collection_button := _make_top_button("收集册")
	collection_button.pressed.connect(func() -> void: _host.collection_pressed.emit())
	top_buttons.add_child(collection_button)
	var settings_button := _make_top_button("设置")
	settings_button.pressed.connect(func() -> void: _host.settings_pressed.emit())
	top_buttons.add_child(settings_button)
	var achievements_button := _make_top_button("成就")
	achievements_button.pressed.connect(func() -> void: _host.achievements_pressed.emit())
	top_buttons.add_child(achievements_button)
	var quit_button := _make_top_button("退出")
	quit_button.pressed.connect(func() -> void: _host.quit_pressed.emit())
	top_buttons.add_child(quit_button)

	# 危险删档操作「重开存档」从顶部主导航条拆出，作为右上方次级小按钮并走确认弹窗。
	reset_save_button = ThemeType.make_button("重开存档", "coral", ThemeType.FONT_CAPTION)
	reset_save_button.name = "ResetSaveButton"
	reset_save_button.anchor_left = 1.0
	reset_save_button.anchor_right = 1.0
	reset_save_button.offset_left = -148.0
	reset_save_button.offset_right = -24.0
	reset_save_button.offset_top = 86.0
	reset_save_button.offset_bottom = 124.0
	reset_save_button.z_index = 40
	reset_save_button.add_theme_color_override("font_color", ThemeType.COLOR_CREAM_LIGHT)
	reset_save_button.add_theme_color_override("font_hover_color", ThemeType.COLOR_CREAM_LIGHT)
	reset_save_button.add_theme_color_override("font_pressed_color", ThemeType.COLOR_CREAM_LIGHT)
	reset_save_button.add_theme_color_override("font_focus_color", ThemeType.COLOR_CREAM_LIGHT)
	reset_save_button.pressed.connect(func() -> void: _host.new_game_pressed.emit())
	_host.add_child(reset_save_button)

	# 靠近互动点时才浮现的极简短胶囊，平时完全隐藏不占画面。
	prompt_panel = PanelContainer.new()
	prompt_panel.name = "HomePrompt"
	prompt_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 8.0, 20.0))
	prompt_panel.anchor_left = 0.5
	prompt_panel.anchor_top = 1.0
	prompt_panel.anchor_right = 0.5
	prompt_panel.anchor_bottom = 1.0
	prompt_panel.offset_left = -108.0
	prompt_panel.offset_top = -152.0
	prompt_panel.offset_right = 108.0
	prompt_panel.offset_bottom = -106.0
	prompt_panel.z_index = 45
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.visible = false
	_host.add_child(prompt_panel)
	prompt_label = ThemeType.make_label("",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_CREAM_LIGHT)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_panel.add_child(prompt_label)

	hint_panel = PanelContainer.new()
	hint_panel.name = "HomeControlHint"
	hint_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 8.0, 18.0))
	hint_panel.anchor_left = 0.0
	hint_panel.anchor_top = 1.0
	hint_panel.anchor_right = 0.0
	hint_panel.anchor_bottom = 1.0
	hint_panel.offset_left = 24.0
	hint_panel.offset_top = -76.0
	hint_panel.offset_right = 274.0
	hint_panel.offset_bottom = -30.0
	hint_panel.z_index = 40
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(hint_panel)
	var hint := ThemeType.make_label("点击直达 · WASD / E",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_INK)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_panel.add_child(hint)

	difficulty_panel = PanelContainer.new()
	difficulty_panel.name = "HomeDifficulty"
	difficulty_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 10.0, 22.0))
	difficulty_panel.anchor_left = 1.0
	difficulty_panel.anchor_top = 1.0
	difficulty_panel.anchor_right = 1.0
	difficulty_panel.anchor_bottom = 1.0
	difficulty_panel.offset_left = -338.0
	difficulty_panel.offset_top = -92.0
	difficulty_panel.offset_right = -24.0
	difficulty_panel.offset_bottom = -30.0
	difficulty_panel.z_index = 40
	_host.add_child(difficulty_panel)
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 8)
	difficulty_panel.add_child(diff_row)
	var diff_label := ThemeType.make_label("难度", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED_ON_DARK)
	diff_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	diff_row.add_child(diff_label)
	easy_button = _make_difficulty_button("简单")
	easy_button.pressed.connect(func() -> void: _host._request_difficulty("simple"))
	diff_row.add_child(easy_button)
	hard_button = _make_difficulty_button("困难")
	hard_button.pressed.connect(func() -> void: _host._request_difficulty("hard"))
	diff_row.add_child(hard_button)

	# 06:12 清晨放晴解锁入口：「梦境连战（Boss Rush）」（首轮通关前完全隐藏）。
	boss_rush_panel = PanelContainer.new()
	boss_rush_panel.name = "HomeBossRush"
	boss_rush_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 8.0, 20.0))
	boss_rush_panel.anchor_left = 1.0
	boss_rush_panel.anchor_top = 1.0
	boss_rush_panel.anchor_right = 1.0
	boss_rush_panel.anchor_bottom = 1.0
	boss_rush_panel.offset_left = -338.0
	boss_rush_panel.offset_top = -156.0
	boss_rush_panel.offset_right = -24.0
	boss_rush_panel.offset_bottom = -98.0
	boss_rush_panel.z_index = 40
	boss_rush_panel.visible = false
	_host.add_child(boss_rush_panel)
	boss_rush_button = ThemeType.make_button("梦境连战 · Boss Rush", "gold", ThemeType.FONT_CAPTION)
	boss_rush_button.name = "BossRushButton"
	boss_rush_button.pressed.connect(func() -> void: _host.boss_rush_pressed.emit())
	boss_rush_panel.add_child(boss_rush_button)


func _make_top_button(text_value: String) -> Button:
	var button := ThemeType.make_button(text_value, "cream", ThemeType.FONT_CAPTION)
	button.custom_minimum_size = Vector2(92.0, 48.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func _make_difficulty_button(text_value: String) -> Button:
	var button := ThemeType.make_button(text_value, "cream", ThemeType.FONT_CAPTION)
	button.custom_minimum_size = Vector2(88.0, 44.0)
	return button


func place_zone_labels() -> void:
	var host_size: Vector2 = _host.size
	if zone_labels.is_empty() or host_size.x <= 1.0:
		return
	var boxes_label: Label = zone_labels[_host.STATION_BOXES]
	boxes_label.position = Vector2(host_size.x * 0.012, host_size.y * 0.61)
	var window_label: Label = zone_labels[_host.STATION_WINDOW]
	window_label.position = Vector2(host_size.x * 0.08, host_size.y * 0.51)
	var dummy_label: Label = zone_labels[_host.STATION_DUMMY]
	dummy_label.position = Vector2(host_size.x * 0.48 - 78.0, host_size.y * 0.54)
	var desk_label: Label = zone_labels[_host.STATION_DESK]
	desk_label.position = Vector2(host_size.x * 0.82 - 56.0, host_size.y * 0.50)
	_place_hotspots(host_size)


func _place_hotspots(host_size: Vector2) -> void:
	if hotspots.is_empty() or host_size.x <= 1.0:
		return
	var art_scale: float = _host._home_art_scale()
	var ground_y: float = _host._ground_y
	if ground_y <= 1.0:
		ground_y = host_size.y * float(_host.GROUND_RATIO)
	var boxes_spot := hotspots.get(_host.STATION_BOXES) as Control
	if boxes_spot != null:
		var boxes_w := 148.0 * art_scale
		var boxes_h := 160.0 * art_scale
		var boxes_top := maxf(164.0, (ground_y - 96.0) - boxes_h)
		boxes_spot.position = Vector2(maxf(8.0, host_size.x * 0.055 - boxes_w * 0.5), boxes_top)
		boxes_spot.size = Vector2(boxes_w, maxf(64.0, (ground_y - 96.0) - boxes_top))
	var win_spot := hotspots.get(_host.STATION_WINDOW) as Control
	if win_spot != null:
		var win_top := maxf(164.0, host_size.y * 0.12)
		var win_bottom := maxf(win_top + 80.0, host_size.y * 0.42)
		win_spot.position = Vector2(host_size.x * 0.105, win_top)
		win_spot.size = Vector2(host_size.x * 0.295, win_bottom - win_top)
	var dummy_spot := hotspots.get(_host.STATION_DUMMY) as Control
	if dummy_spot != null:
		var dummy_w := 150.0 * art_scale
		var dummy_h := 240.0 * art_scale
		dummy_spot.position = Vector2(host_size.x * 0.48 - dummy_w * 0.5, (ground_y + 12.0) - dummy_h)
		dummy_spot.size = Vector2(dummy_w, dummy_h)
	var desk_spot := hotspots.get(_host.STATION_DESK) as Control
	if desk_spot != null:
		var desk_w := 280.0 * art_scale
		var desk_h := 200.0 * art_scale
		var desk_offset: float = _host.DESK_GROUND_OFFSET
		desk_spot.position = Vector2(host_size.x * 0.82 - desk_w * 0.5, (ground_y + desk_offset) - desk_h)
		desk_spot.size = Vector2(desk_w, desk_h)
	var cat_spot := hotspots.get(_host.STATION_CAT) as Control
	if cat_spot != null:
		var cat_w := 124.0 * art_scale
		var cat_h := 96.0 * art_scale
		var nest_x_ratio: float = _host.PET_NEST_X_RATIO
		var nest_offset: float = _host.PET_NEST_GROUND_OFFSET
		cat_spot.position = Vector2(host_size.x * nest_x_ratio - cat_w * 0.5, (ground_y + nest_offset + 6.0) - cat_h)
		cat_spot.size = Vector2(cat_w, cat_h)
	var dog_spot := hotspots.get(_host.STATION_DOG) as Control
	if dog_spot != null:
		var dog_w := 104.0 * art_scale
		var dog_h := 98.0 * art_scale
		dog_spot.position = Vector2(host_size.x * 0.325 - dog_w * 0.5, (ground_y + 24.0) - dog_h)
		dog_spot.size = Vector2(dog_w, dog_h)
	var shark_spot := hotspots.get(_host.STATION_SHARK) as Control
	if shark_spot != null:
		var shark_w := 112.0 * art_scale
		var shark_h := 102.0 * art_scale
		shark_spot.position = Vector2(host_size.x * 0.635 - shark_w * 0.5, (ground_y + 26.0) - shark_h)
		shark_spot.size = Vector2(shark_w, shark_h)
	sync_companion_hotspots()


func _refresh_zone_label_states() -> void:
	for key in zone_labels:
		var lbl := zone_labels[key] as Label
		if lbl == null:
			continue
		if _training_hidden:
			lbl.visible = false
			continue
		var highlighted: bool = String(key) == active_station or String(key) == _hovered_station
		# 平时隐藏房间浮空字，悬停或走近对应家具时才浮现，让客厅画面简洁纯粹。
		lbl.visible = highlighted
		if not highlighted:
			continue
		lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
		lbl.add_theme_color_override("font_color", Color("#f6dfa6"))
		lbl.pivot_offset = lbl.size * 0.5
		lbl.scale = Vector2(1.06, 1.06)


func update_prompt(station: String) -> void:
	if station == active_station:
		_refresh_zone_label_states()
		return
	active_station = station
	_refresh_zone_label_states()
	if prompt_panel == null or prompt_label == null:
		return
	if _training_hidden:
		prompt_panel.visible = false
		return
	# 站位常量来自 host（Variant），这里用显式比较，避免 match 表达式模式。
	var station_boxes: String = _host.STATION_BOXES
	var station_window: String = _host.STATION_WINDOW
	var station_dummy: String = _host.STATION_DUMMY
	var station_desk: String = _host.STATION_DESK
	var station_cat: String = _host.STATION_CAT
	var station_dog: String = _host.STATION_DOG
	var station_shark: String = _host.STATION_SHARK
	if station == station_boxes:
		prompt_label.text = "E · 纸箱"
		prompt_panel.visible = true
	elif station == station_window:
		prompt_label.text = "E · 晴空" if _morning_clear else "E · 窗外"
		prompt_panel.visible = true
	elif station == station_dummy:
		prompt_label.text = "E · 木桩"
		prompt_panel.visible = true
	elif station == station_desk:
		prompt_label.text = "E · 手帐"
		prompt_panel.visible = true
	elif station == station_cat:
		prompt_label.text = "E · 小白猫"
		prompt_panel.visible = true
	elif station == station_dog:
		prompt_label.text = "E · 哈士奇"
		prompt_panel.visible = true
	elif station == station_shark:
		prompt_label.text = "E · 鲨鲨"
		prompt_panel.visible = true
	else:
		prompt_label.text = ""
		prompt_panel.visible = false


func set_morning_clear(cleared: bool) -> void:
	_morning_clear = cleared
	if _host != null and zone_labels.has(_host.STATION_WINDOW):
		var win_lbl: Label = zone_labels[_host.STATION_WINDOW]
		win_lbl.text = "晴空" if cleared else "窗外"
	if prompt_label != null:
		var prev_station := active_station
		active_station = "__FORCE_REFRESH__"
		update_prompt(prev_station)


func set_session_summary(cleared_count: int, unlocked_level: int,
		has_run: bool, difficulty: String) -> void:
	_has_run = has_run
	if journal_button != null:
		journal_button.text = "继续冒险" if has_run else "开始冒险"
		# 主入口按钮始终保持薄荷绿 CTA 强调，不因进入过选关页再退回而退化为普通奶油按钮。
		journal_button.add_theme_stylebox_override("normal", ThemeType.button_style("mint"))
		journal_button.add_theme_stylebox_override("hover", ThemeType.button_style("mint", 14.0, Color("#fffdf6")))
		journal_button.add_theme_stylebox_override("pressed", ThemeType.button_style("mint", 14.0, Color("#eadcc6")))
		journal_button.add_theme_stylebox_override("focus", ThemeType.focus_ring())
		journal_button.add_theme_color_override("font_color", ThemeType.COLOR_INK)
		journal_button.add_theme_color_override("font_hover_color", ThemeType.COLOR_INK)
		journal_button.add_theme_color_override("font_pressed_color", ThemeType.COLOR_INK)
		journal_button.add_theme_color_override("font_focus_color", ThemeType.COLOR_INK)
	if status_label == null:
		return
	if _morning_clear:
		status_label.text = "06:12 晴朗的清晨 · %d / 10" % maxi(cleared_count, 10)
		status_label.add_theme_color_override("font_color", Color("#f6dfa6"))
	elif has_run:
		status_label.text = "已通 %d / 10 章 · 第 %d 章" % [cleared_count, unlocked_level]
		status_label.add_theme_color_override("font_color", ThemeType.COLOR_MUTED_ON_DARK)
	else:
		status_label.text = "雨夜 · 0 / 10 章"
		status_label.add_theme_color_override("font_color", ThemeType.COLOR_MUTED_ON_DARK)
	if prompt_label != null:
		var prev_station := active_station
		active_station = "__FORCE_REFRESH__"
		update_prompt(prev_station)
	set_difficulty(difficulty)


func set_difficulty(value: String) -> void:
	if easy_button == null or hard_button == null:
		return
	var easy_active := value != "hard"
	_style_difficulty_button(easy_button, easy_active)
	_style_difficulty_button(hard_button, not easy_active)


func set_boss_rush_state(unlocked: bool, best_rank: String = "") -> void:
	_boss_rush_unlocked = unlocked
	if boss_rush_panel == null or boss_rush_button == null:
		return
	boss_rush_panel.visible = unlocked and not _training_hidden
	if best_rank != "":
		boss_rush_button.text = "梦境连战 · 最佳 %s" % best_rank.to_upper()
	else:
		boss_rush_button.text = "梦境连战 · Boss Rush"


## 进入木桩练习模式时隐藏客厅外围 HUD 与热区，避免双层 UI 叠字遮挡练习条。
func set_training_hidden(hidden: bool) -> void:
	_training_hidden = hidden
	if info_panel != null:
		info_panel.visible = not hidden
	if top_buttons != null:
		top_buttons.visible = not hidden
	if reset_save_button != null:
		reset_save_button.visible = not hidden
	if hint_panel != null:
		hint_panel.visible = not hidden
	if difficulty_panel != null:
		difficulty_panel.visible = not hidden
	if _hotspot_layer != null:
		_hotspot_layer.visible = not hidden
	if boss_rush_panel != null:
		boss_rush_panel.visible = _boss_rush_unlocked and not hidden
	if prompt_panel != null and hidden:
		prompt_panel.visible = false
	_refresh_zone_label_states()


func _style_difficulty_button(button: Button, active: bool) -> void:
	var kind := "mint" if active else "cream"
	button.add_theme_stylebox_override("normal", ThemeType.button_style(kind))
	button.add_theme_stylebox_override("hover", ThemeType.button_style(kind, 14.0, Color("#fffdf6")))
	button.add_theme_stylebox_override("pressed", ThemeType.button_style(kind, 14.0, Color("#eadcc6")))
	button.add_theme_stylebox_override("focus", ThemeType.focus_ring())


func focus_first() -> void:
	if journal_button != null:
		journal_button.grab_focus()


class _StationHotspot:
	extends Control

	var station_id := ""
	var hovered := false

	func _draw() -> void:
		if not hovered:
			return
		var rect := Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0))
		if rect.size.x <= 4.0 or rect.size.y <= 4.0:
			return
		draw_rect(rect, Color(0.96, 0.87, 0.65, 0.14), true)
		draw_rect(rect, Color(0.42, 0.88, 0.80, 0.72), false, 2.5)
