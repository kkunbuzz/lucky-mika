class_name ShopFooterBlock
extends RefCounted
## 底栏操作纸条区块：提示行 + 刷新 / 跳过 / 继续三个按钮的装配、按钮样式、
## 以及随暂存 / 已确认状态变化的三段文案刷新（刷新按钮、继续/跳过按钮、提示行）。
# 节点仍挂在宿主（LuckyBattleShop）下；按钮信号仍接到宿主同名方法上。

const JournalThemeType = preload("res://scripts/ui/journal_theme.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func build_footer(flow_column: VBoxContainer) -> void:
	# 底部操作纸条。
	var footer_panel := PanelContainer.new()
	footer_panel.add_theme_stylebox_override("panel",
		JournalThemeType.panel_style(JournalThemeType.TEX_PANEL_LABEL, 12.0, 24.0))
	flow_column.add_child(footer_panel)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	footer_panel.add_child(footer)

	var hint_label := JournalThemeType.make_label(
		"按 1 / 2 / 3 买卡 · R 刷新 · Enter 继续",
		JournalThemeType.FONT_CAPTION, JournalThemeType.COLOR_MUTED)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host._hint_label = hint_label
	footer.add_child(hint_label)

	var reroll_button := make_action_button("刷新：免费", "cream",
		JournalThemeType.FONT_BODY, 236.0)
	reroll_button.name = "Reroll"
	reroll_button.pressed.connect(Callable(_host, "_on_reroll"))
	_host._reroll_button = reroll_button
	footer.add_child(reroll_button)

	var skip_button := make_action_button("放弃已选", "cream",
		JournalThemeType.FONT_BODY, 190.0)
	skip_button.name = "Skip"
	skip_button.visible = false
	skip_button.pressed.connect(Callable(_host, "_on_skip"))
	_host._skip_button = skip_button
	footer.add_child(skip_button)

	var continue_button := make_action_button("继续下一波", "mint",
		JournalThemeType.FONT_BODY, 320.0)
	continue_button.pressed.connect(Callable(_host, "_on_continue"))
	_host._continue_button = continue_button
	footer.add_child(continue_button)


func make_action_button(text_value: String, kind: String, font_size: int,
		min_width: float) -> Button:
	var button := JournalThemeType.make_button(text_value, kind, font_size)
	button.custom_minimum_size = Vector2(min_width, 62.0)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state) as StyleBoxTexture
		if style != null:
			style.content_margin_top = maxf(style.content_margin_top, 12.0)
			style.content_margin_bottom = maxf(style.content_margin_bottom, 12.0)
	return button


func refresh_footer() -> void:
	var continue_button: Button = _host._continue_button
	var skip_button: Button = _host._skip_button
	if continue_button == null or skip_button == null:
		return
	var bought: Dictionary = _host._bought
	var committed_any: bool = _host._committed_any
	var selected_count := bought.size()
	var bonus_shield: int = _host.leftover_shield_bonus() if _host.has_method("leftover_shield_bonus") else 0
	var shield_suffix := " · +%d盾" % bonus_shield if bonus_shield > 0 else ""
	if selected_count > 0:
		continue_button.text = "确认继续（%d张%s）" % [selected_count, shield_suffix]
	elif committed_any:
		continue_button.text = "结束购买%s" % ("（+%d盾）" % bonus_shield if bonus_shield > 0 else "并继续")
	else:
		continue_button.text = "继续下一波%s" % ("（+%d盾）" % bonus_shield if bonus_shield > 0 else "")
	# 没选卡时「跳过」与「继续下一波」重复，只在有暂存卡时显示「放弃已选」。
	skip_button.visible = selected_count > 0
	if selected_count > 0:
		skip_button.text = "放弃已选"


func _is_all_core_maxed() -> bool:
	if _host == null or not _host.has_method("effective_owned_traits"):
		return false
	var eff: Array = _host.effective_owned_traits()
	var counts: Dictionary = TraitsType.core_trait_counts(eff)
	var max_slots: int = _host.max_core_slots() if _host.has_method("max_core_slots") else TraitsType.MAX_CORE_SLOTS
	if counts.size() < max_slots:
		return false
	var max_stars: int = _host.max_trait_stars() if _host.has_method("max_trait_stars") else TraitsType.MAX_TRAIT_STARS
	for cid in counts.keys():
		var card_id := String(cid)
		if TraitsType.is_repeatable(card_id) and int(counts.get(card_id, 0)) < max_stars:
			return false
	return true


func refresh_hint() -> void:
	var hint_label: Label = _host._hint_label
	if hint_label == null:
		return
	var bought: Dictionary = _host._bought
	var committed_any: bool = _host._committed_any
	var reroll_count: int = _host._reroll_count
	var selected_count := bought.size()
	if selected_count > 0:
		hint_label.text = "已选 %d 张 · 刷新会先确认本批并换下一批 · Enter 结束购买" % selected_count
	elif _is_all_core_maxed():
		hint_label.text = "可升星的词条都满星了，这一批只剩替换与补给"
	elif committed_any:
		hint_label.text = "已购买 %d 轮 · 可继续刷新购买 · Enter 结束购买并继续" % (reroll_count + 1)
	else:
		hint_label.text = "按 1 / 2 / 3 选卡 · R 刷新下一批 · Enter 确认继续"


func refresh_reroll() -> void:
	var reroll_button: Button = _host._reroll_button
	if reroll_button == null:
		return
	var cost: int = _host.reroll_cost()
	var bought: Dictionary = _host._bought
	var points: int = _host.points
	var staged := bought.size()
	reroll_button.text = "刷新：免费" if cost == 0 else "刷新：%d 点" % cost
	if staged > 0 and cost > 0:
		reroll_button.text += "（先买 %d 张）" % staged
	reroll_button.disabled = points < cost
