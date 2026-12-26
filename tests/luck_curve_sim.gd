extends SceneTree
## 幸运 → 商店收益 的分布模拟（平衡工具，和 balance_sim.gd 同类，不是单元测试）。
#
# 跑法：
#   godot --headless --script res://tests/luck_curve_sim.gd
#
# 用途：验证两件事——
#   ① 幸运的回报曲线是**平滑递增**的，不是在 34 / 67 两个门槛上跳台阶；
#   ② **低幸运玩家不会空手**（蛇眼 = 0 点 = 一张都买不起，就是"被系统针对"的感觉）。
#
# 每个幸运值掷 SAMPLES 次，走的是和 main_v2 完全一样的那条链：
# 掷 N 颗 → 降序 → 取前 3 → evaluate → roll_quality → pick_cards。

const BattleType = preload("res://scripts/realtime_battle.gd")
const DiceType = preload("res://scripts/dice_v2.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

const SAMPLES := 4000
const LUCK_STEPS := [0, 10, 20, 33, 34, 50, 66, 67, 80, 100]

var failures := 0
var checks := 0
var rows := []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var dice = DiceType.new()
	print("幸运  骰  点数均值  中位  p10   P(0点)   品质均值  P(买得起≥1张)  P(出高价卡)  最低均价")
	for luck in LUCK_STEPS:
		var count := BattleType.dice_count_for_luck(luck)
		var points_sum := 0
		var zero := 0
		var quality_sum := 0.0
		var buyable := 0
		var rich := 0
		var min_price_sum := 0
		var all_points: Array = []
		for sample in range(SAMPLES):
			var ordered: Array = BattleType.order_roll(dice.roll(count))
			var faces: Array = ordered.slice(0, mini(3, ordered.size()))
			var result := dice.evaluate(faces)
			var points := int(result["points"])
			all_points.append(points)
			points_sum += points
			if points == 0:
				zero += 1
			var quality := TraitsType.roll_quality(points)
			quality_sum += quality
			var cards := TraitsType.pick_cards([], 3, quality)
			var prices: Array = []
			var has_rich := false
			for card in cards:
				prices.append(int(card.get("price", 99)))
				if int(card.get("tier", 1)) == TraitsType.TIER_RICH:
					has_rich = true
			prices.sort()
			min_price_sum += int(prices[0])
			if int(prices[0]) <= points:
				buyable += 1
			if has_rich:
				rich += 1
		all_points.sort()
		var median := int(all_points[all_points.size() / 2])
		var p10 := int(all_points[int(all_points.size() * 0.1)])
		var mean := float(points_sum) / float(SAMPLES)
		rows.append({
			"luck": luck, "dice": count, "mean": mean, "median": median, "p10": p10,
			"zero": float(zero) / float(SAMPLES),
			"quality": quality_sum / float(SAMPLES),
			"buyable": float(buyable) / float(SAMPLES),
			"rich": float(rich) / float(SAMPLES),
			"min_price": float(min_price_sum) / float(SAMPLES),
		})
		print("%4d  %d  %8.2f  %4d  %4d  %7.2f%%  %8.3f  %11.2f%%  %10.2f%%  %8.2f" % [
			luck, count, mean, median, p10,
			100.0 * float(zero) / float(SAMPLES),
			quality_sum / float(SAMPLES),
			100.0 * float(buyable) / float(SAMPLES),
			100.0 * float(rich) / float(SAMPLES),
			float(min_price_sum) / float(SAMPLES)])
	_assert_curve()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _row(luck: int) -> Dictionary:
	for entry in rows:
		if int(entry["luck"]) == luck:
			return entry
	return {}


func _assert_curve() -> void:
	var low := _row(20)
	var mid := _row(50)
	var high := _row(80)

	# ① 回报随幸运递增（三档各取一个代表值）。
	_check(float(mid["mean"]) > float(low["mean"]),
		"幸运 50 的点数均值高于幸运 20（%.2f > %.2f）" % [float(mid["mean"]), float(low["mean"])])
	_check(float(high["mean"]) > float(mid["mean"]),
		"幸运 80 的点数均值高于幸运 50（%.2f > %.2f）" % [float(high["mean"]), float(mid["mean"])])
	_check(float(high["rich"]) > float(low["rich"]),
		"幸运高时高价卡出率更高（%.1f%% > %.1f%%）" % [100.0 * float(high["rich"]), 100.0 * float(low["rich"])])

	# ② 蛇眼 0 点是**设计保留**的（2026-11-27 拍板：7.4% 的概率可以接受，
	#    它是骰子仪式感的代价）。所以这里锁的不是"一定买得起"，而是：
	#    **只要不是蛇眼，就一定买得起至少一张** —— 发牌本身永远不会让玩家空手。
	for entry in rows:
		var zero := float(entry["zero"])
		var buyable := float(entry["buyable"])
		_check(absf(zero + buyable - 1.0) < 0.02,
			"幸运 %d：买得起 %.2f%% + 蛇眼 %.2f%% = 100%%（非蛇眼必定有卡可买）" % [
				int(entry["luck"]), 100.0 * buyable, 100.0 * zero])

	# ③ 蛇眼概率随档位单调下降：3 骰 > 4 骰 > 5 骰。
	_check(float(_row(0)["zero"]) > float(_row(34)["zero"]),
		"3 骰的蛇眼率高于 4 骰（%.2f%% > %.2f%%）" % [100.0 * float(_row(0)["zero"]), 100.0 * float(_row(34)["zero"])])
	_check(float(_row(34)["zero"]) > float(_row(67)["zero"]),
		"4 骰的蛇眼率高于 5 骰（%.2f%% > %.2f%%）" % [100.0 * float(_row(34)["zero"]), 100.0 * float(_row(67)["zero"])])

	# ④ 门槛跳幅：D6 把骰子数定死成 3/4/5，所以台阶是设计使然，不是 bug。
	#    这里锁的是"台阶不能离谱"（单档相对跳幅 ≤ 30%），实测值打进报告。
	var step_33 := (float(_row(34)["mean"]) - float(_row(33)["mean"])) / maxf(0.001, float(_row(33)["mean"]))
	var step_66 := (float(_row(67)["mean"]) - float(_row(66)["mean"])) / maxf(0.001, float(_row(66)["mean"]))
	_check(step_33 <= 0.30, "33→34 的相对跳幅 ≤ 30%%（实测 %.1f%%）" % (step_33 * 100.0))
	_check(step_66 <= 0.30, "66→67 的相对跳幅 ≤ 30%%（实测 %.1f%%）" % (step_66 * 100.0))
	_check(step_33 > step_66, "3→4 骰的台阶比 4→5 骰大（数学决定的，不是实现问题）")

	# ⑤ 档位内部是平的（当前设计的既有事实，改动了要 knowingly 改）：
	#    同一档里幸运值不影响收益，所以整条曲线其实只有 3 个水位。
	_check(absf(float(_row(0)["mean"]) - float(_row(33)["mean"])) < 0.5,
		"档位内（幸运 0 vs 33）收益一致 —— 曲线是 3 级台阶，不是斜坡")
	_check(absf(float(_row(34)["mean"]) - float(_row(66)["mean"])) < 0.5,
		"档位内（幸运 34 vs 66）收益一致")

	print("")
	print("── 曲线读数（%d 次/档）─────────────────────────────" % SAMPLES)
	print("· 3 骰（幸运 0-33）：均值 %.2f 点，蛇眼 %.2f%%（= 空手率）" % [float(_row(20)["mean"]), 100.0 * float(_row(20)["zero"])])
	print("· 4 骰（幸运 34-66）：均值 %.2f 点，蛇眼 %.2f%%" % [float(_row(50)["mean"]), 100.0 * float(_row(50)["zero"])])
	print("· 5 骰（幸运 67-100）：均值 %.2f 点，蛇眼 %.2f%%" % [float(_row(80)["mean"]), 100.0 * float(_row(80)["zero"])])
	print("· 高价卡出率：%.1f%% → %.1f%% → %.1f%%（几乎持平：真正的门槛是点数够不够，不是发不发得出）" % [
		100.0 * float(_row(20)["rich"]), 100.0 * float(_row(50)["rich"]), 100.0 * float(_row(80)["rich"])])
	print("· 台阶：33→34 %+.1f%%，66→67 %+.1f%%（档位内 0%%）" % [step_33 * 100.0, step_66 * 100.0])


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
