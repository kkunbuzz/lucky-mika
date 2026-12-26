extends SceneTree
## 里程碑 A：独立动作条带加载的无头测试。
#
# 跑法：
#   godot --headless --script res://tests/battle_actor_strip_test.gd
#
# 覆盖：米卡 45 格总条带、缺图回退、方向条带优先、动画结束后恢复、
#       set_sheet 不冲掉独立动作、battle_ally 按当前招式 id 驱动表现、
#       敌人 attack_2/heavy/push 槽位自动注册、强攻击 push 优先交替与缺图回退、boss99 占位解析。

const ActorType = preload("res://scripts/battle_actor.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")

const FRAME := 1.0 / 60.0

var failures := 0
var checks := 0
var _paths: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var stamp := "%d" % Time.get_ticks_usec()
	var attack1 := _make_strip(_temp_png("mika_attack_1_se", stamp), Color(1.0, 0.2, 0.2, 1.0))
	var aerial := _make_strip(_temp_png("mika_aerial_se", stamp), Color(0.2, 0.5, 1.0, 1.0))
	var jump := _make_strip(_temp_png("mika_jump_se", stamp), Color(0.3, 0.8, 0.3, 1.0))
	var roll := _make_strip(_temp_png("mika_roll_se", stamp), Color(0.9, 0.8, 0.2, 1.0))
	_paths = [attack1, aerial, jump, roll]

	var actor = ActorType.new()
	root.add_child(actor)
	actor.size = Vector2(160.0, 208.0)
	actor.configure("mika", "米卡", false, 1.0, true)

	_check_base_layout(actor, "默认配置（没有独立图）")
	await _test_missing_fallback(actor)
	actor.set_action_strip_paths({
		"mika_attack_1_se": attack1,
		"mika_aerial_se": aerial,
		"mika_jump_se": jump,
		"mika_roll_se": roll,
	})
	_check(actor.has_independent_action(&"mika_attack_1_se"), "文件存在时 SE 独立条带被注入")
	_check(actor.action_frame_count(&"mika_attack_1_se") == 4, "独立条带按宽度识别出 4 帧")
	_check(not actor.has_independent_action(&"mika_attack_2_se"), "缺图的招式仍然走兜底")
	_check_base_layout(actor, "注入独立图之后")
	await _test_independent_priority_and_restore(actor)
	_check_base_layout(actor, "播放独立动作之后")

	_test_jump_roll_actions(actor)
	_test_ally_move_id_drives_visual(attack1, aerial, jump, roll)
	_test_missing_enemy_sheet_uses_marked_placeholder()
	_test_enemy_attack_2_and_strong_strips(stamp)

	_cleanup()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_missing_fallback(actor) -> void:
	actor.set_action_strip_paths({
		"mika_attack_2_se": "res://__missing_attack_2_se.png",
		"mika_attack_2_sw": "res://__missing_attack_2_sw.png",
	})
	actor.play_attack("mika_attack_2")
	_check(String(actor.sprite.animation) == "attack", "缺图时 play_attack 回退到 attack 槽")
	_check(_region(actor, "attack", 0).position == Vector2(3840.0, 0.0), "兜底 attack 从新布局索引 15 开始")
	_check(_region(actor, "attack", 7).position == Vector2(5632.0, 0.0), "兜底 attack 最后一帧是索引 22")
	await create_timer(0.32).timeout
	_check(String(actor.sprite.animation) == "idle", "兜底攻击结束后回到 idle")


func _test_missing_enemy_sheet_uses_marked_placeholder() -> void:
	var actor = ActorType.new()
	root.add_child(actor)
	actor.size = Vector2(160.0, 208.0)
	actor.configure("missing_enemy_art", "缺图敌人", true)
	_check(actor.is_placeholder_visual(), "缺独立条带的敌人标记为占位表现")
	_check(actor.sprite.modulate != Color.WHITE, "占位表现使用非白色提示调制")
	_check(actor.sprite.sprite_frames != null, "缺图敌人仍能建立 Boss 占位帧表")
	if actor.sprite.sprite_frames != null:
		_check(actor.sprite.sprite_frames.get_frame_count(&"idle") == 4,
			"缺图敌人退回旧 24 帧 idle")
	actor.queue_free()


func _test_independent_priority_and_restore(actor) -> void:
	actor.play_attack("mika_attack_1")
	_check(String(actor.sprite.animation) == "mika_attack_1_se", "SE 独立条带优先于总条带 attack 槽")
	_check(actor.sprite.sprite_frames.get_frame_count(&"mika_attack_1_se") == 4, "独立动作帧数正确")

	# 挥击 tween 约 0.26s 结束；独立条带 4 帧 @10fps ≈0.4s。
	# 0.30s 时若还被回调切回 idle，就说明已知风险没修掉。
	await create_timer(0.30).timeout
	_check(String(actor.sprite.animation) == "mika_attack_1_se", "play_attack 的位移回调没有提前切 idle")

	actor.set_sheet("mika")
	_check(String(actor.sprite.animation) == "mika_attack_1_se", "set_sheet 重建帧表时保留正在播的独立动作")
	_check(actor.sprite.sprite_frames.get_frame_count(&"mika_attack_1_se") == 4, "set_sheet 后独立动作仍在帧表里")

	await create_timer(0.45).timeout
	_check(String(actor.sprite.animation) == "mika_idle_se", "独立动作播完后恢复 SE 待机")


func _test_jump_roll_actions(actor) -> void:
	_check(actor.play_jump(), "mika_jump SE 条带存在时可独立播放")
	_check(String(actor.sprite.animation) == "mika_jump_se", "跳跃切到 SE 条带")
	_check(actor.play_roll(), "mika_roll SE 条带存在时可独立播放")
	_check(String(actor.sprite.animation) == "mika_roll_se", "翻滚切到 SE 条带")
	await create_timer(0.45).timeout
	_check(String(actor.sprite.animation) == "mika_idle_se", "跳跃/翻滚条带播完后恢复 SE 待机")


func _test_ally_move_id_drives_visual(attack1: String, aerial: String, jump: String, roll: String) -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	var hero = battle.main_hero()
	_check(hero != null and hero.actor != null, "战场里的米卡有表现层")
	if hero == null or hero.actor == null:
		return
	hero.actor.set_action_strip_paths({
		"mika_attack_1_se": attack1,
		"mika_aerial_se": aerial,
		"mika_jump_se": jump,
		"mika_roll_se": roll,
	})

	hero.force_next_combo_variant(hero.COMBO_VARIANT_A)
	hero._start_attack_segment(1)
	_check(String(hero.actor.sprite.animation) == "mika_attack_1_se", "普攻第一段由 SE 条带驱动表现")

	hero._end_attack_segment()
	hero._start_special(hero._aerial_move)
	_check(String(hero.actor.sprite.animation) == "mika_aerial_se", "浮空追击由 SE 条带驱动表现")

	hero._end_attack_segment()
	# 浮空追击会把自己抬起 42px；这里先落地，单独验证跳跃条带。
	hero.jump_height = 0.0
	hero._jump_velocity = 0.0
	_check(hero.jump(), "米卡仍能正常起跳")
	_check(String(hero.actor.sprite.animation) == "mika_jump_se", "跳跃动作由 SE 条带驱动表现")
	_check(hero.dash(Vector2.RIGHT), "米卡仍能正常翻滚")
	_check(String(hero.actor.sprite.animation) == "mika_roll_se", "翻滚动作由 SE 条带驱动表现")


func _test_enemy_attack_2_and_strong_strips(stamp: String) -> void:
	var target := Node2D.new()
	target.position = Vector2(100.0, 0.0)
	root.add_child(target)

	# 杂兵：正式清单落地后 attack_2 随 configure 自动注册，普攻在主 attack / attack_2 间交替。
	var scout := LuckyBattleEnemy.new()
	root.add_child(scout)
	scout.setup({"key": "enemy_scout", "hp": 30, "atk": 3})
	_check(scout.actor.has_independent_action(&"enemy_scout_attack_2"), "杂兵 attack_2 随清单自动注册")
	_check(scout.actor.play_attack_2(), "杂兵 attack_2 条带可播放")
	# 杂兵只有 attack_2，没有 heavy/push：强攻击专属槽必须返回 false 交给调用方回退。
	_check(not scout.actor.play_heavy(), "杂兵没有 heavy 条带时返回 false")
	_check(not scout.actor.play_push(), "杂兵没有 push 条带时返回 false")
	scout._start_attack(target)
	_check(String(scout.actor.sprite.animation) == "attack", "杂兵第一次普攻走主条带 attack")
	scout._start_attack(target)
	_check(String(scout.actor.sprite.animation) == "enemy_scout_attack_2", "杂兵第二次普攻切 attack_2")
	scout._start_attack(target)
	_check(String(scout.actor.sprite.animation) == "attack", "杂兵第三次普攻回到 attack")
	# 两套强攻击条带都缺：强攻击也回退主 attack，开关翻转不影响普攻交替。
	scout._start_attack(target, true)
	_check(String(scout.actor.sprite.animation) == "attack", "杂兵强攻击缺专属条带时回退主 attack")
	scout.queue_free()

	# gunner（EN-78）是远程，用户拍板不补 attack_2：永久缺槽，播放返回 false（回退主 attack）。
	var gunner := LuckyBattleEnemy.new()
	root.add_child(gunner)
	gunner.setup({"key": "enemy_gunner", "hp": 24, "atk": 4})
	_check(not gunner.actor.has_independent_action(&"enemy_gunner_attack_2"), "EN-78 没有 attack_2 条带")
	_check(not gunner.actor.play_attack_2(), "EN-78 play_attack_2 缺图时返回 false")
	gunner.queue_free()

	# 小 boss：heavy/push 随清单自动注册；再注入临时条带覆盖，验证第一下固定 push、之后交替。
	var foreman := LuckyBattleEnemy.new()
	root.add_child(foreman)
	foreman.position = Vector2(260.0, 0.0)
	foreman.setup({"key": "boss_v3_foreman", "hp": 200, "atk": 8})
	_check(foreman.actor.has_independent_action(&"boss_v3_foreman_heavy"), "小 boss heavy 随清单自动注册")
	_check(foreman.actor.has_independent_action(&"boss_v3_foreman_push"), "小 boss push 随清单自动注册")
	var heavy := _make_strip(_temp_png("boss_v3_foreman_heavy", stamp), Color(0.9, 0.25, 0.2, 1.0))
	var push := _make_strip(_temp_png("boss_v3_foreman_push", stamp), Color(0.2, 0.45, 0.95, 1.0))
	_paths.append(heavy)
	_paths.append(push)
	foreman.actor.set_action_strip_paths({
		"boss_v3_foreman_heavy": heavy,
		"boss_v3_foreman_push": push,
	})
	foreman._start_attack(target, true)
	_check(String(foreman.actor.sprite.animation) == "boss_v3_foreman_push", "第一次强攻击固定播 push")
	foreman._start_attack(target, true)
	_check(String(foreman.actor.sprite.animation) == "boss_v3_foreman_heavy", "第二次强攻击切 heavy")
	foreman._start_attack(target, true)
	_check(String(foreman.actor.sprite.animation) == "boss_v3_foreman_push", "第三次强攻击回到 push")
	_check(foreman.actor.sprite.flip_h, "朝左敌人的强攻击条带按朝右美术水平翻转")
	foreman.queue_free()

	# boss99：unit_key 在清单里没有条目，初次 configure 走 boss 占位；占位态下 _requested_sheet_key
	# 仍能解析按请求键注入的条带；set_sheet 到 p1 后正式条带接管、脱离占位。
	var boss99 := LuckyBattleEnemy.new()
	root.add_child(boss99)
	boss99.setup({"key": "boss99", "hp": 400, "atk": 10})
	_check(boss99.actor.is_placeholder_visual(), "boss99 形态切换前保持 boss 占位表现")
	var requested_heavy := _make_strip(_temp_png("boss99_heavy", stamp), Color(0.7, 0.3, 0.85, 1.0))
	_paths.append(requested_heavy)
	boss99.actor.set_action_strip_paths({"boss99_heavy": requested_heavy})
	_check(boss99.actor.play_heavy(), "占位回退态按请求键 boss99 解析注入的 heavy")
	_check(String(boss99.actor.sprite.animation) == "boss99_heavy", "占位态播放请求键 heavy 条带")
	var p1_heavy := _make_strip(_temp_png("boss99_p1_heavy", stamp), Color(0.95, 0.55, 0.15, 1.0))
	_paths.append(p1_heavy)
	boss99.actor.set_action_strip_paths({"boss99_p1_heavy": p1_heavy})
	boss99.actor.set_sheet("boss99_p1")
	_check(not boss99.actor.is_placeholder_visual(), "boss99_p1 正式条带落地后脱离占位")
	_check(boss99.actor.play_heavy(), "p1 形态重击解析 boss99_p1_heavy")
	_check(String(boss99.actor.sprite.animation) == "boss99_p1_heavy", "切形态后重击播 p1 变体条带")
	boss99.queue_free()
	target.queue_free()


func _check_base_layout(actor, label: String) -> void:
	var frames: SpriteFrames = actor.sprite.sprite_frames
	_check(frames != null, "%s：帧表存在" % label)
	if frames == null:
		return
	var total := 0
	for animation in [&"idle", &"walk", &"attack", &"hurt", &"down", &"cast"]:
		total += frames.get_frame_count(animation)
	_check(total == 45, "%s：米卡总条带 45 帧" % label)
	_check(frames.get_frame_count(&"idle") == 7, "%s：idle 7 帧" % label)
	_check(frames.get_frame_count(&"walk") == 8, "%s：walk 8 帧" % label)
	_check(frames.get_frame_count(&"attack") == 8, "%s：attack 8 帧" % label)
	_check(_region(actor, "idle", 0).position == Vector2.ZERO, "%s：idle 第 0 帧索引不变" % label)
	_check(_region(actor, "walk", 0).position == Vector2(1792.0, 0.0), "%s：walk 从索引 7 开始" % label)
	_check(_region(actor, "attack", 0).position == Vector2(3840.0, 0.0), "%s：attack 从索引 15 开始" % label)
	_check(_region(actor, "cast", 8).position == Vector2(11264.0, 0.0), "%s：cast 最后一帧是索引 44" % label)


func _region(actor, animation: String, index: int) -> Rect2:
	var texture = actor.sprite.sprite_frames.get_frame_texture(StringName(animation), index)
	if texture is AtlasTexture:
		return (texture as AtlasTexture).region
	return Rect2()


## 系统临时目录在普通运行和沙箱里都可写；user:// 在沙箱里会被拒。
func _temp_png(name: String, stamp: String) -> String:
	return OS.get_temp_dir().path_join("mika_strip_%s_%s.png" % [name, stamp])


func _make_strip(path: String, tint: Color) -> String:
	var image := Image.create(1024, 256, false, Image.FORMAT_RGBA8)
	for index in range(4):
		var color := tint.darkened(float(index) * 0.12)
		image.fill_rect(Rect2i(index * 256, 0, 256, 256), color)
	var err := image.save_png(path)
	_check(err == OK, "测试条带写入成功：%s" % path)
	return path


func _cleanup() -> void:
	for path in _paths:
		var global_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(global_path)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
