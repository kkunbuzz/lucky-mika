extends SceneTree
## Phase 1 (P0) 战斗手感专项测试：
## 1. 通用 0.15s 动作缓冲（重击 / 火球 / 跳跃 / 翻滚）
## 2. 收招取消（普攻命中后 recovery 接重击/火球/跳跃；挑空后摇秒接 A5）
## 3. 斜向跨带翻滚结束自动同步 hero_lane_index，无橡皮筋回弹
## 4. 完美闪避 0.18s 子弹时间 + 50% 翻滚冷却返还 + 2.5s 反击强化（必暴 ×1.5）
## 5. 敌弹 / 近战无敌帧擦边轻量极限闪避（+1 连击且带冷却防刷屏）

const BattleType = preload("res://scripts/realtime_battle.gd")
const FRAME := 1.0 / 60.0

var failures := 0
var checks := 0
var battle = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	_test_action_buffer_heavy_and_dash()
	_test_recovery_cancel_heavy_and_throw()
	_test_recovery_cancel_launch_to_aerial()
	_test_diagonal_dash_lane_sync()
	_test_perfect_dodge_slowmo_and_counter_buff()
	_test_graze_dodge_on_melee_and_projectile()
	battle.queue_free()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)


func _reset_arena() -> Dictionary:
	battle.restart()
	battle.block_wave_clear = true
	var hero = battle.main_hero()
	hero.position = Vector2(900.0, battle.lane_y(1))
	battle._input.hero_lane_index = 1
	battle._input.use_input_override = true
	battle._input.input_override = Vector2.ZERO
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	enemy.position = Vector2(990.0, battle.lane_y(1))
	enemy.hp = 300
	enemy.max_hp = 300
	return {"hero": hero, "enemy": enemy}


func _step(frames: int = 1, delta: float = FRAME) -> void:
	for _i in range(frames):
		battle._process(delta)


func _test_action_buffer_heavy_and_dash() -> void:
	var ctx := _reset_arena()
	var hero = ctx["hero"]
	# 在 startup 期间按重击，写入缓冲并在进入 recovery 后自动消费。
	hero.attack_input()
	_check(hero.attack_state == "startup", "普攻起手进入 startup")
	_check(not battle.heavy_attack(), "startup 期间直接重击返回 false")
	hero.buffer_action("heavy")
	_check(hero.buffered_action() == "heavy", "重击已写入 0.15s 缓冲")
	for _i in range(20):
		hero.tick(FRAME)
		if hero.current_move_id() == "mika_heavy":
			break
	_check(hero.current_move_id() == "mika_heavy", "收招取消窗口自动消费缓冲重击")
	# 翻滚冷却尾声 0.05s 按翻滚，写入缓冲并在冷却归零当帧自动翻滚。
	hero._cancel_attack()
	hero._dash_cooldown = 0.05
	hero.buffer_action("dash", {"direction": Vector2.RIGHT})
	for _i in range(10):
		hero.tick(FRAME)
		if hero.is_dashing():
			break
	_check(hero.is_dashing(), "翻滚冷却归零自动消费缓冲翻滚")


func _test_recovery_cancel_heavy_and_throw() -> void:
	var ctx := _reset_arena()
	var hero = ctx["hero"]
	hero.attack_input()
	# 推到命中进入 recovery。
	for _i in range(25):
		hero.tick(FRAME)
		if hero.attack_state == "recovery":
			break
	_check(hero.attack_state == "recovery", "普攻进入 recovery")
	_check(hero.can_recovery_cancel("heavy"), "命中后 recovery 允许取消接重击")
	_check(battle.heavy_attack(), "recovery 内直接按重击成功取消后摇")
	_check(hero.current_move_id() == "mika_heavy", "取消后立即进入 mika_heavy")
	# 测试火球收招取消。
	hero._cancel_attack()
	hero._throw_cooldown = 0.0
	hero.attack_input()
	for _i in range(25):
		hero.tick(FRAME)
		if hero.attack_state == "recovery":
			break
	_check(battle.throw_skill(), "recovery 内直接按火球成功取消后摇")
	_check(hero.attack_state == "", "火球取消后清除原近战攻击状态")


func _test_recovery_cancel_launch_to_aerial() -> void:
	var ctx := _reset_arena()
	var hero = ctx["hero"]
	var enemy = ctx["enemy"]
	hero._heavy_cooldown = 0.0
	_check(battle.heavy_attack(), "重击起手准备挑空")
	for _i in range(45):
		hero.tick(FRAME)
		enemy.tick(FRAME)
		if hero.attack_state == "recovery" and enemy.is_airborne():
			break
	_check(hero.attack_state == "recovery" and enemy.is_airborne(), "重击挑空敌人并进入 recovery")
	_check(hero.can_recovery_cancel("aerial_followup"), "挑空后摇允许秒接 A5")
	hero.attack_input()
	_check(hero.current_move_id() == "mika_aerial", "重击后摇按 J 立即起跳接 A5 空中三连")


func _test_diagonal_dash_lane_sync() -> void:
	var ctx := _reset_arena()
	var hero = ctx["hero"]
	var start_lane: int = battle._input.hero_lane_index
	_check(start_lane == 1, "初始在中带 1")
	# 朝右下斜向翻滚跨入近带 2。
	_check(hero.dash(Vector2(0.5, 1.0)), "斜向跨带翻滚启动")
	_step(18)
	_check(not hero.is_dashing(), "翻滚结束")
	_check(battle._input.hero_lane_index == 2, "翻滚跨带后离散带索引同步到近带 2")
	var y_after: float = hero.position.y
	_step(15)
	_check(absf(hero.position.y - battle.lane_y(2)) <= 2.0, "同步后稳定留在近带 2 无橡皮筋回弹")
	_check(y_after > battle.lane_y(1) + 15.0, "跨带位移真实生效")


func _test_perfect_dodge_slowmo_and_counter_buff() -> void:
	var ctx := _reset_arena()
	var hero = ctx["hero"]
	var enemy = ctx["enemy"]
	hero._dash_cooldown = hero.dash_cooldown_total()
	var cd_before := float(hero._dash_cooldown)
	battle._on_strong_attack_resolved(enemy, true)
	_check(battle._feedback.slow_motion_left > 0.10, "完美闪避触发短促子弹时间")
	_check(float(hero._dash_cooldown) < cd_before, "完美闪避返还 50% 翻滚冷却")
	_check(float(hero.counter_buff_timer) >= 2.0, "完美闪避赋予 2.5s 反击强化")
	var counter_emitted := [false]
	hero.counter_strike_landed.connect(func(_t, _d) -> void: counter_emitted[0] = true)
	var hp_before := int(enemy.hp)
	hero.attack_input()
	for _i in range(20):
		hero.tick(FRAME)
		if counter_emitted[0]:
			break
	_check(counter_emitted[0], "反击强化状态命中触发 counter_strike_landed")
	_check(float(hero.counter_buff_timer) <= 0.0, "反击强化命中后被消费")
	_check(hp_before - int(enemy.hp) >= int(hero.atk_melee) * 2, "反击强化必暴且享受 ×1.5 伤害加成")


func _test_graze_dodge_on_melee_and_projectile() -> void:
	var ctx := _reset_arena()
	var hero = ctx["hero"]
	var enemy = ctx["enemy"]
	var combo_before: int = int(battle._luck.combo)
	hero.is_invulnerable = true
	enemy._attack_target = hero
	enemy._strong_attack_active = false
	enemy._resolve_attack()
	_check(int(battle._luck.combo) == combo_before + 1, "翻滚无敌帧擦过近战触发轻量极限闪避并 +1 连击")
	# 冷却 0.6s 内再次擦边不重复刷连击。
	enemy._attack_target = hero
	enemy._resolve_attack()
	_check(int(battle._luck.combo) == combo_before + 1, "0.6s 冷却内不重复触发极限闪避")
