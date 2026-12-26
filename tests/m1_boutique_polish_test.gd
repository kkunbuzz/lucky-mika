extends SceneTree
## Milestone 1 精品化专项回归：
##   1. 实时波间商店骰子结算（零芯片/过载幽灵文案、顺子加成、蛇眼保底 7 点 + 0 印章救急赠章）
##   2. 米卡的家地名统一（NEW BEIJING）与首次游玩引导文案/按钮高亮
##   3. 关前手帐文案去跳戏词（ing / 颜文字 / upup）
##   4. 选关页“全关预览”默认隐匿并在通关第 10 关或设置开启后显现
##   5. 战斗 HUD 技能图标全面切至 C4 手帐体系 + 底部操作提示条不越界不重叠
##   6. 第 1 关首通非侵入式手帐教学（3 波逐步触发与自动打勾淡出）

const DiceType = preload("res://scripts/dice_v2.gd")
const MainType = preload("res://scripts/main_v2.gd")
const HomeType = preload("res://scripts/ui/mika_home.gd")
const StoryLibraryType = preload("res://scripts/story_library.gd")
const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const HudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_wave_shop_dice()
	await _test_snake_eyes_main_flow()
	await _test_home_onboarding_and_city_name()
	_test_story_copy_polish()
	await _test_level_select_preview_visibility()
	await _test_hud_journal_icons_and_hint()
	await _test_level1_onboarding_director()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_wave_shop_dice() -> void:
	var dice := DiceType.new()
	var snake := dice.evaluate_wave_shop([1, 1, 1])
	_check(int(snake["points"]) == 7, "三连蛇眼保底 7 点而非 0 点空手")
	_check(bool(snake["bonus_stamp"]), "蛇眼标记赠送应急印章")
	_check(not String(snake["description"]).contains("芯片") and not String(snake["description"]).contains("过载"),
		"蛇眼文案无芯片/过载幽灵字眼")

	var snake2 := dice.evaluate_wave_shop([6, 1, 1])
	_check(int(snake2["points"]) == 8, "6+1+1 蛇眼取 max(7, 8) = 8 点")
	_check(bool(snake2["bonus_stamp"]), "双 1 蛇眼同样触发应急印章标记")

	var straight := dice.evaluate_wave_shop([4, 2, 3])
	_check(bool(straight["straight"]) and int(straight["points"]) == 13, "顺子 2-3-4 合计 9 + 4 = 13 点")
	_check(String(straight["description"]).contains("顺子"), "顺子文案明确提示顺子连星")

	var pair := dice.evaluate_wave_shop([5, 5, 2])
	_check(bool(pair["pair"]) and int(pair["points"]) == 15, "对子 5 合计 12 + 3 = 15 点")
	_check(not String(pair["description"]).contains("过载"), "对子文案无过载幽灵字眼")

	var triple := dice.evaluate_wave_shop([6, 6, 6])
	_check(bool(triple["triple"]) and int(triple["points"]) == 24, "三连六合计 18 + 6 = 24 点")
	_check(not String(triple["description"]).contains("过载"), "三同文案无过载幽灵字眼")


func _test_snake_eyes_main_flow() -> void:
	var main = MainType.new()
	root.add_child(main)
	await process_frame
	await process_frame
	main.save_enabled = false
	main.realtime_battle._luck.reset_run()
	_check(main.realtime_battle.stamp_count() == 0, "初始印章为 0")
	_check(main._points_for_faces([1, 1, 1]) == 7, "主流程印章预览采用蛇眼保底 7 点口径")
	main._battle_flow.open_wave_shop([1, 1, 1])
	await process_frame
	_check(main.battle_shop.visible, "蛇眼打开波间商店")
	_check(main.battle_shop.points == 7, "蛇眼商店预算为 7 点")
	_check(main.realtime_battle.stamp_count() == 1, "0 印章遇蛇眼自动补发 1 枚应急印章")
	main.queue_free()
	await process_frame


func _test_home_onboarding_and_city_name() -> void:
	var home = HomeType.new()
	home.size = Vector2(1280.0, 720.0)
	root.add_child(home)
	await process_frame
	await process_frame

	var labels := _collect_labels(home)
	var has_new_beijing := false
	var has_new_kyoto := false
	for lbl in labels:
		if lbl.text.contains("NEW BEIJING"):
			has_new_beijing = true
		if lbl.text.contains("NEW KYOTO"):
			has_new_kyoto = true
	_check(has_new_beijing and not has_new_kyoto, "米卡的家抬头统一为 2079 NEW BEIJING")

	home.set_session_summary(0, 1, false, "simple")
	_check(home._journal_button.text == "开始冒险", "新存档右上主入口清晰标示为开始冒险")
	_check(home._status_label.text.contains("0 / 10"), "新存档极简状态栏清晰展示当前章节进度")
	home.set_session_summary(2, 3, true, "simple")
	_check(home._journal_button.text == "继续冒险", "已有进度后主入口保持继续冒险 CTA 文案")

	home.queue_free()
	await process_frame


func _test_story_copy_polish() -> void:
	for sid in ["before_2", "before_4", "before_5"]:
		var pages := StoryLibraryType.pages_for(sid)
		_check(pages.size() == 1, "%s 存在 1 页手帐剧情" % sid)
		var combined := pages[0].mika_body + "\n" + pages[0].system_body
		_check(not combined.contains("ing") and not combined.contains("´д") and not combined.contains("upup"),
			"%s 已清理跳戏草稿词" % sid)


func _test_level_select_preview_visibility() -> void:
	var saved_shortcut := SettingsType.show_preview_shortcut()
	SettingsType.set_value("show_preview_shortcut", false)

	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var select = LevelSelectType.new()
	host.add_child(select)
	select.set_progress(1, [])
	await process_frame
	await process_frame

	_check(select._preview_button != null and not select._preview_button.visible,
		"首轮未通关且未开设置时隐藏开发向全关预览按钮")
	select.set_progress(10, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	_check(select._preview_button.visible, "通关第 10 关后自动解锁显示全关预览按钮")
	select.set_progress(1, [])
	_check(not select._preview_button.visible, "切回未通关状态再次隐藏")
	SettingsType.set_value("show_preview_shortcut", true)
	select.set_progress(1, [])
	_check(select._preview_button.visible, "在设置开启开关后显示全关预览按钮")

	SettingsType.set_value("show_preview_shortcut", saved_shortcut)
	host.queue_free()
	await process_frame


func _test_hud_journal_icons_and_hint() -> void:
	var hud = HudType.new()
	hud.size = Vector2(1280.0, 720.0)
	root.add_child(hud)
	await process_frame
	await process_frame

	for block_name in ["DashBlock", "ThrowBlock", "HeavyBlock", "ChargeBlock"]:
		var row := hud.find_child(block_name, true, false)
		_check(row != null, "HUD 存在技能行 %s" % block_name)
		var icon_tex_path := ""
		if row != null:
			var rects := _collect_texture_rects(row)
			for r in rects:
				if r.texture != null:
					icon_tex_path = r.texture.resource_path
					break
		_check(icon_tex_path.contains("ui_journal_v4/shop/trait_"),
			"%s 使用 C4 手帐图标（实测 %s）" % [block_name, icon_tex_path])

	var hint_rect: Rect2 = hud._hint_wrapper.get_global_rect()
	var skill_rect: Rect2 = hud._skill_wrapper.get_global_rect()
	_check(not hint_rect.intersects(skill_rect), "1280×720 下底部操作提示条与右侧技能栏不重叠")
	var hint_labels := _collect_labels(hud._hint_wrapper)
	_check(not hint_labels.is_empty() and hint_labels[0].text.contains("攻击") and hint_labels[0].text.contains("追猎"),
		"底部操作提示条同时展示基础攻击/跳跃与追猎/构筑快捷键")

	hud.queue_free()
	await process_frame


func _test_level1_onboarding_director() -> void:
	var battle = BattleType.new()
	battle.size = Vector2(1280.0, 720.0)
	root.add_child(battle)
	await process_frame
	await process_frame

	_check(not battle._onboarding.enabled, "离线战斗默认关闭新手教学便签")
	battle.set_onboarding_enabled(true)
	battle.set_level(1)
	await process_frame
	_check(battle._onboarding.active_step_id == "wave1_combo", "第 1 关第 1 波激活基础连招教学")
	_check(battle._onboarding._note_root.visible, "第 1 关第 1 波便签可见")
	battle._onboarding.on_hero_hit("mika_aerial", 6)
	_check(battle._onboarding.completed_steps.has("wave1_combo"), "打出空连或 6 连击自动完成第 1 步教学")

	battle._start_wave(1)
	_check(battle._onboarding.active_step_id == "wave2_guard_break", "第 2 波激活破防/绕背教学")
	battle._onboarding.on_hero_hit("mika_heavy", 1)
	_check(battle._onboarding.completed_steps.has("wave2_guard_break"), "重击命中自动完成第 2 步教学")

	battle._start_wave(2)
	_check(battle._onboarding.active_step_id == "wave3_fireball", "第 3 波激活火球教学")
	battle._onboarding.on_hero_threw_fireball()
	_check(battle._onboarding.completed_steps.has("wave3_fireball"), "投出火球自动完成第 3 步教学")

	battle.set_level(2)
	_check(not battle._onboarding._note_root.visible, "进入第 2 关自动隐藏第 1 关新手便签")

	battle.queue_free()
	await process_frame


func _collect_labels(node: Node) -> Array[Label]:
	var out: Array[Label] = []
	if node is Label:
		out.append(node as Label)
	for child in node.get_children():
		out.append_array(_collect_labels(child))
	return out


func _collect_texture_rects(node: Node) -> Array[TextureRect]:
	var out: Array[TextureRect] = []
	if node is TextureRect:
		out.append(node as TextureRect)
	for child in node.get_children():
		out.append_array(_collect_texture_rects(child))
	return out


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
