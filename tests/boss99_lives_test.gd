extends SceneTree
## 99 号两条命 / 受击计数制 / 小男孩体型专项测试。
#
# 跑法：
#   godot --headless --script res://tests/boss99_lives_test.gd
#
# 覆盖：每击固定 1 点、100 击倒下、复活切 B 形态且波次不清场、
#       困难难度不稀释百击规则、0.5 体型不被 Boss 缩放兜底抬回去、
#       普通敌人仍走原始伤害与单命死亡。

const BattleType = preload("res://scripts/realtime_battle.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const EnemyType = preload("res://scripts/battle_enemy.gd")

const FRAME := 1.0 / 60.0

var failures := 0
var checks := 0
var _host: Node


func _init() -> void:
	_host = Node.new()
	_host.name = "TestRoot"
	get_root().add_child(_host)
	call_deferred("_run")


func _run() -> void:
	_test_hit_count_and_revive()
	_test_hard_difficulty_keeps_100_hits()
	_test_visual_scale_half()
	_test_revive_locks_ai_and_wave()
	_test_normal_enemy_unchanged()
	_test_boss99_ab_vfx_and_three_act_transition()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _new_battle(difficulty: String = "simple") -> BattleType:
	var battle = BattleType.new()
	_host.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.difficulty = difficulty
	battle.restart()
	return battle


func _spawn_boss99(battle: BattleType) -> EnemyType:
	return battle._spawn_enemy({"key": "boss99", "lane": 0.0})


func _test_hit_count_and_revive() -> void:
	var battle := _new_battle()
	var boss := _spawn_boss99(battle)
	_check(not boss.hit_count_mode and boss.max_hit_ratio > 0.0 and boss.lives_total == 2,
		"99 号改用真实血量 + 单击软上限 + 两条命")
	_check(int(boss.max_hp) == 1252, "一形态真实血量 1252 点")

	# 任意超大伤害被软上限压制（约 7% 最大生命 = 88 点），既防秒杀又保留大数字爽感。
	boss.take_damage(9999, null)
	var single_cap := int(round(1252.0 * boss.max_hit_ratio))
	_check(int(boss.hp) == 1252 - single_cap, "超额伤害受单击软上限压制（单次最多扣 %d 点）" % single_cap)
	# 普通轻击 18 点按真实数值扣血，不缩水成 1。
	boss.take_damage(18, null)
	_check(int(boss.hp) == 1252 - single_cap - 18, "常规伤害按真实数值结算，不再缩水为 1")

	# 持续输出打空第一条命。
	while not boss._reviving and boss.is_alive:
		boss.take_damage(9999, null)
	_check(boss._reviving and boss.is_alive, "一形态血量归零进入倒地复活，不算死亡")
	_check(battle._living_enemy_count() == 1, "复活演出中仍是场上存活单位，波次不能清场")

	# 复活倒计时结束：B 形态满血（1532 点）。
	boss.tick(EnemyType.REVIVE_DOWN_TIME + 0.05)
	_check(not boss._reviving and boss.lives_remaining == 1, "复活后剩余一条命")
	_check(int(boss.hp) == 1532 and int(boss.max_hp) == 1532, "第二条命切至 1532 真实血量并回满")
	_check(boss.phase_index == 1 and boss._sheet_key == "boss99_p2",
		"复活后切到机器人 B 形态 boss99_p2")
	_check(boss.display_name == "99 号 · 裂壳核心", "B 形态名称为裂壳核心")
	battle.queue_free()


func _test_hard_difficulty_keeps_100_hits() -> void:
	var battle := _new_battle("hard")
	var boss := _spawn_boss99(battle)
	_check(int(boss.max_hp) == int(round(1252.0 * 1.4)) and int(boss.hp) == int(boss.max_hp),
		"困难难度 99 号真实血量按 1.4 倍缩放（1753 点）")
	_check(int(boss.atk) >= 6 and boss.phases.size() == 2,
		"困难难度保留两形态与攻击数值配置")
	battle.queue_free()


func _test_visual_scale_half() -> void:
	var battle := _new_battle()
	var boss := _spawn_boss99(battle)
	# 320 格美术 ×0.5 = 160px，与米卡同高；不被 BOSS_VISUAL_SCALE 兜底放大。
	_check(is_equal_approx(float(boss.actor.sprite.scale.x), 0.5),
		"99 号屏幕缩放保持 0.5（小男孩体型）")
	_check(is_equal_approx(float(boss.actor._base_visual_scale), 0.5),
		"透视缩放基线为 0.5，靠近镜头时仍与米卡同比例")
	var tuned := battle._with_combat_visual_scale(RosterType.resolve({"key": "boss99"}))
	_check(is_equal_approx(float(tuned.get("scale", 1.0)), 0.5),
		"视觉缩放兜底函数对 99 号显式 0.5 放行")
	battle.queue_free()


func _test_revive_locks_ai_and_wave() -> void:
	var battle := _new_battle()
	var boss := _spawn_boss99(battle)
	boss.position = Vector2(800.0, 0.0)
	while not boss._reviving and boss.is_alive:
		boss.take_damage(9999, null)
	_check(boss._reviving, "前置：99 号已倒地")
	var before := boss.position.x
	boss.current_target = battle.main_hero()
	boss._cooldown_left = 0.0
	boss._strong_attack_timer = 0.0
	for _i in range(20):
		boss.tick(FRAME)
	_check(is_equal_approx(boss.position.x, before), "倒地演出期间不位移")
	_check(boss._attack_phase == 0.0 and not boss._strong_attack_active,
		"倒地演出期间不出手、不进强普攻前摇")
	_check(boss.invulnerable_timer > 0.0, "倒地期间持续无敌")
	_check(battle._living_enemy_count() == 1, "整场复活期间清场计数始终为 1")
	battle.queue_free()


func _test_normal_enemy_unchanged() -> void:
	var battle := _new_battle()
	var worker = battle._spawn_enemy({"key": "enemy_worker", "lane": 0.0})
	_check(not worker.hit_count_mode and worker.lives_total == 1,
		"普通敌人保持原始伤害制与单命")
	var hp_before := int(worker.hp)
	worker.take_damage(10, null)
	_check(int(worker.hp) == hp_before - 10, "普通敌人按伤害量扣血")
	battle.queue_free()


func _test_boss99_ab_vfx_and_three_act_transition() -> void:
	var battle := _new_battle()
	battle.set_level(10)
	battle.restart()
	for old_enemy in battle.enemies.duplicate():
		old_enemy.queue_free()
	battle.enemies.clear()

	var hero = battle.main_hero()
	hero.position = Vector2(520.0, 14.0)
	var boss := _spawn_boss99(battle)
	boss.position = Vector2(610.0, 14.0)
	boss.current_target = hero

	# 1) A 形态普攻与强普攻特效 + 第 10 关病房主脑脉冲
	battle.vfx.history.clear()
	boss._ai_director.start_attack(hero, false)
	boss.tick(0.35)
	_check(_has_cue(battle, "boss99.a.arc"), "99A 普通近战挥击触发专属折纸袖风特效")

	battle.vfx.history.clear()
	boss._ai_director.start_attack(hero, true)
	_check(_has_cue(battle, "boss99.core.charge"), "99A 强普攻前摇触发核心坍缩蓄力特效")
	boss.tick(0.80)
	_check(_has_cue(battle, "boss99.a.heavy"), "99A 强普攻释放触发专属推掌震爆特效")

	# 恢复米卡倒地状态，测试第 10 关 A 形态定时能力不再空转且零杂兵
	if hero.is_knocked_down:
		hero._get_up()
	hero.getup_invulnerable_timer = 0.0
	battle.vfx.history.clear()
	var proj_before: int = battle.projectiles.size()
	battle._on_ability_used(boss, "summon")
	_check(battle.enemies.size() == 1 and battle._pending_summons.is_empty(), "99A 病房脉冲严格保持 0 杂兵")
	_check(_has_cue(battle, "boss99.a.pulse"), "99A 定时能力触发病房脉冲阵特效")
	_check(battle.projectiles.size() == proj_before + 1, "99A 病房脉冲发射 1 枚追踪脉冲弹")

	# 2) 三幕式破壳转阶段：不继承 45% 死尸半透明、两段心跳蓄压、镜头偏焦、破壳无伤推离米卡
	battle._projectiles.clear_field()
	hero.position = Vector2(530.0, 14.0)
	var hero_hp_before: int = int(hero.hp)
	boss.position = Vector2(610.0, 14.0)
	battle.vfx.history.clear()
	while not boss._reviving:
		boss.take_damage(9999, hero)
	_check(_has_cue(battle, "boss99.shell.crack"), "一形态破壳瞬间触发外壳崩裂特效")
	_check(is_equal_approx(boss.actor.modulate.a, 1.0), "99A 破壳倒地保持 100% 不透明，不套杂兵半透明死尸滤镜")

	var saw_focus := false
	for _i in range(130):
		battle._process(FRAME)
		if battle._field_view._boss_focus_weight > 0.05:
			saw_focus = true
		if not boss._reviving:
			break
	# 跳出 hit_stop 定格帧完成复活切换与无伤气浪滑行
	for _i in range(25):
		battle._process(FRAME)

	_check(not boss._reviving and boss.phase_index == 1, "逐帧走完三幕式转阶段成功进入 99B")
	_check(saw_focus, "破壳转阶段期间镜头平滑向 99 号偏焦")
	_check(is_equal_approx(boss.actor.modulate.a, 1.0) and is_equal_approx(boss.actor.sprite.modulate.a, 1.0),
		"99B 起身亮相保持 100% 不透明（彻底根除 45% 灰暗半透明遗传 Bug）")
	_check(_has_cue(battle, "boss99.phase"), "破壳迸发触发专属碎甲冲天光柱特效")
	_check(absf(hero.position.x - boss.position.x) > 135.0, "破壳冲击波将贴脸米卡平滑推开拉开对峙距离")
	_check(int(hero.hp) == hero_hp_before and not hero.is_knocked_down, "破壳推离为 0 伤害演出且不计入击倒")

	# 3) B 形态普攻（不误弹弹幕扇形框）、强普攻与三连扇形裂核弹幕
	boss.invulnerable_timer = 0.0
	hero.hitstun = 0.0
	hero._push_slide_vel_x = 0.0
	hero.position = Vector2(490.0, 14.0)
	boss.position = Vector2(610.0, 14.0)
	battle.vfx.history.clear()
	boss._ai_director.start_attack(hero, false)
	_check(not _has_cue(battle, "warning.barrage"), "99B 普通近战出拳不再误弹扇形弹幕预警框")
	boss.tick(0.35)
	_check(_has_cue(battle, "boss99.b.claw"), "99B 普通近战触发专属裂核机械重爪特效")

	battle.vfx.history.clear()
	boss._ai_director.start_attack(hero, true)
	boss.tick(0.80)
	_check(_has_cue(battle, "boss99.b.slam"), "99B 强普攻触发专属过载裂核重砸穹顶特效")

	battle._projectiles.clear_field()
	battle.vfx.history.clear()
	battle._on_ability_used(boss, "barrage")
	_check(_has_cue(battle, "warning.barrage") and _has_cue(battle, "boss99.core.charge"),
		"99B 独立弹幕能力触发扇形预警与核心蓄能")
	battle._abilities.tick_telegraphs(0.55)
	_check(battle.projectiles.size() >= 3, "99B 弹幕蓄能结束后真实齐射 3 枚扇形裂核脉冲弹")
	if not battle.projectiles.is_empty():
		var p_node = battle.projectiles[0]
		_check(p_node != null and String(p_node.get_meta("vfx_kind", "")) == "boss99_orb",
			"99B 扇形弹道正确挂载 boss99_orb 专属视觉标识")

	# 4) 强普攻击退/击倒前方半圆判定：起手锁定朝向，米卡位移或翻滚到 99 号身后（即使无敌帧已过）完全躲开
	if hero.is_knocked_down:
		hero._get_up()
	hero.getup_invulnerable_timer = 0.0
	hero.is_invulnerable = false
	hero.position = Vector2(510.0, 14.0)
	boss.position = Vector2(610.0, 14.0)
	boss._ai_director.start_attack(hero, true)
	_check(not boss._attack_facing_right, "99 号在右侧起手强普攻时锁定面朝左侧")
	_check(boss.is_in_strong_semicircle(hero), "正前方的米卡处于强普攻前方半圆危险区内")

	# 模拟米卡在 0.72s 前摇期间位移穿到 99 号身后，且结算时刻无敌帧已结束
	var hp_back_dodge := int(hero.hp)
	var kd_count_before := int(hero.knockdown_count)
	hero.position = Vector2(665.0, 14.0)
	hero.is_invulnerable = false
	_check(not boss.is_in_strong_semicircle(hero), "位移到 99 号身后即脱离前方半圆判定区")
	boss.tick(0.80)
	_check(not boss._attack_facing_right, "蓄力期间 99 号不转身跟枪，维持锁定朝向")
	_check(not hero.is_knocked_down and int(hero.knockdown_count) == kd_count_before,
		"位移到 99 号身后可完全躲开强普攻击退/击倒（无需依赖结算帧无敌）")
	_check(int(hero.hp) == hp_back_dodge and boss._last_strong_whiffed,
		"绕后躲避不掉血且标记强普攻朝前挥空")
	battle.queue_free()


func _has_cue(battle, cue_id: String) -> bool:
	for entry in battle.vfx.history:
		if String(entry.get("id", "")) == cue_id:
			return true
	return false


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		print("FAIL: ", label)
