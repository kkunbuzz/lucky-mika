extends SceneTree
## 米卡近战正式素材接线测试：256 格、方向回退、帧数和玩家动作入口。
#
# 跑法：
#   godot --headless --script res://tests/mika_melee_asset_test.gd

const ActorType = preload("res://scripts/battle_actor.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")

const EXPECTED_FRAMES := {
	"mika_idle_se": 7,
	"mika_idle_sw": 7,
	"mika_fireball_se": 6,
	"mika_fireball_sw": 7,
	"mika_walk_se": 8,
	"mika_walk_sw": 8,
	"mika_attack_1_se": 8,
	"mika_attack_1_sw": 8,
	"mika_attack_2_se": 8,
	"mika_attack_2_sw": 8,
	"mika_attack_3_se": 8,
	"mika_attack_3_sw": 8,
	"mika_swoop_kick_se": 8,
	"mika_swoop_kick_sw": 8,
	"mika_cross_punch_b_e": 6,
	"mika_cross_punch_b_w": 6,
	"mika_high_kick_e": 7,
	"mika_high_kick_w": 7,
	"mika_roundhouse_kick_e": 7,
	"mika_roundhouse_kick_w": 7,
	"mika_surprise_uppercut_e": 7,
	"mika_surprise_uppercut_w": 7,
	"mika_aerial_se": 13,
	"mika_aerial_sw": 13,
	"mika_dash_slash_se": 12,
	"mika_heavy_se": 17,
	"mika_heavy_sw": 17,
	"mika_jump_se": 9,
	"mika_jump_sw": 9,
	"mika_roll_se": 6,
	"mika_roll_sw": 6,
	"mika_hurt_se": 6,
	"mika_hurt_sw": 6,
	"mika_getup_se": 5,
	"mika_getup_sw": 5,
	"mika_knockdown": 17,
}

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var actor = ActorType.new()
	root.add_child(actor)
	actor.size = Vector2(136.0, 208.0)
	actor.configure("mika", "米卡", false, 1.0, true)
	_check(actor.unit_cell_size == 256, "米卡使用 256 像素格")
	_check(actor.sprite.sprite_frames.get_frame_count(&"idle") == 7, "总条带 idle 7 帧")
	_check(actor.sprite.sprite_frames.get_frame_count(&"walk") == 8, "总条带 walk 8 帧")
	_check(actor.sprite.sprite_frames.get_frame_count(&"attack") == 8, "总条带 attack 8 帧")

	for action in EXPECTED_FRAMES.keys():
		_check(actor.has_independent_action(StringName(action)), "独立动作已注入：%s" % action)
		_check(
			actor.action_frame_count(StringName(action)) == int(EXPECTED_FRAMES[action]),
			"%s 帧数=%d" % [action, int(EXPECTED_FRAMES[action])],
		)

	_test_action_directions(actor)
	_test_battle_wiring()

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_action_directions(actor) -> void:
	actor.set_facing_right(true)
	actor.play_attack("mika_attack_1", "", 0.26)
	_check(String(actor.sprite.animation) == "mika_attack_1_se", "朝右 A1 使用 SE")
	_check(not actor.sprite.flip_h, "朝右 SE 不镜像")
	_check(
		is_equal_approx(
			actor.sprite.sprite_frames.get_animation_speed(&"mika_attack_1_se"),
			8.0 / 0.26,
		),
		"攻击动画速度按战斗时长铺满 8 帧",
	)

	actor.set_facing_right(false)
	actor.play_attack("mika_attack_1", "", 0.26)
	_check(String(actor.sprite.animation) == "mika_attack_1_sw", "朝左 A1 使用 SW")
	_check(not actor.sprite.flip_h, "朝左 SW 不镜像")

	actor.set_facing_right(true)
	actor.play_attack("mika_cross_punch_b", "E")
	_check(String(actor.sprite.animation) == "mika_cross_punch_b_e", "朝右 B 拳使用 E")
	actor.set_facing_right(false)
	actor.play_attack("mika_cross_punch_b", "E")
	_check(String(actor.sprite.animation) == "mika_cross_punch_b_w", "朝左 B 拳使用 W")

	actor.set_facing_right(true)
	actor.play_attack("mika_dash_slash")
	_check(String(actor.sprite.animation) == "mika_dash_slash_se", "冲刺斩朝右使用原来的 SE")
	_check(not actor.sprite.flip_h, "朝右冲刺斩 SE 不镜像")

	actor.set_facing_right(false)
	actor.play_attack("mika_dash_slash")
	_check(String(actor.sprite.animation) == "mika_dash_slash_se", "冲刺斩缺 SW 时回退原来的 SE")
	_check(actor.sprite.flip_h, "朝左镜像原来的 SE 冲刺斩")

	actor.set_facing_right(true)
	_check(actor.play_fireball(0.32), "K 火球有独立动作条带")
	_check(String(actor.sprite.animation) == "mika_fireball_se", "朝右火球使用 SE")
	actor.set_facing_right(false)
	_check(actor.play_fireball(0.32), "朝左火球有独立动作条带")
	_check(String(actor.sprite.animation) == "mika_fireball_sw", "朝左火球使用 SW")

	actor.set_facing_right(true)
	actor.play_attack("mika_heavy", "SE")
	_check(String(actor.sprite.animation) == "mika_heavy_se", "朝右重击使用独立 SE")
	actor.set_facing_right(false)
	actor.play_attack("mika_heavy", "SE")
	_check(String(actor.sprite.animation) == "mika_heavy_sw", "朝左重击使用独立 SW")

	actor.set_facing_right(false)
	actor._active_action = &""
	actor.play_idle()
	_check(String(actor.sprite.animation) == "mika_idle_sw", "朝左待机使用独立 SW")

	actor.set_facing_right(false)
	_check(actor.play_jump(), "朝左跳跃使用独立动作")
	_check(String(actor.sprite.animation) == "mika_jump_sw", "朝左跳跃使用 SW")
	_check(actor.play_roll(), "朝左翻滚使用独立动作")
	_check(String(actor.sprite.animation) == "mika_roll_sw", "朝左翻滚使用 SW")

	actor.set_facing_right(true)
	actor.play_hit()
	_check(String(actor.sprite.animation) == "mika_hurt_se", "朝右受击使用 SE")
	actor.set_facing_right(false)
	actor.play_hit()
	_check(String(actor.sprite.animation) == "mika_hurt_sw", "朝左受击使用 SW")
	actor.set_facing_right(true)
	actor.play_knockdown(1.35)
	_check(String(actor.sprite.animation) == "mika_knockdown", "Boss 强普攻使用倒地条带")
	_check(actor.sprite.flip_h, "西南倒地条带朝右时镜像")
	actor.play_getup(0.55)
	_check(String(actor.sprite.animation) == "mika_getup_se", "朝右起身使用 SE 条带")


func _test_battle_wiring() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	var hero = battle.main_hero()
	_check(hero != null and hero.actor != null, "战场米卡有正式素材表现层")
	if hero == null or hero.actor == null:
		return
	hero.force_next_combo_variant(hero.COMBO_VARIANT_B)
	hero._start_attack_segment(1)
	_check(String(hero.actor.sprite.animation) == "mika_high_kick_e", "实战脚姿态 K1 使用 E 高踢")
	hero._end_attack_segment()
	hero.force_next_combo_variant(hero.COMBO_VARIANT_A)
	hero._start_attack_segment(1)
	_check(String(hero.actor.sprite.animation) == "mika_attack_1_se", "实战 A1 使用 SE")
	hero._end_attack_segment()
	hero._heavy_cooldown = 0.0
	_check(battle.heavy_attack(), "实战重击可触发")
	_check(String(hero.actor.sprite.animation) == "mika_heavy_se",
		"实战重击使用独立 mika_heavy SE 条带")


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	push_error("FAIL: " + label)
