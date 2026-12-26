extends SceneTree
## 2026-12-20 实玩反馈四项回归验收：
##   1. GO ▸ 推进段（无敌人）米卡与宠物跑动姿态必须持续为 walk，停下切回 idle（覆盖 60Hz & 120Hz）；
##   2. 战斗区单向门 + 远程/投弹停位夹紧 + 镜头锁区，杜绝右空气墙与墙外远程兵；
##   3. 召唤物/节点销毁后 _attack_target / current_target / _pending_target / source / hazard 悬空引用零崩断；
##   4. Boss 99 场域招式拆分与战斗配乐薄委托回归兼容。
#
# 跑法：
#   godot --headless --script res://tests/playtest_fixes_2026_12_20_test.gd

const BattleType = preload("res://scripts/realtime_battle.gd")

const FRAME_60 := 1.0 / 60.0
const FRAME_120 := 1.0 / 120.0

var checks := 0
var failures := 0
var _host: Node


func _init() -> void:
	_host = Node.new()
	_host.name = "PlaytestFixTestRoot"
	get_root().add_child(_host)
	call_deferred("_run")


func _run() -> void:
	_test_go_phase_walk_pose_mika_and_pets()
	_test_zone_ranged_containment_and_camera_lock()
	await _test_freed_summon_and_node_references_no_crash()
	_test_refactored_boss99_and_music_delegates()
	print("PLAYTEST FIXES TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _new_battle() -> BattleType:
	var battle := BattleType.new()
	_host.add_child(battle)
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.set_stage_advance_enabled(true)
	battle.restart()
	# 冻结自动刷怪，由测试显式控制场景与敌人。
	battle.wave_spawn_index = battle._current_wave.size()
	battle.block_wave_clear = true
	return battle


func _test_go_phase_walk_pose_mika_and_pets() -> void:
	var battle := _new_battle()
	var mika = battle.main_hero()
	battle.summon("shark")
	battle.summon("dog")
	battle.summon("cat")
	# 模拟第 1 波清空并关店进入 GO ▸ 推进段（场上无任何敌人）。
	battle.state = "intermission"
	battle.resume_next_wave()
	_check(battle._stage_advance.advancing, "成功进入前进 GO ▸ 推进段")
	_check(battle.enemies.is_empty(), "GO ▸ 推进段场上无活敌人")

	# 连续向右奔跑：同时检验 60Hz 与 120Hz（防高刷每帧步长 < 死区闪回 idle）。
	battle.use_input_override = true
	battle.input_override = Vector2.RIGHT
	var start_x: float = mika.position.x
	var mika_all_walk := true
	var pets_all_walk := true
	var summons := battle._active_summons()
	for frame_idx in range(40):
		var dt := FRAME_60 if frame_idx < 20 else FRAME_120
		battle._process(dt)
		if frame_idx >= 1:
			if mika._anim_state != "walk" or mika.actor._desired_locomotion != &"walk":
				mika_all_walk = false
			for pet in summons:
				if pet._anim_state != "walk" or pet.actor._desired_locomotion != &"walk":
					pets_all_walk = false
	_check(mika.position.x > start_x + 20.0, "GO ▸ 阶段米卡正常向右奔跑推进")
	_check(mika_all_walk, "GO ▸ 阶段米卡持续保持跑步姿态（不回退 idle）")
	_check(pets_all_walk, "GO ▸ 阶段全部宠物（鲨鲨/哈士奇/小白猫）持续保持跑步姿态（覆盖 60/120Hz）")
	for pet in summons:
		_check(pet.position.x > start_x - 80.0, "宠物 %s 紧跟米卡推进不掉队" % pet.hero_key)

	# 松开方向键停步后，米卡与宠物平稳切回 idle。
	battle.input_override = Vector2.ZERO
	for _i in range(20):
		battle._process(FRAME_60)
	_check(mika._anim_state == "idle", "停步后米卡回到 idle 姿态")
	var pets_all_idle := true
	for pet in summons:
		if pet._anim_state != "idle":
			pets_all_idle = false
	_check(pets_all_idle, "停步后全部宠物平稳回到 idle 姿态")
	battle.queue_free()


func _test_zone_ranged_containment_and_camera_lock() -> void:
	var battle := _new_battle()
	battle._layout()
	var mika = battle.main_hero()
	var hb: Vector2 = battle.playable_x_bounds()
	_check(hb.x == 140.0 and hb.y == 1540.0, "Zone 0 可交战区间为 [140, 1540]")

	# 模拟远程兵与投弹机从右墙外 1760px 入场，而米卡压在最右侧 1510px。
	mika.position = Vector2(1510.0, battle.lane_y(1))
	var gunner = battle._spawn_enemy({"key": "enemy_gunner", "lane": battle.lane_y(1), "side": 1.0})
	var mortar = battle._spawn_enemy({"key": "enemy_mortar", "lane": battle.lane_y(1), "side": 1.0})
	gunner.position = Vector2(1760.0, battle.lane_y(1))
	mortar.position = Vector2(1780.0, battle.lane_y(1))

	var wanted_gunner: float = gunner._desired_x(mika, true)
	var wanted_mortar: float = mortar._desired_x(mika, true)
	_check(wanted_gunner <= hb.y - 20.0, "炮兵停位目标被夹紧在战区右界内（%.1f <= %.1f）" % [wanted_gunner, hb.y - 20.0])
	_check(wanted_mortar <= hb.y - 20.0, "投弹机停位目标被夹紧在战区右界内（%.1f <= %.1f）" % [wanted_mortar, hb.y - 20.0])

	# 推进 4 秒：两只远程兵都必须走进 Zone 0 战区，不能在右墙外停驻开火。
	for _i in range(240):
		battle._process(FRAME_60)
	_check(gunner.position.x <= hb.y + 0.5, "炮兵走进战区右界内（x=%.1f）" % gunner.position.x)
	_check(mortar.position.x <= hb.y + 0.5, "投弹机走进战区右界内（x=%.1f）" % mortar.position.x)

	# 强击退也不能把已经入场的远程兵踹出右墙外。
	gunner.position.x = hb.y - 10.0
	battle._process(FRAME_60)
	gunner.take_damage(4, mika, {"hitstun": 0.4, "knockback": 420.0})
	for _i in range(25):
		battle._process(FRAME_60)
	_check(gunner.position.x <= hb.y + 0.5, "强击退后远程兵仍锁在战区右界内（x=%.1f）" % gunner.position.x)

	# 米卡走到右沿可直接近战打中靠右站的炮兵，不再被迫只能丢火球 K。
	gunner.position = Vector2(hb.y - 28.0, battle.lane_y(1))
	mika.position = Vector2(hb.y - 90.0, battle.lane_y(1))
	mika._set_facing(true)
	var hp_before: int = gunner.hp
	mika.attack_input()
	for _i in range(20):
		battle._process(FRAME_60)
	_check(gunner.hp < hp_before, "米卡近战普攻可直接命中右墙边远程兵（%d -> %d）" % [hp_before, gunner.hp])

	# 镜头锁区：米卡贴到右界 1540 时，镜头中心应停在右沿内侧，米卡靠近屏幕右边而非卡在屏幕中央。
	mika.position.x = hb.y
	for _i in range(90):
		battle._process(FRAME_60)
	var cam_x: float = battle.camera_focus_x()
	_check(cam_x < hb.y - 200.0, "锁区期间镜头停在战区右沿内侧（cam_x=%.1f < %.1f）" % [cam_x, hb.y - 200.0])

	# 切入 GO ▸ 后镜头平滑向右解锁。
	gunner.queue_free()
	mortar.queue_free()
	battle.enemies.clear()
	battle.state = "intermission"
	battle.resume_next_wave()
	for _i in range(45):
		battle._process(FRAME_60)
	_check(battle.camera_focus_x() > cam_x + 120.0, "进入 GO ▸ 后镜头向右平滑解锁（%.1f -> %.1f）" % [cam_x, battle.camera_focus_x()])
	battle.queue_free()


func _test_freed_summon_and_node_references_no_crash() -> void:
	var battle := _new_battle()
	var shark = battle.summon("shark")
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "side": 1.0})
	enemy.position = shark.position + Vector2(60.0, 0.0)

	# 复现日志闪退现场：敌人已锁定鲨鲨进入攻击前摇，随后鲨鲨被释放成 <Freed Object>。
	enemy.current_target = shark
	enemy._start_attack(shark, false)
	_check(enemy._attack_target == shark and enemy._attack_phase > 0.0, "敌人已锁定召唤物进入前摇")
	shark.queue_free()
	await process_frame
	_check(not is_instance_valid(shark), "召唤物节点已真实释放为 freed 实例")

	# 触发前摇结算与整帧推进：不得触发 Trying to assign invalid previously freed instance。
	enemy._attack_phase = 0.01
	enemy.tick(0.05)
	_check(enemy._attack_target == null, "前摇结算后悬空 _attack_target 已安全清空")

	# 再次赋值 freed 引用测试 current_target 与 lunge 路径。
	var dummy_target := Node2D.new()
	battle.field.add_child(dummy_target)
	enemy.current_target = dummy_target
	var mika = battle.main_hero()
	mika._pending_target = dummy_target
	mika._pending_delay = 0.01
	var stale_source := Node2D.new()
	battle.field.add_child(stale_source)
	dummy_target.queue_free()
	stale_source.queue_free()
	await process_frame

	enemy.tick(0.05)
	mika._tick_pending_hit(0.05)
	enemy.take_damage(5, stale_source)
	_check(enemy.current_target == null, "freed current_target 在 AI tick 中安全清理")
	_check(mika._pending_target == null, "freed _pending_target 在米卡延迟命中中安全清理")

	# 召唤物自然寿终正寝也会主动摘除敌人目标引用。
	var dog = battle.summon("dog")
	dog.lifetime = 0.01
	enemy.current_target = dog
	enemy._attack_target = dog
	battle._process(0.02)
	_check(enemy._attack_target == null and enemy.current_target != dog, "召唤物寿命到期时主动清理敌人悬空引用并重新索敌")
	await process_frame
	battle._process(FRAME_60)
	_check(true, "召唤物到期释放后继续逐帧推进零报错")
	battle.queue_free()


func _test_refactored_boss99_and_music_delegates() -> void:
	var battle := _new_battle()
	battle.set_level(10)
	var boss = battle._spawn_enemy({"key": "boss99", "lane": battle.lane_y(1)})
	battle._abilities.trigger_boss99_happiness_boxes(boss)
	_check(battle._abilities.pending_hazards.size() == 3, "拆出 BattleBoss99HazardDirector 后 pending_hazards 兼容暴露")
	# 释放其中一个预警节点后继续 tick，验证不会因 freed node 报错。
	var first_node = battle._abilities.pending_hazards[0]["node"]
	first_node.queue_free()
	battle._abilities.tick_telegraphs(0.05)
	_check(battle.resolve_current_music_kind() == "boss99_p1", "配乐路由迁入 BattleWaveFlow 后薄委托结果一致")
	_check(BattleType.music_kind_for_level(7) == "dream_lyrical", "静态薄委托 music_kind_for_level 正常")
	_check(BattleType.music_kind_for_scene("hospital") == "dream_hospital", "静态薄委托 music_kind_for_scene 正常")
	battle.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
