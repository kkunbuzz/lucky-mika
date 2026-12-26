extends SceneTree
## M2 战斗手感、幸运构筑共鸣与 99 号五招重做专项验收。
#
# 跑法：
#   godot --headless --script res://tests/m2_combat_and_synergy_test.gd

const BattleType = preload("res://scripts/realtime_battle.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const GameType = preload("res://scripts/game_model.gd")
const MainType = preload("res://scripts/main_v2.gd")

var checks := 0
var failures := 0
var _host: Node


func _init() -> void:
	_host = Node.new()
	_host.name = "M2TestRoot"
	get_root().add_child(_host)
	call_deferred("_run")


func _run() -> void:
	_test_active_stance_and_flush()
	_test_lucky_six_and_dodge_pickup()
	_test_synergies_and_8_slot_shop()
	_test_consumables_and_wave3_shop_skip()
	_test_boss99_five_move_choreography()
	print("M2 TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _new_battle() -> BattleType:
	var battle := BattleType.new()
	_host.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	return battle


func _test_active_stance_and_flush() -> void:
	var battle := _new_battle()
	var hero = battle.main_hero()
	_check(hero.combat_stance == "A", "开局默认拳姿态（A 浮空）")
	hero.dash(Vector2.RIGHT)
	hero._tick_dash(1.0)
	_check(hero.combat_stance == "A", "翻滚不再强制切换姿态")

	_check(hero.stance_switch_input(), "Q 主动切姿成功")
	_check(hero.combat_stance == "B", "主动切姿切到脚姿态（B 破防）")
	_check(hero.stance_surge_timer > 1.0, "主动切姿赋予 1.5s 切姿冲能窗")

	# 顺子切姿：切姿首击必暴击 + 85px 薄荷余波
	_check(battle.apply_trait("stance_flush"), "应用顺子切姿词条")
	var target = battle._spawn_enemy({"key": "enemy_worker", "lane": 0.0})
	var nearby = battle._spawn_enemy({"key": "enemy_worker", "lane": 0.0})
	target.position = hero.position + Vector2(95.0, 0.0)
	nearby.position = target.position + Vector2(60.0, 0.0)
	target.max_hp = 300
	target.hp = 300
	nearby.max_hp = 300
	nearby.hp = 300
	var nearby_before := int(nearby.hp)
	hero._attack_move = hero.combo_b_moves[0]
	hero._attack_uses_combo = true
	hero.combo_index = 1
	hero._deal_melee_hit(target)
	_check(is_zero_approx(hero.stance_surge_timer), "首击命中消耗切姿冲能")
	_check(int(nearby.hp) < nearby_before, "顺子切姿首击触发 85px 群体薄荷余波")
	battle.queue_free()


func _test_lucky_six_and_dodge_pickup() -> void:
	var battle := _new_battle()
	var hero = battle.main_hero()
	_check(battle.apply_trait("lucky_six"), "应用幸运六点词条")
	_check(battle.apply_trait("dodge_luck_drop"), "应用赌运翻滚词条")

	var rolled_faces: Array[int] = []
	hero.lucky_six_triggered.connect(func(_t, face: int, _bonus: int) -> void:
		rolled_faces.append(face))
	var dummy = battle._spawn_enemy({"key": "enemy_worker", "lane": 0.0})
	dummy.position = hero.position + Vector2(90.0, 0.0)
	dummy.max_hp = 1000
	dummy.hp = 1000
	hero._attack_move = hero.moves[0]
	hero._attack_uses_combo = true
	hero.combo_index = 1
	for _i in range(6):
		hero._deal_melee_hit(dummy)
	_check(rolled_faces.size() == 1 and rolled_faces[0] >= 1 and rolled_faces[0] <= 6,
		"每第 6 次近战命中触发幸运骰掷骰（点数=%s）" % str(rolled_faces))

	# 赌运翻滚：擦弹掉落幸运小骰，靠近自动拾取回血 + 缩减重击/火球冷却
	hero.hp = 120
	hero._heavy_cooldown = 4.0
	hero._throw_cooldown = 4.0
	hero.is_invulnerable = true
	hero._graze_cooldown = 0.0
	_check(hero.trigger_graze_dodge(), "触发擦弹闪避")
	_check(battle._pickups.pickups.size() == 1, "赌运翻滚在脚边生成幸运小骰掉落物")
	battle._pickups.tick(0.05)
	_check(battle._pickups.pickups.is_empty(), "米卡靠近自动拾取幸运小骰")
	_check(int(hero.hp) == 128, "拾取幸运小骰回复 8 生命")
	_check(hero._heavy_cooldown <= 2.1 and hero._throw_cooldown <= 2.1, "拾取幸运小骰缩短重击与火球冷却")
	battle.queue_free()


func _test_synergies_and_8_slot_shop() -> void:
	var battle := _new_battle()
	var hero = battle.main_hero()
	battle.apply_trait("lucky_six")
	battle.apply_trait("melee_crit")
	_check(hero.synergy_level("lucky") == 2, "2 张幸运卡激活幸运赌徒 2 件共鸣")
	var bd: Dictionary = battle.luck_breakdown()
	_check(int(bd.get("synergy_bonus", 0)) == 10 and int(bd.get("luck", 0)) >= 10,
		"幸运 2 件共鸣提供波末 +10 幸运保底")

	battle.apply_trait("dash_shield")
	battle.apply_trait("kill_shield")
	_check(hero.synergy_level("guardian") == 2, "2 张守护卡激活守护协战 2 件共鸣")
	hero.grant_shield(10, 10, 0.0, "test_guard")
	_check(hero.shield_total() == 13, "守护 2 件共鸣将 10 护盾增幅至 13（+30%）")

	# 普通 12 槽满载后商店仍可刷出未拥有核心作为“替换旧核心”候选，同时不发已满星卡
	var full_twelve := [
		"melee_damage", "melee_reach", "melee_knockback", "heavy_damage",
		"melee_speed", "move_speed", "dash_cooldown", "max_hp",
		"fireball_power", "charge_power", "armor_plating", "pet_bond",
	]
	_check(TraitsType.unique_core_count(full_twelve) == TraitsType.MAX_CORE_SLOTS, "12 种核心词条占满普通模式 12 核心槽")
	var full_batch := TraitsType.pick_shop_cards(full_twelve, 3, 0.7)
	_check(full_batch.size() == 3, "12 槽满后商店仍正常发满 3 张卡")
	var saw_unowned_candidate := false
	for _trial in range(20):
		var trial_batch := TraitsType.pick_shop_cards(full_twelve, 3, 0.7)
		for card in trial_batch:
			var cid := String(card.get("id", ""))
			_check(TraitsType.is_core_card(cid) or TraitsType.is_consumable(cid),
				"12 槽满后仅发核心升星/替换候选或补给卡（%s）" % cid)
			if TraitsType.is_core_card(cid) and not full_twelve.has(cid):
				saw_unowned_candidate = true
	_check(saw_unowned_candidate, "12 槽满后商店仍可刷出未拥有核心以触发替换叠层")
	battle.queue_free()


func _test_consumables_and_wave3_shop_skip() -> void:
	var game := GameType.new()
	game.start_new_run()
	game.remember_trait("melee_damage")
	game.remember_trait("heal")
	game.remember_trait("summon_shark")
	_check(game.owned_traits == ["melee_damage"], "一次性回血与召唤补给不再写入持久构筑")

	var battle := _new_battle()
	battle.apply_trait("heal")
	battle.apply_trait("summon_cat")
	_check(battle.owned_traits.is_empty(), "即时补给生效但不占用战斗核心构筑槽")
	_check(battle.has_active_summon("cat"), "即时召唤依然正常把小白猫召唤上场")
	battle.queue_free()

	var main := MainType.new()
	main.save_enabled = false
	_host.add_child(main)
	main.game.level = 3
	_check(main._should_skip_final_wave_shop(true), "普通关第 3 波清空后跳过无意义末波商店")
	_check(not main._should_skip_final_wave_shop(false), "第 1/2 波清空后正常进入波间商店")
	main.queue_free()


func _test_boss99_five_move_choreography() -> void:
	var battle := _new_battle()
	battle.set_level(10)
	battle.restart()
	for old_enemy in battle.enemies.duplicate():
		old_enemy.queue_free()
	battle.enemies.clear()

	var hero = battle.main_hero()
	hero.position = Vector2(520.0, battle.lane_y(1))
	var boss = battle._spawn_enemy({"key": "boss99", "lane": battle.lane_y(1)})
	boss.position = Vector2(720.0, battle.lane_y(1))

	# 1) 99A 快乐方盒落雨（3 只跨带红框预警）
	battle._abilities.trigger_boss99_happiness_boxes(boss)
	_check(battle._abilities.pending_hazards.size() == 3, "快乐方盒落雨生成 3 个跨带预警区")
	battle._abilities.clear_field()

	# 2) 22:00 贴地脉冲波：Space 跳跃（jump_height >= 24）无伤跃过并 +1 连击！
	hero.hp = 180
	hero.is_invulnerable = false
	hero.jump_height = 68.0
	var combo_before: int = int(battle.combo)
	battle._abilities.trigger_boss99_ground_wave(boss)
	for _i in range(45):
		hero.jump_height = 68.0
		battle._abilities.tick_telegraphs(1.0 / 60.0)
	_check(int(hero.hp) == 180 and int(battle.combo) > combo_before,
		"Space 跳起可无伤越过 22:00 贴地脉冲波并 +1 连击")

	# 站地上不跳吃脉冲波伤害
	battle._abilities.clear_field()
	hero.jump_height = 0.0
	hero.is_invulnerable = false
	battle._abilities.trigger_boss99_ground_wave(boss)
	for _i in range(55):
		battle._abilities.tick_telegraphs(1.0 / 60.0)
	_check(int(hero.hp) < 180, "不跳跃且不翻滚时会被 22:00 贴地脉冲波击中")

	# 3) 99B 全城红线扫射：换带躲开激光 + Boss 进入 1.15s 核心过载散热破绽（吃 ×1.30 易伤）
	battle._abilities.clear_field()
	while not boss._reviving:
		boss.take_damage(9999, hero)
	boss.tick(LuckyBattleEnemy.REVIVE_DOWN_TIME + 0.05)
	boss.invulnerable_timer = 0.0
	hero.hp = 180
	hero.position = Vector2(520.0, battle.lane_y(1))
	battle._abilities.trigger_boss99_red_cable_sweep(boss)
	# 玩家在 0.85s 预警期内换到第 0 带躲避
	hero.position.y = battle.lane_y(0)
	battle._abilities.tick_telegraphs(0.90)
	_check(int(hero.hp) == 180, "W/S 换带可完全躲开 99B 全城红线扫射")
	_check(boss.stagger_timer > 0.8, "红线扫射结束后 99B 进入核心过载散热破绽期")
	var hp_before_punish: int = int(boss.hp)
	boss.take_damage(40, hero)
	_check(hp_before_punish - int(boss.hp) >= 50, "过载破绽期受击吃 ×1.30 易伤放大（40 → 52）")
	battle.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
