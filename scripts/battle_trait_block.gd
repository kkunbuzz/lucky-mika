class_name BattleTraitBlock
extends RefCounted
## 词条与回复：应用词条卡（含召唤词条）、从存档恢复整套构筑、进商店的固定回复、词条列刷新。
#
# 控制器保留同名薄委托（main_v2 / 商店 / 白盒测试接口不变）。host 不做强类型，避免类引用环；
# host 方法/属性返回 Variant，派生局部量一律显式标类型，不用 := 推断。

const TraitsType = preload("res://scripts/battle_traits.gd")

var _host = null


func initialize(host) -> void:
	_host = host


## 应用一张词条卡。返回是否成功。即时补给/本波召唤不污染核心构筑列表。
func apply_trait(card_id: String) -> bool:
	if card_id.begins_with("summon_"):
		_host.summon(card_id.substr(7))
		_sync_hero_synergies()
		_host._refresh_trait_label()
		return true
	var hero = _host.main_hero()
	if hero == null or not hero.apply_trait(card_id):
		return false
	if not TraitsType.is_consumable(card_id):
		_host.owned_traits.append(card_id)
	if card_id == "pet_bond":
		# 立即同步当前场上已存在的召唤伙伴数值，不等下一波生效。
		for unit in _host.heroes:
			if unit == null or not is_instance_valid(unit) or unit == hero:
				continue
			unit.atk_melee = maxi(1, roundi(float(unit.atk_melee) * 1.30))
			unit.move_speed = float(unit.move_speed) * 1.15
	_sync_hero_synergies()
	_host._refresh_trait_label()
	_host._log_event("获得词条：%s" % card_id, BattleConfig.COLOR_SUCCESS)
	return true


## 核心满槽替换：移出旧词条全部堆叠，可叠星新词条直接继承旧槽星级（受难度星级上限封顶），再重建主角属性。
func replace_trait(old_id: String, new_id: String) -> bool:
	var hero = _host.main_hero()
	if hero == null or new_id == "" or TraitsType.is_consumable(new_id):
		return false
	var old_stars := 0
	var next_traits: Array[String] = []
	for value in _host.owned_traits:
		var tid := String(value)
		if tid == old_id:
			old_stars += 1
		else:
			next_traits.append(tid)
	# 后端强校验：被替换的旧核心必须真实存在，杜绝越过核心槽上限或空槽 1 点换卡。
	if old_stars <= 0:
		return false
	var max_stars := TraitsType.max_trait_stars_for(String(_host.difficulty))
	var granted_stars := clampi(old_stars, 1, max_stars) if TraitsType.is_repeatable(new_id) else 1
	for _i in range(granted_stars):
		next_traits.append(new_id)
	_host.owned_traits = next_traits
	hero.rebuild_traits(_host.owned_traits)
	_sync_hero_synergies()
	_host._refresh_trait_label()
	_host._log_event("替换核心词条：%s (%d★) → %s (%d★)" % [old_id, maxi(1, old_stars), new_id, granted_stars], BattleConfig.COLOR_SUCCESS)
	return true


## 从持久存档恢复整套构筑。换关/失败重打时由 main_v2 调用。
func restore_persistent_traits(trait_ids: Array) -> void:
	_host.owned_traits.clear()
	for value in trait_ids:
		var tid := String(value)
		# 兼容旧存档里遗留的一次性补给卡：不跨关重放回血/召唤。
		if TraitsType.is_consumable(tid):
			continue
		_host.apply_trait(tid)
	_sync_hero_synergies()
	_host._refresh_trait_label()


func _sync_hero_synergies() -> void:
	var hero = _host.main_hero()
	if hero != null and is_instance_valid(hero):
		hero.synergy_levels = TraitsType.active_synergies(_host.owned_traits)


## 进商店的固定回复（15%）。
func heal_percent(ratio: float) -> void:
	for hero in _host.heroes:
		if not is_instance_valid(hero) or not hero.is_alive:
			continue
		hero.apply_heal(int(round(float(hero.max_hp) * ratio)))


## 词条列只显示图标（docs/025 §3.1），名字在商店里看。
func refresh_trait_label() -> void:
	if _host._hud == null:
		return
	_host._hud.set_traits(_host.owned_traits)
