class_name ShopCardBlock
extends RefCounted
## 词条卡区块：三张手帐词条卡的装配、逐张渲染、购买 / 撤销 / 点数不足三态刷新、
## 选中描边与「已选」贴纸、翻牌揭示动画。
# 节点仍挂在宿主（LuckyBattleShop）下，层级与绘制顺序不变；节点名、文案与配色原样搬运。

const JournalThemeType = preload("res://scripts/ui/journal_theme.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

var _host = null
var _reveal_tweens: Array[Tween] = []


func initialize(host) -> void:
	_host = host


func build_card(index: int) -> Control:
	var card_width: float = _host.CARD_WIDTH
	var card_height: float = _host.CARD_HEIGHT
	var frame := Control.new()
	frame.name = "Frame%d" % index
	frame.custom_minimum_size = Vector2(card_width, card_height)
	frame.mouse_filter = Control.MOUSE_FILTER_PASS

	var background := Panel.new()
	background.name = "CardBg"
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_theme_stylebox_override("panel",
		JournalThemeType.card_style(false))
	frame.add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 20)
	frame.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	column.add_child(top_row)
	var tier_badge := JournalThemeType.make_badge("T1", "ink",
		JournalThemeType.FONT_CAPTION)
	tier_badge.name = "Tier"
	tier_badge.custom_minimum_size = Vector2(58.0, 34.0)
	top_row.add_child(tier_badge)
	var rarity_label := JournalThemeType.make_label("普通",
		JournalThemeType.FONT_CAPTION, JournalThemeType.COLOR_MUTED)
	rarity_label.name = "Rarity"
	rarity_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(rarity_label)
	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)
	var price_label := JournalThemeType.make_label("0 点",
		JournalThemeType.FONT_HEAD, JournalThemeType.COLOR_CORAL)
	price_label.name = "Price"
	price_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(price_label)

	var icon_center := CenterContainer.new()
	icon_center.custom_minimum_size = Vector2(0.0, 108.0)
	column.add_child(icon_center)
	var icon_slot := PanelContainer.new()
	icon_slot.custom_minimum_size = Vector2(104.0, 104.0)
	icon_slot.add_theme_stylebox_override("panel",
		JournalThemeType.panel_style(JournalThemeType.TEX_SLOT_CREAM, 7.0, 24.0))
	icon_center.add_child(icon_slot)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(86.0, 86.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_slot.add_child(icon)
	# 缺图兜底字标：平时隐藏，防止未来新卡漏配图标时出现空白方框。
	var icon_fallback := JournalThemeType.make_label("?",
		JournalThemeType.FONT_TITLE, JournalThemeType.COLOR_CORAL)
	icon_fallback.name = "IconFallback"
	icon_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_fallback.visible = false
	icon_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_slot.add_child(icon_fallback)

	var name_label := JournalThemeType.make_label("",
		JournalThemeType.FONT_HEAD, JournalThemeType.COLOR_INK)
	name_label.name = "Name"
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.custom_minimum_size = Vector2(0.0, 44.0)
	column.add_child(name_label)

	var desc_label := JournalThemeType.make_label("",
		JournalThemeType.FONT_CAPTION, JournalThemeType.COLOR_MUTED)
	desc_label.name = "Desc"
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(0.0, 74.0)
	desc_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(desc_label)

	# 保留节点名以兼容旧引用，但卡内不再重复堆叠顶部已有的流派共鸣长文案。
	var resonance_label := JournalThemeType.make_label("",
		JournalThemeType.FONT_CAPTION, JournalThemeType.COLOR_MOSS)
	resonance_label.name = "Resonance"
	resonance_label.visible = false
	column.add_child(resonance_label)

	# 状态提示只在「已选 / 满槽换卡 / 满星 / 点数不足」等异常态显现，常态隐藏保持卡面清爽。
	var status_label := JournalThemeType.make_label("",
		JournalThemeType.FONT_CAPTION, JournalThemeType.COLOR_MUTED)
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.visible = false
	column.add_child(status_label)

	var buy_button := JournalThemeType.make_button("购买", "mint",
		JournalThemeType.FONT_BODY)
	buy_button.name = "Buy"
	buy_button.custom_minimum_size = Vector2(0.0, 52.0)
	buy_button.pressed.connect(Callable(_host, "_on_buy").bind(frame))
	column.add_child(buy_button)

	var selected_border := Panel.new()
	selected_border.name = "SelectedBorder"
	selected_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	selected_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var selected_style := StyleBoxFlat.new()
	selected_style.bg_color = Color(0, 0, 0, 0)
	selected_style.border_color = JournalThemeType.COLOR_MINT
	selected_style.set_border_width_all(6)
	selected_style.set_corner_radius_all(28)
	selected_border.add_theme_stylebox_override("panel", selected_style)
	selected_border.visible = false
	frame.add_child(selected_border)

	var selected_tag := PanelContainer.new()
	selected_tag.name = "SelectedTag"
	selected_tag.position = Vector2(card_width - 126.0, -16.0)
	selected_tag.size = Vector2(104.0, 36.0)
	selected_tag.pivot_offset = selected_tag.size * 0.5
	selected_tag.rotation_degrees = -6.0
	selected_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selected_tag.add_theme_stylebox_override("panel",
		JournalThemeType.badge_style("mint", 8.0))
	var selected_label := JournalThemeType.make_label("已选", JournalThemeType.FONT_CAPTION,
		JournalThemeType.COLOR_INK)
	selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	selected_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	selected_tag.add_child(selected_label)
	selected_tag.visible = false
	frame.add_child(selected_tag)

	return frame


func render_cards() -> void:
	var cards: Array = _host.cards
	var card_nodes: Array = _host._card_nodes
	var card_width: float = _host.CARD_WIDTH
	var card_height: float = _host.CARD_HEIGHT
	var icon_format: String = _host.TRAIT_ICON_TEXTURE
	for index in range(card_nodes.size()):
		var frame: Control = card_nodes[index]
		var card: Dictionary = cards[index] if index < cards.size() else {}
		var name_label: Label = frame.find_child("Name", true, false)
		var price_label: Label = frame.find_child("Price", true, false)
		var desc_label: Label = frame.find_child("Desc", true, false)
		var resonance_label: Label = frame.find_child("Resonance", true, false)
		var tier_badge: PanelContainer = frame.find_child("Tier", true, false)
		var icon: TextureRect = frame.find_child("Icon", true, false)
		var icon_fallback: Label = frame.find_child("IconFallback", true, false)
		var rarity_label: Label = frame.find_child("Rarity", true, false)
		var background: Panel = frame.find_child("CardBg", true, false)
		var tier := int(card.get("tier", 1))
		var rare := tier >= 3
		var card_id_for_label := String(card.get("id", ""))
		var owned_list: Array = _host._owned_traits if _host.get("_owned_traits") != null else []
		var diff: String = String(_host._difficulty) if _host.get("_difficulty") != null else "simple"
		var max_stars: int = _host.max_trait_stars() if _host.has_method("max_trait_stars") else TraitsType.max_trait_stars_for(diff)
		var stars := TraitsType.star_rank(card_id_for_label, owned_list, diff)
		var display_name := String(card.get("name", "（空）"))
		if stars >= 1 and stars < max_stars and TraitsType.is_repeatable(card_id_for_label):
			display_name += " %s→%s" % ["★".repeat(stars), "★".repeat(stars + 1)]
		elif stars >= max_stars or (stars >= 1 and not TraitsType.is_repeatable(card_id_for_label)):
			display_name += " %s" % "★".repeat(mini(stars, max_stars))
		name_label.text = display_name
		price_label.text = "%d 点" % int(card.get("price", 0))
		desc_label.text = String(card.get("desc", ""))
		var arch := String(card.get("archetype", TraitsType.archetype_of(card_id_for_label)))
		var arch_info := TraitsType.archetype_info(arch)
		if resonance_label != null:
			resonance_label.text = ""
			resonance_label.visible = false
		frame.tooltip_text = "%s\n%s\n%s" % [display_name, String(arch_info.get("bonus_2", "")), String(arch_info.get("bonus_3", ""))] if not card.is_empty() else ""
		frame.scale = Vector2(0.9, 0.9)
		frame.pivot_offset = Vector2(card_width * 0.5, card_height * 0.5)
		if background != null:
			background.add_theme_stylebox_override("panel",
				JournalThemeType.card_style(rare))
		if rarity_label != null:
			var arch_short := String(arch_info.get("short", ""))
			var tier_text := "稀有" if rare else ("进阶" if tier == 2 else "普通")
			rarity_label.text = "%s · %s" % [tier_text, arch_short] if arch_short != "" else tier_text
			# 奶油浅底上的 T3 稀有字使用深琥珀金，避免浅金色在浅卡面上对比度不足。
			rarity_label.add_theme_color_override("font_color",
				Color("#9a6708") if rare else JournalThemeType.COLOR_MUTED)
		if tier_badge != null:
			tier_badge.add_theme_stylebox_override("panel",
				JournalThemeType.badge_style("gold" if rare else "ink"))
			var tier_label := tier_badge.get_child(0) as Label
			if tier_label != null:
				tier_label.text = "T%d" % tier
		if icon != null:
			var card_id := String(card.get("id", ""))
			var icon_path := icon_format % card_id
			var tex: Texture2D = null
			if card_id != "":
				tex = _load_trait_texture(icon_path)
				if tex == null:
					tex = _load_trait_texture("res://assets/art/ui_paper/trait_%s.png" % card_id)
			icon.texture = tex
			icon.visible = tex != null
			if icon_fallback != null:
				icon_fallback.visible = tex == null and not card.is_empty()
				icon_fallback.text = String(card.get("name", "?")).substr(0, 1)
	refresh_card_states()


func refresh_card_states() -> void:
	var cards: Array = _host.cards
	var card_nodes: Array = _host._card_nodes
	var bought: Dictionary = _host._bought
	var points: int = _host.points
	var eff: Array = _host.effective_owned_traits()
	var eff_counts: Dictionary = TraitsType.core_trait_counts(eff)
	var can_buy_core: bool = bool(_host.can_buy_more_core())
	var max_slots: int = _host.max_core_slots() if _host.has_method("max_core_slots") else TraitsType.MAX_CORE_SLOTS
	var max_stars: int = _host.max_trait_stars() if _host.has_method("max_trait_stars") else TraitsType.MAX_TRAIT_STARS
	for index in range(card_nodes.size()):
		var frame: Control = card_nodes[index]
		var card: Dictionary = cards[index] if index < cards.size() else {}
		var card_id := String(card.get("id", ""))
		var price := int(card.get("price", 0))
		var staged := bought.has(card_id)
		var empty := card.is_empty()
		var is_core: bool = not empty and TraitsType.is_core_card(card_id)
		var cur_stars: int = int(eff_counts.get(card_id, 0))
		var star_capped: bool = is_core and not staged and (cur_stars >= max_stars or (cur_stars >= 1 and not TraitsType.is_repeatable(card_id)))
		var core_limit_blocked: bool = is_core and not staged and not can_buy_core
		var replace_needed: bool = is_core and not staged and not core_limit_blocked and not star_capped \
			and not eff_counts.has(card_id) and eff_counts.size() >= max_slots
		var replace_cost: int = int(_host.SLOT_REPLACE_COST)
		var staged_replace: bool = staged and (_host._pending_replacements as Dictionary).has(card_id)
		var effective_price: int = replace_cost if replace_needed else price
		var insufficient := not empty and not staged and not core_limit_blocked and not star_capped and points < effective_price
		var buy_button: Button = frame.find_child("Buy", true, false)
		var price_label: Label = frame.find_child("Price", true, false)
		var status_label: Label = frame.find_child("Status", true, false)
		var selected_border: Control = frame.find_child("SelectedBorder", true, false)
		var selected_tag: Control = frame.find_child("SelectedTag", true, false)
		if price_label != null and not empty:
			if replace_needed or staged_replace:
				price_label.text = "%d 点换" % replace_cost
				price_label.add_theme_color_override("font_color", JournalThemeType.COLOR_MOSS)
			else:
				price_label.text = "%d 点" % price
				price_label.add_theme_color_override("font_color", JournalThemeType.COLOR_CORAL)
		if buy_button == null:
			continue
		if staged:
			buy_button.text = "撤销"
		elif star_capped:
			buy_button.text = "已满星"
		elif core_limit_blocked:
			buy_button.text = "本轮限购"
		elif insufficient:
			buy_button.text = "点数不足"
		elif replace_needed:
			buy_button.text = "%d 点替换" % replace_cost
		else:
			buy_button.text = "购买"
		buy_button.disabled = empty or star_capped or core_limit_blocked or insufficient
		style_button(buy_button, "cream" if staged else "mint")
		if status_label != null:
			if empty:
				status_label.visible = true
				status_label.text = "本轮没有可用的词条"
				status_label.add_theme_color_override("font_color",
					JournalThemeType.COLOR_DISABLED_INK)
			elif staged:
				status_label.visible = true
				status_label.text = "已选替换 · 再点撤销" if staged_replace else "已选 · 再点撤销"
				status_label.add_theme_color_override("font_color",
					JournalThemeType.COLOR_MOSS)
			elif star_capped:
				status_label.visible = true
				status_label.text = "已达满星（%d★）" % max_stars
				status_label.add_theme_color_override("font_color",
					JournalThemeType.COLOR_MUTED)
			elif core_limit_blocked:
				status_label.visible = true
				status_label.text = "本轮限购 %d 张核心" % int(_host._campaign_core_limit)
				status_label.add_theme_color_override("font_color",
					JournalThemeType.COLOR_CORAL)
			elif insufficient:
				status_label.visible = true
				status_label.text = "还差 %d 点" % maxi(effective_price - points, 0)
				status_label.add_theme_color_override("font_color",
					JournalThemeType.COLOR_CORAL)
			elif replace_needed:
				status_label.visible = true
				status_label.text = "满槽 %d 点替换 · 继承星级" % replace_cost if TraitsType.is_repeatable(card_id) else "满槽 %d 点替换" % replace_cost
				status_label.add_theme_color_override("font_color",
					JournalThemeType.COLOR_MOSS)
			else:
				status_label.visible = false
				status_label.text = ""
		if selected_border != null:
			selected_border.visible = staged
		if selected_tag != null:
			selected_tag.visible = staged
		frame.modulate = Color(0.94, 0.95, 0.93, 1.0) if (insufficient or core_limit_blocked or star_capped) else Color.WHITE


func style_button(button: Button, kind: String) -> void:
	button.add_theme_stylebox_override("normal", JournalThemeType.button_style(kind))
	button.add_theme_stylebox_override("hover",
		JournalThemeType.button_style(kind, 14.0, Color("#fffdf6")))
	button.add_theme_stylebox_override("pressed",
		JournalThemeType.button_style(kind, 14.0, Color("#eadcc6")))
	button.add_theme_stylebox_override("disabled",
		JournalThemeType.button_style("disabled"))
	var text_color := JournalThemeType.COLOR_INK
	if kind == "ink":
		text_color = JournalThemeType.COLOR_CREAM_LIGHT
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", text_color)
	button.add_theme_color_override("font_pressed_color", text_color)
	button.add_theme_color_override("font_focus_color", text_color)


func reveal_cards() -> void:
	for tw in _reveal_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_reveal_tweens.clear()
	var card_nodes: Array = _host._card_nodes
	for frame in card_nodes:
		if frame == null or not is_instance_valid(frame):
			continue
		frame.scale = Vector2(0.88, 0.88)
		var card_tween: Tween = frame.create_tween()
		card_tween.tween_property(frame, "scale", Vector2.ONE, 0.18) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_reveal_tweens.append(card_tween)


## 支持已导入资源与未导入的刚落盘 PNG 直读，避免编辑器未刷新 .import 或 Web .pck 内直读失败时图标变空。
func _load_trait_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	if FileAccess.file_exists(path):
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
