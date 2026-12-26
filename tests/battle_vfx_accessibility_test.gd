extends SceneTree
## STEP2 Phase A：VFX 无障碍、时钟、节流与预警时长测试。

const DirectorType = preload("res://scripts/battle_vfx_director.gd")
const FRAME := 1.0 / 60.0

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var field := Node2D.new()
	root.add_child(field)
	var director := DirectorType.new()
	director.initialize(field)
	director.set_reduce_flash(true)
	director.set_shake_strength(0.0)
	var cue := director.play_cue("impact.heavy.player", Vector2(100, 0))
	_check(director.active_count() >= 1, "shake_strength=0 仍生成命中确认")
	_check(cue["layer"] == "world", "命中 cue 位于世界层")
	_assert_no_white_flash(field, "减少闪光模式无大面积纯白")

	var strong := director.play_warning("strong", null, Vector2(120, 0), 0.72)
	var barrage := director.play_warning("barrage", null, Vector2(160, 0), 0.55, {"radius": 320.0})
	var artillery := director.play_warning("artillery", null, Vector2(200, 0), 1.15, {"radius": 48.0})
	_check(is_equal_approx(float(strong["node"].get_meta("vfx_life")), 0.72), "强普攻预警持续 0.72s")
	_check(is_equal_approx(float(barrage["node"].get_meta("vfx_life")), 0.55), "扇形弹幕预兆持续 0.55s")
	_check(float(artillery["node"].get_meta("vfx_life")) >= 0.45, "投弹预警至少 0.45s 可见")

	var target := Node2D.new()
	field.add_child(target)
	director.play_hit(target, 1, Vector2.ZERO)
	_check(director.active_hit_tier(target) == 1, "首次轻命中被记录")
	director.play_hit(target, 2, Vector2.ZERO)
	_check(director.active_hit_tier(target) == 2, "0.08s 内高档命中替换低档主爆点")
	director.play_hit(target, 1, Vector2.ZERO)
	_check(director.active_hit_tier(target) == 2, "0.08s 内低档命中不覆盖高档主爆点")
	director.advance(0.09)
	_check(director.active_hit_tier(target) == 0, "合并窗口按时清理")

	var world_before: float = director.world_clock
	var hud_before: float = director.hud_clock
	director.advance_hud(0.2)
	_check(is_equal_approx(director.world_clock, world_before), "HUD 真实时间不推动世界特效时钟")
	_check(is_equal_approx(director.hud_clock, hud_before + 0.2), "HUD cue 使用真实时间")
	director.advance(0.1)
	_check(is_equal_approx(director.world_clock, world_before + 0.1), "世界特效由战斗 step 推进")
	_check(is_equal_approx(director.hud_clock, hud_before + 0.2), "战斗 step 不推动 HUD 时钟")

	var capped: BattleVfxDirector = DirectorType.new()
	var cap_field := Node2D.new()
	root.add_child(cap_field)
	capped.initialize(cap_field)
	for index in range(80):
		capped.play_cue("impact.light.enemy", Vector2(index, 0.0))
	_check(capped.active_count() == 80, "同屏活跃节点达到 80 上限")
	var before := capped.active_count()
	capped.play_cue("impact.light.enemy", Vector2(999, 0))
	_check(capped.active_count() == before, "超过上限后不新增活跃节点")

	var heavy_spec := capped.cue_spec("charge.release")
	_check(int(heavy_spec["particles"]) <= 30, "T3 单次粒子 <= 30")
	var t4_spec := capped.cue_spec("explosion.enemy")
	_check(int(t4_spec["particles"]) <= 36, "T4 单次粒子 <= 36")
	print("VFX ACCESSIBILITY TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _assert_no_white_flash(root_node: Node2D, label: String) -> void:
	var bad := 0
	for child in root_node.find_children("*", "Polygon2D", true, false):
		var color: Color = child.color
		if color.r > 0.98 and color.g > 0.98 and color.b > 0.98:
			bad += 1
	for child in root_node.find_children("*", "Line2D", true, false):
		var color: Color = child.default_color
		if color.r > 0.98 and color.g > 0.98 and color.b > 0.98:
			bad += 1
	_check(bad == 0, label)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)
