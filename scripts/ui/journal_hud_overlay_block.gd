class_name JournalHudOverlayBlock
extends RefCounted
## 浮层：横幅、受击框、低血量纸边、操作提示及其逐帧动画。
# 节点仍挂在 host（LuckyJournalBattleHud）下，层级与绘制顺序不变；
# host 不做强类型：常量/属性/方法一律经 _host.XXX 访问，返回 Variant，派生局部量不写 :=。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

## H3：6 类关卡地面机关右上角轻提示小图标（直接复用现有像素贴图，零新增 PNG）。
const HAZARD_ICON_SIZE := 28.0
const HAZARD_ICON_PATHS := {
	"puddle": "res://assets/art/props/stage_puddle_idle.png",
	"crystal": "res://assets/art/props/stage_crystal_idle.png",
	"spore_pad": "res://assets/art/props/stage_spore_pad_idle.png",
	"spring_pad": "res://assets/art/props/stage_spring_pad_idle.png",
	"steam_grate": "res://assets/art/props/stage_steam_grate_idle.png",
	"sand_vortex": "res://assets/art/props/stage_sand_vortex_idle.png",
}

static var _hazard_icon_cache: Dictionary = {}

var _host = null
var _banner_tween: Tween = null
var _pickup_toast_tween: Tween = null
var _pickup_toast_icon: TextureRect = null


func initialize(host) -> void:
	_host = host

func _build_banner() -> void:
	_host._banner_wrapper = Control.new()
	_host._banner_wrapper.name = "BannerBlock"
	_host._banner_wrapper.anchor_left = 0.5
	_host._banner_wrapper.anchor_top = 0.0
	_host._banner_wrapper.anchor_right = 0.5
	_host._banner_wrapper.anchor_bottom = 0.0
	_host._banner_wrapper.offset_left = -290.0
	_host._banner_wrapper.offset_right = 290.0
	_host._banner_wrapper.offset_top = 194.0
	_host._banner_wrapper.offset_bottom = 290.0
	_host._banner_wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._banner_wrapper.visible = false
	_host.add_child(_host._banner_wrapper)

	_host._banner_root = PanelContainer.new()
	_host._banner_root.name = "BannerPaper"
	_host._banner_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._banner_root.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 18.0))
	_host._banner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._banner_wrapper.add_child(_host._banner_root)
	_host._add_stitch(_host._banner_wrapper, ThemeType.COLOR_THREAD,
		11.0, 22.0, 12.0, 8.0, 2.4)
	_host._add_tape(_host._banner_wrapper, Vector2(24.0, -15.0), Vector2(96.0, 26.0), -10.0)
	_host._add_tape(_host._banner_wrapper, Vector2(470.0, -14.0), Vector2(96.0, 26.0), 8.0)
	_host._banner = ThemeType.make_label("", ThemeType.FONT_HEAD,
		ThemeType.COLOR_CORAL)
	_host._banner.name = "BannerLabel"
	_host._banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_host._banner.clip_text = true
	_host._banner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_host._banner_root.add_child(_host._banner)


## 轻量捡取与关卡机关提示槽：置于右上角（BossBlock 右侧 75% 之外），在 1920/1536/1280 宽下均不重叠也不裁字。
func _build_pickup_toast() -> void:
	_host._pickup_toast_wrapper = Control.new()
	_host._pickup_toast_wrapper.name = "PickupToastBlock"
	_host._pickup_toast_wrapper.anchor_left = 0.755
	_host._pickup_toast_wrapper.anchor_top = 0.0
	_host._pickup_toast_wrapper.anchor_right = 1.0
	_host._pickup_toast_wrapper.anchor_bottom = 0.0
	_host._pickup_toast_wrapper.offset_left = 0.0
	_host._pickup_toast_wrapper.offset_right = -16.0
	_host._pickup_toast_wrapper.offset_top = 20.0
	_host._pickup_toast_wrapper.offset_bottom = 68.0
	_host._pickup_toast_wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._pickup_toast_wrapper.visible = false
	_host.add_child(_host._pickup_toast_wrapper)

	_host._pickup_toast_root = PanelContainer.new()
	_host._pickup_toast_root.name = "PickupToastPaper"
	_host._pickup_toast_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._pickup_toast_root.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 8.0, 12.0))
	_host._pickup_toast_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._pickup_toast_wrapper.add_child(_host._pickup_toast_root)

	var row := HBoxContainer.new()
	row.name = "PickupToastRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._pickup_toast_root.add_child(row)

	_pickup_toast_icon = TextureRect.new()
	_pickup_toast_icon.name = "HazardIcon"
	_pickup_toast_icon.custom_minimum_size = Vector2(HAZARD_ICON_SIZE, HAZARD_ICON_SIZE)
	_pickup_toast_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pickup_toast_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pickup_toast_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pickup_toast_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pickup_toast_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup_toast_icon.visible = false
	row.add_child(_pickup_toast_icon)

	_host._pickup_toast_label = ThemeType.make_label("", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_GOLD)
	_host._pickup_toast_label.name = "PickupToastLabel"
	_host._pickup_toast_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host._pickup_toast_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_host._pickup_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._pickup_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_host._pickup_toast_label.clip_text = true
	_host._pickup_toast_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_host._pickup_toast_label)


func _build_low_hp_edge() -> void:
	_host._low_hp_edge = Panel.new()
	_host._low_hp_edge.name = "LowHpPaperEdge"
	_host._low_hp_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._low_hp_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	style.border_color = Color(0.70, 0.22, 0.24, 0.52)
	style.set_border_width_all(6)
	style.set_corner_radius_all(18)
	_host._low_hp_edge.add_theme_stylebox_override("panel", style)
	_host._add_stitch(_host._low_hp_edge, Color(0.88, 0.40, 0.36, 0.30),
		10.0, 22.0, 14.0, 10.0, 1.6)
	_host._low_hp_edge.visible = false
	_host.add_child(_host._low_hp_edge)


func _build_hurt_frame() -> void:
	_host._hurt_frame = Panel.new()
	_host._hurt_frame.name = "HurtFrame"
	_host._hurt_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._hurt_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	style.border_color = ThemeType.COLOR_CORAL
	style.set_border_width_all(12)
	_host._hurt_frame.add_theme_stylebox_override("panel", style)
	_host._hurt_frame.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_host.add_child(_host._hurt_frame)


func _build_hint() -> void:
	var wrapper := Control.new()
	wrapper.name = "HintBlock"
	wrapper.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	wrapper.anchor_top = _host.SAFE_BOTTOM_RATIO
	wrapper.anchor_bottom = _host.SAFE_BOTTOM_RATIO
	wrapper.offset_left = _host.MARGIN
	wrapper.offset_top = -46.0
	wrapper.offset_right = _host.MARGIN + 580.0
	wrapper.offset_bottom = 0.0
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._hint_wrapper = wrapper
	_host.add_child(wrapper)
	var panel := PanelContainer.new()
	panel.name = "HintPaper"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_LABEL, 10.0, 24.0))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper.add_child(panel)
	_host._add_stitch(wrapper, ThemeType.COLOR_THREAD, 8.0, 16.0, 8.0, 5.0, 1.8)
	var hint := ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_INK)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_host._hint_label = hint
	panel.add_child(hint)
	refresh_key_hints()


func refresh_key_hints() -> void:
	if _host == null or _host._hint_label == null:
		return
	var atk_key := SettingsType.key_name(SettingsType.key_code("attack"))
	var stance_key := SettingsType.key_name(SettingsType.key_code("stance"))
	var jmp_key := SettingsType.key_name(SettingsType.key_code("jump"))
	var follow_key := SettingsType.key_name(SettingsType.key_code("follow"))
	_host._hint_label.text = "%s/左键 攻击 · %s 切姿 · %s 跳 · %s 追猎 · Tab 构筑" % [
		atk_key, stance_key, jmp_key, follow_key
	]


func show_banner(text: String, color: Color) -> void:
	if _host._banner_wrapper == null or _host._banner == null:
		return
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
		_banner_tween = null
	_host._banner.text = text
	_host._banner.add_theme_color_override("font_color", _readable_banner_color(color))
	_host._banner_wrapper.visible = true
	_host._banner_wrapper.modulate = Color(1.0, 1.0, 1.0, 1.0)
	var tween: Tween = _host.create_tween()
	_banner_tween = tween
	tween.tween_interval(1.1)
	tween.tween_property(_host._banner_wrapper, "modulate:a", 0.0, 0.5)
	tween.tween_callback(func() -> void:
		_banner_tween = null
		if is_instance_valid(_host._banner_wrapper):
			_host._banner_wrapper.visible = false
	)


## 奶油底横幅（TEX_PANEL_CREAM）上的亮黄/亮青文字对比度过低，统一映射为同色系高对比深色墨水。
func _readable_banner_color(color: Color) -> Color:
	var lum := color.r * 0.299 + color.g * 0.587 + color.b * 0.114
	if lum <= 0.50:
		return color
	if color.r > 0.72 and color.g > 0.62 and color.b < 0.45:
		return Color("#9a6206")
	if color.g > 0.70 and color.b > 0.62 and color.r < 0.58:
		return Color("#146b65")
	if color.g > 0.60 and color.r < 0.58:
		return ThemeType.COLOR_MOSS
	return color.darkened(0.42)


func hide_banner() -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
		_banner_tween = null
	if _host._banner_wrapper != null:
		_host._banner_wrapper.visible = false


static func hazard_icon_path(kind: String) -> String:
	return String(HAZARD_ICON_PATHS.get(kind, ""))


static func hazard_icon_texture(kind: String) -> Texture2D:
	var path := hazard_icon_path(kind)
	if path == "":
		return null
	if _hazard_icon_cache.has(kind):
		return _hazard_icon_cache[kind] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_hazard_icon_cache[kind] = tex
	return tex


static func resolve_hazard_kind(text: String) -> String:
	if text.contains("积水") or text.contains("水洼"):
		return "puddle"
	if text.contains("晶簇") or text.contains("棱镜"):
		return "crystal"
	if text.contains("孢子"):
		return "spore_pad"
	if text.contains("弹簧") or text.contains("发条"):
		return "spring_pad"
	if text.contains("蒸汽") or text.contains("格栅"):
		return "steam_grate"
	if text.contains("风沙") or text.contains("回旋阵"):
		return "sand_vortex"
	return ""


func show_pickup_toast(text: String, color: Color = Color("#f3c220"), icon_kind: String = "") -> void:
	if _host._pickup_toast_wrapper == null or _host._pickup_toast_label == null:
		return
	if _pickup_toast_tween != null and _pickup_toast_tween.is_valid():
		_pickup_toast_tween.kill()
		_pickup_toast_tween = null
	_host._pickup_toast_label.text = text
	_host._pickup_toast_label.add_theme_color_override("font_color", color)
	if _pickup_toast_icon != null:
		var resolved_kind: String = icon_kind if icon_kind != "" else resolve_hazard_kind(text)
		var icon_tex: Texture2D = hazard_icon_texture(resolved_kind) if resolved_kind != "" else null
		_pickup_toast_icon.texture = icon_tex
		_pickup_toast_icon.visible = icon_tex != null
	_host._pickup_toast_wrapper.visible = true
	_host._pickup_toast_wrapper.modulate = Color(1.0, 1.0, 1.0, 1.0)
	var tween: Tween = _host.create_tween()
	_pickup_toast_tween = tween
	tween.tween_interval(0.95)
	tween.tween_property(_host._pickup_toast_wrapper, "modulate:a", 0.0, 0.35)
	tween.tween_callback(func() -> void:
		_pickup_toast_tween = null
		if is_instance_valid(_host._pickup_toast_wrapper):
			_host._pickup_toast_wrapper.visible = false
	)


func clear_pickup_toast() -> void:
	if _pickup_toast_tween != null and _pickup_toast_tween.is_valid():
		_pickup_toast_tween.kill()
		_pickup_toast_tween = null
	if _host._pickup_toast_wrapper != null:
		_host._pickup_toast_wrapper.visible = false
		_host._pickup_toast_wrapper.modulate = Color(1.0, 1.0, 1.0, 1.0)


func flash_hurt() -> void:
	if _host._hurt_frame != null:
		_host._hurt_frame.modulate = Color(1.0, 1.0, 1.0, 0.85)


func _update_low_hp_edge(delta: float) -> void:
	if _host._low_hp_edge == null or not _host._low_hp_edge.visible:
		return
	_host._low_hp_pulse += delta
	_host._low_hp_edge.modulate.a = 0.72 + 0.08 * sin(_host._low_hp_pulse * 4.2)


func _update_hurt_frame(delta: float) -> void:
	if _host._hurt_frame == null:
		return
	var alpha: float = float(_host._hurt_frame.modulate.a)
	if alpha <= 0.0:
		return
	_host._hurt_frame.modulate = Color(1.0, 1.0, 1.0,
		maxf(0.0, alpha - delta * 2.4))
