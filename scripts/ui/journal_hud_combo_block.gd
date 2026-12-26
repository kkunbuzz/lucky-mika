class_name JournalHudComboBlock
extends RefCounted
## 连击块与幸运印章贴纸：连击计数/窗口条、里程碑盖章、印章短促提示。
# 节点仍挂在 host（LuckyJournalBattleHud）下，层级与绘制顺序不变；
# host 不做强类型：常量/属性/方法一律经 _host.XXX 访问，返回 Variant，派生局部量不写 :=。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")

const COLOR_TIER_DEFAULT := ThemeType.COLOR_GOLD
const COLOR_TIER_10 := ThemeType.COLOR_MINT
const COLOR_TIER_20 := ThemeType.COLOR_GOLD
const COLOR_TIER_30 := Color("#FB4F83")
const BOUNCE_SCALE_NORMAL := 1.12
const BOUNCE_SCALE_TIER_UP := 1.18
const BOUNCE_ROTATION_DEG := 2.0

var _host = null
var _bounce_dir := 1.0
var _bounce_count := 0
var _last_bounce_peak_scale := 1.0
var _combo_tier_cache := -1


func initialize(host) -> void:
	_host = host

func _build_combo_block() -> void:
	_host._combo_root = Control.new()
	_host._combo_root.name = "ComboBlock"
	_host._combo_root.anchor_left = 1.0
	_host._combo_root.anchor_top = 0.5
	_host._combo_root.anchor_right = 1.0
	_host._combo_root.anchor_bottom = 0.5
	_host._combo_root.offset_left = -296.0
	_host._combo_root.offset_right = -_host.MARGIN
	_host._combo_root.offset_top = -132.0
	_host._combo_root.offset_bottom = -24.0
	_host._combo_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._combo_root.visible = false
	_host.add_child(_host._combo_root)

	_host._combo_panel = PanelContainer.new()
	_host._combo_panel.name = "ComboPaper"
	_host._combo_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._combo_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 14.0, 24.0))
	_host._combo_root.add_child(_host._combo_panel)
	_host._add_stitch(_host._combo_root, ThemeType.COLOR_THREAD,
		10.0, 20.0, 10.0, 6.0, 2.0)
	_host._add_tape(_host._combo_root, Vector2(88.0, -12.0), Vector2(84.0, 24.0), 7.0)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	_host._combo_panel.add_child(column)
	_host._combo_label = ThemeType.make_label("", ThemeType.FONT_HERO_NUM,
		ThemeType.COLOR_GOLD)
	_host._combo_label.name = "ComboLabel"
	_host._combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._combo_label.add_theme_constant_override("outline_size", 4)
	_host._combo_label.add_theme_color_override("font_outline_color",
		ThemeType.COLOR_INK_DEEP)
	_host._combo_label.pivot_offset = Vector2(120.0, 28.0)
	column.add_child(_host._combo_label)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0.0, 10.0)
	column.add_child(holder)
	_host._combo_bar = _host._make_bar(holder, _host._bar_style("gold"))

	# 10/20/30 连击里程碑：只在 HUD 上盖一枚约 0.16s 的贴纸章，不生成世界特效。
	_host._combo_stamp = PanelContainer.new()
	_host._combo_stamp.name = "ComboMilestone"
	_host._combo_stamp.position = Vector2(158.0, -34.0)
	_host._combo_stamp.size = Vector2(118.0, 44.0)
	_host._combo_stamp.pivot_offset = Vector2(59.0, 22.0)
	_host._combo_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._combo_stamp.rotation_degrees = -5.0
	_host._combo_stamp.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_LABEL, 10.0, 18.0))
	_host._combo_stamp.visible = false
	_host._combo_root.add_child(_host._combo_stamp)
	_host._combo_stamp_label = ThemeType.make_label("", ThemeType.FONT_TITLE,
		ThemeType.COLOR_CORAL)
	_host._combo_stamp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._combo_stamp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_host._combo_stamp_label.add_theme_constant_override("outline_size", 3)
	_host._combo_stamp_label.add_theme_color_override("font_outline_color",
		ThemeType.COLOR_CREAM)
	_host._combo_stamp.add_child(_host._combo_stamp_label)


func _build_stamp_feed() -> void:
	_host._stamp_feed = PanelContainer.new()
	_host._stamp_feed.name = "StampFeed"
	_host._stamp_feed.anchor_left = 1.0
	_host._stamp_feed.anchor_top = 0.5
	_host._stamp_feed.anchor_right = 1.0
	_host._stamp_feed.anchor_bottom = 0.5
	_host._stamp_feed.offset_left = -318.0
	_host._stamp_feed.offset_right = -_host.MARGIN
	_host._stamp_feed.offset_top = -186.0
	_host._stamp_feed.offset_bottom = -146.0
	_host._stamp_feed.pivot_offset = Vector2(140.0, 20.0)
	_host._stamp_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._stamp_feed.rotation_degrees = -4.0
	_host._stamp_feed.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_LABEL, 8.0, 16.0))
	_host._stamp_feed.visible = false
	_host.add_child(_host._stamp_feed)
	_host._stamp_feed_label = ThemeType.make_label("", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL)
	_host._stamp_feed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._stamp_feed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_host._stamp_feed_label.add_theme_constant_override("outline_size", 2)
	_host._stamp_feed_label.add_theme_color_override("font_outline_color",
		ThemeType.COLOR_CREAM)
	_host._stamp_feed.add_child(_host._stamp_feed_label)


static func combo_tier_for_count(count: int) -> int:
	if count >= 30:
		return 3
	if count >= 20:
		return 2
	if count >= 10:
		return 1
	return 0


static func combo_color_for_count(count: int) -> Color:
	if count >= 30:
		return COLOR_TIER_30
	if count >= 20:
		return COLOR_TIER_20
	if count >= 10:
		return COLOR_TIER_10
	return COLOR_TIER_DEFAULT


func _reset_combo_visuals() -> void:
	if _host._combo_label == null:
		return
	var previous: Tween = null
	if _host._combo_label.has_meta("pop_tween"):
		previous = _host._combo_label.get_meta("pop_tween") as Tween
	if previous != null and previous.is_valid():
		previous.kill()
	_host._combo_label.scale = Vector2.ONE
	_host._combo_label.rotation_degrees = 0.0
	_host._combo_label.add_theme_color_override("font_color", COLOR_TIER_DEFAULT)
	_combo_tier_cache = 0


func set_combo(count: int, window_ratio: float) -> void:
	if _host._combo_root == null:
		return
	if count < 2:
		if _host._combo_root.visible:
			_host._combo_root.visible = false
		if count <= 0:
			_reset_combo_visuals()
		_host._combo_last = count
		_host._combo_text_cache = count
		return
	_host._combo_root.visible = true
	if _host._combo_label != null and count != _host._combo_text_cache:
		_host._combo_text_cache = count
		_host._combo_label.text = "%d 连击" % count
	var new_tier: int = combo_tier_for_count(count)
	if _host._combo_label != null and new_tier != _combo_tier_cache:
		_combo_tier_cache = new_tier
		_host._combo_label.add_theme_color_override("font_color", combo_color_for_count(count))
	if _host._combo_bar != null:
		_host._combo_bar.value = clampf(window_ratio, 0.0, 1.0) * 100.0
	var prev_combo: int = int(_host._combo_last)
	if count > prev_combo:
		var prev_tier: int = combo_tier_for_count(maxi(0, prev_combo))
		var tier_up: bool = new_tier > prev_tier
		_host._combo_last = count
		_pop_combo(tier_up)
	elif count != prev_combo:
		_host._combo_last = count


func show_combo_milestone(count: int) -> void:
	if _host._combo_stamp == null or _host._combo_stamp_label == null:
		return
	if _host._combo_stamp_tween != null and _host._combo_stamp_tween.is_valid():
		_host._combo_stamp_tween.kill()
	_host._combo_stamp_label.text = "%d HIT!" % count
	_host._combo_stamp.visible = true
	_host._combo_stamp.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_host._combo_stamp.scale = Vector2(1.28, 1.28)
	_host._combo_stamp.rotation_degrees = 6.0
	_host._combo_stamp_tween = _host.create_tween()
	_host._combo_stamp_tween.set_parallel(true)
	_host._combo_stamp_tween.tween_property(_host._combo_stamp, "scale", Vector2.ONE, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_host._combo_stamp_tween.tween_property(_host._combo_stamp, "rotation_degrees", -4.0, 0.16) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_host._combo_stamp_tween.chain().tween_interval(0.42)
	_host._combo_stamp_tween.chain().tween_property(_host._combo_stamp, "modulate:a", 0.0, 0.18)
	_host._combo_stamp_tween.chain().tween_callback(func() -> void:
		if is_instance_valid(_host._combo_stamp):
			_host._combo_stamp.visible = false)


func show_stamp(text: String) -> void:
	if _host._stamp_feed == null or _host._stamp_feed_label == null:
		return
	if _host._stamp_feed_tween != null and _host._stamp_feed_tween.is_valid():
		_host._stamp_feed_tween.kill()
	_host._stamp_feed_label.text = text
	_host._stamp_feed.visible = true
	_host._stamp_feed.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_host._stamp_feed.scale = Vector2(1.24, 1.24)
	_host._stamp_feed.rotation_degrees = 7.0
	_host._stamp_feed_tween = _host.create_tween()
	_host._stamp_feed_tween.set_parallel(true)
	_host._stamp_feed_tween.tween_property(_host._stamp_feed, "scale", Vector2.ONE, 0.15) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_host._stamp_feed_tween.tween_property(_host._stamp_feed, "rotation_degrees", -4.0, 0.15) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_host._stamp_feed_tween.chain().tween_interval(0.55)
	_host._stamp_feed_tween.chain().tween_property(_host._stamp_feed, "modulate:a", 0.0, 0.22)
	_host._stamp_feed_tween.chain().tween_callback(func() -> void:
		if is_instance_valid(_host._stamp_feed):
			_host._stamp_feed.visible = false)


func _pop_combo(tier_up: bool = false) -> void:
	if _host._combo_label == null:
		return
	var lbl: Label = _host._combo_label
	var previous: Tween = null
	if lbl.has_meta("pop_tween"):
		previous = lbl.get_meta("pop_tween") as Tween
	if previous != null and previous.is_valid():
		previous.kill()
	if lbl.size.x > 0.0 and lbl.size.y > 0.0:
		lbl.pivot_offset = lbl.size * 0.5
	else:
		lbl.pivot_offset = Vector2(120.0, 28.0)
	var peak: float = BOUNCE_SCALE_TIER_UP if tier_up else BOUNCE_SCALE_NORMAL
	var target_rot: float = BOUNCE_ROTATION_DEG * _bounce_dir
	_bounce_dir = -_bounce_dir
	_bounce_count += 1
	_last_bounce_peak_scale = peak
	lbl.scale = Vector2.ONE
	lbl.rotation_degrees = 0.0
	var tween: Tween = lbl.create_tween()
	tween.set_parallel(true)
	tween.tween_property(lbl, "scale", Vector2(peak, peak), 0.04) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(lbl, "rotation_degrees", target_rot, 0.04) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().set_parallel(true)
	tween.tween_property(lbl, "scale", Vector2.ONE, 0.08) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(lbl, "rotation_degrees", 0.0, 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	lbl.set_meta("pop_tween", tween)
