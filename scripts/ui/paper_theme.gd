class_name LuckyPaperTheme
extends RefCounted
## 奶油纸片风 UI 主题（docs/026）。
#
# 视觉基准是用户给的两张手机截图（docs/019 §1 实测）：
#   奶油纸面板 #F0E6CB + 深青灰描边 #293938 + 顶部亮边 + 底部暗边，
#   属性行是「图标 | 名称 | 数值」三段式，等级徽章是亮绿胶囊。
#
# 所有贴图由 tools/build_paper_ui.py 程序化生成（可被 W4 的正式美术同名覆盖）。
# 所有界面共用这一个 Theme，不要再各写各的样式。

## ── 素材 ────────────────────────────────────────────────────────────
const TEX_DIR := "res://assets/art/ui_paper/"
const ICON_DIR := "res://addons/pixel_ui_scifi/icons/"
const FONT_PATH := "res://addons/gohud/assets/fonts/noto_sans_cjk/NotoSansSC-Bold.ttf"
const WEB_FONT_PATH := "res://assets/fonts/LuckyMikaWebSans.ttf"

const TEX_PANEL := TEX_DIR + "panel_paper.png"
const TEX_PANEL_BAND := TEX_DIR + "panel_paper_band.png"
const TEX_PANEL_INK := TEX_DIR + "panel_ink.png"
const TEX_PANEL_INK_THIN := TEX_DIR + "panel_ink_thin.png"
const TEX_BUTTON_PINK := TEX_DIR + "button_pink.png"
const TEX_BUTTON_GREEN := TEX_DIR + "button_green.png"
const TEX_BUTTON_PAPER := TEX_DIR + "button_paper.png"
const TEX_BUTTON_DANGER := TEX_DIR + "button_danger.png"
const TEX_BUTTON_INK := TEX_DIR + "button_ink.png"
const TEX_BUTTON_DISABLED := TEX_DIR + "button_disabled.png"
const TEX_BADGE_GREEN := TEX_DIR + "badge_green.png"
const TEX_BADGE_PINK := TEX_DIR + "badge_pink.png"
const TEX_BADGE_INK := TEX_DIR + "badge_ink.png"
const TEX_SLOT_PAPER := TEX_DIR + "slot_paper.png"
const TEX_SLOT_INK := TEX_DIR + "slot_ink.png"
const TEX_BAR_BG := TEX_DIR + "bar_bg.png"
const TEX_BAR_GREEN := TEX_DIR + "bar_green.png"
const TEX_BAR_BLUE := TEX_DIR + "bar_blue.png"
const TEX_BAR_GOLD := TEX_DIR + "bar_gold.png"
const TEX_BAR_RED := TEX_DIR + "bar_red.png"
const TEX_BAR_PINK := TEX_DIR + "bar_pink.png"

## ── 色板 ────────────────────────────────────────────────────────────
const COLOR_PAPER := Color("#f0e6cb")
const COLOR_PAPER_LIGHT := Color("#f4e3cf")
const COLOR_PAPER_BAND := Color("#ccc1ad")
const COLOR_PAPER_SHADE := Color("#c3b8a6")
const COLOR_INK := Color("#293938")
const COLOR_INK_BG := Color("#0e1a20")
const COLOR_GREEN := Color("#75a100")
const COLOR_PINK := Color("#e05864")
const COLOR_MINT := Color("#6fc9bc")
const COLOR_GOLD := Color("#e8b23a")
const COLOR_RED := Color("#d6453c")
const COLOR_GREY := Color("#9aa0a0")

## 纸片上的文字是深青灰；深底上的文字是奶油色。
const COLOR_TEXT := Color("#293938")
const COLOR_TEXT_ON_DARK := Color("#f0e6cb")
const COLOR_MUTED := Color("#7c8a86")
const COLOR_MUTED_ON_DARK := Color("#9fb3b0")

## 语义色：蓝=玩家 / 橙红=危险 / 金=奖励 / 绿=回复 / 灰=不可用。
const COLOR_PLAYER := Color("#4fa8de")
const COLOR_DANGER := Color("#d6453c")
const COLOR_REWARD := Color("#e8b23a")
const COLOR_HEAL := Color("#6fc9bc")
const COLOR_DISABLED := Color("#9aa0a0")

## ── 字号 ────────────────────────────────────────────────────────────
const FONT_TITLE := 40
const FONT_HEAD := 26
const FONT_VALUE := 20
const FONT_BODY := 15
const FONT_TINY := 12

## 九宫格切边（像素）。贴图 48×48，圆角 12~14 + 3px 描边，切 18 最保险。
const SLICE := 18
const SLICE_SMALL := 12

## 词条 → 图标。已有专属图标的卡复用现成像素资源，其余用 tier 色方块 + 首字。
const TRAIT_ICONS := {
	"move_speed": "arrow_right",
	"dash_cooldown": "energy",
	"max_hp": "shield",
	"heal": "heart",
}


## ── 通用样式工厂 ────────────────────────────────────────────────────

## 纸片面板。tint 用来做同形状不同颜色（tier 描边、强调卡等）。
static func panel_style(tint: Color = Color.WHITE, content_margin: float = 14.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load(TEX_PANEL)
	style.texture_margin_left = SLICE
	style.texture_margin_top = SLICE
	style.texture_margin_right = SLICE
	style.texture_margin_bottom = SLICE
	style.content_margin_left = content_margin
	style.content_margin_top = content_margin
	style.content_margin_right = content_margin
	style.content_margin_bottom = content_margin
	style.modulate_color = tint
	return style


## 属性行：奶油底 + 下面一条更深的底带（截图里那行就是这样的）。
static func row_style(content_margin: float = 8.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load(TEX_PANEL_BAND)
	style.texture_margin_left = SLICE_SMALL
	style.texture_margin_top = SLICE_SMALL
	style.texture_margin_right = SLICE_SMALL
	style.texture_margin_bottom = SLICE_SMALL
	style.content_margin_left = content_margin
	style.content_margin_top = content_margin
	style.content_margin_right = content_margin
	style.content_margin_bottom = content_margin
	return style


## 深色面板：给战斗 HUD 这种压在画面上的浮层用。
static func ink_panel_style(content_margin: float = 10.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load(TEX_PANEL_INK)
	style.texture_margin_left = SLICE
	style.texture_margin_top = SLICE
	style.texture_margin_right = SLICE
	style.texture_margin_bottom = SLICE
	style.content_margin_left = content_margin
	style.content_margin_top = content_margin
	style.content_margin_right = content_margin
	style.content_margin_bottom = content_margin
	return style


## 按钮底板。kind: pink / green / paper / danger / ink / disabled
static func button_tex(kind: String) -> Texture2D:
	var path := TEX_BUTTON_PAPER
	match kind:
		"pink":
			path = TEX_BUTTON_PINK
		"green":
			path = TEX_BUTTON_GREEN
		"danger":
			path = TEX_BUTTON_DANGER
		"ink":
			path = TEX_BUTTON_INK
		"disabled":
			path = TEX_BUTTON_DISABLED
	return load(path) as Texture2D


static func button_style(kind: String, content_margin: float = 12.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = button_tex(kind)
	style.texture_margin_left = SLICE
	style.texture_margin_top = SLICE
	style.texture_margin_right = SLICE
	style.texture_margin_bottom = SLICE
	style.content_margin_left = content_margin
	style.content_margin_top = content_margin * 0.7
	style.content_margin_right = content_margin
	style.content_margin_bottom = content_margin * 0.7
	return style


## 徽章底板。kind: green / pink / ink
static func badge_style(kind: String = "green", content_margin: float = 8.0) -> StyleBoxTexture:
	var path := TEX_BADGE_GREEN
	if kind == "pink":
		path = TEX_BADGE_PINK
	elif kind == "ink":
		path = TEX_BADGE_INK
	var style := StyleBoxTexture.new()
	style.texture = load(path)
	style.texture_margin_left = SLICE_SMALL
	style.texture_margin_top = SLICE_SMALL
	style.texture_margin_right = SLICE_SMALL
	style.texture_margin_bottom = SLICE_SMALL
	style.content_margin_left = content_margin
	style.content_margin_top = content_margin * 0.6
	style.content_margin_right = content_margin
	style.content_margin_bottom = content_margin * 0.6
	return style


## 槽位（词条格、图标格）。
static func slot_style(kind: String = "paper", content_margin: float = 4.0) -> StyleBoxTexture:
	var path := TEX_SLOT_PAPER
	if kind == "ink":
		path = TEX_SLOT_INK
	var style := StyleBoxTexture.new()
	style.texture = load(path)
	style.texture_margin_left = SLICE_SMALL
	style.texture_margin_top = SLICE_SMALL
	style.texture_margin_right = SLICE_SMALL
	style.texture_margin_bottom = SLICE_SMALL
	style.content_margin_left = content_margin
	style.content_margin_top = content_margin
	style.content_margin_right = content_margin
	style.content_margin_bottom = content_margin
	return style


## 条的底槽。
static func bar_bg_style() -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load(TEX_BAR_BG)
	style.texture_margin_left = 4
	style.texture_margin_top = 4
	style.texture_margin_right = 4
	style.texture_margin_bottom = 4
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return style


## 条的填充。kind: green / blue / gold / red / pink
static func bar_fill_style(kind: String = "green", tint: Color = Color.WHITE) -> StyleBoxTexture:
	var path := TEX_BAR_GREEN
	match kind:
		"blue":
			path = TEX_BAR_BLUE
		"gold":
			path = TEX_BAR_GOLD
		"red":
			path = TEX_BAR_RED
		"pink":
			path = TEX_BAR_PINK
	var style := StyleBoxTexture.new()
	style.texture = load(path)
	style.texture_margin_left = 4
	style.texture_margin_top = 4
	style.texture_margin_right = 4
	style.texture_margin_bottom = 4
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.modulate_color = tint
	return style


## 焦点框：金色描边 + 透明底，跟在按钮下面当"选中"提示。
static func focus_ring() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = COLOR_GOLD
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	return style


## tier 描边色：tier 1 灰 / tier 2 青 / tier 3 金。
static func tier_color(tier: int) -> Color:
	match tier:
		1:
			return COLOR_GREY
		3:
			return COLOR_GOLD
		_:
			return COLOR_PLAYER


## ── 主题 ────────────────────────────────────────────────────────────

## 全局 Theme：统一字体（中文靠 Noto Sans SC）、按钮、面板、进度条。
static var _cached_theme: Theme = null


static func build_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	var theme := Theme.new()
	# Web 端优先用完整开源中文子集，避免顶层 Toast 提示落入 243KB 旧子集缺字区；桌面端维持既有度量。
	var font_path := WEB_FONT_PATH if (OS.has_feature("web") and ResourceLoader.exists(WEB_FONT_PATH)) else FONT_PATH
	if ResourceLoader.exists(font_path):
		var font := load(font_path) as FontFile
		if font != null:
			theme.default_font = font
	theme.default_font_size = FONT_BODY

	theme.set_stylebox("panel", "PanelContainer", panel_style())
	theme.set_stylebox("panel", "Panel", panel_style())

	theme.set_stylebox("normal", "Button", button_style("paper"))
	theme.set_stylebox("hover", "Button", button_style("paper", 12.0))
	theme.set_stylebox("pressed", "Button", button_style("paper", 12.0))
	theme.set_stylebox("disabled", "Button", button_style("disabled", 12.0))
	theme.set_stylebox("focus", "Button", focus_ring())
	theme.set_color("font_color", "Button", COLOR_TEXT)
	theme.set_color("font_hover_color", "Button", COLOR_TEXT)
	theme.set_color("font_pressed_color", "Button", COLOR_TEXT)
	theme.set_color("font_disabled_color", "Button", Color(0.42, 0.46, 0.45))
	theme.set_font_size("font_size", "Button", FONT_BODY + 1)

	theme.set_color("font_color", "Label", COLOR_TEXT)
	theme.set_stylebox("background", "ProgressBar", bar_bg_style())
	theme.set_stylebox("fill", "ProgressBar", bar_fill_style("green"))

	# 页签：选中是绿按钮，未选中是纸片，内容区也是纸片。
	theme.set_stylebox("panel", "TabContainer", panel_style(Color.WHITE, 14.0))
	theme.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())
	theme.set_stylebox("tab_selected", "TabContainer", button_style("green", 10.0))
	theme.set_stylebox("tab_unselected", "TabContainer", button_style("paper", 10.0))
	theme.set_stylebox("tab_hovered", "TabContainer", button_style("paper", 10.0))
	theme.set_stylebox("tab_selected_highlight", "TabContainer", StyleBoxEmpty.new())
	theme.set_color("font_selected_color", "TabContainer", COLOR_TEXT)
	theme.set_color("font_unselected_color", "TabContainer", COLOR_MUTED)
	theme.set_color("font_hovered_color", "TabContainer", COLOR_INK)
	theme.set_font_size("font_size", "TabContainer", FONT_BODY)
	_cached_theme = theme
	return theme


## ── 控件工厂 ────────────────────────────────────────────────────────

## 文字标签。默认不吃焦点、不吃鼠标（装饰用）。
static func make_label(text: String, font_size: int = FONT_BODY, color: Color = COLOR_TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.focus_mode = Control.FOCUS_NONE
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## 深底上用的文字（奶油色 + 描边，保证任何背景上都读得清）。
static func make_label_dark(text: String, font_size: int = FONT_BODY, color: Color = COLOR_TEXT_ON_DARK) -> Label:
	var label := make_label(text, font_size, color)
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.06, 0.92))
	return label


## 按钮。kind: pink / green / paper / danger / ink。
static func make_button(text: String, kind: String = "paper", font_size: int = FONT_BODY + 1) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_stylebox_override("normal", button_style(kind))
	button.add_theme_stylebox_override("hover", button_style(kind))
	button.add_theme_stylebox_override("pressed", button_style(kind))
	button.add_theme_stylebox_override("disabled", button_style("disabled"))
	button.add_theme_stylebox_override("focus", focus_ring())
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", COLOR_TEXT)
	button.add_theme_color_override("font_pressed_color", COLOR_TEXT)
	button.add_theme_color_override("font_disabled_color", Color(0.42, 0.46, 0.45))
	return button


## 像素图标（最近邻放大，保持硬边）。图标不存在时返回 null。
static func icon_texture(icon_name: String) -> Texture2D:
	if icon_name == "":
		return null
	var path := ICON_DIR + icon_name + ".png"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


static func make_icon(icon_name: String, size: float = 24.0) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = icon_texture(icon_name)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size, size)
	rect.focus_mode = Control.FOCUS_NONE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## 属性行：图标 | 名称 | 数值（截图里的基本信息单位）。
static func make_row(icon_name: String, title: String, value: String,
		icon_size: float = 22.0) -> PanelContainer:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", row_style(8.0))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	row.add_child(box)
	if icon_name != "":
		var icon := make_icon(icon_name, icon_size)
		box.add_child(icon)
	var title_label := make_label(title, FONT_BODY + 1, COLOR_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(title_label)
	var value_label := make_label(value, FONT_VALUE, COLOR_INK)
	value_label.name = "Value"
	box.add_child(value_label)
	return row


## 胶囊徽章（Lv 14 这类）。
static func make_badge(text: String, kind: String = "green", font_size: int = FONT_BODY + 1) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", badge_style(kind))
	var label := make_label(text, font_size, COLOR_TEXT_ON_DARK)
	badge.add_child(label)
	return badge


## ── 数值格式化（docs/019 §3 的数值边界）─────────────────────────────

## 千分位：12345 → "12,345"。中文英文都用同一套，避免两套数字风格。
static func fmt_number(value: int) -> String:
	var negative := value < 0
	var digits := str(absi(value))
	var out := ""
	var count := 0
	for index in range(digits.length() - 1, -1, -1):
		out = digits[index] + out
		count += 1
		if count % 3 == 0 and index > 0:
			out = "," + out
	return ("-" if negative else "") + out


## 大数缩写：9999 以内用千分位，再大用 K / M（两种语言通用，不用万/亿）。
static func fmt_compact(value: int) -> String:
	var magnitude := absi(value)
	if magnitude < 10000:
		return fmt_number(value)
	if magnitude < 1000000:
		return "%.1fK" % (float(value) / 1000.0)
	return "%.1fM" % (float(value) / 1000000.0)


## 秒 → "12:34"。
static func fmt_time(seconds: float) -> String:
	var total := int(maxf(0.0, seconds))
	return "%02d:%02d" % [total / 60, total % 60]
