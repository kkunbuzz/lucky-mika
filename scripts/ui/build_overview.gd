class_name LuckyBuildOverview
extends Control
## 构筑一览（docs/026 §2，用户追加需求）。
##
## HUD 左侧那列词条最多显示 6 个，超了就折叠成 +N。这个面板把当前这一局
## 买到的所有词条完整列出来，Tab 键开关，方便玩家核对"我现在到底造了什么"。

signal closed()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

var _list: GridContainer = null
var _summary: VBoxContainer = null
var _hint: Label = null
var _close_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _build() -> void:
	theme = ThemeType.build_theme()
	add_child(ThemeType.make_dim(0.70))

	var sheet := ThemeType.make_sheet(Vector2(1180.0, 768.0), 24.0)
	var shell: Control = sheet["shell"]
	add_child(shell)
	var content: VBoxContainer = sheet["content"]

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	content.add_child(header)
	var title := ThemeType.make_label("本局构筑", ThemeType.FONT_TITLE,
		ThemeType.COLOR_INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)
	_close_button = ThemeType.make_button("关闭 (Tab)", "cream", ThemeType.FONT_BODY)
	_close_button.custom_minimum_size = Vector2(168, 48)
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close_button.pressed.connect(func() -> void: closed.emit())
	header.add_child(_close_button)

	_summary = VBoxContainer.new()
	_summary.add_theme_constant_override("separation", 6)
	content.add_child(_summary)

	var list_panel := PanelContainer.new()
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 10.0, 22.0))
	content.add_child(list_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_child(scroll)
	# 双列紧凑网格：10~12 张核心词条一屏完整展示，无需上下长滚。
	_list = GridContainer.new()
	_list.columns = 2
	_list.add_theme_constant_override("h_separation", 10)
	_list.add_theme_constant_override("v_separation", 5)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	_hint = ThemeType.make_label("Tab / Esc 关闭构筑一览",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_hint)


func focus_first() -> void:
	if _close_button != null and _close_button.is_inside_tree():
		_close_button.grab_focus()


## 词条 id 列表 + 当前生命值 + 难度（普通 12 槽 5★ / 困难 10 槽 4★）。
func set_build(trait_ids: Array, hp: int, max_hp: int, difficulty: String = "simple") -> void:
	if _list == null:
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for child in _summary.get_children():
		_summary.remove_child(child)
		child.queue_free()

	var summary_row := HBoxContainer.new()
	summary_row.add_theme_constant_override("separation", 10)
	_summary.add_child(summary_row)
	var max_slots := TraitsType.max_core_slots_for(difficulty)
	var max_stars := TraitsType.max_trait_stars_for(difficulty)
	var core_unique := TraitsType.unique_core_count(trait_ids)
	var slot_badge := ThemeType.make_badge("核心槽 %d / %d · 上限 %d★" % [core_unique, max_slots, max_stars],
		"coral" if core_unique >= max_slots else "mint", ThemeType.FONT_CAPTION)
	summary_row.add_child(slot_badge)
	var hp_badge := ThemeType.make_badge("生命 %d / %d" % [hp, max_hp], "cream", ThemeType.FONT_CAPTION)
	summary_row.add_child(hp_badge)
	var sum_spacer := Control.new()
	sum_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_row.add_child(sum_spacer)

	# 4 大流派共鸣条：每流派只展示当前最关键的 1 档说明（2 件或 3 件），未激活弱化灰显。
	var syn_counts := TraitsType.synergy_counts(trait_ids)
	var syn_active := TraitsType.active_synergies(trait_ids)
	var syn_row := HBoxContainer.new()
	syn_row.name = "SynergyStrip"
	syn_row.add_theme_constant_override("separation", 8)
	_summary.add_child(syn_row)
	for arch in TraitsType.CORE_ARCHETYPE_ORDER:
		var info := TraitsType.archetype_info(arch)
		var cnt := int(syn_counts.get(arch, 0))
		var lvl := int(syn_active.get(arch, 0))
		var badge_kind := "gold" if lvl >= 3 else ("mint" if lvl >= 2 else "cream")
		var status_str := "%s %d/3" % [String(info.get("name", arch)), mini(cnt, 3)]
		if lvl >= 3:
			status_str += " ★★"
		elif lvl >= 2:
			status_str += " ★"
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_style := ThemeType.badge_style(badge_kind, 14.0)
		card_style.content_margin_top = 8.0
		card_style.content_margin_bottom = 8.0
		card.add_theme_stylebox_override("panel", card_style)
		card.tooltip_text = "%s\n%s\n%s" % [status_str, String(info.get("bonus_2", "")), String(info.get("bonus_3", ""))]
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		card.add_child(col)
		var head_lbl := ThemeType.make_label(status_str, ThemeType.FONT_CAPTION, ThemeType.COLOR_INK)
		head_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(head_lbl)
		var b2_text := String(info.get("bonus_2", ""))
		var b3_text := String(info.get("bonus_3", ""))
		var active_text := b3_text if (lvl >= 3 and b3_text != "") else b2_text
		# 3 件金底徽章配深墨蓝字，避免珊瑚色在金底上发糊难读。
		var desc_color := ThemeType.COLOR_INK if lvl >= 3 else (ThemeType.COLOR_MOSS if lvl >= 2 else ThemeType.COLOR_MUTED)
		var b_lbl := ThemeType.make_label(active_text, ThemeType.FONT_CAPTION, desc_color)
		b_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(b_lbl)
		syn_row.add_child(card)

	if _hint != null:
		_hint.text = "核心槽 %d/%d（上限 %d★） · 本局共 %d 个词条 · Tab / Esc 关闭" % [
			core_unique, max_slots, max_stars, trait_ids.size()]

	if trait_ids.is_empty():
		_list.columns = 1
		var empty := ThemeType.make_label("这一局还没买任何词条。\n波间补给时翻开卡牌，手帐这里会自动记录。",
			ThemeType.FONT_BODY, ThemeType.COLOR_MUTED_ON_DARK)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list.add_child(empty)
		return

	_list.columns = 2
	# 按首次获得顺序去重并合并星级展示（相同词条折叠显示 ★ / ★★ / ★★★）。
	var order: Array[String] = []
	var counts := {}
	for raw_id in trait_ids:
		var tid := String(raw_id)
		if not counts.has(tid):
			order.append(tid)
			counts[tid] = 0
		counts[tid] = int(counts[tid]) + 1
	for tid in order:
		var card := TraitsType.card_by_id(tid)
		if card.is_empty():
			continue
		_list.add_child(_make_trait_row(tid, card, int(counts[tid]), max_stars))



func _make_trait_row(trait_id: String, card: Dictionary, stack_count: int = 1, max_stars: int = TraitsType.MAX_TRAIT_STARS) -> PanelContainer:
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 5.0, 18.0))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	row.add_child(box)

	var icon_path := "res://assets/art/ui_journal_v4/shop/trait_%s.png" % trait_id
	var icon_holder := PanelContainer.new()
	icon_holder.custom_minimum_size = Vector2(40.0, 40.0)
	icon_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_holder.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_DARK, 3.0, 14.0))
	box.add_child(icon_holder)
	var icon_tex := _load_trait_texture(icon_path)
	if icon_tex != null:
		var icon := TextureRect.new()
		icon.texture = icon_tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_holder.add_child(icon)
	else:
		var initial := ThemeType.make_label(String(card.get("name", "?")).substr(0, 1),
			ThemeType.FONT_BODY, ThemeType.COLOR_CREAM_LIGHT)
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_holder.add_child(initial)

	var copy := VBoxContainer.new()
	copy.add_theme_constant_override("separation", 1)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(copy)
	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 6)
	copy.add_child(top_line)
	var title_text := String(card.get("name", trait_id))
	if not TraitsType.is_consumable(trait_id) and stack_count >= 1:
		title_text += " " + "★".repeat(mini(stack_count, max_stars))
	var title_lbl := ThemeType.make_label(title_text,
		ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_line.add_child(title_lbl)
	var arch := String(card.get("archetype", TraitsType.archetype_of(trait_id)))
	var arch_short := String(TraitsType.archetype_info(arch).get("short", ""))
	if arch_short != "":
		var arch_badge := ThemeType.make_badge(arch_short,
			"mint" if arch != "supply" else "cream", ThemeType.FONT_CAPTION)
		arch_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_line.add_child(arch_badge)
	var desc := ThemeType.make_label(String(card.get("desc", "")),
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.add_child(desc)
	return row


func _load_trait_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	if FileAccess.file_exists(path):
		# Web 导出包内资源位于 .pck 虚拟文件系统，优先从字节流解码避免 globalize_path 失效。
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
