extends SceneTree
## 二期补充回归：蓄力输入/结算/冷却，以及卡池前置与重复位节奏。

const BattleType = preload("res://scripts/realtime_battle.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_charge_input_and_damage()
	_test_repeat_slot_rhythm()
	_test_shark_combo_speed()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_charge_input_and_damage() -> void:
	var battle = _new_battle()
	var hero = battle.main_hero()
	_check(BattleConfig.PAD_CHARGE == JOY_BUTTON_LEFT_SHOULDER, "手柄蓄力绑定 LB")
	_check(hero.has_charge_shot, "蓄力冲击开局自带解锁")
	_check(not hero.has_charge_shot_upgrade, "蓄能增幅卡默认未购买")

	var worker = _set_test_hp(battle._spawn_enemy({"key": "enemy_worker"}), 200)
	var boss = _set_test_hp(battle._spawn_enemy({"key": "boss_tv"}), 200)

	# LB 按下开始，提前松开取消，不触发伤害也不进冷却。
	_send_pad(battle, JOY_BUTTON_LEFT_SHOULDER, true)
	_check(hero.is_charging(), "LB 按下开始蓄力")
	_check(hero.actor.sprite.animation == "cast", "蓄力播放 cast 动作")
	_send_pad(battle, JOY_BUTTON_LEFT_SHOULDER, false)
	_check(not hero.is_charging(), "LB 松开取消蓄力")
	_check(hero.actor.sprite.animation != "cast", "松手立刻退出 cast 动作")
	_check(is_zero_approx(hero.charge_cooldown_left()), "取消蓄力不进入冷却")
	_check(int(worker.hp) == 200 and int(boss.hp) == 200, "取消蓄力不造成伤害")

	# R 按住到蓄满（1.2s），自动释放；伤害随 atk_melee × 2.5 缩放（Boss 0.6×）。
	var base_normal: int = maxi(BattleConfig.CHARGE_SHOT_DAMAGE, roundi(float(hero.atk_melee) * 2.5))
	var base_boss: int = maxi(BattleConfig.CHARGE_SHOT_BOSS_DAMAGE, roundi(float(base_normal) * 0.6))
	_send_key(battle, SettingsType.key_code("charge"), true)
	_check(hero.is_charging(), "R 按下开始蓄力")
	hero.tick(hero.CHARGE_TIME + 0.01)
	_send_key(battle, SettingsType.key_code("charge"), false)
	_check(int(worker.hp) == 200 - base_normal, "自带蓄力对普通敌人造成 %d" % base_normal)
	_check(int(boss.hp) == 200 - base_boss, "自带蓄力对 Boss 造成 %d" % base_boss)
	_check(is_equal_approx(hero.charge_cooldown_left(), hero.CHARGE_COOLDOWN),
		"无狗时冷却 12 秒")
	_check(is_equal_approx(battle._feedback.trauma, float(BattleConfig.FX_LARGE["trauma"])),
		"蓄力释放触发 large 震屏反馈")
	_check(is_equal_approx(battle.hit_stop_left(), BattleConfig.HIT_STOP_HEAVY),
		"蓄力释放触发重停顿")

	# 狗在场时一次释放按 12×0.8=9.6 秒进冷却；购买蓄能增幅后蓄力时间降至 0.75s 且伤害 ×3.5。
	hero._charge_cooldown = 0.0
	_check(battle.apply_trait("charge_shot"), "蓄能增幅卡可强化蓄力冲击")
	_check(hero.has_charge_shot_upgrade, "购买蓄能增幅后激活强化标记")
	_check(battle.apply_trait("summon_dog"), "哈士奇能召唤到场")
	_check(is_equal_approx(hero.charge_cooldown_total(), 9.6), "狗光环把蓄力冷却降到 9.6")
	_check(battle.begin_charge_shot(), "狗在场时蓄力可用")
	hero.tick(0.76)
	var upg_normal: int = maxi(BattleConfig.CHARGE_SHOT_DAMAGE, roundi(float(hero.atk_melee) * 3.5))
	var upg_boss: int = maxi(BattleConfig.CHARGE_SHOT_BOSS_DAMAGE, roundi(float(upg_normal) * 0.6))
	_check(is_equal_approx(hero.charge_cooldown_left(), 9.6), "强化蓄力在 0.75s 释放并进入 9.6 秒冷却")
	_check(int(worker.hp) == 200 - base_normal - upg_normal and int(boss.hp) == 200 - base_boss - upg_boss,
		"强化蓄力按 ×3.5 伤害全场结算")
	battle.queue_free()


func _test_repeat_slot_rhythm() -> void:
	var pool_size := TraitsType.pool().size()
	var initial_ids := _card_ids(TraitsType.pick_cards([], pool_size, 0.5))
	_check(not initial_ids.has("dash_slash_power"), "没有冲刺斩时不进冲刺斩伤害卡")
	_check(not initial_ids.has("crit_damage"), "没有暴击率时不进暴击伤害卡")

	var dash_ids := _card_ids(TraitsType.pick_cards(["dash_attack"], pool_size, 0.5))
	_check(dash_ids.has("dash_slash_power"), "拥有冲刺斩后开放冲刺斩伤害卡")
	_check(not dash_ids.has("crit_damage"), "单独拥有冲刺斩不会开放暴击伤害卡")

	var crit_ids := _card_ids(TraitsType.pick_cards(["melee_crit"], pool_size, 0.5))
	_check(crit_ids.has("crit_damage"), "拥有近战暴击率后开放暴击伤害卡")

	var five := [
		"move_speed", "dash_cooldown", "max_hp", "heal", "summon_dog",
	]
	var six := five + ["summon_shark"]
	var twelve := six + [
		"summon_cat", "melee_damage", "melee_reach", "melee_knockback",
		"melee_speed", "heavy_damage",
	]
	_check(TraitsType.repeat_slot_count(five, 3) == 0, "5 种卡时没有重复位")
	_check(TraitsType.repeat_slot_count(six, 3) == 1, "6 种卡时开放 1 个重复位")
	_check(TraitsType.repeat_slot_count(twelve, 3) == 2, "12 种卡时开放 2 个重复位")

	for _round in range(12):
		_check(_owned_in_batch(TraitsType.pick_cards(five, 3, 0.5), five) == 0,
			"5 种卡时三格全是新卡")
		_check(_owned_in_batch(TraitsType.pick_cards(six, 3, 0.5), six) == 1,
			"6 种卡时保留恰好 1 个重复位")
		_check(_owned_in_batch(TraitsType.pick_cards(twelve, 3, 0.5), twelve) == 2,
			"12 种卡时保留恰好 2 个重复位")
		_check(_batch_ids_unique(TraitsType.pick_cards(twelve, 3, 0.5)),
			"同一批次不会出现重复 ID")


func _test_shark_combo_speed() -> void:
	var battle = _new_battle()
	var hero = battle.main_hero()
	_check(battle.apply_trait("summon_shark"), "鲨鲨光环卡能应用")
	_check(battle.apply_trait("melee_speed"), "连段攻速卡能应用")
	var scale: float = hero._effective_melee_speed_scale()
	_check(is_equal_approx(scale, 1.07 * 1.20), "鲨鲨与连段攻速乘算为 1.284")
	var first = hero.moves[0]
	_check(is_equal_approx(hero._move_time(float(first.startup)), float(first.startup) / scale),
		"起手阶段同步加速")
	_check(is_equal_approx(hero._move_time(float(first.active)), float(first.active) / scale),
		"判定阶段同步加速")
	_check(is_equal_approx(hero._move_time(float(first.recovery)), float(first.recovery) / scale),
		"收招阶段同步加速")
	_check(is_equal_approx(hero._attack_interval(), hero.attack_cooldown / scale),
		"自动攻击间隔同步加速")
	hero.force_next_combo_variant(hero.COMBO_VARIANT_A)
	hero._start_attack_segment(1)
	_check(is_equal_approx(float(hero._attack_phase), float(first.startup) / scale),
		"实战首段起手确实按加速后的时长运行")
	battle.queue_free()


func _new_battle():
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	return battle


func _set_test_hp(enemy, hp: int):
	enemy.max_hp = hp
	enemy.hp = hp
	enemy.actor.set_hp(hp, hp)
	return enemy


func _send_pad(battle, button: int, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	battle._unhandled_input(event)


func _send_key(battle, keycode: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = pressed
	battle._unhandled_input(event)


func _card_ids(cards: Array) -> Dictionary:
	var ids := {}
	for card in cards:
		ids[String(card.get("id", ""))] = true
	return ids


func _owned_in_batch(cards: Array, owned: Array) -> int:
	var count := 0
	for card in cards:
		if owned.has(String(card.get("id", ""))):
			count += 1
	return count


func _batch_ids_unique(cards: Array) -> bool:
	return _card_ids(cards).size() == cards.size()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
