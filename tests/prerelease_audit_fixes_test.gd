extends SceneTree
## 发布前全量审计回归测试：覆盖本次修复的全部 P0/P1/视觉/机制/存档边界问题。

const MainType = preload("res://scripts/main_v2.gd")
const GameType = preload("res://scripts/game_model.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const HomeType = preload("res://scripts/ui/mika_home.gd")
const PostAnimType = preload("res://scripts/ui/post_level_anim_panel.gd")
const AudioDirectorType = preload("res://scripts/main_audio_director.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_level_switch_and_preview_isolation()
	await _test_modal_z_order_and_hud_refresh()
	await _test_training_fireball_and_hud_hiding()
	await _test_shop_replace_safety_and_luck_text()
	await _test_25d_hitboxes_and_combat_rules()
	await _test_banter_hud_and_go_badge()
	await _test_boss99_memory_video_overlay()
	_test_corrupted_save_and_settings()
	await _test_audio_sfx_cue_isolation()
	await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_level_switch_and_preview_isolation() -> void:
	var main = MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame

	# 1. 第 10 关开打后未通关切到第 1 关，game.level 不得被检查点回滚回 10。
	var cleared_9: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9]
	main.game.cleared_levels = cleared_9
	main.game.level = 10
	main._start_level(10)
	await process_frame
	_check(main.game.level == 10 and main.game.level_checkpoint_pending, "第 10 关正常挂起关卡检查点")
	main._start_level(1)
	await process_frame
	_check(main.game.level == 1, "从第 10 关中途切回第 1 关后 game.level 保持为 1（不被回滚为 10）")
	_check(main.realtime_battle.level == 1, "战场实际关卡同步为第 1 关")

	# 2. 全关预览模式不污染主线 level / ending_seen / game_cleared / owned_traits。
	main.game.level = 3
	main.game.ending_seen = false
	main.game.game_cleared = false
	var orig_traits: Array[String] = ["melee_damage"]
	main.game.owned_traits = orig_traits
	main._preview_run = true
	main._level._saved_campaign_level = 3
	main._start_level(10)
	await process_frame
	main._on_card_bought("move_speed", 3)
	_check(main.game.owned_traits.size() == 1 and not main.game.owned_traits.has("move_speed"),
		"全关预览模式购卡不写入主线存档 owned_traits")
	_check(main.realtime_battle.owned_traits.has("move_speed"),
		"全关预览模式购卡在当场战斗内真实生效")
	main._on_ending_sequence_finished()
	_check(not main.game.ending_seen and not main.game.game_cleared,
		"全关预览模式触发终章收束时不写 ending_seen 与 game_cleared")
	main._return_to_menu()
	await process_frame
	_check(not main._preview_run and main.game.level == 3,
		"退出全关预览模式后恢复主线 level=3 且清零 _preview_run")

	main.queue_free()
	await process_frame


func _test_modal_z_order_and_hud_refresh() -> void:
	var main = MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	_check(main.results_panel.z_index > 70, "结算面板 z_index 高于战斗对白条与特效层")
	_check(main.build_overview.z_index > main.battle_shop.z_index,
		"构筑一览 z_index 高于波间商店，商店按 Tab 不再发生隐形弹窗锁死")
	_check(main.pause_menu.z_index > main.build_overview.z_index,
		"暂停菜单 z_index 高于构筑一览")
	main._overlays.show_toast("测试提示")
	var toast_node: Control = main.content.get_child(main.content.get_child_count() - 1) as Control
	_check(toast_node != null and toast_node.z_index > main.confirm_dialog.z_index,
		"成就浮窗 toast z_index 高于确认弹窗")

	# 战斗 HUD clear_pickup_toast 与 refresh_key_hints 可正常调用。
	main._start_level(1)
	await process_frame
	var hud = main.realtime_battle._hud
	hud.show_pickup_toast("测试提示")
	_check(hud._pickup_toast_wrapper.visible, "PickupToast 显示正常")
	hud.clear_pickup_toast()
	_check(not hud._pickup_toast_wrapper.visible, "clear_pickup_toast 立刻收起残留提示")
	hud.refresh_key_hints()
	_check(hud._hint_label != null and hud._hint_label.text.contains("切姿"),
		"refresh_key_hints 正常刷新底部提示文案")

	main.queue_free()
	await process_frame


func _test_training_fireball_and_hud_hiding() -> void:
	var home = HomeType.new()
	home.size = Vector2(1920.0, 1080.0)
	root.add_child(home)
	await process_frame
	await process_frame

	home._open_training()
	await process_frame
	_check(not home._hud.info_panel.visible and not home._hud.top_buttons.visible
		and not home._hud.reset_save_button.visible and not home._hud.hint_panel.visible
		and not home._hud.difficulty_panel.visible,
		"进入木桩练习模式时彻底隐藏客厅外围 HUD")

	var training = home._overlays.training
	training._hero.position = Vector2(training._dummy.position.x - 220.0, training._dummy.position.y)
	training._hero._facing_right = true
	training._hero._throw_cooldown = 0.0
	var thrown: bool = training.throw_skill()
	_check(thrown, "练习模式可正常投出火球")
	for _i in range(45):
		training._process(1.0 / 60.0)
	_check(bool(training._checklist_done.get("fireball_hit", false)),
		"练习模式火球命中木桩正确触发 fireball_hit（修复练拳有成成就不可解锁）")

	training.close()
	await process_frame
	_check(home._hud.info_panel.visible and home._hud.top_buttons.visible
		and home._hud.difficulty_panel.visible,
		"退出木桩练习模式后完整恢复客厅 HUD")

	home.queue_free()
	await process_frame


func _test_shop_replace_safety_and_luck_text() -> void:
	# 1. replace_trait 拒绝不存在的 old_id
	var battle = BattleType.new()
	battle.size = Vector2(1920.0, 1080.0)
	root.add_child(battle)
	await process_frame
	_check(not battle.replace_trait("nonexistent_trait_xyz", "melee_damage"),
		"replace_trait 对未持有旧词条返回 false，拒绝白嫖空位")
	battle.apply_trait("melee_damage")
	_check(battle.replace_trait("melee_damage", "move_speed"),
		"replace_trait 对已持有旧词条正常替换")

	# 2. 满槽换卡 + 撤销级联回滚 + 前置依赖锁保护
	var shop = ShopType.new()
	shop.size = Vector2(1920.0, 1080.0)
	root.add_child(shop)
	await process_frame
	var full_11: Array[String] = [
		"melee_damage", "melee_speed", "melee_reach", "move_speed", "max_hp",
		"dash_cooldown", "melee_crit", "crit_damage", "charge_shot",
		"heavy_damage", "fireball_power",
	]
	var offered := [
		TraitsType.card_by_id("armor_plating"),  # 填满第 12 槽 (4 点)
		TraitsType.card_by_id("pet_bond"),       # 满槽后触发 1 点换卡
		TraitsType.card_by_id("air_mastery"),
	]
	shop.open(offered, 12, [6, 4, 2], "测试点数 12", 80,
		{"combo": 20, "combo_score": 60, "speed_score": 12, "synergy_bonus": 10, "trait_luck_bonus": 8, "luck": 90},
		Callable(), 0, full_11, 0, "simple")
	var luck_line := shop._luck_text(90,
		{"combo": 20, "combo_score": 60, "speed_score": 12, "synergy_bonus": 10, "trait_luck_bonus": 8}, 5)
	_check(luck_line.contains("共鸣 (+10)") and luck_line.contains("词条 (+8)"),
		"商店幸运拆解行完整列出共鸣与词条加分：%s" % luck_line)

	# 买第 1 张（填满 12/12），再以 1 点换卡买第 2 张，然后撤销第 1 张 -> 换卡应被级联取消并退点！
	shop._on_buy(shop._card_nodes[0])
	_check(shop.points == 8, "买满第 12 槽后剩余 8 点")
	shop._on_buy(shop._card_nodes[1])
	_check(shop._replace_overlay != null and shop._replace_overlay.visible,
		"满 12 槽后再买新核心卡弹出双列换卡浮层")
	# 确认前置卡 melee_crit 因被 crit_damage 依赖而被禁用
	var prereq_btn := shop._replace_list.find_child("Replace_melee_crit", true, false) as Button
	_check(prereq_btn != null and prereq_btn.disabled and prereq_btn.text.contains("前置被依赖"),
		"被后续升级卡依赖的前置词条在换卡列表中禁用")

	shop.select_replacement_slot("melee_damage")
	_check(shop._pending_replacements.size() == 1 and shop.points == 6,
		"确认 2 点换卡后进入待提交替换且扣 2 点")
	# 撤销第 1 张（armor_plating）：槽位跌破上限，换卡记录必须同步级联撤销并退还 2 点！
	shop._on_buy(shop._card_nodes[0])
	_check(shop._pending_replacements.is_empty() and shop.points == 12,
		"撤销暂存核心卡导致不满槽时级联取消换卡并全额退点（封堵 2 点白嫖漏洞）")

	shop.queue_free()
	battle.queue_free()
	await process_frame


func _test_25d_hitboxes_and_combat_rules() -> void:
	var battle = BattleType.new()
	battle.size = Vector2(1920.0, 1080.0)
	root.add_child(battle)
	await process_frame
	battle.set_level(1)
	await process_frame
	var hero = battle.main_hero()
	hero.position = Vector2(360.0, BattleConfig.BATTLE_LANE_Y[0])

	# 1. 敌方直线弹带纵深检测：跨带不会隔空命中
	var hp_before := int(hero.hp)
	var proj = battle._projectiles.spawn_projectile(
		Vector2(360.0, BattleConfig.BATTLE_LANE_Y[2] - 42.0), [hero], 12, true, Vector2.LEFT)
	_check(proj.check_lane_depth, "敌方直线弹启用 2.5D 纵深检测")
	_check(not proj._hits_victim(hero), "不同泳道的敌方直线弹不得隔空命中米卡")
	_check(int(hero.hp) == hp_before, "米卡血量不受邻带敌弹影响")

	# 2. 炮兵炸弹可跳跃躲避
	var bomb = battle._projectiles.spawn_projectile(
		hero.position, [hero], 15, true, Vector2.ZERO)
	bomb.impact_radius = 84.0
	hero.jump_height = 52.0
	battle._projectiles.on_projectile_impact(bomb, 15)
	_check(int(hero.hp) == hp_before, "米卡起跳（jump_height>=36）时可安全躲避炮兵落地爆炸")
	hero.jump_height = 0.0

	# 3. Boss 99 梦盒爆炸遵循 2.5D 椭圆，邻带远处不被竖直圆误伤
	var box_data := {"pos": Vector2(hero.position.x, hero.position.y + 72.0), "radius": 82.0, "damage": 12}
	battle._abilities._boss99_hazards._tick_happiness_box(box_data, null, 1.0, 1.0, hero, true)
	_check(int(hero.hp) == hp_before, "99 号梦盒 2.5D 椭圆爆炸不隔带误伤远处泳道米卡")

	# 4. 倒地/起身保护期间绝不误触完美闪避
	var boss_unit = battle.enemies[0] if not battle.enemies.is_empty() else null
	if boss_unit != null:
		boss_unit.position = Vector2(hero.position.x + 80.0, hero.position.y)
		var last_dodged := {"value": true}
		boss_unit.strong_attack_resolved.connect(func(_e, dodged: bool) -> void:
			last_dodged["value"] = dodged)
		hero.is_knocked_down = true
		hero.is_invulnerable = true
		boss_unit._attack_target = hero
		boss_unit._strong_attack_active = true
		boss_unit._attack_facing_right = false
		boss_unit._resolve_attack()
		_check(not bool(last_dodged["value"]), "米卡倒地期间绝不误触完美闪避")
		hero.is_knocked_down = false
		hero.is_invulnerable = false

	# 5. 撞击 2 件共鸣同时加成火球伤害（兑现「攻击力 +15%」）
	battle.apply_trait("heavy_damage")
	battle.apply_trait("domino_blast")
	_check(hero.synergy_level("brawler") >= 2, "2 张撞击卡激活撞击 2 件共鸣")
	var expected_fb := roundi(float(hero.atk_melee) * 1.15)
	battle._projectiles.spawn_player_throw(hero.position, [], Vector2.RIGHT, hero)
	var spawned_fb = battle._projectiles.projectiles[battle._projectiles.projectiles.size() - 1]
	_check(int(spawned_fb.damage) == expected_fb,
		"撞击 2 件共鸣使火球同样获得 +15%% 攻击力加成（%d == %d）" % [int(spawned_fb.damage), expected_fb])

	battle.queue_free()
	await process_frame


func _test_banter_hud_and_go_badge() -> void:
	var battle = BattleType.new()
	battle.size = Vector2(1920.0, 1080.0)
	root.add_child(battle)
	await process_frame
	battle.set_banter_enabled(true)
	battle.set_level(2)
	await process_frame
	battle._banter.on_wave_started(2)
	await process_frame
	_check(battle._hud._dialogue_mode and not battle._hud._skill_wrapper.visible and not battle._hud._hint_wrapper.visible,
		"小 Boss 开场微对白自动收起底部技能栏与按键提示，避免压字")
	battle._banter.close_immediately()
	await process_frame
	_check(not battle._hud._dialogue_mode and battle._hud._skill_wrapper.visible,
		"小 Boss 微对白结束后自动恢复底部技能栏")

	battle._stage_advance._show_go_badge(1)
	await process_frame
	var badge: Control = battle._stage_advance._go_badge
	_check(badge != null and badge.grow_horizontal == Control.GROW_DIRECTION_BEGIN,
		"StageGoBadge 设为向左扩展（GROW_DIRECTION_BEGIN），不越右屏边界")

	battle.queue_free()
	await process_frame


func _test_boss99_memory_video_overlay() -> void:
	var panel = PostAnimType.new()
	panel.size = Vector2(1920.0, 1080.0)
	root.add_child(panel)
	await process_frame
	panel.start_sequence(PostAnimType.SEQUENCE_BOSS99_MEMORY)
	await process_frame
	if panel._video_stream != null:
		var has_hidden_plaque := false
		for node in panel._sign_nodes:
			if node is Control and not (node as Control).visible:
				has_hidden_plaque = true
				break
		_check(has_hidden_plaque,
			"99 号身世动画走正式视频轨时隐藏平面贴片牌（透视白板文字已烘焙进视频）")
		panel.seek_to_time(12.90)
		var all_clocks_faded := true
		for node in panel._sign_nodes:
			if node is Control and (node as Control).visible and (node as Control).modulate.a > 0.05:
				all_clocks_faded = false
				break
		_check(all_clocks_faded,
			"Shot 4A 22:00 钟表角标在 12.85s 撕纸转场前干净淡出")
	else:
		_check(true, "无视频轨降级环境跳过视频贴片检查")
	panel.stop_immediately()
	panel.queue_free()
	await process_frame


func _test_corrupted_save_and_settings() -> void:
	var game = GameType.new()
	var ok: bool = game.load_from_save({
		"version": 3,
		"phase": null,
		"level": null,
		"wave": null,
		"chips": "bad",
		"unlocked": null,
		"owned_traits": [null, "melee_damage", ""],
		"level_checkpoint": null,
		"level_checkpoint_pending": true,
		"boss_rush_best_time": null,
		"level_ranks": {"1": null, "2": "S"},
	})
	_check(ok and game.level == 1 and game.wave == 1 and bool(game.unlocked.get("mika", false)),
		"损坏/含 null 的 JSON 存档可安全回退且不崩溃")
	var bindings := SettingsType.resolve_loaded_bindings({
		"bindings": {"attack": null, "jump": "broken", "dash": KEY_SHIFT},
		"bindings_version": null,
	})
	_check(int(bindings.get("attack", 0)) == KEY_J and int(bindings.get("jump", 0)) == KEY_SPACE,
		"损坏/含 null 的键位设置安全回退到默认键位")


func _test_audio_sfx_cue_isolation() -> void:
	var host := Node.new()
	root.add_child(host)
	var audio = AudioDirectorType.new()
	audio.initialize(host)
	audio.build()
	if not audio._sfx_players.is_empty():
		var ch: AudioStreamPlayer = audio._sfx_players[0]
		audio._last_play_channel["whiff"] = ch
		ch.set_meta("active_cue", "hit_heavy")
		if audio._sfx_streams.has("hit_heavy_1"):
			ch.stream = audio._sfx_streams["hit_heavy_1"]
			ch.play()
			audio._stop_active_cue("whiff")
			_check(String(ch.get_meta("active_cue", "")) == "hit_heavy",
				"SFX 通道被复用于其他音效时，_stop_active_cue('whiff') 不误停该通道")
		else:
			_check(true, "无命中音频流时跳过播放校验")
	audio.stop_all()
	_check(audio._active_bgm_asset == "", "stop_all 清空 _active_bgm_asset 与活跃 BGM 状态")
	host.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
