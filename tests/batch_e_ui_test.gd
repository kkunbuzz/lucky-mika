extends SceneTree
## Batch E 回归测试：
## E1: 暂停页「本局记录」真实回显（关卡/难度/构筑词条数）与退出按钮降权样式。
## E2: 战场 HUD 与角色脚下标签减噪（米卡受击短暂露条、杂兵/Boss 隐藏脚下名、
##     底部按键提示仅第 1 关显示、右下技能栏无文字标签 + 冷却环）。

const MainScene = preload("res://scenes/Main2.tscn")
const BattleType = preload("res://scripts/realtime_battle.gd")
const StoryType = preload("res://scripts/story_library.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_e1_pause_context_and_quit_button()
	await _test_e2_actor_chrome_and_hud_reduction()
	print("BATCH E UI TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_e1_pause_context_and_quit_button() -> void:
	var main = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	main._start_level(5)
	await process_frame
	await process_frame

	var battle = main.realtime_battle
	_check(battle != null, "E1 进入战斗成功")
	if battle == null:
		main.queue_free()
		await process_frame
		return

	# 模拟买一张词条卡并打开暂停菜单
	battle.apply_trait("heavy_damage")
	main._open_pause()
	await process_frame

	var pause = main.pause_menu
	_check(pause != null and pause.visible, "E1 暂停菜单已打开")
	_check(pause._level_label != null and pause._level_label.text.contains("05") \
			and pause._level_label.text.contains(StoryType.level_title(5)) \
			and not pause._level_label.text.contains("—"),
		"E1 暂停页显示真实关卡号与标题（实测：%s）" % (pause._level_label.text if pause._level_label != null else "null"))
	_check(pause._difficulty_label != null and not pause._difficulty_label.text.contains("—") \
			and (pause._difficulty_label.text.contains("简单") or pause._difficulty_label.text.contains("困难")),
		"E1 暂停页显示真实难度（实测：%s）" % (pause._difficulty_label.text if pause._difficulty_label != null else "null"))
	_check(pause._build_label != null and pause._build_label.text.contains("1 个词条"),
		"E1 暂停页显示真实构筑词条数（实测：%s）" % (pause._build_label.text if pause._build_label != null else "null"))

	# 进入设置再返回暂停页，摘要仍保留真实值
	main._open_settings()
	await process_frame
	main._close_settings()
	await process_frame
	_check(pause.visible and pause._build_label.text.contains("1 个词条"),
		"E1 从设置返回暂停页后摘要仍保持真实值")

	# 退出按钮已降权为浅底线框样式（非实心红块）
	var quit_btn: Button = pause.find_child("QuitButton", true, false) as Button
	_check(quit_btn != null, "E1 存在 QuitButton 节点")
	if quit_btn != null:
		var normal_sb: StyleBoxFlat = quit_btn.get_theme_stylebox("normal") as StyleBoxFlat
		_check(normal_sb != null and normal_sb.bg_color.a < 0.35 and normal_sb.border_width_left >= 1,
			"E1 退出按钮改为浅底线框次级样式")

	main.queue_free()
	await process_frame


func _test_e2_actor_chrome_and_hud_reduction() -> void:
	var battle = BattleType.new()
	battle.size = Vector2(1920.0, 1080.0)
	battle.set_onboarding_enabled(false)
	root.add_child(battle)
	await process_frame

	# 第 1 关：底部按键提示条可见
	battle.set_level(1)
	battle._process(0.05)
	await process_frame
	_check(battle._hud._hint_wrapper.visible, "E2 第 1 关显示底部按键提示条")

	var hero = battle.main_hero()
	_check(hero != null and hero.actor != null, "E2 米卡存在")
	if hero != null and hero.actor != null:
		_check(not hero.actor.name_label.visible and not hero.actor.hp_bar.visible,
			"E2 米卡默认隐藏脚下名字与绿色血条")
		hero.take_damage(8, null)
		_check(hero.actor.hp_bar.visible and not hero.actor.name_label.visible,
			"E2 米卡受击后短暂露出脚下血条且仍不显示名字")
		hero.tick(1.6)
		_check(not hero.actor.hp_bar.visible,
			"E2 米卡受击 1.5s 后脚下血条自动隐藏")

	# 召唤伙伴保留身份标识
	battle.apply_trait("summon_shark")
	battle._process(0.05)
	var found_summon := false
	for ally in battle.heroes:
		if is_instance_valid(ally) and ally.hero_key != "mika" and ally.actor != null:
			found_summon = true
			_check(ally.actor.name_label.visible and ally.actor.name_label.modulate.a > 0.9,
				"E2 召唤伙伴仍保留脚下名字标识")
			break
	_check(found_summon, "E2 成功召唤鲨鲨伙伴")

	# 第 5 关：底部按键提示条隐藏
	battle.set_level(5)
	battle._process(0.05)
	await process_frame
	_check(not battle._hud._hint_wrapper.visible, "E2 第 2 关起隐藏底部按键提示条")

	# 杂兵与 Boss 脚下名字视觉隐藏，杂兵血条变细
	var boss = battle._spawn_enemy({"key": "boss_police", "lane": battle.lane_y(1)})
	_check(boss != null and boss.actor != null, "E2 Boss 生成成功")
	if boss != null and boss.actor != null:
		_check(boss.actor.name_label.modulate.a <= 0.01,
			"E2 Boss 脚下名字视觉隐藏（由顶部 Boss 血条承载）")
		_check(boss.actor.hp_bar.size.y <= 5.5,
			"E2 敌方脚下血条已收细至 5px")

	# 右下技能栏：半透明暗底、去掉文字标签、就绪清晰 / 冷却压暗加环
	var hud = battle._hud
	var dock_sb: StyleBoxFlat = hud._skill_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_check(dock_sb != null and dock_sb.bg_color.a >= 0.35 and dock_sb.bg_color.a <= 0.55,
		"E2 技能栏底板为半透明暗底（实测 alpha=%.2f）" % (dock_sb.bg_color.a if dock_sb != null else -1.0))
	_check(not hud._dash_label.visible and not hud._throw_label.visible and not hud._heavy_label.visible,
		"E2 技能栏隐藏文字标签，仅保留图标与冷却环")
	hud.set_throw(0.0, 6.0)
	var throw_wrap: Control = hud._skill_block._tiles["throw"]["icon_wrap"]
	_check(throw_wrap.modulate.a >= 0.78, "E2 技能就绪时图标清晰可见")
	hud.set_throw(2.5, 6.0)
	_check(throw_wrap.modulate.a <= 0.48, "E2 技能冷却中图标压暗并显示冷却环")

	battle.queue_free()
	await process_frame


func _check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("[FAIL] " + label)
		print("[FAIL] " + label)
