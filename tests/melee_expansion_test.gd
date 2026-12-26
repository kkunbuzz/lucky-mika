extends SceneTree
## 二期近战机制：独立重击 + 近战暴击。
#
# 跑法：
#   godot --headless --script res://tests/melee_expansion_test.gd

const BattleType = preload("res://scripts/realtime_battle.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const FRAME := 1.0 / 60.0

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_heavy_input_and_cooldown()
	_test_heavy_preserves_combo()
	_test_heavy_damage_and_card()
	_test_melee_crit_and_mark()
	_test_card_pool()
	print("MELEE EXPANSION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _make_battle():
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	return battle


func _test_heavy_input_and_cooldown() -> void:
	var battle = _make_battle()
	var hero = battle.main_hero()
	_check(hero.heavy_ready(), "重击开局可用")
	_check(battle.heavy_attack(), "RB/L 能触发重击")
	_check(String(hero._attack_move.id) == hero.MOVE_HEAVY, "重击使用独立招式资源")
	_check(is_equal_approx(hero.heavy_cooldown_left(), hero.HEAVY_COOLDOWN), "重击冷却 4 秒")
	_check(not hero.heavy_ready(), "出招后进入冷却")
	_check(not battle.heavy_attack(), "出招中不能重复触发重击")
	_run_attack_out(hero)
	hero.tick(hero.HEAVY_COOLDOWN)
	_check(hero.heavy_ready(), "冷却走完恢复重击")
	battle.queue_free()


func _test_heavy_preserves_combo() -> void:
	var battle = _make_battle()
	var hero = battle.main_hero()
	hero.force_next_combo_variant(hero.COMBO_VARIANT_A)
	hero.attack_input()
	_check(hero.combo_index == 1, "先进入普通连招第一段")
	hero._end_attack_segment()
	var combo_before := int(hero.combo_index)
	var timer_before := float(hero.combo_timer)
	_check(battle.heavy_attack(), "连招窗口里可以插入重击")
	_check(int(hero.combo_index) == combo_before, "重击不吞普通连招段数")
	_check(is_equal_approx(float(hero.combo_timer), timer_before), "重击期间保留连招窗口")
	hero._end_attack_segment()
	hero.attack_input()
	_check(hero.combo_index == 2, "重击结束仍能接普通第二段")
	battle.queue_free()


func _test_heavy_damage_and_card() -> void:
	var battle = _make_battle()
	var hero = battle.main_hero()
	hero.crit_chance_melee = 0.0
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	enemy.position = hero.position + Vector2(110.0, 0.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	hero.current_target = enemy
	var hp_before := int(enemy.hp)
	_check(battle.heavy_attack(), "重击对近处目标出手")
	hero.tick(0.36)
	var expected := int(round(float(hero.atk_melee) * 2.2))
	_check(int(enemy.hp) == hp_before - expected, "基础重击伤害 = 攻击 × 2.2")
	_check(enemy.hitstun >= 0.32, "重击命中使用重硬直")
	_check(is_equal_approx(battle._feedback.trauma, float(BattleConfig.FX_MEDIUM["trauma"])),
		"重击命中触发 medium 震屏反馈")
	_check(is_equal_approx(battle.hit_stop_left(), BattleConfig.HIT_STOP_HEAVY),
		"重击命中触发重停顿")
	_check(_field_has_fx_kind(battle.field, "shockwave"), "重击命中生成独立地面冲击环")
	_check(battle.apply_trait("heavy_damage"), "重击伤害卡能应用")
	_check(is_equal_approx(float(hero.heavy_damage_scale), 1.20), "重击伤害 +20%")
	hero._end_attack_segment()
	hero._heavy_cooldown = 0.0
	hp_before = int(enemy.hp)
	_check(battle.heavy_attack(), "重击伤害卡生效后能再次重击")
	hero.tick(0.36)
	expected = int(round(float(hero.atk_melee) * 2.2 * 1.20))
	_check(int(enemy.hp) == hp_before - expected, "重击伤害卡按 1.20 倍实际结算")
	battle.queue_free()


func _test_melee_crit_and_mark() -> void:
	var battle = _make_battle()
	var hero = battle.main_hero()
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	enemy.position = hero.position + Vector2(110.0, 0.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	hero.current_target = enemy
	_check(battle.apply_trait("melee_crit"), "近战暴击卡能应用")
	_check(is_equal_approx(float(hero.crit_chance_melee), 0.12), "一张暴击卡给 12% 概率")
	_check(is_equal_approx(float(hero.melee_crit_multiplier), 2.0), "基础暴击倍率为 ×2")
	var chance_only_expected := 1.0 + float(hero.crit_chance_melee) * (float(hero.melee_crit_multiplier) - 1.0)
	_check(is_equal_approx(chance_only_expected, 1.12), "仅暴击率卡的平均伤害倍率为 ×1.12")
	_check(battle.apply_trait("crit_damage"), "暴击伤害卡能应用")
	_check(is_equal_approx(float(hero.melee_crit_multiplier), 2.3), "暴击伤害加法叠加至 ×2.3")
	var combined_expected := 1.0 + float(hero.crit_chance_melee) * (float(hero.melee_crit_multiplier) - 1.0)
	_check(is_equal_approx(combined_expected, 1.156), "暴击率 + 暴击伤害的平均伤害倍率为 ×1.156")
	hero.crit_chance_melee = 1.0
	var hp_before := int(enemy.hp)
	hero._start_attack_segment(1, true)
	hero.tick(0.07)
	var expected := int(round(float(hero.atk_melee) * 2.3))
	_check(int(enemy.hp) == hp_before - expected, "必暴击时首段伤害 ×2.3")
	_check(battle._feedback.crit_hits.has(enemy.get_instance_id()), "暴击命中已标记给伤害数字")
	_check(_field_has_fx_kind(battle.field, "critical_shockwave"), "暴击命中生成金色专属冲击环")
	_check(battle._feedback.trauma > float(BattleConfig.FX_SMALL["trauma"]), "暴击命中额外增加震屏反馈")
	battle.queue_free()


func _test_card_pool() -> void:
	var ids := ["heavy_damage", "melee_crit", "crit_damage"]
	for card_id in ids:
		_check(not TraitsType.card_by_id(card_id).is_empty(), "卡池包含 %s" % card_id)
		_check(TraitsType.is_repeatable(card_id), "数值型新卡可补位：%s" % card_id)
	var melee_crit_card: Dictionary = TraitsType.card_by_id("melee_crit")
	var crit_damage_card: Dictionary = TraitsType.card_by_id("crit_damage")
	_check(int(melee_crit_card.get("price", 0)) == 4, "暴击率卡 4 点")
	_check(int(melee_crit_card.get("tier", 0)) == TraitsType.TIER_MID, "暴击率卡为 T2")
	_check(int(crit_damage_card.get("price", 0)) == 5, "暴击伤害卡 5 点")
	_check(int(crit_damage_card.get("tier", 0)) == TraitsType.TIER_RICH, "暴击伤害卡为 T3")
	_check(TraitsType.pool().size() == 38, "卡池扩到 38 张")


func _run_attack_out(hero) -> void:
	for _index in range(120):
		hero.tick(FRAME)
		if hero.attack_state == "":
			return


func _field_has_fx_kind(field: Node, kind: String) -> bool:
	for child in field.get_children():
		if child is Line2D and String(child.get_meta("fx_kind", "")) == kind:
			return true
	return false


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
