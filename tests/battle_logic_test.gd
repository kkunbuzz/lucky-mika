extends SceneTree
## P1 抽出的纯逻辑：攻击名额池 / 幸运结算 / 波次编排。
#
# 跑法：
#   godot --headless --script res://tests/battle_logic_test.gd

const SlotsType = preload("res://scripts/battle_attack_slots.gd")
const LuckType = preload("res://scripts/battle_luck.gd")
const WavesType = preload("res://scripts/battle_wave_director.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")


class FakeEnemy extends Node2D:
	var is_alive := true
	var current_target: Node2D = null
	var boss := false

	func is_boss() -> bool:
		return boss


var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_slot_limit()
	_test_slot_queue_and_timeout()
	_test_boss_priority()
	_test_luck()
	_test_waves()
	_test_enemy_progression()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_slot_limit() -> void:
	var pool = SlotsType.new()
	_check(pool.limit("simple", 0) == 2, "简单难度第一波 2 个名额")
	_check(pool.limit("hard", 0) == 2, "困难难度第一波也是 2 个名额")
	_check(pool.limit("simple", 9) == 2, "简单难度后期仍封顶 2")
	_check(pool.limit("hard", 9) == 2, "困难难度后期仍封顶 2")


func _test_slot_queue_and_timeout() -> void:
	var pool = SlotsType.new()
	var a := _fake(0.0)
	var b := _fake(10.0)
	var c := _fake(20.0)
	_check(pool.request(a, 0.0, 2), "第 1 个拿到名额")
	_check(not pool.request(b, 0.0, 2), "同一帧不发第二个（发放有最小间隔）")
	pool.tick(0.2, 0.2, 2)
	_check(pool.request(b, 0.2, 2), "间隔过了，第 2 个拿到名额")
	_check(not pool.request(c, 0.2, 2), "名额满了，第 3 个只能排队")
	_check(pool.is_waiting(c), "第 3 个确实在队列里")
	_check(pool.holder_count() == 2, "持有者数量等于上限")
	pool.release(a)
	pool.tick(0.2, 0.4, 2)
	_check(pool.holds(c), "有人归还后，等位的第 3 个自动补上")

	# 持有超时：1.5s 没打出去就强制收回。
	var clock := 0.4
	for _i in range(100):
		clock += 0.02
		pool.tick(0.02, clock, 2)
	_check(not pool.holds(c), "持有超过 1.5s 自动收回")

	# 等位作废：0.4s 没再来申请就踢出队列。
	var pool2 = SlotsType.new()
	var d := _fake(0.0)
	var e := _fake(1.0)
	var f := _fake(2.0)
	pool2.request(d, 0.0, 1)
	pool2.tick(0.2, 0.2, 1)
	pool2.request(e, 0.2, 1)
	pool2.tick(0.5, 0.7, 1)
	_check(not pool2.is_waiting(e), "等位超过 0.4s 没再申请就作废")

	# 尸体不占名额。
	d.is_alive = false
	pool2.tick(0.02, 0.52, 1)
	_check(not pool2.holds(d), "死亡持有者被自动清理")
	_free([a, b, c, d, e, f])


func _test_boss_priority() -> void:
	var pool = SlotsType.new()
	var first := _fake(0.0)
	var filler := _fake(5.0)
	var normal := _fake(10.0)
	var boss := _fake(20.0)
	boss.boss = true
	pool.request(first, 0.0, 2)
	pool.tick(0.2, 0.2, 2)
	pool.request(filler, 0.2, 2)
	pool.request(normal, 0.2, 2)
	pool.request(boss, 0.2, 2)
	pool.release(filler)
	pool.tick(0.2, 0.4, 2)
	_check(pool.holds(boss), "同一次补发里 Boss 优先拿名额")
	_check(pool.is_waiting(normal), "普通敌人继续排队")
	_free([first, filler, normal, boss])


func _test_luck() -> void:
	var luck = LuckType.new()
	var fresh: Dictionary = luck.breakdown()
	_check(not fresh.has("nohit") and not fresh.has("nohit_score"), "拆解不再有无伤字段")
	_check(fresh["speed_score"] == 20 and fresh["luck"] == 20, "零耗时给满高速分，总分 20")
	luck.add_combo(10)
	_check(luck.combo == 10 and luck.combo_max == 10, "连击累加并记录本波最高")
	_check(absf(luck.combo_timer - 2.5) < 0.001, "命中刷新 2.5s 连击窗口")
	_check(int(luck.breakdown()["combo_score"]) == 30, "10 连击 → 30 分")
	luck.take_damage(7)
	_check(luck.combo == 5, "挨打连击减半")
	_check(luck.wave_damage == 7, "挨打只累计伤害并减半连击")
	luck.tick(3.0)
	_check(luck.combo == 0 and luck.combo_timer == 0.0, "窗口过期连击归零")
	_check(luck.calc() == int(luck.breakdown()["luck"]), "calc 与明细一致")
	_check(LuckType.dice_count_for_luck(0) == 3, "低幸运 3 骰")
	_check(LuckType.dice_count_for_luck(34) == 4, "34 分升到 4 骰")
	_check(LuckType.dice_count_for_luck(67) == 5, "67 分升到 5 骰")
	var ordered: Array = LuckType.order_roll([1, 5, 3, 2, 4])
	_check(ordered.size() == 5 and ordered[0] == 5 and ordered[4] == 1, "优势骰降序排列")


func _test_waves() -> void:
	var director = WavesType.new()
	director.rebuild(7)
	_check(director.waves.size() == 3, "关卡 7 是三波")
	director.start(0, "simple")
	_check(director.index == 0 and director.spawn_index == 0 and director.clock == 0.0, "开波重置时间轴")
	_check(director.current.size() == 10, "关卡 7 每波基础 10 个小兵")
	_check(director.current.size() == director.waves[0].size(), "简单难度不改第一波名单")
	var first: Dictionary = director.next_due()
	_check(not first.is_empty(), "t=0 的敌人立刻可刷")
	var normal_count := 1
	director.advance(999.0)
	while not director.next_due().is_empty():
		normal_count += 1
	_check(normal_count == director.current.size(), "时间推进后全部敌人都会吐出")
	_check(director.all_spawned(), "刷完后 all_spawned 为真")
	_check(director.has_next(), "第一波之后还有下一波")
	director.start(2, "simple")
	_check(not director.has_next(), "第三波之后没有下一波")

	var hard := director.entries(0, "hard")
	_check(hard.size() == director.waves[0].size() + RosterType.hard_extras().size(), "困难难度每波追加额外敌人")


func _test_enemy_progression() -> void:
	var expected := {1: 6, 2: 7, 3: 8, 4: 8, 5: 9, 6: 9, 7: 10, 8: 10, 9: 11, 10: 0}
	for level_index in expected:
		_check(RosterType.minion_count_for_level(level_index) == int(expected[level_index]),
			"第 %d 关每波小兵数量为 %d" % [level_index, expected[level_index]])
	_check(is_equal_approx(RosterType.minion_stat_multiplier_for_level(1), 1.30), "第 1 关数值倍率 1.30（+30%）")
	_check(is_equal_approx(RosterType.minion_stat_multiplier_for_level(6), 1.295 * 1.40), "第 6 关普通模式成长 1.295×1.40")
	_check(is_equal_approx(RosterType.minion_stat_multiplier_for_level(8), 1.425 * 1.40), "第 8 关普通模式成长 1.425×1.40")
	_check(is_equal_approx(RosterType.minion_hp_multiplier_for_level(1), 2.6 * 1.30), "第 1 关血量 3.38 倍")
	_check(RosterType.minion_hp_multiplier_for_level(10) > 3.0, "第 10 关血量超过 3 倍")

	var base_worker: Dictionary = RosterType.resolve({"key": "enemy_worker"})
	var level6_worker: Dictionary = RosterType.apply_minion_level_scale(base_worker, 6)
	var boss: Dictionary = RosterType.resolve({"key": "boss_tv"})
	_check(int(level6_worker.get("hp", 0)) > int(base_worker.get("hp", 0)), "6 关小兵血量变大")
	_check(int(level6_worker.get("atk", 0)) >= int(base_worker.get("atk", 0)), "6 关小兵攻击不会变低")
	_check(int(RosterType.apply_minion_level_scale(boss, 8).get("hp", 0)) == int(boss.get("hp", 0)),
		"Boss 数值不套用小兵成长")

	var director = WavesType.new()
	director.rebuild(6)
	director.start(0, "simple")
	_check(not director.endless, "第 6 关不再进入持续刷怪模式")
	_check(is_equal_approx(director.target_seconds, 0.0), "所有关卡都没有倒计时门槛")
	director.advance(30.0)
	while not director.next_due().is_empty():
		pass
	_check(director.all_spawned(), "第 6 关首批 9 个已刷出")
	_check(director.can_clear(0), "刷完并清场即可过关")
	_check(not director.refill_endless(0, "simple"), "清场后不再补怪")


func _fake(x: float) -> FakeEnemy:
	var enemy := FakeEnemy.new()
	enemy.position = Vector2(x, 0.0)
	root.add_child(enemy)
	return enemy


func _free(nodes: Array) -> void:
	for node in nodes:
		if is_instance_valid(node):
			node.free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
