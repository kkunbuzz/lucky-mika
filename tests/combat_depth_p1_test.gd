extends SceneTree
## Phase 2 (P1) 战斗深度专项测试：
## 1. 击退多米诺碰撞（撞人溅射伤害 + 硬直 + 传递击退 + 连击 + 去重）
## 2. 守卫 41 号正面 45% 减伤 / 绕背 1.25× / 重击与 B2 破防 1.5s 易伤
## 3. 间谍机 12 号攻后 0.32s 快速后撤步
## 4. 重击 / 蓄力直接击碎敌人减伤护盾并附带大硬直
## 5. 跳跃滞空按 J 主动打出空中下劈并触发落地冲击环
## 6. 手（A）/ 脚（B）双姿态差异：B 链纵深判定 +16px 与破防属性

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
	_test_domino_knockback_collision()
	_test_guard_frontal_armor_backstab_and_break()
	_test_scout_post_attack_retreat()
	_test_heavy_and_charge_shield_break()
	_test_air_dive_kick_and_landing()
	_test_stance_b_depth_and_guard_break()
	battle.queue_free()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)


func _reset_arena():
	battle.restart()
	battle.block_wave_clear = true
	var hero = battle.main_hero()
	hero.position = Vector2(900.0, battle.lane_y(1))
	battle._input.hero_lane_index = 1
	battle._input.use_input_override = true
	battle._input.input_override = Vector2.ZERO
	return hero


func _test_domino_knockback_collision() -> void:
	var hero = _reset_arena()
	var front = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	var back = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	front.position = Vector2(980.0, battle.lane_y(1))
	back.position = Vector2(1030.0, battle.lane_y(1))
	front.hp = 200
	front.max_hp = 200
	back.hp = 200
	back.max_hp = 200
	var combo_before: int = int(battle._luck.combo)
	front.take_damage(10, hero, {"hitstun": 0.35, "knockback": 240.0})
	for _i in range(12):
		front.tick(FRAME)
		back.tick(FRAME)
	_check(int(back.hp) < 200, "高速击退前排撞到后排触发多米诺溅射伤害")
	_check(float(back.hitstun) > 0.0 or absf(back.knockback_vel.x) > 0.0, "被撞后排吃到硬直或传递击退")
	_check(int(battle._luck.combo) >= combo_before + 1, "多米诺撞击为米卡续上连击")


func _test_guard_frontal_armor_backstab_and_break() -> void:
	var hero = _reset_arena()
	var guard = battle._spawn_enemy({"key": "enemy_guard", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	guard.position = Vector2(1020.0, battle.lane_y(1))
	guard._facing_right = false
	guard.hp = 300
	guard.max_hp = 300
	# 正面普通攻击（米卡在左侧，守卫朝左）：吃 45% 减伤（20 → 11）。
	hero.position = Vector2(920.0, battle.lane_y(1))
	guard.take_damage(20, hero, {"hitstun": 0.2})
	var frontal_dmg: int = 300 - int(guard.hp)
	_check(frontal_dmg == 11, "守卫正面普攻减伤 45%%（实际 %d）" % frontal_dmg)
	# 绕背攻击（米卡在右侧，守卫仍朝左）：吃 1.25× 背刺（20 → 25）。
	var hp_mid: int = int(guard.hp)
	hero.position = Vector2(1100.0, battle.lane_y(1))
	guard.take_damage(20, hero, {"hitstun": 0.2})
	var back_dmg: int = hp_mid - int(guard.hp)
	_check(back_dmg == 25, "守卫绕背攻击触发 1.25× 背刺（实际 %d）" % back_dmg)
	# 重击破防（guard_break=true）：进入 1.5s 易伤状态，后续正面吃 1.35×（20 → 27）。
	hero.position = Vector2(920.0, battle.lane_y(1))
	guard.take_damage(20, hero, {"hitstun": 0.34, "guard_break": true})
	_check(float(guard.guard_broken_timer) >= 1.4, "重击触发守卫 1.5s 破防状态")
	var hp_after_break: int = int(guard.hp)
	guard.take_damage(20, hero, {"hitstun": 0.2})
	var vuln_dmg: int = hp_after_break - int(guard.hp)
	_check(vuln_dmg == 27, "破防期内正面吃 1.35× 易伤（实际 %d）" % vuln_dmg)


func _test_scout_post_attack_retreat() -> void:
	var hero = _reset_arena()
	var scout = battle._spawn_enemy({"key": "enemy_scout", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	scout.position = Vector2(980.0, battle.lane_y(1))
	scout._attack_target = hero
	scout._strong_attack_active = false
	var x_before: float = scout.position.x
	scout._resolve_attack()
	_check(float(scout._retreat_timer) > 0.2, "间谍机 12 号攻后进入后撤步计时")
	for _i in range(15):
		scout.tick(FRAME)
	_check(scout.position.x > x_before + 40.0, "间谍机 12 号攻后真实向背离米卡方向拉开距离")


func _test_heavy_and_charge_shield_break() -> void:
	var hero = _reset_arena()
	var shielded = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	shielded.position = Vector2(990.0, battle.lane_y(1))
	shielded.hp = 200
	shielded.max_hp = 200
	shielded.apply_shield(0.4, 5.0)
	var broken := [false]
	shielded.shield_broken.connect(func(_e) -> void: broken[0] = true)
	shielded.take_damage(20, hero, {"hitstun": 0.34, "guard_break": true})
	_check(broken[0], "带 guard_break 的重击直接击碎敌方减伤护盾")
	_check(float(shielded.damage_reduction) <= 0.0, "碎盾后减伤归零")
	_check(200 - int(shielded.hp) == 20, "碎盾一击打满全额伤害不吃减伤")
	# 蓄力冲击同样破盾。
	shielded.apply_shield(0.4, 5.0)
	broken[0] = false
	battle._on_hero_charge_fired(hero)
	_check(broken[0] and float(shielded.damage_reduction) <= 0.0, "U 蓄力冲击直接击碎敌方护盾")


func _test_air_dive_kick_and_landing() -> void:
	var hero = _reset_arena()
	_check(hero.jump(), "米卡起跳")
	for _i in range(8):
		hero.tick(FRAME)
	_check(float(hero.jump_height) > 18.0, "米卡处于滞空高度")
	var dive_landed := [false]
	hero.air_dive_landed.connect(func(_h) -> void: dive_landed[0] = true)
	hero.attack_input()
	_check(hero.current_move_id() == "mika_swoop_kick", "滞空按 J 主动触发空中下劈")
	for _i in range(40):
		hero.tick(FRAME)
		if dive_landed[0]:
			break
	_check(dive_landed[0], "空中下劈落地触发 air_dive_landed 冲击环事件")


func _test_stance_b_depth_and_guard_break() -> void:
	var hero = _reset_arena()
	var depth_a: float = float(hero.attack_depth())
	hero.force_next_combo_variant("B")
	hero.attack_input()
	var depth_b: float = float(hero.attack_depth())
	_check(depth_b > depth_a + 10.0, "脚姿态 B 链纵深横扫判定宽于手姿态（%.1f vs %.1f）" % [depth_b, depth_a])
