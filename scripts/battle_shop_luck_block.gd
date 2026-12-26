class_name ShopLuckBlock
extends RefCounted
## 幸运与印章区块：顶部「LUCK」拆解条的装配、那行幸运明细文案、右侧印章余额行，
## 以及 open() 时三者的文字与可见性刷新。
# 节点仍挂在宿主（LuckyBattleShop）下；明细文案一字未改，印章余额始终显示。

const JournalThemeType = preload("res://scripts/ui/journal_theme.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func build_strip(column: VBoxContainer) -> void:
	# 幸运拆解：有 T4 数据时显示，不额外占空白。
	var strip := PanelContainer.new()
	strip.name = "LuckStrip"
	strip.add_theme_stylebox_override("panel",
		JournalThemeType.panel_style(JournalThemeType.TEX_PANEL_DARK_THIN, 10.0, 28.0))
	_host._luck_strip = strip
	column.add_child(strip)
	var luck_row := HBoxContainer.new()
	luck_row.add_theme_constant_override("separation", 12)
	strip.add_child(luck_row)
	var luck_label := JournalThemeType.make_label("", JournalThemeType.FONT_CAPTION,
		JournalThemeType.COLOR_CREAM_LIGHT)
	luck_label.name = "LuckLine"
	luck_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	luck_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_host._luck_label = luck_label
	luck_row.add_child(luck_label)
	var stamp_label := JournalThemeType.make_label("", JournalThemeType.FONT_CAPTION,
		JournalThemeType.COLOR_GOLD)
	stamp_label.name = "StampLine"
	stamp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stamp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stamp_label.custom_minimum_size = Vector2(110.0, 0.0)
	_host._stamp_label = stamp_label
	luck_row.add_child(stamp_label)
	strip.visible = false


## 顶部那行明细：本波幸运 72 ｜ 连击 34 (→60) · 高速 (+12) ｜ 优势骰 5 取 3
func luck_text(luck: int, breakdown: Dictionary, dice_total: int) -> String:
	if breakdown.is_empty():
		return ""
	var text := "本波幸运 %d ｜ 连击 %d (→%d) · 高速 (+%d)" % [
		luck,
		int(breakdown.get("combo", 0)),
		int(breakdown.get("combo_score", 0)),
		int(breakdown.get("speed_score", 0)),
	]
	var synergy_bonus := int(breakdown.get("synergy_bonus", 0))
	if synergy_bonus > 0:
		text += " · 共鸣 (+%d)" % synergy_bonus
	var trait_bonus := int(breakdown.get("trait_luck_bonus", 0))
	if trait_bonus > 0:
		text += " · 词条 (+%d)" % trait_bonus
	if dice_total > 3:
		text += " ｜ 优势骰 %d 取 3" % dice_total
	return text


func apply_open(luck: int, breakdown: Dictionary, dice_total: int, stamps: int) -> void:
	var luck_label: Label = _host._luck_label
	if luck_label != null:
		luck_label.text = luck_text(luck, breakdown, dice_total)
		luck_label.visible = not breakdown.is_empty()
	var stamp_label: Label = _host._stamp_label
	if stamp_label != null:
		stamp_label.text = "印章 ×%d" % maxi(0, stamps)
	var luck_strip: Control = _host._luck_strip
	if luck_strip != null:
		# 印章余额始终显示；幸运明细仍只在有 breakdown 时显示。
		luck_strip.visible = true
