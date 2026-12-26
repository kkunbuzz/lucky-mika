extends SceneTree
## 召唤物跟班系统（032 后续）：0.55 缩小、跟班槽位、280 牵绳、归位与自动补位。

const BattleType = preload("res://scripts/realtime_battle.gd")

const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_specs()
	_test_slots_and_scale()
	_test_leash_targeting()
	_test_return_to_slot()
	_test_engage_within_leash()
	_test_slot_backfill()
	print("SUMMON FOLLOW TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _new_battle():
	var battle = BattleType.new()
	battle.size = Vector2(1600.0, 720.0)
	root.add_child(battle)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	# 冻结自动波次，测试自己控制敌人。
	battle.wave_spawn_index = battle._current_wave.size()
	battle.block_wave_clear = true
	return battle


func _test_specs() -> void:
	for key in ["cat", "dog", "shark"]:
		var spec: Dictionary = BattleConfig.SUMMON_SPECS[key]
		_check(is_equal_approx(float(spec.get("scale", 0.0)), 0.55),
			"%s 视觉缩放为 0.55" % key)
		_check(is_equal_approx(float(spec.get("leash", 0.0)), BattleConfig.SUMMON_LEASH),
			"%s 牵绳统一为 %d" % [key, BattleConfig.SUMMON_LEASH])


func _test_slots_and_scale() -> void:
	var battle = _new_battle()
	var mika = battle.main_hero()
	for key in ["cat", "dog", "shark"]:
		battle.summon(key)
	_check(battle._active_summons().size() == 3, "三只召唤物同时在场")
	var summons := battle._active_summons()
	for index in range(3):
		var unit = summons[index]
		_check(unit.follow_slot == index, "召唤物 %s 拿到槽位 %d" % [unit.hero_key, index])
		var dx: float = unit.slot_target.x - mika.position.x
		_check(absf(dx) <= 64.0, "槽位 %d 在米卡身边 ±64px" % index)
		_check(BattleConfig.BATTLE_LANE_Y.has(unit.slot_target.y), "槽位 %d 落在离散带上" % index)
		_check(unit.position.distance_to(unit.slot_target) <= 1.0, "召唤出生即落在自己的槽位")
		var sprite_scale: float = unit.actor.sprite.scale.x
		_check(sprite_scale > 0.40 and sprite_scale < 0.70,
			"%s 实际渲染缩放约 0.55（透视后 %.2f）" % [unit.hero_key, sprite_scale])
	battle.queue_free()


func _test_leash_targeting() -> void:
	var battle = _new_battle()
	battle.summon("dog")
	var dog = battle._active_summons()[0]
	# 牵绳外的敌人：不选目标。
	var far_enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": 0.0, "side": 1.0})
	far_enemy.position = battle.main_hero().position + Vector2(900.0, 0.0)
	battle._process(FRAME)
	_check(dog.current_target == null, "280px 牵绳外的敌人不会被选为目标")
	# 牵绳内的敌人：立刻选中。
	var near_enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": 0.0, "side": 1.0})
	near_enemy.position = battle.main_hero().position + Vector2(160.0, 0.0)
	battle._process(FRAME)
	_check(dog.current_target == near_enemy, "牵绳内的敌人被选为目标")
	battle.queue_free()


func _test_return_to_slot() -> void:
	var battle = _new_battle()
	battle.summon("shark")
	var shark = battle._active_summons()[0]
	shark.position = shark.slot_target + Vector2(260.0, 30.0)
	var before: float = shark.position.distance_to(shark.slot_target)
	for _frame in range(60):
		battle._process(FRAME)
	var after: float = shark.position.distance_to(shark.slot_target)
	_check(after < before - 40.0, "无目标时召唤物走回跟班槽位")
	_check(after <= 6.0, "归位后停在槽位死区内不抖动")
	battle.queue_free()


func _test_engage_within_leash() -> void:
	var battle = _new_battle()
	battle.summon("shark")
	var shark = battle._active_summons()[0]
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": 0.0, "side": 1.0})
	# 牵绳内、攻击距离外：召唤物应主动贴近而不是守槽。
	enemy.position = battle.main_hero().position + Vector2(220.0, 0.0)
	var start_x: float = shark.position.x
	for _frame in range(30):
		battle._process(FRAME)
	_check(shark.position.x > start_x + 5.0, "牵绳内的敌人会主动前压接敌")
	_check(shark.current_target == enemy, "接敌过程中目标不丢失")
	battle.queue_free()


func _test_slot_backfill() -> void:
	var battle = _new_battle()
	battle.summon("cat")
	battle.summon("dog")
	battle.summon("shark")
	var dog: Node = null
	for unit in battle._active_summons():
		if unit.hero_key == "dog":
			dog = unit
	_check(dog != null and dog.follow_slot == 1, "哈士奇初始占 1 号槽")
	dog.lifetime = 0.01
	for _frame in range(3):
		battle._process(FRAME)
	await process_frame
	battle._feedback.prune_invalid_units()
	var remaining := battle._active_summons()
	_check(remaining.size() == 2, "到期后只剩两只召唤物")
	_check(remaining[0].follow_slot == 0 and remaining[1].follow_slot == 1,
		"存活召唤物自动补位，槽位连续不留空")
	battle.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	push_error("FAIL: " + label)
