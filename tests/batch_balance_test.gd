extends SceneTree
## 经济构筑与普通模式难度专项测试（E1、E2、替换 2 点、D1 遥测、D2/D3 后期数值）。
#
# 跑法：
#   godot --headless --script res://tests/batch_balance_test.gd

const TraitsType = preload("res://scripts/battle_traits.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const TelemetryType = preload("res://scripts/playtest_telemetry.gd")

var checks := 0
var failures := 0
var _host: Node


func _init() -> void:
	_host = Node.new()
	_host.name = "BalanceTestRoot"
	get_root().add_child(_host)
	call_deferred("_run")


func _run() -> void:
	_test_d2_d3_minion_scaling()
	_test_e1_shop_max_one_replace_card()
	await _test_e2_and_replace_cost_two()
	_test_d1_local_telemetry()
	_host.queue_free()
	await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _expect(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)


func _expect_near(actual: float, expected: float, eps: float, msg: String) -> void:
	_expect(absf(actual - expected) <= eps, "%s (got %.4f, expected %.4f)" % [msg, actual, expected])


func _test_d2_d3_minion_scaling() -> void:
	# D2 + 分段强化：L1~L4 ×1.30，L5~L10 ×1.40（叠加 L1~L3 HP +5%/关、ATK +2.5%/关；L4+ HP +6.5%/关、ATK +5.0%/关）
	_expect_near(RosterType.minion_hp_multiplier_for_level(1, "simple"), 2.6 * 1.000 * 1.30, 0.001, "L1 simple HP mult")
	_expect_near(RosterType.minion_hp_multiplier_for_level(2, "simple"), 2.6 * 1.050 * 1.30, 0.001, "L2 simple HP mult")
	_expect_near(RosterType.minion_hp_multiplier_for_level(3, "simple"), 2.6 * 1.100 * 1.30, 0.001, "L3 simple HP mult")
	_expect_near(RosterType.minion_atk_multiplier_for_level(1, "simple"), 1.000 * 1.30, 0.001, "L1 simple ATK mult")
	_expect_near(RosterType.minion_atk_multiplier_for_level(2, "simple"), 1.025 * 1.30, 0.001, "L2 simple ATK mult")
	_expect_near(RosterType.minion_atk_multiplier_for_level(3, "simple"), 1.050 * 1.30, 0.001, "L3 simple ATK mult")

	# D2: 第 4 关（×1.30）与第 10 关（×1.40）普通模式成长
	_expect_near(RosterType.minion_hp_multiplier_for_level(4, "simple"), 2.6 * 1.165 * 1.30, 0.001, "L4 simple HP mult")
	_expect_near(RosterType.minion_hp_multiplier_for_level(10, "simple"), 2.6 * 1.555 * 1.40, 0.001, "L10 simple HP mult")
	_expect_near(RosterType.minion_atk_multiplier_for_level(4, "simple"), 1.100 * 1.30, 0.001, "L4 simple ATK mult")
	_expect_near(RosterType.minion_atk_multiplier_for_level(10, "simple"), 1.400 * 1.40, 0.001, "L10 simple ATK mult")

	# D2: 困难模式同步享受分段强化（×1.40），冷却 1.0×，并在单位工厂叠加自身 1.6× HP / 1.35× ATK
	_expect_near(RosterType.minion_hp_multiplier_for_level(10, "hard"), 2.6 * 1.45 * 1.40, 0.001, "L10 hard HP mult")
	_expect_near(RosterType.minion_atk_multiplier_for_level(10, "hard"), 1.225 * 1.40, 0.001, "L10 hard ATK mult")
	_expect_near(RosterType.minion_cooldown_multiplier_for_level(10, "hard"), 1.000, 0.001, "L10 hard CD mult unchanged")

	# D3: 第 6 关起普通小兵出手间隔缩短，最低 0.85×；Boss 固定节奏不动
	_expect_near(RosterType.minion_cooldown_multiplier_for_level(5, "simple"), 1.000, 0.001, "L5 simple CD mult")
	_expect_near(RosterType.minion_cooldown_multiplier_for_level(6, "simple"), 0.975, 0.001, "L6 simple CD mult")
	_expect_near(RosterType.minion_cooldown_multiplier_for_level(9, "simple"), 0.900, 0.001, "L9 simple CD mult")
	_expect_near(RosterType.minion_cooldown_multiplier_for_level(10, "simple"), 0.875, 0.001, "L10 simple CD mult")
	_expect_near(RosterType.minion_cooldown_multiplier_for_level(20, "simple"), 0.850, 0.001, "L20 simple CD floor")

	var minion_l9: Dictionary = RosterType.apply_minion_level_scale(RosterType.unit("enemy_worker"), 9, "simple")
	var base_worker: Dictionary = RosterType.unit("enemy_worker")
	_expect_near(float(minion_l9["cooldown"]), float(base_worker["cooldown"]) * 0.900, 0.001, "L9 worker cooldown scaled by 0.90")

	var boss_l9: Dictionary = RosterType.apply_minion_level_scale(RosterType.unit("boss99"), 9, "simple")
	var base_boss99: Dictionary = RosterType.unit("boss99")
	_expect(int(boss_l9["hp"]) == int(base_boss99["hp"]), "Boss99 HP untouched by minion scaling")
	_expect(int(boss_l9["atk"]) == int(base_boss99["atk"]), "Boss99 ATK untouched by minion scaling")
	_expect_near(float(boss_l9["cooldown"]), float(base_boss99["cooldown"]), 0.001, "Boss99 cooldown untouched")


func _test_e1_shop_max_one_replace_card() -> void:
	for diff in ["simple", "hard"]:
		var max_slots: int = TraitsType.max_core_slots_for(diff)
		var max_stars: int = TraitsType.max_trait_stars_for(diff)
		var core_ids: Array[String] = []
		for card in TraitsType.get_pool():
			var cid := String(card.get("id", ""))
			if TraitsType.is_core_card(cid):
				core_ids.append(cid)
		# 场景：全部核心槽已满且全部满星（最极端后期）
		var owned_maxed: Array = []
		for i in range(max_slots):
			for _s in range(max_stars):
				owned_maxed.append(core_ids[i])
		var owned_set := {}
		for i in range(max_slots):
			owned_set[core_ids[i]] = true

		var max_replaces_seen := 0
		var min_non_replace_seen := 99
		for _t in range(400):
			var batch: Array = TraitsType.pick_shop_cards(owned_maxed, 3, 0.75, diff)
			_expect(batch.size() == 3, "E1 full maxed %s batch size == 3" % diff)
			var seen := {}
			var replaces := 0
			for card in batch:
				var cid := String(card.get("id", ""))
				_expect(not seen.has(cid), "E1 unique card ID in batch (%s)" % cid)
				seen[cid] = true
				if TraitsType.is_core_card(cid) and not owned_set.has(cid):
					replaces += 1
			max_replaces_seen = maxi(max_replaces_seen, replaces)
			min_non_replace_seen = mini(min_non_replace_seen, batch.size() - replaces)
		_expect(max_replaces_seen <= 1, "E1 %s maxed: at most 1 replace card (got %d)" % [diff, max_replaces_seen])
		_expect(min_non_replace_seen >= 2, "E1 %s maxed: >= 2 non-replace cards (got %d)" % [diff, min_non_replace_seen])


func _test_e2_and_replace_cost_two() -> void:
	_expect(ShopType.SLOT_REPLACE_COST == 2, "SLOT_REPLACE_COST == 2")

	var shop: Control = ShopType.new()
	_host.add_child(shop)
	await process_frame

	var core_ids: Array[String] = []
	for card in TraitsType.get_pool():
		var cid := String(card.get("id", ""))
		if TraitsType.is_core_card(cid):
			core_ids.append(cid)
	var owned_maxed: Array = []
	for i in range(TraitsType.MAX_CORE_SLOTS_SIMPLE):
		for _s in range(TraitsType.MAX_TRAIT_STARS_SIMPLE):
			owned_maxed.append(core_ids[i])

	var provider := func() -> Array:
		return TraitsType.pick_shop_cards(owned_maxed, 3, 0.8, "simple")
	shop.open([], 12, [6, 5, 4], "测试", 60, {}, provider, 0, owned_maxed, 0, "simple")
	await process_frame
	_expect(shop._hint_label != null and shop._hint_label.text == "可升星的词条都满星了，这一批只剩替换与补给",
		"E2 hint displayed when all core cards maxed (got: %s)" % (shop._hint_label.text if shop._hint_label != null else "null"))
	shop.queue_free()
	await process_frame


func _test_d1_local_telemetry() -> void:
	var test_path := "user://test_playtest_stats_tmp.json"
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

	var entry := TelemetryType.build_entry(
		6, "simple", true, 94.567, 45, 135, 180,
		["melee_damage", "melee_damage", "dash_shield", "heal"], false)
	_expect(int(entry["level"]) == 6, "D1 entry level")
	_expect(String(entry["difficulty"]) == "simple", "D1 entry difficulty")
	_expect_near(float(entry["clear_time"]), 94.57, 0.01, "D1 entry clear_time")
	_expect(int(entry["damage_taken"]) == 45, "D1 entry damage_taken")
	_expect_near(float(entry["damage_taken_pct"]), 25.0, 0.1, "D1 entry damage_taken_pct")
	_expect_near(float(entry["ending_hp_ratio"]), 0.75, 0.01, "D1 entry ending_hp_ratio")
	_expect(int(entry["core_card_count"]) == 2, "D1 entry core_card_count ignores heal")
	_expect_near(float(entry["avg_core_stars"]), 1.5, 0.01, "D1 entry avg_core_stars")

	var ok := TelemetryType.append_entry(entry, test_path)
	_expect(ok, "D1 append_entry succeeded")
	var loaded := TelemetryType.load_entries(test_path)
	_expect(loaded.size() == 1 and int(loaded[0]["level"]) == 6, "D1 load_entries persisted entry")

	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
