class_name LuckyResultsPanel
extends Control
## 结算（docs/026 §3）。
##
## 一场 3 波打完（或阵亡）后弹出：结果横幅 + 本局统计 + 新解锁成就 + 去处。

signal next_pressed()
signal retry_pressed()
signal menu_pressed()
signal levels_pressed()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const BattleRankType = preload("res://scripts/battle_rank.gd")

var _stats_column: VBoxContainer = null
var _achievements_column: VBoxContainer = null
var _title: Label = null
var _next_button: Button = null
var _retry_button: Button = null
var _levels_button: Button = null
var _result_badge: PanelContainer = null
var _wax_seal: Control = null
var _wax_rank_label: Label = null
var _wax_best_label: Label = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _build() -> void:
	theme = ThemeType.build_theme()
	add_child(ThemeType.make_dim(0.76))

	var sheet := ThemeType.make_sheet(Vector2(1210.0, 742.0), 32.0)
	var shell: Control = sheet["shell"]
	add_child(shell)
	var content: VBoxContainer = sheet["content"]

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	content.add_child(header)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 1)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(ThemeType.make_label("SESSION REPORT  ·  本局手帐",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))
	_title = ThemeType.make_label("关卡完成", ThemeType.FONT_TITLE, ThemeType.COLOR_MOSS)
	titles.add_child(_title)
	titles.add_child(ThemeType.make_label("把这一局的数字和收获，钉在冒险手账里。",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))
	_result_badge = ThemeType.make_badge("RECORD", "gold", ThemeType.FONT_CAPTION)
	_result_badge.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(_result_badge)

	# 手帐火漆评级章（S / A / B / C）：胜利结算时动态盖章亮相；无评级时隐藏零占位。
	_wax_seal = _WaxSealNode.new()
	_wax_seal.name = "WaxSealStamp"
	_wax_seal.custom_minimum_size = Vector2(96.0, 96.0)
	_wax_seal.pivot_offset = Vector2(48.0, 48.0)
	_wax_seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wax_seal.visible = false
	header.add_child(_wax_seal)
	_wax_rank_label = ThemeType.make_label("S", ThemeType.FONT_HERO_NUM, Color("#fff8e8"))
	_wax_rank_label.name = "WaxRankText"
	_wax_rank_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wax_rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wax_rank_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_wax_rank_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wax_seal.add_child(_wax_rank_label)
	_wax_best_label = ThemeType.make_label("NEW", ThemeType.FONT_CAPTION, Color("#f3c220"))
	_wax_best_label.name = "WaxNewBest"
	_wax_best_label.anchor_left = 0.0
	_wax_best_label.anchor_right = 1.0
	_wax_best_label.anchor_top = 1.0
	_wax_best_label.anchor_bottom = 1.0
	_wax_best_label.offset_top = -18.0
	_wax_best_label.offset_bottom = 2.0
	_wax_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wax_best_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wax_best_label.visible = false
	_wax_seal.add_child(_wax_best_label)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)

	var stats_panel := PanelContainer.new()
	stats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 18.0, 28.0))
	body.add_child(stats_panel)
	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 6)
	stats_panel.add_child(stats_box)
	stats_box.add_child(ThemeType.make_label("战绩摘录", ThemeType.FONT_HEAD,
		ThemeType.COLOR_INK))
	_stats_column = VBoxContainer.new()
	_stats_column.add_theme_constant_override("separation", 5)
	_stats_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_box.add_child(_stats_column)

	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(440.0, 0.0)
	side_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK, 16.0, 28.0))
	body.add_child(side_panel)
	var side_box := VBoxContainer.new()
	side_box.add_theme_constant_override("separation", 8)
	side_panel.add_child(side_box)
	side_box.add_child(ThemeType.make_label("新解锁成就", ThemeType.FONT_HEAD,
		ThemeType.COLOR_CREAM_LIGHT))
	var side_rule := HSeparator.new()
	side_box.add_child(side_rule)
	_achievements_column = VBoxContainer.new()
	_achievements_column.add_theme_constant_override("separation", 7)
	_achievements_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_box.add_child(_achievements_column)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 2.0)
	content.add_child(spacer)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 12)
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(button_row)

	var menu_button := ThemeType.make_button("回主菜单", "cream", ThemeType.FONT_BODY)
	menu_button.custom_minimum_size = Vector2(176, 56)
	menu_button.pressed.connect(func() -> void: menu_pressed.emit())
	button_row.add_child(menu_button)

	_retry_button = ThemeType.make_button("重打本关", "cream", ThemeType.FONT_BODY)
	_retry_button.custom_minimum_size = Vector2(176, 56)
	_retry_button.pressed.connect(func() -> void: retry_pressed.emit())
	button_row.add_child(_retry_button)

	_levels_button = ThemeType.make_button("返回选关", "cream", ThemeType.FONT_BODY)
	_levels_button.custom_minimum_size = Vector2(176, 56)
	_levels_button.pressed.connect(func() -> void: levels_pressed.emit())
	button_row.add_child(_levels_button)

	_next_button = ThemeType.make_button("下一关", "mint", ThemeType.FONT_HEAD)
	_next_button.custom_minimum_size = Vector2(206, 56)
	_next_button.pressed.connect(func() -> void: next_pressed.emit())
	button_row.add_child(_next_button)


## 填数据。stats 是键值对，achievements 是成就名字列表；is_finale=true 时展示终局通关留档入口。
## rank_info 可选（M4.1 火漆评级）；is_boss_rush=true 时展示梦境连战专属结算。
func show_result(won: bool, stats: Dictionary, achievements: Array,
		is_finale: bool = false, rank_info: Dictionary = {}, is_boss_rush: bool = false) -> void:
	if _title != null:
		if is_boss_rush:
			_title.text = "梦境连战制霸" if won else "梦境连战落败"
		elif won and is_finale:
			_title.text = "全篇通关"
		else:
			_title.text = "关卡完成" if won else "挑战失败"
		_title.add_theme_color_override("font_color",
			ThemeType.COLOR_MOSS if won else ThemeType.COLOR_CORAL)
	if _result_badge != null:
		var badge_label := _result_badge.get_child(0) as Label
		if badge_label != null:
			if is_boss_rush:
				badge_label.text = "GAUNTLET" if won else "RETRY"
			else:
				badge_label.text = ("ENDING" if is_finale else "CLEAR") if won else "RETRY"
	if _retry_button != null:
		_retry_button.text = "再战连战" if is_boss_rush else "重打本关"
	if _next_button != null:
		_next_button.visible = won and not is_boss_rush
		_next_button.text = "通关留档 ▸" if (won and is_finale) else "下一关"
	if _levels_button != null:
		_levels_button.visible = (not won) or is_boss_rush
	_apply_wax_seal(won, rank_info)
	for child in _stats_column.get_children():
		_stats_column.remove_child(child)
		child.queue_free()
	for key in stats.keys():
		_stats_column.add_child(ThemeType.make_stat_strip(
			String(key), str(stats[key]), "",
			"mint",
			ThemeType.COLOR_CORAL if String(key) == "受到伤害" else ThemeType.COLOR_INK
		))
	for child in _achievements_column.get_children():
		_achievements_column.remove_child(child)
		child.queue_free()
	if achievements.is_empty():
		var empty_note := ThemeType.make_label("（本次没有新成就）\n继续尝试困难、无伤或更快通关。",
			ThemeType.FONT_BODY, ThemeType.COLOR_MUTED_ON_DARK)
		empty_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_achievements_column.add_child(empty_note)
	else:
		for item in achievements:
			_achievements_column.add_child(ThemeType.make_stat_strip(
				String(item), "已解锁", "", "gold", ThemeType.COLOR_GOLD))
	if won and _next_button != null and _next_button.is_inside_tree():
		_next_button.grab_focus()
	elif not won and _retry_button != null and _retry_button.is_inside_tree():
		_retry_button.grab_focus()


func _apply_wax_seal(won: bool, rank_info: Dictionary) -> void:
	if _wax_seal == null:
		return
	var rank := String(rank_info.get("rank", "")).to_upper()
	if not won or rank == "":
		_wax_seal.visible = false
		return
	var meta := BattleRankType.meta_for(rank)
	_wax_seal.visible = true
	if _wax_seal.has_method("configure"):
		_wax_seal.configure(Color(String(meta["color"])), Color(String(meta["rim"])))
	if _wax_rank_label != null:
		_wax_rank_label.text = rank
	if _wax_best_label != null:
		_wax_best_label.visible = bool(rank_info.get("new_best", false))
	_wax_seal.scale = Vector2(1.55, 1.55)
	_wax_seal.rotation_degrees = -12.0
	if is_inside_tree():
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(_wax_seal, "scale", Vector2.ONE, 0.24) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_wax_seal, "rotation_degrees", -6.0, 0.24) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


class _WaxSealNode:
	extends Control

	var fill_color := Color("#d94f4f")
	var rim_color := Color("#f3c220")

	func configure(fill: Color, rim: Color) -> void:
		fill_color = fill
		rim_color = rim
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var base_r := minf(size.x, size.y) * 0.44
		# 波浪花边手帐火漆印
		var pts := PackedVector2Array()
		var segs := 32
		for i in range(segs):
			var ang := TAU * float(i) / float(segs)
			var r := base_r + sin(ang * 10.0) * 3.2
			pts.append(center + Vector2(cos(ang) * r, sin(ang) * r))
		draw_colored_polygon(pts, fill_color)
		draw_arc(center, base_r - 6.0, 0.0, TAU, 32, rim_color, 2.8, true)
		draw_arc(center, base_r - 10.0, 0.0, TAU, 32, Color("#fff8e8", 0.55), 1.4, true)
