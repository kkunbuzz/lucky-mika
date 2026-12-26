extends SceneTree
## 第 10 关三段局内手帐对话 + 突袭开战 + 破壳切 B 形态 + 战绩结算接通关留档专项测试。
#
# 跑法：
#   Godot --headless --path . --script res://tests/level10_dialogue_flow_test.gd

const MainType = preload("res://scripts/main_v2.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")
const EncounterType = preload("res://scripts/battle_final_encounter_director.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_full_three_stage_battle_encounter()
	await _test_melee_finish_phase_transitions_without_nil_crash()
	await _test_main_level10_flow_and_preview()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_full_three_stage_battle_encounter() -> void:
	var battle := BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1920.0, 1080.0)
	battle.set_process(false)
	battle.set_final_encounter_enabled(true)
	battle.set_level(10)
	await process_frame

	var encounter = battle._final_encounter
	var bar = encounter.dialogue_bar
	var hero = battle.main_hero()
	_check(encounter.stage == EncounterType.STAGE_DIALOGUE_1, "进入第 10 关立即处于对话 1 阶段")
	_check(bar != null and bar.is_active(), "进入第 10 关弹出底部手帐对话条")
	_check(battle.enemies.size() == 1, "第 10 关开场直接摆出 99 号与米卡同屏对峙")
	var boss = battle.enemies[0]
	_check(boss != null and String(boss.enemy_key) == "boss99", "场上对峙单位为 boss99")
	_check(not boss.auto_free_on_death, "第 10 关剧情 99 号关闭死亡自动销毁，保证对话 3 不消失")
	_check(not battle._hud._skill_wrapper.visible and not battle._hud._boss_root.visible,
		"对话 1 期间隐藏底部技能栏与顶部 Boss 血条，战斗未开始")

	# 推进 45 帧：战斗时钟与 AI 均被冻结，99 号不主动移动出拳，米卡按攻击键只推进台词不出拳
	var boss_x_initial: float = boss.position.x
	for _i in range(45):
		battle._process(FRAME)
	_check(is_zero_approx(battle.battle_clock), "对话 1 期间战斗计时器保持 0 秒")
	_check(is_equal_approx(boss.position.x, boss_x_initial), "对话 1 期间 99 号驻足倾听不提前出手")

	# 模拟按 J 键翻句（未打完字先补全，再按进入下一句），且米卡不进入普攻状态
	var j_key := InputEventKey.new()
	j_key.pressed = true
	j_key.keycode = SettingsType.key_code("attack")
	while bar.current_line_index() < EncounterType.DIALOGUE_1_LINES.size() - 1:
		battle._unhandled_input(j_key)
		_check(hero.attack_state == "", "对话期间按 J 不会让米卡挥拳")

	_check(bar.current_line_index() == EncounterType.DIALOGUE_1_LINES.size() - 1,
		"可翻到对话 1 末句（99 号情绪失控警告）")
	_check(bool(bar.current_entry().get("auto_ambush", false)), "对话 1 末句带自动突袭标记")

	# 不再按键，等待末句自动被 99 号突袭打断并冲上来攻击米卡（ambush_after=2.70s）
	for _i in range(190):
		battle._process(FRAME)
		if encounter.stage != EncounterType.STAGE_DIALOGUE_1:
			break
	_check(not bar.is_active(), "对话 1 末句过一会自动收起对话条")
	_check(encounter.stage in [EncounterType.STAGE_AMBUSH_RUSH, EncounterType.STAGE_PHASE_A_FIGHT],
		"对话 1 末句自动切入 99 号突袭开战")
	_check(battle._hud._skill_wrapper.visible and battle._hud._boss_root.visible,
		"99 号突袭后恢复底部技能面板并亮出顶部 Boss 血条")

	# 继续推进帧：验证 99 号真的冲向米卡并发起攻击
	var boss_started_attack := false
	for _i in range(90):
		battle._process(FRAME)
		if boss.position.x < boss_x_initial - 40.0 and (boss._attack_phase > 0.0 or hero.hp < hero.max_hp):
			boss_started_attack = true
			break
	_check(boss_started_attack, "对话 1 被打断后 99 号主动冲近并向米卡出招")
	_check(battle.battle_clock > 0.2, "正式开打后战斗计时器正常推进")

	# 把 A 形态（100 击）打倒 → 99 号跌坐在地，进入对话 2，且在对话 2 读完前绝不提前变身 B 形态
	while not boss._reviving:
		boss.take_damage(1, hero)
	_check(boss._reviving and boss.phase_index == 0, "A 形态 100 击打完后 99 号倒地，仍处 A 形态外观")
	_check(is_equal_approx(boss.actor.modulate.a, 1.0), "99 号跌坐在地保持 100% 清晰可见")

	# 推进 2.5 秒（超过原本 1.8s 复活时长）：必须停在对话 2，不能自动跳进 B 形态！
	for _i in range(150):
		battle._process(FRAME)
	_check(encounter.stage == EncounterType.STAGE_DIALOGUE_2 and bar.is_active(),
		"A 形态倒地落定后开启对话 2")
	_check(bar.current_dialogue_id() == EncounterType.DIALOGUE_2_ID, "当前对话序列为对话 2")
	_check(boss._reviving and boss.phase_index == 0,
		"对话 2 未读完前冻结复活倒计时，99 号一直坐在地上不会提前切 B 形态")

	# 读完对话 2 全部台词 → 触发核心破壳迸发进入 B 形态
	_advance_all_lines(bar)
	_check(encounter.stage == EncounterType.STAGE_PHASE_B_AWAKEN and not bar.is_active(),
		"对话 2 读完后进入破壳切换 B 形态演出")
	for _i in range(95):
		battle._process(FRAME)
		if encounter.stage == EncounterType.STAGE_PHASE_B_FIGHT:
			break
	_check(encounter.stage == EncounterType.STAGE_PHASE_B_FIGHT, "破壳演出完成后进入 B 形态战斗")
	_check(not boss._reviving and boss.phase_index == 1 and boss._sheet_key == "boss99_p2",
		"99 号成功切换为 B 形态 boss99_p2（裂壳核心）且满血开战")
	_check(int(boss.hp) == 1532 and int(boss.max_hp) == 1532, "B 形态满 1532 真实血条")

	# 把 B 形态（100 击）打完 → 99B 倒地不消失、不清波，开启对话 3
	var battle_finished_events: Array = []
	battle.battle_finished.connect(func(won: bool) -> void: battle_finished_events.append(won))
	boss.invulnerable_timer = 0.0
	while boss.is_alive:
		boss.take_damage(1, hero)
	_check(not boss.is_alive, "B 形态 100 击耗尽进入倒地状态")

	# 推进 2.0 秒（超过普通杂兵 1.4s 销毁计时）：99B 依然在场，正在进行对话 3，且尚未结算胜利
	for _i in range(120):
		battle._process(FRAME)
	_check(is_instance_valid(boss) and boss.is_inside_tree(), "对话 3 期间 99B 实体保留在地上不消失")
	_check(encounter.stage == EncounterType.STAGE_DIALOGUE_3 and bar.is_active(),
		"B 形态打完后开启对话 3")
	_check(battle.state == "running" and battle_finished_events.is_empty(),
		"对话 3 未结束前按住清波与战斗结算")

	# 校验对话 2 精简为 4 句、对话 3 恢复「说明你终于不是机器了」且不提前念出「今天，没有人被修好。」
	_check(EncounterType.DIALOGUE_2_LINES.size() == 4, "对话 2 精简为紧凑 4 句")
	var joined_d3 := ""
	for line_item in EncounterType.DIALOGUE_3_LINES:
		joined_d3 += String((line_item as Dictionary).get("text", ""))
	_check(joined_d3.contains("所以快乐是什么？"), "对话 3 包含核心问句『所以快乐是什么？』")
	_check(joined_d3.contains("我不能让 99 号和你和大家都快乐了。"), "对话 3 首句同步定稿台词")
	_check(joined_d3.contains("说明你终于不是机器了"), "对话 3 恢复核心台词『说明你终于不是机器了』")
	_check(not joined_d3.contains("今天，没有人被修好"), "对话 3 不再提前口头念出『今天，没有人被修好』，留给 12 秒后手写瞬间")
	var final_d3_line: Dictionary = EncounterType.DIALOGUE_3_LINES[EncounterType.DIALOGUE_3_LINES.size() - 1]
	_check(String(final_d3_line.get("speaker", "")) == "mika"
		and String(final_d3_line.get("text", "")).contains("早安，99 号"),
		"对话 3 末句由米卡温柔收束并引出 16 秒终幕")

	# 读完对话 3 → 放行清波并收束战斗
	_advance_all_lines(bar)
	_check(encounter.stage == EncounterType.STAGE_COMPLETED and not bar.is_active(),
		"对话 3 读完后进入完成态")
	battle._process(FRAME)
	_check(battle.state == "intermission", "对话 3 结束后下一帧正常触发最终波清空")

	battle.queue_free()
	await process_frame


func _test_melee_finish_phase_transitions_without_nil_crash() -> void:
	var battle := BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1920.0, 1080.0)
	battle.set_process(false)
	battle.set_final_encounter_enabled(true)
	battle.set_level(10)
	await process_frame

	var encounter = battle._final_encounter
	var bar = encounter.dialogue_bar
	var hero = battle.main_hero()
	var boss = battle.enemies[0]

	hero.is_invulnerable = true
	_advance_to_ambush(bar)
	for _i in range(45):
		battle._process(FRAME)
		if encounter.stage == EncounterType.STAGE_PHASE_A_FIGHT:
			break

	# 用带 launch 的重击收尾 A 形态第 100 击，同时保留在飞弹道验证对话清场与空指针防护。
	battle._on_ability_used(boss, "summon")
	_check(battle.projectiles.size() >= 1, "回归前场上存在一枚敌方脉冲弹道")
	boss.hp = 1
	boss.invulnerable_timer = 0.0
	if hero.is_knocked_down:
		hero._get_up()
	hero._cancel_attack()
	hero.hitstun = 0.0
	hero._heavy_cooldown = 0.0
	hero.position = boss.position + Vector2(-56.0, 0.0)
	hero.move_input = Vector2.ZERO
	hero._set_facing(true)
	_check(battle.heavy_attack(), "米卡贴近 99A 挥出重击收尾 A 形态")
	for _i in range(40):
		battle._process(FRAME)
		if boss._reviving:
			break
	_check(boss._reviving and encounter.stage in [EncounterType.STAGE_DIALOGUE_2_SETTLE, EncounterType.STAGE_DIALOGUE_2],
		"真实重击打倒 99A 后平稳进入对话 2 过渡态")
	_check(hero.attack_state == "" and hero._attack_move == null and is_zero_approx(hero._launch_air_followup_timer),
		"过场取消攻击后清空米卡招式引用且不误挂浮空追击窗口")
	_check(battle.projectiles.is_empty(), "进入对话 2 时已清场残留飞弹")

	for _i in range(40):
		battle._process(FRAME)
		if encounter.stage == EncounterType.STAGE_DIALOGUE_2:
			break
	_advance_all_lines(bar)
	for _i in range(95):
		battle._process(FRAME)
		if encounter.stage == EncounterType.STAGE_PHASE_B_FIGHT:
			break
	_check(encounter.stage == EncounterType.STAGE_PHASE_B_FIGHT and boss.phase_index == 1,
		"对话 2 结束后正常进入 99B 第二形态战斗")

	# 场上并排追加一个存活杂兵再以普攻收尾 99B，验证 _scan_attack_hits 循环不会在招式清空后二次解引用空值。
	var extra_minion = battle._spawn_extra_enemy({"key": "enemy_worker"}, boss.position + Vector2(20.0, 0.0))
	extra_minion.hp = 999
	extra_minion.max_hp = 999
	boss.hp = 1
	boss.invulnerable_timer = 0.0
	if hero.is_knocked_down:
		hero._get_up()
	hero._cancel_attack()
	hero.hitstun = 0.0
	hero.is_invulnerable = true
	hero.position = boss.position + Vector2(-56.0, 0.0)
	hero.move_input = Vector2.ZERO
	hero._set_facing(true)
	hero.attack_input()
	for _i in range(40):
		battle._process(FRAME)
		if not boss.is_alive:
			break
	_check(not boss.is_alive and encounter.stage in [EncounterType.STAGE_DIALOGUE_3_SETTLE, EncounterType.STAGE_DIALOGUE_3],
		"真实普攻打倒 99B 后（含多目标扫描）平稳进入对话 3")
	_check(hero.attack_state == "" and hero._attack_move == null,
		"终幕对话取消攻击后米卡攻击状态彻底归零")

	battle.queue_free()
	await process_frame


func _test_main_level10_flow_and_preview() -> void:
	var main := MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	main.intro.visible = false

	# 1) 全关预览进入第 10 关：同样开启局内三段对话，方便直接实机体验
	main.level_select.set_preview_mode(true)
	main._on_level_chosen(10)
	await process_frame
	_check(main.state == "battle", "全关预览可直入第 10 关战场")
	_check(main.realtime_battle._final_encounter.stage == EncounterType.STAGE_DIALOGUE_1,
		"全关预览进入第 10 关同样触发对话 1 对峙")

	# 2) 正常通关第 10 关：对话 3 结束 → 终波跳过商店直达战绩结算 → 点通关留档进制作人员表 → 回米卡的家
	main.level_select.set_preview_mode(false)
	main._preview_run = false
	main.game.start_new_run()
	main._start_level(10)
	await process_frame

	var encounter = main.realtime_battle._final_encounter
	var bar = encounter.dialogue_bar
	var hero = main.realtime_battle.main_hero()
	var boss = main.realtime_battle.enemies[0]
	_check(encounter.stage == EncounterType.STAGE_DIALOGUE_1, "正式进入第 10 关开启对话 1")

	# 快速走完对话 1 → 打完 A → 对话 2 → 打完 B → 对话 3
	_advance_to_ambush(bar)
	for _i in range(5):
		main.realtime_battle._process(FRAME)
	while not boss._reviving:
		boss.take_damage(1, hero)
	for _i in range(40):
		main.realtime_battle._process(FRAME)
	_advance_all_lines(bar)
	for _i in range(95):
		main.realtime_battle._process(FRAME)
		if encounter.stage == EncounterType.STAGE_PHASE_B_FIGHT:
			break
	boss.invulnerable_timer = 0.0
	while boss.is_alive:
		boss.take_damage(1, hero)
	for _i in range(45):
		main.realtime_battle._process(FRAME)
	_check(encounter.stage == EncounterType.STAGE_DIALOGUE_3, "主流程 B 形态击败后进入对话 3")
	_check(not main.results_panel.visible and not main.ending_panel.visible,
		"对话 3 期间不提前弹战绩结算或结局面板")

	_advance_all_lines(bar)
	main.realtime_battle._process(FRAME)
	await process_frame

	_check(main.ending_finale_panel.visible and not main.ending_panel.visible,
		"对话 3 结束后立即进入 16 秒纯情绪视觉收尾大片，不播 40s 双纸旧播片")
	main.ending_finale_panel.finish_now()
	await process_frame

	_check(not main.ending_finale_panel.visible and main.ending_panel.visible and main.ending_panel.is_credits_visible(),
		"16 秒收尾大片结束后直通制作人员表与通关留档")
	main.ending_panel._on_view_results()
	await process_frame
	_check(main.results_panel.visible and not main.ending_panel.visible,
		"制作人员表内可切换查看本局战绩结算面板")
	_check(main.results_panel._title.text == "全篇通关", "终局结算面板显示全篇通关")
	main.results_panel.next_pressed.emit()
	await process_frame
	_check(not main.results_panel.visible and main.ending_panel.visible and main.ending_panel.is_credits_visible(),
		"战绩结算点击通关留档可返回制作人员表")
	main.ending_panel._on_return_home()
	await process_frame
	_check(main.state == "home" and main.home.is_morning_clear(),
		"通关留档点击回到晴天小屋后返回 06:12 放晴大厅")

	main.queue_free()
	await process_frame


func _advance_all_lines(bar) -> void:
	var guard := 0
	while bar.is_active() and guard < 40:
		bar.advance_request()
		guard += 1


func _advance_to_ambush(bar) -> void:
	var guard := 0
	while bar.is_active() and guard < 40:
		bar.advance_request()
		guard += 1


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
