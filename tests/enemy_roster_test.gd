extends SceneTree
## 敌方阵容与行为层的无头测试（docs/025）。
#
## 跑法：
##   godot --headless --script res://tests/enemy_roster_test.gd
#
## 覆盖：总表完整性、编号制命名、敌人朝向、停位规则、
##       五个小 boss 的能力、投弹机的预警圈与抛物线、99 号两条命与受击计数制。

const BattleType = preload("res://scripts/realtime_battle.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")

const FRAME := 1.0 / 60.0

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_roster()
	_test_boss_schedule()
	_test_facing()
	_test_stop_position()
	_test_ranged_speed_tuning()
	_test_field_abilities()
	_test_artillery()
	_test_boss_phases()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ── 总表 ────────────────────────────────────────────────────────────


func _test_roster() -> void:
	var numbers := {}
	for key in RosterType.UNITS.keys():
		var unit := RosterType.unit(String(key))
		var unit_key := String(key)
		_check(String(unit.get("name", "")) != "", "%s 有名字" % unit_key)
		_check(String(unit.get("name", "")).ends_with(" 号"), "%s 的名字带编号" % unit_key)
		_check(String(unit.get("tier", "")) != "", "%s 有档位" % unit_key)
		_check(int(unit.get("hp", 0)) > 0, "%s 有血量" % unit_key)
		_check(int(unit.get("atk", 0)) > 0, "%s 有攻击力" % unit_key)
		var number := int(unit.get("number", 0))
		_check(number > 0, "%s 有编号" % unit_key)
		_check(not numbers.has(number), "编号 %d 唯一" % number)
		numbers[number] = unit_key

	_check(RosterType.MINI_BOSSES.size() == 6, "六个最终小 boss")
	for key in ["boss_v3_crystal", "boss_lilliput_spider", "boss_v3_foreman", "boss_v3_poplar", "boss_v3_surgeon"]:
		_check(RosterType.MINI_BOSSES.has(key), "%s 已进入最终小 boss 名单" % key)
	_check(RosterType.unit_number("boss99") == 99, "99 号就是 99")
	_check(RosterType.boss_for_level(2) == "boss_v3_crystal", "第 2 关是水晶守卫机")
	_check(RosterType.boss_for_level(4) == "boss_lilliput_spider", "第 4 关是蛛卫 84 号")
	_check(RosterType.boss_for_level(6) == "boss_v3_foreman", "第 6 关是压铸监工机")
	_check(RosterType.boss_for_level(8) == "boss_v3_poplar", "第 8 关是胡杨看守机")
	_check(RosterType.boss_for_level(9) == "boss_v3_surgeon", "第 9 关是手术主管机")
	_check(RosterType.boss_for_level(10) == "boss99", "第 10 关是 99 号")
	_check(RosterType.boss_for_level(1) == "", "普通关不生成 Boss")

	var codex := RosterType.codex()
	_check(int(codex[0].get("number", 0)) == 12, "图鉴按编号从小到大排")
	_check(int(codex[codex.size() - 1].get("number", 0)) == 99, "图鉴最后是 99 号")

	var spec := RosterType.resolve({"t": 1.0, "key": "enemy_mortar", "lane": -20.0})
	_check(String(spec.get("name", "")) == "投弹机 85 号", "resolve 用总表的名字")
	_check(float(spec.get("flight_time", 0.0)) > 0.0, "投弹机带飞行时间")
	_check(float(spec.get("lane", 0.0)) == -20.0, "resolve 保留编排信息")


func _test_boss_schedule() -> void:
	var mini_count := 0
	var big_levels: Array[int] = []
	for level_index in range(1, 11):
		var boss_key := RosterType.boss_for_level(level_index)
		if String(RosterType.unit(boss_key).get("tier", "")) == "mini_boss":
			mini_count += 1
			mini_levels_check(level_index)
		elif String(RosterType.unit(boss_key).get("tier", "")) == "boss":
			big_levels.append(level_index)
		var waves := RosterType.default_waves(boss_key, level_index)
		if level_index == 10:
			_check(waves.size() == 1, "第 10 关是单波纯 Boss 战")
			var boss_wave: Array = waves[0]
			_check(boss_wave.size() == 1, "第 10 关 Boss 波没有任何杂兵")
			_check(String(boss_wave[0].get("key", "")) == boss_key,
				"第 10 关唯一敌人是 99 号")
		else:
			var final_wave: Array = waves[2]
			if boss_key == "":
				_check(String(final_wave[0].get("key", "")) != "boss99",
					"第 %d 关普通末波没有大 Boss" % level_index)
			else:
				_check(String(final_wave[0].get("key", "")) == boss_key,
					"第 %d 关末波首领正确" % level_index)
	_check(mini_count == 5, "五个小 boss 关卡")
	_check(big_levels == [10], "只有第 10 关是大 boss")


func mini_levels_check(level_index: int) -> void:
	_check(level_index in [2, 4, 6, 8, 9], "小 boss 安排在主题关卡")


# ── 朝向 ────────────────────────────────────────────────────────────


func _test_facing() -> void:
	var enemy := LuckyBattleEnemy.new()
	root.add_child(enemy)
	enemy.setup({"key": "enemy_worker", "hp": 30, "atk": 3})
	enemy.position = Vector2(600.0, 0.0)
	var target := Node2D.new()
	target.position = Vector2(100.0, 0.0)
	root.add_child(target)
	enemy.current_target = target

	enemy.tick(FRAME)
	_check(not enemy.actor.facing_right, "目标在左边 → 敌人朝左")
	_check(enemy.actor.sprite.flip_h, "朝左 = 水平翻转（美术朝右画）")

	target.position = Vector2(900.0, 0.0)
	enemy.tick(FRAME)
	_check(enemy.actor.facing_right, "目标在右边 → 敌人朝右")
	_check(not enemy.actor.sprite.flip_h, "朝右 = 不翻转")


# ── 停位 ────────────────────────────────────────────────────────────


func _test_stop_position() -> void:
	var enemy := LuckyBattleEnemy.new()
	root.add_child(enemy)
	enemy.setup({"key": "enemy_worker", "hp": 30, "atk": 3})
	enemy.position = Vector2(900.0, 0.0)
	var target := Node2D.new()
	target.position = Vector2(200.0, 0.0)
	root.add_child(target)
	enemy.current_target = target

	for _i in range(180):
		enemy.tick(FRAME)
	_check(absf(enemy.position.x - 320.0) < 10.0, "近战停在贴脸距离（目标右侧 120）")

	target.position = Vector2(1400.0, 0.0)
	for _i in range(300):
		enemy.tick(FRAME)
	_check(enemy.position.x > 1200.0, "玩家绕过去，敌人跟到另一侧")
	_check(enemy.actor.facing_right, "追到右边就朝右")


func _test_ranged_speed_tuning() -> void:
	_check(float(RosterType.unit("enemy_gunner").get("speed", 0.0)) == 115.0,
		"78 号炮兵速度降到 115")
	_check(float(RosterType.unit("enemy_mortar").get("speed", 0.0)) == 105.0,
		"85 号投弹机速度降到 105")
	var enemy := LuckyBattleEnemy.new()
	root.add_child(enemy)
	enemy.setup(RosterType.resolve({"key": "enemy_gunner"}))
	var target := Node2D.new()
	root.add_child(target)
	enemy.current_target = target
	_check(enemy.role == "ranged", "78 号按远程行为走位")

	target.position = Vector2(500.0, 0.0)
	enemy.position = Vector2(550.0, 0.0)
	var retreat_from := enemy.position.x
	enemy.tick(1.0)
	var retreat_distance := absf(enemy.position.x - retreat_from)
	_check(is_equal_approx(retreat_distance, 115.0 * 0.55), "远程后撤按 55% 速度移动")

	target.position = Vector2(200.0, 0.0)
	enemy.position = Vector2(900.0, 0.0)
	var approach_from := enemy.position.x
	enemy.tick(1.0)
	var approach_distance := absf(enemy.position.x - approach_from)
	_check(is_equal_approx(approach_distance, 115.0), "远程压上保持完整速度")
	_check(retreat_distance < approach_distance, "后撤明显慢于压上")
	enemy.queue_free()
	target.queue_free()


# ── 小 boss 的能力 ──────────────────────────────────────────────────


func _test_field_abilities() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(7)
	_check(battle.WAVES.size() == 3, "三波")

	var surgeon := battle._spawn_enemy({"key": "boss_v3_surgeon", "lane": 0.0})
	_check(surgeon.display_name == "手术主管机 97 号", "手术主管机带编号")
	surgeon.take_damage(40, null)
	var wounded := int(surgeon.max_hp - surgeon.hp)
	_check(wounded > 0, "手术主管机先掉血")
	battle._on_ability_used(surgeon, "heal")
	_check(surgeon.hp > surgeon.max_hp - wounded, "手术主管机修复了队友")

	var crystal := battle._spawn_enemy({"key": "boss_v3_crystal", "lane": 0.0})
	var worker := battle._spawn_enemy({"key": "enemy_worker", "lane": 0.0})
	battle._on_ability_used(crystal, "shield")
	_check(worker.damage_reduction > 0.0, "水晶护场给前排减伤")
	var before := worker.hp
	var absorb_before: int = battle.vfx.history.filter(
		func(c): return String(c.get("id", "")) == "shield.absorb.enemy").size()
	worker.take_damage(10, null)
	_check(worker.hp > before - 10, "减伤真的生效")
	# STEP2 Phase A：敌人减伤盾吸收命中要有波纹反馈（docs/027 §5.7）。
	var absorb_after: int = battle.vfx.history.filter(
		func(c): return String(c.get("id", "")) == "shield.absorb.enemy").size()
	_check(absorb_after == absorb_before + 1, "敌人护盾吸收有 VFX 反馈")
	# 减伤盾 3.5s 到期：独立破碎 cue，光环撤掉，减伤清零。
	var break_before: int = battle.vfx.history.filter(
		func(c): return String(c.get("id", "")) == "shield.break.enemy").size()
	for frame in range(220):
		worker.tick(1.0 / 60.0)
	_check(worker.damage_reduction == 0.0, "护盾到期减伤清零")
	var break_after: int = battle.vfx.history.filter(
		func(c): return String(c.get("id", "")) == "shield.break.enemy").size()
	_check(break_after == break_before + 1, "敌人护盾破碎有独立爆发")

	var foreman := battle._spawn_enemy({"key": "boss_v3_foreman", "lane": 0.0})
	var count_before: int = battle.enemies.size()
	var extras_before: int = _count_extra_enemies(battle)
	battle._on_ability_used(foreman, "summon")
	# STEP2 Phase A：传送门先亮 0.45s，单位再出现（docs/027 §5.6）。
	var portal_cues: Array = battle.vfx.history.filter(func(c): return String(c.get("id", "")) == "summon.portal.enemy")
	_check(portal_cues.size() >= 2, "召唤门在单位出现前预亮")
	_check(battle.enemies.size() == count_before, "预兆期间单位尚未生成")
	# 推进战斗时钟（30 帧 ≈ 0.5s > 0.45s 预亮）；只统计召唤物，波次刷怪不计入。
	for frame in range(30):
		battle._process(1.0 / 60.0)
	_check(battle._pending_summons.is_empty(), "预兆结束后召唤完成结算")
	_check(_count_extra_enemies(battle) == extras_before + 2, "压铸监工机放出两个巡逻机")

	var poplar := battle._spawn_enemy({"key": "boss_v3_poplar", "lane": 0.0})
	var shots: Array[float] = []
	poplar.fired.connect(func(_e, _t, _d, angle: float) -> void: shots.append(angle))
	poplar._attack_target = battle.main_hero()
	poplar._resolve_attack()
	_check(shots.size() == 5, "胡杨看守机一次打五发")
	_check(shots.size() == 5 and absf(shots[0]) > 0.0 and absf(shots[4]) > 0.0, "五发是扇形（角度不同）")


# ── 投弹机 ──────────────────────────────────────────────────────────


func _test_artillery() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()

	var hero = battle.main_hero()
	var mortar := battle._spawn_enemy({"key": "enemy_mortar", "lane": 0.0})
	mortar.position = hero.position + Vector2(400.0, 0.0)
	mortar._attack_target = hero
	mortar._resolve_attack()
	_check(battle._telegraphs.size() == 1, "投弹机先亮预警圈")
	_check(battle.projectiles.size() >= 1, "投弹机生成抛射弹道")
	var shell: LuckyBattleProjectile = battle.projectiles[battle.projectiles.size() - 1]
	_check(shell.flight_time > 0.0 and shell.gravity > 0.0, "弹道走抛物线")
	_check(shell.impact_radius > 0.0, "落点有范围伤害")

	var hp_before := int(hero.hp)
	for _i in range(120):
		battle._process(FRAME)
	_check(int(hero.hp) < hp_before, "预警圈之后落弹打到了人")


# ── 99 号双形态 ────────────────────────────────────────────────────


func _test_boss_phases() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()

	var boss := battle._spawn_enemy({"key": "boss99", "lane": 0.0})
	_check(boss.phases.size() == 2, "99 号保留两个形态数据")
	_check(boss.display_name == "99 号 · 陪护外壳", "第一条命是陪护外壳小男孩形态")
	_check(boss.phase_index == 0, "起始在一形态")
	_check(not boss.hit_count_mode and boss.max_hit_ratio > 0.0 and boss.lives_total == 2 and boss.lives_remaining == 2,
		"99 号采用真实血量 + 单击软上限，共两条命")
	_check(boss.max_hp == 1252, "一形态真实血量 1252 点")
	_check(is_equal_approx(float(boss.actor.sprite.scale.x), 0.5),
		"320 格条带 ×0.5 缩放，屏幕体型与米卡同高")

	# 暴击流的大额伤害受单击软上限压制（7% 最大生命 ≈ 88 点），不会被一击秒杀。
	var p1_cap := int(round(1252.0 * boss.max_hit_ratio))
	boss.take_damage(9999, null)
	_check(int(boss.hp) == 1252 - p1_cap, "单击软上限：超额伤害封顶扣 %d 点，无法一击秒杀" % p1_cap)
	_check(boss.phase_index == 0 and boss.is_alive, "第一条命期间形态不随血量跳变")

	var deaths: Array = []
	boss.died.connect(func(_unit) -> void: deaths.append(_unit))
	var life_lost: Array = []
	boss.life_lost.connect(func(_unit, _left) -> void: life_lost.append(_left))

	# 打空第一条命：进入复活演出而不是死亡。
	while not boss._reviving and boss.is_alive:
		boss.take_damage(9999, null)
	_check(boss._reviving and boss.is_alive and int(boss.hp) == 0,
		"一形态耗尽进入复活演出，is_alive 保持 true")
	_check(deaths.is_empty() and life_lost.size() == 1, "倒下不发 died，只发一次 life_lost")
	_check(boss.invulnerable_timer > 0.0, "倒地演出期间无敌，不会被补刀")
	# 复活演出中挨打无效。
	boss.take_damage(10, null)
	_check(int(boss.hp) == 0, "倒地期间受击不计入下一条命")

	# 演出结束：满血站起，切机器人 B 形态（裂壳核心，1532 血）。
	boss.tick(LuckyBattleEnemy.REVIVE_DOWN_TIME + 0.05)
	_check(not boss._reviving and boss.lives_remaining == 1, "复活后只剩一条命")
	_check(int(boss.hp) == 1532 and int(boss.max_hp) == 1532, "第二条命血条切至 1532 并回满")
	_check(boss.phase_index == 1 and boss.display_name == "99 号 · 裂壳核心",
		"站起来是机器人 B 形态裂壳核心")
	_check(int(boss.atk) > 6, "裂壳核心攻击力高于陪护外壳")
	_check(boss.invulnerable_timer > 0.0, "起身切换保留无敌窗口")

	# 第二条命同样吃单击软上限，持续打击后真正死亡。
	boss.invulnerable_timer = 0.0
	var hits_p2 := 0
	while boss.is_alive and hits_p2 < 40:
		boss.take_damage(9999, null)
		hits_p2 += 1
	_check(not boss.is_alive and deaths.size() == 1 and hits_p2 >= 14,
		"第二条命受软上限保护需十余次重击方才击败（实测 %d 击）" % hits_p2)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)


func _count_extra_enemies(battle) -> int:
	var total := 0
	for enemy in battle.enemies:
		if String(enemy.name).begins_with("Enemy_extra_"):
			total += 1
	return total
