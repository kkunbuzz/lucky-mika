class_name LuckyEnemyRoster
extends RefCounted
## 敌方阵容总表 —— 全项目唯一数据源（docs/025）。
#
## 命名规则：反叛机器人按编号递进，编号越大越强，99 号是顶点。
## 编号同时是叙事钩子：玩家在第 5 关看到「电视机器人 88 号」，
## 就会知道前面还有个 99 号在等着。编号也是图鉴的排序键。
#
## 每一项的字段：
##   name            显示名（带编号）
##   number          编号
##   tier            minion / mini_boss / boss
##   role            melee / ranged / artillery
##   hp / atk        基础数值
##   range           攻击距离（近战 = 贴脸距离，远程 = 开火距离）
##   speed           进场与走位速度
##   cooldown        攻击间隔
##   cell            单帧格尺寸（docs/017 §4）
##   sheet           条带文件名（不含 _sheet.png）
##   ability         专属能力：summon / heal / shield / barrage / 空
##   burst           连发数（barrage 用）
##   burst_spread    连发散布角度
##   flight_time     抛射飞行时间（artillery 用，决定预警圈时长）
##   blast_radius    爆炸范围（artillery 用）
##   phases          阶段表（Boss 用）：血量比例触发的形态切换

## ── 普通模式后期成长常量（集中置于文件顶部便于按试玩数据微调）──────────
## 第 1~3 关维持原新手友好曲线（HP 每关 +5%，ATK 每关 +2.5%）；
## 第 4 关起普通模式平滑加压（HP 每关 +6.5%，ATK 每关 +5.0%）；
## 第 6 关起普通模式小兵出手间隔缩短（每关 -2.5%，下限 0.85×）。
## 困难模式保持既有独立倍率，不叠加以下后期加压。
const MINION_EARLY_LEVEL_CAP := 3
const MINION_EARLY_HP_GROWTH := 0.05
const MINION_LATE_HP_GROWTH := 0.065
const MINION_EARLY_ATK_GROWTH := 0.025
const MINION_LATE_ATK_GROWTH := 0.05
const MINION_COOLDOWN_START_LEVEL := 6
const MINION_COOLDOWN_STEP := 0.025
const MINION_COOLDOWN_FLOOR := 0.85
## 正式定稿的普通/全局分段强化（2026-12-25 沙盒实测定稿）：
## 第 1~4 关 ×1.30（+30%），第 5~10 关 ×1.40（+40%）；困难模式在此基础上继续等比叠加。
const TIER_BOOST_EARLY_LEVEL_CAP := 4
const TIER_BOOST_EARLY := 1.30
const TIER_BOOST_LATE := 1.40

const UNITS := {
	# ── 杂兵 ──────────────────────────────────────────────────────────
	"enemy_scout": {
		"name": "间谍机 12 号",
		"number": 12,
		"tier": "minion",
		"role": "melee",
		"hp": 16, "atk": 4,
		"range": 120.0, "speed": 265.0, "cooldown": 1.2,
		"cell": 256, "sheet": "enemy_scout",
		"ability": "",
		"desc": "最便宜的量产机。脆、快、打完就退。",
	},
	"enemy_worker": {
		"name": "巡逻机 27 号",
		"number": 27,
		"tier": "minion",
		"role": "melee",
		"hp": 24, "atk": 3,
		"range": 120.0, "speed": 190.0, "cooldown": 1.6,
		"cell": 256, "sheet": "enemy_worker",
		"ability": "",
		"desc": "街面上的主力，数量最多。",
	},
	"enemy_guard": {
		"name": "守卫 41 号",
		"number": 41,
		"tier": "minion",
		"role": "melee",
		"hp": 55, "atk": 4,
		"range": 140.0, "speed": 120.0, "cooldown": 1.9,
		"cell": 256, "sheet": "enemy_guard",
		"ability": "",
		"desc": "厚甲慢速，正面硬啃不掉。",
	},
	"enemy_gunner": {
		"name": "炮兵 78 号",
		"number": 78,
		"tier": "minion",
		"role": "ranged",
		"hp": 18, "atk": 4,
		"range": 340.0, "speed": 115.0, "cooldown": 2.2,
		"cell": 256, "sheet": "enemy_gunner",
		"ability": "",
		"desc": "唯一会开枪的杂兵。站定瞄准，不压上。",
	},
	"enemy_mortar": {
		"name": "投弹机 85 号",
		"number": 85,
		"tier": "minion",
		"role": "artillery",
		"hp": 20, "atk": 5,
		"range": 420.0, "speed": 105.0, "cooldown": 3.2,
		"cell": 256, "sheet": "enemy_mortar",
		"ability": "",
		"flight_time": 1.15,
		"blast_radius": 74.0,
		"desc": "隔着一段距离抛炸弹。落地前有预警圈。",
	},

	# ── 小 boss（第 2/4/6/8/9 关，各自带 50% 血量过载二阶段）──────────────
	"boss_v3_crystal": {
		"name": "水晶守卫机 87 号",
		"number": 87,
		"tier": "mini_boss",
		"role": "melee",
		"hp": 176, "atk": 6,
		"range": 150.0, "speed": 148.0, "cooldown": 2.2,
		"cell": 256, "sheet": "boss_v3_crystal",
		"ability": "shield",
		"ability_interval": 9.0,
		"shield_reduction": 0.28,
		"shield_duration": 3.2,
		"shield_radius": 380.0,
		"desc": "把洞壁晶体的折射护场罩在同伴身上。",
		"phases": [
			{"at": 1.0, "name": "水晶守卫机 87 号"},
			{
				"at": 0.50,
				"name": "水晶守卫机 87 号 · 折光过载",
				"overrides": {
					"atk": 8, "cooldown": 1.85, "speed": 170.0,
					"ability_interval": 6.8, "shield_reduction": 0.38, "shield_duration": 3.8,
				},
			},
		],
	},
	"boss_lilliput_spider": {
		"name": "蛛卫 84 号",
		"number": 84,
		"tier": "mini_boss",
		"role": "melee",
		"hp": 540, "atk": 9,
		"range": 155.0, "speed": 170.0, "cooldown": 2.0,
		"cell": 256, "sheet": "boss_lilliput_spider",
		"ability": "lunge",
		"ability_interval": 6.0,
		"desc": "小人国的巨型蜘蛛，蓄力后沿直线高速突进扑击，换带闪开即可抓破绽。",
		"phases": [
			{"at": 1.0, "name": "蛛卫 84 号"},
			{
				"at": 0.50,
				"name": "蛛卫 84 号 · 狂暴扑袭",
				"overrides": {
					"atk": 12, "cooldown": 1.65, "speed": 205.0, "ability_interval": 4.2,
				},
			},
		],
	},
	"boss_v3_foreman": {
		"name": "压铸监工机 92 号",
		"number": 92,
		"tier": "mini_boss",
		"role": "melee",
		"hp": 622, "atk": 11,
		"range": 155.0, "speed": 165.0, "cooldown": 1.9,
		"cell": 256, "sheet": "boss_v3_foreman",
		"ability": "summon",
		"ability_interval": 6.5,
		"summon_key": "enemy_worker",
		"summon_count": 2,
		"desc": "用冲压节奏把巡逻机叫上临时产线。",
		"phases": [
			{"at": 1.0, "name": "压铸监工机 92 号"},
			{
				"at": 0.50,
				"name": "压铸监工机 92 号 · 过载产线",
				"overrides": {
					"atk": 14, "cooldown": 1.55, "speed": 190.0, "ability_interval": 5.0,
				},
			},
		],
	},
	"boss_v3_poplar": {
		"name": "胡杨看守机 95 号",
		"number": 95,
		"tier": "mini_boss",
		"role": "ranged",
		"hp": 622, "atk": 8,
		"range": 300.0, "speed": 200.0, "cooldown": 2.6,
		"cell": 256, "sheet": "boss_v3_poplar",
		"ability": "barrage",
		"ability_interval": 7.0,
		"burst": 5,
		"burst_spread": 26.0,
		"desc": "展开枝状炮架，用五发扇形弹封锁林道。",
		"phases": [
			{"at": 1.0, "name": "胡杨看守机 95 号"},
			{
				"at": 0.50,
				"name": "胡杨看守机 95 号 · 七弦弹幕",
				"overrides": {
					"atk": 10, "cooldown": 2.15, "burst": 7, "burst_spread": 40.0,
				},
			},
		],
	},
	"boss_v3_surgeon": {
		"name": "手术主管机 97 号",
		"number": 97,
		"tier": "mini_boss",
		"role": "melee",
		"hp": 664, "atk": 10,
		"range": 170.0, "speed": 160.0, "cooldown": 2.2,
		"cell": 256, "sheet": "boss_v3_surgeon",
		"ability": "heal",
		"ability_interval": 4.5,
		"heal_amount": 20,
		"heal_radius": 500.0,
		"desc": "把战场当手术台，持续修补受损的同伴。",
		"phases": [
			{"at": 1.0, "name": "手术主管机 97 号"},
			{
				"at": 0.50,
				"name": "手术主管机 97 号 · 紧急抢修",
				"overrides": {
					"atk": 13, "cooldown": 1.85, "speed": 185.0,
					"ability_interval": 3.4, "heal_amount": 26,
				},
			},
		],
	},
	"boss_elite": {
		"name": "突击机 66 号",
		"number": 66,
		"tier": "mini_boss",
		"role": "melee",
		"hp": 140, "atk": 5,
		"range": 150.0, "speed": 170.0, "cooldown": 2.0,
		"cell": 256, "sheet": "boss_elite",
		"ability": "",
		"desc": "没有专长的通用精英。",
	},
	"boss_tv": {
		"name": "电视机器人 88 号",
		"number": 88,
		"tier": "mini_boss",
		"role": "melee",
		"hp": 170, "atk": 6,
		"range": 150.0, "speed": 150.0, "cooldown": 2.0,
		"cell": 256, "sheet": "boss_tv",
		"ability": "summon",
		"ability_interval": 7.0,
		"summon_key": "enemy_scout",
		"summon_count": 2,
		"desc": "不停插播完美新闻，顺手放两个小间谍机出来。",
	},
	"boss_police": {
		"name": "警察机器人 91 号",
		"number": 91,
		"tier": "mini_boss",
		"role": "melee",
		"hp": 210, "atk": 7,
		"range": 160.0, "speed": 140.0, "cooldown": 2.2,
		"cell": 256, "sheet": "boss_police",
		"ability": "shield",
		"ability_interval": 8.0,
		"shield_reduction": 0.4,
		"shield_duration": 4.0,
		"shield_radius": 460.0,
		"desc": "给身边的前排罩盾。不先拆它，前排就是不掉血。",
	},
	"boss_doctor": {
		"name": "医生机器人 93 号",
		"number": 93,
		"tier": "mini_boss",
		"role": "melee",
		"hp": 190, "atk": 5,
		"range": 170.0, "speed": 160.0, "cooldown": 2.2,
		"cell": 256, "sheet": "boss_doctor",
		"ability": "heal",
		"ability_interval": 5.0,
		"heal_amount": 16,
		"heal_radius": 480.0,
		"desc": "会修自己的队友。场上出现它，就该先集火它。",
	},
	"boss_military": {
		"name": "军队机器人 96 号",
		"number": 96,
		"tier": "mini_boss",
		"role": "ranged",
		"hp": 230, "atk": 6,
		"range": 300.0, "speed": 200.0, "cooldown": 2.6,
		"cell": 256, "sheet": "boss_military",
		"ability": "barrage",
		"burst": 5,
		"burst_spread": 26.0,
		"desc": "一次打出五发扇形弹。往侧边躲，别只往后躲。",
	},

	# ── 大 boss ──────────────────────────────────────────────────────
	"boss99": {
		"name": "99 号",
		"number": 99,
		"tier": "boss",
		"role": "melee",
		# M2.3 真实血量 + 单击软上限（7% 最大生命）：保留暴击与构筑的成长爽感，同时杜绝一击秒杀。
		"hp": 1252, "atk": 11,
		"range": 170.0, "speed": 135.0, "cooldown": 2.2,
		# 320 格美术 ×0.5 = 屏幕 160px，与米卡同高（小男孩体型）。
		"cell": 320, "sheet": "boss99_p1", "scale": 0.5,
		"hit_count_mode": false,
		"max_hit_ratio": 0.07,
		"lives": 2,
		"ability": "summon", "ability_interval": 5.2,
		"summon_key": "enemy_scout", "summon_count": 1,
		"desc": "099 号病房陪护终端。要击倒两次：外壳倒下后，核心会重新站起来。",
		# 阶段 0 出生即应用（陪护外壳）；阶段 1 不再按血量比例触发，
		# 由第一条命倒下后的复活流程切换（见 battle_enemy_phase_director.finish_revive）。
		"phases": [
			{
				"at": 1.0,
				"sheet": "boss99_p1",
				"name": "99 号 · 陪护外壳",
				"overrides": {
					"atk": 11, "cooldown": 2.2, "range": 170.0,
					"max_hit_ratio": 0.07,
					"ability": "summon", "ability_interval": 5.2,
					"summon_key": "enemy_scout", "summon_count": 1,
				},
			},
			{
				"at": 0.0,
				"sheet": "boss99_p2",
				"name": "99 号 · 裂壳核心",
				"phase_hp": 1532,
				"overrides": {
					"atk": 17, "cooldown": 1.85, "range": 200.0,
					"max_hit_ratio": 0.065,
					"ability": "barrage", "ability_interval": 4.2,
					"burst": 3, "burst_spread": 34.0,
				},
			},
		],
	},
}

## 杂兵编号从小到大（12 → 85），小 boss 88 → 96，最后是 99。
const MINIONS := ["enemy_scout", "enemy_worker", "enemy_guard", "enemy_gunner", "enemy_mortar"]
const MINI_BOSSES := [
	"boss_elite",
	"boss_v3_crystal", "boss_lilliput_spider", "boss_v3_foreman",
	"boss_v3_poplar", "boss_v3_surgeon",
]
const BOSSES := ["boss99"]

## 十关 Boss 节奏：2/4/6/8/9 为五个主题小 boss，10 为大 boss。
const BOSS_BY_LEVEL := {
	2: "boss_v3_crystal",
	4: "boss_lilliput_spider",
	6: "boss_v3_foreman",
	8: "boss_v3_poplar",
	9: "boss_v3_surgeon",
	10: "boss99",
}

## 阶段切换时会被整体覆盖的字段。
const OVERRIDE_FIELDS := [
	"atk", "cooldown", "range", "speed", "role",
	"ability", "ability_interval", "burst", "burst_spread",
	"summon_key", "summon_count",
	"heal_amount", "heal_radius",
	"shield_reduction", "shield_duration", "shield_radius",
	"flight_time", "blast_radius", "max_hit_ratio",
]


## 取一个单位的定义副本。
static func unit(key: String) -> Dictionary:
	if not UNITS.has(key):
		return {}
	return (UNITS[key] as Dictionary).duplicate(true)


static func display_name(key: String) -> String:
	return String(unit(key).get("name", key))


static func unit_number(key: String) -> int:
	return int(unit(key).get("number", 0))


## 按编号排好的图鉴（未出场的排在后面）。
static func codex() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for key in UNITS.keys():
		var entry := unit(String(key))
		entry["key"] = String(key)
		list.append(entry)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("number", 0)) < int(b.get("number", 0)))
	return list


## 随机抽一个杂兵（回合制那边也要用同一套名字）。
static func pick_minion(rng: RandomNumberGenerator) -> Dictionary:
	var key: String = MINIONS[rng.randi_range(0, MINIONS.size() - 1)]
	return unit(key)


## 每波普通小兵数量。CC 式手感：场上敌人少，但每个都更耐打。
## 第 10 关改成纯 Boss 战，小兵数量为 0。
const MINION_COUNT_BY_LEVEL := {
	1: 6, 2: 7, 3: 8, 4: 8, 5: 9,
	6: 9, 7: 10, 8: 10, 9: 11, 10: 0,
}
const ENDLESS_MINION_BASE := 10
## 限时/无尽补怪已取消；常量保留只用于旧存档兼容与测试引用。
const ENDLESS_FROM_LEVEL := 99
const ENDLESS_WAVE_SECONDS := 0.0
const LEVEL_MINION_GROWTH := MINION_LATE_HP_GROWTH
## 基础血量整体拉厚；玩家每一拳都要有“打进去”的手感。
const MINION_HP_BASE_SCALE := 2.6
const MINION_SPAWN_INTERVAL := 0.62

const MINION_WAVE_KEYS := [
	"enemy_worker", "enemy_worker", "enemy_gunner", "enemy_scout",
	"enemy_guard", "enemy_worker", "enemy_gunner", "enemy_mortar",
	"enemy_scout", "enemy_guard",
]
const MINION_WAVE_LANES := [-58.0, -34.0, -8.0, 20.0, 46.0, 68.0, -72.0, 8.0, 32.0, -20.0]


## 关卡 → 本关最终波 Boss；普通关返回空串。
static func boss_for_level(level: int) -> String:
	return String(BOSS_BY_LEVEL.get(level, ""))


## 每波小兵数量：6/7/8/8/9/9/10/10/11/10。
static func minion_count_for_level(level: int) -> int:
	return int(MINION_COUNT_BY_LEVEL.get(clampi(level, 1, 10), ENDLESS_MINION_BASE))


## 分段整体强化倍率：第 1~4 关 ×1.30，第 5~10 关 ×1.40。
static func tier_boost_for_level(level: int) -> float:
	return TIER_BOOST_EARLY if level <= TIER_BOOST_EARLY_LEVEL_CAP else TIER_BOOST_LATE


## 小兵血量关卡成长倍率：
## 第 1~3 关每关 +5%，第 4 关起普通模式每关 +6.5%，再乘分段强化（L1~L4 ×1.30 / L5~L10 ×1.40）；
## 困难模式同步享受分段强化并叠加自身 1.6× 独立血量倍率，始终严格高于普通模式。
static func minion_stat_multiplier_for_level(level: int, difficulty: String = "simple") -> float:
	var boost: float = tier_boost_for_level(level)
	if difficulty == "hard":
		return (1.0 + float(maxi(0, level - 1)) * MINION_EARLY_HP_GROWTH) * boost
	var early_steps: int = mini(MINION_EARLY_LEVEL_CAP - 1, maxi(0, level - 1))
	var late_steps: int = maxi(0, level - MINION_EARLY_LEVEL_CAP)
	return (1.0 + float(early_steps) * MINION_EARLY_HP_GROWTH + float(late_steps) * LEVEL_MINION_GROWTH) * boost


## 实际血量倍率：基础 2.6 倍 × 关卡成长 × 分段强化。
static func minion_hp_multiplier_for_level(level: int, difficulty: String = "simple") -> float:
	return MINION_HP_BASE_SCALE * minion_stat_multiplier_for_level(level, difficulty)


## 小兵攻击关卡成长倍率：
## 第 1~3 关每关 +2.5%，第 4 关起普通模式每关 +5.0%，再乘分段强化（L1~L4 ×1.30 / L5~L10 ×1.40）；
## 困难模式同步享受分段强化并叠加自身 1.35× 独立攻击倍率。
static func minion_atk_multiplier_for_level(level: int, difficulty: String = "simple") -> float:
	var boost: float = tier_boost_for_level(level)
	if difficulty == "hard":
		return (1.0 + float(maxi(0, level - 1)) * MINION_EARLY_ATK_GROWTH) * boost
	var early_steps: int = mini(MINION_EARLY_LEVEL_CAP - 1, maxi(0, level - 1))
	var late_steps: int = maxi(0, level - MINION_EARLY_LEVEL_CAP)
	return (1.0 + float(early_steps) * MINION_EARLY_ATK_GROWTH + float(late_steps) * MINION_LATE_ATK_GROWTH) * boost


## 小兵出手间隔倍率（D3）：普通模式第 6 关起每关 -2.5%，最低 0.85×；困难模式与 Boss 保持 1.0×。
static func minion_cooldown_multiplier_for_level(level: int, difficulty: String = "simple") -> float:
	if difficulty == "hard" or level < MINION_COOLDOWN_START_LEVEL:
		return 1.0
	var steps: int = level - MINION_COOLDOWN_START_LEVEL + 1
	return maxf(MINION_COOLDOWN_FLOOR, 1.0 - MINION_COOLDOWN_STEP * float(steps))


## 所有关卡都改成“打完即结束”，不再有 2 分钟守点。
static func wave_duration_for_level(_level: int) -> float:
	return 0.0


static func is_endless_level(_level: int) -> bool:
	return false


## 10 关手工主题波次阵容表（M3.2）：让每关的兵种组合与节奏鲜明区分。
## 第 1 关渐进教学（W1 纯近战热身 → W2 引入正面盾守卫 → W3 引入远程与投弹），
## 其余关卡紧扣地形机关与章节小 Boss 特征。
const CURATED_WAVE_ROSTERS := {
	1: [
		["enemy_worker", "enemy_scout", "enemy_worker", "enemy_scout", "enemy_worker", "enemy_worker"],
		["enemy_worker", "enemy_guard", "enemy_scout", "enemy_worker", "enemy_guard", "enemy_scout"],
		["enemy_worker", "enemy_guard", "enemy_gunner", "enemy_scout", "enemy_mortar", "enemy_worker"],
	],
	2: [
		["enemy_worker", "enemy_guard", "enemy_gunner", "enemy_worker", "enemy_scout", "enemy_gunner", "enemy_worker"],
		["enemy_guard", "enemy_worker", "enemy_scout", "enemy_gunner", "enemy_mortar", "enemy_worker", "enemy_scout"],
		["enemy_guard", "enemy_worker", "enemy_gunner", "enemy_scout", "enemy_worker", "enemy_mortar", "enemy_worker"],
	],
	3: [
		["enemy_guard", "enemy_scout", "enemy_worker", "enemy_mortar", "enemy_scout", "enemy_worker", "enemy_gunner", "enemy_scout"],
		["enemy_scout", "enemy_mortar", "enemy_guard", "enemy_scout", "enemy_worker", "enemy_mortar", "enemy_scout", "enemy_gunner"],
		["enemy_guard", "enemy_worker", "enemy_mortar", "enemy_guard", "enemy_scout", "enemy_gunner", "enemy_mortar", "enemy_scout"],
	],
	4: [
		["enemy_guard", "enemy_scout", "enemy_worker", "enemy_scout", "enemy_worker", "enemy_gunner", "enemy_scout", "enemy_worker"],
		["enemy_scout", "enemy_guard", "enemy_scout", "enemy_worker", "enemy_gunner", "enemy_scout", "enemy_mortar", "enemy_guard"],
		["enemy_guard", "enemy_worker", "enemy_scout", "enemy_guard", "enemy_gunner", "enemy_scout", "enemy_worker", "enemy_mortar"],
	],
	5: [
		["enemy_guard", "enemy_scout", "enemy_gunner", "enemy_guard", "enemy_mortar", "enemy_worker", "enemy_scout", "enemy_gunner", "enemy_mortar"],
		["enemy_guard", "enemy_mortar", "enemy_scout", "enemy_guard", "enemy_gunner", "enemy_worker", "enemy_scout", "enemy_mortar", "enemy_gunner"],
		["enemy_guard", "enemy_scout", "enemy_gunner", "enemy_guard", "enemy_mortar", "enemy_scout", "enemy_guard", "enemy_gunner", "enemy_mortar"],
	],
	6: [
		["enemy_guard", "enemy_scout", "enemy_guard", "enemy_worker", "enemy_gunner", "enemy_guard", "enemy_scout", "enemy_mortar", "enemy_worker"],
		["enemy_guard", "enemy_guard", "enemy_scout", "enemy_mortar", "enemy_worker", "enemy_gunner", "enemy_guard", "enemy_scout", "enemy_mortar"],
		["enemy_guard", "enemy_scout", "enemy_guard", "enemy_gunner", "enemy_worker", "enemy_mortar", "enemy_guard", "enemy_scout", "enemy_gunner"],
	],
	7: [
		["enemy_guard", "enemy_scout", "enemy_gunner", "enemy_guard", "enemy_scout", "enemy_mortar", "enemy_worker", "enemy_scout", "enemy_gunner", "enemy_mortar"],
		["enemy_guard", "enemy_scout", "enemy_gunner", "enemy_guard", "enemy_mortar", "enemy_scout", "enemy_gunner", "enemy_guard", "enemy_worker", "enemy_scout"],
		["enemy_guard", "enemy_gunner", "enemy_guard", "enemy_scout", "enemy_mortar", "enemy_guard", "enemy_gunner", "enemy_scout", "enemy_mortar", "enemy_scout"],
	],
	8: [
		["enemy_gunner", "enemy_mortar", "enemy_scout", "enemy_gunner", "enemy_guard", "enemy_mortar", "enemy_gunner", "enemy_worker", "enemy_mortar", "enemy_scout"],
		["enemy_gunner", "enemy_guard", "enemy_mortar", "enemy_gunner", "enemy_scout", "enemy_mortar", "enemy_gunner", "enemy_guard", "enemy_mortar", "enemy_worker"],
		["enemy_gunner", "enemy_mortar", "enemy_guard", "enemy_gunner", "enemy_scout", "enemy_mortar", "enemy_gunner", "enemy_worker", "enemy_guard", "enemy_mortar"],
	],
	9: [
		["enemy_guard", "enemy_gunner", "enemy_mortar", "enemy_scout", "enemy_guard", "enemy_worker", "enemy_gunner", "enemy_mortar", "enemy_guard", "enemy_scout", "enemy_gunner"],
		["enemy_guard", "enemy_mortar", "enemy_gunner", "enemy_guard", "enemy_scout", "enemy_mortar", "enemy_gunner", "enemy_worker", "enemy_guard", "enemy_mortar", "enemy_scout"],
		["enemy_guard", "enemy_gunner", "enemy_mortar", "enemy_guard", "enemy_worker", "enemy_gunner", "enemy_scout", "enemy_mortar", "enemy_guard", "enemy_gunner", "enemy_worker"],
	],
}


## 生成一批小兵编排。优先使用本关本波的手工主题名单，否则退回通用轮换池。
static func minion_entries(count: int, seed: int, start_time: float = 0.0,
		boss_key: String = "", custom_keys: Array = []) -> Array:
	var entries: Array = []
	var first_minion_time := start_time
	if boss_key != "":
		entries.append({"t": start_time, "key": boss_key, "lane": -10.0, "offset": 24.0})
		first_minion_time += MINION_SPAWN_INTERVAL
	for index in range(maxi(0, count)):
		var key: String = String(custom_keys[index % custom_keys.size()]) \
			if not custom_keys.is_empty() \
			else String(MINION_WAVE_KEYS[(seed + index) % MINION_WAVE_KEYS.size()])
		var lane: float = MINION_WAVE_LANES[(seed + index) % MINION_WAVE_LANES.size()]
		var offset := float((index % 5) * 24 - 48)
		# 两边刷怪：约三分之一从左侧进场，其余从右侧。
		# 玩家始终留在中间应战，不会被迫一路向右追刷新点。
		var side := -1.0 if index % 3 == 2 else 1.0
		entries.append({
			"t": first_minion_time + float(index) * MINION_SPAWN_INTERVAL,
			"key": key,
			"lane": lane,
			"offset": offset,
			"side": side,
		})
	return entries


## 一波敌人的编排。数值全部来自总表，这里只写「什么时候、从哪条带、站哪"。
## 第 10 关是单波纯 Boss 战；第 1~9 关走各自手工主题三波阵容。
static func default_waves(boss_key: String = "", level: int = 1) -> Array:
	if level >= 10 and boss_key != "":
		return [minion_entries(0, 2, 0.0, boss_key)]
	var count := minion_count_for_level(level)
	var curated: Array = CURATED_WAVE_ROSTERS.get(clampi(level, 1, 9), [])
	var w0: Array = curated[0] if curated.size() > 0 else []
	var w1: Array = curated[1] if curated.size() > 1 else []
	var w2: Array = curated[2] if curated.size() > 2 else []
	return [
		minion_entries(count, 0, 0.0, "", w0),
		minion_entries(count, 1, 0.0, "", w1),
		minion_entries(count, 2, 0.0, boss_key, w2),
	]


## 6 关后的补怪批次：只包含普通小兵，不带 Boss。
static func endless_refill_entries(level: int, seed: int, start_time: float) -> Array:
	return minion_entries(minion_count_for_level(level), seed, start_time)


## 困难难度每波多两个（一个近战一个远程）。
static func hard_extras() -> Array:
	return [
		{"t": 2.6, "key": "enemy_worker", "lane": -14.0, "offset": -10.0, "side": 1.0},
		{"t": 4.2, "key": "enemy_gunner", "lane": -34.0, "offset": 0.0, "side": -1.0},
	]


## 只缩放普通小兵；Boss 的固定设计数值保持不变。
static func apply_minion_level_scale(spec: Dictionary, level: int, difficulty: String = "simple") -> Dictionary:
	var out := spec.duplicate(true)
	if String(out.get("tier", "")) != "minion":
		return out
	out["hp"] = maxi(1, int(round(
		float(out.get("hp", 1)) * minion_hp_multiplier_for_level(level, difficulty))))
	out["atk"] = maxi(0, int(round(
		float(out.get("atk", 0)) * minion_atk_multiplier_for_level(level, difficulty))))
	var cd_mult: float = minion_cooldown_multiplier_for_level(level, difficulty)
	if cd_mult < 1.0 and out.has("cooldown"):
		out["cooldown"] = maxf(0.4, float(out.get("cooldown", 1.5)) * cd_mult)
	return out


## 把一条编排条目补成完整的出场参数（数值来自总表）。
static func resolve(spec: Dictionary) -> Dictionary:
	var key := String(spec.get("key", "enemy_worker"))
	var out := unit(key)
	out["key"] = key
	for field in ["t", "lane", "offset", "scale", "side"]:
		if spec.has(field):
			out[field] = spec[field]
	return out


## 现行主线十关正式登场的 11 种编号机器人（按编号 12 -> 99 升序排列，供手帐编号图鉴使用）。
const CODEX_KEYS := [
	"enemy_scout",          # 12 号
	"enemy_worker",         # 27 号
	"enemy_guard",          # 41 号
	"enemy_gunner",         # 78 号
	"boss_lilliput_spider", # 84 号
	"enemy_mortar",         # 85 号
	"boss_v3_crystal",      # 87 号
	"boss_v3_foreman",      # 92 号
	"boss_v3_poplar",       # 95 号
	"boss_v3_surgeon",      # 97 号
	"boss99",               # 99 号
]


static func codex_keys() -> Array[String]:
	var list: Array[String] = []
	for key in CODEX_KEYS:
		list.append(String(key))
	return list


static func codex_count() -> int:
	return CODEX_KEYS.size()


## 给定已通关关卡号，推导该关主线必定登场过的图鉴单位（用于老存档无缝回填与通关保底记录）。
static func enemies_for_cleared_level(level_index: int) -> Array[String]:
	var found: Array[String] = []
	var b_key := boss_for_level(level_index)
	var wave_list := default_waves(b_key, level_index)
	for wave in wave_list:
		if not (wave is Array):
			continue
		for spec in wave:
			var k := String((spec as Dictionary).get("key", ""))
			if CODEX_KEYS.has(k) and not found.has(k):
				found.append(k)
	if b_key != "" and CODEX_KEYS.has(b_key) and not found.has(b_key):
		found.append(b_key)
	return found
