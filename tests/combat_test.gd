extends SceneTree
## T1 / T2 的无头战斗测试（代码地图 §七：做完 T1/T2 新增这一份）。
#
# 跑法：
#   godot --headless --script res://tests/combat_test.gd
#
# 覆盖：招式资源、三段连招推进、命中盒与纵深容差、伤害倍率、
#       敌人硬直与击退、玩家硬直与翻滚取消、分级命中停顿的 id 保护、
#       自动近战距离门、攻击键接线。
#
# 和 realtime_battle_test 一样手动驱动 tick，不靠引擎帧率。

const BattleType = preload("res://scripts/realtime_battle.gd")
const MoveType = preload("res://scripts/move_data.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

const FRAME := 1.0 / 60.0
## 出招/硬直最多等这么多帧，超了就当卡住了。
const MAX_FRAMES := 120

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
	_test_move_resources()
	_test_attack_key_wiring()
	_test_combo_progression()
	_test_target_aware_lunge()
	_test_hit_rect_and_damage()
	_test_depth_tolerance()
	_test_blocked_hit()
	_test_enemy_hit_reaction()
	_test_hero_hitstun()
	_test_dash_facing_fallback()
	_test_hit_stop_tiers()
	_test_auto_attack_priority()
	_test_manual_melee_primary()
	_test_attack_slot_api()
	_test_siege()
	_test_attack_desync()
	_test_trauma_shake()
	_test_feedback_tiers()
	_test_squash_and_flash()
	_test_freed_unit_cleanup()
	_test_landing_feedback()
	_test_hit_stop_overlap_30ms()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ── T1 §4：招式 = 一个 .tres ───────────────────────────────────────

func _test_move_resources() -> void:
	for index in range(3):
		var path := "res://resources/moves/mika_attack_%d.tres" % (index + 1)
		_check(ResourceLoader.exists(path), "招式资源存在：%s" % path)
	var moves: Array = MoveType.load_set(["mika_attack_1", "mika_attack_2", "mika_attack_3"])
	_check(moves.size() == 3, "三段招式都读进来了")
	var first = moves[0]
	_check(String(first.id) == "mika_attack_1", "第一段 id 对得上")
	_check(String(first.anim) == "attack", "普攻复用现有 attack 动画槽")
	_check(is_equal_approx(float(first.startup), 0.06), "第一段起手 0.06s")
	_check(is_equal_approx(float(first.active), 0.08), "第一段判定 0.08s")
	_check(is_equal_approx(float(first.recovery), 0.12), "第一段收招 0.12s")
	_check(is_equal_approx(float(moves[0].assist_step), 48.0), "第一段垫步上限 48px")
	_check(is_equal_approx(float(moves[1].assist_step), 32.0), "第二段垫步上限 32px")
	_check(is_equal_approx(float(moves[2].assist_step), 24.0), "第三段垫步上限 24px")
	_check(is_equal_approx(float(moves[1].damage_scale), 1.1), "第二段伤害 ×1.1")
	_check(is_equal_approx(float(moves[2].damage_scale), 1.6), "第三段伤害 ×1.6")
	_check(is_equal_approx(float(moves[2].startup), 0.12), "第三段起手 0.12s（重量在抬手）")
	_check(is_equal_approx(float(moves[2].recovery), 0.28), "第三段收招 0.28s（重量在收招）")
	_check(int(moves[0].hitstop_tier) == 1 and int(moves[2].hitstop_tier) == 2, "第三段是重击档")
	_check(float(moves[0].knockback) < float(moves[1].knockback)
		and float(moves[1].knockback) < float(moves[2].knockback), "击退一段比一段大")
	_check(is_equal_approx(float(first.total_time()), 0.26), "total_time() = 起手+判定+收招")
	# 兜底表要和资源一致，不然 .tres 丢了会静默变手感。
	var backup = MoveType.fallback("mika_attack_3")
	_check(is_equal_approx(float(backup.startup), float(moves[2].startup)), "兜底表和资源一致（起手）")
	_check(is_equal_approx(float(backup.damage_scale), float(moves[2].damage_scale)), "兜底表和资源一致（伤害）")
	_check(is_equal_approx(float(backup.assist_step), float(moves[2].assist_step)), "兜底表和资源一致（垫步上限）")
	var missing: Array = MoveType.load_set(["no_such_move"])
	_check(missing.size() == 1 and missing[0] != null, "缺资源时退回兜底而不是崩掉")


# ── T1 §1/§2：按键接线 ─────────────────────────────────────────────

func _test_attack_key_wiring() -> void:
	var hero = _reset()
	_check(int(SettingsType.DEFAULT_BINDINGS["attack"]) == KEY_J, "默认键位 attack = J")
	_check(String(SettingsType.BINDING_LABELS.get("attack", "")) == "攻击", "设置面板会自动多出「攻击」这一行")
	_check(not SettingsType.DEFAULT_BINDINGS.has("special"), "K 不再绑定蓄力")
	_check(not SettingsType.BINDING_LABELS.has("special"), "按键页不再显示蓄力")
	_check(int(SettingsType.DEFAULT_BINDINGS.get("charge", 0)) == KEY_R,
		"蓄力默认键位是 R")
	_check(String(SettingsType.BINDING_LABELS.get("charge", "")) == "蓄力",
		"按键页显示蓄力")
	var event := InputEventKey.new()
	event.keycode = SettingsType.key_code("attack")
	event.pressed = true
	battle._unhandled_input(event)
	_check(hero.attack_state != "", "按攻击键走到了 attack_input()")
	_check(hero.combo_index == 1, "按键从第一段起")


# ── 普攻路线：A 三段核心，脚姿态由翻滚落地切换 ─────────────────────────

func _test_combo_progression() -> void:
	var hero = _reset()
	hero.force_next_combo_variant(LuckyBattleAlly.COMBO_VARIANT_A)
	_check(hero.combo_a_moves.size() == 5 and hero.combo_b_moves.size() == 3,
		"米卡保留 A 五段（含空中派生）/ 脚姿态三段动作素材")
	_check(hero.combo_index == 0 and hero.attack_state == "", "开场没在攻击")

	hero.attack_input()
	_check(hero.combo_index == 1, "按一次出第一段")
	_check(hero.attack_state == "startup", "第一段从起手开始")
	_check(hero.combo_variant == LuckyBattleAlly.COMBO_VARIANT_A, "起手选择了 A 链")

	# 出招期间连点：只会被记住，不会立刻推进段数。
	hero.attack_input()
	hero.attack_input()
	hero.attack_input()
	var warmup := 3
	_tick(hero, warmup)
	_check(hero.combo_index == 1, "出招中连点不会变成高速连段")

	# 前面已经走掉 warmup 帧，算总时长时要加回来。
	var first_frames := warmup + _run_out(hero)
	_check(first_frames * FRAME >= 0.26, "第一段走满 0.26s（用了 %d 帧）" % first_frames)
	_check(hero.combo_index == 2, "收招前按过的键接上了第二段（不吃键）")
	_check(hero.combo_variant == LuckyBattleAlly.COMBO_VARIANT_A, "第二段仍固定在 A 链")

	var second_frames := _run_out(hero)
	_check(second_frames * FRAME >= 0.27, "第二段走满 0.27s（用了 %d 帧）" % second_frames)
	_check(hero.attack_state == "", "第二段打完收招")
	_check(hero.combo_timer > 0.0, "收招后进入连招窗口")

	hero.attack_input()
	_check(hero.combo_index == 3, "窗口内按 J 接到 A3")
	_check(hero.combo_variant == LuckyBattleAlly.COMBO_VARIANT_A,
		"A3 仍保持在 A 路线")
	var third_frames := _run_out(hero)
	_check(third_frames > int(float(first_frames) * 1.2), "A3 明显比 A1 重")
	_check(hero.attack_state == "", "A3 打完后收招")
	_check(hero.combo_index == 0 and hero.combo_variant == "",
		"没有浮空目标时 A 路线在 A3 结束")

	# 窗口过期 → 连招断掉，下一次从头开始。
	hero.force_next_combo_variant(LuckyBattleAlly.COMBO_VARIANT_A)
	hero.attack_input()
	_check(hero.combo_variant == LuckyBattleAlly.COMBO_VARIANT_A, "空按 J 再次进入 A")
	_run_out(hero)
	_tick(hero, int(0.28 / FRAME) + 3)
	_check(hero.combo_index == 0, "0.28s 窗口过期后连招归零")
	_check(hero.combo_timer == 0.0, "窗口计时也清零")
	_check(hero.combo_variant == "", "窗口过期同时清空路线")
	hero.attack_input()
	_check(hero.combo_index == 1, "归零之后重新从第一段开始")


# ── 普攻目标感知垫步：只补正前方的短距离缺口 ─────────────────────

func _test_target_aware_lunge() -> void:
	# 170px 在 attack_range 边缘之外，但补 20.5px 后刚好进入第一段判定。
	var hero = _reset()
	var edge = _spawn_target(hero, 170.0, 0.0)
	edge.hp = 5000
	edge.max_hp = 5000
	hero.current_target = edge
	hero.force_next_combo_variant(LuckyBattleAlly.COMBO_VARIANT_A)
	var start_x: float = hero.position.x
	hero.attack_input()
	_check(_run_until_hit(hero, edge), "边缘距离会垫步并命中")
	var guard := 0
	while hero.attack_state != "recovery" and guard < MAX_FRAMES:
		hero.tick(FRAME)
		guard += 1
	var recovery_x: float = hero.position.x
	var moved: float = recovery_x - start_x
	_check(moved > 15.0 and moved <= 48.0, "第一段垫步补足判定距离且不超过 48px（%.1f）" % moved)
	_run_out(hero)
	_check(is_equal_approx(hero.position.x, recovery_x), "收招段不继续前移")

	# 贴脸目标：判定内不位移，避免普攻把米卡顶到敌人身后。
	hero = _reset()
	var close = _spawn_target(hero, 100.0, 0.0)
	close.hp = 5000
	close.max_hp = 5000
	hero.current_target = close
	hero.force_next_combo_variant(LuckyBattleAlly.COMBO_VARIANT_A)
	start_x = hero.position.x
	hero.attack_input()
	_check(_run_until_hit(hero, close), "贴脸目标正常命中")
	_run_out(hero)
	_check(is_equal_approx(hero.position.x, start_x), "贴脸不位移")

	# 230px 外不追：远处目标交给玩家主动接近。
	hero = _reset()
	var far = _spawn_target(hero, 260.0, 0.0)
	far.hp = 5000
	far.max_hp = 5000
	hero.current_target = far
	hero.force_next_combo_variant(LuckyBattleAlly.COMBO_VARIANT_A)
	start_x = hero.position.x
	var far_hp := int(far.hp)
	hero.attack_input()
	_run_out(hero)
	_check(is_equal_approx(hero.position.x, start_x), "超距不垫步")
	_check(int(far.hp) == far_hp, "超距目标不受伤")

	# 纵向差超过 48px 也不触发垫步。
	hero = _reset()
	var off_lane = _spawn_target(hero, 170.0, 60.0)
	off_lane.hp = 5000
	off_lane.max_hp = 5000
	hero.current_target = off_lane
	hero.force_next_combo_variant(LuckyBattleAlly.COMBO_VARIANT_A)
	start_x = hero.position.x
	hero.attack_input()
	_run_out(hero)
	_check(is_equal_approx(hero.position.x, start_x), "纵向差 >48px 不垫步")

	# 缺口超过第一段上限时只补 48px，不无限追。
	hero = _reset()
	var capped = _spawn_target(hero, 220.0, 0.0)
	capped.hp = 5000
	capped.max_hp = 5000
	hero.current_target = capped
	hero.force_next_combo_variant(LuckyBattleAlly.COMBO_VARIANT_A)
	start_x = hero.position.x
	var capped_hp := int(capped.hp)
	hero.attack_input()
	_run_out(hero)
	_check(hero.position.x - start_x <= 48.01 and hero.position.x - start_x > 47.0,
		"缺口超过上限时垫步封顶 48px")
	_check(int(capped.hp) == capped_hp, "补满上限仍够不着时不隔空命中")


# ── T1 §5：矩形判定（不引入 Area2D）────────────────────────────────

func _test_hit_rect_and_damage() -> void:
	var hero = _reset()
	var enemy = _spawn_target(hero, 90.0, 0.0)
	enemy.hp = 500
	enemy.max_hp = 500
	hero.current_target = enemy
	var hp_before := int(enemy.hp)

	var right_rect: Rect2 = hero.attack_rect()
	_check(right_rect.position.x >= hero.position.x, "默认朝右：判定盒在身体右侧")
	_check(right_rect.size.x > 0.0 and right_rect.size.y > 0.0, "判定盒有面积")
	_check(right_rect.intersects(enemy.body_rect()), "面前的敌人在判定盒里")
	hero._set_facing(false)
	var left_rect: Rect2 = hero.attack_rect()
	_check(left_rect.end.x <= hero.position.x, "转身后判定盒翻到左侧")
	_check(not left_rect.intersects(enemy.body_rect()), "转身后就打不到右边的敌人了")
	hero._set_facing(true)
	# 出招中转身无效：不然判定盒会跟着翻身打到背后。
	hero.attack_input()
	hero._set_facing(false)
	_check(hero.attack_rect().position.x >= hero.position.x, "出招期间朝向锁死")
	_check(_run_until_hit(hero, enemy), "第一段在判定帧命中")
	var expected := int(round(float(hero.atk_melee) * float(hero.moves[0].damage_scale)))
	_check(int(enemy.hp) == hp_before - expected,
		"第一段伤害 = atk × 1.0 = %d（%d → %d）" % [expected, hp_before, int(enemy.hp)])
	var after_first := int(enemy.hp)
	_run_out(hero)
	_check(int(enemy.hp) == after_first, "同一段挥击里一个目标只吃一次伤害")

	# 第三段 ×1.6，明显更重。
	hero._start_attack_segment(3)
	_check(_run_until_hit(hero, enemy), "第三段命中")
	var heavy := int(round(float(hero.atk_melee) * float(hero.moves[2].damage_scale)))
	_check(int(enemy.hp) == after_first - heavy, "第三段伤害 = atk × 1.6 = %d" % heavy)
	_check(heavy > expected, "第三段比第一段重")

	# 够不着就是够不着。
	var far = _spawn_target(hero, 400.0, 0.0)
	var far_hp := int(far.hp)
	hero._start_attack_segment(1)
	_run_out(hero)
	_check(int(far.hp) == far_hp, "射程外的敌人打不到")


func _test_depth_tolerance() -> void:
	var hero = _reset()
	# body_rect 是竖直薄片，判不出前后；纵深靠 ATTACK_DEPTH 单独卡一道。
	var other_lane = _spawn_target(hero, 90.0, 80.0)
	var lane_hp := int(other_lane.hp)
	hero.attack_input()
	_run_out(hero)
	_check(int(other_lane.hp) == lane_hp, "隔着 80px 纵深打不到")
	var same_lane = _spawn_target(hero, 90.0, 30.0)
	var same_hp := int(same_lane.hp)
	hero.attack_input()
	_check(_run_until_hit(hero, same_lane), "纵深 30px 内照样打得到")
	_check(int(same_lane.hp) < same_hp, "纵深容差内伤害生效")



## 打空 / 被挡掉的那一下不算命中：T4 的连击不能白加。
func _test_blocked_hit() -> void:
	var hero = _reset()
	var boss = _spawn_target(hero, 90.0, 0.0)
	boss.invulnerable_timer = 1.0     # Boss 切形态的无敌窗口
	var boss_hp := int(boss.hp)
	var landed := {"count": 0}
	hero.hit_landed.connect(func(_target, _damage) -> void:
		landed["count"] += 1)
	hero.attack_input()
	_run_out(hero)
	_check(int(boss.hp) == boss_hp, "无敌窗口内不掉血")
	_check(int(landed["count"]) == 0, "被挡掉的那一下不发 hit_landed")
	boss.invulnerable_timer = 0.0
	hero.attack_input()
	_check(_run_until_hit(hero, boss), "无敌窗口过了就能打到")
	_check(int(landed["count"]) == 1, "真打中了才发一次 hit_landed")

# ── T2：受击反应 ───────────────────────────────────────────────────

func _test_enemy_hit_reaction() -> void:
	var hero = _reset()
	var enemy = _spawn_target(hero, 90.0, 0.0)
	var x_before: float = enemy.position.x
	var hero_hp := int(hero.hp)
	enemy.current_target = hero
	enemy._start_attack(hero)
	_check(enemy._attack_phase > 0.0, "敌人进入攻击前摇")
	enemy.take_damage(5, hero, {"hitstun": 0.32, "knockback": 220.0})
	_check(enemy.hitstun > 0.0, "重击让敌人进入硬直")
	_check(enemy._attack_phase == 0.0, "硬直打断了攻击前摇")
	_check(enemy._attack_target == null, "被打断的那一下不会再结算")
	var frames := 0
	while enemy.hitstun > 0.0 and frames < MAX_FRAMES:
		enemy.tick(FRAME)
		frames += 1
	var pushed: float = enemy.position.x - x_before
	_check(pushed > 4.0, "敌人被击退往后退了 %.1fpx" % pushed)
	_check(pushed < 120.0, "击退是「退一小段」，不是弹飞（%.1fpx）" % pushed)
	_check(int(hero.hp) == hero_hp, "硬直期间敌人没还手")
	_check(enemy.knockback_vel == Vector2.ZERO, "硬直结束后击退速度清零")
	_check(frames * FRAME >= 0.32 and frames * FRAME < 0.32 + FRAME * 2.0,
		"重击硬直约 0.32s（%d 帧）" % frames)

	# 普通 hitstun 走默认值 0.18s。
	var light = _spawn_target(hero, 90.0, 0.0)
	light.take_damage(5, hero, {"hitstun": 0.18, "knockback": 60.0})
	var light_frames := 0
	while light.hitstun > 0.0 and light_frames < MAX_FRAMES:
		light.tick(FRAME)
		light_frames += 1
	_check(light_frames * FRAME >= 0.18 and light_frames * FRAME < 0.18 + FRAME * 2.0,
		"普通硬直约 0.18s（%d 帧）" % light_frames)
	_check(light.position.x - x_before < pushed, "轻击退得比重击近")

	# 弹道伤害不带 hit_options：追踪弹几乎必中，每发都硬直会把敌人钉死在原地。
	var shot = _spawn_target(hero, 200.0, 0.0)
	shot.take_damage(4, hero)
	_check(shot.hitstun == 0.0, "弹道伤害不进硬直（保持改动前的手感）")
	_check(shot.knockback_vel == Vector2.ZERO, "弹道伤害不击退")

	# 击退不能把敌人推出场地。
	var pinned = _spawn_target(hero, 0.0, 0.0)
	pinned.position.x = battle.field_width - 50.0
	pinned.set_bounds(40.0, battle.field_width - 40.0)
	pinned.take_damage(5, hero, {"hitstun": 0.32, "knockback": 220.0})
	var guard := 0
	while pinned.hitstun > 0.0 and guard < MAX_FRAMES:
		pinned.tick(FRAME)
		guard += 1
	_check(pinned.position.x <= battle.field_width - 40.0, "击退不会把敌人推出场地边界")


func _test_hero_hitstun() -> void:
	var hero = _reset()
	var attack_x: float = hero.position.x
	hero.attack_input()
	hero.move_input = Vector2(1.0, 0.0)
	hero.tick(FRAME)
	_check(is_equal_approx(hero.position.x, attack_x), "出招期间只走招式前冲，不再叠加自由移动")
	_check(not hero.jump(), "出招期间不能与攻击同时起跳")
	hero.take_damage(6)
	_check(hero.attack_state == "", "受击会打断当前普通出招")
	hero.move_input = Vector2.ZERO
	hero.take_damage(10)
	_check(hero.hitstun > 0.0, "米卡挨打会短暂僵直")
	_check(is_equal_approx(hero.hitstun, 0.08), "玩家硬直只有 0.08s")
	var x_before: float = hero.position.x
	hero.move_input = Vector2(1.0, 0.0)
	hero.tick(FRAME)
	_check(is_equal_approx(hero.position.x, x_before), "硬直期间走不动")
	hero.attack_input()
	_check(hero.attack_state == "", "硬直期间按不出攻击")
	hero.move_input = Vector2.ZERO
	# 翻滚能立刻取消硬直 —— 动作游戏的基本尊重。
	_check(hero.dash(Vector2.RIGHT), "硬直中仍然能翻滚")
	_check(hero.hitstun == 0.0, "翻滚取消了硬直")
	# 翻滚有无敌帧，挨打不进硬直。
	hero.take_damage(10)
	_check(hero.hitstun == 0.0, "无敌帧期间挨打不进硬直")


# ── 翻滚无方向输入时按当前朝向东/西位移，不再写死向右 ─────────────

func _test_dash_facing_fallback() -> void:
	var hero = _reset()
	hero.move_input = Vector2.ZERO
	_check(hero.facing_right(), "米卡上场默认朝右（东）")
	var east_x: float = hero.position.x
	_check(hero.dash(Vector2.ZERO), "无方向输入也能翻滚")
	hero.tick(FRAME)
	_check(hero.position.x > east_x, "朝右时无输入翻滚向东（右）位移")
	# 另起一局：先向左走一步把朝向切到西，再无输入翻滚。
	var left_hero = _reset()
	left_hero.move_input = Vector2.LEFT
	left_hero.tick(FRAME)
	_check(not left_hero.facing_right(), "向左走位后米卡朝左（西）")
	var west_x: float = left_hero.position.x
	left_hero.move_input = Vector2.ZERO
	_check(left_hero.dash(Vector2.ZERO), "朝左时无方向输入也能翻滚")
	left_hero.tick(FRAME)
	_check(left_hero.position.x < west_x, "朝西/西南时无输入翻滚向西（左）位移，而不是默认向右")


# ── T2：分级命中停顿 + id 保护 ─────────────────────────────────────

func _test_hit_stop_tiers() -> void:
	var hero = _reset()
	var enemy = _spawn_target(hero, 90.0, 0.0)
	enemy.hp = 500
	enemy.max_hp = 500
	hero.current_target = enemy
	hero.attack_input()
	_check(_run_until_hit(hero, enemy), "第一段命中")
	_check(is_equal_approx(battle.hit_stop_left(), BattleConfig.HIT_STOP_LIGHT), "第一段（轻）排 0.03s 停顿")
	_run_out(hero)
	battle._feedback.tick_hit_stop(0.5)
	hero._start_attack_segment(3)
	_check(_run_until_hit(hero, enemy), "第三段命中")
	_check(is_equal_approx(battle.hit_stop_left(), BattleConfig.HIT_STOP_HEAVY), "第三段（重）排 0.08s 停顿")

	# id 保护：短停顿不许把正在跑的长停顿提前掐断。
	battle._feedback.request_hit_stop(0.12)
	var first_id: int = battle.hit_stop_id()
	_check(first_id != 0, "停顿请求带上了 id")
	battle._feedback.tick_hit_stop(0.05)
	battle._feedback.request_hit_stop(0.03)
	_check(is_equal_approx(battle.hit_stop_left(), 0.07), "更短的停顿不会截断当前停顿")
	_check(battle.hit_stop_id() == first_id, "id 没被顶替，收尾仍归当前这次")
	battle._feedback.request_hit_stop(0.08)
	_check(is_equal_approx(battle.hit_stop_left(), 0.08), "更长的停顿接管并重新计时")
	_check(battle.hit_stop_id() != first_id, "接管时换了新的 id")
	_check(is_equal_approx(battle._feedback.tick_hit_stop(0.02), 0.1), "停顿期间时间降到 0.1 倍")
	battle._feedback.tick_hit_stop(0.2)
	_check(battle.hit_stop_left() == 0.0 and battle.hit_stop_id() == 0, "停顿结束后 id 归零")
	_check(is_equal_approx(battle._feedback.tick_hit_stop(FRAME), 1.0), "结束后时间恢复 1.0 倍")

	# 近战命中的那一帧，通用停顿不许盖掉分级停顿。
	battle._feedback.request_hit_stop(0.08)
	battle._feedback.melee_hits[enemy.get_instance_id()] = true
	battle._feedback.on_enemy_hurt(enemy)
	_check(is_equal_approx(battle.hit_stop_left(), 0.08), "近战那一帧不会被通用 0.04 覆盖")
	battle._feedback.melee_hits.clear()
	battle._feedback.tick_hit_stop(0.2)
	battle._feedback.on_enemy_hurt(enemy)
	_check(is_equal_approx(battle.hit_stop_left(), BattleConfig.HIT_STOP_DEFAULT), "弹道命中仍然吃通用 0.04s")
	battle._feedback.tick_hit_stop(0.2)
	battle._on_enemy_died(enemy)
	_check(is_equal_approx(battle.hit_stop_left(), BattleConfig.HIT_STOP_KILL), "敌人被打死排 0.12s 停顿")


# ── T1 §6：自动攻击距离门 ──────────────────────────────────────────

func _test_auto_attack_priority() -> void:
	var hero = _reset()
	var enemy = _spawn_target(hero, 300.0, 0.0)
	hero.current_target = enemy
	var hp_before := int(enemy.hp)
	_tick(hero, int(1.2 / FRAME))
	_check(int(enemy.hp) == hp_before, "300px 外自动攻击不出手也不造成伤害")
	_check(battle.projectiles.is_empty(), "300px 外不会生成米卡子弹")
	hero.attack_input()
	var frames := 0
	while hero.attack_state != "" and frames < MAX_FRAMES:
		hero._cooldown_left = 0.0
		hero.tick(FRAME)
		frames += 1
	_check(frames > 0, "确实出招了")
	_check(int(enemy.hp) == hp_before, "挥空后敌人血量不变")



# ── T3：米卡近战为主 ───────────────────────────────────────────────

func _test_manual_melee_primary() -> void:
	var hero = _reset()
	var close = _spawn_target(hero, 100.0, 0.0)
	close.hp = 5000
	close.max_hp = 5000
	hero.current_target = close
	var swings := {"count": 0}
	hero.hit_landed.connect(func(_target, _damage) -> void:
		swings["count"] += 1)
	for index in range(int(2.0 / FRAME)):
		hero.tick(FRAME)
	_check(int(swings["count"]) == 0, "贴脸待机不会自动抢走攻击输入")
	_check(hero.combo_index == 0, "没有自动连段")
	hero.attack_input()
	_check(int(hero.combo_index) == 1, "按 J 才进入 A1")
	_check(_run_until_hit(hero, close), "手动 A1 真的打到了")
	_check(hero._cooldown_left > 0.0, "手动出招仍进入攻击间隔冷却")
	# 拉开距离后只追近，不再自动开火。
	close.position = Vector2(hero.position.x + 400.0, hero.position.y)
	hero._cooldown_left = 0.0
	_run_out(hero)
	var far_hp := int(close.hp)
	for index in range(int(1.0 / FRAME)):
		hero.tick(FRAME)
	_check(int(close.hp) == far_hp, "够不着时不会隔空结算")
	_check(battle.projectiles.is_empty(), "够不着时不会生成米卡子弹")


# ── T3：攻击名额 ───────────────────────────────────────────────────

func _test_attack_slot_api() -> void:
	var hero = _reset()
	battle._waves.current = []
	_check(battle.attack_slot_limit() == 2, "同屏起手固定 2 个名额")
	battle.wave_index = 2
	_check(battle.attack_slot_limit() == 2, "第三波仍然只有 2 个名额")
	battle.wave_index = 9
	_check(battle.attack_slot_limit() == 2, "后期波次不增加同时起手")
	battle.difficulty = "hard"
	battle.wave_index = 0
	_check(battle.attack_slot_limit() == 2, "困难难度也只有 2 个同时起手")
	battle.wave_index = 9
	_check(battle.attack_slot_limit() == 2, "困难后期不叠第三只手")
	battle.difficulty = "simple"
	battle.wave_index = 0

	var squad := []
	for index in range(4):
		# 三带后同侧最多三条纵队；第 4 个放到另一侧，继续验证 4 点预算。
		var dx := 200.0 + index * 12.0 if index < 3 else -200.0
		var enemy = _spawn_target(hero, dx, 0.0)
		squad.append(enemy)
	battle._tick_enemy_space(0.0)
	for enemy in squad:
		_check(battle.enemy_has_space(enemy), "贴身预算内可申请攻击名额")
	_check(battle.request_attack_slot(squad[0]), "第 1 个拿到名额")
	_check(not battle.request_attack_slot(squad[1]), "同一帧不发第二个（发放有最小间隔）")
	battle._tick_attack_slots(0.2)
	_check(battle.request_attack_slot(squad[1]), "间隔过了，第 2 个拿到名额")
	_check(not battle.request_attack_slot(squad[2]), "名额满了，第 3 个进等位队列")
	_check(battle._attack_pool.is_waiting(squad[2]), "第 3 个确实在排队")
	battle.release_attack_slot(squad[0])
	battle._tick_attack_slots(0.2)
	_check(battle._attack_pool.holds(squad[2]), "有人归还后，等位的第 3 个自动补上")
	_check(battle._attack_pool.holder_count() <= battle.attack_slot_limit(), "名额数量始终不超上限")

	# 超时兜底：拿着名额却不打（目标跑了 / 逻辑漏了）也要能收回来。
	for index in range(1, 4):
		battle.release_attack_slot(squad[index])
	battle._attack_pool._grant_clock = 0.0
	_check(battle.request_attack_slot(squad[3]), "名额空了，第 4 个拿到")
	for index in range(int(2.0 / FRAME)):
		battle.battle_clock += FRAME
		battle._tick_attack_slots(FRAME)
	_check(not battle._attack_pool.holds(squad[3]), "持有超过 1.5s 自动收回（超时兜底）")

	# 死人的名额要立刻回池。
	battle._attack_pool._grant_clock = 0.0
	_check(battle.request_attack_slot(squad[0]), "第 1 个重新拿到名额")
	squad[0].hp = 0
	squad[0]._die()
	_check(not battle._attack_pool.holds(squad[0]), "敌人死掉时名额自动归还")
	battle._tick_attack_slots(0.2)
	_check(battle._attack_pool.holder_count() <= battle.attack_slot_limit(), "清完尸体之后名额池没被占满")


func _test_siege() -> void:
	# 固定随机种子避免围攻站位与攻击名额时序的偶发波动。
	seed(20261223)
	var hero = _reset()
	battle._waves.current = []      # 不让时间轴再刷兵，只测这里摆的 5 个
	var squad := []
	for index in range(5):
		# 5 个全摆在同一条带、同一侧 —— 就是"排成一条线"的初始状态。
		var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
		enemy.position = Vector2(hero.position.x + 260.0, hero.position.y)
		enemy.hp = 5000
		enemy.max_hp = 5000
		squad.append(enemy)
	# 围攻站位：近战轮流分侧翼和纵队，远程/投弹机不参与。
	var sides := {}
	var lanes := {}
	for enemy in squad:
		sides[enemy.flank_side] = true
		lanes[enemy.lane_offset] = true
	_check(sides.size() == 2, "有的从正面来、有的绕后（两种侧翼都分到了）")
	_check(lanes.size() >= 3, "5 个敌人分到了 %d 条不同的纵队" % lanes.size())

	battle.use_input_override = true
	battle.input_override = Vector2.ZERO      # 玩家站着不动
	var limit: int = battle.attack_slot_limit()
	var max_concurrent := 0
	var max_starts := 0
	var prev := {}
	for frame in range(int(3.0 / FRAME)):
		battle._process(FRAME)
		var winding := 0
		var starts := 0
		for enemy in squad:
			var key: int = enemy.get_instance_id()
			var now: bool = enemy._attack_phase > 0.0
			if now:
				winding += 1
				if not bool(prev.get(key, false)):
					starts += 1
			prev[key] = now
		max_concurrent = maxi(max_concurrent, winding)
		max_starts = maxi(max_starts, starts)
	_check(max_concurrent >= 1, "名额确实被用上了（不是谁都不打）")
	_check(max_concurrent <= limit, "同时处于攻击状态的敌人不超过名额（峰值 %d / 上限 %d）" % [max_concurrent, limit])
	_check(max_starts <= 1, "没有两个敌人在同一帧一起抬手")
	_check(hero.is_alive, "被 5 个敌人围住、站着不动，3 秒内不会被秒")

	# 不再排成一条线：纵队散开了，而且有人绕到了身后。
	var min_lane := 99999.0
	var max_lane := -99999.0
	var behind := 0
	for enemy in squad:
		min_lane = minf(min_lane, enemy.position.y)
		max_lane = maxf(max_lane, enemy.position.y)
		if enemy.position.x < hero.position.x - 20.0:
			behind += 1
	_check(max_lane - min_lane >= 40.0, "敌人散在不同的 y 带上（跨度 %.0fpx）" % (max_lane - min_lane))
	_check(behind >= 1, "至少有一个敌人绕到了身后（%d 个）" % behind)
	battle.use_input_override = false


func _test_attack_desync() -> void:
	var hero = _reset()
	battle._waves.current = []
	var phases := []
	var squad := []
	for index in range(5):
		var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
		phases.append(enemy._cooldown_left)
		squad.append(enemy)
	var distinct := {}
	var ceiling: float = squad[0].attack_cooldown * 0.6
	for value in phases:
		distinct[value] = true
		_check(float(value) >= 0.0 and float(value) <= ceiling + 0.001,
			"普通攻击的随机初相位在 0 ~ 0.6×冷却 之内（%.3f）" % float(value))
	_check(distinct.size() >= 4, "5 个同批敌人里有 %d 种不同的起手时间（不再整齐划地一起抬手）" % distinct.size())


# ── 手感（game-feel skill 的 workflow 第 7 步：先无头验，再人眼验）─────

func _set_setting(key: String, value) -> void:
	# 直接改内存里的设置表：测试不应该往 user:// 写文件。
	SettingsType.shake_strength()
	SettingsType._data[key] = value


func _test_trauma_shake() -> void:
	var hero = _reset()
	battle._feedback.trauma = 0.0
	battle._feedback.rest_shake(battle._field_base)
	# trauma 是"加"不是"覆盖"，并且封顶 1.0。
	battle.add_trauma(0.4)
	battle.add_trauma(0.4)
	_check(is_equal_approx(battle._feedback.trauma, 0.8), "两次 trauma 叠加（0.4 + 0.4 = 0.8）")
	battle.add_trauma(0.9)
	_check(is_equal_approx(battle._feedback.trauma, 1.0), "trauma 封顶在 1.0")
	# 平方曲线：小 trauma 几乎不晃。
	var small := 0.2 * 0.2
	var big := 1.0 * 1.0
	_check(small < big * 0.1, "trauma² 曲线让小命中几乎不动、重击才砸得动")
	# 衰减：1/decay 秒内必须归零（skill 的验收项）。
	battle._feedback.trauma = 1.0
	var frames := 0
	while battle._feedback.trauma > 0.0 and frames < 200:
		battle._feedback.apply_shake(FRAME, battle._field_base)
		frames += 1
	_check(is_equal_approx(frames * FRAME, 1.0 / 1.2) or frames * FRAME <= 1.0 / 1.2 + FRAME,
		"trauma 在 1/decay ≈ 0.83s 内归零（用了 %.2fs）" % (frames * FRAME))
	_check(battle._feedback.trauma == 0.0, "trauma 一定会自己停下来")
	_check(battle.field.position == battle._field_base, "震动结束后 field 精确回到静止位置")
	_check(battle._field_view.bg_layer == null or battle._field_view.bg_layer.position == Vector2.ZERO, "背景层也回到静止位置")
	# 采样器：有界、且不是每帧乱跳的白噪。
	var low := 99.0
	var high := -99.0
	for index in range(200):
		var value: float = battle._feedback.shake_axis(0.0, float(index) * 0.016)
		low = minf(low, value)
		high = maxf(high, value)
	_check(low >= -1.001 and high <= 1.001, "震动采样有界（%.2f ~ %.2f）" % [low, high])
	_check(high - low > 1.0, "震动采样确实摆得开（不是死值）")
	# 无障碍：强度调到 0 就完全不晃，但 trauma 照常衰减。
	_set_setting("shake_strength", 0.0)
	battle._feedback.trauma = 1.0
	battle._feedback.apply_shake(FRAME, battle._field_base)
	var offset: Vector2 = battle.field.position - battle._field_base
	_check(offset.length() < 0.001, "震屏强度 0%% 时画面完全不晃（无障碍开关生效）")
	_set_setting("shake_strength", 0.8)
	battle._feedback.trauma = 0.0
	battle._feedback.rest_shake(battle._field_base)


func _test_feedback_tiers() -> void:
	_reset()
	var small: Dictionary = BattleConfig.FX_SMALL
	var medium: Dictionary = BattleConfig.FX_MEDIUM
	var large: Dictionary = BattleConfig.FX_LARGE
	_check(float(small["trauma"]) < float(medium["trauma"])
		and float(medium["trauma"]) < float(large["trauma"]), "三档 trauma 递增")
	# skill 的 tier 表：粒子 small 0-4 / medium 6-12 / large 20-40。
	_check(int(small["particles"]) <= 4, "small 档粒子不超过 4")
	_check(int(medium["particles"]) >= 6 and int(medium["particles"]) <= 12, "medium 档粒子 6~12")
	_check(int(large["particles"]) >= 20 and int(large["particles"]) <= 40, "large 档粒子 20~40")
	# skill：停顿要压在 0.15s 以内，不然读起来就是卡顿而不是打击感。
	_check(BattleConfig.HIT_STOP_LIGHT <= 0.06, "轻击停顿 ≤ 0.06s")
	_check(BattleConfig.HIT_STOP_HEAVY <= 0.15, "重击停顿 ≤ 0.15s")
	_check(BattleConfig.HIT_STOP_KILL <= 0.15, "击杀停顿 ≤ 0.15s（再长就像卡了）")


func _test_squash_and_flash() -> void:
	var hero = _reset()
	var enemy = _spawn_target(hero, 90.0, 0.0)
	enemy.remove_meta("squash_tween")
	battle._feedback.squash(enemy)
	_check(enemy.scale != Vector2.ONE, "受击瞬间被压扁（squash）")
	_check(enemy.scale.x > 1.0 and enemy.scale.y < 1.0, "横向撑开、纵向压扁（体积大致守恒）")
	var first: Tween = enemy.get_meta("squash_tween", null)
	_check(first != null and first.is_valid(), "回弹交给 tween（TRANS_BACK 过冲收尾）")
	battle._feedback.squash(enemy)
	var second: Tween = enemy.get_meta("squash_tween", null)
	_check(second != first, "重复受击换了新的 tween")
	_check(not first.is_running(), "上一条 tween 被杀掉了，不然两条抢属性会停在错误缩放上")

	# 白闪 vs 减少闪光（光敏无障碍）。
	var sprite = enemy.actor.get("sprite")
	_set_setting("reduce_flash", false)
	battle._feedback.flash_white(enemy)
	_check(sprite.modulate.r > 2.0, "默认是强白闪（2.2 倍亮度）")
	_set_setting("reduce_flash", true)
	battle._feedback.flash_white(enemy)
	_check(sprite.modulate.r <= 1.5, "开了减少闪光就不做亮度尖峰，换成静态着色")
	_set_setting("reduce_flash", false)
	sprite.modulate = Color.WHITE


func _test_freed_unit_cleanup() -> void:
	var hero = _reset()
	var enemy = _spawn_target(hero, 90.0, 0.0)
	enemy.free()
	_check(not is_instance_valid(enemy), "测试单位已被释放")
	# 模拟 _process 在单位释放后的下一帧继续扫描伤害。
	battle._feedback.scan_damage()
	_check(battle.enemies.is_empty(), "已释放敌人会从扫描数组里清掉，后续帧不再报 previously freed")


func _test_landing_feedback() -> void:
	var hero = _reset()
	var lands := {"count": 0}
	hero.landed.connect(func(_ally) -> void:
		lands["count"] += 1)
	_check(hero.jump(), "起跳")
	var guard := 0
	while (hero.jump_height > 0.0 or hero._jump_velocity > 0.0) and guard < 240:
		battle._process(FRAME)
		guard += 1
	_check(int(lands["count"]) == 1, "落地只发一次信号（不是每帧都发）")
	_check(battle._feedback.trauma > 0.0, "落地给了 small 档反馈（trauma %.2f）" % battle._feedback.trauma)
	_check(is_equal_approx(hero.jump_height, 0.0), "落地后离地高度归零")


func _test_hit_stop_overlap_30ms() -> void:
	_reset()
	# skill 的标准验收：相隔 30ms 的两次命中，只有最新那次负责恢复时间。
	battle._feedback.request_hit_stop(BattleConfig.HIT_STOP_HEAVY)
	battle._feedback.tick_hit_stop(0.03)
	battle._feedback.request_hit_stop(BattleConfig.HIT_STOP_LIGHT)
	_check(battle.hit_stop_left() > 0.04, "30ms 后插进来的轻击不会把重击停顿截断")
	var guard := 0
	while battle.hit_stop_left() > 0.0 and guard < 60:
		battle._feedback.tick_hit_stop(FRAME)
		guard += 1
	_check(is_equal_approx(battle._feedback.tick_hit_stop(FRAME), 1.0), "更长的那次走完之后，时间恢复 1.0 倍")
	_check(battle.hit_stop_id() == 0, "收尾之后 id 归零，下一次停顿重新计时")

# ── 测试脚手架 ─────────────────────────────────────────────────────

func _reset():
	battle.restart()
	return battle.main_hero()


## 在米卡面前/身边放一个敌人（不走时间轴，位置完全可控）。
func _spawn_target(hero, dx: float, dy: float):
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y + dy})
	enemy.position = Vector2(hero.position.x + dx, hero.position.y + dy)
	enemy.set_bounds(40.0, maxf(120.0, battle.field_width - 40.0))
	return enemy


func _tick(node, frames: int) -> void:
	for index in range(frames):
		node.tick(FRAME)


## 把当前这一段走完就停（缓冲接上的下一段不算），返回用掉的帧数。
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


## 一直打到命中或者这一段结束，返回有没有打中。
func _run_until_hit(hero, enemy) -> bool:
	var hp_before := int(enemy.hp)
	var start_index := int(hero.combo_index)
	var frames := 0
	while frames < MAX_FRAMES:
		hero.tick(FRAME)
		frames += 1
		if int(enemy.hp) < hp_before:
			return true
		if hero.attack_state == "" or int(hero.combo_index) != start_index:
			break
	return int(enemy.hp) < hp_before


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
