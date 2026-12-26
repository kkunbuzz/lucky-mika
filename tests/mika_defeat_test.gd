extends SceneTree
## 失败规则：米卡倒下即判负，即使场上还有召唤物。

const BattleType = preload("res://scripts/realtime_battle.gd")
const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var battle = BattleType.new()
	battle.size = Vector2(1600.0, 720.0)
	root.add_child(battle)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()

	battle.summon("shark")
	var mika = battle.main_hero()
	_check(battle.state == "running", "战斗进行中")
	_check(mika != null and mika.is_alive, "米卡存活")

	mika.take_damage(99999)
	_check(not mika.is_alive, "米卡被击倒")
	_check(battle.heroes.size() == 2, "召唤物仍在场")

	battle._process(FRAME)
	_check(battle.state == "lost", "米卡倒下立即判负，不等召唤物")
	_check(battle._all_heroes_dead(), "失败判定成立")
	_check(not mika.auto_free_on_death, "主米卡战败不自动销毁，保留躺地实体与结算统计")
	_check(mika.actor.modulate.a > 0.9, "主米卡战败躺地保持实体可见，不淡出成半透明死尸")
	_check(_has_cue(battle, "hero.defeat.burst"), "战败触发终局重创爆点特效")

	# 推进战败余韵慢镜帧，验证击退抛物线能平稳落定在地面。
	for _i in range(48):
		battle._process(FRAME)
	_check(is_instance_valid(mika) and is_equal_approx(mika.jump_height, 0.0), "战败慢镜期间米卡平稳摔落贴地且未被销毁")
	battle.queue_free()

	_test_knockdown_arc_bounce_and_blink()

	print("MIKA DEFEAT TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_knockdown_arc_bounce_and_blink() -> void:
	var battle = BattleType.new()
	battle.size = Vector2(1600.0, 720.0)
	root.add_child(battle)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()

	var mika = battle.main_hero()
	mika.position = Vector2(520.0, 14.0)
	var boss = battle._spawn_enemy({"key": "boss99", "lane": 14.0})
	boss.position = Vector2(620.0, 14.0)
	var x_before := float(mika.position.x)

	mika.take_damage(12, boss, {"knockdown": true, "strong_attack": true})
	_check(mika.is_knocked_down and mika.is_alive and int(mika.hp) >= 1, "强普攻击倒保底留 1 血")
	_check(mika.last_hit_dir_x < 0.0, "攻击源在右侧时米卡向左击飞")
	_check(battle._feedback.hit_stop_left > 0.0, "米卡被击倒触发重击顿帧")
	_check(_has_cue(battle, "hero.knockdown.slam"), "米卡被击倒触发地面冲击环特效")

	var peak_h := 0.0
	var min_x := x_before
	for _i in range(90):
		mika.tick(FRAME)
		peak_h = maxf(peak_h, float(mika.jump_height))
		min_x = minf(min_x, float(mika.position.x))
		if not mika.is_knocked_down:
			break
	_check(peak_h > 15.0, "击倒带有真实离地抛物线跃起")
	_check(min_x < x_before - 40.0, "击倒带有明显向后击飞滑行距离")
	_check(int(mika._kd_bounces) >= 1, "击倒抛物线触地产生二次弹跳")
	_check(not mika.is_knocked_down and mika.getup_invulnerable_timer > 0.0, "倒地结束自动起身并进入无敌窗口")

	var saw_blink_dim := false
	while mika.getup_invulnerable_timer > 0.0:
		mika.tick(FRAME)
		if mika.actor != null and mika.actor.sprite != null and mika.actor.sprite.modulate.a < 0.8:
			saw_blink_dim = true
	mika.tick(FRAME)
	_check(saw_blink_dim, "起身无敌窗口期间角色高频闪烁提示")
	_check(is_equal_approx(mika.actor.sprite.modulate.a, 1.0), "起身无敌结束后透明度精确恢复 1.0")
	battle.queue_free()


func _has_cue(battle, cue_id: String) -> bool:
	for entry in battle.vfx.history:
		if String(entry.get("id", "")) == cue_id:
			return true
	return false


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	push_error("FAIL: " + label)
