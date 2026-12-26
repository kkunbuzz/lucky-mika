class_name BattleLuck
extends RefCounted
## 波末幸运结算（决策 D6），公式与 realtime_battle 里原实现一致。
#
# 状态和公式都收在这里，战场只负责把命中/挨打/时间喂进来，
# 商店面板读 breakdown() 的明细。

const COMBO_WINDOW := 2.5
const LUCK_COMBO_CAP := 80
const LUCK_COMBO_PER_HIT := 3.0
const LUCK_SPEED_CAP := 20
const LUCK_SPEED_PAR := 30.0
const LUCK_TIER_MID := 34
const LUCK_TIER_HIGH := 67

## 幸运印章（Lucky Stamp）：把战斗中的漂亮操作换成波末可主动操盘的构筑资源。
## 每波最多获得 2 枚，跨波保留，持有上限 3 枚。
const STAMP_CAP := 3
const STAMP_MAX_PER_WAVE := 2
const STAMP_COST_REROLL := 1
const STAMP_COST_SET_FACE := 2

var combo := 0
var combo_max := 0
var run_max_combo := 0
var run_max_luck := 0
var combo_timer := 0.0
var wave_damage := 0
var wave_time := 0.0

## 当前持有（跨波保留）。
var stamps := 0
## 本波已获得枚数与三类来源的去重标记。
var stamps_awarded_this_wave := 0
var _perfect_dodge_awarded := false
var _combo_awarded := false
var _clean_wave_awarded := false


## 每波重算：幸运是"这一波打得好不好"，不是全局累计。
## 印章是跨波保留的构筑资源，所以这里只清本波的获取标记，不动 stamps。
func reset_wave() -> void:
	combo = 0
	combo_max = 0
	combo_timer = 0.0
	wave_damage = 0
	wave_time = 0.0
	stamps_awarded_this_wave = 0
	_perfect_dodge_awarded = false
	_combo_awarded = false
	_clean_wave_awarded = false


## 新的一局：连印章与跨波峰值统计一起清空。
func reset_run() -> void:
	stamps = 0
	run_max_combo = 0
	run_max_luck = 0
	reset_wave()


## 本波还能不能再拿印章（每波 2 枚 + 持有 3 枚双重上限）。
func can_award_stamp() -> bool:
	return stamps_awarded_this_wave < STAMP_MAX_PER_WAVE and stamps < STAMP_CAP


func _award_stamp() -> bool:
	if not can_award_stamp():
		return false
	stamps += 1
	stamps_awarded_this_wave += 1
	return true


## 完美闪避 Boss / 小 Boss 强攻击：每波最多 1 枚。
func award_perfect_dodge() -> bool:
	if _perfect_dodge_awarded:
		return false
	_perfect_dodge_awarded = true
	return _award_stamp()


## 单波最高连击达到 20：每波最多 1 枚。
func award_combo_milestone() -> bool:
	if _combo_awarded:
		return false
	_combo_awarded = true
	return _award_stamp()


## 无伤清空一波：每波最多 1 枚；本波受过伤则不成立。
func award_clean_wave() -> bool:
	if _clean_wave_awarded:
		return false
	_clean_wave_awarded = true
	if wave_damage > 0:
		return false
	return _award_stamp()


func can_spend(cost: int) -> bool:
	return cost >= 0 and stamps >= cost


## 波间蛇眼反转救急印章：不受每波战斗上限阻拦，仅受持有上限封顶。
func grant_bonus_stamp() -> bool:
	if stamps >= STAMP_CAP:
		return false
	stamps += 1
	return true


## 消费印章。返回 false 表示印章不足，调用方不得改骰面。
func spend(cost: int) -> bool:
	if not can_spend(cost):
		return false
	stamps -= cost
	return true


## 连击窗口计时。归零就断连击；波内耗时也在这里累计。
func tick(step: float) -> void:
	wave_time += step
	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - step)
		if combo_timer <= 0.0:
			combo = 0


## 返回 true 表示这次连击刚好触发并获得了 20 连击印章。
func add_combo(amount: int) -> bool:
	combo = maxi(0, combo + amount)
	combo_max = maxi(combo_max, combo)
	run_max_combo = maxi(run_max_combo, combo_max)
	if combo > 0:
		combo_timer = COMBO_WINDOW
	if combo_max >= 20:
		return award_combo_milestone()
	return false


## 米卡本人挨打：记录本波受伤，并把连击减半（不清零）。
func take_damage(amount: int) -> void:
	wave_damage += maxi(0, amount)
	if combo > 0:
		combo = combo / 2
		combo_timer = COMBO_WINDOW


func breakdown() -> Dictionary:
	var combo_score := mini(int(float(combo_max) * LUCK_COMBO_PER_HIT), LUCK_COMBO_CAP)
	var speed_score := clampi(int((LUCK_SPEED_PAR - wave_time) * 2.0), 0, LUCK_SPEED_CAP)
	var total := clampi(combo_score + speed_score, 0, 100)
	run_max_luck = maxi(run_max_luck, total)
	return {
		"combo": combo_max,
		"combo_score": combo_score,
		"speed_score": speed_score,
		"time": wave_time,
		"damage": wave_damage,
		"luck": total,
	}


func calc() -> int:
	return int(breakdown()["luck"])


## 幸运 → 骰子数：0-33 掷 3 个，34-66 掷 4 个，67-100 掷 5 个。
static func dice_count_for_luck(luck: int) -> int:
	if luck >= LUCK_TIER_HIGH:
		return 5
	if luck >= LUCK_TIER_MID:
		return 4
	return 3


## 优势骰（决策 D6）：多于 3 颗时降序排，前 3 颗进结算，剩下的画成金色。
static func order_roll(faces: Array) -> Array:
	if faces.size() <= 3:
		return faces.duplicate()
	var sorted := faces.duplicate()
	sorted.sort()
	sorted.reverse()
	return sorted
