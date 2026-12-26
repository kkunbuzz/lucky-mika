class_name LuckyBattleShop
extends Control
## 波间商店（docs/026 §3，奶油纸片风）。
#
## 屏幕正中央：骰子翻滚动画 → 结算点数 → 摆出三张词条卡 → 用点数买。
## 骰子同时决定两件事：点数是预算上限，手气好更容易出强卡。
#
## 交互：1 / 2 / 3 暂存/撤销选卡，R 刷新下一批，Enter 确认并继续，Esc 不关。
## 刷新会先确认当前已选卡；剩余点数继续用于下一批，打得好就能连续变强。

signal card_bought(card_id: String, price: int)
signal trait_replaced(old_card_id: String, new_card_id: String, price: int)
signal shop_closed()

const JournalThemeType = preload("res://scripts/ui/journal_theme.gd")
const StitchType = preload("res://scripts/ui/journal_stitch_overlay.gd")
const TapeType = preload("res://scripts/ui/journal_tape.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const CardBlockType = preload("res://scripts/battle_shop_card_block.gd")
const PurchaseBlockType = preload("res://scripts/battle_shop_purchase_block.gd")
const LuckBlockType = preload("res://scripts/battle_shop_luck_block.gd")
const DiceBlockType = preload("res://scripts/battle_shop_dice_block.gd")
const FooterBlockType = preload("res://scripts/battle_shop_footer_block.gd")

const DICE_FACE_TEXTURE := "res://assets/art/ui_journal_v4/shop/dice_%d.png"
const TRAIT_ICON_TEXTURE := "res://assets/art/ui_journal_v4/shop/trait_%s.png"
const CARD_WIDTH := 420
const CARD_HEIGHT := 428
const DICE_SIZE := 84
const REROLL_COST := 2
## 核心槽满载后，用商店新核心替换旧核心需 2 点手工费（可叠星新核心继承旧核心星级）。
const SLOT_REPLACE_COST := 2
const LEFTOVER_SHIELD_PER_POINT := 2
const LEFTOVER_SHIELD_MAX := 20

var cards: Array = []
var points := 0

var _card_nodes: Array = []
var _points_label: Label = null
var _points_value := 0
var _flow_column: VBoxContainer = null
var _dice_row: HBoxContainer = null
var _dice_nodes: Array[TextureRect] = []
var _result_label: Label = null
var _continue_button: Button = null
var _skip_button: Button = null
var _reroll_button: Button = null
var _panel: PanelContainer = null
var _shell: Control = null
## 已选但尚未确认购买的卡：card_id -> price。确认下一波前可逐张撤销。
var _bought := {}
var _hint_label: Label = null
var _luck_strip: Control = null
var _rolled_points := 0
## 返回形态选择时作废旧 dice tween，避免旧回调把新流程再次展开。
var _animation_generation := 0
var _points_tween: Tween = null
## 幸运结算明细（T4 §4）：任务书原话——"没有这行字，玩家感受不到因果，整个机制就白做了"。
var _luck_label: Label = null
var _stamp_label: Label = null
var _initial_cards: Array = []
var _dice_faces: Array = []
var _result_text := ""
var _card_provider := Callable()
var _owned_traits: Array = []
var _reroll_count := 0
## 刷新时已经确认过至少一张卡；之后不能再“重选形态”来退款重开。
var _committed_any := false
## 商店限购核心词条数（<= 0 表示敞开自由买卡；保留参数以兼容测试或特殊模式）。
var _campaign_core_limit := 0
var _difficulty := "simple"
var _core_bought_this_visit := 0
## 关店时未花完余点折算的下波开场护盾（每 1 点 = +2 护盾，上限 +20）。
var last_leftover_shield := 0
## 8/8 满槽暂存替换：new_card_id -> old_card_id。
var _pending_replacements := {}
var _slot_badge: PanelContainer = null
var _slot_badge_label: Label = null
var _synergy_strip: HBoxContainer = null
var _replace_overlay: Control = null
var _replace_title_label: Label = null
var _replace_list: GridContainer = null
var _replace_cancel_button: Button = null
var _pending_replace_card_id := ""
var _pending_replace_price := 0

var _card_block = null
var _purchase_block = null
var _luck_block = null
var _dice_block = null
var _footer_block = null


func _init() -> void:
	_card_block = CardBlockType.new()
	_card_block.initialize(self)
	_purchase_block = PurchaseBlockType.new()
	_purchase_block.initialize(self)
	_luck_block = LuckBlockType.new()
	_luck_block.initialize(self)
	_dice_block = DiceBlockType.new()
	_dice_block.initialize(self)
	_footer_block = FooterBlockType.new()
	_footer_block.initialize(self)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	theme = JournalThemeType.build_theme()
	# 战斗世界最高 z_index 为 30（伤害数字）；补给页是模态层，必须完整压在它上面。
	z_index = 40
	visible = false
	_build_ui()


func _build_ui() -> void:
	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.016, 0.043, 0.055, 0.78)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dimmer)

	_shell = Control.new()
	_shell.name = "ShopShell"
	_shell.anchor_left = 0.5
	_shell.anchor_top = 0.5
	_shell.anchor_right = 0.5
	_shell.anchor_bottom = 0.5
	_shell.offset_left = -852.0
	_shell.offset_top = -444.0
	_shell.offset_right = 852.0
	_shell.offset_bottom = 444.0
	_shell.pivot_offset = Vector2(852.0, 444.0)
	add_child(_shell)
	resized.connect(_fit_shell_to_viewport)

	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_theme_stylebox_override("panel",
		JournalThemeType.panel_style(JournalThemeType.TEX_PANEL_CREAM, 24.0))
	_shell.add_child(_panel)
	_add_stitch(_shell, JournalThemeType.COLOR_THREAD, 16.0, 30.0, 14.0, 9.0, 2.5)
	_add_tape(_shell, Vector2(-18.0, -16.0), Vector2(190.0, 46.0), -14.0)
	_add_tape(_shell, Vector2(1512.0, -12.0), Vector2(168.0, 42.0), 9.0)

	var outer_margin := MarginContainer.new()
	outer_margin.add_theme_constant_override("margin_left", 22)
	outer_margin.add_theme_constant_override("margin_top", 14)
	outer_margin.add_theme_constant_override("margin_right", 22)
	outer_margin.add_theme_constant_override("margin_bottom", 14)
	_panel.add_child(outer_margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	outer_margin.add_child(column)

	# 精简单行页眉：标题 + 核心槽计数 + 4 大流派简洁徽章（悬停看完整共鸣说明），去掉装饰性副标。
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	column.add_child(header)
	var title := JournalThemeType.make_label("波间补给",
		JournalThemeType.FONT_TITLE, JournalThemeType.COLOR_INK)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)
	_slot_badge = JournalThemeType.make_badge("核心 0 / %d" % TraitsType.MAX_CORE_SLOTS, "mint",
		JournalThemeType.FONT_CAPTION)
	_slot_badge.name = "SlotBadge"
	_slot_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slot_badge_label = _slot_badge.get_child(0) as Label
	header.add_child(_slot_badge)
	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	_synergy_strip = HBoxContainer.new()
	_synergy_strip.name = "ShopSynergyStrip"
	_synergy_strip.add_theme_constant_override("separation", 8)
	_synergy_strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_synergy_strip)

	_luck_block.build_strip(column)

	_dice_block.build_stage(column)

	# 三张手帐词条卡。
	_flow_column = VBoxContainer.new()
	_flow_column.name = "RollFlow"
	_flow_column.add_theme_constant_override("separation", 10)
	_flow_column.visible = false
	column.add_child(_flow_column)
	var card_row := HBoxContainer.new()
	card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	card_row.add_theme_constant_override("separation", 24)
	_flow_column.add_child(card_row)
	_card_nodes.clear()
	for index in range(3):
		var card := _build_card(index)
		card_row.add_child(card)
		_card_nodes.append(card)

	_footer_block.build_footer(_flow_column)
	_build_replace_overlay()
	call_deferred("_fit_shell_to_viewport")


## 125% UI 缩放下逻辑画布为 1536×864，商店整张手帐按比例收进视野而不是裁切。
func _fit_shell_to_viewport() -> void:
	if _shell == null:
		return
	var available := size
	if available.x <= 0.0 or available.y <= 0.0:
		available = get_viewport_rect().size
	available -= Vector2(48.0, 48.0)
	var factor := minf(1.0, minf(available.x / 1704.0, available.y / 888.0))
	_shell.scale = Vector2(maxf(factor, 0.1), maxf(factor, 0.1))


func _build_card(index: int) -> Control:
	return _card_block.build_card(index)


func _render_cards() -> void:
	_card_block.render_cards()


func _refresh_card_states() -> void:
	_card_block.refresh_card_states()


func _make_action_button(text_value: String, kind: String, font_size: int,
		min_width: float) -> Button:
	return _footer_block.make_action_button(text_value, kind, font_size, min_width)


func _style_button(button: Button, kind: String) -> void:
	_card_block.style_button(button, kind)


func _add_stitch(parent: Control, color: Color, inset: float, radius: float,
		dash: float, gap: float, width: float) -> void:
	var stitch := StitchType.new()
	stitch.name = "Stitch"
	stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stitch.stitch_color = color
	stitch.inset = inset
	stitch.corner_radius = radius
	stitch.dash_length = dash
	stitch.gap_length = gap
	stitch.stitch_width = width
	parent.add_child(stitch)


func _add_tape(parent: Control, position_value: Vector2, tape_size: Vector2,
		angle: float) -> void:
	var tape := TapeType.new()
	tape.name = "MintTape"
	tape.position = position_value
	tape.size = tape_size
	tape.rotation_degrees = angle
	parent.add_child(tape)


## 打开商店：掷骰动画 → 出三张卡。
## luck / breakdown 是 T4 加的可选参数：老调用点不传也能开（那行明细自动隐藏）。
## dice_faces 传的是"全部掷出来的骰子"（降序），前 3 颗进结算，多出来的是优势骰。
func open(next_cards: Array, rolled_points: int, dice_faces: Array, result_text: String,
		luck: int = 0, breakdown: Dictionary = {},
		card_provider: Callable = Callable(), stamps: int = 0,
		owned_traits: Array = [], campaign_core_limit: int = 0,
		difficulty: String = "simple") -> void:
	_initial_cards = next_cards.duplicate(true)
	_dice_faces = dice_faces.duplicate()
	_result_text = result_text
	_card_provider = card_provider
	_owned_traits = owned_traits.duplicate()
	_campaign_core_limit = campaign_core_limit
	_difficulty = difficulty
	_rolled_points = rolled_points
	last_leftover_shield = 0
	visible = true
	_luck_block.apply_open(luck, breakdown, dice_faces.size(), stamps)
	_start_roll_flow()


func _start_roll_flow() -> void:
	_animation_generation += 1
	_reroll_count = 0
	_core_bought_this_visit = 0
	_bought.clear()
	_pending_replacements.clear()
	_pending_replace_card_id = ""
	_pending_replace_price = 0
	if _replace_overlay != null:
		_replace_overlay.visible = false
	_committed_any = false
	points = _rolled_points
	if _result_label != null:
		_result_label.text = ""
	if _dice_row != null:
		for child in _dice_row.get_children():
			child.queue_free()
	_dice_nodes.clear()
	cards = _request_cards()
	_flow_column.visible = true
	_render_cards()
	_refresh_slot_and_synergy()
	_refresh_points(false)
	_refresh_reroll()
	_refresh_footer()
	_refresh_hint()
	_play_dice(_dice_faces, _result_text)
	call_deferred("focus_default")


## 打开或刷新商店后把焦点交给第一张可买的卡；全买不起时落到「继续下一波」，保证纯手柄可操作。
func focus_default() -> void:
	if not visible or not is_inside_tree():
		return
	for frame in _card_nodes:
		if frame == null or not is_instance_valid(frame):
			continue
		var buy_button := frame.find_child("Buy", true, false) as Button
		if buy_button != null and not buy_button.disabled and buy_button.is_visible_in_tree():
			buy_button.grab_focus()
			return
	if _continue_button != null and _continue_button.is_visible_in_tree():
		_continue_button.grab_focus()


func reroll_cost() -> int:
	return _purchase_block.reroll_cost()


func _request_cards() -> Array:
	return _purchase_block.request_cards()


func _on_reroll() -> void:
	_purchase_block.on_reroll()


func _refresh_reroll() -> void:
	_footer_block.refresh_reroll()


## 顶部那行明细：本波幸运 72 ｜ 连击 34 (→60) · 高速 (+12) ｜ 优势骰 5 取 3
func _luck_text(luck: int, breakdown: Dictionary, dice_total: int) -> String:
	return _luck_block.luck_text(luck, breakdown, dice_total)


func _play_dice(faces: Array, result_text: String) -> void:
	_dice_block.play_dice(faces, result_text)


func _reveal_cards() -> void:
	_card_block.reveal_cards()


func _face_texture(face: int) -> Texture2D:
	return _dice_block.face_texture(face)


func _on_buy(frame: Control) -> void:
	_purchase_block.on_buy(frame)


func _refresh_footer() -> void:
	_footer_block.refresh_footer()


func _refresh_hint() -> void:
	_footer_block.refresh_hint()


func _commit_purchases() -> int:
	var committed_count := _bought.size()
	for card_id in _bought.keys():
		var cid := String(card_id)
		var price := int(_bought[card_id])
		if _pending_replacements.has(cid):
			var old_id := String(_pending_replacements[cid])
			_apply_local_trait_replace(old_id, cid)
			if TraitsType.is_core_card(cid):
				_core_bought_this_visit += 1
			trait_replaced.emit(old_id, cid, price)
		else:
			if TraitsType.is_core_card(cid):
				_core_bought_this_visit += 1
			if not TraitsType.is_consumable(cid):
				_owned_traits.append(cid)
			card_bought.emit(cid, price)
	if committed_count > 0:
		_committed_any = true
	_bought.clear()
	_pending_replacements.clear()
	_refresh_slot_and_synergy()
	return committed_count


func inherited_stars_for_replace(old_id: String, new_id: String, counts: Dictionary) -> int:
	if not TraitsType.is_repeatable(new_id):
		return 1
	var old_stars := maxi(1, int(counts.get(old_id, 1)))
	return clampi(old_stars, 1, max_trait_stars())


func _apply_local_trait_replace(old_id: String, new_id: String) -> void:
	var old_stars := 0
	var next_list: Array = []
	for value in _owned_traits:
		if String(value) == old_id:
			old_stars += 1
		else:
			next_list.append(value)
	var granted := clampi(old_stars, 1, max_trait_stars()) if TraitsType.is_repeatable(new_id) else 1
	for _i in range(granted):
		next_list.append(new_id)
	_owned_traits = next_list


## 含本轮已暂存词条的即时核心列表，供满槽校验、商店头部计数、共鸣预演与星级继承使用。
func effective_owned_traits() -> Array:
	var result: Array = _owned_traits.duplicate()
	for raw_id in _bought.keys():
		var cid := String(raw_id)
		if _pending_replacements.has(cid):
			var old_id := String(_pending_replacements[cid])
			var old_stars := 0
			var filtered: Array = []
			for value in result:
				if String(value) == old_id:
					old_stars += 1
				else:
					filtered.append(value)
			var granted := clampi(old_stars, 1, max_trait_stars()) if TraitsType.is_repeatable(cid) else 1
			for _i in range(granted):
				filtered.append(cid)
			result = filtered
		elif not TraitsType.is_consumable(cid):
			result.append(cid)
	return result


func core_bought_this_visit() -> int:
	var total := _core_bought_this_visit
	for raw_id in _bought.keys():
		if TraitsType.is_core_card(String(raw_id)):
			total += 1
	return total


func can_buy_more_core() -> bool:
	return _campaign_core_limit <= 0 or core_bought_this_visit() < _campaign_core_limit


func max_core_slots() -> int:
	return TraitsType.max_core_slots_for(_difficulty)


func max_trait_stars() -> int:
	return TraitsType.max_trait_stars_for(_difficulty)


func leftover_shield_bonus() -> int:
	return mini(LEFTOVER_SHIELD_MAX, maxi(0, points) * LEFTOVER_SHIELD_PER_POINT)


func _refresh_slot_and_synergy() -> void:
	var eff := effective_owned_traits()
	var core_unique := TraitsType.unique_core_count(eff)
	var max_slots := max_core_slots()
	if _slot_badge_label != null:
		_slot_badge_label.text = "核心 %d / %d" % [core_unique, max_slots]
	if _slot_badge != null:
		var badge_kind := "coral" if core_unique >= max_slots else "mint"
		_slot_badge.add_theme_stylebox_override("panel", JournalThemeType.badge_style(badge_kind))
	if _synergy_strip == null:
		return
	for child in _synergy_strip.get_children():
		_synergy_strip.remove_child(child)
		child.queue_free()
	var syn_counts := TraitsType.synergy_counts(eff)
	var syn_active := TraitsType.active_synergies(eff)
	for arch in TraitsType.CORE_ARCHETYPE_ORDER:
		var info := TraitsType.archetype_info(arch)
		var cnt := int(syn_counts.get(arch, 0))
		var lvl := int(syn_active.get(arch, 0))
		var kind := "gold" if lvl >= 3 else ("mint" if lvl >= 2 else "cream")
		var stars := " ★★" if lvl >= 3 else (" ★" if lvl >= 2 else "")
		# 商店顶部只保留紧凑数字徽章，完整共鸣文字放进悬停提示与 Tab 构筑页，避免文字墙和省略号截断。
		var text := "%s %d/3%s" % [String(info.get("short", arch)), mini(cnt, 3), stars]
		var pill := JournalThemeType.make_badge(text, kind, JournalThemeType.FONT_CAPTION)
		pill.tooltip_text = "%s (%d/3)\n%s\n%s" % [
			String(info.get("name", arch)), cnt,
			String(info.get("bonus_2", "")), String(info.get("bonus_3", ""))]
		_synergy_strip.add_child(pill)


func _build_replace_overlay() -> void:
	_replace_overlay = Control.new()
	_replace_overlay.name = "SlotReplaceOverlay"
	_replace_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_replace_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_replace_overlay.z_index = 20
	_replace_overlay.visible = false
	_shell.add_child(_replace_overlay)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.05, 0.07, 0.72)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_replace_overlay.add_child(bg)

	var card := PanelContainer.new()
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -530.0
	card.offset_top = -360.0
	card.offset_right = 530.0
	card.offset_bottom = 360.0
	card.add_theme_stylebox_override("panel",
		JournalThemeType.panel_style(JournalThemeType.TEX_PANEL_CREAM, 22.0))
	_replace_overlay.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	card.add_child(vbox)

	_replace_title_label = JournalThemeType.make_label(
		"核心已满 — 花 %d 点选择 1 张旧核心替换" % SLOT_REPLACE_COST,
		JournalThemeType.FONT_HEAD, JournalThemeType.COLOR_INK)
	_replace_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_replace_title_label)
	var replace_sub := JournalThemeType.make_label(
		"可叠星新核心将直接继承被替换旧核心的星级（唯一机制卡为 1★）",
		JournalThemeType.FONT_CAPTION, JournalThemeType.COLOR_MUTED)
	replace_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(replace_sub)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_replace_list = GridContainer.new()
	_replace_list.columns = 2
	_replace_list.add_theme_constant_override("h_separation", 8)
	_replace_list.add_theme_constant_override("v_separation", 6)
	_replace_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_replace_list)

	_replace_cancel_button = JournalThemeType.make_button("取消替换（不花点数）", "cream", JournalThemeType.FONT_BODY)
	_replace_cancel_button.name = "CancelReplace"
	_replace_cancel_button.custom_minimum_size = Vector2(0.0, 48.0)
	_replace_cancel_button.pressed.connect(cancel_replace_overlay)
	vbox.add_child(_replace_cancel_button)


func open_replace_overlay(new_card_id: String, price: int) -> void:
	if _replace_overlay == null:
		return
	_pending_replace_card_id = new_card_id
	_pending_replace_price = price
	var new_card := TraitsType.card_by_id(new_card_id)
	var new_name := String(new_card.get("name", new_card_id))
	var max_slots := max_core_slots()
	var max_stars := max_trait_stars()
	var can_inherit := TraitsType.is_repeatable(new_card_id)
	if _replace_title_label != null:
		var inherit_tag := "可继承星级" if can_inherit else "唯一机制 1★"
		_replace_title_label.text = "核心已满 (%d/%d) — 花 %d 点替换为「%s」（%s）" % [max_slots, max_slots, price, new_name, inherit_tag]
	for child in _replace_list.get_children():
		_replace_list.remove_child(child)
		child.queue_free()
	# 仅允许替换已固化的旧核心（排除本轮刚暂存未提交的卡，以及已被另一张暂存替换占用的旧槽，防链式撤销漏洞）。
	var committed_counts := TraitsType.core_trait_counts(_owned_traits)
	var eff_counts := TraitsType.core_trait_counts(effective_owned_traits())
	var reserved_old := {}
	for raw_old in _pending_replacements.values():
		reserved_old[String(raw_old)] = true
	# 收集当前被其他已持有卡作为前置依赖的词条，避免拆掉前置卡留下废槽。
	var required_by := {}
	for held_id in eff_counts.keys():
		var held_card := TraitsType.card_by_id(String(held_id))
		for req in held_card.get("requires", []):
			var req_id := String(req)
			if not required_by.has(req_id):
				required_by[req_id] = String(held_card.get("name", held_id))
	for raw_id in committed_counts.keys():
		var old_id := String(raw_id)
		if reserved_old.has(old_id):
			continue
		var stars := int(eff_counts.get(old_id, committed_counts[old_id]))
		var old_card := TraitsType.card_by_id(old_id)
		var row := PanelContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_stylebox_override("panel",
			JournalThemeType.panel_style(JournalThemeType.TEX_SLOT_CREAM, 7.0, 16.0))
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		row.add_child(hbox)
		var text_col := VBoxContainer.new()
		text_col.add_theme_constant_override("separation", 1)
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_child(text_col)
		var title := "%s %s" % [String(old_card.get("name", old_id)), "★".repeat(mini(stars, max_stars))]
		text_col.add_child(JournalThemeType.make_label(title, JournalThemeType.FONT_BODY, JournalThemeType.COLOR_INK))
		var desc_lbl := JournalThemeType.make_label(String(old_card.get("desc", "")), JournalThemeType.FONT_CAPTION, JournalThemeType.COLOR_MUTED)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_col.add_child(desc_lbl)
		var granted := inherited_stars_for_replace(old_id, new_card_id, eff_counts)
		var blocked_by := String(required_by.get(old_id, ""))
		var btn_label := "前置被依赖" if blocked_by != "" else ("换入 %d★" % granted if granted > 1 else "替换此槽")
		var pick_btn := JournalThemeType.make_button(btn_label, "cream" if blocked_by != "" else "coral", JournalThemeType.FONT_CAPTION)
		pick_btn.name = "Replace_%s" % old_id
		pick_btn.custom_minimum_size = Vector2(118.0, 42.0)
		pick_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if blocked_by != "":
			pick_btn.disabled = true
			pick_btn.tooltip_text = "「%s」依赖此核心，需先替换依赖卡" % blocked_by
		else:
			pick_btn.pressed.connect(select_replacement_slot.bind(old_id))
		hbox.add_child(pick_btn)
		_replace_list.add_child(row)
	_replace_overlay.visible = true
	if _replace_cancel_button != null:
		_replace_cancel_button.call_deferred("grab_focus")


func select_replacement_slot(old_id: String) -> bool:
	if _pending_replace_card_id == "" or old_id == "":
		return false
	if points < _pending_replace_price:
		cancel_replace_overlay()
		return false
	points -= _pending_replace_price
	_bought[_pending_replace_card_id] = _pending_replace_price
	_pending_replacements[_pending_replace_card_id] = old_id
	_pending_replace_card_id = ""
	_pending_replace_price = 0
	if _replace_overlay != null:
		_replace_overlay.visible = false
	_refresh_slot_and_synergy()
	_refresh_points(true)
	_refresh_reroll()
	_refresh_card_states()
	_refresh_footer()
	_refresh_hint()
	call_deferred("focus_default")
	return true


func cancel_replace_overlay() -> void:
	_pending_replace_card_id = ""
	_pending_replace_price = 0
	if _replace_overlay != null:
		_replace_overlay.visible = false
	call_deferred("focus_default")


func _refresh_points(animate: bool) -> void:
	_purchase_block.refresh_points(animate)


func _set_points_text(value: float) -> void:
	_purchase_block.set_points_text(value)


func _on_continue() -> void:
	if not _flow_column.visible:
		return
	_commit_purchases()
	last_leftover_shield = leftover_shield_bonus()
	_animation_generation += 1
	visible = false
	shop_closed.emit()


## 跳过 = 放弃当前这一批暂存卡并退还暂存点数；之前刷新时已确认的词条保留。
func _on_skip() -> void:
	if not _flow_column.visible:
		return
	for raw_price in _bought.values():
		points += int(raw_price)
	_bought.clear()
	_pending_replacements.clear()
	last_leftover_shield = leftover_shield_bonus()
	if _replace_overlay != null:
		_replace_overlay.visible = false
	_animation_generation += 1
	visible = false
	shop_closed.emit()


## 键盘：1/2/3 暂存或撤销选卡，R 刷新；Enter 优先触发当前聚焦按钮或继续（移除 Space 避免战斗跳键误关商店）。
## 手柄：方向键/左摇杆选卡 + A 确认，Y 刷新，Start 结束购买并继续。Esc 仅用于关闭 8/8 替换弹窗。
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _replace_overlay != null and _replace_overlay.visible:
		if event is InputEventKey:
			var rkey := event as InputEventKey
			if rkey.pressed and not rkey.echo and rkey.keycode == KEY_ESCAPE:
				cancel_replace_overlay()
				get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton:
			var rpad := event as InputEventJoypadButton
			if rpad.pressed and rpad.button_index == JOY_BUTTON_B:
				cancel_replace_overlay()
				get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if not pad.pressed:
			return
		match pad.button_index:
			JOY_BUTTON_Y:
				_on_reroll()
			JOY_BUTTON_START:
				_on_continue()
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_1:
				_buy_index(0)
			KEY_2:
				_buy_index(1)
			KEY_3:
				_buy_index(2)
			KEY_R:
				_on_reroll()
			KEY_ENTER, KEY_KP_ENTER:
				var focused := get_viewport().gui_get_focus_owner()
				if focused is Button and is_ancestor_of(focused):
					return
				_on_continue()
			_:
				return
		get_viewport().set_input_as_handled()


func _buy_index(index: int) -> void:
	if not _flow_column.visible:
		return
	if index < 0 or index >= _card_nodes.size():
		return
	var frame: Control = _card_nodes[index]
	var buy_button: Button = frame.find_child("Buy", true, false)
	if buy_button == null or buy_button.disabled:
		return
	_on_buy(frame)
