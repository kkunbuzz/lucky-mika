extends SceneTree
## STEP2 Phase B：逐招式信号、A5 终结升档、完美闪避/蓄力释放接线测试。

const BattleType = preload("res://scripts/realtime_battle.gd")

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_attack_signals_and_light_arc()
	_test_aerial_three_hits_and_finisher()
	_test_follow_perfect_dodge_and_charge_release()
	_test_boss_phase_and_death()
	print("VFX PHASE B TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _make_battle():
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	for enemy in battle.enemies.duplicate():
		enemy.queue_free()
	battle.enemies.clear()
	return battle


func _clear_enemies(battle) -> void:
	for enemy in battle.enemies.duplicate():
		enemy.queue_free()
	battle.enemies.clear()


func _test_attack_signals_and_light_arc() -> void:
	var battle = _make_battle()
	var hero = battle.main_hero()
	var started: Array = []
	var sub_hits: Array = []
	hero.attack_started.connect(func(_ally, move_id): started.append(String(move_id)))
	hero.attack_sub_hit_started.connect(func(_ally, move_id, hit_index): sub_hits.append([String(move_id), int(hit_index)]))
	hero.attack_input()
	for index in range(20):
		hero.tick(1.0 / 60.0)
	_check(started.has("mika_attack_1"), "A1 发出 attack_started(move_id)")
	_check(sub_hits.has(["mika_attack_1", 1]), "A1 判定开始发出 sub_hit_started(1)")
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "melee.arc.light"),
		"A1 播放专属轻弧 melee.arc.light")
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "move.start.light"),
		"A1 起手有轻量尘土 cue")
	battle.queue_free()


func _test_aerial_three_hits_and_finisher() -> void:
	var battle = _make_battle()
	var hero = battle.main_hero()
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y / 44.0})
	enemy.position = hero.position + Vector2(92.0, 0.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	var aerial_hits: Array = []
	hero.attack_sub_hit_started.connect(func(_ally, move_id, hit_index):
		if String(move_id) == "mika_aerial":
			aerial_hits.append(int(hit_index)))
	hero._start_special(hero._aerial_move, enemy)
	for index in range(40):
		hero.tick(1.0 / 60.0)
	_check(aerial_hits == [1, 2, 3], "A5 判定开始按 1/2/3 三段发信号（实际 %s）" % [aerial_hits])
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "melee.arc.finish"),
		"A5 末段播放终结弧 melee.arc.finish")
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "impact.finisher.player"),
		"A5 末段命中使用 T3 终结爆点")
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "move.ground_ring.large"),
		"A5 末段命中留下大号地面环")
	_check(is_equal_approx(battle.hit_stop_left(), BattleConfig.HIT_STOP_HEAVY),
		"A5 末段使用重击停顿 0.08s")
	battle.queue_free()


func _test_follow_perfect_dodge_and_charge_release() -> void:
	var battle = _make_battle()
	var hero = battle.main_hero()
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y / 44.0})
	enemy.position = hero.position + Vector2(180.0, 0.0)
	var followed: Array = []
	hero.follow_started.connect(func(_ally, target): followed.append(target))
	_check(hero.follow_input(), "追猎能锁定附近敌人")
	_check(not followed.is_empty(), "追猎开始发出 follow_started")
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "follow.lock"),
		"追猎播放目标锁定环")
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "dash.afterimage"),
		"追猎播放米卡脚边短尾")

	hero._cancel_follow()
	battle._on_strong_attack_resolved(enemy, true)
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "perfect.dodge.player"),
		"完美闪避播放薄荷环 cue")

	_clear_enemies(battle)
	battle._on_hero_charge_fired(hero)
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "charge.release"),
		"蓄力释放即使落空也播放 release 造型")
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "move.ground_ring.large"),
		"蓄力释放叠加双地面环的大环")
	battle.queue_free()


func _test_boss_phase_and_death() -> void:
	var battle = _make_battle()
	var boss99 = battle._spawn_enemy({"key": "boss99", "lane": 0.0})
	boss99.position = Vector2(420.0, -37.0)
	battle.vfx.play_boss_phase(boss99)
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "phase.change"),
		"Boss 阶段播放 phase.change 爆裂")
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "boss99.phase"),
		"99 阶段额外播放 boss99.phase")
	var phase_rings: Array = battle.vfx.history.filter(func(cue): return String(cue.get("id", "")) == "boss.phase.ring")
	_check(phase_rings.size() >= 2, "99 阶段叠两道地面环")

	var mini = battle._spawn_enemy({"key": "boss_v3_foreman", "lane": 0.0})
	mini.position = Vector2(460.0, 7.0)
	battle.vfx.play_boss_death(mini)
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "boss.death"),
		"小 Boss 死亡播放残骸爆点")
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "boss.death.ring"),
		"小 Boss 死亡留下地面环")

	boss99.position = Vector2(500.0, -37.0)
	battle.vfx.play_boss_death(boss99)
	_check(battle.vfx.history.any(func(cue): return String(cue.get("id", "")) == "boss99.death"),
		"99 死亡播放更大的一档残骸")
	battle.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
