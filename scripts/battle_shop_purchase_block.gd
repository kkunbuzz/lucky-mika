class_name ShopPurchaseBlock
extends RefCounted
## 商品交易区块：抽卡入口、选卡暂存 / 原价撤销、刷新下一批（先确认本批）、
## 刷新费用、点数滚动数字。
# 购买信号 card_bought 仍由宿主 _commit_purchases 发出，参数与触发时机不变。

const TraitsType = preload("res://scripts/battle_traits.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func reroll_cost() -> int:
	var cost: int = _host.REROLL_COST
	var reroll_count: int = _host._reroll_count
	return 0 if reroll_count == 0 else cost


func request_cards() -> Array:
	var provider: Callable = _host._card_provider
	if provider.is_valid():
		var provided = provider.call()
		if provided is Array:
			return provided
	var initial_cards: Array = _host._initial_cards
	return initial_cards.duplicate(true)


func on_reroll() -> void:
	if not _host._flow_column.visible:
		return
	var cost: int = reroll_cost()
	var points: int = _host.points
	if points < cost:
		_host._hint_label.text = "点数不足，无法刷新下一批"
		return
	# 刷新就是把这一批的选择落袋为安：先应用已选卡，再用剩余点数开下一批。
	var committed_count: int = _host._commit_purchases()
	_host.points -= cost
	_host._reroll_count += 1
	_host.cards = request_cards()
	_host._render_cards()
	_host._refresh_slot_and_synergy()
	_host._refresh_points(true)
	_host._refresh_reroll()
	_host._refresh_footer()
	_host._reveal_cards()
	if committed_count > 0:
		_host._hint_label.text = "已确认 %d 张并刷新 · 剩余点数可继续购买 · R / 刷新按钮开下一批" % committed_count
	else:
		_host._hint_label.text = "已刷新 · 按 1 / 2 / 3 选卡 · R / 刷新按钮开下一批"


## 选卡 = 暂存，不立刻生效。再次点击同一张卡会原价退款并撤销。
func on_buy(frame: Control) -> void:
	if not _host._flow_column.visible:
		return
	var card_nodes: Array = _host._card_nodes
	var cards: Array = _host.cards
	var index: int = card_nodes.find(frame)
	if index < 0 or index >= cards.size():
		return
	var card: Dictionary = cards[index]
	var card_id := String(card.get("id", ""))
	var price := int(card.get("price", 0))
	var bought: Dictionary = _host._bought
	var pending_replacements: Dictionary = _host._pending_replacements
	if bought.has(card_id):
		_host.points += int(bought[card_id])
		bought.erase(card_id)
		pending_replacements.erase(card_id)
		# 若撤销本轮新购核心后不再满槽，级联撤销并退还依赖满槽开启的 1 点替换，杜绝 1 点白嫖高价卡。
		var max_slots_after: int = _host.max_core_slots() if _host.has_method("max_core_slots") else TraitsType.MAX_CORE_SLOTS
		if not pending_replacements.is_empty():
			var still_full: bool = TraitsType.unique_core_count(_host.effective_owned_traits()) >= max_slots_after
			if not still_full:
				for rep_id in pending_replacements.keys().duplicate():
					var rid := String(rep_id)
					if bought.has(rid):
						_host.points += int(bought[rid])
						bought.erase(rid)
					pending_replacements.erase(rid)
		_host._refresh_slot_and_synergy()
		_host._refresh_points(true)
		_host._refresh_reroll()
		_host._refresh_card_states()
		_host._refresh_footer()
		_host._refresh_hint()
		return
	var is_core: bool = TraitsType.is_core_card(card_id)
	if is_core and not bool(_host.can_buy_more_core()):
		_host._hint_label.text = "本轮限购 %d 张核心 · 仍可购买补给或点击继续" % int(_host._campaign_core_limit)
		return
	var eff: Array = _host.effective_owned_traits()
	var eff_counts: Dictionary = TraitsType.core_trait_counts(eff)
	var max_slots: int = _host.max_core_slots() if _host.has_method("max_core_slots") else TraitsType.MAX_CORE_SLOTS
	var max_stars: int = _host.max_trait_stars() if _host.has_method("max_trait_stars") else TraitsType.MAX_TRAIT_STARS
	if is_core:
		var cur_stars: int = int(eff_counts.get(card_id, 0))
		if cur_stars >= max_stars or (cur_stars >= 1 and not TraitsType.is_repeatable(card_id)):
			_host._hint_label.text = "该核心已达星级上限（%d★）" % max_stars
			return
	var replace_needed: bool = is_core and not eff_counts.has(card_id) and eff_counts.size() >= max_slots
	# 满槽换卡按 SLOT_REPLACE_COST（2 点）计价，不再按新卡原价卡住构筑转型。
	var effective_price: int = int(_host.SLOT_REPLACE_COST) if replace_needed else price
	var points: int = _host.points
	if points < effective_price:
		_host._hint_label.text = "点数不足 · 可撤销其他已选卡或直接继续"
		return
	if replace_needed:
		# 核心栏位已满：打开替换弹窗，让玩家选 1 张旧核心花 SLOT_REPLACE_COST 点替换或取消，不先扣点。
		_host.open_replace_overlay(card_id, effective_price)
		return
	_host.points -= effective_price
	bought[card_id] = effective_price
	_host._refresh_slot_and_synergy()
	_host._refresh_points(true)
	_host._refresh_reroll()
	_host._refresh_card_states()
	_host._refresh_footer()
	_host._refresh_hint()


func refresh_points(animate: bool) -> void:
	var points_label: Label = _host._points_label
	if points_label == null:
		return
	var points_tween: Tween = _host._points_tween
	if points_tween != null and points_tween.is_valid():
		points_tween.kill()
	var points: int = _host.points
	if not animate:
		_host._points_value = points
		points_label.text = "点数 %d" % points
		return
	# 数字滚动：选卡/撤销时数字跳一下，别只是默默变少。
	var from_value: int = _host._points_value
	var to_value: int = points
	_host._points_value = to_value
	var tween: Tween = _host.create_tween()
	_host._points_tween = tween
	tween.tween_method(Callable(_host, "_set_points_text"), from_value, float(to_value), 0.35) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func set_points_text(value: float) -> void:
	var points_label: Label = _host._points_label
	if is_instance_valid(points_label):
		points_label.text = "点数 %d" % int(round(value))
