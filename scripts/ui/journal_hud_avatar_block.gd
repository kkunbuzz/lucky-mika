class_name JournalHudAvatarBlock
extends RefCounted
## 左上头像卡：波次/倒计时/生命格/护盾条/词条列/姿态章，以及头像卡排版刷新。
# 节点仍挂在 host（LuckyJournalBattleHud）下，层级与绘制顺序不变；
# host 不做强类型：常量/属性/方法一律经 _host.XXX 访问，返回 Variant，派生局部量不写 :=。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

var _host = null


func initialize(host) -> void:
	_host = host

func _build_avatar_card() -> void:
	_host._avatar_wrapper = Control.new()
	_host._avatar_wrapper.name = "AvatarCard"
	_host._avatar_wrapper.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_host._avatar_wrapper.offset_left = _host.MARGIN
	_host._avatar_wrapper.offset_top = 22.0
	_host._avatar_wrapper.offset_right = _host.MARGIN + _host.AVATAR_WIDTH
	_host._avatar_wrapper.offset_bottom = 22.0 + _host.AVATAR_HEIGHT
	_host._avatar_wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(_host._avatar_wrapper)

	_host._avatar_card = PanelContainer.new()
	_host._avatar_card.name = "AvatarPaper"
	_host._avatar_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._avatar_card.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 18.0))
	_host._avatar_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._avatar_wrapper.add_child(_host._avatar_card)
	_host._add_stitch(_host._avatar_wrapper, ThemeType.COLOR_THREAD, 12.0, 24.0, 12.0, 8.0, 2.4)
	_host._add_tape(_host._avatar_wrapper, Vector2(-14.0, -16.0), Vector2(118.0, 30.0), -14.0)

	var column := VBoxContainer.new()
	column.name = "AvatarColumn"
	column.add_theme_constant_override("separation", 8)
	_host._avatar_card.add_child(column)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	column.add_child(top_row)

	var avatar_frame := PanelContainer.new()
	avatar_frame.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 4.0, 24.0))
	avatar_frame.custom_minimum_size = Vector2(86, 86)
	top_row.add_child(avatar_frame)
	var avatar := TextureRect.new()
	avatar.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.custom_minimum_size = Vector2(78, 78)
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(_host.AVATAR_PATH):
		avatar.texture = load(_host.AVATAR_PATH) as Texture2D
	avatar_frame.add_child(avatar)

	var info := VBoxContainer.new()
	info.name = "WaveInfo"
	info.add_theme_constant_override("separation", 4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(info)

	# 头像卡顶部只保留波次与用时；关卡名不在这里放徽章。
	_host._wave_label = ThemeType.make_label("第 1 / 3 波", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	info.add_child(_host._wave_label)
	_host._time_label = ThemeType.make_label("00:00", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	info.add_child(_host._time_label)

	# 姿态章：薄荷绿 = 手（拳·浮空），金色 = 脚（踢·破防）；主动切姿 Q/LT 时弹一下。
	var stance_key := SettingsType.key_name(SettingsType.key_code("stance"))
	_host._stance_chip = ThemeType.make_badge("%s 拳 · 浮空" % stance_key, "mint", ThemeType.FONT_CAPTION)
	_host._stance_chip.name = "StanceChip"
	_host._stance_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_host._stance_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._stance_label = _host._stance_chip.get_child(0) as Label
	info.add_child(_host._stance_chip)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 5)
	column.add_child(hp_row)
	hp_row.add_child(_host._make_icon("heart", 18.0))
	var cells := HBoxContainer.new()
	cells.name = "HpCells"
	cells.add_theme_constant_override("separation", 3)
	cells.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(cells)
	for _index in range(_host.HP_CELLS):
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(14.0, 14.0)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cells.add_child(cell)
		var lag = _host._make_bar(cell, _host._cell_bar_style("green"), _host._cell_bar_style("bg"))
		var fill = _host._make_bar(cell, _host._cell_bar_style("green"), _host._cell_bar_style("bg"))
		fill.add_theme_stylebox_override("background", StyleBoxEmpty.new())
		_host._hp_cells.append({"fill": fill, "lag": lag})
	# 与格子血条并排展示精确生命数值（180 / 180），避免玩家只能靠格子估算残血。
	_host._hp_value = ThemeType.make_label("180 / 180", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_INK)
	_host._hp_value.name = "HpValueLabel"
	_host._hp_value.custom_minimum_size = Vector2(72.0, 0.0)
	_host._hp_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_host._hp_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_row.add_child(_host._hp_value)

	_host._shield_row = HBoxContainer.new()
	_host._shield_row.name = "ShieldRow"
	_host._shield_row.add_theme_constant_override("separation", 7)
	_host._shield_row.visible = false
	column.add_child(_host._shield_row)
	_host._shield_row.add_child(_host._make_icon("shield", 18.0))
	var shield_holder := Control.new()
	shield_holder.custom_minimum_size = Vector2(176.0, 14.0)
	shield_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host._shield_row.add_child(shield_holder)
	_host._shield_bar = _host._make_bar(shield_holder, _host._bar_style("blue"))
	_host._shield_bar.max_value = 60.0
	_host._shield_bar.value = 0.0
	_host._shield_value = ThemeType.make_label("0", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_INK)
	_host._shield_value.custom_minimum_size = Vector2(36.0, 0.0)
	_host._shield_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_host._shield_row.add_child(_host._shield_value)
	_host._shield_note = ThemeType.make_label("临界", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL)
	_host._shield_note.name = "ShieldCriticalNote"
	_host._shield_note.visible = false
	_host._shield_row.add_child(_host._shield_note)


func _build_trait_column() -> void:
	_host._trait_column = VBoxContainer.new()
	_host._trait_column.name = "TraitColumn"
	_host._trait_column.add_theme_constant_override("separation", 8)
	_host._trait_column.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_host._trait_column.offset_left = _host.MARGIN
	_host._trait_column.offset_top = 22.0 + _host.AVATAR_HEIGHT + 12.0
	_host._trait_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(_host._trait_column)


func _refresh_avatar_layout() -> void:
	if _host._avatar_wrapper == null or _host._avatar_card == null:
		return
	var height = _host.AVATAR_HEIGHT_SHIELD if _host._shield_row != null \
		and _host._shield_row.visible else _host.AVATAR_HEIGHT
	_host._avatar_wrapper.offset_bottom = 22.0 + height
	_host._avatar_wrapper.custom_minimum_size = Vector2(_host.AVATAR_WIDTH, height)
	if _host._trait_column != null:
		_host._trait_column.offset_top = 22.0 + height + 12.0


func set_wave(index: int, total: int) -> void:
	if _host._wave_label == null:
		return
	var signature := Vector2i(index, total)
	if signature == _host._wave_cache:
		return
	_host._wave_cache = signature
	_host._wave_label.text = "第 %d / %d 波" % [index + 1, total]


func set_timer(seconds: float, target_seconds: float = 0.0) -> void:
	if _host._time_label == null:
		return
	# 倒计时只在整秒变化时重排文本；剩余时间/正计时由 target 是否大于 0 区分。
	var shown := target_seconds - seconds if target_seconds > 0.0 else seconds
	var signature := Vector2i(maxi(0, int(ceil(shown))), 1 if target_seconds > 0.0 else 0)
	if signature == _host._timer_cache:
		return
	_host._timer_cache = signature
	if target_seconds > 0.0:
		_host._time_label.text = "剩余 %s" % _host._fmt_time(shown)
	else:
		_host._time_label.text = "用时 %s" % _host._fmt_time(shown)


func set_level(_level_index: int) -> void:
	pass


func set_health(hp: int, max_hp: int) -> void:
	if _host._hp_cells.is_empty():
		return
	var signature := Vector2i(hp, max_hp)
	if signature == _host._health_cache:
		return
	_host._health_cache = signature
	var ratio := 0.0 if max_hp <= 0 else clampf(
		float(hp) / float(max_hp), 0.0, 1.0)
	var low := ratio <= 0.25
	if _host._hp_value != null:
		_host._hp_value.text = "%d / %d" % [maxi(0, hp), maxi(0, max_hp)]
		_host._hp_value.add_theme_color_override("font_color",
			ThemeType.COLOR_CORAL if low else ThemeType.COLOR_INK)
	if low != _host._hp_low:
		_host._hp_low = low
		var style = _host._cell_bar_style("red") if low else _host._cell_bar_style("green")
		for entry in _host._hp_cells:
			(entry["fill"] as ProgressBar).add_theme_stylebox_override(
				"fill", style)
		if _host._low_hp_edge != null:
			_host._low_hp_edge.visible = low
		_host._low_hp_pulse = 0.0
	for index in range(_host._hp_cells.size()):
		var cell_ratio = clampf(ratio * float(_host.HP_CELLS) - float(index),
			0.0, 1.0)
		(_host._hp_cells[index]["fill"] as ProgressBar).value = cell_ratio * 100.0


func set_shield(value: int, max_value: int = 60) -> void:
	if _host._shield_row == null:
		return
	# 签名用原始显示值（文本不受 max 截断），进度条再单独 clamp。
	var signature := Vector2i(maxi(0, value), max_value)
	if signature == _host._shield_cache:
		return
	_host._shield_cache = signature
	var shown := value > 0
	if _host._shield_row.visible != shown:
		_host._shield_row.visible = shown
		_host._refresh_avatar_layout()
	if _host._shield_bar != null:
		_host._shield_bar.max_value = float(maxi(1, max_value))
		_host._shield_bar.value = float(clampi(value, 0, max_value))
	var low := shown and max_value > 0 and value * 4 <= max_value
	_host._shield_low = low
	if _host._shield_value != null:
		_host._shield_value.text = str(maxi(0, value))
		_host._shield_value.add_theme_color_override("font_color",
			ThemeType.COLOR_CORAL if low else ThemeType.COLOR_INK)
	if _host._shield_note != null:
		_host._shield_note.visible = low
	if not low and _host._shield_row != null:
		_host._shield_row.modulate.a = 1.0


func set_traits(ids: Array) -> void:
	var list: Array[String] = []
	for item in ids:
		list.append(String(item))
	if list == _host._traits:
		return
	_host._traits = list
	if _host._trait_column == null:
		return
	for child in _host._trait_column.get_children():
		_host._trait_column.remove_child(child)
		child.queue_free()
	# 按首次获取顺序合并同种词条并在角标标星数，避免叠星占满左列前 6 格。
	var order: Array[String] = []
	var counts := {}
	for tid in list:
		if not counts.has(tid):
			order.append(tid)
			counts[tid] = 0
		counts[tid] = int(counts[tid]) + 1
	var shown := mini(order.size(), int(_host.MAX_TRAIT_SLOTS))
	for index in range(shown):
		var tid := order[index]
		_host._trait_column.add_child(_host._make_trait_cell(tid, int(counts[tid])))
	if order.size() > shown:
		var more := ThemeType.make_badge("+%d" % (order.size() - shown),
			"ink", ThemeType.FONT_CAPTION)
		more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_host._trait_column.add_child(more)


func set_stance(stance: String) -> void:
	if _host._stance_chip == null or stance == _host._stance_cache:
		return
	_host._stance_cache = stance
	var foot := stance == "B"
	_host._stance_chip.add_theme_stylebox_override("panel",
		ThemeType.badge_style("gold" if foot else "mint"))
	if _host._stance_label != null:
		var stance_key := SettingsType.key_name(SettingsType.key_code("stance"))
		_host._stance_label.text = ("%s 脚 · 破防" if foot else "%s 拳 · 浮空") % stance_key
		_host._stance_label.add_theme_color_override("font_color", ThemeType.COLOR_INK)
	# 切换反馈：缩小弹回，0.22s 内完成，不生成世界特效。
	_host._stance_chip.pivot_offset = _host._stance_chip.size * 0.5
	_host._stance_chip.scale = Vector2(0.82, 0.82)
	var tween: Tween = _host.create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_host._stance_chip, "scale", Vector2.ONE, 0.22)


func refresh_stance_key_hint() -> void:
	if _host == null or _host._stance_label == null:
		return
	var foot: bool = String(_host._stance_cache) == "B"
	var stance_key := SettingsType.key_name(SettingsType.key_code("stance"))
	_host._stance_label.text = ("%s 脚 · 破防" if foot else "%s 拳 · 浮空") % stance_key


func _update_shield_pulse(delta: float) -> void:
	if _host._shield_row == null or not _host._shield_row.visible:
		return
	if not _host._shield_low:
		_host._shield_row.modulate.a = 1.0
		return
	_host._shield_pulse += delta
	_host._shield_row.modulate.a = 0.84 + 0.12 * sin(_host._shield_pulse * 7.0)
