class_name JournalHudBossBlock
extends RefCounted
## 顶部 Boss 手帐条：名称/血量/掉命标签。
# 节点仍挂在 host（LuckyJournalBattleHud）下，层级与绘制顺序不变；
# host 不做强类型：常量/属性/方法一律经 _host.XXX 访问，返回 Variant，派生局部量不写 :=。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")

var _host = null
var _recharging: bool = false
var _recharge_pulse: float = 0.0


func initialize(host) -> void:
	_host = host

func _build_boss_block() -> void:
	_host._boss_root = Control.new()
	_host._boss_root.name = "BossBlock"
	_host._boss_root.anchor_left = 0.265
	_host._boss_root.anchor_top = 0.0
	_host._boss_root.anchor_right = 0.75
	_host._boss_root.anchor_bottom = 0.0
	_host._boss_root.offset_top = 20.0
	_host._boss_root.offset_bottom = 104.0
	_host._boss_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._boss_root.visible = false
	_host.add_child(_host._boss_root)

	var panel := PanelContainer.new()
	panel.name = "BossCard"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 18.0))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._boss_root.add_child(panel)
	_host._add_stitch(_host._boss_root, ThemeType.COLOR_THREAD,
		10.0, 20.0, 11.0, 7.0, 2.2)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	_host._boss_name = ThemeType.make_label("", ThemeType.FONT_BODY,
		ThemeType.COLOR_INK)
	_host._boss_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host._boss_name.clip_text = true
	_host._boss_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_host._boss_name)
	_host._boss_value = ThemeType.make_label("0 / 0", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED)
	_host._boss_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_host._boss_value)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0.0, 18.0)
	column.add_child(holder)
	_host._boss_fill = _host._make_bar(holder, _host._bar_style("red"))

	_host._boss_tag = ThemeType.make_badge("BOSS", "coral", ThemeType.FONT_CAPTION)
	_host._boss_tag.position = Vector2(4.0, -15.0)
	_host._boss_tag.rotation_degrees = -7.0
	_host._boss_root.add_child(_host._boss_tag)


func set_boss(boss_name: String, hp: int, max_hp: int) -> void:
	if _host._boss_root == null:
		return
	_host._boss_root.visible = max_hp > 0
	if max_hp <= 0:
		return
	if _host._boss_fill != null:
		_host._boss_fill.max_value = float(maxi(1, max_hp))
		_host._boss_fill.value = float(hp)
	if _host._boss_name != null and boss_name != _host._boss_name_cache:
		_host._boss_name_cache = boss_name
		_host._boss_name.text = boss_name
	if _host._boss_value != null and (hp != _host._boss_hp_cache or max_hp != _host._boss_max_cache):
		_host._boss_hp_cache = hp
		_host._boss_max_cache = max_hp
		_host._boss_value.text = "%d / %d" % [hp, max_hp]


func set_boss_recharge_state(recharging: bool, exact_fill: float = -1.0) -> void:
	if _host._boss_fill == null:
		return
	if recharging:
		_recharging = true
		_recharge_pulse += 0.14
		if exact_fill >= 0.0:
			_host._boss_fill.step = 0.01
			_host._boss_fill.value = clampf(exact_fill, 0.0, float(_host._boss_fill.max_value))
		var glow: float = 0.5 + 0.5 * sin(_recharge_pulse * 4.5)
		_host._boss_fill.modulate = Color(1.0 + 0.25 * glow, 0.92 + 0.14 * glow, 0.85, 1.0)
	elif _recharging:
		_recharging = false
		_recharge_pulse = 0.0
		_host._boss_fill.step = 1.0
		_host._boss_fill.modulate = Color.WHITE


func clear_boss() -> void:
	_recharging = false
	_recharge_pulse = 0.0
	if _host._boss_fill != null:
		_host._boss_fill.step = 1.0
		_host._boss_fill.modulate = Color.WHITE
	if _host._boss_root != null:
		_host._boss_root.visible = false
