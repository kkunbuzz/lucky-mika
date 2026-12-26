extends SceneTree
## 宠物走路/移动姿态防漂移专项回归测试：
##   1. 攻击收尾接追敌/回槽：出招踏步锁期间不滑步，恢复位移立刻切回 walk（绝不卡在 attack 尾帧漂移）；
##   2. 受击硬直结束接位移：立刻释放残余 hurt 态切回 walk（绝不卡在 hurt 末帧漂移）；
##   3. 追击慢速移动目标（贴近射程边缘 + 跨带敌人）：不逐帧在 walk/idle 间闪烁，能跨带切入攻击；
##   4. 外部直调 actor.play_idle()（如局内对话收场）后再次移动：_set_anim 自愈脱节恢复 walk；
##   5. 高刷（144Hz）、命中顿帧（hit-stop）与 F 追猎期间宠物跟随米卡持续保持 walk。
#
# 跑法：
#   godot --headless --script res://tests/pet_walk_animation_test.gd

const BattleType = preload("res://scripts/realtime_battle.gd")

const FRAME_60 := 1.0 / 60.0
const FRAME_144 := 1.0 / 144.0

var checks := 0
var failures := 0
var _host: Node


func _init() -> void:
	_host = Node.new()
	_host.name = "PetWalkAnimTestRoot"
	get_root().add_child(_host)
	call_deferred("_run")


func _run() -> void:
	_test_attack_then_move_no_drift()
	_test_hurt_then_move_no_drift()
	_test_chase_edge_and_cross_lane_enemy()
	_test_external_play_idle_self_heals()
	_test_high_refresh_hitstop_and_follow_walk()
	print("PET WALK ANIMATION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _new_battle() -> BattleType:
	var battle := BattleType.new()
	_host.add_child(battle)
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	battle.wave_spawn_index = battle._current_wave.size()
	battle.block_wave_clear = true
	return battle


func _test_attack_then_move_no_drift() -> void:
	var battle := _new_battle()
	var shark = battle.summon("shark")
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": shark.position.y, "side": 1.0})
	enemy.position = shark.position + Vector2(85.0, 0.0)
	shark._cooldown_left = 0.0
	shark.current_target = enemy

	# 触发普攻：进入 0.26s 踏步锁，不能在出招瞬间边打边漂移。
	battle._process(FRAME_60)
	var pos_after_start: Vector2 = shark.position
	_check(shark.actor.sprite.animation == &"attack", "鲨鲨普攻起手切入 attack 动画")

	# 敌人在攻击刚开始时就被踢远，鲨鲨在踏步锁期内应原地站稳不滑步。
	enemy.position = shark.position + Vector2(240.0, 0.0)
	battle._process(0.05)
	_check(shark.position.distance_to(pos_after_start) < 0.1, "出招踏步锁期间鲨鲨原地站稳不漂移")

	# 踏步锁结束后（0.26s+），即使 attack 0.36s 动画尾帧未播完，移动时必须立即切回 walk。
	var moved_in_walk := false
	var drifted_non_walk := false
	var prev_pos: Vector2 = shark.position
	for _i in range(25):
		battle._process(FRAME_60)
		var delta_move: float = shark.position.distance_to(prev_pos)
		if delta_move > 0.2:
			if shark.actor.sprite.animation == &"walk" and shark.actor.sprite.is_playing():
				moved_in_walk = true
			else:
				drifted_non_walk = true
		prev_pos = shark.position
	_check(moved_in_walk, "出招锁结束追敌时鲨鲨立即切回 walk 并持续播放")
	_check(not drifted_non_walk, "出招后追敌全程零非 walk 漂移帧")
	battle.queue_free()


func _test_hurt_then_move_no_drift() -> void:
	var battle := _new_battle()
	var mika = battle.main_hero()
	var cat = battle.summon("cat")
	cat.take_damage(5, mika)
	_check(cat.hitstun > 0.0, "小白猫受击进入短硬直")

	# 米卡向右拉开距离，小白猫硬直结束后必须以 walk 姿态回槽，不能卡在 hurt 滑行。
	mika.position.x += 220.0
	var moved_in_walk := false
	var drifted_in_hurt := false
	var prev_pos: Vector2 = cat.position
	for _i in range(24):
		battle._process(FRAME_60)
		var delta_move: float = cat.position.distance_to(prev_pos)
		if delta_move > 0.2:
			if cat.actor.sprite.animation == &"walk" and cat.actor.sprite.is_playing():
				moved_in_walk = true
			else:
				drifted_in_hurt = true
		prev_pos = cat.position
	_check(moved_in_walk, "受击硬直结束后小白猫以 walk 姿态回槽")
	_check(not drifted_in_hurt, "受击回槽全程零 hurt 滑步帧")
	battle.queue_free()


func _test_chase_edge_and_cross_lane_enemy() -> void:
	var battle := _new_battle()
	var dog = battle.summon("dog")
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(2), "side": 1.0})
	# 冻结敌人自主走位，精准测试哈士奇跨带切入与追击移速目标。
	enemy.move_speed = 0.0
	# 把敌人放在另一条带但欧氏距离小于 attack_range * 0.92：旧逻辑会原地发呆不换带。
	dog.position = Vector2(battle.main_hero().position.x + 20.0, battle.lane_y(0))
	enemy.position = Vector2(dog.position.x + 16.0, battle.lane_y(2))
	dog._cooldown_left = 5.0

	var walked_cross_lane := false
	var start_y: float = dog.position.y
	for _i in range(30):
		battle._process(FRAME_60)
		if dog.position.y > start_y + 5.0 and dog.actor.sprite.animation == &"walk":
			walked_cross_lane = true
	_check(walked_cross_lane, "跨带敌人在近距内时哈士奇以 walk 主动切入目标带")
	_check(absf(dog.position.y - enemy.position.y) < absf(start_y - enemy.position.y) - 20.0,
		"哈士奇成功靠近跨带敌人纵深")

	# 贴着射程边缘追击缓慢后退的敌人：滞回带 + 走路缓冲防止逐帧闪回 idle 且零位移漂移帧。
	dog.position = Vector2(battle.main_hero().position.x + 20.0, battle.lane_y(1))
	enemy.position = Vector2(dog.position.x + dog.attack_range * 0.98, dog.position.y)
	enemy._cooldown_left = 10.0
	var idle_flashes := 0
	var drift_frames := 0
	var prev_pos: Vector2 = dog.position
	for _i in range(24):
		enemy.position.x += 1.2
		battle._process(FRAME_60)
		var moved: float = dog.position.distance_to(prev_pos)
		if moved > 0.1 and (dog.actor.sprite.animation != &"walk" or not dog.actor.sprite.is_playing()):
			drift_frames += 1
		if dog.actor.sprite.animation != &"walk":
			idle_flashes += 1
		prev_pos = dog.position
	_check(drift_frames == 0, "追击移动目标全程零非 walk 漂移帧")
	_check(idle_flashes == 0, "贴射程边缘追击缓慢后退敌人时无 walk/idle 闪烁（闪回数=%d）" % idle_flashes)
	battle.queue_free()


func _test_external_play_idle_self_heals() -> void:
	var battle := _new_battle()
	var mika = battle.main_hero()
	var cat = battle.summon("cat")
	cat._set_anim("walk")
	_check(cat._anim_state == "walk", "小白猫先进入 walk 状态")

	# 模拟外部直接调 actor.play_idle() 导致 _anim_state 与精灵动画脱节。
	cat.actor.play_idle()
	_check(cat.actor.sprite.animation == &"idle", "外部直调 play_idle 使精灵切回 idle")
	mika.position.x += 180.0
	battle._process(FRAME_60)
	_check(cat.actor.sprite.animation == &"walk" and cat.actor.sprite.is_playing(),
		"脱节后再次移动时 _set_anim 自动自愈恢复 walk 动画")
	battle.queue_free()


func _test_high_refresh_hitstop_and_follow_walk() -> void:
	var battle := _new_battle()
	var mika = battle.main_hero()
	var cat = battle.summon("cat")
	var shark = battle.summon("shark")
	var dog = battle.summon("dog")

	# 144Hz 连续移动 + 中途插入命中顿帧，三只宠物必须全程保持 walk。
	battle.use_input_override = true
	battle.input_override = Vector2.RIGHT
	var all_walk_144 := true
	for frame_idx in range(36):
		if frame_idx == 15:
			battle._feedback.request_hit_stop(BattleConfig.HIT_STOP_LIGHT)
		battle._process(FRAME_144)
		if frame_idx >= 1:
			for pet in [cat, shark, dog]:
				if pet.actor.sprite.animation != &"walk" or not pet.actor.sprite.is_playing():
					all_walk_144 = false
	_check(all_walk_144, "144Hz 高刷与命中顿帧期间全部宠物持续保持 walk 动画")

	# 米卡 F 追猎远距敌人（无方向输入 move_input == ZERO）：小白猫跟随时保持 walk。
	battle.input_override = Vector2.ZERO
	var far_enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": mika.position.y, "side": 1.0})
	far_enemy.position = mika.position + Vector2(360.0, 0.0)
	_check(mika.follow_input(), "米卡触发 F 追猎")
	var cat_walk_on_follow := true
	for _i in range(18):
		battle._process(FRAME_60)
		if mika.is_following() and (cat.actor.sprite.animation != &"walk" or not cat.actor.sprite.is_playing()):
			cat_walk_on_follow = false
	_check(cat_walk_on_follow, "米卡 F 追猎期间跟随宠物持续保持 walk 动画")
	battle.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
