extends SceneTree
## STEP2 Phase C：连击里程碑、低血量、护盾临界与音效家族接线测试。

const BattleType = preload("res://scripts/realtime_battle.gd")
const HudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")
const DirectorType = preload("res://scripts/battle_vfx_director.gd")
const FRAME := 1.0 / 60.0

const SFX_NAMES := [
	"whiff", "hit_light", "hit_heavy", "shield_break", "summon",
	"phase_shift", "combo_milestone",
]

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_hud_states()
	_test_director_shield_critical()
	_test_sfx_assets()
	_test_combat_audio_hooks()
	print("VFX PHASE C TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_hud_states() -> void:
	var hud = HudType.new()
	hud.name = "PhaseCHudTest"
	hud.size = Vector2(1280.0, 720.0)
	root.add_child(hud)
	await process_frame

	hud.set_health(15, 60)
	_check(hud._hp_low, "生命 25% 进入低血量状态")
	_check(hud._low_hp_edge.visible, "低血量显示红色纸边")
	hud.set_health(16, 60)
	_check(not hud._hp_low and not hud._low_hp_edge.visible,
		"生命回到 25% 以上撤掉纸边")

	hud.set_shield(10, 60)
	_check(hud._shield_low and hud._shield_note.visible,
		"护盾 10/60 显示临界小签")
	_check(hud._shield_value.text == "10", "护盾临界仍保留真实数值")
	hud.set_shield(20, 60)
	_check(not hud._shield_low and not hud._shield_note.visible,
		"护盾 20/60 不再显示临界")

	hud.set_combo(10, 0.7)
	hud.show_combo_milestone(10)
	_check(hud._combo_stamp.visible, "10 连击贴纸章可见")
	_check(hud._combo_stamp_label.text == "10 HIT!", "10 连击章文字正确")
	hud.show_combo_milestone(20)
	_check(hud._combo_stamp_label.text == "20 HIT!", "连续里程碑可替换章面")
	hud.show_combo_milestone(30)
	_check(hud._combo_stamp_label.text == "30 HIT!", "30 连击章文字正确")
	hud.queue_free()
	await process_frame


func _test_director_shield_critical() -> void:
	var field := Node2D.new()
	root.add_child(field)
	var director = DirectorType.new()
	director.initialize(field)
	var unit := Node2D.new()
	unit.position = Vector2(240.0, 0.0)
	field.add_child(unit)
	director.play_shield_aura(unit, "enemy", 1.1)
	director.advance(0.05)
	_check(director.is_shield_critical(unit), "护盾剩余 1.05s 判定为临界")
	_check(director.history.any(func(cue): return String(cue.get("id", "")) == "shield.critical.enemy"),
		"敌方护盾临界播放裂纹闪光 cue")
	director.advance(1.2)
	_check(not director.is_shield_critical(unit), "护盾过期后撤掉临界状态")
	field.queue_free()
	await process_frame


func _test_sfx_assets() -> void:
	for sfx_name in SFX_NAMES:
		var path := "res://assets/audio/sfx/sfx_%s.wav" % sfx_name
		_check(FileAccess.file_exists(path), "音效文件存在：%s" % sfx_name)
		_check(FileAccess.get_file_as_bytes(path).size() > 1000,
			"音效文件不是空壳：%s" % sfx_name)


func _test_combat_audio_hooks() -> void:
	var battle = _make_battle()
	var played: Array[String] = []
	battle.sfx = func(name: String) -> void: played.append(name)
	var hero = battle.main_hero()

	# 挥空：没有敌人时完整挥完一段，收招后补 whiff。
	hero.attack_input()
	for _index in range(80):
		hero.tick(FRAME)
		battle._tick_hero_vfx_trails(FRAME)
		if hero.attack_state == "" and not played.is_empty():
			break
	_check(played.has("whiff"), "挥空时播放 whiff")

	# 轻击命中。
	battle.restart()
	battle._current_wave = []
	for enemy in battle.enemies.duplicate():
		enemy.queue_free()
	battle.enemies.clear()
	played.clear()
	hero = battle.main_hero()
	var light_target = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y / 44.0})
	light_target.position = hero.position + Vector2(92.0, 0.0)
	light_target.hp = 5000
	light_target.max_hp = 5000
	hero.current_target = light_target
	hero.attack_input()
	for _index in range(40):
		hero.tick(FRAME)
	_check(played.has("hit_light"), "轻击命中播放 hit_light")

	# 重击命中。
	battle.restart()
	battle._current_wave = []
	for enemy in battle.enemies.duplicate():
		enemy.queue_free()
	battle.enemies.clear()
	played.clear()
	hero = battle.main_hero()
	var heavy_target = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y / 44.0})
	heavy_target.position = hero.position + Vector2(92.0, 0.0)
	heavy_target.hp = 5000
	heavy_target.max_hp = 5000
	hero.current_target = heavy_target
	hero._start_special(hero._heavy_move, heavy_target)
	for _index in range(70):
		hero.tick(FRAME)
	_check(played.has("hit_heavy"), "重击命中播放 hit_heavy")

	# 里程碑、护盾破碎、召唤、阶段切换。
	played.clear()
	battle.combo = 9
	battle._add_combo(1)
	_check(played.has("combo_milestone"), "跨过 10 连击播放 combo_milestone")
	_check(battle._hud._combo_stamp_label.text == "10 HIT!", "战斗层里程碑驱动 HUD 贴纸章")

	played.clear()
	var guarded = battle._spawn_enemy({"key": "enemy_guard", "lane": 0.0})
	battle._on_enemy_shield_broken(guarded)
	_check(played.has("shield_break"), "护盾破碎播放 shield_break")

	played.clear()
	battle.summon("shark")
	_check(played.has("summon"), "玩家召唤播放 summon")

	played.clear()
	var boss = battle._spawn_enemy({"key": "boss_v3_crystal", "lane": 0.0})
	battle._on_phase_changed(boss, {"name": "裂壳核心"})
	_check(played.has("phase_shift"), "Boss 阶段切换播放 phase_shift")

	battle.queue_free()


func _make_battle():
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	battle._current_wave = []
	for enemy in battle.enemies.duplicate():
		enemy.queue_free()
	battle.enemies.clear()
	return battle


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
