class_name BattleLuckFacade
extends RefCounted
## 幸运/印章门面：纯逻辑与公式在 BattleLuck，本类只补战斗侧呈现（连击里程碑、盖章弹窗与音效）。
#
# 控制器保留同名薄委托（白盒/商店/测试接口不变），所有幸运相关调用汇聚到这一个门面。
# host 不做强类型，避免类引用环。

const LuckType = preload("res://scripts/battle_luck.gd")

var _host = null
## 纯逻辑对象：控制器经只读属性 _luck 暴露给反馈导演与白盒测试。
var luck := LuckType.new()


func initialize(host) -> void:
	_host = host


func reset_run() -> void:
	luck.reset_run()


## 每波重算：幸运是“这一波打得好不好”，不是全局累计。
func reset_wave() -> void:
	luck.reset_wave()


## 连击窗口计时（T4）。归零就断连击。
func tick(step: float) -> void:
	luck.tick(step)


## 连击增加：跨过 10/20/30 整数关给 HUD 里程碑；20 连印章由 luck 判定。
func add_combo(amount: int) -> void:
	var before: int = luck.combo
	var stamp_awarded: bool = luck.add_combo(amount)
	var after: int = luck.combo
	if after > before:
		var milestone := 0
		for mark in [10, 20, 30]:
			if before < mark and after >= mark:
				milestone = mark
		if milestone > 0:
			if _host._hud != null:
				_host._hud.show_combo_milestone(milestone)
			_host._sfx("combo_milestone")
			if milestone == 20 and _host._hero_events != null:
				_host._hero_events.try_guardian_synergy_summon("20 连击")
	if stamp_awarded:
		on_stamp_awarded("20 连击")


## 完美闪避 Boss / 小 Boss 强攻击：成功拿章时给盖章反馈。
func award_perfect_dodge() -> bool:
	if luck.award_perfect_dodge():
		on_stamp_awarded("完美闪避")
		return true
	return false


## 无伤清波：成功拿章时给盖章反馈（必须在波末事件前结算）。
func award_clean_wave() -> bool:
	if luck.award_clean_wave():
		on_stamp_awarded("无伤清波")
		return true
	return false


## 波末幸运结算（决策 D6 的公式；幸运赌徒 2 件共鸣额外提供 +10 保底幸运）。
func calc() -> int:
	return int(breakdown()["luck"])


## 当前持有的幸运印章数（跨波保留）。
var stamps: int:
	get: return luck.stamps


## 波末印章面板消费入口：返回 false 表示余额不足，UI 不得改骰面。
func spend(cost: int) -> bool:
	return luck.spend(cost)


## 跨关恢复印章余额（受持有上限 3 枚封顶）。
func set_stamps(count: int) -> void:
	luck.stamps = clampi(count, 0, LuckType.STAMP_CAP)


## 蛇眼反转救急印章：空章时补 1 枚印章，不弹战斗横幅避免盖过商店。
func grant_bonus_stamp() -> bool:
	return luck.grant_bonus_stamp()


## 测试/UI 只读快照，避免外部直接改状态。
func stamp_state() -> Dictionary:
	return {
		"stamps": luck.stamps,
		"awarded_this_wave": luck.stamps_awarded_this_wave,
		"perfect_dodge": luck._perfect_dodge_awarded,
		"combo": luck._combo_awarded,
		"clean_wave": luck._clean_wave_awarded,
	}


## 获得印章时只给短促盖章 + 音效，不弹大窗打断战斗。
func on_stamp_awarded(label: String) -> void:
	if _host._hud != null:
		_host._hud.show_stamp("印章 +1 · " + label)
	_host._sfx("stamp")


## 幸运拆解：商店面板要把这行明细打出来（T4 §4，“整个机制的命门”）。
func breakdown() -> Dictionary:
	var result := luck.breakdown()
	if _host != null:
		var hero = _host.main_hero()
		if hero != null and is_instance_valid(hero):
			var total_bonus := 0
			if hero.has_method("synergy_level") and int(hero.synergy_level("lucky")) >= 2:
				total_bonus += 10
				result["synergy_bonus"] = 10
			var flat_bonus: int = int(hero.get("luck_bonus_flat")) if hero.get("luck_bonus_flat") != null else 0
			if flat_bonus > 0:
				total_bonus += flat_bonus
				result["trait_luck_bonus"] = flat_bonus
			if total_bonus > 0:
				var boosted := clampi(int(result.get("luck", 0)) + total_bonus, 0, 100)
				result["luck"] = boosted
				luck.run_max_luck = maxi(luck.run_max_luck, boosted)
	return result
