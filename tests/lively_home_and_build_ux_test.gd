extends SceneTree
## 「热闹客厅」跨周目召唤与客厅入住、末波「吉星高照」修复、满槽 1 点换卡、
## 构筑界面精简（商店 / Tab 构筑一览 / HUD 左列合并标星）与家猫摸头互动专项测试。

const MainType = preload("res://scripts/main_v2.gd")
const GameType = preload("res://scripts/game_model.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const BuildType = preload("res://scripts/ui/build_overview.gd")
const HudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")
const HomeType = preload("res://scripts/ui/mika_home.gd")
const AudioType = preload("res://scripts/main_audio_director.gd")

var checks := 0
var failures := 0
var _host: Control


func _init() -> void:
	_host = Control.new()
	_host.name = "LivelyHomeBuildUxTestHost"
	_host.size = Vector2(1920.0, 1080.0)
	root.add_child(_host)
	call_deferred("_run")


func _run() -> void:
	await _test_lively_living_room_achievement_and_persistence()
	await _test_final_wave_lucky_80_and_meta_toast()
	await _test_one_point_full_slot_replace()
	await _test_simplified_shop_overview_and_hud_traits()
	await _test_home_cat_petting_and_living_room_companions()
	_host.queue_free()
	await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_lively_living_room_achievement_and_persistence() -> void:
	# 1) 仅通关 1~3 关但从未召唤过伙伴，不再自动误解锁「热闹客厅」。
	var main := MainType.new()
	main.save_enabled = false
	_host.add_child(main)
	await process_frame
	main.intro.visible = false
	main.game.start_new_run()
	main.game.mark_level_cleared(1)
	main.game.mark_level_cleared(2)
	main.game.mark_level_cleared(3)
	main.game._apply_story_unlocks()
	var ctx_before: Dictionary = main._progress.build_achievement_context(true)
	_check(not bool(ctx_before.get("all_allies_unlocked", false)),
		"仅通关 1~3 关未召唤伙伴时不会误解锁「热闹客厅」")

	# 2) 累计跨局召唤过 shark / dog / cat 后解锁「热闹客厅」，且跨新周目持久化。
	main._start_level(1)
	await process_frame
	main._on_card_bought("summon_shark", 5)
	_check(main.game.summoned_allies.has("shark") and not main.game.unlocked_achievements.has("allies_ready"),
		"召唤第 1 位伙伴鲨鲨后记录进度但尚未集齐")
	main._on_card_bought("summon_dog", 5)
	_check(main.game.summoned_allies.has("dog") and not main.game.unlocked_achievements.has("allies_ready"),
		"召唤第 2 位伙伴哈士奇后记录进度但尚未集齐")
	main._on_card_bought("summon_cat", 5)
	_check(main.game.has_all_allies_summoned(), "累计召唤三名伙伴后 has_all_allies_summoned 为真")
	_check(main.game.unlocked_achievements.has("allies_ready"),
		"集齐三位伙伴召唤后立即解锁「热闹客厅」成就")

	# 3) 存档读写与旧档兼容回填。
	var snap: Dictionary = main.game.to_save()
	var restored := GameType.new()
	_check(restored.load_from_save(snap) and restored.has_all_allies_summoned(),
		"summoned_allies 正确落盘并读档恢复")
	restored.start_new_run()
	_check(restored.has_all_allies_summoned(), "重开新周目保留已召唤伙伴记录与客厅常驻资格")

	# 旧存档仅有 allies_ready 成就而无 summoned_allies 字段时自动补齐。
	snap.erase("summoned_allies")
	var legacy := GameType.new()
	_check(legacy.load_from_save(snap) and legacy.has_all_allies_summoned(),
		"已解锁「热闹客厅」的旧存档读档时自动补齐三位常驻伙伴")

	# 4) 切回客厅后三位伙伴均已入住显示。
	main._show_state(MainType.STATE_HOME)
	await process_frame
	_check(main.home.is_companion_present("cat")
		and main.home.is_companion_present("dog")
		and main.home.is_companion_present("shark"),
		"累计召唤过的鲨鲨与哈士奇已入住客厅陪伴小白猫")

	main.queue_free()
	await process_frame


func _test_final_wave_lucky_80_and_meta_toast() -> void:
	var main := MainType.new()
	main.save_enabled = false
	_host.add_child(main)
	await process_frame
	main.intro.visible = false
	main.game.start_new_run()
	main._start_level(10)
	await process_frame
	# 模拟第 10 关单波（跳过波间商店的最终波）打出 28 连击，幸运达 84+。
	main.realtime_battle._luck.combo_max = 28
	main.realtime_battle._luck.wave_time = 25.0
	main._on_battle_wave_cleared(0, true)
	_check(main.realtime_battle.run_max_luck() >= 80,
		"跳过商店的最终波仍正常结算幸运并记录至 run_max_luck（实际=%d）" % main.realtime_battle.run_max_luck())
	var fresh: Array = main._progress.settle_battle(true)
	_check(fresh.has("lucky_80") or main.game.unlocked_achievements.has("lucky_80"),
		"最终波打出 80+ 幸运通关后可正常解锁「吉星高照」")

	main.queue_free()
	await process_frame


func _test_one_point_full_slot_replace() -> void:
	var shop := ShopType.new()
	_host.size = Vector2(1280.0, 720.0)
	_host.add_child(shop)
	await process_frame

	var ten_hard := [
		"melee_damage", "melee_reach", "melee_knockback", "heavy_damage",
		"melee_speed", "move_speed", "dash_cooldown", "max_hp",
		"fireball_power", "charge_power",
	]
	# 困难模式 10/10 满槽：手里仅有 2 点点数，也能触发原价 9 点的「冲刺斩」满槽 2 点替换！
	shop.open(
		[TraitsType.card_by_id("dash_attack"), TraitsType.card_by_id("heal"), TraitsType.card_by_id("melee_damage")],
		2, [1, 1, 1], "测试", 20, {}, Callable(), 0, ten_hard, 0, "hard"
	)
	await process_frame
	var buy0 := shop._card_nodes[0].find_child("Buy", true, false) as Button
	var price0 := shop._card_nodes[0].find_child("Price", true, false) as Label
	var buy1 := shop._card_nodes[1].find_child("Buy", true, false) as Button
	_check(buy0 != null and not buy0.disabled and buy0.text.contains("2 点替换"),
		"10/10 满槽且仅剩 2 点时，原价 9 点新核心可点「2 点替换」")
	_check(price0 != null and price0.text.contains("2 点换"), "满槽新核心卡面价格提示「2 点换」")
	_check(buy1 != null and buy1.disabled, "普通补给卡（3 点）在仅剩 2 点时依然不可买")

	shop._on_buy(shop._card_nodes[0])
	_check(shop._replace_overlay.visible and shop.points == 2, "点击满槽新核心弹出替换窗且暂不扣点")
	_check(shop.select_replacement_slot("max_hp"), "选择替换旧核心 max_hp 成功")
	_check(shop.points == 0 and int(shop._bought.get("dash_attack", -1)) == 2,
		"确认槽位替换后仅扣除 2 点（剩余点数=0）")
	# 再点一次撤销，原价退还 2 点。
	shop._on_buy(shop._card_nodes[0])
	_check(shop.points == 2 and not shop._bought.has("dash_attack") and not shop._pending_replacements.has("dash_attack"),
		"撤销满槽替换完整退还 2 点并清理暂存替换")

	# 1 点时连 2 点替换也必须禁用。
	shop.points = 1
	shop._refresh_card_states()
	_check(buy0.disabled, "1 点时满槽 2 点替换按钮禁用")
	shop.queue_free()
	await process_frame

	# 满槽 1 点替换继承星级（3★ 旧核心 -> 可叠星新核心立即获得 3★；唯一机制卡保持 1★）。
	var main := MainType.new()
	main.save_enabled = false
	_host.add_child(main)
	await process_frame
	main.intro.visible = false
	main._start_level(2)
	await process_frame
	var full_12 := [
		"melee_damage", "melee_damage", "melee_damage",
		"melee_reach", "melee_knockback", "heavy_damage",
		"melee_speed", "move_speed", "dash_cooldown",
		"max_hp", "charge_power", "armor_plating", "pet_bond", "air_mastery",
	]
	main.game.owned_traits.clear()
	for t in full_12:
		main.game.remember_trait(t)
	main.realtime_battle.restore_persistent_traits(main.game.owned_traits)
	main.battle_shop.open(
		[TraitsType.card_by_id("fireball_power"), TraitsType.card_by_id("dash_attack"), TraitsType.card_by_id("heal")],
		2, [1, 1, 1], "星级继承测试", 30, {}, Callable(), 0, main.realtime_battle.owned_traits, 0, "simple"
	)
	if not main.battle_shop.trait_replaced.is_connected(Callable(main._battle_flow, "on_trait_replaced")):
		main.battle_shop.trait_replaced.connect(Callable(main._battle_flow, "on_trait_replaced"))
	main.battle_shop._on_buy(main.battle_shop._card_nodes[0]) # fireball_power (repeatable)
	var inherit_btn := main.battle_shop._replace_overlay.find_child("Replace_melee_damage", true, false) as Button
	_check(inherit_btn != null and inherit_btn.text.contains("3★"),
		"替换弹窗明确标示可叠星新卡将换入 3★")
	_check(main.battle_shop.select_replacement_slot("melee_damage"), "花 2 点替换 3★ melee_damage")
	_check(main.battle_shop.points == 0, "满槽替换只扣 2 点")
	main.battle_shop._on_continue()
	var fb_stars := TraitsType.star_rank("fireball_power", main.realtime_battle.owned_traits, "simple")
	_check(fb_stars == 3 and TraitsType.star_rank("fireball_power", main.game.owned_traits, "simple") == 3,
		"花 2 点替换 3★ 旧核心后，可叠星新核心 fireball_power 直接继承为 3★")
	var hero = main.realtime_battle.main_hero()
	_check(float(hero.fireball_damage_scale) > 1.9,
		"继承 3★ 的 fireball_power 实时生效三次倍率（1.25^3 ≈ 1.95，实际=%.2f）" % float(hero.fireball_damage_scale))
	main.queue_free()
	await process_frame


func _test_simplified_shop_overview_and_hud_traits() -> void:
	# 1) 商店精简检查：4 枚短流派徽章、无卡内长共鸣、空选隐藏冗余 Skip 按钮。
	var shop := ShopType.new()
	_host.size = Vector2(1536.0, 864.0)
	_host.add_child(shop)
	await process_frame
	shop.open(
		[TraitsType.card_by_id("melee_damage"), TraitsType.card_by_id("move_speed"), TraitsType.card_by_id("heal")],
		10, [4, 3, 3], "测试", 40, {}, Callable(), 0, [], 0, "simple"
	)
	await process_frame
	_check(shop._synergy_strip.get_child_count() == 4, "精简商店页眉保留 4 枚流派紧凑徽章")
	var res0 := shop._card_nodes[0].find_child("Resonance", true, false) as Label
	_check(res0 != null and not res0.visible, "精简卡面不再重复堆叠流派共鸣长文案")
	_check(not shop._skip_button.visible, "未暂存选卡时隐藏冗余的跳过按钮")
	shop._on_buy(shop._card_nodes[0])
	_check(shop._skip_button.visible, "暂存选卡后显示「放弃已选」按钮")
	shop.queue_free()
	await process_frame

	# 2) Tab 构筑一览双列网格，12 张核心词条完整渲染。
	var build := BuildType.new()
	_host.size = Vector2(1920.0, 1080.0)
	_host.add_child(build)
	await process_frame
	var twelve := [
		"melee_damage", "melee_damage", "melee_reach", "melee_knockback",
		"heavy_damage", "melee_speed", "move_speed", "dash_cooldown",
		"max_hp", "fireball_power", "charge_power", "armor_plating", "pet_bond",
	]
	build.set_build(twelve, 160, 192, "simple")
	await process_frame
	_check(build._list is GridContainer and (build._list as GridContainer).columns == 2,
		"构筑一览改用双列紧凑网格")
	_check(build._list.get_child_count() == 12, "12 种核心卡在双列网格中合并去重展示为 12 格")
	build.queue_free()
	await process_frame

	# 3) 战斗 HUD 左侧词条列：同卡合并并标星数（2★ / 3★）。
	var hud := HudType.new()
	_host.add_child(hud)
	await process_frame
	hud.set_traits(["melee_damage", "melee_damage", "melee_damage", "move_speed", "move_speed"])
	await process_frame
	_check(hud._trait_column.get_child_count() == 2,
		"战斗 HUD 左列将 3 张斩击 + 2 张移速合并为 2 格")
	var first_cell := hud._trait_column.get_child(0)
	var badge := first_cell.find_child("StackBadge", true, false) as Label
	_check(badge != null and badge.text == "3★", "叠星词条在 HUD 格角标清晰显示 3★")
	hud.queue_free()
	await process_frame


func _test_home_cat_petting_and_living_room_companions() -> void:
	_check(FileAccess.file_exists("res://assets/audio/sfx/sfx_cat_meow.wav")
		and FileAccess.file_exists("res://assets/audio/sfx/sfx_cat_purr.wav"),
		"摸猫专属治愈音效 sfx_cat_meow.wav 与 sfx_cat_purr.wav 已落盘")
	_check(AudioType.SFX_CATALOG.has("cat_meow") and AudioType.SFX_CATALOG.has("cat_purr")
		and AudioType.VARIANT_POOLS.has("cat_pet"),
		"音频导演已注册 cat_meow / cat_purr 与 cat_pet 变体池")

	var home := HomeType.new()
	var played_sfx: Array[String] = []
	home.sfx = func(name: String) -> void: played_sfx.append(name)
	_host.add_child(home)
	await process_frame
	await process_frame

	# 1) 客厅极简校验：默认隐藏底部提示与浮空家具字，无小猫文字气泡节点。
	home.hero_x = home.size.x * 0.35
	home.lane_index = 1
	home._update_prompt()
	_check(not home._prompt_panel.visible, "未靠近互动点时底部提示默认隐藏")
	_check(home.find_child("PetSpeechBubble", true, false) == null, "客厅不显示小猫反应文字气泡")

	# 2) 走到猫窝前最前带，可识别 STATION_CAT 并按 E 摸猫（纯动作+爱心+音效，无文字气泡）。
	home.lane_index = 2
	home.hero_x = home.size.x * HomeType.PET_NEST_X_RATIO
	_check(home._station_at_hero() == HomeType.STATION_CAT, "最前带靠近猫窝识别为摸猫互动点")
	home._update_prompt()
	_check(home._prompt_panel.visible and home._prompt_label.text == "E · 小白猫",
		"靠近猫窝显示极简短提示「E · 小白猫」")

	home._interact()
	_check(home._pet.pet_count == 1, "按 E 互动成功抚摸小白猫")
	_check(not home._modal_open, "摸猫为轻治愈互动，不打开模态阻断走动")
	_check(home._pet._hearts_canvas.active_count() >= 5, "摸猫冒出柔和爱心粒子")
	_check(played_sfx.has("cat_pet"), "摸猫触发 cat_pet 音效")

	# 3) 鼠标/脚本点击家具或伙伴：米卡自动平滑走过去并在抵达时触发互动。
	home.set_process(false)
	home.use_input_override = true
	home.hero_x = home.size.x * 0.70
	home.lane_index = 1
	home._place_hero()
	home.walk_to_station(HomeType.STATION_CAT, true)
	_check(home.is_auto_walking(), "点击远处小白猫后米卡进入自动寻路")
	for _i in range(240):
		if home._pet.pet_count >= 2:
			break
		home._process(1.0 / 60.0)
	_check(home._pet.pet_count == 2 and not home.is_auto_walking(),
		"米卡自动走到猫窝前并自动触发摸猫")

	# 点击空白地面：顺滑走去落位，不误开任何模态。
	home.walk_to_point(home.size.x * 0.62, 0)
	_check(home.is_auto_walking(), "点击空白地面米卡开始自动走去")
	for _i in range(240):
		if not home.is_auto_walking():
			break
		home._process(1.0 / 60.0)
	_check(not home.is_auto_walking() and absf(home.hero_x - home.size.x * 0.62) <= 8.0 and not home._modal_open,
		"自动走到空白地面停下且不误触发弹窗")

	# 手动移动输入立即打断自动寻路。
	home.walk_to_station(HomeType.STATION_DESK, true)
	_check(home.is_auto_walking(), "开始自动走向书桌")
	home.input_override = Vector2.LEFT
	home._process(1.0 / 60.0)
	home.input_override = Vector2.ZERO
	_check(not home.is_auto_walking(), "手动方向输入立即打断自动寻路")

	# 手柄 LB / RB 切点自动走过去。
	home._cycle_station_auto_walk(1)
	_check(home.is_auto_walking(), "手柄 LB/RB 切点自动走向下一处互动点")
	home._movement.cancel_auto_walk()

	# 4) 默认新档客厅仅小白猫可见；设置已召唤伙伴后哈士奇与鲨鲨入住并可互动（同样零文字气泡）。
	_check(not home.is_companion_present("dog") and not home.is_companion_present("shark"),
		"未召唤伙伴前哈士奇与鲨鲨默认隐藏")
	home.set_unlocked_companions(["dog", "shark", "cat"])
	_check(home.is_companion_present("dog") and home.is_companion_present("shark"),
		"召唤解锁后哈士奇与鲨鲨入住客厅")
	_check(home.pet_companion("dog") and int(home._pet.companions["dog"]["pet_count"]) == 1,
		"可与入住客厅的哈士奇互动")
	_check(home.pet_companion("shark") and int(home._pet.companions["shark"]["pet_count"]) == 1,
		"可与入住客厅的鲨鲨互动")

	home.queue_free()
	await process_frame


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)
