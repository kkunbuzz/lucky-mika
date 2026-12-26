extends SceneTree
## 纯近战词条池：23 张卡与统一护盾系统的无头回归。

const BattleType = preload("res://scripts/realtime_battle.gd")

const GREEN_IDS: Array[String] = [
	"move_speed", "dash_cooldown", "max_hp", "heal",
	"summon_dog", "summon_shark", "summon_cat",
	"melee_damage", "aerial_followup", "dash_attack", "charge_shot",
]

const RISK_IDS: Array[String] = [
	"melee_reach", "melee_knockback", "melee_speed", "lifesteal",
	"dash_slash_power", "cleave", "combo_finisher",
	"heavy_damage", "melee_crit", "crit_damage",
	"dash_shield", "kill_shield",
]

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_green_cards()
	_test_shared_shield()
	_test_summon_auras()
	_test_kill_integration()
	_test_risk_cards_apply()
	_test_melee_risk_cards()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_green_cards() -> void:
	var battle = _new_battle()
	var hero = battle.main_hero()
	var move_before := float(hero.move_speed)
	var dash_before := float(hero.dash_cooldown_total())
	var max_hp_before := int(hero.max_hp)
	var melee_before := int(hero.atk_melee)

	for card_id in GREEN_IDS:
		_check(battle.apply_trait(card_id), "绿卡能应用：%s" % card_id)

	_check(float(hero.move_speed) > move_before, "移动速度生效")
	_check(float(hero._dash_cooldown_base) < dash_before, "翻滚冷却缩短")
	_check(int(hero.max_hp) == max_hp_before + 12, "最大生命 +12")
	_check(battle.has_active_summon("dog"), "哈士奇已在场")
	_check(battle.has_active_summon("shark"), "鲨鲨已在场")
	_check(battle.has_active_summon("cat"), "橘猫已在场")
	_check(int(hero.atk_melee) == melee_before + 1, "斩击伤害只加近战")
	_check(hero.has_aerial_followup and hero.has_dash_attack, "两张招式卡已解锁")
	_check(hero.has_charge_shot and hero.has_charge_shot_upgrade, "蓄能增幅卡已生效")
	battle.queue_free()


func _test_shared_shield() -> void:
	var battle = _new_battle()
	var hero = battle.main_hero()
	_check(battle.apply_trait("dash_shield"), "翻滚护盾卡能应用")
	_check(hero.dash(Vector2.RIGHT), "翻滚触发护盾")
	_check(hero.shield_total() == 8, "翻滚获得 8 护盾")
	hero._tick_dash(1.0)
	_check(not hero.is_invulnerable, "测试时先结束翻滚无敌")
	var hp_before := int(hero.hp)
	hero.take_damage(4)
	_check(int(hero.hp) == hp_before and hero.shield_total() == 4,
		"护盾先吸收伤害，生命不掉")
	hero.take_damage(6)
	_check(int(hero.hp) == hp_before - 2 and hero.shield_total() == 0,
		"打穿护盾后只扣剩余伤害")

	hero.grant_shield(20, 20, 6.0, "summon_cat")
	_check(hero.shield_total() == 20, "猫盾一次给满 20")
	hero._tick_shield(5.9)
	_check(hero.shield_total() == 20, "猫盾 6 秒内有效")
	hero._tick_shield(0.2)
	_check(hero.shield_total() == 0, "猫盾 6 秒后消失")
	battle.queue_free()


func _test_summon_auras() -> void:
	var battle = _new_battle()
	var hero = battle.main_hero()
	_check(battle.apply_trait("summon_dog"), "狗光环卡能应用")
	_check(battle.apply_trait("summon_cat"), "猫盾卡能应用")
	_check(is_equal_approx(hero.dash_cooldown_total(), hero._dash_cooldown_base * 0.80),
		"狗让翻滚冷却 -20%")
	_check(is_equal_approx(battle._cat_shield_timer, 6.4), "狗同时缩短猫盾刷新到 6.4 秒")
	battle._tick_summon_auras(6.5)
	_check(hero.shield_total() == 20, "橘猫周期到了会给米卡 20 盾")

	_check(battle.apply_trait("summon_shark"), "鲨鲨光环卡能应用")
	_check(is_equal_approx(hero._attack_interval(), hero.attack_cooldown / 1.20),
		"鲨鲨让攻速 +20%")
	_check(is_equal_approx(hero._knockback_multiplier(), 1.40),
		"鲨鲨击退倍率占位 1.4")
	battle.queue_free()


func _test_kill_integration() -> void:
	var battle = _new_battle()
	var hero = battle.main_hero()
	_check(battle.apply_trait("kill_shield"), "击杀护盾卡能应用")
	var enemy = battle._spawn_enemy({"key": "enemy_worker"})
	battle._on_enemy_died(enemy)
	_check(hero.shield_total() == 10, "击杀获得 10 护盾")
	for _index in range(4):
		battle._on_enemy_died(enemy)
	_check(hero.shield_total() == 45, "击杀盾封顶 45")
	battle.queue_free()


func _test_risk_cards_apply() -> void:
	var battle = _new_battle()
	var hero = battle.main_hero()
	for card_id in RISK_IDS:
		_check(battle.apply_trait(card_id), "黄/红卡能应用：%s" % card_id)
	_check(is_equal_approx(hero.melee_reach_bonus, 9.0), "攻击范围 +9px")
	_check(is_equal_approx(hero.melee_knockback_scale, 1.22), "击退倍率 +22%")
	_check(is_equal_approx(hero.melee_attack_speed_scale, 1.07), "连段攻速 +7%")
	_check(hero.has_lifesteal, "命中回复已解锁")
	_check(is_equal_approx(hero.dash_slash_damage_scale, 1.35), "冲刺斩伤害 ×1.35")
	_check(hero.has_cleave and is_equal_approx(hero.attack_depth(), 104.0),
		"扇形斩把纵深判定从 46 扩到 104")
	_check(hero.has_combo_finisher, "三段终结已解锁")
	_check(battle.owned_traits.size() == RISK_IDS.size(), "12 张风险/一次性卡都记入构筑")
	battle.queue_free()


func _test_melee_risk_cards() -> void:
	var reach_battle = _new_battle()
	var reach_hero = reach_battle.main_hero()
	reach_battle.apply_trait("melee_reach")
	var reach_enemy = _spawn_test_enemy(reach_battle, reach_hero.position + Vector2(152.0, 0.0))
	_check(reach_hero._in_melee_reach(reach_enemy), "范围卡真的伸到了 152px 外的目标")
	reach_battle.queue_free()

	var speed_battle = _new_battle()
	var speed_hero = speed_battle.main_hero()
	speed_battle.apply_trait("melee_speed")
	var base_startup := float(speed_hero.moves[0].startup)
	speed_hero.force_next_combo_variant(speed_hero.COMBO_VARIANT_A)
	speed_hero._start_attack_segment(1)
	_check(is_equal_approx(float(speed_hero._attack_phase), base_startup / 1.07),
		"攻速卡按比例缩短起手阶段")
	speed_battle.queue_free()

	var hit_battle = _new_battle()
	var hit_hero = hit_battle.main_hero()
	hit_battle.apply_trait("melee_knockback")
	hit_battle.apply_trait("lifesteal")
	hit_hero.hp = 100
	var hit_enemy = _spawn_test_enemy(hit_battle, hit_hero.position + Vector2(110.0, 0.0), 200)
	hit_hero._attack_move = hit_hero.moves[0]
	hit_hero._attack_uses_combo = true
	hit_hero.combo_index = 1
	hit_hero._deal_melee_hit(hit_enemy)
	_check(is_equal_approx(hit_enemy.knockback_vel.x, 34.16), "击退卡把 28 初速推成 34.16")
	_check(int(hit_hero.hp) == 102, "每次命中回复 2 生命")
	hit_hero._deal_melee_hit(hit_enemy)
	_check(int(hit_hero.hp) == 102, "1.6 秒内不会重复吸血")
	hit_hero._lifesteal_cooldown = 0.0
	hit_hero._deal_melee_hit(hit_enemy)
	_check(int(hit_hero.hp) == 104, "冷却结束后可以再次吸血")
	hit_battle.queue_free()

	var cleave_battle = _new_battle()
	var cleave_hero = cleave_battle.main_hero()
	cleave_battle.apply_trait("cleave")
	var middle_x: float = cleave_hero.position.x + 120.0
	var cleave_one = _spawn_test_enemy(cleave_battle, Vector2(middle_x, -52.0), 100)
	var cleave_two = _spawn_test_enemy(cleave_battle, Vector2(middle_x, 0.0), 100)
	var cleave_three = _spawn_test_enemy(cleave_battle, Vector2(middle_x, 44.0), 100)
	cleave_hero._attack_move = cleave_hero.moves[0]
	cleave_hero._attack_hit_ids.clear()
	cleave_hero._scan_attack_hits()
	_check(int(cleave_one.hp) == 86 and int(cleave_two.hp) == 86 and int(cleave_three.hp) == 86,
		"一次扇形斩扫到三条纵向带的敌人")
	cleave_battle.queue_free()

	var finisher_battle = _new_battle()
	var finisher_hero = finisher_battle.main_hero()
	finisher_battle.apply_trait("combo_finisher")
	var finisher_enemy = _spawn_test_enemy(finisher_battle,
		finisher_hero.position + Vector2(110.0, 0.0), 200)
	finisher_hero._attack_move = finisher_hero.moves[2]
	finisher_hero._attack_uses_combo = true
	finisher_hero.combo_index = 3
	finisher_hero._deal_melee_hit(finisher_enemy)
	_check(int(finisher_enemy.hp) == 171, "三段终结让第三段从 22 伤害变成 29")
	finisher_battle.queue_free()

	var dash_battle = _new_battle()
	var dash_hero = dash_battle.main_hero()
	dash_battle.apply_trait("dash_slash_power")
	var dash_enemy = _spawn_test_enemy(dash_battle,
		dash_hero.position + Vector2(110.0, 0.0), 200)
	dash_hero._attack_move = dash_hero._dash_move
	dash_hero._attack_uses_combo = false
	dash_hero._deal_melee_hit(dash_enemy)
	_check(int(dash_enemy.hp) == 174, "冲刺斩强化把基础 20 伤害提到 26")
	dash_battle.queue_free()

	# 8 张扩充新卡的真实战斗实效校验。
	var ext_battle = _new_battle()
	var ext_hero = ext_battle.main_hero()
	var fb_cd_before := float(ext_hero.throw_cooldown_total())
	_check(ext_battle.apply_trait("fireball_power"), "炽热火球卡能应用")
	_check(float(ext_hero.throw_cooldown_total()) < fb_cd_before and is_equal_approx(float(ext_hero.fireball_damage_scale), 1.25),
		"炽热火球缩短火球冷却并提升 25% 伤害")
	_check(ext_battle.apply_trait("charge_power"), "聚能核心卡能应用")
	_check(is_equal_approx(float(ext_hero.charge_damage_scale), 1.25) and float(ext_hero._skill_director._charge_time()) < 1.2,
		"聚能核心加快蓄力速度并提升蓄力伤害")
	_check(ext_battle.apply_trait("armor_plating"), "软垫护甲卡能应用")
	var hp_armor := int(ext_hero.hp)
	ext_hero.take_damage(5)
	_check(int(ext_hero.hp) == hp_armor - 4, "软垫护甲减伤 1 点（5 → 4）")
	ext_hero.take_damage(1)
	_check(int(ext_hero.hp) == hp_armor - 5, "软垫护甲最低保留 1 点伤害不免疫")
	_check(ext_battle.apply_trait("pet_bond"), "伙伴羁绊卡能应用")
	var pet = ext_battle.summon("shark")
	_check(int(pet.atk_melee) > int(BattleConfig.SUMMON_SPECS["shark"]["atk"]) and float(pet.move_speed) > float(BattleConfig.SUMMON_SPECS["shark"]["speed"]),
		"伙伴羁绊真实提升召唤物攻击与移速")
	_check(ext_battle.apply_trait("air_mastery"), "滞空轻羽卡能应用")
	var air_target = _spawn_test_enemy(ext_battle, ext_hero.position + Vector2(100.0, 0.0), 200)
	air_target.air_height = 50.0
	ext_hero._attack_move = ext_hero.moves[0]
	ext_hero._attack_uses_combo = true
	ext_hero.combo_index = 1
	ext_hero._deal_melee_hit(air_target)
	_check(int(air_target.hp) == 200 - roundi(14.0 * 1.18), "滞空轻羽对浮空目标增伤 +18%")
	_check(ext_battle.apply_trait("combo_surge"), "越战越勇卡能应用")
	ext_battle._luck.combo = 30
	var ground_target = _spawn_test_enemy(ext_battle, ext_hero.position + Vector2(100.0, 0.0), 200)
	ext_hero._deal_melee_hit(ground_target)
	_check(int(ground_target.hp) == 200 - roundi(14.0 * 1.12), "越战越勇 30 连击增伤 +12%")
	_check(ext_battle.apply_trait("lucky_hand"), "幸运加注卡能应用")
	var lucky_bd: Dictionary = ext_battle.luck_breakdown()
	_check(int(lucky_bd.get("trait_luck_bonus", 0)) == 8 and int(lucky_bd.get("luck", 0)) >= 8,
		"幸运加注波末幸运保底 +8")
	var owned_before_tonic: int = ext_battle.owned_traits.size()
	_check(ext_battle.apply_trait("wave_shield_tonic"), "糖霜护盾即时补给卡能应用")
	_check(ext_hero.shield_total() >= 25 and ext_battle.owned_traits.size() == owned_before_tonic,
		"糖霜护盾立即加盾且不占用核心槽")
	ext_battle.queue_free()


func _spawn_test_enemy(battle, position: Vector2, hp: int = 100, current_hp: int = -1):
	var enemy = battle._spawn_enemy({"key": "enemy_worker"})
	enemy.position = position
	enemy.max_hp = hp
	enemy.hp = hp if current_hp < 0 else current_hp
	enemy.actor.set_hp(enemy.hp, enemy.max_hp)
	return enemy


func _new_battle():
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	return battle


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
