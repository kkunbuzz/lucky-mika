class_name LuckyAchievements
extends RefCounted
## 成就印章总表（12 枚手帐印章：战斗 4 / 收集 4 / 挑战 4）。
#
# 保留初版 4 个核心成就 id（first_clear / untouched / hard_clear / swift）完全兼容旧存档与既有单测，
# 扩充连击、幸运、伙伴、词条构筑、编号图鉴、木桩热身与剧情里程碑印章。

const LIST := [
	# ── 战斗印章（4 枚）──────────────────────────────────────────────
	{
		"id": "first_clear",
		"group": "combat",
		"name": "初战告捷",
		"desc": "第一次清空战场。",
	},
	{
		"id": "combo_30",
		"group": "combat",
		"name": "拳风不断",
		"desc": "单场战斗最高连击达到 30。",
	},
	{
		"id": "lucky_80",
		"group": "combat",
		"name": "吉星高照",
		"desc": "单波幸运结算达到 80 点。",
	},
	{
		"id": "allies_ready",
		"group": "combat",
		"name": "热闹客厅",
		"desc": "累计召唤过鲨鲨、哈士奇与小白猫各 1 次，请它们一起住进客厅。",
	},
	# ── 收集与技巧（4 枚）────────────────────────────────────────────
	{
		"id": "untouched",
		"group": "collection",
		"name": "毫发无伤",
		"desc": "整场战斗没有掉一滴血。",
	},
	{
		"id": "trait_collector",
		"group": "collection",
		"name": "手帐贴满",
		"desc": "单轮冒险持有 6 张以上词条卡。",
	},
	{
		"id": "codex_observer",
		"group": "collection",
		"name": "编号观测者",
		"desc": "在编号图鉴中记录 8 种以上机器人。",
	},
	{
		"id": "training_master",
		"group": "collection",
		"name": "热身完毕",
		"desc": "完成客厅木桩全部 5 项出招签注。",
	},
	# ── 挑战与终局（4 枚）────────────────────────────────────────────
	{
		"id": "hard_clear",
		"group": "challenge",
		"name": "挑战者",
		"desc": "用困难难度清空战场。",
	},
	{
		"id": "swift",
		"group": "challenge",
		"name": "速战速决",
		"desc": "45 秒内清空战场。",
	},
	{
		"id": "clockwork_border",
		"group": "challenge",
		"name": "旧代码边境",
		"desc": "通关第 5 关发条天空城。",
	},
	{
		"id": "dawn_0612",
		"group": "challenge",
		"name": "早安，新京城",
		"desc": "通关第 10 关，迎来 06:12 的初晴。",
		"locked_desc": "完成最终黎明结局后解锁。",
	},
]


static func all() -> Array:
	return LIST.duplicate(true)


static func count() -> int:
	return LIST.size()


static func by_id(achievement_id: String) -> Dictionary:
	for item in LIST:
		if String(item.get("id", "")) == achievement_id:
			return item.duplicate(true)
	return {}


static func display_desc(item: Dictionary, is_unlocked: bool) -> String:
	if not is_unlocked and item.has("locked_desc"):
		return String(item.get("locked_desc", ""))
	return String(item.get("desc", ""))


## 根据战斗结算或局外成长上下文判断新解锁哪些成就。返回新解锁的 id 列表。
static func evaluate(context: Dictionary, already_unlocked: Array) -> Array:
	var candidates: Array[String] = []
	var won := bool(context.get("won", false))

	if won:
		candidates.append("first_clear")
		if String(context.get("difficulty", "easy")) == "hard":
			candidates.append("hard_clear")
		if int(context.get("damage_taken", 1)) <= 0:
			candidates.append("untouched")
		if float(context.get("duration", 999.0)) <= 45.0:
			candidates.append("swift")
		if int(context.get("max_combo", 0)) >= 30:
			candidates.append("combo_30")
		if int(context.get("max_luck", 0)) >= 80:
			candidates.append("lucky_80")
		var level_idx := int(context.get("level", 0))
		var cleared_arr: Array = context.get("cleared_levels", []) if context.get("cleared_levels") is Array else []
		if level_idx == 5 or cleared_arr.has(5):
			candidates.append("clockwork_border")
		if level_idx >= 10 or cleared_arr.has(10):
			candidates.append("dawn_0612")

	# 局外/跨系统成长条件（战斗胜利、商店购卡或木桩签注完成均可即时判定）
	if int(context.get("max_luck", 0)) >= 80 and bool(context.get("allow_meta_only", false)):
		candidates.append("lucky_80")
	if bool(context.get("all_allies_unlocked", false)):
		candidates.append("allies_ready")
	if int(context.get("trait_count", 0)) >= 6:
		candidates.append("trait_collector")
	if int(context.get("codex_count", 0)) >= 8:
		candidates.append("codex_observer")
	if bool(context.get("training_completed", false)):
		candidates.append("training_master")

	var unlocked: Array = []
	for achievement_id in candidates:
		if already_unlocked.has(achievement_id) or unlocked.has(achievement_id):
			continue
		unlocked.append(achievement_id)
	return unlocked
