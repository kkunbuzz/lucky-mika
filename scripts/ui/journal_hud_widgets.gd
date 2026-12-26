class_name JournalHudWidgets
extends RefCounted
## 手帐 HUD 共用小工具：进度条/图标片/缝线/胶带/时间格式化/词条格。
# 节点仍挂在 host（LuckyJournalBattleHud）下，层级与绘制顺序不变；
# host 不做强类型：常量/属性/方法一律经 _host.XXX 访问，返回 Variant，派生局部量不写 :=。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const StitchType = preload("res://scripts/ui/journal_stitch_overlay.gd")
const TapeType = preload("res://scripts/ui/journal_tape.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

var _host = null


func initialize(host) -> void:
	_host = host

func _make_bar(holder: Control, fill: StyleBoxTexture,
		background: StyleBoxTexture = null) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.add_theme_stylebox_override("background",
		background if background != null else _host._bar_style("bg"))
	bar.add_theme_stylebox_override("fill", fill)
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bar)
	return bar


func _bar_style(kind: String) -> StyleBoxTexture:
	return _host._make_bar_style(kind, StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT)


func _cell_bar_style(kind: String) -> StyleBoxTexture:
	return _host._make_bar_style(kind, StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH)


func _make_bar_style(kind: String, stretch_mode: int) -> StyleBoxTexture:
	var path := ThemeType.TEX_BAR_GREEN
	match kind:
		"bg":
			path = ThemeType.TEX_BAR_BG
		"blue":
			path = ThemeType.TEX_BAR_BLUE
		"gold":
			path = ThemeType.TEX_BAR_GOLD
		"red":
			path = ThemeType.TEX_BAR_RED
		"pink":
			path = ThemeType.TEX_BAR_PINK
	var style := StyleBoxTexture.new()
	style.texture = load(path) as Texture2D
	style.texture_margin_left = 4.0
	style.texture_margin_top = 4.0
	style.texture_margin_right = 4.0
	style.texture_margin_bottom = 4.0
	# TILE_FIT 会把母版收成整数格：最后不会留下被截断的半颗胶囊。
	style.axis_stretch_horizontal = stretch_mode
	style.axis_stretch_vertical = stretch_mode
	return style


func _make_icon(icon_name: String, icon_size: float) -> TextureRect:
	var rect := TextureRect.new()
	# 优先加载手帐体系自带图标（trait_* 或完整 res:// 路径），缺失时再退回旧图标包，避免科幻画风出戏。
	var path := ""
	if icon_name.begins_with("res://"):
		path = icon_name
	elif icon_name.begins_with("trait_"):
		path = String(_host.TRAIT_ICON_DIR) + icon_name + ".png"
	if path == "" or (not ResourceLoader.exists(path) and not FileAccess.file_exists(path)):
		path = String(_host.ICON_DIR) + icon_name + ".png"
	rect.texture = _load_texture_safe(path)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(icon_size, icon_size)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _icon_chip(icon_name: String, chip_size: float) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 4.0, 20.0))
	chip.custom_minimum_size = Vector2(chip_size, chip_size)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(_host._make_icon(icon_name, chip_size - 12.0))
	return chip


func _add_stitch(parent: Control, color: Color, inset: float, radius: float,
		dash: float, gap: float, width: float) -> void:
	var stitch := StitchType.new()
	stitch.name = "Stitch"
	stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stitch.stitch_color = color
	stitch.inset = inset
	stitch.corner_radius = radius
	stitch.dash_length = dash
	stitch.gap_length = gap
	stitch.stitch_width = width
	parent.add_child(stitch)


func _add_tape(parent: Control, position_value: Vector2, tape_size: Vector2,
		angle: float) -> void:
	var tape := TapeType.new()
	tape.name = "MintTape"
	tape.position = position_value
	tape.size = tape_size
	tape.rotation_degrees = angle
	parent.add_child(tape)


func _fmt_time(seconds: float) -> String:
	var total := maxi(0, int(ceil(seconds)))
	return "%02d:%02d" % [total / 60, total % 60]


## ── 对外接口 ────────────────────────────────────────────────────────


func _make_trait_cell(trait_id: String, stack_count: int = 1) -> Control:
	var card: Dictionary = TraitsType.card_by_id(trait_id)
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(_host.TRAIT_CELL, _host.TRAIT_CELL)
	cell.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 4.0, 20.0))
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(34.0, 34.0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(holder)
	var icon_path: String = String(_host.TRAIT_ICON_DIR) + "trait_%s.png" % trait_id
	var icon_tex: Texture2D = _load_texture_safe(icon_path)
	if icon_tex != null:
		var icon := TextureRect.new()
		icon.texture = icon_tex
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(icon)
	else:
		var initial := String(card.get("name", "?")).substr(0, 1)
		var label := ThemeType.make_label(initial, ThemeType.FONT_BODY,
			ThemeType.COLOR_CORAL)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(label)
	if stack_count > 1:
		var star_badge := Label.new()
		star_badge.name = "StackBadge"
		star_badge.text = "%d★" % stack_count
		star_badge.add_theme_font_size_override("font_size", 13)
		star_badge.add_theme_color_override("font_color", Color("#FFF9EA"))
		star_badge.add_theme_color_override("font_outline_color", Color("#183B4A"))
		star_badge.add_theme_constant_override("outline_size", 4)
		star_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		star_badge.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		star_badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		star_badge.offset_right = 2.0
		star_badge.offset_bottom = 2.0
		star_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(star_badge)
	return cell


func _load_texture_safe(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	if FileAccess.file_exists(path):
		# Web .pck 虚拟文件系统下 globalize_path 不指向宿主机文件，优先从字节流解码。
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var buf_img := Image.new()
			if buf_img.load_png_from_buffer(bytes) == OK and not buf_img.is_empty():
				return ImageTexture.create_from_image(buf_img)
		if not OS.has_feature("web"):
			var img := Image.load_from_file(ProjectSettings.globalize_path(path))
			if img != null and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null
