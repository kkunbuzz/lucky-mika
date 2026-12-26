extends SceneTree
## R2 经济方案 A、词条共鸣修复、8/8 槽位上限、战败回滚与平衡专项测试。
#
# 跑法：
#   godot --headless --script res://tests/r2_economy_option_a_test.gd

const TraitsType = preload("res://scripts/battle_traits.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")
const MainType = preload("res://scripts/main_v2.gd")
const GameType = preload("res://scripts/game_model.gd")
const StampPanelType = preload("res://scripts/ui/lucky_stamp_panel.gd")
const BuildOverviewType = preload("res://scripts/ui/build_overview.gd")
const BattleRankType = preload("res://scripts/battle_rank.gd")

const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0
var _host: Node


func _init() -> void:
	_host = Node.new()
	_host.name = "R2TestRoot"
	get_root().add_child(_host)
	call_deferred("_run")


func _run() -> void:
	_test_fallback_core_skips_3_star()
	await _test_shop_core_limit_reroll_stars_and_8_slot_replace()
	await _test_defeat_rollback_and_cross_level_stamps()
	_test_trait_fixes_and_cooldowns()
	_test_lucky_six_hits_primary_and_aerial_boss()
	_test_hard_phase2_atk_and_boss_rush_guards()
	await _test_stamp_guard_wave3_and_s_rank_and_overview()
	_host.queue_free()
	await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_fallback_core_skips_3_star() -> void:
	# 普通模式 12 槽 / 5★：12 槽全满 5★ 后不再发第 6 张已满星核心
	var maxed_simple: Array = []
	var simple_ids := [
		"melee_damage", "melee_reach", "melee_knockback", "heavy_damage",
		"melee_speed", "move_speed", "dash_cooldown", "max_hp",
		"fireball_power", "charge_power", "armor_plating", "pet_bond",
	]
	for cid in simple_ids:
		for _s in range(5):
			maxed_simple.append(cid)
	var saw_replacement_candidate := false
	for _round in range(25):
		var batch := TraitsType.pick_shop_cards(maxed_simple, 3, 0.8, "simple")
		_check(batch.size() == 3, "普通 12 槽全满 5★ 后仍抽满 3 张卡")
		for card in batch:
			var cid := String(card.get("id", ""))
			_check(not simple_ids.has(cid),
				"普通 12 槽全满 5★ 后不再发第 6 张已满星核心（%s）" % cid)
			_check(TraitsType.is_consumable(cid) or TraitsType.is_core_card(cid),
				"普通 12 槽全满 5★ 后仅发未拥有核心替换候选或补给卡（%s）" % cid)
			if TraitsType.is_core_card(cid) and not simple_ids.has(cid):
				saw_replacement_candidate = true
	_check(saw_replacement_candidate, "普通 12 槽全满 5★ 时仍可提供未拥有核心替换候选")

	# 困难模式 10 槽 / 4★：10 槽全满 4★ 后不再发第 5 张已满星核心
	var maxed_hard: Array = []
	var hard_ids := simple_ids.slice(0, 10)
	for cid in hard_ids:
		for _s in range(4):
			maxed_hard.append(cid)
	for _r_hard in range(15):
		var hard_batch := TraitsType.pick_shop_cards(maxed_hard, 3, 0.8, "hard")
		_check(hard_batch.size() == 3, "困难 10 槽全满 4★ 后仍抽满 3 张卡")
		for hcard in hard_batch:
			var hcid := String(hcard.get("id", ""))
			_check(not hard_ids.has(hcid),
				"困难 10 槽全满 4★ 后不再发第 5 张已满星核心（%s）" % hcid)

	# 当池内全部核心词条都被拿满时，fallback_core 只能落回补给卡，不发超星级卡
	var all_maxed: Array = []
	for item in TraitsType.POOL:
		var tid := String(item.get("id", ""))
		if not TraitsType.is_core_card(tid):
			continue
		var cap := TraitsType.MAX_TRAIT_STARS_SIMPLE if TraitsType.is_repeatable(tid) else 1
		for _c in range(cap):
			all_maxed.append(tid)
	for _r2 in range(10):
		var fallback_batch := TraitsType.pick_shop_cards(all_maxed, 3, 0.8, "simple")
		_check(fallback_batch.size() == 3, "全核心满星后商店仍填满 3 张补给卡")
		for fcard in fallback_batch:
			var fcid := String(fcard.get("id", ""))
			_check(TraitsType.is_consumable(fcid),
				"全核心满星后 fallback_core 严格只发补给卡（%s）" % fcid)


func _test_shop_core_limit_reroll_stars_and_8_slot_replace() -> void:
	var shop := ShopType.new()
	_host.add_child(shop)
	shop.size = Vector2(1280.0, 720.0)
	await process_frame

	var batch_seq := {"idx": 0}
	var provider := func() -> Array:
		batch_seq["idx"] = int(batch_seq["idx"]) + 1
		if int(batch_seq["idx"]) == 1:
			return [
				TraitsType.card_by_id("melee_damage"),
				TraitsType.card_by_id("move_speed"),
				TraitsType.card_by_id("heal"),
			]
		return [
			TraitsType.card_by_id("melee_damage"),
			TraitsType.card_by_id("dash_cooldown"),
			TraitsType.card_by_id("summon_dog"),
		]

	# 显式传入限购参数（campaign_core_limit = 1）仍兼容生效，默认（0）为自由畅买。
	shop.open([], 20, [6, 6, 6], "测试", 50, {}, provider, 0, ["melee_damage"], 1, "simple")
	_check(shop._slot_badge_label.text.contains("1 / 12"), "普通模式商店头部显示核心槽位 1 / 12")
	var name0 := shop._card_nodes[0].find_child("Name", true, false) as Label
	_check(name0 != null and name0.text.contains("★→★★"), "已有 1★ 核心显示 ★→★★ 升星预告")

	shop._on_buy(shop._card_nodes[0]) # buy melee_damage (core #1)
	_check(shop._bought.has("melee_damage"), "限购模式下允许买第 1 张核心")
	shop._on_buy(shop._card_nodes[1]) # try move_speed (core #2)
	_check(not shop._bought.has("move_speed"), "显式限购 1 张核心时第 2 张核心被拦截")
	shop._on_buy(shop._card_nodes[2]) # buy heal (consumable)
	_check(shop._bought.has("heal"), "买了核心后仍可继续购买补给卡")

	# 刷新后已购核心进入 _owned_traits，第 2 批显示 ★★→★★★。
	shop._on_reroll()
	var name0_after := shop._card_nodes[0].find_child("Name", true, false) as Label
	_check(name0_after != null and name0_after.text.contains("★★→★★★"),
		"刷新后卡片准确同步已买核心星级（★★→★★★）")
	shop._on_buy(shop._card_nodes[1]) # still blocked across reroll in same visit
	_check(not shop._bought.has("dash_cooldown"), "显式限购刷新后依然生效")
	shop._on_skip()

	# 正式默认自由购卡模式（campaign_core_limit = 0）+ 困难模式 10 槽 4★ + 余点转护盾：
	batch_seq["idx"] = 0
	shop.open([], 12, [4, 4, 4], "测试", 50, {}, provider, 0, ["melee_damage"], 0, "hard")
	_check(shop._slot_badge_label.text.contains("1 / 10"), "困难模式商店头部显示核心槽位 1 / 10")
	shop._on_buy(shop._card_nodes[0]) # price 3 -> 9 left
	shop._on_buy(shop._card_nodes[1]) # price 3 -> 6 left
	_check(shop._bought.has("melee_damage") and shop._bought.has("move_speed"),
		"默认自由购卡模式允许同轮敞开购入多张核心")
	_check(shop.leftover_shield_bonus() == 12, "余点 6 自动换算下波 +12 护盾")
	shop._on_continue()
	_check(shop.last_leftover_shield == 12, "确认离店时记录余点护盾（12）供主流程生效")
	shop.queue_free()
	await process_frame

	# 满槽替换（普通 12/12）+ Cancel 不扣点 + Confirm 重建英雄属性并保留血量比例 + 余点护盾生效。
	var main := MainType.new()
	main.save_enabled = false
	_host.add_child(main)
	await process_frame
	main.intro.visible = false
	main._start_level(2)
	await process_frame

	var twelve := [
		"melee_damage", "melee_damage", "melee_reach", "melee_knockback",
		"heavy_damage", "melee_speed", "move_speed", "dash_cooldown",
		"max_hp", "fireball_power", "charge_power", "armor_plating", "pet_bond",
	]
	main.game.owned_traits.clear()
	for t in twelve:
		main.game.remember_trait(t)
	main.realtime_battle.restore_persistent_traits(main.game.owned_traits)
	var hero = main.realtime_battle.main_hero()
	hero.damage_taken = 40
	hero.hp = int(round(float(hero.max_hp) * 0.5))
	var atk_before_replace: int = int(hero.atk_melee)
	var max_hp_before_replace: int = int(hero.max_hp)

	main.battle_shop.open(
		[TraitsType.card_by_id("lucky_six"), TraitsType.card_by_id("heal"), TraitsType.card_by_id("summon_cat")],
		20, [6, 6, 6], "测试", 50, {}, Callable(), 0, main.realtime_battle.owned_traits, 0, "simple"
	)
	if not main.battle_shop.trait_replaced.is_connected(Callable(main._battle_flow, "on_trait_replaced")):
		main.battle_shop.trait_replaced.connect(Callable(main._battle_flow, "on_trait_replaced"))
	main.battle_shop._on_buy(main.battle_shop._card_nodes[0])
	_check(main.battle_shop._replace_overlay.visible, "普通 12/12 满槽购入第 13 张新核心时弹出槽位替换面板")
	_check(main.battle_shop.points == 20, "弹出替换面板时尚未扣点")
	main.battle_shop.cancel_replace_overlay()
	_check(not main.battle_shop._replace_overlay.visible and main.battle_shop.points == 20,
		"取消替换关闭弹窗且不扣点")

	# 重新点击购买并替换 max_hp（12 槽之一）。
	main.battle_shop._on_buy(main.battle_shop._card_nodes[0])
	_check(main.battle_shop.select_replacement_slot("max_hp"), "选择替换旧核心 max_hp")
	main.battle_shop._on_continue()
	_check(not main.realtime_battle.owned_traits.has("max_hp") and main.realtime_battle.owned_traits.has("lucky_six"),
		"替换后旧核心全部移出，新核心写入战场构筑")
	_check(not main.game.owned_traits.has("max_hp") and main.game.owned_traits.has("lucky_six"),
		"替换后同步更新 game.owned_traits")
	_check(int(hero.max_hp) == max_hp_before_replace - 12, "rebuild_traits 剥离旧 max_hp 加成 (-12)")
	_check(int(hero.atk_melee) == atk_before_replace, "rebuild_traits 保留其余 2★ melee_damage 加成")
	_check(int(hero.hp) == int(round(float(hero.max_hp) * 0.5)), "rebuild_traits 按比例保留当前血量")
	_check(int(hero.damage_taken) == 40, "rebuild_traits 不清零累计受伤")
	_check(bool(hero.has_lucky_six), "rebuild_traits 激活新核心 lucky_six")
	_check(hero.shield_total() >= 20, "关店余点自动为米卡注入下波开场护盾")

	main.queue_free()
	await process_frame


func _test_defeat_rollback_and_cross_level_stamps() -> void:
	var main := MainType.new()
	main.save_enabled = false
	_host.add_child(main)
	await process_frame
	main.intro.visible = false
	main.game.start_new_run()
	main.game.remember_trait("melee_damage")
	main.game.stamps = 2
	main._start_level(2)
	await process_frame

	_check(main.realtime_battle.stamp_count() == 2, "进入第 2 关继承进关前印章（2 枚）")
	_check(main.game.level_checkpoint.get("owned_traits", []) == ["melee_damage"],
		"进关时检查点冻结为进关前构筑")

	# 在第 2 关波间商店买入 move_speed，并新赚 1 枚印章。
	main._on_card_bought("move_speed", 3)
	main.realtime_battle._luck.award_perfect_dodge()
	_check(main.game.owned_traits == ["melee_damage", "move_speed"], "关内买卡先写入本局 owned_traits")
	_check(main.game.level_checkpoint.get("owned_traits", []) == ["melee_damage"],
		"关内买卡不污染 level_checkpoint（防死后刷卡）")

	# 第 2 关战败：立即回滚到进关前快照！
	main._on_battle_finished(false)
	_check(main.game.owned_traits == ["melee_damage"], "战败立即回滚关内购入的 move_speed")
	_check(int(main.game.stamps) == 2, "战败回滚关内新赚的印章到进关前数量")
	main._on_retry_level()
	await process_frame
	_check(main.realtime_battle.owned_traits == ["melee_damage"], "点击重试本关仅恢复进关前构筑")
	_check(main.realtime_battle.stamp_count() == 2, "重试本关恢复进关前印章数量")

	# P2-2: 关内强退(Alt+F4)重开或切关时，未过关前的关内购卡也会回滚到进关前快照
	main.game.remember_trait("move_speed")
	_check(main.game.level_checkpoint_pending, "进行中的关卡保持待结算检查点标记")
	var mid_save: Dictionary = main.game.to_save()
	var reloaded_game = GameType.new()
	_check(reloaded_game.load_from_save(mid_save), "强退存档可正常读取")
	_check(reloaded_game.owned_traits == ["melee_damage"], "强退读档自动回滚关内未结算购卡")
	_check(reloaded_game.stamps == 2, "强退读档保持进关前印章数")
	_check(not reloaded_game.level_checkpoint_pending, "强退回滚后清除待结算标记")

	main._start_level(3)
	await process_frame
	_check(main.game.owned_traits == ["melee_damage"], "关内未结算直接切关先回滚再捕获新关检查点")
	_check(main.game.level_checkpoint.get("owned_traits", []) == ["melee_damage"],
		"新关检查点不含上关未通关强退购买的词条")

	main.queue_free()
	await process_frame


func _test_trait_fixes_and_cooldowns() -> void:
	var battle := BattleType.new()
	_host.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	var hero = battle.main_hero()

	# 1. dash_cooldown >= 0.32s 下限
	for _i in range(6):
		battle.apply_trait("dash_cooldown")
	_check(float(hero._dash_cooldown_base) >= 0.32,
		"翻滚冷却叠满仍受 0.32s 下限保护（当前 %.2fs）" % float(hero._dash_cooldown_base))

	# 2. crit_damage 加法叠加 (+0.30)
	var base_crit_mult: float = float(hero.melee_crit_multiplier)
	battle.apply_trait("crit_damage")
	_check(is_equal_approx(float(hero.melee_crit_multiplier), base_crit_mult + 0.30),
		"暴击伤害改为加法 +0.30（%.2f → %.2f）" % [base_crit_mult, float(hero.melee_crit_multiplier)])
	battle.apply_trait("crit_damage")
	_check(is_equal_approx(float(hero.melee_crit_multiplier), base_crit_mult + 0.60),
		"二次叠加暴击伤害仍为加法 +0.60（%.2f）" % float(hero.melee_crit_multiplier))

	# 3. brawler 2件 +15% 近战伤害 + 重击/冲刺斩/B2/B3 破防
	battle.restart()
	hero = battle.main_hero()
	var dummy = battle._spawn_enemy({"key": "enemy_guard", "lane": hero.position.y})
	dummy.position = hero.position + Vector2(90.0, 0.0)
	dummy.max_hp = 2000
	dummy.hp = 2000
	hero._facing_right = true
	battle.apply_trait("melee_damage")
	battle.apply_trait("melee_reach")
	_check(hero.synergy_level("brawler") == 2, "2 张撞击卡激活撞击 2 件共鸣")
	hero._attack_move = hero.combo_a_moves[0] # scale = 1.0, atk = 15, +15% = round(17.25) = 17
	var hp0: int = int(dummy.hp)
	hero._deal_melee_hit(dummy)
	# enemy_guard 正面 40% 减伤: round(17 * 0.6) = 10; 无共鸣时 atk=15 -> round(15*0.6)=9
	var no_syn_battle := BattleType.new()
	_host.add_child(no_syn_battle)
	no_syn_battle.size = Vector2(1600.0, 720.0)
	no_syn_battle.set_process(false)
	no_syn_battle.restart()
	var nh = no_syn_battle.main_hero()
	nh.atk_melee = hero.atk_melee
	var nd = no_syn_battle._spawn_enemy({"key": "enemy_guard", "lane": nh.position.y})
	nd.position = nh.position + Vector2(90.0, 0.0)
	nd.max_hp = 2000
	nd.hp = 2000
	nh._attack_move = nh.combo_a_moves[0]
	var nh_hp0: int = int(nd.hp)
	nh._deal_melee_hit(nd)
	_check((hp0 - int(dummy.hp)) > (nh_hp0 - int(nd.hp)),
		"撞击 2 件共鸣实际提升近战伤害（%d vs %d）" % [hp0 - int(dummy.hp), nh_hp0 - int(nd.hp)])
	# dash_slash 触发 guard_break
	dummy.guard_broken_timer = 0.0
	hero._attack_move = hero._dash_move
	hero._deal_melee_hit(dummy)
	_check(float(dummy.guard_broken_timer) > 0.0, "冲刺斩命中守卫触发破防易伤")
	no_syn_battle.queue_free()

	# 4. stance_flush 2.5s 内置冷却
	battle.restart()
	hero = battle.main_hero()
	battle.apply_trait("stance_flush")
	var target = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	target.position = hero.position + Vector2(90.0, 0.0)
	target.max_hp = 2000
	target.hp = 2000
	var flush_events: Array[bool] = []
	hero.stance_surge_landed.connect(func(_t, _d, flush: bool) -> void:
		flush_events.append(flush))
	_check(hero.stance_switch_input(), "第 1 次主动切姿")
	hero._attack_move = hero.combo_b_moves[0]
	hero._deal_melee_hit(target)
	hero._stance_cooldown = 0.0
	_check(hero.stance_switch_input(), "0.1s 内立刻第 2 次切姿")
	hero._deal_melee_hit(target)
	_check(flush_events == [true, false], "顺子切姿受 2.5s 内置冷却限制，连切不无限必暴（%s）" % str(flush_events))
	hero.tick(2.6)
	hero._stance_cooldown = 0.0
	hero.stance_switch_input()
	hero._deal_melee_hit(target)
	_check(flush_events.size() == 3 and flush_events[2], "2.5s 冷却结束后顺子切姿恢复必暴")

	battle.queue_free()


func _test_lucky_six_hits_primary_and_aerial_boss() -> void:
	var battle := BattleType.new()
	_host.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	var hero = battle.main_hero()
	var boss = battle._spawn_enemy({"key": "boss99", "lane": hero.position.y})
	boss.position = hero.position + Vector2(95.0, 0.0)
	hero.current_target = boss

	# lucky_six 全点数 1..6 都能对主目标打出追加伤害
	var hp_1_before: int = int(boss.hp)
	battle._hero_events.on_hero_lucky_six_triggered(boss, 2, 20)
	_check(int(boss.hp) <= hp_1_before - 20, "幸运六点投出 1~3 点也对主目标造成追加伤害")

	var hp_4_before: int = int(boss.hp)
	battle._hero_events.on_hero_lucky_six_triggered(boss, 5, 20)
	_check(int(boss.hp) <= hp_4_before - 20, "幸运六点投出 4~5 点对主目标造成追加伤害")

	var hp_before: int = int(boss.hp)
	battle._hero_events.on_hero_lucky_six_triggered(boss, 6, 20)
	_check(int(boss.hp) <= hp_before - 20, "幸运六点投出 6 点对主目标自身造成大爆发追加伤害")

	# 未持 aerial_followup 时，A3 打完不可挑空的 99 号不会跳进 A5
	hero._start_attack_segment(3, false, hero.COMBO_VARIANT_A)
	for _f in range(60):
		hero.tick(FRAME)
		if hero.attack_state == "":
			break
	hero.attack_input()
	_check(String(hero._attack_move.id) == "mika_attack_1",
		"未持「浮空追击」时 A3 打完不可挑空 99 号后接回 A1")

	# 持有 aerial_followup 时，A3 后可对 99 号直接起跳追击 mika_aerial (+30% 空中伤害)
	battle.apply_trait("aerial_followup")
	hero._clear_combo_state()
	hero.attack_state = ""
	hero._start_attack_segment(3, false, hero.COMBO_VARIANT_A)
	for _f in range(60):
		hero.tick(FRAME)
		if hero.attack_state == "":
			break
	hero.attack_input()
	_check(hero._attack_move != null and String(hero._attack_move.id) == "mika_aerial",
		"持有「浮空追击」时 A3 打完 99 号可直接按 J 起跳追打空中三连")
	battle.queue_free()


func _test_hard_phase2_atk_and_boss_rush_guards() -> void:
	var battle := BattleType.new()
	_host.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.difficulty = "hard"
	battle.restart()

	# 困难模式 boss_v3_poplar 二阶段 ATK 不掉回 10，保持 roundi(10 * 1.35) = 14
	var poplar = battle._spawn_enemy({"key": "boss_v3_poplar", "lane": 0.0})
	_check(int(poplar.atk) == 11, "困难模式胡杨看守机一阶段 ATK=11（roundi(8×1.35)）")
	poplar.take_damage(int(ceil(float(poplar.max_hp) * 0.55)), null)
	_check(poplar.phase_index == 1 and int(poplar.atk) == 14,
		"困难模式胡杨看守机二阶段 ATK=14（不再从 11 掉回 10，实际 %d）" % int(poplar.atk))

	# 困难模式 boss99：一形态 ATK=15，二形态 ATK=23
	var b99 = battle._spawn_enemy({"key": "boss99", "lane": 0.0})
	_check(int(b99.atk) == 15, "困难模式 99 号一形态 ATK=15（roundi(11×1.35)）")
	while not b99._reviving:
		b99.take_damage(9999, null)
	b99.tick(LuckyBattleEnemy.REVIVE_DOWN_TIME + 0.05)
	_check(b99.phase_index == 1 and int(b99.atk) == 23,
		"困难模式 99 号二形态 ATK=23（roundi(17×1.35)）")

	# Boss Rush 保留地面机关与压铸监工机 92 号召唤小兵
	battle.start_boss_rush()
	_check(not battle.stage_props().is_empty(),
		"梦境连战（level=10）豁免机关屏蔽，第 1 战水晶洞穴生成地面晶簇")
	var foreman = battle._spawn_enemy({"key": "boss_v3_foreman", "lane": 0.0})
	battle._abilities.on_ability_used(foreman, "summon")
	_check(not battle._pending_summons.is_empty(),
		"梦境连战（level=10）豁免召唤屏蔽，监工机 92 号正常召唤小兵")
	battle.queue_free()


func _test_stamp_guard_wave3_and_s_rank_and_overview() -> void:
	# 1. 印章面板保持 _keep_button 默认焦点 + 0.28s 开窗误触保护
	var panel := StampPanelType.new()
	_host.add_child(panel)
	panel.size = Vector2(1280.0, 720.0)
	panel.open([2, 3, 4], 2, func(v: Array) -> int: return int(v[0]) + int(v[1]) + int(v[2]))
	await process_frame
	await process_frame
	_check(panel._keep_button.has_focus(), "印章面板保持默认聚焦在保留按钮")
	panel._on_keep_button_pressed()
	_check(panel.visible, "开窗 0.28s 内按下确认保留被防误触保护拦下")
	panel._process(0.30)
	panel._on_keep_button_pressed()
	_check(not panel.visible, "0.28s 保护窗过后按钮正常保留并关闭")
	panel.queue_free()

	# 2. Wave 3 清空不授予幽灵印章
	var battle := BattleType.new()
	_host.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	battle._start_wave(2) # wave 3 (last)
	battle._waves.current = []
	for e in battle.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	battle.enemies.clear()
	battle.block_wave_clear = false
	battle._wave_damage = 0
	var stamps_before: int = battle.stamp_count()
	battle._process(FRAME)
	_check(battle.stamp_count() == stamps_before, "第 3 波（最后一波）清波不发无后续商店的幽灵印章")
	battle.queue_free()

	# 3. 零伤速通保底 S 评级，且不影响现有 A/S 用例
	var fast_hitless := BattleRankType.evaluate({
		"won": true, "duration": 36.0, "damage_taken": 0, "max_combo": 4, "difficulty": "simple",
	})
	_check(String(fast_hitless["rank"]) == "S" and int(fast_hitless["score"]) >= 88,
		"低连击零伤速通（36s, 0伤, 4连）触发风格保底评为 S（score=%d）" % int(fast_hitless["score"]))

	# 4. BuildOverview 按难度展示 核心 X / 12（普通）与 X / 10（困难）、★ 星级与完整 bonus_2/bonus_3 文本
	var overview := BuildOverviewType.new()
	_host.add_child(overview)
	overview.size = Vector2(1920.0, 1080.0)
	await process_frame
	overview.set_build(["melee_damage", "melee_reach", "lucky_six"], 140, 180, "simple")
	var syn_strip := overview.find_child("SynergyStrip", true, false)
	_check(syn_strip != null and syn_strip.get_child_count() == 4, "构筑一览展示 4 大流派共鸣卡片")
	var strip_text := _collect_label_text(syn_strip)
	_check(strip_text.contains("2件：攻击力 +15%"), "构筑一览流派卡完整渲染 bonus_2 效果说明")
	var summary_text := _collect_label_text(overview._summary)
	_check(summary_text.contains("3 / 12"), "普通模式构筑一览汇总展示 3 / 12 核心槽位计数")
	var list_text := _collect_label_text(overview._list)
	_check(list_text.contains("★"), "构筑一览词条列表展示星级图标 ★")
	overview.set_build(["melee_damage", "melee_reach", "lucky_six"], 140, 180, "hard")
	var hard_summary_text := _collect_label_text(overview._summary)
	_check(hard_summary_text.contains("3 / 10"), "困难模式构筑一览汇总展示 3 / 10 核心槽位计数")
	overview.queue_free()


func _collect_label_text(root_node: Node) -> String:
	if root_node == null:
		return ""
	var out := ""
	if root_node is Label:
		out += (root_node as Label).text + "\n"
	for child in root_node.get_children():
		out += _collect_label_text(child)
	return out


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
