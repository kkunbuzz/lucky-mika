class_name LuckyMoveData
extends Resource
## 招式帧数据（任务书 T1 / 决策 D3）。
#
# 一个招式 = 一个 .tres：加招式只加资源文件，不改代码。
# 数据结构照抄 quiver/template-beat-em-up 的思路 —— 起手 / 判定 / 收招 三段时长，
# 外加这一段的伤害倍率、击退力度、打击感分级。
#
# 时长单位是"战斗时钟秒"，由 battle_ally.tick(step) 驱动，
# 所以倍速和命中停顿会同步影响出招节奏（代码地图 §二：所有 tick 都吃 step）。
#
# 三段普攻的数值表（任务书 T1）：
#   段 1  起手 0.06  判定 0.08  收招 0.12  伤害 ×1.0  击退 小
#   段 2  起手 0.05  判定 0.08  收招 0.14  伤害 ×1.1  击退 中
#   段 3  起手 0.12  判定 0.10  收招 0.28  伤害 ×1.6  击退 大
#
# 起手宁短勿长，重量全放在收招（决策文档"关于爽的三条经验"第 2 条）。

## 资源目录：加招式 = 往这里丢一个 .tres。
const DIRECTORY := "res://resources/moves"

## 兜底数值：.tres 读不到时按这张表在代码里造一份，不至于"按了没反应"。
## 正常流程下 resources/moves/*.tres 才是唯一数据源，这张表只是保险丝。
const FALLBACK_TABLE := {
	"mika_attack_1": {
		"startup": 0.06, "active": 0.08, "recovery": 0.12,
		"damage_scale": 1.0, "knockback": 28.0, "hitstop_tier": 1, "reach": 118.0,
		"assist_step": 48.0,
	},
	"mika_attack_2": {
		"startup": 0.05, "active": 0.08, "recovery": 0.14,
		"damage_scale": 1.1, "knockback": 45.0, "hitstop_tier": 1, "reach": 122.0,
		"assist_step": 32.0,
	},
	"mika_attack_3": {
		"startup": 0.12, "active": 0.10, "recovery": 0.28,
		"damage_scale": 1.6, "knockback": 220.0, "hitstop_tier": 2, "reach": 136.0,
		"launch": 460.0, "assist_step": 24.0,
	},
	"mika_swoop_kick": {
		"startup": 0.08, "active": 0.12, "recovery": 0.18,
		"damage_scale": 1.25, "knockback": 36.0, "hitstop_tier": 1, "reach": 128.0,
		"launch": 360.0, "aerial": true, "pose_direction": "SE",
	},
	"mika_cross_punch_b": {
		"startup": 0.08, "active": 0.10, "recovery": 0.22,
		"damage_scale": 1.45, "knockback": 120.0, "hitstop_tier": 2, "reach": 144.0,
		"pose_direction": "E",
	},
	"mika_high_kick": {
		"startup": 0.08, "active": 0.10, "recovery": 0.18,
		"damage_scale": 1.15, "knockback": 55.0, "hitstop_tier": 1, "reach": 132.0,
		"pose_direction": "E",
	},
	"mika_roundhouse_kick": {
		"startup": 0.10, "active": 0.12, "recovery": 0.22,
		"damage_scale": 1.30, "knockback": 85.0, "hitstop_tier": 2, "reach": 140.0,
		"pose_direction": "E",
	},
	"mika_surprise_uppercut": {
		"startup": 0.08, "active": 0.10, "recovery": 0.20,
		"damage_scale": 1.45, "knockback": 200.0, "hitstop_tier": 2, "reach": 124.0,
		"pose_direction": "E",
	},
	# ── T5 招式卡（选项 A：luck_bonus 全留 0，不动 T4 的幸运曲线）──
	"mika_aerial": {
		"startup": 0.05, "active": 0.20, "recovery": 0.18,
		"damage_scale": 0.55, "knockback": 26.0, "hitstop_tier": 1, "reach": 128.0,
		"aerial": true, "hits": 3, "slam": 620.0, "hop": 42.0,
	},
	"mika_dash_slash": {
		"startup": 0.05, "active": 0.10, "recovery": 0.22,
		"damage_scale": 1.4, "knockback": 180.0, "hitstop_tier": 2, "reach": 142.0,
		"advance": 170.0,
	},
	# 二期 2A：独立重击。慢起手、短判定、长收招，换取高伤害和强击退。
	"mika_heavy": {
		"startup": 0.34, "active": 0.12, "recovery": 0.40,
		"damage_scale": 2.2, "knockback": 240.0, "hitstop_tier": 2, "reach": 154.0,
		"launch": 460.0, "advance": 64.0, "pose_direction": "E",
	},
}

@export var id := ""
## 用哪一槽动画。三段普攻全部复用现有 24 帧条带的 attack 槽
##（红线 1：不改条带布局）。T5 的独立条带走另一条加载路径。
@export var anim := "attack"
## 起手：按下到判定出现。超过 0.1s 玩家就会觉得"按了没反应"。
@export var startup := 0.06
## 判定：命中盒存在的时间。
@export var active := 0.08
## 收招：打完到能再动。重量感来自这里，不是来自起手。
@export var recovery := 0.12
@export var damage_scale := 1.0
## 击退初速（像素/秒），受击方按指数衰减，所以大致等于"退多远"。
@export var knockback := 60.0
## 1 = 普通（命中停顿 0.03s）/ 2 = 重（0.08s）。招式只声明分级，
## 秒数由战场换算（realtime_battle 的 HIT_STOP_* 常量）。
@export var hitstop_tier := 1
## 命中时给连击的额外加成（T4 幸运系统用；三段普攻先留 0）。
@export var luck_bonus := 0.0
## 判定盒从身体中心往前伸多远（像素）。任务书的字段表里没有这一项，
## 但 attack_rect() 需要一个"射程"，写在资源里 T5 才能一招一个距离。
@export var reach := 118.0

# ── T5 招式卡新增的字段 ────────────────────────────────────────────
# 默认值全部等于"改动前的行为"，所以已有的三个普攻 .tres 不动也照常工作。
# 加新招式仍然只加 .tres，不改代码（决策 D3）。

## 命中时把目标挑到空中的初速（像素/秒）。0 = 不挑空。
## 配敌人的 AIR_GRAVITY 1500：460 → 最高约 70px、滞空约 0.61s，够玩家再按一次 J。
@export var launch := 0.0
## 最后一击把目标往下砸的初速（浮空追击的收尾）。0 = 不砸。
@export var slam := 0.0
## 这一招能不能打空中的目标。没有它，浮空的敌人对普攻是"打不到"的。
@export var aerial := false
## 判定窗口里打几下（多段技）。1 = 单段，和普攻完全一样。
@export var hits := 1
## 出招期间向前冲的总位移（冲刺斩用）。0 = 原地出招。
@export var advance := 0.0
## 目标感知垫步的上限：目标在前方且略超出本招判定距离时，最多补这么多像素。
## 与 advance 取较大值，不叠加；0 = 不做目标感知垫步。
@export var assist_step := 0.0
## 出招瞬间把自己抬起来多少像素：浮空追击要跟上去，不然够不着空中的目标。
@export var hop := 0.0
## 表现朝向。判定仍按角色和目标的方向结算；E/W 只让独立条带呈现回身感，
## 连招末段再回 SE/SW。没有对应条带时表现层忽略这个字段。
@export var pose_direction := ""


## 一整段的时长：连招窗口、测试和 T5 的招式卡都按这个算。
func total_time() -> float:
	return startup + active + recovery


## 兜底构造：.tres 缺失时按 FALLBACK_TABLE 造一份。
static func fallback(move_id: String) -> LuckyMoveData:
	var data := LuckyMoveData.new()
	data.id = move_id
	var table: Dictionary = FALLBACK_TABLE.get(move_id, {})
	data.startup = float(table.get("startup", data.startup))
	data.active = float(table.get("active", data.active))
	data.recovery = float(table.get("recovery", data.recovery))
	data.damage_scale = float(table.get("damage_scale", data.damage_scale))
	data.knockback = float(table.get("knockback", data.knockback))
	data.hitstop_tier = int(table.get("hitstop_tier", data.hitstop_tier))
	data.reach = float(table.get("reach", data.reach))
	data.launch = float(table.get("launch", data.launch))
	data.slam = float(table.get("slam", data.slam))
	data.aerial = bool(table.get("aerial", data.aerial))
	data.hits = maxi(1, int(table.get("hits", data.hits)))
	data.advance = float(table.get("advance", data.advance))
	data.assist_step = float(table.get("assist_step", data.assist_step))
	data.hop = float(table.get("hop", data.hop))
	data.pose_direction = String(table.get("pose_direction", data.pose_direction))
	return data


## 按 id 顺序加载一套招式：优先 .tres，读不到才退回兜底表。
static func load_set(move_ids: Array, directory: String = DIRECTORY) -> Array:
	var out: Array = []
	for move_id in move_ids:
		var path := "%s/%s.tres" % [directory, String(move_id)]
		var data: LuckyMoveData = null
		if ResourceLoader.exists(path):
			data = load(path) as LuckyMoveData
		if data == null:
			push_warning("LuckyMoveData: 读不到 %s，改用兜底数值。" % path)
			data = fallback(String(move_id))
		out.append(data)
	return out
