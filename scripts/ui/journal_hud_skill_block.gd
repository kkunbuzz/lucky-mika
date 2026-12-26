class_name JournalHudSkillBlock
extends RefCounted
## 右下技能面板：半透明暗底横排图标栏 + 冷却进度环，就绪清晰、冷却变暗加环、蓄力亮起加金环。
# 节点仍挂在 host（LuckyJournalBattleHud）下，层级与绘制顺序不变；
# 保留 label 与 bar 隐藏节点并持续同步，兼容既有白盒回归测试。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

const TILE_SIZE := 52.0
const TILE_GAP := 8.0
const DOCK_PAD := 8.0
const READY_ICON_ALPHA := 0.85
const COOL_ICON_ALPHA := 0.40
const CHARGE_ICON_ALPHA := 1.0
const COLOR_COOL_RING := Color(0.42, 0.86, 1.0, 0.96)
const COLOR_CHARGE_RING := Color(0.98, 0.80, 0.30, 0.98)

var _host = null
var _tiles: Dictionary = {}


class CooldownRingControl extends Control:
	var progress := 1.0
	var active := false
	var ring_color := Color(0.42, 0.86, 1.0, 0.96)
	var dim_overlay := false

	func set_ring(is_active: bool, ratio: float, color: Color, dim: bool) -> void:
		var clamped := clampf(ratio, 0.0, 1.0)
		if active == is_active and is_equal_approx(progress, clamped) \
				and ring_color == color and dim_overlay == dim:
			return
		active = is_active
		progress = clamped
		ring_color = color
		dim_overlay = dim
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5 - 3.0
		if radius <= 2.0:
			return
		if not active:
			draw_arc(center, radius, 0.0, TAU, 36, Color(0.96, 0.92, 0.84, 0.26), 1.5, true)
			return
		if dim_overlay:
			draw_circle(center, radius - 2.0, Color(0.03, 0.04, 0.06, 0.38))
		draw_arc(center, radius, 0.0, TAU, 36, Color(0.10, 0.12, 0.16, 0.72), 3.0, true)
		var start_angle := -PI * 0.5
		var sweep := TAU * progress
		if sweep > 0.02:
			draw_arc(center, radius, start_angle, start_angle + sweep, 40, ring_color, 3.2, true)
		if progress > 0.02 and progress < 0.99:
			var tip_angle := start_angle + sweep
			var tip := center + Vector2(cos(tip_angle), sin(tip_angle)) * radius
			draw_circle(tip, 2.6, Color(1.0, 1.0, 1.0, 0.95))


func initialize(host) -> void:
	_host = host


func _build_dash_block() -> void:
	_host._ensure_skill_panel()
	var row = _host._make_skill_row("trait_dash_cooldown", "DashBlock")
	_host._dash_icon = row.get("icon_tex", null) as TextureRect
	_host._dash_label = row["label"] as Label
	_host._dash_bar = row["bar"] as ProgressBar
	_host._dash_ready_style = _host._bar_style("gold")
	_host._dash_cool_style = _host._bar_style("blue")
	_host._dash_bar.add_theme_stylebox_override("fill", _host._dash_ready_style)
	_tiles["dash"] = row
	_set_tile_visual("dash", "ready", 1.0, COLOR_COOL_RING)
	_update_dash_blink(0.0)


func _build_throw_block() -> void:
	var row = _host._make_skill_row("trait_fireball_ricochet", "ThrowBlock")
	_host._throw_label = row["label"] as Label
	_host._throw_bar = row["bar"] as ProgressBar
	_host._throw_ready_style = _host._bar_style("gold")
	_host._throw_cool_style = _host._bar_style("blue")
	_host._throw_bar.add_theme_stylebox_override("fill", _host._throw_ready_style)
	_tiles["throw"] = row
	_set_tile_visual("throw", "ready", 1.0, COLOR_COOL_RING)


func _build_heavy_block() -> void:
	var row = _host._make_skill_row("trait_heavy_damage", "HeavyBlock")
	_host._heavy_label = row["label"] as Label
	_host._heavy_bar = row["bar"] as ProgressBar
	_host._heavy_ready_style = _host._bar_style("gold")
	_host._heavy_cool_style = _host._bar_style("blue")
	_host._heavy_bar.add_theme_stylebox_override("fill", _host._heavy_ready_style)
	_tiles["heavy"] = row
	_set_tile_visual("heavy", "ready", 1.0, COLOR_COOL_RING)


func _build_charge_block() -> void:
	var row = _host._make_skill_row("trait_charge_shot", "ChargeBlock")
	_host._charge_root = row["root"] as HBoxContainer
	_host._charge_label = row["label"] as Label
	_host._charge_bar = row["bar"] as ProgressBar
	_host._charge_ready_style = _host._bar_style("gold")
	_host._charge_active_style = _host._bar_style("gold")
	_host._charge_cool_style = _host._bar_style("blue")
	_host._charge_root.visible = false
	# 蓄力闪电图标自带浅色圆底、原图亮度偏高，略压明度与其余三枚手绘图标视觉齐平。
	var charge_tex: TextureRect = row.get("icon_tex", null) as TextureRect
	if charge_tex != null:
		charge_tex.self_modulate = Color(0.88, 0.86, 0.82, 1.0)
	_tiles["charge"] = row
	_set_tile_visual("charge", "ready", 1.0, COLOR_CHARGE_RING)


func _ensure_skill_panel() -> void:
	if _host._skill_panel != null:
		return
	_host._skill_wrapper = Control.new()
	_host._skill_wrapper.name = "SkillPanel"
	_host._skill_wrapper.anchor_left = 1.0
	_host._skill_wrapper.anchor_top = _host.SAFE_BOTTOM_RATIO
	_host._skill_wrapper.anchor_right = 1.0
	_host._skill_wrapper.anchor_bottom = _host.SAFE_BOTTOM_RATIO
	_host._skill_wrapper.offset_left = -_host.MARGIN - _host.SKILL_PANEL_WIDTH
	_host._skill_wrapper.offset_right = -_host.MARGIN
	_host._skill_wrapper.offset_bottom = 0.0
	_host._skill_wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(_host._skill_wrapper)

	_host._skill_panel = PanelContainer.new()
	_host._skill_panel.name = "SkillPaper"
	_host._skill_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dock_style := StyleBoxFlat.new()
	dock_style.bg_color = Color(0.06, 0.06, 0.08, 0.45)
	dock_style.border_color = Color(0.92, 0.86, 0.76, 0.24)
	dock_style.set_border_width_all(1)
	dock_style.set_corner_radius_all(14)
	dock_style.content_margin_left = DOCK_PAD
	dock_style.content_margin_right = DOCK_PAD
	dock_style.content_margin_top = DOCK_PAD
	dock_style.content_margin_bottom = DOCK_PAD
	_host._skill_panel.add_theme_stylebox_override("panel", dock_style)
	_host._skill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._skill_wrapper.add_child(_host._skill_panel)

	var row_bar := HBoxContainer.new()
	row_bar.name = "SkillRows"
	row_bar.add_theme_constant_override("separation", int(TILE_GAP))
	row_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._skill_column = row_bar
	_host._skill_panel.add_child(row_bar)


func _make_tile_style(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(1)
	box.set_corner_radius_all(10)
	return box


func _make_skill_row(icon_name: String, node_name: String) -> Dictionary:
	var row := HBoxContainer.new()
	row.name = node_name
	row.custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE)
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._skill_column.add_child(row)

	var slot := Control.new()
	slot.custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(slot)

	var ready_bg := _make_tile_style(Color(0.93, 0.89, 0.80, 0.32), Color(0.96, 0.91, 0.82, 0.42))
	var cool_bg := _make_tile_style(Color(0.06, 0.06, 0.08, 0.56), Color(0.65, 0.72, 0.80, 0.22))
	var charge_bg := _make_tile_style(Color(0.98, 0.88, 0.62, 0.38), Color(0.98, 0.82, 0.36, 0.75))

	var bg := PanelContainer.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", ready_bg)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(bg)

	# 图标独立容器：让冷却环始终保持全亮，不与图标压暗叠乘。
	var icon_wrap := Control.new()
	icon_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(icon_wrap)

	var icon_tex: TextureRect = _host._make_icon(icon_name, 34.0)
	icon_tex.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	icon_tex.offset_left = -17.0
	icon_tex.offset_top = -17.0
	icon_tex.offset_right = 17.0
	icon_tex.offset_bottom = 17.0
	icon_wrap.add_child(icon_tex)

	var ring := CooldownRingControl.new()
	ring.name = "CooldownRing"
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(ring)

	# 保留文字标签与进度条隐藏节点，保持既有状态缓存测试接口不变。
	var label := ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED_ON_DARK)
	label.visible = false
	slot.add_child(label)

	var holder := Control.new()
	holder.visible = false
	slot.add_child(holder)
	var bar = _host._make_bar(holder, _host._bar_style("gold"))
	bar.visible = false

	return {
		"root": row,
		"slot": slot,
		"icon": bg,
		"icon_wrap": icon_wrap,
		"icon_tex": icon_tex,
		"ring": ring,
		"label": label,
		"bar": bar,
		"ready_bg": ready_bg,
		"cool_bg": cool_bg,
		"charge_bg": charge_bg,
		"visual_mode": "",
	}


## mode: "ready"（就绪清晰） / "cool"（冷却压暗+环） / "charging"（蓄力亮起+金环）
func _set_tile_visual(key: String, mode: String, ratio: float, color: Color) -> void:
	if not _tiles.has(key):
		return
	var tile: Dictionary = _tiles[key]
	var bg: PanelContainer = tile.get("icon", null) as PanelContainer
	var icon_wrap: Control = tile.get("icon_wrap", null) as Control
	var ring: CooldownRingControl = tile.get("ring", null) as CooldownRingControl
	if String(tile.get("visual_mode", "")) != mode:
		tile["visual_mode"] = mode
		if bg != null:
			if mode == "cool":
				bg.add_theme_stylebox_override("panel", tile["cool_bg"])
			elif mode == "charging":
				bg.add_theme_stylebox_override("panel", tile["charge_bg"])
			else:
				bg.add_theme_stylebox_override("panel", tile["ready_bg"])
		if icon_wrap != null:
			if mode == "cool":
				# 翻滚图标在 _update_dash_blink 中直接压暗 _dash_icon.modulate.a，此处置 1.0 避免叠乘过暗。
				var cool_alpha: float = 1.0 if key == "dash" else COOL_ICON_ALPHA
				icon_wrap.modulate = Color(1.0, 1.0, 1.0, cool_alpha)
			elif mode == "charging":
				icon_wrap.modulate = Color(1.0, 1.0, 1.0, CHARGE_ICON_ALPHA)
			else:
				icon_wrap.modulate = Color(1.0, 1.0, 1.0, READY_ICON_ALPHA)
	if ring != null:
		ring.set_ring(mode != "ready", ratio, color, mode == "cool")


func _refresh_skill_panel_layout() -> void:
	if _host._skill_panel == null or _host._skill_wrapper == null:
		return
	var visible_tiles := 3
	if _host._charge_root != null and _host._charge_root.visible:
		visible_tiles = 4
	var width: float = DOCK_PAD * 2.0 \
		+ TILE_SIZE * float(visible_tiles) \
		+ TILE_GAP * float(visible_tiles - 1)
	var height: float = DOCK_PAD * 2.0 + TILE_SIZE
	_host._skill_wrapper.offset_left = -_host.MARGIN - width
	_host._skill_wrapper.offset_right = -_host.MARGIN
	_host._skill_wrapper.offset_top = -height
	_host._skill_wrapper.offset_bottom = 0.0
	_host._skill_wrapper.custom_minimum_size = Vector2(width, height)


func set_throw(cooldown_left: float, cooldown_total: float) -> void:
	_host._throw_left = maxf(0.0, cooldown_left)
	_host._throw_total = maxf(0.001, cooldown_total)
	_host._throw_ready = _host._throw_left <= 0.0
	var ratio: float = clampf(1.0 - _host._throw_left / _host._throw_total, 0.0, 1.0)
	if _host._throw_bar != null:
		_host._throw_bar.value = ratio * 100.0
	_set_tile_visual("throw", "ready" if _host._throw_ready else "cool", ratio, COLOR_COOL_RING)
	var signature = Vector2i(SettingsType.key_code("throw"), 1 if _host._throw_ready else 0)
	if signature == _host._throw_state_cache:
		return
	_host._throw_state_cache = signature
	if _host._throw_bar != null:
		_host._throw_bar.add_theme_stylebox_override("fill",
			_host._throw_ready_style if _host._throw_ready else _host._throw_cool_style)
	if _host._throw_label != null:
		_host._throw_label.text = "投掷 %s%s" % [
			SettingsType.key_name(SettingsType.key_code("throw")),
			" · 就绪" if _host._throw_ready else "",
		]
		_host._throw_label.add_theme_color_override("font_color",
			ThemeType.COLOR_MINT_LIGHT if _host._throw_ready else ThemeType.COLOR_MUTED_ON_DARK)


func set_heavy(cooldown_left: float, cooldown_total: float) -> void:
	_host._heavy_left = maxf(0.0, cooldown_left)
	_host._heavy_total = maxf(0.001, cooldown_total)
	_host._heavy_ready = _host._heavy_left <= 0.0
	var ratio: float = clampf(1.0 - _host._heavy_left / _host._heavy_total, 0.0, 1.0)
	if _host._heavy_bar != null:
		_host._heavy_bar.value = ratio * 100.0
	_set_tile_visual("heavy", "ready" if _host._heavy_ready else "cool", ratio, COLOR_COOL_RING)
	var signature = Vector2i(SettingsType.key_code("heavy"), 1 if _host._heavy_ready else 0)
	if signature == _host._heavy_state_cache:
		return
	_host._heavy_state_cache = signature
	if _host._heavy_bar != null:
		_host._heavy_bar.add_theme_stylebox_override("fill",
			_host._heavy_ready_style if _host._heavy_ready else _host._heavy_cool_style)
	if _host._heavy_label != null:
		_host._heavy_label.text = "重击 %s/右键%s" % [
			SettingsType.key_name(SettingsType.key_code("heavy")),
			" · 就绪" if _host._heavy_ready else "",
		]
		_host._heavy_label.add_theme_color_override("font_color",
			ThemeType.COLOR_MINT_LIGHT if _host._heavy_ready else ThemeType.COLOR_MUTED_ON_DARK)


func set_charge_shot(unlocked: bool, charging: bool, ratio: float,
		cooldown_left: float, cooldown_total: float) -> void:
	if _host._charge_root == null:
		return
	if _host._charge_root.visible != unlocked:
		_host._charge_root.visible = unlocked
		_host._refresh_skill_panel_layout()
	if not unlocked:
		return
	var ready := cooldown_left <= 0.0
	var state := 0 if charging else (1 if ready else 2)
	var tenth := 0 if state != 2 else int(round(cooldown_left * 10.0))
	var signature := Vector3i(SettingsType.key_code("charge"), state, tenth)
	if signature != _host._charge_state_cache:
		_host._charge_state_cache = signature
		if state == 0:
			_host._charge_label.text = "蓄力 %s · 蓄力中" % SettingsType.key_name(
				SettingsType.key_code("charge"))
			_host._charge_label.add_theme_color_override("font_color",
				ThemeType.COLOR_GOLD)
			_host._charge_bar.add_theme_stylebox_override("fill", _host._charge_active_style)
		elif state == 1:
			_host._charge_label.text = "蓄力 %s · 就绪" % SettingsType.key_name(
				SettingsType.key_code("charge"))
			_host._charge_label.add_theme_color_override("font_color",
				ThemeType.COLOR_MINT_LIGHT)
			_host._charge_bar.add_theme_stylebox_override("fill", _host._charge_ready_style)
		else:
			_host._charge_label.text = "蓄力 %s · 冷却 %.1fs" % [
				SettingsType.key_name(SettingsType.key_code("charge")),
				cooldown_left,
			]
			_host._charge_label.add_theme_color_override("font_color",
				ThemeType.COLOR_MUTED_ON_DARK)
			_host._charge_bar.add_theme_stylebox_override("fill", _host._charge_cool_style)
	if state == 0:
		var clamped := clampf(ratio, 0.0, 1.0)
		_host._charge_bar.value = clamped * 100.0
		_set_tile_visual("charge", "charging", clamped, COLOR_CHARGE_RING)
	elif state == 1:
		_host._charge_bar.value = 100.0
		_set_tile_visual("charge", "ready", 1.0, COLOR_CHARGE_RING)
	else:
		var cd_ratio := clampf(1.0 - cooldown_left / maxf(0.001, cooldown_total), 0.0, 1.0)
		_host._charge_bar.value = cd_ratio * 100.0
		_set_tile_visual("charge", "cool", cd_ratio, COLOR_COOL_RING)


func set_dash(cooldown_left: float, cooldown_total: float) -> void:
	_host._dash_left = maxf(0.0, cooldown_left)
	_host._dash_total = maxf(0.001, cooldown_total)
	_host._dash_ready = _host._dash_left <= 0.0
	var ratio: float = clampf(1.0 - _host._dash_left / _host._dash_total, 0.0, 1.0)
	if _host._dash_bar == null:
		return
	_host._dash_bar.value = ratio * 100.0
	_set_tile_visual("dash", "ready" if _host._dash_ready else "cool", ratio, COLOR_COOL_RING)
	if _host._dash_ready != _host._dash_was_ready:
		_host._dash_was_ready = _host._dash_ready
		_host._dash_bar.add_theme_stylebox_override("fill",
			_host._dash_ready_style if _host._dash_ready else _host._dash_cool_style)


func _update_dash_blink(delta: float) -> void:
	if _host._dash_icon == null or _host._dash_label == null:
		return
	_host._blink += delta
	if _host._dash_ready:
		_host._dash_icon.modulate = Color.WHITE
		_host._dash_label.text = "翻滚 %s · 就绪" % SettingsType.key_name(
			SettingsType.key_code("dash"))
		_host._dash_label.add_theme_color_override("font_color",
			ThemeType.COLOR_MINT_LIGHT)
		return
	if _host._dash_left <= 0.2:
		var on = fmod(_host._blink, 0.24) < 0.12
		_host._dash_icon.modulate = Color(1.0, 1.0, 1.0, 1.0) if on \
			else Color(1.0, 1.0, 1.0, 0.3)
		_host._dash_label.text = "翻滚 %s · 快了" % SettingsType.key_name(
			SettingsType.key_code("dash"))
		_host._dash_label.add_theme_color_override("font_color",
			ThemeType.COLOR_GOLD if on else ThemeType.COLOR_MUTED_ON_DARK)
	else:
		_host._dash_icon.modulate = Color(1.0, 1.0, 1.0, COOL_ICON_ALPHA)
		_host._dash_label.text = "翻滚 %s" % SettingsType.key_name(
			SettingsType.key_code("dash"))
		_host._dash_label.add_theme_color_override("font_color",
			ThemeType.COLOR_MUTED_ON_DARK)
