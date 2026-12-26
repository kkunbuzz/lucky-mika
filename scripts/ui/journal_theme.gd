class_name LuckyJournalTheme
extends RefCounted
## C4「冒险手帐」主题：奶油纸、深海军蓝、薄荷胶带与平顺虚线缝边。
##
## 本主题只服务已完成 C4 迁移的界面。旧 `paper_theme.gd` 保留给其余界面，
## 待各屏逐个验收后再切换，避免一次性改动整条 UI 流程。

const TEX_DIR := "res://assets/art/ui_journal_v4/"

const TEX_PANEL_CREAM := TEX_DIR + "panel_cream.png"
const TEX_PANEL_CREAM_BAND := TEX_DIR + "panel_cream_band.png"
const TEX_PANEL_LABEL := TEX_DIR + "panel_label.png"
const TEX_PANEL_DARK := TEX_DIR + "panel_dark.png"
const TEX_PANEL_DARK_THIN := TEX_DIR + "panel_dark_thin.png"
const TEX_PANEL_TOOLTIP := TEX_DIR + "panel_tooltip.png"
const TEX_BUTTON_CREAM := TEX_DIR + "button_cream.png"
const TEX_BUTTON_MINT := TEX_DIR + "button_mint.png"
const TEX_BUTTON_MOSS := TEX_DIR + "button_moss.png"
const TEX_BUTTON_CORAL := TEX_DIR + "button_coral.png"
const TEX_BUTTON_INK := TEX_DIR + "button_ink.png"
const TEX_BUTTON_DISABLED := TEX_DIR + "button_disabled.png"
const TEX_BADGE_MINT := TEX_DIR + "badge_mint.png"
const TEX_BADGE_MOSS := TEX_DIR + "badge_moss.png"
const TEX_BADGE_CORAL := TEX_DIR + "badge_coral.png"
const TEX_BADGE_INK := TEX_DIR + "badge_ink.png"
const TEX_SLOT_CREAM := TEX_DIR + "slot_cream.png"
const TEX_SLOT_DARK := TEX_DIR + "slot_dark.png"
const TEX_AVATAR_FRAME := TEX_DIR + "avatar_frame.png"
const TEX_LEVEL_BADGE := TEX_DIR + "level_badge.png"
const TEX_TAB_ACTIVE := TEX_DIR + "tab_active.png"
const TEX_TAB_INACTIVE := TEX_DIR + "tab_inactive.png"
const TEX_CARD_COMMON := TEX_DIR + "card_common.png"
const TEX_CARD_RARE := TEX_DIR + "card_rare.png"
const TEX_LOGO := TEX_DIR + "logo_lucky_mika.png"
const SHOP_DIR := TEX_DIR + "shop/"
const TEX_SHOP_CARD_COMMON := SHOP_DIR + "shop_card_common.png"
const TEX_SHOP_CARD_RARE := SHOP_DIR + "shop_card_rare.png"
const TEX_BADGE_GOLD := TEX_DIR + "badge_gold.png"
const TEX_BAR_BG := TEX_DIR + "bar_bg.png"
const TEX_BAR_GREEN := TEX_DIR + "bar_green.png"
const TEX_BAR_BLUE := TEX_DIR + "bar_blue.png"
const TEX_BAR_GOLD := TEX_DIR + "bar_gold.png"
const TEX_BAR_RED := TEX_DIR + "bar_red.png"
const TEX_BAR_PINK := TEX_DIR + "bar_pink.png"
const WEB_CJK_SANS_FONT := "res://assets/fonts/LuckyMikaWebSans.ttf"
const WEB_CJK_SERIF_FONT := "res://assets/fonts/LuckyMikaWebSerif.ttf"
const BUNDLED_CJK_FALLBACK := "res://addons/gohud/assets/fonts/noto_sans_cjk/NotoSansSC-Bold.ttf"

## 系统字体族顺序覆盖 macOS / Windows / Linux；Web/WASM 端无法访问宿主系统字体，
## 因此改用项目内置的开源精简子集（Source Han Sans/Serif CN，覆盖全量文案 + GB2312 一级字库），
## 避免浏览器里中文退化成方框；桌面端仍以系统字体为主，保持既有字宽度量不变。
const COLOR_CREAM := Color("#f3e7cf")
const COLOR_CREAM_LIGHT := Color("#fff6e3")
const COLOR_CREAM_SHADE := Color("#dccaaf")
const COLOR_INK := Color("#183b4a")
const COLOR_INK_DEEP := Color("#102a35")
const COLOR_INK_BG := Color("#173846")
const COLOR_INK_BG_LIGHT := Color("#285466")
const COLOR_MINT := Color("#83c8c1")
const COLOR_MINT_LIGHT := Color("#ace1db")
const COLOR_CORAL := Color("#c94f5e")
const COLOR_CORAL_LIGHT := Color("#e98993")
const COLOR_KRAFT := Color("#c69b65")
const COLOR_MOSS := Color("#7e934d")
const COLOR_GOLD := Color("#d3a84e")
const COLOR_THREAD := Color("#b78d5f")
const COLOR_THREAD_LIGHT := Color("#f3dfc0")
const COLOR_DISABLED := Color("#a9aea9")
const COLOR_DISABLED_INK := Color("#5a625e")
const COLOR_MUTED := Color("#4b5e63")
const COLOR_MUTED_ON_DARK := Color("#bcd0d0")

const FONT_DISPLAY := 56
const FONT_HERO_NUM := 52
## 全作 UI 统一四档字号：标题 / 小标题 / 正文 / 注释。
const FONT_TITLE := 48
const FONT_HEAD := 28
const FONT_BODY := 21
const FONT_CAPTION := 17
## 向后兼容别名（新代码统一使用上方四档常量）。
const FONT_VALUE := FONT_HEAD
const FONT_TINY := FONT_CAPTION
const FONT_STORY_MIKA := 21
const FONT_STORY_SYSTEM := 19
const FONT_STORY_POEM := 19

const COLOR_SYSTEM_PAPER := Color("#e2ecee")
const COLOR_SYSTEM_BORDER := Color("#8fb5ba")
const COLOR_SYSTEM_INK := Color("#3f646b")
const COLOR_SYSTEM_MUTED := Color("#6f9297")

const PANEL_TEXTURE_MARGIN := 34.0
const BUTTON_TEXTURE_MARGIN := 30.0


static func uses_bundled_web_font() -> bool:
	return OS.has_feature("web")


static func _load_font_file(path: String) -> FontFile:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as FontFile


static func _make_bundled_font(primary_path: String, fallback_paths: Array[String] = []) -> Font:
	# Web/WASM 端直接用 FontVariation 包裹打包进 .pck 的完整开源 CJK 子集，
	# 既跳过无效的 SystemFont 枚举，也避免修改全局共享 FontFile 的 fallbacks 属性。
	var ordered: Array[String] = [primary_path]
	for extra in fallback_paths:
		if not ordered.has(extra):
			ordered.append(extra)
	var loaded: Array[FontFile] = []
	for path in ordered:
		var font_file := _load_font_file(path)
		if font_file != null and not loaded.has(font_file):
			loaded.append(font_file)
	if loaded.is_empty():
		return null
	var variation := FontVariation.new()
	variation.base_font = loaded[0]
	if loaded.size() > 1:
		var extra_fallbacks: Array[Font] = []
		for idx in range(1, loaded.size()):
			extra_fallbacks.append(loaded[idx])
		variation.fallbacks = extra_fallbacks
	return variation


static func _append_bundled_fallbacks(fallbacks: Array[Font], paths: Array[String]) -> void:
	for path in paths:
		var font_file := _load_font_file(path)
		if font_file != null and not fallbacks.has(font_file):
			fallbacks.append(font_file)


static func make_system_font() -> Font:
	if uses_bundled_web_font():
		var web_font := _make_bundled_font(WEB_CJK_SANS_FONT, [BUNDLED_CJK_FALLBACK])
		if web_font != null:
			return web_font
	var font := SystemFont.new()
	match OS.get_name():
		"macOS":
			font.font_names = PackedStringArray([
				"Hiragino Sans GB",
				"Arial Unicode MS",
			])
		"Windows":
			font.font_names = PackedStringArray([
				"Microsoft YaHei UI",
				"Microsoft YaHei",
				"Arial Unicode MS",
			])
		_:
			font.font_names = PackedStringArray([
				"Noto Sans CJK SC",
				"Source Han Sans SC",
				"WenQuanYi Micro Hei",
				"Arial Unicode MS",
			])
	font.font_weight = 600
	font.allow_system_fallback = true
	# 桌面端系统字体仍是主字体以维持既有布局度量；缺字时优先回退到完整内置开源 CJK 子集。
	var fallbacks: Array[Font] = []
	_append_bundled_fallbacks(fallbacks, [WEB_CJK_SANS_FONT, BUNDLED_CJK_FALLBACK])
	if not fallbacks.is_empty():
		font.fallbacks = fallbacks
	return font


static func make_story_hand_font() -> Font:
	if uses_bundled_web_font():
		var web_hand := _make_bundled_font(WEB_CJK_SERIF_FONT, [WEB_CJK_SANS_FONT, BUNDLED_CJK_FALLBACK])
		if web_hand != null:
			return web_hand
	var font := SystemFont.new()
	match OS.get_name():
		"macOS":
			font.font_names = PackedStringArray([
				"Kaiti SC",
				"STKaiti",
				"Hiragino Sans GB",
			])
		"Windows":
			font.font_names = PackedStringArray([
				"KaiTi",
				"STKaiti",
				"Microsoft YaHei UI",
			])
		_:
			font.font_names = PackedStringArray([
				"AR PL UKai CN",
				"Noto Serif CJK SC",
				"Noto Sans CJK SC",
			])
	font.font_weight = 500
	font.allow_system_fallback = true
	# 剧情手写页优先保留桌面楷体/衬线观感，缺字时按系统无衬线 → 内置衬线 → 内置无衬线顺序兜底。
	var fallbacks: Array[Font] = [make_system_font()]
	_append_bundled_fallbacks(fallbacks, [WEB_CJK_SERIF_FONT, WEB_CJK_SANS_FONT, BUNDLED_CJK_FALLBACK])
	font.fallbacks = fallbacks
	return font


static func make_story_system_font() -> Font:
	if uses_bundled_web_font():
		var web_sys := _make_bundled_font(WEB_CJK_SANS_FONT, [BUNDLED_CJK_FALLBACK])
		if web_sys != null:
			return web_sys
	var font := SystemFont.new()
	match OS.get_name():
		"macOS":
			font.font_names = PackedStringArray([
				"Menlo",
				"SF Mono",
				"PingFang SC",
			])
		"Windows":
			font.font_names = PackedStringArray([
				"Consolas",
				"Cascadia Mono",
				"Microsoft YaHei UI",
			])
		_:
			font.font_names = PackedStringArray([
				"Noto Sans Mono CJK SC",
				"Noto Sans CJK SC",
			])
	font.font_weight = 500
	font.allow_system_fallback = true
	# Menlo / Consolas 不含 CJK；中文页头显式回退到完整系统字体与内置开源 CJK 子集。
	var fallbacks: Array[Font] = [make_system_font()]
	_append_bundled_fallbacks(fallbacks, [WEB_CJK_SANS_FONT, BUNDLED_CJK_FALLBACK])
	font.fallbacks = fallbacks
	return font


static var _cached_theme: Theme = null


static func build_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	var theme := Theme.new()
	theme.default_font = make_system_font()
	theme.default_font_size = FONT_BODY

	theme.set_stylebox("panel", "PanelContainer", panel_style(TEX_PANEL_CREAM, 24.0))
	theme.set_stylebox("panel", "Panel", panel_style(TEX_PANEL_CREAM, 24.0))
	theme.set_stylebox("normal", "Button", button_style("cream"))
	theme.set_stylebox("hover", "Button", button_style("cream", 12.0, Color("#fffaf0")))
	theme.set_stylebox("pressed", "Button", button_style("cream", 12.0, Color("#eadcc6")))
	theme.set_stylebox("disabled", "Button", button_style("disabled"))
	theme.set_stylebox("focus", "Button", focus_ring())
	theme.set_color("font_color", "Button", COLOR_INK)
	theme.set_color("font_hover_color", "Button", COLOR_INK_DEEP)
	theme.set_color("font_pressed_color", "Button", COLOR_INK_DEEP)
	theme.set_color("font_focus_color", "Button", COLOR_INK_DEEP)
	theme.set_color("font_disabled_color", "Button", COLOR_DISABLED_INK)
	theme.set_font_size("font_size", "Button", FONT_BODY)
	theme.set_color("font_color", "Label", COLOR_INK)
	theme.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))

	# 原生日历控件也留在同一套奶油纸语言里；设置页不再露出引擎默认皮肤。
	theme.set_stylebox("normal", "OptionButton", button_style("cream", 10.0))
	theme.set_stylebox("hover", "OptionButton", button_style("cream", 10.0, Color("#fffdf6")))
	theme.set_stylebox("pressed", "OptionButton", button_style("cream", 10.0, Color("#eadcc6")))
	theme.set_stylebox("disabled", "OptionButton", button_style("disabled"))
	theme.set_stylebox("focus", "OptionButton", focus_ring())
	theme.set_color("font_color", "OptionButton", COLOR_INK)
	theme.set_color("font_hover_color", "OptionButton", COLOR_INK_DEEP)
	theme.set_color("font_pressed_color", "OptionButton", COLOR_INK_DEEP)
	theme.set_color("font_focus_color", "OptionButton", COLOR_INK_DEEP)
	theme.set_font_size("font_size", "OptionButton", FONT_CAPTION)
	theme.set_constant("arrow_margin", "OptionButton", 10)

	theme.set_stylebox("panel", "PopupMenu", panel_style(TEX_PANEL_CREAM, 10.0, 24.0))
	theme.set_stylebox("hover", "PopupMenu", flat_panel_style(COLOR_MINT_LIGHT, COLOR_MINT, 2, 8))
	theme.set_color("font_color", "PopupMenu", COLOR_INK)
	theme.set_color("font_hover_color", "PopupMenu", COLOR_INK_DEEP)
	theme.set_font_size("font_size", "PopupMenu", FONT_CAPTION)

	theme.set_stylebox("slider", "HSlider", flat_panel_style(COLOR_INK_BG_LIGHT, COLOR_INK, 2, 4))
	theme.set_stylebox("grabber_area", "HSlider", flat_panel_style(COLOR_MINT, COLOR_INK, 2, 4))
	theme.set_stylebox("grabber_area_highlight", "HSlider",
		flat_panel_style(COLOR_MINT_LIGHT, COLOR_INK, 2, 4))
	theme.set_constant("center_grabber", "HSlider", 0)

	theme.set_stylebox("panel", "TabContainer", flat_panel_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))
	theme.set_stylebox("tab_selected", "TabContainer", tab_style(true))
	theme.set_stylebox("tab_unselected", "TabContainer", tab_style(false))
	theme.set_stylebox("tab_hovered", "TabContainer", tab_style(false, Color("#fffaf0")))
	theme.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	theme.set_color("font_selected_color", "TabContainer", COLOR_INK)
	theme.set_color("font_unselected_color", "TabContainer", COLOR_MUTED)
	theme.set_font_size("font_size", "TabContainer", FONT_CAPTION)
	_cached_theme = theme
	return theme


static func panel_style(texture_path: String, content_margin: float = 24.0,
		texture_margin: float = PANEL_TEXTURE_MARGIN, tint: Color = Color.WHITE) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load(texture_path) as Texture2D
	style.texture_margin_left = texture_margin
	style.texture_margin_top = texture_margin
	style.texture_margin_right = texture_margin
	style.texture_margin_bottom = texture_margin
	# 九宫格中心横向平铺而不是拉伸，避免纸纤维被拉成长条。
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.set_content_margin_all(content_margin)
	style.modulate_color = tint
	return style


static func button_texture(kind: String) -> Texture2D:
	var path := TEX_BUTTON_CREAM
	match kind:
		"mint":
			path = TEX_BUTTON_MINT
		"moss":
			path = TEX_BUTTON_MOSS
		"coral":
			path = TEX_BUTTON_CORAL
		"ink":
			path = TEX_BUTTON_INK
		"disabled":
			path = TEX_BUTTON_DISABLED
	return load(path) as Texture2D


static func button_style(kind: String = "cream", content_margin: float = 14.0,
		tint: Color = Color.WHITE) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = button_texture(kind)
	style.texture_margin_left = BUTTON_TEXTURE_MARGIN
	style.texture_margin_top = BUTTON_TEXTURE_MARGIN
	style.texture_margin_right = BUTTON_TEXTURE_MARGIN
	style.texture_margin_bottom = BUTTON_TEXTURE_MARGIN
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.content_margin_left = content_margin
	style.content_margin_top = content_margin * 0.62
	style.content_margin_right = content_margin
	style.content_margin_bottom = content_margin * 0.62
	style.modulate_color = tint
	return style


static func card_style(rare: bool = false) -> StyleBoxTexture:
	var style := panel_style(
		TEX_SHOP_CARD_RARE if rare else TEX_SHOP_CARD_COMMON,
		28.0,
		58.0
	)
	return style


static func badge_texture(kind: String) -> Texture2D:
	var path := TEX_BADGE_MINT
	match kind:
		"moss":
			path = TEX_BADGE_MOSS
		"coral":
			path = TEX_BADGE_CORAL
		"ink":
			path = TEX_BADGE_INK
		"gold":
			path = TEX_BADGE_GOLD
		"disabled":
			path = TEX_BUTTON_DISABLED
	return load(path) as Texture2D


static func badge_style(kind: String = "mint", content_margin: float = 14.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = badge_texture(kind)
	style.texture_margin_left = 18.0
	style.texture_margin_top = 18.0
	style.texture_margin_right = 18.0
	style.texture_margin_bottom = 18.0
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.content_margin_left = content_margin
	style.content_margin_top = 4.0
	style.content_margin_right = content_margin
	style.content_margin_bottom = 4.0
	return style


static func flat_panel_style(fill: Color, border: Color = COLOR_INK,
		border_width: int = 4, radius: int = 18) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style


static func focus_ring() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = COLOR_GOLD
	style.set_border_width_all(3)
	style.set_corner_radius_all(22)
	style.expand_margin_left = 4.0
	style.expand_margin_top = 4.0
	style.expand_margin_right = 4.0
	style.expand_margin_bottom = 4.0
	return style


static func make_label(text_value: String, font_size: int = FONT_BODY,
		color: Color = COLOR_INK) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.focus_mode = Control.FOCUS_NONE
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## 「幸运米卡」双行 logo（animatic v06 版式：LUCKY 在上，缩进的 MIKA 在下，
## A 对齐 Y）。1024×625 透明底 PNG，属平滑矢量渲染而非像素画，
## 因此节点必须显式用 Linear 过滤，否则在 Nearest 下会出锯齿。
static func make_logo(width: float = 360.0) -> TextureRect:
	var logo := TextureRect.new()
	logo.texture = load(TEX_LOGO)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	logo.custom_minimum_size = Vector2(width, 0.0)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return logo


static func make_button(text_value: String, kind: String = "cream",
		font_size: int = FONT_BODY) -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_stylebox_override("normal", button_style(kind))
	button.add_theme_stylebox_override("hover", button_style(kind, 14.0, Color("#fffdf6")))
	button.add_theme_stylebox_override("pressed", button_style(kind, 14.0, Color("#eadcc6")))
	button.add_theme_stylebox_override("disabled", button_style("disabled"))
	button.add_theme_stylebox_override("focus", focus_ring())
	var text_color := COLOR_CREAM_LIGHT if kind == "coral" or kind == "ink" else COLOR_INK
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", text_color)
	button.add_theme_color_override("font_pressed_color", text_color)
	button.add_theme_color_override("font_focus_color", text_color)
	button.add_theme_color_override("font_disabled_color", COLOR_DISABLED_INK)
	return button


static func make_badge(text_value: String, kind: String = "mint",
		font_size: int = FONT_BODY) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", badge_style(kind, 14.0))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.set_meta("is_journal_badge", true)
	var label := make_label(text_value, font_size,
		COLOR_CREAM_LIGHT if kind == "coral" or kind == "ink" else COLOR_INK)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(label)
	return badge


static func tab_style(active: bool, tint: Color = Color.WHITE) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load(TEX_TAB_ACTIVE if active else TEX_TAB_INACTIVE) as Texture2D
	style.texture_margin_left = 20.0
	style.texture_margin_top = 16.0
	style.texture_margin_right = 20.0
	style.texture_margin_bottom = 16.0
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.content_margin_left = 18.0
	style.content_margin_top = 8.0
	style.content_margin_right = 18.0
	style.content_margin_bottom = 8.0
	style.modulate_color = tint
	return style


## 统一的全屏遮罩。所有次级界面共用同一浓度，避免层层弹出时变黑。
static func make_dim(dim_alpha: float = 0.76) -> ColorRect:
	var dimmer := ColorRect.new()
	dimmer.name = "JournalDimmer"
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.016, 0.043, 0.055, dim_alpha)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	return dimmer


## 中央手帐纸。返回 shell / panel / content；
## content 是一个已经带内边距的 VBoxContainer，页面只往里填运行文字和控件。
static func make_sheet(sheet_size: Vector2, content_margin: float = 30.0,
		with_tapes: bool = true) -> Dictionary:
	var shell := Control.new()
	shell.name = "JournalSheet"
	shell.anchor_left = 0.5
	shell.anchor_top = 0.5
	shell.anchor_right = 0.5
	shell.anchor_bottom = 0.5
	shell.offset_left = -sheet_size.x * 0.5
	shell.offset_top = -sheet_size.y * 0.5
	shell.offset_right = sheet_size.x * 0.5
	shell.offset_bottom = sheet_size.y * 0.5
	shell.size = sheet_size

	var panel := PanelContainer.new()
	panel.name = "Paper"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", panel_style(TEX_PANEL_CREAM, content_margin))
	shell.add_child(panel)

	var stitch := JournalStitchOverlay.new()
	stitch.name = "Stitch"
	stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stitch.stitch_color = COLOR_THREAD
	stitch.inset = 15.0
	stitch.corner_radius = 28.0
	stitch.dash_length = 13.0
	stitch.gap_length = 8.0
	stitch.stitch_width = 2.4
	shell.add_child(stitch)

	if with_tapes:
		var left_tape := JournalTape.new()
		left_tape.name = "MintTapeLeft"
		left_tape.position = Vector2(-18.0, -18.0)
		left_tape.size = Vector2(168.0, 44.0)
		left_tape.rotation_degrees = -13.0
		shell.add_child(left_tape)
		var right_tape := JournalTape.new()
		right_tape.name = "MintTapeRight"
		right_tape.position = Vector2(sheet_size.x - 152.0, -13.0)
		right_tape.size = Vector2(154.0, 40.0)
		right_tape.rotation_degrees = 9.0
		shell.add_child(right_tape)

	var margin := MarginContainer.new()
	margin.name = "ContentMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(content_margin))
	margin.add_theme_constant_override("margin_top", int(content_margin * 0.72))
	margin.add_theme_constant_override("margin_right", int(content_margin))
	margin.add_theme_constant_override("margin_bottom", int(content_margin * 0.72))
	panel.add_child(margin)

	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	return {"shell": shell, "panel": panel, "content": content}


## 手帐页眉：小字标签 + 主标题 + 说明 + 右侧贴纸徽章。
static func make_page_header(kicker: String, title: String, subtitle: String = "",
		badge_text: String = "", badge_kind: String = "coral") -> HBoxContainer:
	var header := HBoxContainer.new()
	header.name = "PageHeader"
	header.add_theme_constant_override("separation", 20)
	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", 1)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	var kicker_label := make_label(kicker, FONT_CAPTION, COLOR_MUTED)
	title_column.add_child(kicker_label)
	var title_label := make_label(title, FONT_TITLE, COLOR_INK)
	title_column.add_child(title_label)
	if subtitle != "":
		title_column.add_child(make_label(subtitle, FONT_CAPTION, COLOR_MUTED))
	if badge_text != "":
		var badge := make_badge(badge_text, badge_kind, FONT_CAPTION)
		badge.size_flags_vertical = Control.SIZE_SHRINK_END
		header.add_child(badge)
	return header


## 奶油色资料条：左侧小徽章，中间名称，右侧大号数值。
static func make_stat_strip(label_text: String, value_text: String,
		badge_text: String = "NOTE", badge_kind: String = "mint",
		accent: Color = COLOR_INK) -> PanelContainer:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", panel_style(TEX_SLOT_CREAM, 10.0, 24.0))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	row.add_child(box)
	if badge_text != "":
		var badge := make_badge(badge_text, badge_kind, FONT_CAPTION)
		badge.custom_minimum_size = Vector2(78.0, 0.0)
		box.add_child(badge)
	var label := make_label(label_text, FONT_BODY, COLOR_INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(label)
	var value := make_label(value_text, FONT_BODY, accent)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.custom_minimum_size = Vector2(118.0, 0.0)
	box.add_child(value)
	row.set_meta("value_label", value)
	return row


## 深色手帐备注页：用于暂停提示、构筑摘要与结果旁注。
static func make_note_card(title: String, body: String = "",
		badge_text: String = "FIELD NOTE") -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", panel_style(TEX_PANEL_DARK, 14.0, 28.0))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	card.add_child(column)
	var badge := make_badge(badge_text, "gold", FONT_CAPTION)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(badge)
	var title_label := make_label(title, FONT_HEAD, COLOR_CREAM_LIGHT)
	column.add_child(title_label)
	if body != "":
		var body_label := make_label(body, FONT_CAPTION, COLOR_MUTED_ON_DARK)
		body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(body_label)
		card.set_meta("body_label", body_label)
	return card


static func stitch_color_for(kind: String) -> Color:
	return COLOR_THREAD_LIGHT if kind == "coral" or kind == "ink" else COLOR_THREAD
