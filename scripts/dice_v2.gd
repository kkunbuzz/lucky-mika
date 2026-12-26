class_name LuckyDice
extends RefCounted

const SIDES := 6


func roll(count: int, bias_face: int = 0) -> Array[int]:
	var result: Array[int] = []
	for _i in range(count):
		if bias_face >= 1 and bias_face <= SIDES and randf() < 0.32:
			result.append(bias_face)
		else:
			result.append(randi_range(1, SIDES))
	return result


func evaluate(dice: Array, multiplier: int = 1) -> Dictionary:
	var counts := {}
	var total := 0
	var ones := 0
	var sixes := 0

	for value in dice:
		var face := int(value)
		total += face
		counts[face] = int(counts.get(face, 0)) + 1
		if face == 1:
			ones += 1
		elif face == 6:
			sixes += 1

	var wasted := ones >= 2
	var pair := false
	var triple := false
	var matching_face := 0
	for face in counts.keys():
		var amount := int(counts[face])
		if amount >= 3:
			triple = true
			matching_face = int(face)
		elif amount == 2:
			pair = true
			matching_face = int(face)

	var bonus := 0
	var overload_gain := 0
	var description := ""

	if wasted:
		description = "蛇眼：本轮作废，芯片 +2，过载 +1"
		overload_gain = 1
	elif triple:
		bonus = 6
		overload_gain = 2
		description = "三同 %d：奖励 +6，过载 +2" % matching_face
	elif pair:
		bonus = 3
		overload_gain = 1
		description = "对子 %d：奖励 +3，过载 +1" % matching_face
	else:
		description = "普通骰面：按点数和结算"

	if sixes >= 2:
		overload_gain += 1
		description += "；双 6 额外过载 +1"

	var base_points := 0 if wasted else total + bonus
	var points := base_points * maxi(1, multiplier)
	return {
		"dice": dice.duplicate(),
		"total": total,
		"base_points": base_points,
		"bonus": bonus,
		"multiplier": maxi(1, multiplier),
		"points": points,
		"chips": 2 if wasted else 0,
		"overload_gain": overload_gain,
		"pair": pair,
		"triple": triple,
		"double_six": sixes >= 2,
		"wasted": wasted,
		"description": description,
	}


## 实时波间商店专用结算：彻底剔除旧版「芯片 / 过载」文案，并把蛇眼改为幸运反转保底。
## 原 evaluate() 保留不变以兼容既有白盒测试与曲线模拟。
func evaluate_wave_shop(dice: Array) -> Dictionary:
	var counts := {}
	var faces: Array[int] = []
	var total := 0
	var ones := 0
	var sixes := 0
	for value in dice:
		var face := clampi(int(value), 1, SIDES)
		faces.append(face)
		total += face
		counts[face] = int(counts.get(face, 0)) + 1
		if face == 1:
			ones += 1
		elif face == 6:
			sixes += 1

	var snake_eyes := ones >= 2
	var pair := false
	var triple := false
	var matching_face := 0
	for face in counts.keys():
		var amount := int(counts[face])
		if amount >= 3:
			triple = true
			matching_face = int(face)
		elif amount == 2:
			pair = true
			matching_face = int(face)

	var sorted_faces: Array[int] = faces.duplicate()
	sorted_faces.sort()
	var straight: bool = sorted_faces.size() == 3 \
		and sorted_faces[1] == sorted_faces[0] + 1 \
		and sorted_faces[2] == sorted_faces[1] + 1

	var bonus := 0
	var points := total
	var bonus_stamp := false
	var description := ""

	if snake_eyes:
		# 厄运反转：不再出现 0 点空手惩罚，至少给 7 点保底（可买任一常规强卡），空章时另赠 1 枚应急印章。
		points = maxi(7, total)
		bonus_stamp = true
		description = "蛇眼反转 · 幸运保底 %d 点" % points
	elif triple:
		bonus = 6
		points = total + bonus
		if matching_face == 6:
			description = "三连六 · 奇迹大满贯 +6 点"
		else:
			description = "三同 %d · 幸运暴击 +6 点" % matching_face
	elif straight:
		bonus = 4
		points = total + bonus
		description = "顺子连星 · 幸运加成 +4 点"
	elif pair:
		bonus = 3
		points = total + bonus
		if sixes >= 2:
			description = "双六对子 · 幸运加成 +3 点"
		else:
			description = "对子 %d · 幸运加成 +3 点" % matching_face
	else:
		description = "普通骰面 · 点数直算"

	return {
		"dice": faces,
		"total": total,
		"base_points": points,
		"bonus": bonus,
		"points": points,
		"pair": pair,
		"triple": triple,
		"straight": straight,
		"double_six": sixes >= 2,
		"snake_eyes": snake_eyes,
		"wasted": false,
		"bonus_stamp": bonus_stamp,
		"description": description,
	}


func make_biased_roll(count: int, bias_face: int) -> Array[int]:
	return roll(count, bias_face)
