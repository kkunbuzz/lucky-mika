extends SceneTree
## 15 张原唯一核心词条升星改造专项测试：
## 1) ★1 数值与改动前严格一致；
## 2) ★2/★3/★5 成长符合 STAR_SCALING；
## 3) trait_stars / star_of / rebuild_traits 正确保存与清零；
## 4) 满槽替换继承星级（受难度上限约束）；
## 5) 满槽商店把已持有新可叠星卡归入升级卡候选。
#
# 跑法：
#   godot --headless --script res://tests/batch_star_upgrade_test.gd

const TraitsType = preload("res://scripts/battle_traits.gd")
const AllyType = preload("res://scripts/battle_ally.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")

const NEWLY_REPEATABLE := [
	"dash_shield", "kill_shield", "lifesteal", "combo_finisher", "dash_attack",
	"aerial_followup", "dodge_luck_drop", "stance_flush", "lucky_six", "charge_shot",
	"cleave", "domino_blast", "air_slam_wave", "fireball_ricochet", "dodge_reset_heavy",
]

var checks := 0
var failures := 0
var _host: Node


func _init() -> void:
	_host = Node.new()
	_host.name = "StarUpgradeTestRoot"
	get_root().add_child(_host)
	call_deferred("_run")


func _run() -> void:
	_test_pool_flags()
	_test_all_15_star_scaling_formulas()
	await _test_hero_star_tracking_and_runtime_effects()
	await _test_full_slot_replace_inheritance_and_shop_upgrades()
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


func _test_pool_flags() -> void:
	for cid in NEWLY_REPEATABLE:
		_expect(TraitsType.is_repeatable(cid), "%s is repeatable" % cid)
		_expect(not TraitsType.is_consumable(cid), "%s is not consumable" % cid)
		_expect(TraitsType.is_core_card(cid), "%s is core card" % cid)


func _test_all_15_star_scaling_formulas() -> void:
	# 1. dash_shield: ★1=8/8, ★2=11/11, ★5=20/20
	_expect(TraitsType.dash_shield_values(1) == {"amount": 8, "cap": 8}, "dash_shield ★1")
	_expect(TraitsType.dash_shield_values(2) == {"amount": 11, "cap": 11}, "dash_shield ★2")
	_expect(TraitsType.dash_shield_values(5) == {"amount": 20, "cap": 20}, "dash_shield ★5")

	# 2. kill_shield: ★1=10/45, ★3=14/65, ★5=18/85
	_expect(TraitsType.kill_shield_values(1) == {"amount": 10, "cap": 45}, "kill_shield ★1")
	_expect(TraitsType.kill_shield_values(3) == {"amount": 14, "cap": 65}, "kill_shield ★3")
	_expect(TraitsType.kill_shield_values(5) == {"amount": 18, "cap": 85}, "kill_shield ★5")

	# 3. lifesteal: ★1=2 / 1.60s, ★5=6 / 1.60*0.92^4
	var ls1 := TraitsType.lifesteal_values(1)
	var ls5 := TraitsType.lifesteal_values(5)
	_expect(int(ls1["heal"]) == 2, "lifesteal ★1 heal")
	_expect_near(float(ls1["interval"]), 1.60, 0.001, "lifesteal ★1 interval")
	_expect(int(ls5["heal"]) == 6, "lifesteal ★5 heal")
	_expect_near(float(ls5["interval"]), 1.60 * pow(0.92, 4.0), 0.001, "lifesteal ★5 interval")

	# 4. combo_finisher: ★1=1.30, ★3=1.54, ★5=1.78
	_expect_near(TraitsType.combo_finisher_mult(1), 1.30, 0.001, "combo_finisher ★1")
	_expect_near(TraitsType.combo_finisher_mult(3), 1.54, 0.001, "combo_finisher ★3")
	_expect_near(TraitsType.combo_finisher_mult(5), 1.78, 0.001, "combo_finisher ★5")

	# 5. dash_attack: ★1=1.40 (ratio 1.0), ★5=1.88
	_expect_near(TraitsType.dash_attack_mult(1), 1.40, 0.001, "dash_attack ★1")
	_expect_near(TraitsType.dash_attack_star_ratio(1), 1.00, 0.001, "dash_attack ★1 ratio")
	_expect_near(TraitsType.dash_attack_mult(5), 1.88, 0.001, "dash_attack ★5")

	# 6. aerial_followup: ★1=1.30, ★3=1.50, ★5=1.70
	_expect_near(TraitsType.aerial_followup_mult(1), 1.30, 0.001, "aerial_followup ★1")
	_expect_near(TraitsType.aerial_followup_mult(3), 1.50, 0.001, "aerial_followup ★3")
	_expect_near(TraitsType.aerial_followup_mult(5), 1.70, 0.001, "aerial_followup ★5")

	# 7. dodge_luck_drop: ★1=8/2.0s, ★5=20/4.0s
	var dld1 := TraitsType.dodge_luck_drop_values(1)
	var dld5 := TraitsType.dodge_luck_drop_values(5)
	_expect(int(dld1["heal"]) == 8 and absf(float(dld1["cd_reduce"]) - 2.0) <= 0.001, "dodge_luck_drop ★1")
	_expect(int(dld5["heal"]) == 20 and absf(float(dld5["cd_reduce"]) - 4.0) <= 0.001, "dodge_luck_drop ★5")

	# 8. stance_flush: ★1=2.5s / 85px, ★5=2.5*0.88^4 / 117px
	var sf1 := TraitsType.stance_flush_values(1)
	var sf5 := TraitsType.stance_flush_values(5)
	_expect_near(float(sf1["cooldown"]), 2.50, 0.001, "stance_flush ★1 cd")
	_expect_near(float(sf1["radius"]), 85.0, 0.001, "stance_flush ★1 radius")
	_expect_near(float(sf5["cooldown"]), 2.50 * pow(0.88, 4.0), 0.001, "stance_flush ★5 cd")
	_expect_near(float(sf5["radius"]), 117.0, 0.001, "stance_flush ★5 radius")

	# 9. lucky_six: 6, 5, 5, 4, 4
	_expect(TraitsType.lucky_six_hits_required(1) == 6, "lucky_six ★1 == 6")
	_expect(TraitsType.lucky_six_hits_required(2) == 5, "lucky_six ★2 == 5")
	_expect(TraitsType.lucky_six_hits_required(3) == 5, "lucky_six ★3 == 5")
	_expect(TraitsType.lucky_six_hits_required(4) == 4, "lucky_six ★4 == 4")
	_expect(TraitsType.lucky_six_hits_required(5) == 4, "lucky_six ★5 == 4")

	# 10. charge_shot: ★1=3.5 / 0.75s, ★5=4.7 / 0.59s
	var cs1 := TraitsType.charge_shot_values(1)
	var cs5 := TraitsType.charge_shot_values(5)
	_expect_near(float(cs1["mult"]), 3.50, 0.001, "charge_shot ★1 mult")
	_expect_near(float(cs1["charge_time"]), 0.75, 0.001, "charge_shot ★1 time")
	_expect_near(float(cs5["mult"]), 4.70, 0.001, "charge_shot ★5 mult")
	_expect_near(float(cs5["charge_time"]), 0.59, 0.001, "charge_shot ★5 time")

	# 11. cleave: ★1=58px, ★5=92.8px
	_expect_near(TraitsType.cleave_depth_bonus(1), 58.0, 0.001, "cleave ★1")
	_expect_near(TraitsType.cleave_depth_bonus(5), 58.0 * 1.60, 0.001, "cleave ★5")

	# 12. domino_blast: ★1=110px (stacked 155px), ★5=150px
	_expect_near(TraitsType.domino_blast_radius(1, false), 110.0, 0.001, "domino_blast ★1")
	_expect_near(TraitsType.domino_blast_radius(1, true), 155.0, 0.001, "domino_blast ★1 stacked")
	_expect_near(TraitsType.domino_blast_radius(5, false), 150.0, 0.001, "domino_blast ★5")

	# 13. air_slam_wave: ★1=155px / 1.0×, ★5=203px / 1.4×
	var asw1 := TraitsType.air_slam_wave_values(1)
	var asw5 := TraitsType.air_slam_wave_values(5)
	_expect_near(float(asw1["radius"]), 155.0, 0.001, "air_slam_wave ★1 radius")
	_expect_near(float(asw1["dmg_mult"]), 1.0, 0.001, "air_slam_wave ★1 dmg_mult")
	_expect_near(float(asw5["radius"]), 203.0, 0.001, "air_slam_wave ★5 radius")
	_expect_near(float(asw5["dmg_mult"]), 1.4, 0.001, "air_slam_wave ★5 dmg_mult")

	# 14. fireball_ricochet: ★1=2/340, ★3=3/380, ★5=4/420
	var fr1 := TraitsType.fireball_ricochet_values(1)
	var fr3 := TraitsType.fireball_ricochet_values(3)
	var fr5 := TraitsType.fireball_ricochet_values(5)
	_expect(int(fr1["extra_targets"]) == 2 and absf(float(fr1["range"]) - 340.0) <= 0.001, "fireball_ricochet ★1")
	_expect(int(fr3["extra_targets"]) == 3 and absf(float(fr3["range"]) - 380.0) <= 0.001, "fireball_ricochet ★3")
	_expect(int(fr5["extra_targets"]) == 4 and absf(float(fr5["range"]) - 420.0) <= 0.001, "fireball_ricochet ★5")

	# 15. dodge_reset_heavy: ★1=1.0, ★2=1.15, ★5=1.60, duration=3.0s
	_expect_near(TraitsType.dodge_reset_heavy_buff_duration(), 3.0, 0.001, "dodge_reset_heavy duration")
	_expect_near(TraitsType.dodge_reset_heavy_damage_mult(1), 1.00, 0.001, "dodge_reset_heavy ★1")
	_expect_near(TraitsType.dodge_reset_heavy_damage_mult(2), 1.15, 0.001, "dodge_reset_heavy ★2")
	_expect_near(TraitsType.dodge_reset_heavy_damage_mult(5), 1.60, 0.001, "dodge_reset_heavy ★5")


func _test_hero_star_tracking_and_runtime_effects() -> void:
	var hero := AllyType.new()
	_host.add_child(hero)
	hero.setup(BattleConfig.HERO_SPEC)
	await process_frame

	_expect(hero.star_of("dash_shield") == 0, "unowned dash_shield star_of == 0")
	hero.apply_trait("dash_shield")
	_expect(hero.has_dash_shield and hero.star_of("dash_shield") == 1, "dash_shield ★1 tracked")
	hero.dash(Vector2.RIGHT)
	_expect(int(hero.shield) == 8, "dash_shield ★1 grants 8 shield")

	# 升到 ★3 并验证 rebuild_traits 不丢失不翻倍（不与另一张 guardian 卡同场，避免触发守护 2 件 +30% 护盾共鸣）
	hero.apply_trait("dash_shield")
	hero.apply_trait("dash_shield")
	_expect(hero.star_of("dash_shield") == 3, "dash_shield ★3 tracked")
	hero.rebuild_traits(["dash_shield", "dash_shield", "dash_shield", "cleave", "cleave"])
	_expect(hero.star_of("dash_shield") == 3, "rebuild_traits preserves dash_shield ★3")
	_expect(hero.star_of("cleave") == 2, "rebuild_traits preserves cleave ★2")
	_expect(hero.star_of("kill_shield") == 0, "rebuild_traits keeps unowned at 0")

	hero._dash_time = 0.0
	hero._dash_cooldown = 0.0
	hero.shield = 0
	hero.dash(Vector2.RIGHT)
	_expect(int(hero.shield) == 14, "dash_shield ★3 grants 14 shield")

	# cleave ★2 depth == ATTACK_DEPTH (46) + 58 * 1.15 (66.7)
	_expect_near(hero.attack_depth(), 46.0 + 58.0 * 1.15, 0.01, "cleave ★2 attack_depth")

	# charge_shot ★5 charge_time == 0.59
	hero.rebuild_traits(["charge_shot", "charge_shot", "charge_shot", "charge_shot", "charge_shot"])
	_expect(hero.star_of("charge_shot") == 5, "rebuild_traits preserves charge_shot ★5")
	_expect_near(hero._skill_director._charge_time(), 0.59, 0.001, "charge_shot ★5 charge_time")

	hero.queue_free()
	await process_frame


func _test_full_slot_replace_inheritance_and_shop_upgrades() -> void:
	var battle := BattleType.new()
	_host.add_child(battle)
	battle.set_level(1)
	battle.difficulty = "simple"
	battle.restart()
	await process_frame

	# 填满 12 个核心槽，其中 melee_damage 为 4★
	var fill_ids := [
		"melee_damage", "melee_damage", "melee_damage", "melee_damage",
		"move_speed", "dash_cooldown", "max_hp", "melee_reach",
		"melee_knockback", "melee_speed", "heavy_damage", "melee_crit",
		"fireball_power", "charge_power", "armor_plating",
	]
	for tid in fill_ids:
		battle.apply_trait(tid)
	# 用新可叠星卡 dash_shield 替换 4★ melee_damage → 继承 4★
	var replaced := battle.replace_trait("melee_damage", "dash_shield")
	_expect(replaced, "replace_trait succeeds for newly repeatable dash_shield")
	_expect(TraitsType.star_rank("dash_shield", battle.owned_traits, "simple") == 4,
		"dash_shield inherits 4★ on replace in simple mode")
	_expect(battle.main_hero().star_of("dash_shield") == 4,
		"hero.star_of(dash_shield) == 4 after replace")

	# 满槽商店会把未满星的 dash_shield 纳入升级卡候选
	var saw_dash_shield_upgrade := false
	for _i in range(120):
		var batch: Array = TraitsType.pick_shop_cards(battle.owned_traits, 3, 0.7, "simple")
		for card in batch:
			if String(card.get("id", "")) == "dash_shield":
				saw_dash_shield_upgrade = true
				break
		if saw_dash_shield_upgrade:
			break
	_expect(saw_dash_shield_upgrade, "full-slot shop offers owned dash_shield as upgrade card")

	battle.queue_free()
	await process_frame
