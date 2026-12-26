extends SceneTree
## STEP2 Phase B：逐招式 VFX cue 映射完整性测试。

const AllyType = preload("res://scripts/battle_ally.gd")
const DirectorType = preload("res://scripts/battle_vfx_director.gd")

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var director := DirectorType.new()
	var manifest := director.manifest()
	_check(not manifest.is_empty(), "P0 VFX manifest 已加载")
	_check(int(manifest.get("clock", {}).get("active_cap", 0)) == 80, "活跃 VFX 上限为 80")
	_check(is_equal_approx(float(manifest.get("clock", {}).get("hit_coalesce_seconds", 0.0)), 0.08), "命中合并窗口为 0.08s")

	for move_id in AllyType.COMBO_A_IDS + AllyType.COMBO_B_IDS + [AllyType.MOVE_HEAVY]:
		for phase in ["startup", "active", "hit"]:
			var cue_id := director.resolve_move(move_id, phase)
			_check(cue_id != "", "%s/%s 有 cue" % [move_id, phase])
			_check(director.cue_spec(cue_id).size() > 0, "%s -> %s 在 manifest 中存在" % [move_id, cue_id])
	_check(director.resolve_move(AllyType.MOVE_DASH_SLASH, "active") == "melee.arc.heavy", "冲刺斩使用大号横向斩弧")
	_check(director.resolve_move(AllyType.MOVE_HEAVY, "startup") == "charge.gather", "重击有蓄力 gather cue")
	_check(director.resolve_move(AllyType.MOVE_HEAVY, "active") == "melee.arc.upper.heavy", "重击使用大号上勾弧")
	_check(director.resolve_move("mika_attack_1", "active") == "melee.arc.light", "A1 使用轻弧")
	_check(director.resolve_move("mika_attack_3", "active") == "melee.arc.upper", "A3 使用上挑弧")
	_check(director.resolve_move("mika_swoop_kick", "active") == "melee.arc.air_down", "A4 使用下劈弧")
	_check(director.resolve_move("mika_roundhouse_kick", "active") == "melee.arc.spin", "B2 使用回旋环斩")
	_check(director.resolve_move("mika_cross_punch_b", "active") == "melee.arc.heavy", "B3 使用重击斩弧")

	var aerial_cues: Array[String] = []
	for hit_index in [1, 2, 3]:
		var aerial_cue := director.resolve_move(AllyType.MOVE_AERIAL, "active", hit_index)
		aerial_cues.append(aerial_cue)
		_check(director.cue_spec(aerial_cue).size() > 0, "A5 第 %d 段 cue 存在" % hit_index)
	_check(aerial_cues[0] != aerial_cues[1] and aerial_cues[1] != aerial_cues[2], "A5 三段使用不同主弧")
	_check(aerial_cues[2] == "melee.arc.finish", "A5 末段使用终结弧")

	for cue_id in ["perfect.dodge.player", "charge.release", "follow.lock", "trail.air.player",
			"phase.change", "boss99.phase", "boss.death", "boss99.death", "boss.death.ring"]:
		_check(director.cue_spec(cue_id).size() > 0, "%s 已登记" % cue_id)
		_check(manifest.get("cue_sheets", {}).has(cue_id), "%s 绑定贴图" % cue_id)
	_check(int(director.cue_spec("boss99.death")["particles"]) <= 36, "99 死亡残骸粒子不超过 T4 上限")

	var minions := ["enemy_scout", "enemy_worker", "enemy_guard", "enemy_gunner", "enemy_mortar"]
	var bosses := ["boss_v3_crystal", "boss_lilliput_spider", "boss_v3_foreman", "boss_v3_poplar", "boss_v3_surgeon", "boss99_p1", "boss99_p2"]
	for enemy_key in minions + bosses:
		for phase in ["role", "hit"]:
			var cue_id := director.resolve_enemy(enemy_key, phase)
			_check(cue_id != "", "%s/%s 有 cue" % [enemy_key, phase])
			_check(director.cue_spec(cue_id).size() > 0, "%s -> %s 存在" % [enemy_key, cue_id])
	_check(director.resolve_enemy("boss_v3_poplar", "role") == "warning.barrage", "胡杨小 Boss 映射扇形弹幕预兆")
	_check(director.resolve_enemy("boss99_p1", "role") != director.resolve_enemy("boss99_p2", "role"), "99 双形态 cue 不同")
	_check(director.resolve_enemy("boss99_p2", "role") == "warning.barrage", "99 二形态映射弹幕预兆")

	for ability in ["summon", "heal", "shield", "barrage"]:
		var cue_id := director.resolve_ability(ability)
		_check(cue_id != "", "%s 能力有 cue" % ability)
		_check(director.cue_spec(cue_id).size() > 0, "%s cue 存在" % cue_id)
	_check(director.resolve_ability("summon") == "summon.portal.enemy", "召唤门映射正确")
	_check(director.resolve_ability("heal") == "heal.beam", "治疗梁映射正确")

	var player := director.projectile_profile(false)
	var enemy := director.projectile_profile(true)
	_check(player["shape"] != enemy["shape"], "敌我弹道形状不同")
	_check(player["color"] != enemy["color"], "敌我弹道颜色不同")
	_check(String(player["trail"]).contains("smooth"), "玩家弹使用柔和弧尾")
	_check(String(enemy["trail"]).contains("jagged"), "敌弹使用锯齿短尾")
	_check(String(player["color"]).to_lower() in ["#6ae1cc", "#50c4b0"], "玩家弹为薄荷/青绿")
	_check(String(enemy["color"]).to_lower() in ["#fb4f83", "#cd3c63"], "敌弹为品红/红")

	for cue_id in manifest.get("cues", {}).keys():
		var spec: Dictionary = manifest["cues"][cue_id]
		for field_name in ["tier", "duration", "particles", "shape", "variant", "layer"]:
			_check(spec.has(field_name), "%s 包含 %s" % [cue_id, field_name])
		_check(int(spec.get("particles", 0)) <= 36, "%s 粒子数不超过 T4 上限" % cue_id)
	print("VFX MAPPING TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)
