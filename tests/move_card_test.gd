extends SceneTree
## T5 招式卡打样的无头测试（任务书 T5 验收项）。
#
# 跑法：
#   godot --headless --script res://tests/move_card_test.gd
#
# 覆盖：两张卡进 TIER_RICH 卡池、买得到、买到才按得出来、
#       第三段挑空、浮空期间敌人不能行动、浮空追击三连 + 砸地、冲刺斩位移与伤害、
#       以及"招式卡的 luck_bonus 全是 0"（这轮定的选项 A：不动 T4 的幸运曲线）。

const BattleType = preload("res://scripts/realtime_battle.gd")
const MoveType = preload("res://scripts/move_data.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

const FRAME := 1.0 / 60.0
const MAX_FRAMES := 200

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
	battle.restart()
	_test_move_resources()
	_test_cards_in_pool()
	_test_card_unlock()
	_test_launch_and_airborne()
	_test_aerial_locked_then_unlocked()
	_test_heavy_mini_boss_aerial_target()
	_test_dash_slash()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ── 帧数据都写在 .tres 里（决策 D3：加招式不改代码）────────────────

func _test_move_resources() -> void:
	var moves: Array = MoveType.load_set(["mika_aerial", "mika_dash_slash", "mika_attack_3"])
	var aerial = moves[0]
	var dash = moves[1]
	var third = moves[2]
	_check(String(aerial.id) == "mika_aerial", "浮空追击的资源读到了")
	_check(bool(aerial.aerial), "浮空追击带 aerial 标记（能打空中的目标）")
	_check(int(aerial.hits) == 3, "浮空追击是三连")
	_check(float(aerial.slam) > 0.0, "最后一击带砸地")
	_check(float(aerial.hop) > 0.0, "出招时米卡跟着跳起来（不然够不着空中的目标）")
	_check(float(aerial.launch) == 0.0, "浮空追击本身不挑空 —— 挑空是第三段普攻的事")
	_check(String(dash.id) == "mika_dash_slash", "冲刺斩的资源读到了")
	_check(float(dash.advance) > 100.0, "冲刺斩带前冲位移（%.0fpx）" % float(dash.advance))
	_check(is_equal_approx(float(dash.damage_scale), 1.4), "冲刺斩伤害 ×1.4")
	_check(int(dash.hitstop_tier) == 2, "冲刺斩是重击档（停顿 0.08s）")
	_check(not bool(dash.aerial), "冲刺斩是地面技，打不到空中")
	_check(float(third.launch) > 0.0, "第三段普攻带挑空")
	_check(not bool(third.aerial), "普攻打不到空中 —— 这才让「浮空追击」这张卡有意义")
	# 选项 A：招式卡不参与幸运经济，luck_bonus 全留 0。
	for move in moves:
		_check(is_equal_approx(float(move.luck_bonus), 0.0),
			"%s 的 luck_bonus 是 0（不动 T4 的幸运曲线）" % String(move.id))


# ── 卡池：两张都在 TIER_RICH，且"打得好才容易出" ──────────────────

func _test_cards_in_pool() -> void:
	var aerial: Dictionary = TraitsType.card_by_id("aerial_followup")
	var dash: Dictionary = TraitsType.card_by_id("dash_attack")
	_check(not aerial.is_empty(), "卡池里有「浮空追击」")
	_check(not dash.is_empty(), "卡池里有「冲刺斩」")
	_check(int(aerial.get("tier", 0)) == TraitsType.TIER_MID, "浮空追击调价至 TIER_MID 档")
	_check(int(dash.get("tier", 0)) == TraitsType.TIER_RICH, "冲刺斩在 TIER_RICH 档")
	_check(int(aerial.get("price", 0)) == 5, "浮空追击 5 点")
	_check(int(dash.get("price", 0)) == 9, "冲刺斩 9 点")
	var prices: Array = []
	for card in TraitsType.pool():
		prices.append(int(card.get("price", 0)))
	_check(int(dash.get("price", 0)) == int(prices.max()),
		"冲刺斩等强力招式卡是全池最贵的（奢侈品定位：打得好才买得起）")
	_check(int(dash.get("price", 0)) > 6, "比最贵的数值卡更贵")
	_check(TraitsType.pool().size() == 38, "纯近战卡池 38 张（含 8 张扩充新词条）")
	# 高点数才容易出：这是"打得好的人才拿得到新招式"的机制保证。
	var low := 0
	var high := 0
	for round_index in range(400):
		for card in TraitsType.pick_cards([], 3, 0.0):
			if int(card.get("tier", 0)) == TraitsType.TIER_RICH:
				low += 1
		for card in TraitsType.pick_cards([], 3, 1.0):
			if int(card.get("tier", 0)) == TraitsType.TIER_RICH:
				high += 1
	_check(high > low * 2, "掷得好时 TIER_RICH 出率明显更高（%d vs %d）" % [high, low])


func _test_card_unlock() -> void:
	var hero = _reset()
	_check(not hero.has_aerial_followup, "没买卡时浮空追击是锁着的")
	_check(not hero.has_dash_attack, "没买卡时冲刺斩是锁着的")
	_check(battle.apply_trait("aerial_followup"), "商店能把「浮空追击」发出去")
	_check(hero.has_aerial_followup, "买到之后解锁")
	_check(battle.owned_traits.has("aerial_followup"), "进了构筑（HUD 和总览都读这个）")
	_check(battle.apply_trait("dash_attack"), "商店能把「冲刺斩」发出去")
	_check(hero.has_dash_attack, "买到之后解锁")


# ── 挑空 + 浮空期间敌人不能行动 ───────────────────────────────────

func _test_launch_and_airborne() -> void:
	var hero = _reset()
	battle._current_wave = []
	var enemy = _spawn_target(hero, 90.0, 0.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	hero.current_target = enemy
	# 走真实路径：固定 A 链，第三段普攻命中 → 挑空。
	hero.force_next_combo_variant(hero.COMBO_VARIANT_A)
	hero._start_attack_segment(3)
	_check(_run_until_hit(hero, enemy), "第三段命中")
	_check(enemy._air_velocity > 0.0, "第三段给了向上的初速（挑空）")
	enemy.tick(FRAME)
	_check(enemy.air_height > 0.0, "敌人离地了")
	_check(enemy.is_airborne(), "is_airborne() 为真")
	_check(enemy.body_rect().position.y < enemy.position.y - 132.0, "判定盒跟着抬起来了")

	# 浮空期间完全不能行动 —— 这就是挑空作为控制的价值。
	enemy.current_target = hero
	var hero_hp := int(hero.hp)
	var lands := {"count": 0, "hard": false}
	enemy.landed.connect(func(_e, hard) -> void:
		lands["count"] += 1
		lands["hard"] = hard)
	var frames := 0
	while enemy.is_airborne() and frames < MAX_FRAMES:
		enemy.tick(FRAME)
		frames += 1
	_check(int(hero.hp) == hero_hp, "浮空 %.0f 帧里敌人一下都没打出来" % frames)
	_check(not enemy.is_airborne(), "浮空会自己落地")
	_check(int(lands["count"]) == 1, "落地只发一次信号")
	_check(not bool(lands["hard"]), "自己掉下来是轻落地")
	_check(is_equal_approx(enemy.air_height, 0.0), "落地后浮空高度精确归零")

	# 砸下来（浮空追击的收尾）应该是重落地。
	enemy.take_damage(1, hero, {"launch": 400.0})
	enemy.tick(FRAME)
	enemy.take_damage(1, hero, {"slam": 620.0})
	lands["count"] = 0
	frames = 0
	while enemy.is_airborne() and frames < MAX_FRAMES:
		enemy.tick(FRAME)
		frames += 1
	_check(int(lands["count"]) == 1, "砸地之后也会落地")
	_check(bool(lands["hard"]), "被砸下来是重落地（战场按 medium 档给反馈）")


# ── 浮空追击：没卡打不到，有卡三连 + 砸地 ─────────────────────────

func _test_aerial_locked_then_unlocked() -> void:
	var hero = _reset()
	battle._current_wave = []
	var enemy = _spawn_target(hero, 90.0, 0.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	enemy.air_height = 50.0
	enemy._air_velocity = 0.0
	hero.current_target = enemy

	# 没买卡：固定 A 链第一段，确认普攻扫不到空中的目标。
	var hp_before := int(enemy.hp)
	hero.force_next_combo_variant(hero.COMBO_VARIANT_A)
	hero.attack_input()
	_check(String(hero._attack_move.id) == "mika_attack_1", "没卡时按 J 还是普通第一段")
	_run_out(hero)
	_check(int(enemy.hp) == hp_before, "没买「浮空追击」时打不到空中的敌人")

	# 买了卡：按 J 变成空中三连。
	hero.apply_trait("aerial_followup")
	# 上一条普攻链已经打完但还在 0.28 秒窗口里；先让它过期，
	# 这样这里测的是“无进行中连招时”的独立招式卡路径。
	hero._clear_combo_state()
	enemy.air_height = 50.0
	enemy._air_velocity = 0.0
	var combo_before := int(hero.combo_index)
	var hits := {"count": 0}
	hero.hit_landed.connect(func(_t, _d) -> void:
		hits["count"] += 1)
	hero.attack_input()
	_check(String(hero._attack_move.id) == "mika_aerial", "有卡 + 目标在空中 → 按 J 出浮空追击")
	_check(hero.jump_height > 0.0, "米卡跟着跳起来了（hop）")
	hp_before = int(enemy.hp)
	_run_out(hero)
	_check(int(hits["count"]) == 3, "浮空追击打满三连（实际 %d 下）" % int(hits["count"]))
	var per_hit := int(round(float(hero.atk_melee) * 0.55 * 1.30))
	_check(int(enemy.hp) == hp_before - per_hit * 3,
		"三连总伤害 = 3 × atk × 0.55 × 1.30 = %d" % (per_hit * 3))
	# 最后一击砸地：敌人被加速按回地面。
	_check(enemy._air_velocity < 0.0, "最后一击把敌人往下砸（速度为负）")
	var frames := 0
	while enemy.is_airborne() and frames < MAX_FRAMES:
		enemy.tick(FRAME)
		frames += 1
	_check(not enemy.is_airborne(), "砸完敌人回到地面")
	_check(int(hero.combo_index) == combo_before, "招式卡不占用也不清空普攻的连招段数")


# ── 小 boss：吃挑空（懒人版击飞：只抬图），仍可被米卡主动跳起追击 ──

func _test_heavy_mini_boss_aerial_target() -> void:
	var hero = _reset()
	battle._current_wave = []
	var minion = _spawn_target(hero, 90.0, 0.0)
	minion.hp = 5000
	minion.max_hp = 5000
	minion.take_damage(1, hero, {"launch": 460.0})
	minion.tick(FRAME)
	_check(minion.is_airborne(), "普通敌人仍会被挑空")
	minion.queue_free()
	battle.enemies.erase(minion)

	var mini_boss = battle._spawn_enemy({"key": "boss_tv", "lane": hero.position.y})
	mini_boss.position = Vector2(hero.position.x + 90.0, hero.position.y)
	mini_boss.hp = 5000
	mini_boss.max_hp = 5000
	hero.current_target = mini_boss
	mini_boss.take_damage(1, hero, {"launch": 460.0})
	mini_boss.tick(FRAME)
	_check(mini_boss.is_airborne(), "小 boss 也吃挑空（被米卡击飞，图被抬起来）")
	_check(mini_boss.hitstun > 0.0 or mini_boss.knockback_vel != Vector2.ZERO,
		"小 boss 仍吃硬直/横向退让")

	hero.apply_trait("aerial_followup")
	hero._clear_combo_state()
	hero.attack_input()
	_check(String(hero._attack_move.id) == "mika_aerial",
		"有小 boss 卡且目标贴脸时，按 J 可主动跳起追击")
	_check(hero.jump_height > 0.0, "米卡主动起跳，而不是依赖敌人浮空")
	var hp_before := int(mini_boss.hp)
	_run_out(hero)
	_check(int(mini_boss.hp) < hp_before, "空中三连能实际命中浮空小 boss")
	# 浮空小 boss 最终落回地面（懒人版击飞的收尾）
	for _i in range(180):
		mini_boss.tick(FRAME)
	_check(not mini_boss.is_airborne(), "浮空结束后小 boss 落回地面")


# ── 冲刺斩：翻滚中按 J ────────────────────────────────────────────

func _test_dash_slash() -> void:
	# ── 没买卡：翻滚中按 J 还是普通段（老行为，翻滚也不被打断）──────
	var hero = _reset()
	battle._current_wave = []
	var enemy = _spawn_target(hero, 150.0, 0.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	hero.current_target = enemy
	hero.dash(Vector2.RIGHT)
	hero.attack_input()
	_check(hero._attack_move == null and hero._roll_attack_buffered,
		"没卡时翻滚中按 J 先缓冲，不提前打断无敌帧")
	_check(hero.is_dashing(), "没卡时翻滚不会被打断（无敌帧还在）")
	for _index in range(20):
		hero.tick(FRAME)
	_check(not hero.is_dashing(), "翻滚正常结束")
	_check(hero.combat_stance == hero.COMBO_VARIANT_A, "M2：纯翻滚落地保持原手姿态")
	_check(String(hero._attack_move.id) == "mika_attack_1",
		"缓冲输入在翻滚落地后按当前手姿态接 A1 直拳")
	_check(hero.combo_variant == hero.COMBO_VARIANT_A, "翻滚缓冲攻击沿用当前 A 路线")
	_check(float(hero._attack_move.advance) == 0.0, "普通 A1 没有冲刺斩位移")
	_run_out(hero)

	# ── 买了卡：翻滚中按 J → 冲刺斩（重新摆一次场，避免上一轮的位移干扰）──
	hero = _reset()
	battle._current_wave = []
	enemy = _spawn_target(hero, 150.0, 0.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	hero.current_target = enemy
	hero.apply_trait("dash_attack")
	_check(hero.has_dash_attack, "冲刺斩解锁了")
	hero.dash(Vector2.RIGHT)
	_check(hero.is_dashing(), "先翻滚起来")
	var x_before: float = hero.position.x
	hero.attack_input()
	_check(String(hero._attack_move.id) == "mika_dash_slash", "有卡时翻滚中按 J 变成冲刺斩")
	_check(not hero.is_dashing(), "冲刺斩会结束翻滚")
	_check(not hero.is_invulnerable, "无敌帧也跟着结束（选择进攻就放弃无敌）")
	_check(hero._facing_right, "冲刺斩朝着目标那一侧")
	var hits := {"count": 0}
	hero.hit_landed.connect(func(_t, _d) -> void:
		hits["count"] += 1)
	var hp_before := int(enemy.hp)
	_run_out(hero)
	var moved: float = hero.position.x - x_before
	_check(moved > 120.0, "冲刺斩真的冲出去了（+%.0fpx）" % moved)
	_check(moved <= 171.0, "位移不超过 .tres 里写的 170px（%.0f）" % moved)
	_check(int(hits["count"]) == 1, "冲刺斩是单段（实际 %d 下）" % int(hits["count"]))
	var expected := int(round(float(hero.atk_melee) * 1.4))
	_check(int(enemy.hp) == hp_before - expected, "冲刺斩伤害 = atk × 1.4 = %d" % expected)
	_check(enemy.knockback_vel != Vector2.ZERO or enemy.hitstun > 0.0, "冲刺斩带击退和硬直（重击档）")
	_check(hero.combat_stance == hero.COMBO_VARIANT_A,
		"冲刺斩提前取消翻滚，不触发落地姿态切换")


# ── 脚手架 ────────────────────────────────────────────────────────

func _reset():
	battle.restart()
	return battle.main_hero()


func _spawn_target(hero, dx: float, dy: float):
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y + dy})
	enemy.position = Vector2(hero.position.x + dx, hero.position.y + dy)
	enemy.set_bounds(40.0, maxf(120.0, battle.field_width - 40.0), 70.0, -100.0)
	return enemy


func _run_out(hero) -> int:
	var start_index := int(hero.combo_index)
	var frames := 0
	while frames < MAX_FRAMES:
		hero.tick(FRAME)
		frames += 1
		if hero.attack_state == "":
			break
		if int(hero.combo_index) != start_index:
			break
	return frames


func _run_until_hit(hero, enemy) -> bool:
	var hp_before := int(enemy.hp)
	var frames := 0
	while frames < MAX_FRAMES:
		hero.tick(FRAME)
		frames += 1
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
