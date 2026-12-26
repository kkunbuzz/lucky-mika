extends SceneTree
## 米卡家木桩训练：真实 battle_ally 连招、翻滚后 B 路线、重击和退出。

const TrainingType = preload("res://scripts/ui/mika_training.gd")
const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var training = TrainingType.new()
	host.add_child(training)
	await process_frame
	await process_frame
	training.open(850.0, 960.0, 100.0, 1820.0)
	training.set_process(false)

	_check(TrainingType.LANE_COUNT == 3, "练习场沿用 3 条纵深带")
	_check(TrainingType.LANE_Y == [-37.0, 7.0, 51.0], "练习场换带 y 与战斗一致")
	_check(training.is_active() and training.visible, "练习模式打开后处于活动状态")
	_check(training._hero != null and training._dummy != null, "练习模式创建真实米卡和木桩")
	_check(training._vfx != null, "练习模式创建战斗 VFX 调度器")
	var training_info = training.find_child("TrainingInfo", true, false)
	_check(training_info != null and training_info.z_index > training._world.z_index + 18,
		"训练 HUD 层级高于世界 VFX")
	_check(training._hero.hero_key == "mika", "练习使用米卡战斗单位")
	_check(training.enemies.size() == 1 and training.enemies[0] == training._dummy,
		"battle_ally 的目标列表指向木桩")

	training.use_input_override = true
	var start_lane: int = training._hero_lane_index
	training.input_override = Vector2(0.0, 1.0)
	training._process(FRAME)
	training.input_override = Vector2.ZERO
	_check(training._hero_lane_index == start_lane + 1, "练习中 S 只换一条带")

	# A1：把米卡放到木桩左侧，跑完整段判定。
	training._reset_training()
	training._hero.position = Vector2(training._dummy.position.x - 95.0,
		training._ground_y + float(TrainingType.LANE_Y[TrainingType.HERO_START_LANE]))
	var hp_before: int = training._dummy.hp
	training._hero.attack_input()
	_check(training._hero.combo_variant == "A", "空按 J 进入 A 路线")
	for _frame in range(6):
		training._process(FRAME)
	_check(training._vfx.active_count() > 0, "A1 起手后生成可见 VFX 节点")
	for _frame in range(34):
		training._process(FRAME)
	_check(training._dummy.hp < hp_before, "J 普攻能对木桩造成伤害")
	_check(training._combo_count >= 1 and training._max_combo >= 1, "命中会计入连击与最高连击")
	_check(training._last_move_id == "mika_attack_1", "A 路线从 A1 起手")
	_check(training._vfx.history.any(func(cue): return String(cue.get("id", "")) == "melee.arc.light"),
		"A1 播放轻弧 VFX")
	_check(training._vfx.history.any(func(cue): return String(cue.get("id", "")) == "impact.light.player"),
		"A1 命中播放轻击爆点")

	# 翻滚验证残影不强行切姿，再按主动切姿键切脚姿态进入 B 路线。
	training._reset_training()
	training._hero.position = Vector2(training._dummy.position.x - 190.0,
		training._ground_y + float(TrainingType.LANE_Y[TrainingType.HERO_START_LANE]))
	training._hero.dash(Vector2.RIGHT)
	for _frame in range(13):
		training._process(FRAME)
	_check(training._vfx.history.any(func(cue): return String(cue.get("id", "")) == "dash.afterimage"),
		"翻滚播放残影 VFX")
	_check(training._hero.combat_stance == "A", "纯翻滚落地保持手姿态")
	_check(training._hero.stance_switch_input(), "练习场可主动切到脚姿态")
	training._hero.attack_input()
	_check(training._hero.combo_variant == "B", "脚姿态的攻击进入 B 路线")
	_check(training._hero.combat_stance == "B", "主动切姿后持久姿态为脚")
	for _frame in range(30):
		training._process(FRAME)
	_check(training._last_move_id == "mika_high_kick", "脚姿态从 K1 高踢起手")

	# A1→A2→A3 挑空木桩，再按 J 接 A4。
	training._reset_training()
	training._hero.position = Vector2(training._dummy.position.x - 92.0,
		training._ground_y + float(TrainingType.LANE_Y[TrainingType.HERO_START_LANE]))
	training._hero.force_next_combo_variant("A")
	training._hero.attack_input()
	_run_attack_to_idle(training)
	training._hero.attack_input()
	_run_attack_to_idle(training)
	var art_idle_y: float = training._dummy._art.position.y
	training._hero.attack_input()
	_run_attack_to_idle(training)
	_check(training._dummy.is_airborne(), "A3 会把木桩挑到空中")
	_check(training._dummy._art.position.y < art_idle_y, "木桩正式贴图会随挑空抬起")
	_check(training._last_move_id == "mika_attack_3", "A 路线第三段是 A3 挑空")
	training._hero.attack_input()
	_run_attack_to_idle(training)
	_check(training._last_move_id == "mika_swoop_kick", "A3 空中目标能接 A4 下劈")

	# 独立重击。
	training._reset_training()
	training._hero.position = Vector2(training._dummy.position.x - 95.0,
		training._ground_y + float(TrainingType.LANE_Y[TrainingType.HERO_START_LANE]))
	var heavy_hp_before: int = training._dummy.hp
	training._hero.heavy_input()
	for _frame in range(70):
		training._process(FRAME)
	_check(training._dummy.hp < heavy_hp_before, "L 重击能对木桩造成伤害")
	_check(training._last_move_id == "mika_heavy", "重击使用独立 mika_heavy 招式")
	_check(training._vfx.history.any(func(cue): return String(cue.get("id", "")) == "melee.arc.upper.heavy"),
		"重击播放大上勾弧 VFX")
	_check(training._vfx.history.any(func(cue): return String(cue.get("id", "")) == "impact.heavy.player"),
		"重击命中播放重击爆点")

	# 投掷火球：练习场可以完整使用 1B。
	training._reset_training()
	training._hero.position = Vector2(training._dummy.position.x - 330.0,
		training._ground_y + float(TrainingType.LANE_Y[TrainingType.HERO_START_LANE]))
	var fire_hp_before: int = training._dummy.hp
	_check(training.throw_skill(), "K 火球可以起手")
	for _frame in range(90):
		training._process(FRAME)
	_check(training._dummy.hp < fire_hp_before, "火球能飞到木桩并造成伤害")
	_check(training._last_move_id == "mika_fireball", "火球命中会记录当前招式")
	_check(training._vfx.history.any(func(cue): return String(cue.get("id", "")) == "muzzle.player"),
		"火球起手播放玩家枪口 VFX")
	_check(training._vfx.history.any(func(cue): return String(cue.get("id", "")) == "impact.light.player"),
		"火球命中播放轻击爆点 VFX")

	# 蓄力冲击：练习场默认解锁，满蓄后对木桩造成 30 伤害。
	training._reset_training()
	training._hero.position = Vector2(training._dummy.position.x - 110.0,
		training._ground_y + float(TrainingType.LANE_Y[TrainingType.HERO_START_LANE]))
	_check(training._hero.has_charge_shot, "练习场默认解锁蓄力冲击")
	var charge_hp_before: int = training._dummy.hp
	_check(training.begin_charge_shot(), "长按 R 可以开始蓄力")
	for _frame in range(90):
		training._process(FRAME)
	_check(charge_hp_before - training._dummy.hp >= 30, "蓄满后对木桩造成 30 伤害")
	_check(training._last_move_id == "mika_charge", "蓄力命中会记录当前招式")
	_check(training._hero.charge_cooldown_left() > 0.0, "蓄力释放后进入冷却")
	_check(training._vfx.history.any(func(cue): return String(cue.get("id", "")) == "charge.release"),
		"蓄力释放播放 release 大爆点 VFX")
	_check(training._vfx.history.any(func(cue): return String(cue.get("id", "")) == "move.ground_ring.large"),
		"蓄力释放叠加双地面环 VFX")

	# 提前松手取消蓄力，不进入冷却。
	training._reset_training()
	training.begin_charge_shot()
	for _frame in range(20):
		training._process(FRAME)
	training.end_charge_shot()
	_check(not training._hero.is_charging(), "提前松手会取消蓄力")
	_check(training._hero.charge_cooldown_left() <= 0.0001, "取消蓄力不进入冷却")
	_check(training._ability_label.text.contains("蓄力"), "训练 HUD 显示蓄力状态")

	# 正式木桩美术与训练音效。
	_check(training._dummy.has_art(), "练习木桩使用客厅正式贴图")
	var played: Array[String] = []
	training.sfx = func(name: String) -> void: played.append(name)
	training._reset_training()
	training._hero.position = Vector2(training._dummy.position.x - 95.0,
		training._ground_y + float(TrainingType.LANE_Y[TrainingType.HERO_START_LANE]))
	training._hero.attack_input()
	for _frame in range(40):
		training._process(FRAME)
	_check(played.has("hit_light"), "练习命中播放轻击音效")
	_check(training._ability_label.text.contains("火球"), "训练 HUD 显示火球状态")

	training.close()
	_check(not training.is_active() and not training.visible, "结束练习会关闭训练层")
	host.queue_free()
	await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _run_attack_to_idle(training, max_frames: int = 120) -> int:
	var started := false
	for frame in range(max_frames):
		training._process(FRAME)
		if training._hero.attack_state != "":
			started = true
		if started and training._hero.attack_state == "":
			return frame
	return -1


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
