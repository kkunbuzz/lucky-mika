extends SceneTree
## 近战路线回归：A 三段+浮空派生、翻滚后 B 路线、冲刺取消、Boss 与起身。

const BattleType = preload("res://scripts/realtime_battle.gd")
const FRAME := 1.0 / 60.0
const MAX_FRAMES := 140

var failures := 0
var checks := 0
var battle = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	_test_manual_route_sequences()
	_test_combo_target_lock()
	_test_roll_toggles_stance()
	_test_a3_enters_air_route()
	_test_dash_cancels_combo()
	_test_boss_strong_attack_rule()
	_test_mini_boss_launch()
	_test_boss99_launch_resistance()
	_test_minion_getup_lock()
	_test_normal_damage_keeps_old_failure_rule()
	_test_roll_dodges_strong_attack()
	_test_jump_does_not_dodge_strong_attack()
	_test_persistent_traits_restore()
	_test_real_tick_a5_and_heavy_to_a5()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_manual_route_sequences() -> void:
	var hero = _reset()
	_check(hero._pick_combo_variant() == hero.COMBO_VARIANT_A,
		"空按 J 的默认路线固定为 A，不再随机")
	hero.force_next_combo_variant(hero.COMBO_VARIANT_A)
	hero.attack_input()
	var a_expected := ["mika_attack_1", "mika_attack_2", "mika_attack_3"]
	for index in range(a_expected.size()):
		_check(hero.combo_variant == hero.COMBO_VARIANT_A, "A 路线整条保持一致")
		_check(String(hero._attack_move.id) == a_expected[index],
			"A%d 使用 %s" % [index + 1, a_expected[index]])
		hero._end_attack_segment()
		if index < a_expected.size() - 1:
			hero.attack_input()
	_check(hero.combo_variant == "" and hero.combo_index == 0,
		"没有浮空目标时 A 路线在 A3 结束")

	hero = _reset()
	hero.force_next_combo_variant(hero.COMBO_VARIANT_B)
	hero.attack_input()
	var b_expected := ["mika_high_kick", "mika_roundhouse_kick",
		"mika_cross_punch_b"]
	for index in range(b_expected.size()):
		_check(hero.combo_variant == hero.COMBO_VARIANT_B, "脚姿态整条保持 B 路线")
		_check(String(hero._attack_move.id) == b_expected[index],
			"脚姿态 K%d 使用 %s" % [index + 1, b_expected[index]])
		_check(is_zero_approx(float(hero._attack_move.launch)) and not bool(hero._attack_move.aerial),
			"脚姿态 K%d 保持贴地不挑空" % (index + 1))
		hero._end_attack_segment()
		if index < b_expected.size() - 1:
			hero.attack_input()
	_check(hero.combo_variant == "" and hero.combo_index == 0,
		"脚姿态 K3 打完后清空路线，不接空中派生")
	_check(hero.combat_stance == hero.COMBO_VARIANT_A,
		"强制 B 只影响这一条连招，持久姿态仍是默认手姿态")


func _test_combo_target_lock() -> void:
	var hero = _reset()
	battle._current_wave = []
	var first = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	first.position = hero.position + Vector2(92.0, 0.0)
	first.hp = 5000
	first.max_hp = 5000
	var second = battle._spawn_enemy({"key": "enemy_scout", "lane": hero.position.y})
	second.position = hero.position + Vector2(150.0, 32.0)
	second.hp = 5000
	second.max_hp = 5000
	hero.current_target = first
	hero.attack_input()
	_check(hero._combo_target == first, "连段起手锁定当前目标")
	hero.current_target = second
	hero.attack_input()
	hero._end_attack_segment()
	_check(String(hero._attack_move.id) == "mika_attack_2", "缓冲输入正常接 A2")
	_check(hero._combo_target == first, "最近目标变化后，整条 A 链仍锁定起手目标")


func _test_roll_toggles_stance() -> void:
	var hero = _reset()
	_check(hero.combat_stance == hero.COMBO_VARIANT_A, "上场默认手姿态")
	var seen := []
	hero.stance_changed.connect(func(_h, stance) -> void: seen.append(stance))
	# M2：翻滚改为纯闪避，不再强行篡改玩家当前姿态。
	_check(hero.dash(Vector2.RIGHT), "先翻滚")
	for _index in range(20):
		hero.tick(FRAME)
	_check(not hero.is_dashing(), "翻滚结束")
	_check(hero.combat_stance == hero.COMBO_VARIANT_A, "翻滚落地保持原手姿态不被篡改")
	_check(seen.is_empty(), "纯翻滚不触发误切姿信号")
	# 主动切姿键（Q / LT）：瞬切到脚姿态并赋予 1.5s 换姿势能。
	_check(hero.stance_switch_input(), "主动切姿成功")
	_check(hero.combat_stance == hero.COMBO_VARIANT_B, "主动切姿切到脚姿态")
	_check(hero.stance_surge_timer > 0.0, "主动切姿赋予换姿势能")
	_check(seen == [hero.COMBO_VARIANT_B], "姿态切换只发一次信号")
	# 姿态是持久的：不立刻出招、连招结束后都不会自己回退。
	hero.attack_input()
	_check(hero.combo_variant == hero.COMBO_VARIANT_B, "脚姿态按 J 进入 B 路线")
	_check(String(hero._attack_move.id) == "mika_high_kick", "脚姿态 K1 是高踢")
	hero._end_attack_segment()
	_check(hero.combat_stance == hero.COMBO_VARIANT_B, "连招结束后姿态保持脚")
	# 冷却结束后再次主动切回手姿态。
	hero._stance_cooldown = 0.0
	_check(hero.stance_switch_input(), "第二次主动切姿切回手姿态")
	_check(hero.combat_stance == hero.COMBO_VARIANT_A, "切回手姿态生效")
	_check(seen == [hero.COMBO_VARIANT_B, hero.COMBO_VARIANT_A], "两次主动切姿各发一次信号")


func _test_a3_enters_air_route() -> void:
	var hero = _reset()
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	enemy.position = hero.position + Vector2(90.0, 0.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	hero.current_target = enemy
	hero._start_attack_segment(3, false, hero.COMBO_VARIANT_A)
	_check(_run_until_hit(hero, enemy), "A3 命中并挑空")
	enemy.tick(FRAME)
	_check(enemy.is_airborne(), "敌人已经浮空")
	hero._end_attack_segment()
	_check(hero.combo_timer > 0.0 and hero.combo_index == 3, "A3 后保留浮空追击窗口")
	hero.attack_input()
	_check(String(hero._attack_move.id) == "mika_swoop_kick", "按 J 接 A4 下劈")
	hero._end_attack_segment()
	hero.attack_input()
	_check(String(hero._attack_move.id) == "mika_aerial", "再按 J 接 A5 三连砸地")


func _test_dash_cancels_combo() -> void:
	var hero = _reset()
	hero.force_next_combo_variant(hero.COMBO_VARIANT_A)
	hero.attack_input()
	for _index in range(4):
		hero.tick(FRAME)
	_check(hero.attack_state != "", "冲刺前确实在出招")
	_check(hero.dash(Vector2.LEFT), "出招中可以翻滚")
	_check(hero.attack_state == "" and hero._attack_move == null,
		"冲刺立刻清掉当前攻击判定")
	_check(hero.combo_index == 0 and hero.combo_variant == "",
		"冲刺同时取消整条连招")
	for _index in range(20):
		hero.tick(FRAME)
	_check(hero.attack_state == "", "翻滚结束后旧招式不会偷偷恢复")


func _test_boss_strong_attack_rule() -> void:
	var hero = _reset()
	var boss = _spawn_boss(hero, "boss_tv")
	var big_boss = _spawn_boss(hero, "boss99")
	_check(is_equal_approx(boss.strong_attack_interval, 8.0), "小 Boss 强普攻间隔 8 秒")
	_check(is_equal_approx(big_boss.strong_attack_interval, 5.0), "大 Boss 强普攻间隔 5 秒")
	_check(boss.strong_attack_interval > 0.0 and big_boss.strong_attack_interval > 0.0,
		"只有 Boss 档位拥有强普攻")
	var minion = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	minion.position = hero.position + Vector2(110.0, 0.0)
	_check(minion.strong_attack_interval == 0.0, "普通敌人不具备强普攻击倒规则")

	# 单测只验证强普攻规则：把另外两个单位排除出预算，让 boss 明确拿到贴身名额。
	big_boss.is_alive = false
	minion.is_alive = false
	battle._tick_enemy_space(0.0)
	_check(battle.enemy_has_space(boss), "强普攻测试 Boss 拿到贴身预算")
	boss._strong_attack_timer = 0.0
	boss.current_target = hero
	boss.tick(FRAME)
	_check(boss._strong_attack_active, "计时到点后 Boss 进入强普攻前摇")
	boss.tick(0.8)
	_check(hero.is_knocked_down, "强普攻命中进入倒地，而不是死亡")
	_check(hero.hp >= 1 and hero.is_alive, "强普攻最低留 1 生命，米卡不会被打死")
	_check(hero.knockdown_count == 1, "倒地次数被记录")
	hero.attack_input()
	_check(hero.attack_state == "", "倒地期间不能出招")
	_check(not hero.jump(), "倒地期间不能跳跃")
	_check(not hero.dash(Vector2.RIGHT), "倒地期间不能翻滚")
	_run_until_getup(hero)
	_check(not hero.is_knocked_down, "倒地计时结束会自动起身")
	_check(hero.getup_invulnerable_timer > 0.0, "起身后带一小段无敌")



func _test_mini_boss_launch() -> void:
	var hero = _reset()
	var boss = _spawn_boss(hero, "boss_tv")
	_check(boss.is_aerial_attack_target(), "贴地小 Boss 可作为主动跳起的空中攻击目标")
	boss.take_damage(1, hero, {"launch": 420.0, "hitstun": 0.25, "knockback": 120.0})
	_check(boss.hitstun > 0.0, "小 Boss 仍吃近战硬直")
	_check(boss.knockback_vel.x > 0.0, "小 Boss 仍吃横向击退")
	boss.tick(FRAME)
	_check(boss.air_height > 0.0,
		"小 Boss 也吃挑空（懒人版击飞：只把图抬起来）")

	var minion = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	minion.position = hero.position + Vector2(110.0, 0.0)
	_check(not minion.is_aerial_attack_target(), "未被挑空的普通敌人不能触发浮空追击")
	minion.take_damage(1, hero, {"launch": 420.0, "hitstun": 0.25, "knockback": 60.0})
	minion.tick(FRAME)
	_check(minion.air_height > 0.0 and minion.is_aerial_attack_target(),
		"普通敌人仍可被挑空并成为空中攻击目标")


func _test_boss99_launch_resistance() -> void:
	var hero = _reset()
	var boss = _spawn_boss(hero, "boss99")
	boss.hp = 5000
	boss.max_hp = 5000
	_check(boss.is_aerial_attack_target(), "99 号贴地时仍可作为米卡主动跳起的空中攻击目标")
	boss.take_damage(1, hero, {"launch": 460.0, "hitstun": 0.34, "knockback": 220.0})
	_check(boss.hitstun > 0.0, "99 号大 boss 仍吃近战硬直")
	_check(boss.knockback_vel.x > 0.0, "99 号大 boss 仍吃横向击退")
	boss.tick(FRAME)
	_check(boss.air_height <= 0.0 and boss._air_velocity <= 0.0,
		"99 号大 boss 忽略挑空，不进入击飞姿态")
	_check(boss._getup_lock == 0.0, "不浮空的 boss 级单位不进起身锁")


# ── 小兵击飞落地：统一 0.3s 起身锁，播完爬起帧前不能走位/出手 ──────

func _test_minion_getup_lock() -> void:
	var hero = _reset()
	battle._current_wave = []
	var keys := ["enemy_scout", "enemy_worker", "enemy_guard",
		"enemy_gunner", "enemy_mortar"]
	for key in keys:
		var minion = battle._spawn_enemy({"key": key, "lane": hero.position.y})
		# 拉远到所有角色射程之外，锁结束后必然先走回来，便于观察 AI 恢复。
		minion.position = hero.position + Vector2(500.0, 0.0)
		minion.hp = 5000
		minion.max_hp = 5000
		minion.set_bounds(40.0, maxf(120.0, battle.field_width - 40.0))
		minion.current_target = hero
		minion.take_damage(1, hero,
			{"launch": 460.0, "hitstun": 0.34, "knockback": 220.0})
		# take_damage 当帧只给垂直速度、高度仍为 0，所以先 tick 再判断落地。
		var air_frames := 0
		while air_frames < MAX_FRAMES:
			minion.tick(FRAME)
			air_frames += 1
			if minion.air_height <= 0.0:
				break
		_check(air_frames > 0, key + " 被终结技挑空后确实离地")
		_check(is_equal_approx(minion._getup_lock, minion.GETUP_LOCK_TIME),
			key + " 落地瞬间进入统一 0.3s 起身锁")
		# 硬直期间起身锁不消耗：硬直走完后仍应是满时长。
		var stun_frames := 0
		while minion.hitstun > 0.0 and stun_frames < MAX_FRAMES:
			minion.tick(FRAME)
			stun_frames += 1
		_check(is_equal_approx(minion._getup_lock, minion.GETUP_LOCK_TIME),
			key + " 硬直期间不消耗起身锁，硬直结束后才开始计时")
		# 起身锁期间定在原地，也不能起手攻击。
		var locked_pos: Vector2 = minion.position
		var lock_frames := 0
		while minion._getup_lock > 0.0 and lock_frames < MAX_FRAMES:
			minion.tick(FRAME)
			lock_frames += 1
			_check(minion._attack_phase == 0.0, key + " 起身锁期间不能起手攻击")
		_check(minion.position.distance_to(locked_pos) < 0.01,
			key + " 起身锁期间不走位")
		_check(lock_frames >= 17 and lock_frames <= 19,
			key + " 起身锁统一约 0.3s（18 帧上下）")
		# 锁结束后 AI 恢复：远处的敌人会走回交战距离。
		var resume_pos: Vector2 = minion.position
		var moved := false
		for _index in range(MAX_FRAMES):
			minion.tick(FRAME)
			if minion.position.distance_to(resume_pos) > 0.5:
				moved = true
				break
		_check(moved, key + " 起身锁结束后恢复走位 AI")
		minion.queue_free()
		battle.enemies.erase(minion)


func _test_normal_damage_keeps_old_failure_rule() -> void:
	var hero = _reset()
	var hp_before := int(hero.hp)
	hero.take_damage(3)
	_check(int(hero.hp) == hp_before - 3, "普通伤害正常扣血")
	_check(not hero.is_knocked_down and hero.knockdown_count == 0,
		"普通伤害不会触发倒地")
	hero.take_damage(int(hero.hp))
	_check(not hero.is_alive and not hero.is_knocked_down,
		"普通伤害致死仍按原失败规则，不倒地")


func _test_roll_dodges_strong_attack() -> void:
	var hero = _reset()
	var boss = _spawn_boss(hero, "boss_tv")
	var hp_before := int(hero.hp)
	_check(hero.dash(Vector2.LEFT), "提前翻滚进入无敌帧")
	battle._tick_enemy_space(0.0)
	boss._strong_attack_timer = 0.0
	boss.current_target = hero
	boss.tick(FRAME)
	boss.tick(0.8)
	_check(not hero.is_knocked_down, "翻滚无敌帧能躲掉强普攻")
	_check(hero.knockdown_count == 0 and int(hero.hp) == hp_before,
		"躲掉后不掉血也不倒地")


func _test_jump_does_not_dodge_strong_attack() -> void:
	var hero = _reset()
	var boss = _spawn_boss(hero, "boss_tv")
	_check(hero.jump(), "先跳起来")
	battle._tick_enemy_space(0.0)
	boss._strong_attack_timer = 0.0
	boss.current_target = hero
	boss.tick(FRAME)
	boss.tick(0.8)
	_check(hero.is_knocked_down, "跳跃不能替代翻滚：强普攻仍然命中")



func _test_persistent_traits_restore() -> void:
	var hero = _reset()
	var base_melee := int(hero.atk_melee)
	battle.restore_persistent_traits(["melee_damage", "dash_attack"])
	_check(battle.owned_traits.size() == 2, "持久卡能恢复到实时战斗")
	_check(int(hero.atk_melee) == base_melee + 1, "持久近战伤害卡实际生效")
	_check(hero.has_dash_attack, "持久冲刺斩卡实际生效")
	battle.restart()
	_check(battle.owned_traits.is_empty(), "普通重开默认清空临时构筑")
	battle.restore_persistent_traits(["melee_damage", "dash_attack"])
	battle.restart(true)
	_check(battle.owned_traits.size() == 2, "调试重开可保留构筑")


func _test_real_tick_a5_and_heavy_to_a5() -> void:
	# 1) 真实帧推进：A1 → A2 → A3 挑空 → A4 下劈 → A5 空中三连砸地全链路打通
	var hero = _reset()
	battle._current_wave = []
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	enemy.position = hero.position + Vector2(92.0, 0.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	hero.current_target = enemy
	var seen_moves: Array[String] = []
	hero.attack_started.connect(func(_a, move_id: String) -> void: seen_moves.append(move_id))
	hero.attack_input()
	for _seg in range(4):
		for _f in range(60):
			hero.tick(FRAME)
			enemy.tick(FRAME)
			if hero.attack_state == "":
				break
		hero.attack_input()
	for _f in range(60):
		hero.tick(FRAME)
		enemy.tick(FRAME)
		if hero.attack_state == "":
			break
	_check(seen_moves == ["mika_attack_1", "mika_attack_2", "mika_attack_3", "mika_swoop_kick", "mika_aerial"],
		"真实帧推进下连续按 J 完整打出 A1~A5（实际 %s）" % [seen_moves])

	# 2) 重击击飞 → 下一个 J 自动跳跃追击打出 A5（无需招式卡）
	hero = _reset()
	battle._current_wave = []
	var enemy2 = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	enemy2.position = hero.position + Vector2(100.0, 0.0)
	enemy2.hp = 5000
	enemy2.max_hp = 5000
	hero.current_target = enemy2
	_check(hero.heavy_input(), "L 重击起手")
	for _f in range(80):
		hero.tick(FRAME)
		enemy2.tick(FRAME)
		if hero.attack_state == "":
			break
	_check(enemy2.is_airborne(), "重击把敌人击飞到空中")
	hero.attack_input()
	_check(hero._attack_move != null and String(hero._attack_move.id) == "mika_aerial",
		"重击击飞后按 J 自动强化为 A5 空中三连")
	_check(hero.jump_height > 0.0, "触发 A5 时米卡自动起跳")
	var hp_before := int(enemy2.hp)
	for _f in range(60):
		hero.tick(FRAME)
		enemy2.tick(FRAME)
		if hero.attack_state == "":
			break
	_check(int(enemy2.hp) < hp_before, "重击后自动跳跃的 A5 实际命中浮空敌人")


func _reset():
	battle.restart()
	return battle.main_hero()


func _spawn_boss(hero, key: String):
	battle._current_wave = []
	var boss = battle._spawn_enemy({"key": key, "lane": hero.position.y})
	boss.position = hero.position + Vector2(120.0, 0.0)
	boss.set_bounds(40.0, maxf(120.0, battle.field_width - 40.0))
	return boss


func _run_until_getup(hero) -> void:
	for _index in range(MAX_FRAMES):
		hero.tick(FRAME)
		if not hero.is_knocked_down:
			return


func _run_until_hit(hero, enemy) -> bool:
	var hp_before := int(enemy.hp)
	for _index in range(MAX_FRAMES):
		hero.tick(FRAME)
		if int(enemy.hp) < hp_before:
			return true
		if hero.attack_state == "":
			break
	return int(enemy.hp) < hp_before


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
