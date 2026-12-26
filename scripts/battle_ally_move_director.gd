class_name BattleAllyMoveDirector
extends RefCounted

## 米卡招式/连段状态导演：只搬状态编排，不改行为。
## host 保持弱类型，避免和 LuckyBattleAlly 形成循环类型依赖。

const MoveType = preload("res://scripts/move_data.gd")

const MOVE_DIR := "res://resources/moves"
const COMBO_VARIANT_A := "A"
const COMBO_VARIANT_B := "B"
const COMBO_CORE_END := 3
const COMBO_A_AIR_START := 4
const COMBO_A_IDS := [
	"mika_attack_1", "mika_attack_2", "mika_attack_3",
	"mika_swoop_kick", "mika_aerial",
]
const COMBO_B_IDS := [
	"mika_high_kick", "mika_roundhouse_kick", "mika_cross_punch_b",
]
const MOVE_AERIAL := "mika_aerial"
const MOVE_DASH_SLASH := "mika_dash_slash"
const MOVE_HEAVY := "mika_heavy"

var _host


func _init(host) -> void:
	_host = host


func load_moves() -> void:
	_host.combo_a_moves = MoveType.load_set(COMBO_A_IDS, MOVE_DIR)
	_host.combo_b_moves = MoveType.load_set(COMBO_B_IDS, MOVE_DIR)
	_host.moves = _host.combo_a_moves
	# 招式卡和重击也一起读进来（决策 D3：加招式只加 .tres，代码不认识具体是哪一招）。
	var specials: Array = MoveType.load_set([MOVE_AERIAL, MOVE_DASH_SLASH, MOVE_HEAVY, "mika_swoop_kick"], MOVE_DIR)
	_host._aerial_move = specials[0] if specials.size() > 0 else null
	_host._dash_move = specials[1] if specials.size() > 1 else null
	_host._heavy_move = specials[2] if specials.size() > 2 else null
	_host._swoop_move = specials[3] if specials.size() > 3 else null


func pick_combo_variant() -> String:
	if _host.forced_combo_variant == COMBO_VARIANT_A or _host.forced_combo_variant == COMBO_VARIANT_B:
		var forced: String = _host.forced_combo_variant
		_host.forced_combo_variant = ""
		return forced
	# 路线由持久姿态决定：手姿态走 A（拳），脚姿态走 B（踢）。
	return _host.combat_stance


func force_next_combo_variant(variant: String) -> void:
	_host.forced_combo_variant = variant if variant in [COMBO_VARIANT_A, COMBO_VARIANT_B] else ""


func clear_combo_state() -> void:
	_host.combo_index = 0
	_host.combo_variant = ""
	_host.combo_timer = 0.0
	_host._attack_buffered = false
	_host._combo_target = null
	_host.moves = _host.combo_a_moves


## 冲刺 / 击倒时把正在跑的攻击状态完整作废，避免翻滚后判定还在后台结算。
func cancel_attack() -> void:
	_host.attack_state = ""
	_host._attack_move = null
	_host._attack_hit_ids = {}
	_host._attack_phase = 0.0
	_host._attack_sub_hits = 0
	_host._attack_sub_timer = 0.0
	_host._attack_advance_left = 0.0
	_host._attack_advance_total = 0.0
	_host._attack_uses_combo = true
	_host._pending_target = null
	_host._pending_delay = 0.0
	_host._anim_state = ""
	clear_combo_state()
