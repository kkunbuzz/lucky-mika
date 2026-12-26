extends SceneTree
## T4 幸运系统的无头测试（任务书 T4 验收项：新增 tests/luck_test.gd 覆盖幸运公式）。
#
# 跑法：
#   godot --headless --script res://tests/luck_test.gd
#
# 覆盖：幸运两项公式与封顶、幸运 → 骰子数分档、优势骰"降序取前 3"、
#       evaluate() 规则未被改动、连击的加/衰减/减半/换波重置、商店那行明细文字。

const BattleType = preload("res://scripts/realtime_battle.gd")
const DiceType = preload("res://scripts/dice_v2.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const ProjectileType = preload("res://scripts/battle_projectile.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const MainType = preload("res://scripts/main_v2.gd")

const FRAME := 1.0 / 60.0
const MAX_FRAMES := 120

var failures := 0
var checks := 0
var battle = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	_test_luck_formula()
	_test_dice_tiers()
	_test_advantage_dice()
	_test_combo_behaviour()
	_test_shop_luck_line()
	_test_shop_reversible_choices()
	_test_shop_refresh_continues()
	_test_shop_late_pool_fill()
	_test_hud_combo()
	_test_end_to_end_wave_cleared()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ── 幸运公式（决策 D6，公式一个字没改）────────────────────────────

func _test_luck_formula() -> void:
	# 满分局面：27+ 连击、30 秒内打完。
	battle.combo_max = 27
	battle._wave_damage = 0
	battle._wave_time = 20.0
	var best: Dictionary = battle.luck_breakdown()
	_check(int(best["combo_score"]) == 80, "27 连击 → 连击分封顶 80")
	_check(int(best["speed_score"]) == 20, "20 秒打完 → 速度分封顶 20")
	_check(battle._calc_luck() == 100, "满分就是 100")

	# 连击分 = 连击数 × 3，27 连击封顶。
	battle.combo_max = 10
	_check(int(battle.luck_breakdown()["combo_score"]) == 30, "10 连击 → 30 分（×3）")
	battle.combo_max = 40
	_check(int(battle.luck_breakdown()["combo_score"]) == 80, "40 连击还是 80（封顶，不会溢出）")
	battle.combo_max = 0
	_check(int(battle.luck_breakdown()["combo_score"]) == 0, "0 连击 → 0 分")

	# 受伤只影响连击和统计，不再另扣无伤分。
	battle._wave_damage = 0
	var clean: Dictionary = battle.luck_breakdown()
	_check(not clean.has("nohit") and not clean.has("nohit_score"), "拆解不再包含无伤字段")
	battle._wave_damage = 1
	_check(int(battle.luck_breakdown()["damage"]) == 1, "受伤仍保留在本波统计")

	# 速度分：30 秒是及格线，clamp 到 0~20，不会变成负分。
	battle._wave_time = 25.0
	_check(int(battle.luck_breakdown()["speed_score"]) == 10, "25 秒 → +10")
	battle._wave_time = 30.0
	_check(int(battle.luck_breakdown()["speed_score"]) == 0, "30 秒整 → 0")
	battle._wave_time = 99.0
	_check(int(battle.luck_breakdown()["speed_score"]) == 0, "打得再慢也不扣分（clamp 到 0）")
	battle._wave_time = 0.0
	_check(int(battle.luck_breakdown()["speed_score"]) == 20, "秒过 → 封顶 20")

	# 最差局面：幸运 0，不会是负数。
	battle.combo_max = 0
	battle._wave_damage = 5
	battle._wave_time = 99.0
	_check(battle._calc_luck() == 0, "打得差 → 幸运 0（不为负）")

	# 拆解必须和总分对得上 —— 商店那行字就是拿这个拼的。
	battle.combo_max = 34
	battle._wave_damage = 0
	battle._wave_time = 24.0
	var detail: Dictionary = battle.luck_breakdown()
	var sum := int(detail["combo_score"]) + int(detail["speed_score"])
	_check(int(detail["luck"]) == sum, "幸运 = 连击 + 高速（%d）" % sum)
	_check(battle._calc_luck() == int(detail["luck"]), "_calc_luck() 和 breakdown 说的是同一个数")
	_check(int(detail["combo"]) == 34, "拆解里带的是 combo_max，不是当前连击")

	# 20 连击 + 22 秒 = 60 + 16 = 76，足以稳定拿到 5 骰。
	battle.combo_max = 20
	battle._wave_damage = 1
	battle._wave_time = 22.0
	_check(battle._calc_luck() == 76, "20 连击 + 22 秒 → 76 分")
	_check(BattleType.dice_count_for_luck(battle._calc_luck()) == 5, "受伤后仍能靠连击和速度拿 5 骰")


# ── 幸运 → 骰子数（决策 D6 的分档）───────────────────────────────

func _test_dice_tiers() -> void:
	_check(BattleType.dice_count_for_luck(0) == 3, "幸运 0 → 掷 3 颗")
	_check(BattleType.dice_count_for_luck(33) == 3, "幸运 33 → 掷 3 颗")
	_check(BattleType.dice_count_for_luck(34) == 4, "幸运 34 → 掷 4 颗")
	_check(BattleType.dice_count_for_luck(50) == 4, "幸运 50 → 掷 4 颗")
	_check(BattleType.dice_count_for_luck(66) == 4, "幸运 66 → 掷 4 颗")
	_check(BattleType.dice_count_for_luck(67) == 5, "幸运 67 → 掷 5 颗")
	_check(BattleType.dice_count_for_luck(80) == 5, "幸运 80 → 掷 5 颗")
	_check(BattleType.dice_count_for_luck(100) == 5, "幸运 100 → 掷 5 颗")


# ── 优势骰：降序取前 3，evaluate() 规则不动 ──────────────────────

func _test_advantage_dice() -> void:
	var dice = DiceType.new()
	var three: Array = BattleType.order_roll([4, 2, 6])
	_check(three == [4, 2, 6], "只有 3 颗时不打乱顺序（和改动前完全一致）")
	var five: Array = BattleType.order_roll([1, 5, 3, 6, 2])
	_check(five == [6, 5, 3, 2, 1], "5 颗时降序排")
	var kept: Array = five.slice(0, 3)
	_check(kept == [6, 5, 3], "取最大的 3 颗进结算")
	var result: Dictionary = dice.evaluate(kept)
	_check(int(result["total"]) == 14, "evaluate() 只看留下的 3 颗（6+5+3=14）")
	_check(int(result["points"]) >= 14, "点数不小于三颗之和")
	# 骰子规则本身没被改：这些数字直接来自 run_tests 里的既有断言。
	var pair: Dictionary = dice.evaluate([3, 4, 3])
	_check(bool(pair["pair"]) and int(pair["points"]) == 13, "对子规则没变（3+4+3 → 13）")
	var triple: Dictionary = dice.evaluate([4, 4, 4])
	_check(bool(triple["triple"]) and int(triple["points"]) == 18, "三同规则没变（4+4+4 → 18）")
	var snake: Dictionary = dice.evaluate([1, 1, 1])
	_check(bool(snake["wasted"]) and int(snake["points"]) == 0, "蛇眼作废规则没变")
	# 统计验证：5 取 3 必须真的比直接掷 3 颗好，不然"幸运"就是假的。
	var plain_sum := 0
	var adv_sum := 0
	var rounds := 400
	for index in range(rounds):
		plain_sum += int(dice.evaluate(dice.roll(3))["points"])
		adv_sum += int(dice.evaluate(BattleType.order_roll(dice.roll(5)).slice(0, 3))["points"])
	_check(adv_sum > plain_sum,
		"%d 次统计：优势骰平均点数更高（%d vs %d）" % [rounds, adv_sum, plain_sum])
	_check(float(adv_sum) / float(rounds) > float(plain_sum) / float(rounds) * 1.2,
		"而且不是高一丁点（%.2f vs %.2f）" % [float(adv_sum) / rounds, float(plain_sum) / rounds])


# ── 连击的加 / 衰减 / 减半 / 重置 ────────────────────────────────

func _test_combo_behaviour() -> void:
	battle.restart()
	battle._current_wave = []
	var hero = battle.main_hero()
	_check(battle.combo == 0 and battle.combo_max == 0, "开局连击 0")

	# 真打一下：近战命中要能自己走进连击。
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	enemy.position = Vector2(hero.position.x + 90.0, hero.position.y)
	enemy.set_bounds(40.0, 1560.0, 70.0, -100.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	hero.current_target = enemy
	hero.attack_input()
	var hp_before := int(enemy.hp)
	var frames := 0
	while frames < MAX_FRAMES and int(enemy.hp) == hp_before:
		battle._process(FRAME)
		frames += 1
	_check(int(enemy.hp) < hp_before, "近战命中了")
	_check(battle.combo == 1, "近战命中 → 连击 +1")
	_check(battle.combo_max == 1, "combo_max 跟着涨")
	_check(battle.combo_timer > 0.0, "命中刷新了连击窗口")

	# 火球命中也算（1B）：投掷走 projectile.hit → 战场回调。
	var before := int(battle.combo)
	battle._on_player_throw_hit(enemy, 10)
	_check(battle.combo == before + 1, "火球命中 → 连击 +1")
	var shot = ProjectileType.new()
	shot.hostile = true
	battle.field.add_child(shot)
	before = int(battle.combo)
	battle._on_projectile_impact(shot, 10)
	_check(battle.combo == before, "敌方子弹不进我的连击")
	shot.queue_free()

	# 2.5 秒不命中 → 归零。
	battle.combo = 7
	battle.combo_max = 7     # 直接赋值不会走 _add_combo，所以要自己把峰值也摆上
	battle.combo_timer = BattleConfig.COMBO_WINDOW
	var ticks := 0
	while battle.combo > 0 and ticks < 600:
		battle._tick_combo(FRAME)
		ticks += 1
	_check(battle.combo == 0, "2.5 秒不命中连击归零（用了 %.2fs）" % (ticks * FRAME))
	_check(absf(ticks * FRAME - BattleConfig.COMBO_WINDOW) < FRAME * 2.0, "窗口长度就是 2.5 秒")
	_check(battle.combo_max == 7, "归零只清 combo，combo_max 留着波末结算")

	# 被打中：减半，不清零（决策 D6）。
	battle.combo = 10
	battle.combo_max = 10
	battle._wave_damage = 0
	battle._feedback.on_hero_hurt(hero, 5)
	_check(battle.combo == 5, "被打中连击减半（10 → 5），不是清零")
	_check(battle._wave_damage == 5, "本波受伤累计记下来了（HUD/统计要用）")
	battle._feedback.on_hero_hurt(hero, 5)
	_check(battle.combo == 2, "再挨一下 5 → 2（整数减半）")
	battle.combo = 1
	battle._feedback.on_hero_hurt(hero, 5)
	_check(battle.combo == 0, "1 减半就是 0")
	_check(battle.combo_max == 10, "combo_max 记的是本波最高，挨打不掉")

	# 换波重置。
	battle.combo = 9
	battle._wave_time = 42.0
	battle._start_wave(1)
	_check(battle.combo == 0 and battle.combo_max == 0, "换波重置连击")
	_check(battle._wave_damage == 0, "换波重置受伤统计")
	_check(is_equal_approx(battle._wave_time, 0.0), "换波重置本波用时")


# ── 商店顶部那行明细（T4 §4："整个机制的命门"）──────────────────

func _test_shop_luck_line() -> void:
	var shop = ShopType.new()
	root.add_child(shop)
	var detail := {
		"combo": 20, "combo_score": 60,
		"speed_score": 12, "time": 24.0, "damage": 0, "luck": 72,
	}
	var text: String = shop._luck_text(72, detail, 5)
	_check(text.contains("本波幸运 72"), "明细里有幸运总值：%s" % text)
	_check(text.contains("连击 20"), "明细里有连击数")
	_check(text.contains("(→60)"), "明细里有连击换算成的分")
	_check(not text.contains("无伤"), "明细里没有无伤分")
	_check(text.contains("高速 (+12)"), "明细里有高速分")
	_check(text.contains("优势骰 5 取 3"), "5 颗骰子时写明是优势骰")
	_check(not shop._luck_text(50, detail, 3).contains("优势骰"), "3 颗骰子时不提优势骰")
	_check(shop._luck_text(0, {}, 3) == "", "没有拆解数据就不显示这一行")
	# 真的走一遍 open()，确认那行字进了面板。
	shop.open([], 12, [6, 5, 3, 2, 1], "对子 5：奖励 +3，过载 +1", 72, detail)
	var label: Label = shop.find_child("LuckLine", true, false)
	_check(label != null, "商店面板里有那一行")
	_check(label != null and label.text.contains("本波幸运 72"), "open() 之后那行字确实显示了")
	_check(label != null and label.visible, "有拆解时这一行是可见的")
	_check(shop.find_child("FormRow", true, false) == null, "面板没有近战 / 远程形态选择")
	_check(shop._flow_column.visible, "进入商店直接展示骰子与卡牌")
	_check(shop._dice_nodes.size() == 5, "5 颗骰子都摆上了")
	if shop._dice_nodes.size() == 5:
		var bonus: TextureRect = shop._dice_nodes[4]
		_check(bonus.modulate.a < 1.0, "第 4、5 颗优势骰是半透明的")
		_check(bonus.modulate.r > bonus.modulate.b, "优势骰偏金色")
		var normal: TextureRect = shop._dice_nodes[0]
		_check(is_equal_approx(normal.modulate.a, 1.0), "前 3 颗正常骰子不透明")
	# 老调用方式（不传 luck / breakdown）也必须能开：向后兼容。
	shop.open([], 8, [1, 2, 3], "普通骰面", 0, {})
	_check(label != null and not label.visible, "没有幸运数据时这一行隐藏，面板不会多一块空白")
	# 重抽只换三张卡，不重掷骰子：首次免费，之后每次 2 点。
	var sequence := {"count": 0}
	var provider := func() -> Array:
		sequence["count"] += 1
		var suffix := int(sequence["count"])
		return [
			{"id": "test_a_%d" % suffix, "price": 1},
			{"id": "test_b_%d" % suffix, "price": 1},
			{"id": "test_c_%d" % suffix, "price": 1},
		]
	shop.open([], 8, [1, 2, 3], "普通骰面", 0, {}, provider)
	_check(String(shop.cards[0].get("id", "")) == "test_a_1", "进入商店立即按卡池回调抽三张")
	_check(shop.reroll_cost() == 0, "每波第一次重抽免费")
	shop._on_reroll()
	_check(shop.points == 8 and shop.reroll_cost() == 2, "第一次重抽不扣点，下一次变成 2 点")
	_check(String(shop.cards[0].get("id", "")) == "test_a_2", "重抽真的换了三张卡")
	shop._on_reroll()
	_check(shop.points == 6, "第二次重抽扣 2 点")
	_check(shop._dice_nodes.size() == 3, "重抽不会重掷骰子")
	shop.queue_free()


# ── 商店可撤回：尚未确认的选择仍能反悔 ─────────────────────────────

func _test_shop_reversible_choices() -> void:
	var shop = ShopType.new()
	root.add_child(shop)
	var events := {"bought": [], "closed": 0}
	shop.card_bought.connect(func(card_id: String, price: int) -> void:
		events["bought"].append({"id": card_id, "price": price})
	)
	shop.shop_closed.connect(func() -> void:
		events["closed"] += 1
	)
	var sequence := {"batch": 0}
	var provider := func() -> Array:
		sequence["batch"] += 1
		var batch := int(sequence["batch"])
		return [
			{"id": "shop_a_%d" % batch, "price": 3},
			{"id": "shop_b_%d" % batch, "price": 2},
			{"id": "shop_c_%d" % batch, "price": 4},
		]
	shop.open([], 9, [6, 5, 4], "测试骰面", 0, {}, provider)
	_check(shop.cards.size() == 3, "进入商店立即生成三张卡")
	_check(shop._flow_column.visible, "进入商店直接可以买卡")
	var first_card: Control = shop._card_nodes[0]
	var first_buy: Button = first_card.find_child("Buy", true, false)
	shop._on_buy(first_card)
	_check(shop.points == 6, "选卡先暂扣 3 点")
	_check(shop._bought.size() == 1, "选卡进入暂存区")
	_check(String(first_buy.text) == "撤销", "暂存后按钮变成撤销")
	_check(int(events["bought"].size()) == 0, "未确认前不应用词条")

	shop._on_buy(first_card)
	_check(shop.points == 9, "再次点同一张卡原价退款")
	_check(shop._bought.is_empty(), "撤销后暂存区清空")
	_check(String(first_buy.text) == "购买", "撤销后按钮恢复购买")

	shop._on_reroll()
	_check(shop.points == 9 and shop.reroll_cost() == 2, "首次刷新免费但会记录次数")
	_check(not shop._committed_any, "刷新前没有选卡，不进入已确认状态")
	_check(String(shop.cards[0].get("id", "")) == "shop_a_2", "刷新真的换了下一批卡")

	var next_first: Control = shop._card_nodes[0]
	shop._on_buy(next_first)
	shop._on_continue()
	_check(not shop.visible and int(events["closed"]) == 1, "确认购买并继续会关闭商店")
	_check(int(events["bought"].size()) == 1, "确认后才真正应用词条")
	_check(String(events["bought"][0].get("id", "")) == "shop_a_2", "确认应用的是当前暂存卡")

	# 跳过必须明确放弃当前暂存卡，不能偷偷应用。
	shop.open([], 9, [6, 5, 4], "测试骰面", 0, {}, provider)
	shop._on_buy(shop._card_nodes[1])
	var bought_before := int(events["bought"].size())
	shop._on_skip()
	_check(not shop.visible and int(events["closed"]) == 2, "跳过也会关闭商店")
	_check(int(events["bought"].size()) == bought_before, "跳过后不应用暂存词条")
	shop.queue_free()


# ── 点数富余时连续购买：刷新先确认本批，再用余额开下一批 ─────────────

func _test_shop_refresh_continues() -> void:
	var shop = ShopType.new()
	root.add_child(shop)
	var events := {"bought": [], "closed": 0}
	shop.card_bought.connect(func(card_id: String, _price: int) -> void:
		events["bought"].append(card_id)
	)
	shop.shop_closed.connect(func() -> void:
		events["closed"] += 1
	)
	var sequence := {"batch": 0}
	var provider := func() -> Array:
		sequence["batch"] += 1
		var batch := int(sequence["batch"])
		var prices := [3, 2, 4] if batch == 1 else [1, 1, 1]
		return [
			{"id": "refresh_a_%d" % batch, "price": prices[0]},
			{"id": "refresh_b_%d" % batch, "price": prices[1]},
			{"id": "refresh_c_%d" % batch, "price": prices[2]},
		]
	shop.open([], 9, [6, 5, 4], "测试骰面", 0, {}, provider)

	# 买两张，第三张不想买；刷新应先确认这两张，再换一批。
	shop._on_buy(shop._card_nodes[0])
	shop._on_buy(shop._card_nodes[1])
	_check(shop.points == 4, "买两张后余额保留")
	_check(shop._bought.size() == 2, "两张先进入暂存")
	shop._on_reroll()
	_check(shop.points == 4, "首次刷新免费，已付的卡价不退款")
	_check(shop._bought.is_empty(), "刷新后当前批次暂存清空")
	_check(int(events["bought"].size()) == 2, "刷新会提交当前批次的两张卡")
	_check(shop._committed_any, "确认过购买后进入锁定状态")
	_check(String(shop.cards[0].get("id", "")) == "refresh_a_2", "刷新后拿到下一批卡")

	# 第二批再买一张，余额剩 1；第二次刷新扣 2 点，继续拿下一批。
	shop._on_buy(shop._card_nodes[0])
	_check(shop.points == 3, "第二批购买一张后余额为 3")
	shop._on_reroll()
	_check(shop.points == 1, "第二次刷新正确扣除 2 点刷新费")
	_check(int(events["bought"].size()) == 3, "第二次刷新又提交一张")
	_check(String(shop.cards[0].get("id", "")) == "refresh_a_3", "余额耗尽后仍拿到最后一批")
	_check(shop._reroll_button.disabled, "余额不足时刷新按钮不可用")

	shop._on_continue()
	_check(not shop.visible and int(events["closed"]) == 1, "结束购买后才关闭商店")
	_check(int(events["bought"].size()) == 3, "连续购买累计应用三张卡")
	shop.queue_free()


# ── 后期卡池买空：商店不能出现空卡槽（用户反馈：打到后面没卡了）──────

func _test_shop_late_pool_fill() -> void:
	var shop = ShopType.new()
	root.add_child(shop)
	var owned: Array = []
	for card in TraitsType.pool():
		owned.append(String(card.get("id", "")))
	# 与 main_v2 完全相同的注入方式：真实卡池 + 已购列表。
	var provider := func() -> Array:
		return TraitsType.pick_cards(owned, 3, 0.4)
	shop.open([], 13, [6, 5, 2], "测试骰面", 0, {}, provider)
	_check(shop.cards.size() == 3, "买空后仍抽满三张卡")
	var names := {}
	for frame in shop._card_nodes:
		var name_label: Label = frame.find_child("Name", true, false)
		var buy_button: Button = frame.find_child("Buy", true, false)
		_check(name_label != null and name_label.text != "（空）", "买空后卡槽有卡名：%s" % (name_label.text if name_label != null else "null"))
		if name_label != null:
			names[name_label.text] = true
		_check(buy_button != null and not buy_button.disabled, "买空后的补位卡可以用 13 点购买")
	_check(names.size() == 3, "同批三张卡不重复")
	# 刷新后依然补满（连续刷也不会刷出空槽）。
	shop._on_reroll()
	_check(shop.cards.size() == 3, "买空后刷新下一批仍是三张卡")
	var empty_slots := 0
	for index in range(3):
		var frame: Control = shop._card_nodes[index]
		var name_label: Label = frame.find_child("Name", true, false)
		if name_label == null or name_label.text == "（空）":
			empty_slots += 1
	_check(empty_slots == 0, "刷新后没有空卡槽")
	shop.queue_free()


# ── HUD 上的连击（T4 验收项："连击数在 HUD 上能看到"）─────────────

func _test_hud_combo() -> void:
	battle.restart()
	var hud = battle._hud
	_check(hud != null, "战场自己建了 HUD")
	hud.set_combo(0, 0.0)
	_check(not hud._combo_root.visible, "0 连击不显示")
	hud.set_combo(1, 1.0)
	_check(not hud._combo_root.visible, "1 连击也不显示（单个命中不叫连击，显示出来是噪音）")
	hud.set_combo(2, 1.0)
	_check(hud._combo_root.visible, "2 连击开始显示")
	_check(String(hud._combo_label.text) == "2 连击", "写的是\"2 连击\"")
	hud.set_combo(7, 0.5)
	_check(String(hud._combo_label.text) == "7 连击", "数字跟着涨")
	_check(is_equal_approx(float(hud._combo_bar.value), 50.0), "窗口条显示 2.5 秒窗口的剩余比例")
	hud.set_combo(7, 0.0)
	_check(is_equal_approx(float(hud._combo_bar.value), 0.0), "窗口快掉完时条也空了")
	# 战场每帧要把连击推给 HUD，不然它永远是 0。
	battle.combo = 5
	battle.combo_timer = BattleConfig.COMBO_WINDOW
	battle._update_hud()
	_check(String(hud._combo_label.text) == "5 连击", "_update_hud() 会把连击推给 HUD")


# ── 端到端：走真的 main_v2._on_battle_wave_cleared() ──────────────
# 前面几段都是各测各的，这一段确认"幸运 → 骰子数 → 商店那行字"整条链是通的。

func _test_end_to_end_wave_cleared() -> void:
	var main = MainType.new()
	root.add_child(main)
	_check(main.realtime_battle != null, "main_v2 起来了，战场在")
	_check(main.battle_shop != null, "商店面板在")
	var rtb = main.realtime_battle
	rtb.vfx.play_cue("dash.afterimage", Vector2(320.0, 240.0))
	_check(rtb.vfx.active_count() > 0, "波末可存在尚未结束的世界特效")
	_check(main.battle_shop.z_index > 30, "商店模态层高于全部战斗世界特效")
	# 打得好的一波：30 连击、22 秒。
	rtb.combo_max = 30
	rtb._wave_damage = 0
	rtb._wave_time = 22.0
	var high: int = rtb._calc_luck()
	_check(high >= 67, "这一波幸运够高（%d）" % high)
	main._on_battle_wave_cleared(0, false)
	_check(rtb.vfx.active_count() == 0, "进入波间补给会清掉残留战斗特效")
	_check(main.battle_shop.visible, "波末结算把商店开出来了")
	_check(main.battle_shop._flow_column.visible, "波末商店直接展示购买流程")
	_check(main.battle_shop.find_child("FormRow", true, false) == null, "波末商店没有形态选择")
	_check(main.battle_shop._dice_nodes.size() == BattleType.dice_count_for_luck(high),
		"幸运 %d → 商店里真的摆了 %d 颗骰子" % [high, BattleType.dice_count_for_luck(high)])
	var label: Label = main.battle_shop.find_child("LuckLine", true, false)
	_check(label != null and label.text.contains("本波幸运 %d" % high), "顶部明细写着这一波的幸运值")
	_check(label != null and label.text.contains("连击 30"), "顶部明细写着连击数")
	_check(label != null and label.text.contains("优势骰"), "高幸运时写明是优势骰")
	# 打得差的一波：幸运低 → 3 颗骰子，明细里不提优势骰。
	rtb.combo_max = 0
	rtb._wave_damage = 40
	rtb._wave_time = 88.0
	var low: int = rtb._calc_luck()
	_check(low <= 33, "打得差的一波幸运很低（%d）" % low)
	# 模拟下一波：上一轮商店已关闭，否则新加的重复结算保护会按设计忽略事件。
	main.battle_shop.visible = false
	main._on_battle_wave_cleared(0, false)
	_check(main.battle_shop._dice_nodes.size() == 3, "低幸运 → 只有 3 颗骰子")
	_check(label != null and not label.text.contains("优势骰"), "低幸运时不提优势骰")
	main.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
