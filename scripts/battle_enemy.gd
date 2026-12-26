class_name LuckyBattleEnemy
extends "res://scripts/battle_unit_base.gd"
## 实时战斗里的敌人单位（docs/020 §3 第二层，docs/025 行为层）。
#
# 前排近战：一直往主角方向走，进入射程 → 挥击 → 造成伤害。
# 后排射手：走到自己的射击位（不靠近）→ 施法 → 生成一个弹道节点。
# 投弹机：停在远处 → 抛射 → 落点先亮预警圈 → 落弹范围伤害。
#
# 朝向约定（docs/025）：**美术一律朝右画**，引擎用 flip_h 决定朝哪边。
# 敌人每帧看向当前目标，所以玩家绕过敌人时它会转身。
#
# 注意：setup() 必须在节点进入场景树之后调用（精灵在自己的 _ready 里建）。

const EnemyAiDirector = preload("res://scripts/battle_enemy_ai_director.gd")
const EnemyHitDirector = preload("res://scripts/battle_enemy_hit_director.gd")
const EnemyPhaseDirector = preload("res://scripts/battle_enemy_phase_director.gd")

signal fired(enemy, target_node, damage, aim_angle)
signal ability_used(enemy, ability)
signal phase_changed(enemy, phase)
## 一条命耗尽、进入倒地复活演出（lives_left = 还剩几条命）。is_alive 仍为 true。
signal life_lost(enemy, lives_left)
## 落地（T5）：hard = 是被砸下来的，战场按这个决定反馈档位。
signal landed(enemy, hard)
## Boss 强普攻：起手警告 + 结算结果（dodged=true 表示被翻滚无敌帧躲掉）。
signal strong_attack_started(enemy)
signal strong_attack_resolved(enemy, dodged)
## 扇形弹幕起手预警（docs/027 §5.6）：只发视觉预兆，不改伤害计时。
signal telegraph_started(enemy, kind, target_position, direction, duration)
## 减伤盾吸收一次命中 / 减伤盾到期破碎（docs/027 §5.7）。
signal shield_absorbed(enemy)
signal shield_broken(enemy)
## 近战/强普攻挥出时的招式专属刀光/震爆特效请求（命中、挥空或被闪避均触发）。
signal attack_vfx_requested(enemy, is_strong: bool, is_second: bool)
## 多命 Boss 倒地复活期间的分段蓄压节拍（stage = 1 / 2）。
signal revive_beat(enemy, stage: int)

const ROLE_MELEE := "melee"
const ROLE_RANGED := "ranged"
const ROLE_ARTILLERY := "artillery"
## 远程/投弹机撤离目标时降速，避免近战刚贴近就被瞬间拉开。
const RETREAT_SPEED_SCALE := 0.55

const ACTOR_SIZE := Vector2(136.0, 208.0)
const FOOT_OFFSET := 196.0
## 多命 Boss 第一条命倒地后、重新站起的演出时长（秒）。
const REVIVE_DOWN_TIME := 1.8
## 纵深方向追过来的速度（比沿路慢，所以换带真的能拖住它们）。
const LANE_SPEED := 70.0
## 近战出手允许的最大纵深差：严格低于相邻带间距（48px），换到邻带即可躲开正面挥砍。
const MELEE_ALIGN_DEPTH := 42.0

# ── 受击反应（任务书 T2）─────────────────────────────────────────
## 击退的指数衰减时间常数（秒）：初速 × 它 ≈ 实际退掉的距离。
const KNOCKBACK_DECAY := 0.16
## 击退初速上限：连招叠加也不会把敌人弹飞。
const KNOCKBACK_MAX := 420.0
## 没特别注明时的硬直：普通 0.18s / 重击 0.32s。
const HITSTUN_NORMAL := 0.18
const HITSTUN_HEAVY := 0.32
## 落地后的起身锁：击飞条带的「倒下→爬起」帧播完前禁止走位/出手。
## 五个小兵统一时长；硬直结束后才开始计时，所以是额外的控制而不是替代硬直。
const GETUP_LOCK_TIME := 0.3
## 小 boss 是否吃挑空（偷懒版击飞）：不画专属条带，只把图抬起来 + 锁住受击姿态。
## 99 号不受影响 —— 大 boss 保持重装单位的压迫感。
const LAUNCH_MINI_BOSS := true
## 普通杂兵受击后，名字和血条短暂露出的时间。
const IDENTITY_REVEAL_TIME := 1.0
## 候场走位略慢于冲脸，给玩家看清“谁正在轮到上场”。
const SPACE_QUEUE_SPEED_SCALE := 0.9

# ── 围攻等位（任务书 T3）─────────────────────────────────────────
## 没排到攻击名额时，退到比开火距离再远这么多 —— 把正面让给拿到名额的那个。
const CIRCLE_BACKOFF := 78.0
## 路面纵深范围（和 realtime_battle 的 ROAD_FAR_Y / ROAD_NEAR_Y 对齐）。
const LANE_FAR := -56.0
const LANE_NEAR := 97.6
## 浮空重力（T5）：和米卡的跳跃同一套数值，挑空高度才读得懂。
const AIR_GRAVITY := 1500.0
## 绕后的判定阈值：和目标不在同一条带上（差这么多）才从背后包过去，
## 同一条带上就按原来的规则站位 —— 不然会从玩家身上穿过去。
const FLANK_LANE_GAP := 24.0

## 各角色的默认进场速度（时间轴里写了 speed 时以时间轴为准）。
const DEFAULT_SPEEDS := {
	"enemy_scout": 265.0,
	"enemy_worker": 190.0,
	"enemy_guard": 120.0,
	"enemy_gunner": 115.0,
	"enemy_mortar": 105.0,
	"boss_tv": 150.0,
	"boss_police": 140.0,
	"boss_doctor": 160.0,
	"boss_military": 200.0,
	"boss99": 130.0,
	"boss": 150.0,
}

var enemy_key := "enemy_worker"
var display_name := "巡逻机 27 号"
var role := ROLE_MELEE
## minion / mini_boss / boss —— 决定要不要挂顶部血条。
var tier := "minion"
var atk := 4
## 近战是贴脸距离，远程是开火距离，投弹机是抛射距离。语义不同但都用这个字段。
var attack_range := 120.0
var move_speed := 95.0
var attack_cooldown := 1.6
var lane_y := 0.0
## 同一组敌人的错位，避免所有近战叠在同一个 x 上。
var formation_offset := 0.0
var _shadow: Polygon2D = null

## 由战场每帧指派：最近的队伍单位。
var current_target: Node2D = null

# ── 能力（docs/025）────────────────────────────────────────────────
## summon / heal / shield / barrage / 空
var ability := ""
var ability_interval := 6.0
## 小 Boss 每 8 秒、大 Boss 每 5 秒一次强普攻；普通敌人为 0。
var strong_attack_interval := 0.0
var burst := 1
var burst_spread := 0.0
var flight_time := 0.0
var blast_radius := 0.0
var summon_key := ""
var summon_count := 0
var heal_amount := 0
var heal_radius := 0.0
var shield_reduction := 0.0
var shield_duration := 0.0
var shield_radius := 0.0

# ── 阶段（Boss 形态切换）──────────────────────────────────────────
var phases: Array = []
var phase_index := 0
## 切形态时的无敌窗口，给玩家看清楚发生了什么。
var invulnerable_timer := 0.0

# ── 多命与单次承伤软上限（99 号）────────────────────────────────────────
## 受击计数制（保留字段供单测显式启用；99 号默认改用真实血量 + 单击软上限 max_hit_ratio）。
var hit_count_mode := false
## 单次受击软上限占最大生命的比例（0 = 不封顶；99 号为 0.07 / 0.065，既防秒杀又保留暴击爽感）。
var max_hit_ratio := 0.0
## 困难难度二阶段血量与攻击倍率（由单位工厂写入，保证转阶段与 99B 二形态同步吃困难倍率）。
var _hard_hp_scale := 1.0
var _hard_atk_scale := 1.0
## 99 号核心过载散热破绽计时（>0 期间暂停攻击且受击 ×1.30 伤害）。
var stagger_timer := 0.0
## 99 号招式轮换步进器（按阶段在专属招式间有序轮换，便于玩家读招）。
var _boss99_pattern_step := 0
## 总命数与剩余命数；最后一条命耗尽才真正死亡。
var lives_total := 1
var lives_remaining := 1
## 倒地复活演出中：锁住 AI 与受击，倒计时结束换形态站起。
var _reviving := false
var _revive_timer := 0.0
## 复活演出节拍阶段（0=倒地初段，1=0.58s 核心重启报警，2=1.24s 坍缩临界预警）。
var _revive_beat_stage: int = 0
## 倒地前精灵基准横坐标，用于电流痉挛抖动后精确归位（不动单位逻辑坐标 position.x）。
var _revive_sprite_base_x: float = 0.0
## 破壳起身瞬间的纵向爆发张力缩放乘子（与 2.5D 透视相乘，不改 _base_visual_scale）。
var _revive_pop_scale: Vector2 = Vector2.ONE
var _revive_pop_tween: Tween = null

# ── 减伤（被警察机器人罩住）──────────────────────────────────────
var damage_reduction := 0.0
var _shield_timer := 0.0

# ── 受击反应（任务书 T2）──────────────────────────────────────────
## 剩余硬直时间（>0 时不走 AI）的公共计时在 LuckyBattleUnit。
## 击退速度。只用 x："后退"是沿路方向的，纵深不推。
var knockback_vel := Vector2.ZERO
## 本次击退已经撞过哪些同伴（多米诺碰撞去重，停住时清空）。
var _domino_hit_ids: Dictionary = {}
## 守卫 41 号破防易伤计时（>0 期间全向吃 1.35× 伤害，不再正面减伤）。
var guard_broken_timer := 0.0
## 间谍机 12 号攻击后的游击后撤步计时与方向。
var _retreat_timer := 0.0
var _retreat_dir_x := 0.0
## 蛛卫 84 号突进扑击（lunge）状态：预警 → 高速直线冲刺 → 落地破绽。
var _lunge_windup := 0.0
var _lunge_time := 0.0
var _lunge_recovery := 0.0
var _lunge_dir_x := -1.0
var _lunge_hit_done := false
## 落地起身锁剩余时间（>0 时不走 AI），硬直走完后才开始扣。
var _getup_lock := 0.0
## 击退不能把敌人推出场地。战场每帧用 set_bounds 指派，和米卡同一套边界。
var min_x := 40.0
var max_x := 1560.0
var min_y := LANE_FAR
var max_y := LANE_NEAR

# ── 围攻站位（任务书 T3）──────────────────────────────────────────
## 从哪一侧围上来：+1 正面 / -1 身后（绕后）。战场生成时轮流指派。
var flank_side := 1.0
## 相对出生带的围攻偏移（离散带索引，由战场 FLANK_LANE_OFFSETS 指派）。
var lane_offset := 0.0
## 出生时所在的离散带索引：默认守这条带推进，避免全军被吸到米卡当前带上叠图。
var home_lane_index := 0
## 浮空高度（T5）：被挑空时离地的像素数，语义和米卡的 jump_height 一致。
var air_height := 0.0
var _air_velocity := 0.0
## 这次落地是不是被砸下来的。不能用落地速度判断 ——
## 挑空 460 自然落下时速度也是 -460，两者分不开。
var _slam_pending := false

var _cooldown_left := 0.0
var _attack_phase := 0.0
var _attack_windup := 0.28
var _attack_target: Node2D = null
var _strong_attack_timer := 0.0
var _strong_attack_active := false
## 普攻在 attack / attack_2 间交替的开关。
var _attack_alt_toggle := false
## 强攻击下一次是否播 push：第一下固定 push，之后 push / heavy 交替。
var _strong_push_next := true
## 本次起手实际选用的动作是否为第二变体（普攻 attack_2 / 强普攻 heavy），供挥出瞬间匹配专属 VFX。
var _last_attack_used_second: bool = false
## 起手锁定的水平朝向（强普攻/挥击期间不转身跟枪，允许米卡绕到身后躲避）。
var _attack_facing_right: bool = false
## 最近一次强普攻是否因米卡绕后或脱离前方半圆而挥空（区分于无敌帧完美闪避）。
var _last_strong_whiffed: bool = false
var _ability_timer := 0.0
var _facing_right := false
var _sheet_key := ""
var _last_attacker := ""
## 玩家显式锁定该目标时，身份条常亮。
var identity_locked := false
## 受击露条计时；普通杂兵默认不显示名字和血条。
var _identity_reveal := 0.0

## AI 状态机导演（实现见 battle_enemy_ai_director.gd）。
var _ai_director = null
## 受击与击飞导演（实现见 battle_enemy_hit_director.gd）。
var _hit_director = null
## 能力表现导演（阶段 / 多命 / 身份条；实现见 battle_enemy_phase_director.gd）。
var _phase_director = null


func _init() -> void:
	_ai_director = EnemyAiDirector.new(self)
	_hit_director = EnemyHitDirector.new(self)
	_phase_director = EnemyPhaseDirector.new(self)
	hp = 30
	max_hp = 30


func setup(spec: Dictionary) -> void:
	enemy_key = String(spec.get("key", "enemy_worker"))
	display_name = String(spec.get("name", "未知机器人"))
	role = String(spec.get("role", ROLE_MELEE))
	tier = String(spec.get("tier", "minion"))
	max_hp = maxi(1, int(spec.get("hp", 30)))
	hp = max_hp
	atk = maxi(0, int(spec.get("atk", 4)))
	attack_range = float(spec.get("range", 120.0))
	move_speed = float(spec.get("speed", DEFAULT_SPEEDS.get(enemy_key, 150.0)))
	attack_cooldown = float(spec.get("cooldown", 1.6))
	lane_y = float(spec.get("lane", 0.0))
	formation_offset = float(spec.get("offset", 0.0))
	ability = String(spec.get("ability", ""))
	ability_interval = float(spec.get("ability_interval", 6.0))
	if spec.has("strong_attack_interval"):
		strong_attack_interval = maxf(0.0, float(spec["strong_attack_interval"]))
	elif tier == "mini_boss":
		strong_attack_interval = 8.0
	elif tier == "boss":
		strong_attack_interval = 5.0
	_strong_attack_timer = strong_attack_interval
	burst = maxi(1, int(spec.get("burst", 1)))
	burst_spread = float(spec.get("burst_spread", 0.0))
	flight_time = float(spec.get("flight_time", 0.0))
	blast_radius = float(spec.get("blast_radius", 0.0))
	summon_key = String(spec.get("summon_key", ""))
	summon_count = int(spec.get("summon_count", 0))
	heal_amount = int(spec.get("heal_amount", 0))
	heal_radius = float(spec.get("heal_radius", 0.0))
	shield_reduction = float(spec.get("shield_reduction", 0.0))
	shield_duration = float(spec.get("shield_duration", 0.0))
	shield_radius = float(spec.get("shield_radius", 0.0))
	phases = spec.get("phases", [])
	phase_index = 0
	hit_count_mode = bool(spec.get("hit_count_mode", false))
	max_hit_ratio = maxf(0.0, float(spec.get("max_hit_ratio", 0.0)))
	_hard_hp_scale = maxf(1.0, float(spec.get("hard_hp_scale", 1.0)))
	# 必须在 _apply_phase(0) 之前赋值，防止阶段 0 覆盖 atk 时丢失困难倍率。
	_hard_atk_scale = maxf(1.0, float(spec.get("hard_atk_scale", 1.0)))
	stagger_timer = 0.0
	_boss99_pattern_step = 0
	lives_total = maxi(1, int(spec.get("lives", 1)))
	lives_remaining = lives_total
	_reviving = false
	_revive_timer = 0.0
	_revive_beat_stage = 0
	_revive_sprite_base_x = 0.0
	_revive_pop_scale = Vector2.ONE
	_last_attack_used_second = false
	_attack_facing_right = false
	_last_strong_whiffed = false
	# 第一次能力晚一点触发，别在入场瞬间就放大招。
	_ability_timer = ability_interval * 0.6
	# 普通攻击也错峰（T3）：和上面同一个思路，不然同一波敌人会整齐划一地一起抬手。
	_cooldown_left = randf_range(0.0, attack_cooldown * 0.6)
	identity_locked = false
	_identity_reveal = 0.0
	_sheet_key = String(spec.get("sheet", enemy_key))
	_build_actor(float(spec.get("scale", 1.0)))
	if not phases.is_empty():
		_apply_phase(0)
	if actor != null:
		actor.set_hp(hp, max_hp)
		_sync_identity_chrome()


func _build_actor(visual_scale: float) -> void:
	_build_shadow(visual_scale)
	actor = LuckyBattleActor.new()
	actor.name = "Actor_%s" % enemy_key
	add_child(actor)
	actor.size = ACTOR_SIZE
	actor.position = Vector2(-ACTOR_SIZE.x * 0.5, -FOOT_OFFSET)
	actor.configure(_sheet_key, display_name, true, visual_scale, false)


## 2.5D 影子：踩在地面上（docs/023 §2）。
func _build_shadow(visual_scale: float = 1.0) -> void:
	_shadow = LuckyBattleFx.make_ellipse(Vector2(54.0, 17.0) * visual_scale)
	_shadow.name = "Shadow"
	_shadow.color = Color(0.01, 0.02, 0.05, 0.42)
	_shadow.position = Vector2(0.0, -5.0)
	var core := LuckyBattleFx.make_ellipse(Vector2(34.0, 10.0) * visual_scale)
	core.name = "ShadowCore"
	core.color = Color(0.01, 0.01, 0.03, 0.32)
	_shadow.add_child(core)
	add_child(_shadow)


## 透视缩放：越靠近镜头越大；破壳起身的瞬态张力回弹叠乘在透视结果之上。
func apply_perspective(factor: float) -> void:
	if actor != null:
		actor.set_perspective_scale(factor)
		if _revive_pop_scale != Vector2.ONE and actor.sprite != null:
			actor.sprite.scale = Vector2(
				actor.sprite.scale.x * _revive_pop_scale.x,
				actor.sprite.scale.y * _revive_pop_scale.y)


## 强普攻击退/击倒的前方 2.5D 半圆半径（x 横向射程，y 路面纵深）。
func strong_semicircle_radii() -> Vector2:
	return _ai_director.strong_semicircle_radii()


## 判断目标是否落在当前锁定的前方半圆判定区内（绕到身后即安全躲避）。
func is_in_strong_semicircle(target_node: Node2D) -> bool:
	return _ai_director.is_in_strong_semicircle(target_node)


func get_display_name() -> String:
	return display_name


## 预算层用：正在前摇/蓄势的敌人必须留在贴身圈，不能中途被换出去。
func is_attack_committed() -> bool:
	return _attack_phase > 0.0


## 预算层用：离散带里的稳定所属带（出生带 + 围攻偏移）。
func space_lane_index() -> int:
	var lane := home_lane_index + int(round(lane_offset))
	if battle != null and is_instance_valid(battle) and battle.has_method("lane_count"):
		return clampi(lane, 0, int(battle.call("lane_count")) - 1)
	return maxi(0, lane)


## 身份条显隐：实现搬到 BattleEnemyPhaseDirector，这里只留薄委托。
func set_identity_locked(value: bool) -> void:
	_phase_director.set_identity_locked(value)


func _sync_identity_chrome() -> void:
	_phase_director.sync_identity_chrome()


func is_ranged() -> bool:
	return role == ROLE_RANGED


func is_artillery() -> bool:
	return role == ROLE_ARTILLERY


func is_boss() -> bool:
	return tier != "minion"


## AI 状态机（每帧状态分发 / 朝向 / 停位 / 强普攻 / 起手与结算）：
## 实现整体搬到 BattleEnemyAiDirector，这里只留薄委托。
## 由战场每帧调用。
func tick(delta: float) -> void:
	_ai_director.tick(delta)


func _update_facing(target_node: Node2D) -> void:
	_ai_director.update_facing(target_node)


func _desired_x(target_node: Node2D, pressing: bool = true) -> float:
	return _ai_director.desired_x(target_node, pressing)


func _can_start_strong_attack(target_node: Node2D) -> bool:
	return _ai_director.can_start_strong_attack(target_node)


func _start_attack(target_node: Node2D, strong := false) -> void:
	_ai_director.start_attack(target_node, strong)


func _resolve_attack() -> void:
	_ai_director.resolve_attack()


## 受击与击飞（伤害结算 / 减伤盾 / 受击反应 / 硬直击退 / 浮空 / 死亡收尾）：
## 实现整体搬到 BattleEnemyHitDirector，这里只留薄委托。
## take_damage 是唯一伤害入口，签名与语义不变。
func take_damage(amount: int, source = null, hit_options: Dictionary = {}) -> void:
	_hit_director.take_damage(amount, source, hit_options)


func apply_shield(reduction: float, duration: float) -> void:
	_hit_director.apply_shield(reduction, duration)


## 治疗（医生机器人的修复）。
## 攻击名额 / 贴身预算 / 候场排队 / 外圈等位 / 离散带：
## 实现整体搬到 BattleEnemyAiDirector，这里只留薄委托。
func _acquire_attack_slot() -> bool:
	return _ai_director.acquire_attack_slot()


func _has_space_token() -> bool:
	return _ai_director.has_space_token()


func _tick_space_queue(delta: float, target_node: Node2D) -> void:
	_ai_director.tick_space_queue(delta, target_node)


func _release_attack_slot() -> void:
	_ai_director.release_attack_slot()


func _circle_drift(delta: float, target_node: Node2D) -> void:
	_ai_director.circle_drift(delta, target_node)


func _target_lane_y(_target_node: Node2D) -> float:
	return _ai_director.target_lane_y(_target_node)


func _engagement_lane_y(target_node: Node2D, pressing: bool) -> float:
	return _ai_director.engagement_lane_y(target_node, pressing)


func _apply_hit_reaction(source, options: Dictionary) -> void:
	_hit_director.apply_hit_reaction(source, options)


## 基类先扣硬直（super），击退衰减与浮空物理委托到 BattleEnemyHitDirector。
func _tick_hitstun(delta: float) -> void:
	super._tick_hitstun(delta)
	_hit_director.tick_knockback(delta)


func _tick_air(delta: float) -> void:
	_hit_director.tick_air(delta)


## 边界由战场指派（和米卡同一套）：击退和绕圈都不能跑到路面外。
func set_bounds(left: float, right: float, near_y: float = LANE_NEAR, far_y: float = LANE_FAR) -> void:
	min_x = left
	max_x = right
	min_y = far_y
	max_y = near_y


## 身体矩形（2.5D 判定用）：以脚底为原点的竖直盒子。
## 浮空时整体抬起来 —— 米卡的 jump_height 也是这么处理的，两边要对称。
func body_rect(_lift: float = 0.0) -> Rect2:
	return super.body_rect(air_height)


## 是否在空中（T5）：没解锁「浮空追击」的玩家打不到空中的目标。
func is_airborne() -> bool:
	return air_height > 0.0


## 是否吃挑空（击飞）。杂兵一直吃；小 boss 由 LAUNCH_MINI_BOSS 开关控制。
## 没有专属击飞条带的单位走「懒人版」：抬图 + 受击姿态锁定，不回走位。
func can_be_launched() -> bool:
	if tier == "minion":
		return true
	if tier == "mini_boss":
		return LAUNCH_MINI_BOSS
	return false


## 浮空追击的可选目标：普通敌人必须先被挑空；
## 小 boss 现在也吃挑空（LAUNCH_MINI_BOSS），99 号不吃，但米卡仍可主动跳起打它们。
func is_aerial_attack_target() -> bool:
	return is_airborne() or tier != "minion"


func get_last_attacker() -> String:
	return _last_attacker


func _before_death() -> void:
	_hit_director.before_death()


func _play_death_down() -> void:
	if actor == null:
		return
	# 第 10 关终幕对话需保留 99B 清晰躺地对谈，不走普通杂兵 45% 半透明死尸下沉滤镜。
	if not auto_free_on_death and actor.has_method("play_revive_down"):
		actor.play_revive_down()
		actor.modulate = Color(0.92, 0.90, 0.96, 1.0)
	else:
		actor.play_down()


# ── 多命复活（99 号）与阶段切换（Boss）：实现搬到 BattleEnemyPhaseDirector ──


func _start_revive() -> void:
	_phase_director.start_revive()


func _tick_revive(delta: float) -> void:
	_phase_director.tick_revive(delta)


func _finish_revive() -> void:
	_phase_director.finish_revive()


func _check_phase() -> void:
	_phase_director.check_phase()


## 阶段设定与字段覆盖：实现整体搬到 BattleEnemyPhaseDirector，这里只留薄委托。
func _apply_phase(index: int) -> void:
	_phase_director.apply_phase(index)


func _apply_overrides(overrides: Dictionary) -> void:
	_phase_director.apply_overrides(overrides)
