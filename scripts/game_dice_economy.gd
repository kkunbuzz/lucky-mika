class_name GameDiceEconomy
extends RefCounted
## 词条与骰子：骰子经济（掷骰/锁定/重掷/结算/加点/兑换）、已购词条记忆与加点摘要。
#
# 说明：骰子经济整段目前只有 tests/run_tests.gd 与 tests/balance_sim.gd 在调，
# 游戏流程零调用——本轮只搬不删，是否清理留待用户决定。
# host（scripts/game_model.gd）保留全部字段、常量与同名薄委托，白盒测试接口不变。
# host 不做强类型：字段/常量/方法一律经 _host.XXX 访问，返回 Variant，
# 派生局部量必须显式标类型（不能写 :=）。
# 强类型数组字段（Array[int] / Array[String]）不能直接赋裸 []，必须先建同类型局部量再赋。

const TraitsType = preload("res://scripts/battle_traits.gd")

var _host_ref: WeakRef = null
var _host:
	get:
		return _host_ref.get_ref() if _host_ref != null else null


func initialize(host) -> void:
	# 用 WeakRef 打破 LuckyMikaGame(RefCounted) 与子模块之间的循环引用，避免退出时泄漏 ObjectDB。
	_host_ref = weakref(host) if host != null else null


func dice_count() -> int:
	var level: int = _host.level
	return 3 if level >= 3 else 2


func roll_dice() -> bool:
	if _host.phase != "roll":
		return false
	var overload_ready: bool = _host.overload_ready
	_host.current_roll_uses_overload = overload_ready
	var count := dice_count()
	if overload_ready:
		count += 1
	_host.dice_values = _host.dice.roll(count)
	var locked: Array[int] = []
	_host.locked_indices = locked
	var pending_locks: int = _host.pending_locks
	_host.lock_limit = 1 + pending_locks
	_host.pending_locks = 0
	var rerolls: int = 1 + int(_host.permanent_rerolls)
	var unlocked: Dictionary = _host.unlocked
	if bool(unlocked["dog"]) and bool(unlocked["cat"]):
		rerolls += 1
	_host.rerolls_left = rerolls
	_host.last_result = _host.dice.evaluate(_host.dice_values, 2 if overload_ready else 1)
	_host.phase = "roll_preview"
	_host.changed.emit()
	return true


func toggle_lock(index: int) -> bool:
	var dice_values: Array[int] = _host.dice_values
	var locked: Array[int] = _host.locked_indices
	var rerolls_left: int = _host.rerolls_left
	if _host.phase != "roll_preview" or index < 0 or index >= dice_values.size() or rerolls_left <= 0:
		return false
	if locked.has(index):
		locked.erase(index)
	else:
		var lock_limit: int = _host.lock_limit
		if locked.size() >= lock_limit:
			_host.notice.emit("当前最多锁定 %d 颗骰子。购买锁定券可提高上限。" % lock_limit, "warning")
			return false
		locked.append(index)
	_host.changed.emit()
	return true


func reroll_dice() -> bool:
	var rerolls_left: int = _host.rerolls_left
	if _host.phase != "roll_preview" or rerolls_left <= 0:
		return false
	var dice_values: Array[int] = _host.dice_values
	var locked: Array[int] = _host.locked_indices
	for i in range(dice_values.size()):
		if not locked.has(i):
			dice_values[i] = _host.dice.roll(1)[0]
	_host.last_result = _host.dice.evaluate(dice_values, 2 if _host.current_roll_uses_overload else 1)
	_host.rerolls_left = rerolls_left - 1
	_host.changed.emit()
	return true


func accept_roll() -> bool:
	if _host.phase != "roll_preview":
		return false
	var last_result: Dictionary = _host.last_result
	var points: int = int(last_result.get("points", 0))
	_host.points = points
	_host.chips = int(_host.chips) + int(last_result.get("chips", 0))
	var max_overload: int = _host.MAX_OVERLOAD
	if _host.current_roll_uses_overload:
		_host.overload = 0
		_host.overload_ready = false
		_host.notice.emit("过载爆奖结算完成，获得 %d 点！" % points, "jackpot")
	else:
		var gain := int(last_result.get("overload_gain", 0))
		var overload: int = _host.overload
		overload = mini(max_overload, overload + gain)
		_host.overload = overload
		if overload >= max_overload:
			_host.overload_ready = true
			_host.notice.emit("过载槽已满！下一次启动骰盘将额外获得 1 颗骰子。", "jackpot")
	_host.phase = "alloc"
	_host.changed.emit()
	return true


func allocate(stat_key: String) -> bool:
	var stats: Dictionary = _host.stats
	var points: int = _host.points
	if _host.phase != "alloc" or points <= 0 or not stats.has(stat_key):
		return false
	var stat_hero: Dictionary = _host.STAT_HERO
	var hero: String = stat_hero[stat_key]
	var unlocked: Dictionary = _host.unlocked
	if not bool(unlocked[hero]):
		return false
	stats[stat_key] = int(stats[stat_key]) + 1
	var invested: Dictionary = _host.invested
	invested[hero] = int(invested[hero]) + 1
	_host.points = points - 1
	var labels: Dictionary = _host.ALLOC_LABELS
	_host.notice.emit("%s提升为 %d。" % [labels[stat_key], int(stats[stat_key])], "info")
	_host.changed.emit()
	return true


func add_all_points(stat_key: String) -> bool:
	var points: int = _host.points
	var stats: Dictionary = _host.stats
	if _host.phase != "alloc" or points <= 0 or not stats.has(stat_key):
		return false
	var spent := 0
	while int(_host.points) > 0 and allocate(stat_key):
		spent += 1
	return spent > 0


func exchange(kind: String) -> bool:
	if _host.phase != "alloc":
		return false
	var points: int = _host.points
	match kind:
		"shield":
			if points < 1:
				return false
			_host.points = points - 1
			_host.pending_shield = int(_host.pending_shield) + 4
			_host.notice.emit("剩余点数已转换为前排 4 点护盾。", "info")
		"lock":
			if points < 2:
				return false
			_host.points = points - 2
			_host.pending_locks = int(_host.pending_locks) + 1
			_host.notice.emit("下一波获得 1 枚锁定券。", "info")
		"heal":
			if points < 3:
				return false
			_host.points = points - 3
			_host.pending_heal = int(_host.pending_heal) + 8
			_host.notice.emit("全队将在下一场战斗前恢复少量生命。", "info")
		_:
			return false
	_host.changed.emit()
	return true


## 实时战斗买到一张卡后调用：仅写入当前局 owned_traits（不提前改写 level_checkpoint），战败时由关卡检查点整关回滚防刷词条。
func remember_trait(trait_id: String) -> void:
	if trait_id == "" or TraitsType.is_consumable(trait_id):
		return
	var owned: Array[String] = _host.owned_traits
	owned.append(trait_id)


func get_alloc_label(stat_key: String) -> String:
	var labels: Dictionary = _host.ALLOC_LABELS
	return String(labels.get(stat_key, stat_key))


func get_ability_summary() -> String:
	var lines: Array[String] = []
	var stats: Dictionary = _host.stats
	if int(stats["mika_atk"]) >= 4:
		lines.append("米卡：穿透弹")
	if int(stats["shark_def"]) >= 3:
		lines.append("鲨鲨：潮汐护盾")
	if int(stats["dog_atk"]) >= 4:
		lines.append("哈士奇：连咬")
	if int(stats["cat_heal"]) >= 4:
		lines.append("黑猫：双重护理")
	if lines.is_empty():
		return "阈值能力：尚未解锁"
	return "阈值能力：" + " / ".join(lines)


func get_team_synergy_summary() -> String:
	var lines: Array[String] = []
	var unlocked: Dictionary = _host.unlocked
	if bool(unlocked["dog"]) and bool(unlocked["cat"]):
		lines.append("哈士奇+黑猫：每波额外免费重掷 1 次")
	if bool(unlocked["shark"]) and bool(unlocked["mika"]):
		if bool(unlocked["dog"]) and bool(unlocked["cat"]):
			lines.append("四人小队：每波初始过载 +1")
	if lines.is_empty():
		return "团队连携：等待更多伙伴加入"
	return "\n".join(lines)
