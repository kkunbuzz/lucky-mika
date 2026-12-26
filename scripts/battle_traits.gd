class_name LuckyBattleTraits
extends RefCounted
## 波间商店的词条卡池（docs/022 §2）。
#
# 卡覆盖四条决策轴：变强（伤害/攻速/击退）、续命（回血/血上限）、
# 场面（召唤）、**动作（T5 招式卡：解锁的是新招式，不是数值）**。
# 价格即点数，直接决定"买小的还是攒大的"。
#
# tier 只影响抽取权重：骰子掷得好 → 更容易出高价强卡（tier 3）。
# 招式卡放 TIER_RICH 是刻意的（决策 D6）：打得好的人才拿得到新招式。

const TIER_CHEAP := 1
const TIER_MID := 2
const TIER_RICH := 3

const FORM_SHARED := "shared"
const FORM_MELEE := "melee"

## 按难度分级的构筑上限：普通模式 12 槽 5★（爽快买卡），困难模式 10 槽 4★（紧凑构筑）。
const MAX_CORE_SLOTS_SIMPLE := 12
const MAX_TRAIT_STARS_SIMPLE := 5
const MAX_CORE_SLOTS_HARD := 10
const MAX_TRAIT_STARS_HARD := 4
const MAX_CORE_SLOTS := MAX_CORE_SLOTS_SIMPLE
const MAX_TRAIT_STARS := MAX_TRAIT_STARS_SIMPLE
const CONSUMABLE_IDS := ["heal", "wave_shield_tonic", "summon_dog", "summon_shark", "summon_cat"]

const ARCHETYPES := {
	"lucky": {
		"name": "幸运赌徒",
		"short": "幸运",
		"color": "#f3c220",
		"bonus_2": "2件：暴击额外 +1 连击，波末幸运保底 +10",
		"bonus_3": "3件：暴击倍率 +35%，幸运六点保底 ≥3 点",
	},
	"aerial": {
		"name": "浮空连斩",
		"short": "空连",
		"color": "#6ae1cc",
		"bonus_2": "2件：对浮空目标伤害 +25%",
		"bonus_3": "3件：空中命中缩减重击与火球冷却 1.2 秒",
	},
	"brawler": {
		"name": "撞击保龄",
		"short": "撞击",
		"color": "#e07a5f",
		"bonus_2": "2件：攻击力 +15%，强击附带破防效果",
		"bonus_3": "3件：撞击多米诺传递 95% 冲击并引发连锁震荡",
	},
	"guardian": {
		"name": "守护协战",
		"short": "守护",
		"color": "#81b29a",
		"bonus_2": "2件：所有护盾量与护盾上限 +30%",
		"bonus_3": "3件：20 连击或完美闪避免费呼唤助战伙伴（14 秒冷却）",
	},
	"supply": {
		"name": "即时补给",
		"short": "补给",
		"color": "#9ca89e",
		"bonus_2": "一次性生效，不占用核心构筑槽",
		"bonus_3": "",
	},
}

const CORE_ARCHETYPE_ORDER := ["lucky", "aerial", "brawler", "guardian"]

const POOL := [
	{
		"pool": FORM_SHARED,
		"archetype": "aerial",
		"id": "move_speed",
		"name": "移动速度 +8%",
		"price": 3,
		"tier": TIER_MID,
		"desc": "跑得更快：换带、拉开距离、追上去都更利索。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "aerial",
		"id": "dash_cooldown",
		"name": "翻滚冷却 -12%",
		"price": 3,
		"tier": TIER_MID,
		"desc": "翻滚更频繁。无敌帧是活下去的主要手段。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "guardian",
		"id": "max_hp",
		"name": "最大生命 +12",
		"price": 3,
		"tier": TIER_MID,
		"desc": "生命上限 +12，并立刻补上这部分血。",
		"repeat_after_unique": 6,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "supply",
		"id": "heal",
		"name": "立即回复 40 生命",
		"price": 3,
		"tier": TIER_MID,
		"desc": "立刻回 40 点血（即时补给，不占核心构筑槽）。",
		"repeat_after_unique": 6,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "supply",
		"id": "wave_shield_tonic",
		"name": "糖霜护盾",
		"price": 3,
		"tier": TIER_CHEAP,
		"desc": "立刻获得 25 点护盾带入下一波（即时补给，不占核心构筑槽）。",
		"repeat_after_unique": 6,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "guardian",
		"id": "dash_shield",
		"name": "翻滚护盾",
		"price": 4,
		"tier": TIER_MID,
		"desc": "翻滚时获得 8 护盾，上限 8。每升 1★：护盾 +3。",
	},
	{
		"pool": FORM_SHARED,
		"archetype": "supply",
		"id": "summon_dog",
		"name": "召唤哈士奇（持续本波）",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "即时召唤助战至本波结束（不占核心槽）：翻滚、蓄力、小白猫护盾刷新冷却 -20%。",
		"repeat_after_unique": 6,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "supply",
		"id": "summon_shark",
		"name": "召唤鲨鲨（持续本波）",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "即时召唤助战至本波结束（不占核心槽）：连招与出伤速度 +20%、击退 +40%。",
		"repeat_after_unique": 6,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "supply",
		"id": "summon_cat",
		"name": "召唤小白猫（持续本波）",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "即时召唤助战至本波结束（不占核心槽）：每 8 秒获得 20 护盾，持续 6 秒。",
		"repeat_after_unique": 6,
	},
	# ── T5 招式卡：验证"解锁新招式比数值 +10% 更爽"这个假设 ──────────
	{
		"pool": FORM_MELEE,
		"archetype": "aerial",
		"id": "aerial_followup",
		"name": "浮空追击",
		"price": 5,
		"tier": TIER_MID,
		"desc": "空中追击技伤害 +30%，可追打浮空目标或 Boss。每升 1★：+10%。",
	},
	{
		"pool": FORM_MELEE,
		"archetype": "aerial",
		"id": "dash_attack",
		"name": "冲刺斩",
		"price": 9,
		"tier": TIER_RICH,
		"desc": "翻滚中按 J / 左键 释放位移斩击，伤害 ×1.4。每升 1★：+0.12。",
	},
	{
		"pool": FORM_MELEE,
		"archetype": "guardian",
		"id": "charge_shot",
		"name": "蓄能增幅",
		"price": 9,
		"tier": TIER_RICH,
		"desc": "蓄力降至 0.75 秒、伤害 ×3.5（Boss 0.6×）。每升 1★：+0.3/-0.04秒。",
	},
	{
		"pool": FORM_MELEE,
		"archetype": "brawler",
		"id": "melee_damage",
		"name": "斩击伤害 +1",
		"price": 3,
		"tier": TIER_CHEAP,
		"desc": "每一段都 +1。最稳的近战底子。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "brawler",
		"id": "melee_reach",
		"name": "攻击范围 +9px",
		"price": 3,
		"tier": TIER_MID,
		"desc": "判定盒往前多伸 9px，贴脸更容易挥到。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "brawler",
		"id": "melee_knockback",
		"name": "击退 +22%",
		"price": 3,
		"tier": TIER_MID,
		"desc": "把怪推得更远：打完三段，人和怪都退了。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "aerial",
		"id": "melee_speed",
		"name": "连段攻速 +7%",
		"price": 4,
		"tier": TIER_MID,
		"desc": "三段之间的间隔缩短，连招更顺。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "guardian",
		"id": "lifesteal",
		"name": "命中回复 2 生命",
		"price": 4,
		"tier": TIER_MID,
		"desc": "挥中回 2 血（1.6 秒冷却）。每升 1★：回血 +1、冷却缩短。",
	},
	{
		"pool": FORM_MELEE,
		"archetype": "aerial",
		"id": "dash_slash_power",
		"name": "冲刺斩伤害 +35%",
		"price": 4,
		"tier": TIER_MID,
		"desc": "需先有「冲刺斩」。躲完反打那一下更疼。",
		"requires": ["dash_attack"],
		"repeat_after_unique": 10,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "brawler",
		"id": "heavy_damage",
		"name": "重击伤害 +20%",
		"price": 4,
		"tier": TIER_MID,
		"desc": "RB / L / 右键 的独立重击更疼。慢，但值得等。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "lucky",
		"id": "melee_crit",
		"name": "近战暴击率 +12%",
		"price": 4,
		"tier": TIER_MID,
		"desc": "所有近战命中都有机会暴击，重击同样吃加成。",
		"repeat_after_unique": 10,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "lucky",
		"id": "crit_damage",
		"name": "暴击伤害 +30%",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "需有暴击率才稳定发挥。把金色数字再推高一档。",
		"requires": ["melee_crit"],
		"repeat_after_unique": 10,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "brawler",
		"id": "cleave",
		"name": "扇形斩",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "判定盒加宽，一段能扫到 2~3 只。每升 1★：纵深再扩 15%。",
	},
	{
		"pool": FORM_MELEE,
		"archetype": "brawler",
		"id": "combo_finisher",
		"name": "三段终结 +30%",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "第三段伤害 ×1.3，最后一击更值钱。每升 1★：倍率 +0.12。",
	},
	{
		"pool": FORM_MELEE,
		"archetype": "guardian",
		"id": "kill_shield",
		"name": "击杀护盾",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "每击杀 +10 护盾，上限 45。每升 1★：+2 盾、上限 +10。",
	},
	{
		"pool": FORM_MELEE,
		"archetype": "brawler",
		"id": "domino_blast",
		"name": "撞击爆裂",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "踹飞敌人相撞触发 110px 冲击波。每升 1★：半径 +10px。",
	},
	{
		"pool": FORM_SHARED,
		"archetype": "lucky",
		"id": "fireball_ricochet",
		"name": "火球折跃",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "火球在 340px 内折跃至多 2 敌。升星加范围，★3/★5 多弹 1 敌。",
	},
	{
		"pool": FORM_SHARED,
		"archetype": "lucky",
		"id": "dodge_reset_heavy",
		"name": "闪避反击",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "完美闪避清零重击冷却。每升 1★：3 秒内下记重击 +15%。",
	},
	{
		"pool": FORM_MELEE,
		"archetype": "aerial",
		"id": "air_slam_wave",
		"name": "坠击震波",
		"price": 4,
		"tier": TIER_MID,
		"desc": "空中下劈与 A5 砸地引发挑空震波。每升 1★：范围+12、伤+10%。",
	},
	# ── M2.2 幸运战斗词条：让"幸运骰子"直接参与实时战斗 ─────────────
	{
		"pool": FORM_MELEE,
		"archetype": "lucky",
		"id": "lucky_six",
		"name": "幸运六点",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "每 6 击掷骰追加伤害，6 点大爆发 +2 连击。升星减少所需命中数。",
	},
	{
		"pool": FORM_SHARED,
		"archetype": "lucky",
		"id": "dodge_luck_drop",
		"name": "赌运翻滚",
		"price": 4,
		"tier": TIER_MID,
		"desc": "擦弹或完美闪避掉小骰，回 8 血减 2 秒冷却。每升 1★：+3血/+0.5秒。",
	},
	{
		"pool": FORM_MELEE,
		"archetype": "lucky",
		"id": "stance_flush",
		"name": "顺子切姿",
		"price": 5,
		"tier": TIER_RICH,
		"desc": "主动切姿首击必暴并带 85px 余波（2.5 秒冷却）。每升 1★：减冷、范围+8。",
	},
	# ── 扩充构筑新卡（自由购卡长线爽感，补齐火球 / 蓄力 / 宠物 / 防御 / 连击）──
	{
		"pool": FORM_SHARED,
		"archetype": "lucky",
		"id": "fireball_power",
		"name": "炽热火球",
		"price": 3,
		"tier": TIER_MID,
		"desc": "E 投掷火球伤害 +25%、冷却 -10%。远程点杀与补刀更顺手。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "guardian",
		"id": "charge_power",
		"name": "聚能核心",
		"price": 4,
		"tier": TIER_MID,
		"desc": "R 蓄力冲击伤害 +25%、蓄力速度 +12%。把蓄力打造成清场王牌。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "guardian",
		"id": "armor_plating",
		"name": "软垫护甲",
		"price": 4,
		"tier": TIER_MID,
		"desc": "每次受击伤害 -1（最低受 1 点伤害）。硬刚与容错都更安心。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "guardian",
		"id": "pet_bond",
		"name": "伙伴羁绊",
		"price": 4,
		"tier": TIER_MID,
		"desc": "召唤伙伴（哈士奇/鲨鲨）攻击伤害 +30%，全体伙伴移速 +15%。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "aerial",
		"id": "air_mastery",
		"name": "滞空轻羽",
		"price": 3,
		"tier": TIER_MID,
		"desc": "空中招式与对浮空目标伤害 +18%。挑空连段越打越痛。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_MELEE,
		"archetype": "brawler",
		"id": "combo_surge",
		"name": "越战越勇",
		"price": 4,
		"tier": TIER_MID,
		"desc": "每 10 连击近战伤害 +4%（每星最高 +16%）。保持连段输出暴涨。",
		"repeat_after_unique": 8,
	},
	{
		"pool": FORM_SHARED,
		"archetype": "lucky",
		"id": "lucky_hand",
		"name": "幸运加注",
		"price": 4,
		"tier": TIER_MID,
		"desc": "波末结算幸运值保底 +8，更容易滚出优势骰与高价强卡。",
		"repeat_after_unique": 8,
	},
]


static func pool() -> Array:
	return POOL.duplicate(true)


## 当前为纯近战卡池，所有卡都进入同一个候选集合。
static func get_pool() -> Array:
	return pool()


static func card_by_id(card_id: String) -> Dictionary:
	for card in POOL:
		if String(card.get("id", "")) == card_id:
			return card.duplicate(true)
	return {}


## 掷骰质量：0（手气差）~ 1（手气好）。决定高价卡的出率。
static func roll_quality(points: int, best_points: int = 24) -> float:
	return clampf(float(points) / float(maxi(1, best_points)), 0.0, 1.0)


## 可以重复出现的卡：所有 33 张核心卡均可升星叠加，5 张补给/召唤可重复购买。
## 后期卡池被买空时，商店只从这些卡里补位，保证永远不会出现空卡槽。
const REPEATABLE_IDS := [
	"melee_damage", "max_hp", "heal", "wave_shield_tonic",
	"move_speed", "dash_cooldown", "melee_reach", "melee_knockback",
	"melee_speed", "dash_slash_power", "heavy_damage", "melee_crit", "crit_damage",
	"fireball_power", "charge_power", "armor_plating", "pet_bond",
	"air_mastery", "combo_surge", "lucky_hand",
	"dash_shield", "kill_shield", "lifesteal", "combo_finisher", "dash_attack",
	"aerial_followup", "dodge_luck_drop", "stance_flush", "lucky_six", "charge_shot",
	"cleave", "domino_blast", "air_slam_wave", "fireball_ricochet", "dodge_reset_heavy",
	"summon_dog", "summon_shark", "summon_cat",
]

## 15 张原唯一机制卡的星级成长表（单一事实源，★1 严格沿用原数值，仅 ★2+ 叠加）。
const STAR_SCALING := {
	"dash_shield": {"base": 8, "step": 3, "cap_base": 8, "cap_step": 3},
	"kill_shield": {"base": 10, "step": 2, "cap_base": 45, "cap_step": 10},
	"lifesteal": {"base": 2, "step": 1, "cd_base": 1.60, "cd_mult": 0.92},
	"combo_finisher": {"base": 1.30, "step": 0.12},
	"dash_attack": {"base": 1.40, "step": 0.12},
	"aerial_followup": {"base": 1.30, "step": 0.10},
	"dodge_luck_drop": {"heal_base": 8, "heal_step": 3, "cd_base": 2.0, "cd_step": 0.5},
	"stance_flush": {"cd_base": 2.50, "cd_mult": 0.88, "radius_base": 85.0, "radius_step": 8.0},
	"lucky_six": {"hits_base": 6, "hits_min": 4},
	"charge_shot": {"mult_base": 3.50, "mult_step": 0.30, "time_base": 0.75, "time_step": -0.04, "time_min": 0.45},
	"cleave": {"base": 58.0, "step_ratio": 0.15},
	"domino_blast": {"base": 110.0, "step": 10.0, "stacked_bonus": 45.0},
	"air_slam_wave": {"radius_base": 155.0, "radius_step": 12.0, "dmg_mult_base": 1.0, "dmg_mult_step": 0.10},
	"fireball_ricochet": {"targets_base": 2, "range_base": 340.0, "range_step": 20.0},
	"dodge_reset_heavy": {"buff_duration": 3.0, "dmg_step": 0.15},
}


static func dash_shield_values(stars: int) -> Dictionary:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["dash_shield"]
	return {
		"amount": int(cfg["base"]) + int(cfg["step"]) * (n - 1),
		"cap": int(cfg["cap_base"]) + int(cfg["cap_step"]) * (n - 1),
	}


static func kill_shield_values(stars: int) -> Dictionary:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["kill_shield"]
	return {
		"amount": int(cfg["base"]) + int(cfg["step"]) * (n - 1),
		"cap": int(cfg["cap_base"]) + int(cfg["cap_step"]) * (n - 1),
	}


static func lifesteal_values(stars: int) -> Dictionary:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["lifesteal"]
	return {
		"heal": int(cfg["base"]) + int(cfg["step"]) * (n - 1),
		"interval": float(cfg["cd_base"]) * pow(float(cfg["cd_mult"]), float(n - 1)),
	}


static func combo_finisher_mult(stars: int) -> float:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["combo_finisher"]
	return float(cfg["base"]) + float(cfg["step"]) * float(n - 1)


static func dash_attack_mult(stars: int) -> float:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["dash_attack"]
	return float(cfg["base"]) + float(cfg["step"]) * float(n - 1)


static func dash_attack_star_ratio(stars: int) -> float:
	var cfg: Dictionary = STAR_SCALING["dash_attack"]
	return dash_attack_mult(stars) / float(cfg["base"])


static func aerial_followup_mult(stars: int) -> float:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["aerial_followup"]
	return float(cfg["base"]) + float(cfg["step"]) * float(n - 1)


static func dodge_luck_drop_values(stars: int) -> Dictionary:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["dodge_luck_drop"]
	return {
		"heal": int(cfg["heal_base"]) + int(cfg["heal_step"]) * (n - 1),
		"cd_reduce": float(cfg["cd_base"]) + float(cfg["cd_step"]) * float(n - 1),
	}


static func stance_flush_values(stars: int) -> Dictionary:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["stance_flush"]
	return {
		"cooldown": float(cfg["cd_base"]) * pow(float(cfg["cd_mult"]), float(n - 1)),
		"radius": float(cfg["radius_base"]) + float(cfg["radius_step"]) * float(n - 1),
	}


static func lucky_six_hits_required(stars: int) -> int:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["lucky_six"]
	return maxi(int(cfg["hits_min"]), int(cfg["hits_base"]) - int(n / 2))


static func charge_shot_values(stars: int) -> Dictionary:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["charge_shot"]
	return {
		"mult": float(cfg["mult_base"]) + float(cfg["mult_step"]) * float(n - 1),
		"charge_time": maxf(float(cfg["time_min"]), float(cfg["time_base"]) + float(cfg["time_step"]) * float(n - 1)),
	}


static func cleave_depth_bonus(stars: int) -> float:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["cleave"]
	return float(cfg["base"]) * (1.0 + float(cfg["step_ratio"]) * float(n - 1))


static func domino_blast_radius(stars: int, stacked_with_brawler3: bool = false) -> float:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["domino_blast"]
	var r: float = float(cfg["base"]) + float(cfg["step"]) * float(n - 1)
	if stacked_with_brawler3:
		r += float(cfg["stacked_bonus"])
	return r


static func air_slam_wave_values(stars: int) -> Dictionary:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["air_slam_wave"]
	return {
		"radius": float(cfg["radius_base"]) + float(cfg["radius_step"]) * float(n - 1),
		"dmg_mult": float(cfg["dmg_mult_base"]) + float(cfg["dmg_mult_step"]) * float(n - 1),
	}


static func fireball_ricochet_values(stars: int) -> Dictionary:
	var n: int = maxi(1, stars)
	var cfg: Dictionary = STAR_SCALING["fireball_ricochet"]
	var extra_targets: int = int(cfg["targets_base"]) + (1 if n >= 3 else 0) + (1 if n >= 5 else 0)
	var bounce_range: float = float(cfg["range_base"]) + float(cfg["range_step"]) * float(n - 1)
	return {
		"extra_targets": extra_targets,
		"range": bounce_range,
	}


static func dodge_reset_heavy_buff_duration() -> float:
	return float(STAR_SCALING["dodge_reset_heavy"]["buff_duration"])


static func dodge_reset_heavy_damage_mult(stars: int) -> float:
	var n: int = maxi(1, stars)
	return 1.0 + float(STAR_SCALING["dodge_reset_heavy"]["dmg_step"]) * float(n - 1)

## 重复卡开放节奏：拥有 6 种不同卡后保留 1 个重复位，12 种后保留 2 个。
const REPEAT_FIRST_SLOT_UNIQUE := 6
const REPEAT_SECOND_SLOT_UNIQUE := 12


static func is_repeatable(card_id: String) -> bool:
	return REPEATABLE_IDS.has(card_id)


static func is_consumable(card_id: String) -> bool:
	return CONSUMABLE_IDS.has(card_id)


static func is_core_card(card_id: String) -> bool:
	if card_id == "" or is_consumable(card_id):
		return false
	var card := card_by_id(card_id)
	return not card.is_empty() and String(card.get("archetype", "supply")) != "supply"


static func archetype_of(card_id: String) -> String:
	for card in POOL:
		if String(card.get("id", "")) == card_id:
			return String(card.get("archetype", "supply"))
	return "supply"


static func archetype_info(arch_id: String) -> Dictionary:
	return ARCHETYPES.get(arch_id, ARCHETYPES["supply"])


## 统计核心词条计数（自动忽略一次性回血/召唤补给）。
static func core_trait_counts(owned: Array) -> Dictionary:
	var counts: Dictionary = {}
	for value in owned:
		var cid := String(value)
		if is_consumable(cid):
			continue
		counts[cid] = int(counts.get(cid, 0)) + 1
	return counts


static func unique_core_count(owned: Array) -> int:
	return core_trait_counts(owned).size()


static func max_core_slots_for(difficulty: String = "simple") -> int:
	return MAX_CORE_SLOTS_HARD if difficulty == "hard" else MAX_CORE_SLOTS_SIMPLE


static func max_trait_stars_for(difficulty: String = "simple") -> int:
	return MAX_TRAIT_STARS_HARD if difficulty == "hard" else MAX_TRAIT_STARS_SIMPLE


static func star_rank(card_id: String, owned: Array, difficulty: String = "simple") -> int:
	if is_consumable(card_id):
		return 0
	var count := 0
	for value in owned:
		if String(value) == card_id:
			count += 1
	return clampi(count, 0, max_trait_stars_for(difficulty))


## 按 4 大流派统计当前构筑里已拥有的不同核心词条数。
static func synergy_counts(owned: Array) -> Dictionary:
	var counts: Dictionary = {"lucky": 0, "aerial": 0, "brawler": 0, "guardian": 0}
	var unique_core := core_trait_counts(owned)
	for cid in unique_core.keys():
		var arch := archetype_of(String(cid))
		if counts.has(arch):
			counts[arch] = int(counts[arch]) + 1
	return counts


## 返回已激活的流派共鸣等级（2 件=2，3 件及以上=3；未满 2 件不列入）。
static func active_synergies(owned: Array) -> Dictionary:
	var counts := synergy_counts(owned)
	var active: Dictionary = {}
	for arch in CORE_ARCHETYPE_ORDER:
		var n := int(counts.get(arch, 0))
		if n >= 3:
			active[arch] = 3
		elif n >= 2:
			active[arch] = 2
	return active


static func synergy_levels(owned: Array) -> Dictionary:
	return active_synergies(owned)


static func unique_owned_count(owned: Array) -> int:
	var ids := {}
	for value in owned:
		ids[String(value)] = true
	return ids.size()


## 前置卡未拥有时，依赖卡不进入候选池；结算层仍允许旧存档保留已购的潜在增益。
static func requirements_met(card: Dictionary, owned: Array) -> bool:
	for required_id in card.get("requires", []):
		if not owned.has(String(required_id)):
			return false
	return true


static func repeat_ready(card: Dictionary, owned: Array) -> bool:
	var card_id := String(card.get("id", ""))
	if not is_repeatable(card_id) or not owned.has(card_id):
		return false
	var repeat_after := maxi(0, int(card.get("repeat_after_unique", REPEAT_FIRST_SLOT_UNIQUE)))
	return unique_owned_count(owned) >= repeat_after


static func repeat_slot_count(owned: Array, count: int) -> int:
	var unique_count := unique_owned_count(owned)
	if unique_count >= REPEAT_SECOND_SLOT_UNIQUE:
		return mini(2, count)
	if unique_count >= REPEAT_FIRST_SLOT_UNIQUE:
		return mini(1, count)
	return 0


##
## 抽 count 张卡。quality 越高，越容易抽到 tier 高的强卡；
## 前期优先新卡；构筑达到阈值后保留重复卡位，形成可预期的叠层成长。
## 前置未满足的依赖卡不会提前占格；任何情况下都保证批次内不重复 ID。
static func pick_cards(owned: Array, count: int, quality: float) -> Array:
	var candidates: Array = []
	var ready_repeats: Array = []
	var fallback_repeats: Array = []
	for card in get_pool():
		if not requirements_met(card, owned):
			continue
		var card_id := String(card.get("id", ""))
		if not owned.has(card_id):
			candidates.append(card)
		elif is_repeatable(card_id):
			fallback_repeats.append(card)
			if repeat_ready(card, owned):
				ready_repeats.append(card)
	var repeat_slots := repeat_slot_count(owned, count)
	var picked := _weighted_pick(candidates, count - repeat_slots, quality)
	var shown := {}
	for card in picked:
		shown[String(card.get("id", ""))] = true
	picked.append_array(_pick_unshown(ready_repeats, shown,
		mini(repeat_slots, count - picked.size()), quality))
	# 重复位凑不齐时继续给新卡，避免为了凑重复而塞入未开放卡。
	picked.append_array(_pick_unshown(candidates, shown, count - picked.size(), quality))
	# 只剩重复卡时再用兜底池补满，保证商店永远有三格。
	picked.append_array(_pick_unshown(fallback_repeats, shown, count - picked.size(), quality))
	return picked


## 正式波间商店抽卡（按难度分级上限：普通 12 槽 5★ / 困难 10 槽 4★）：
## 1) 未满核心槽时，优先新核心词条并小幅偏向已起手流派，单批最多出现 1 张补给卡且排在右侧；
## 2) 满核心槽后锁定构筑边界，优先发已持有核心卡的升星升级与 1 张可替换新核心 + 补给兜底。
static func pick_shop_cards(owned: Array, count: int, quality: float, difficulty: String = "simple") -> Array:
	var max_slots := max_core_slots_for(difficulty)
	var max_stars := max_trait_stars_for(difficulty)
	var core_counts := core_trait_counts(owned)
	var core_full := core_counts.size() >= max_slots
	var arch_counts := synergy_counts(owned)
	var new_core: Array = []
	var upgrade_core: Array = []
	var supplies: Array = []
	var fallback_core: Array = []
	for card in get_pool():
		if not requirements_met(card, owned):
			continue
		var card_id := String(card.get("id", ""))
		if is_consumable(card_id):
			supplies.append(card)
			continue
		var stars := int(core_counts.get(card_id, 0))
		if stars <= 0:
			# 满槽后仍保留未持有核心候选，确保玩家有机会触发满槽替换弹窗。
			new_core.append(card)
		elif is_repeatable(card_id) and stars < max_stars:
			# 已满星或不可重复核心不再进入升星/兜底池，防止溢出刷出超星级卡。
			upgrade_core.append(card)
			fallback_core.append(card)

	var picked: Array = []
	var shown := {}
	if core_full:
		# 满核心槽结构固定为：升级卡（0~2 张）+ 至多 1 张替换卡 + 补给卡补满剩余槽位；
		# 不再用新核心兜底填满空位，避免满构筑后期出现满屏替换卡。
		var replace_slots := 1 if (count >= 2 and not new_core.is_empty()) else 0
		var up_slots := mini(2, maxi(0, count - replace_slots))
		picked.append_array(_pick_unshown_synergy(upgrade_core, shown, up_slots, quality, arch_counts))
		if replace_slots > 0 and picked.size() < count:
			picked.append_array(_pick_unshown_synergy(new_core, shown, replace_slots, quality, arch_counts))
		if picked.size() < count:
			picked.append_array(_pick_unshown(supplies, shown, count - picked.size(), quality))
		if picked.size() < count:
			picked.append_array(_pick_unshown_synergy(upgrade_core, shown, count - picked.size(), quality, arch_counts))
		if picked.size() < count:
			picked.append_array(_pick_unshown(fallback_core, shown, count - picked.size(), quality))
		return picked

	# 核心未满：3 槽至少保证前 2 槽为核心词条，允许至多 1 张补给卡出现在最右侧。
	var repeat_slots := mini(1, count) if core_counts.size() >= 4 and not upgrade_core.is_empty() else 0
	var supply_slot := 1 if (count >= 3 and randf() < 0.35 and not supplies.is_empty()) else 0
	var new_slots := maxi(0, count - repeat_slots - supply_slot)
	picked.append_array(_pick_unshown_synergy(new_core, shown, new_slots, quality, arch_counts))
	if repeat_slots > 0:
		picked.append_array(_pick_unshown_synergy(upgrade_core, shown, repeat_slots, quality, arch_counts))
	if picked.size() < count - supply_slot:
		picked.append_array(_pick_unshown_synergy(new_core, shown, (count - supply_slot) - picked.size(), quality, arch_counts))
	if supply_slot > 0 and picked.size() < count:
		picked.append_array(_pick_unshown(supplies, shown, 1, quality))
	picked.append_array(_pick_unshown_synergy(new_core, shown, count - picked.size(), quality, arch_counts))
	picked.append_array(_pick_unshown_synergy(upgrade_core, shown, count - picked.size(), quality, arch_counts))
	picked.append_array(_pick_unshown(fallback_core, shown, count - picked.size(), quality))
	picked.append_array(_pick_unshown(supplies, shown, count - picked.size(), quality))
	return picked


static func _pick_unshown_synergy(source: Array, shown: Dictionary, count: int,
		quality: float, arch_counts: Dictionary) -> Array:
	if count <= 0:
		return []
	var candidates: Array = []
	for card in source:
		if not shown.has(String(card.get("id", ""))):
			candidates.append(card)
	var picked: Array = []
	var pool_cards := candidates.duplicate()
	var guard := 0
	while picked.size() < count and pool_cards.size() > 0 and guard < 200:
		guard += 1
		var total_weight := 0.0
		for card in pool_cards:
			total_weight += _synergy_weight(card, quality, arch_counts)
		if total_weight <= 0.0:
			break
		var roll := randf() * total_weight
		var chosen_index := -1
		for index in range(pool_cards.size()):
			roll -= _synergy_weight(pool_cards[index], quality, arch_counts)
			if roll <= 0.0:
				chosen_index = index
				break
		if chosen_index < 0:
			chosen_index = pool_cards.size() - 1
		var chosen: Dictionary = pool_cards[chosen_index].duplicate(true)
		picked.append(chosen)
		shown[String(chosen.get("id", ""))] = true
		pool_cards.remove_at(chosen_index)
	return picked


static func _synergy_weight(card: Dictionary, quality: float, arch_counts: Dictionary) -> float:
	var base := _weight(card, quality)
	var arch := String(card.get("archetype", "supply"))
	var owned_in_arch := int(arch_counts.get(arch, 0))
	if owned_in_arch == 1 or owned_in_arch == 2:
		return base * 1.40
	return base


static func _pick_unshown(source: Array, shown: Dictionary, count: int, quality: float) -> Array:
	if count <= 0:
		return []
	var candidates: Array = []
	for card in source:
		if not shown.has(String(card.get("id", ""))):
			candidates.append(card)
	var picked := _weighted_pick(candidates, count, quality)
	for card in picked:
		shown[String(card.get("id", ""))] = true
	return picked


## 按权重从 candidates 里不放回地抽 count 张。
static func _weighted_pick(candidates: Array, count: int, quality: float) -> Array:
	var picked: Array = []
	var pool_cards := candidates.duplicate()
	var guard := 0
	while picked.size() < count and pool_cards.size() > 0 and guard < 200:
		guard += 1
		var total_weight := 0.0
		for card in pool_cards:
			total_weight += _weight(card, quality)
		if total_weight <= 0.0:
			break
		var roll := randf() * total_weight
		var chosen_index := -1
		for index in range(pool_cards.size()):
			roll -= _weight(pool_cards[index], quality)
			if roll <= 0.0:
				chosen_index = index
				break
		if chosen_index < 0:
			chosen_index = pool_cards.size() - 1
		picked.append(pool_cards[chosen_index].duplicate(true))
		pool_cards.remove_at(chosen_index)
	return picked


static func _weight(card: Dictionary, quality: float) -> float:
	match int(card.get("tier", TIER_CHEAP)):
		TIER_RICH:
			return 0.15 + quality * 2.0
		TIER_MID:
			return 0.55 + quality * 1.3
		_:
			return 1.0 + quality * 0.4
