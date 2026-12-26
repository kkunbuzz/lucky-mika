extends SceneTree
## Gate 2 Challenger 回归测试：锁定 R1 蓄力输入吞键与 R2 满槽(8/8)核心替换不可达缺陷。

const BattleType = preload("res://scripts/realtime_battle.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_charge_held_during_dash_and_attack()
	_test_shop_8_slot_replacement_reachable_in_pool()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_charge_held_during_dash_and_attack() -> void:
	var battle := BattleType.new()
	battle.size = Vector2(1280.0, 720.0)
	root.add_child(battle)
	await process_frame
	battle.block_wave_clear = true
	battle.use_input_override = true
	battle.input_override = Vector2.ZERO
	battle._clear_field()
	battle._spawn_hero()
	var hero := battle.main_hero()
	hero.position = Vector2(500.0, battle.lane_y(1))

	# 1. 翻滚期间按下并持续按住 R（蓄力），翻滚结束后应自动进入蓄力而非吞键。
	hero._charge_cooldown = 0.0
	hero._dash_cooldown = 0.0
	hero.dash(Vector2.RIGHT)
	var r_down := InputEventKey.new()
	r_down.keycode = SettingsType.key_code("charge")
	r_down.pressed = true
	r_down.echo = false
	battle._unhandled_input(r_down)
	for _i in range(15):
		battle._process(0.016)
	_check(not hero.is_dashing(), "翻滚在 0.24s 后正常结束")
	_check(hero.is_charging(), "翻滚期间按下并按住 R，翻滚结束后立即衔接蓄力冲击")

	# 2. 普攻出招/收招期间按下并持续按住 R，收招结束后应自动衔接蓄力。
	hero._cancel_charge()
	hero._charge_cooldown = 0.0
	hero.attack_input()
	battle._unhandled_input(r_down)
	for _i in range(40):
		battle._process(0.016)
	_check(hero.attack_state == "", "普攻段正常收招结束")
	_check(hero.is_charging(), "普攻期间按下并按住 R，收招结束后立即衔接蓄力冲击")

	# 清理状态
	var r_up := InputEventKey.new()
	r_up.keycode = SettingsType.key_code("charge")
	r_up.pressed = false
	battle._unhandled_input(r_up)
	battle.queue_free()
	await process_frame


func _test_shop_8_slot_replacement_reachable_in_pool() -> void:
	# 持有 8 个不同核心槽位（含非满星/不可重复核心）时，正式商店抽卡仍应有机会出现未持有的新核心，
	# 否则 battle_shop 的 8/8 槽位替换弹窗在正常战役流程中永远不可达。
	var owned_8 := [
		"melee_damage", "max_hp", "move_speed", "dash_cooldown",
		"melee_crit", "crit_damage", "cleave", "lucky_six",
	]
	var saw_unowned_core := false
	for _i in range(40):
		var cards := TraitsType.pick_shop_cards(owned_8, 3, 1.0)
		for card in cards:
			var cid := String((card as Dictionary).get("id", ""))
			if TraitsType.is_core_card(cid) and not owned_8.has(cid):
				saw_unowned_core = true
				break
		if saw_unowned_core:
			break
	_check(saw_unowned_core, "8/8 满核心槽位时商店抽卡仍可出现未持有核心以触发槽位替换")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
