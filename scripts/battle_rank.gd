class_name BattleRank
extends RefCounted
## 手帐火漆评级计算器（M4.1：S / A / B / C 评级，纯逻辑无节点）。
#
# 按四维度综合评定：
#   - 速度分（0..35）：通关用时对比参考时间（常规关 95s / 梦境连战 220s）
#   - 无伤/承伤分（0..35）：受伤越少分数越高，0 伤满分
#   - 连击风格分（0..30）：最高连击数达到 28 连击拿满
#   - 困难模式加分（+10）：鼓励挑战困难难度冲 S 火漆

const RANK_ORDER := {"": 0, "C": 1, "B": 2, "A": 3, "S": 4}

const RANK_META := {
	"S": {"label": "S · 完美维修", "color": "#d94f4f", "rim": "#f3c220", "badge": "gold"},
	"A": {"label": "A · 利落手帐", "color": "#36a592", "rim": "#6ae1cc", "badge": "mint"},
	"B": {"label": "B · 稳健达标", "color": "#d6943a", "rim": "#f6dfa6", "badge": "cream"},
	"C": {"label": "C · 勉强过关", "color": "#6e7a7d", "rim": "#c2cacb", "badge": "ink"},
}


static func rank_weight(rank: String) -> int:
	return int(RANK_ORDER.get(rank.to_upper(), 0))


static func is_better(candidate: String, previous: String) -> bool:
	return rank_weight(candidate) > rank_weight(previous)


static func meta_for(rank: String) -> Dictionary:
	return (RANK_META.get(rank.to_upper(), RANK_META["C"]) as Dictionary).duplicate(true)


## 根据战斗结算上下文计算火漆评级（失败时返回空 rank）。
static func evaluate(context: Dictionary) -> Dictionary:
	if not bool(context.get("won", false)):
		return {"rank": "", "score": 0, "label": "", "color": "", "speed": 0, "defense": 0, "style": 0}
	var duration: float = maxf(1.0, float(context.get("duration", 95.0)))
	var damage_taken: int = maxi(0, int(context.get("damage_taken", 0)))
	var max_combo: int = maxi(0, int(context.get("max_combo", 0)))
	var difficulty: String = String(context.get("difficulty", "simple"))
	var is_boss_rush: bool = bool(context.get("is_boss_rush", false))

	var par_time: float = 220.0 if is_boss_rush else 95.0
	var speed_pts := 35
	if duration > par_time:
		var over_ratio: float = clampf((duration - par_time) / (par_time * 1.25), 0.0, 1.0)
		speed_pts = int(round(lerpf(35.0, 10.0, over_ratio)))

	var def_pts := clampi(35 - int(round(float(damage_taken) * 0.25)), 0, 35)
	var style_pts := clampi(int(round(float(max_combo) * 1.1)), 0, 30)
	# 高伤速通流（一击秒怪）连击通常不高，若无伤且 <= 0.75 倍标准时间则给予风格保底（18..26），保证 0 伤速通稳拿 S。
	if damage_taken == 0 and duration <= par_time * 0.75:
		var speedrun_floor := clampi(
			int(round(lerpf(18.0, 26.0, clampf(1.0 - duration / (par_time * 0.75), 0.0, 1.0)))),
			18, 26)
		style_pts = maxi(style_pts, speedrun_floor)
	var hard_bonus := 10 if difficulty == "hard" else 0
	var score := clampi(speed_pts + def_pts + style_pts + hard_bonus, 0, 100)

	var rank := "C"
	if score >= 88:
		rank = "S"
	elif score >= 72:
		rank = "A"
	elif score >= 54:
		rank = "B"
	var meta := meta_for(rank)
	return {
		"rank": rank,
		"score": score,
		"label": String(meta["label"]),
		"color": String(meta["color"]),
		"rim": String(meta["rim"]),
		"badge": String(meta["badge"]),
		"speed": speed_pts,
		"defense": def_pts,
		"style": style_pts,
	}
