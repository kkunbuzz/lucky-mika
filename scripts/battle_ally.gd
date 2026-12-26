class_name LuckyBattleAlly
extends "res://scripts/battle_unit_base.gd"
## 实时战斗里的队伍单位（docs/020 §3 第二层）。
#
# 现在队伍只有米卡一人（单主角）。鲨鲨 / 哈士奇 / 黑猫改成词条召唤出来的
# 临时助战（docs/022 §4），用的是同一套字段，所以不需要第二套代码。
#
# 位移有三个来源，docs/022 §1：
#   - 走位：position.x
#   - 跳跃：jump_height（离地高度，代码位移，美术只负责姿态）
#   - 翻滚：dash 位移 + is_invulnerable 无敌帧

signal healed(ally, target_node)
signal dashed(ally)
## 翻滚落地切换战斗姿态：stance 为 COMBO_VARIANT_A（手）/ COMBO_VARIANT_B（脚）。
signal stance_changed(ally, stance)
## 手动普攻打中了谁（T1）。战场接它做分级命中停顿，T4 接它加连击。
signal hit_landed(target_node, damage)
## 近战暴击命中。战场接它把伤害数字标记成暴击，并做强反馈。
signal critical_hit(target_node, damage)
## 蓄力完成。战场负责结算全场伤害和反馈。
signal charge_fired(ally)
signal attack_started(ally, move_id)
signal attack_sub_hit_started(ally, move_id, hit_index)
signal follow_started(ally, target_node)
## 落地（game-feel：small 档的落地灰）。跳跃本身没有反馈，落下来会有。
signal landed(ally)
## Boss 强普攻命中后的倒地 / 触地弹跳 / 起身，战场用它播反馈。
signal knocked_down(ally)
signal knockdown_bounced(hero, bounce_index)
signal got_up(ally)
## 翻滚无敌帧擦过普通敌弹或近战挥击的轻量极限闪避。
signal graze_dodged(ally)
## 完美闪避后的反击强化命中。
signal counter_strike_landed(target_node, damage)
## 滞空主动下劈砸地落地。
signal air_dive_landed(ally)
## 主动切姿后 1.5s 换姿势能强化命中（持有「双姿同花」时必暴击并带气波）。
signal stance_surge_landed(target_node, damage, flush_triggered)
## 「幸运六面」每第 6 击触发头顶像素骰子爆发（die_face = 1..6）。
signal lucky_six_triggered(target_node, die_face, bonus_damage)

const ROLE_MELEE := "melee"
const ROLE_HEALER := "healer"

const ACTOR_SIZE := Vector2(136.0, 208.0)
## LuckyBattleActor 的脚底固定在自身局部坐标 y=196（格越大越往上长，脚底不变）。
const FOOT_OFFSET := 196.0

const GRAVITY := 1500.0
const JUMP_SPEED := 620.0
const DASH_SPEED := 900.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 0.85
## 1B 投掷火球：开局自带，冷却 6 秒。
const THROW_COOLDOWN := 6.0
const THROW_CAST_LOCK := 0.32
## 二期 2A 重击：独立冷却，不占用 J 的 A/B 连招。
const HEAVY_COOLDOWN := 4.0
## 蓄力冲击：按住蓄满 1.2 秒后释放；狗光环把冷却从 12 秒降到 9.6 秒。
const CHARGE_TIME := 1.2
const CHARGE_COOLDOWN := 12.0
## 纵深（前后）方向的移动速度比左右慢，跑起来更像"在路面上侧身"。
const DEPTH_SPEED := 0.6

# ── 手动普攻（任务书 T1）─────────────────────────────────────────
const AllyMoveDirector = preload("res://scripts/battle_ally_move_director.gd")
const AllyAttackDirector = preload("res://scripts/battle_ally_attack_director.gd")
const AllySkillDirector = preload("res://scripts/battle_ally_skill_director.gd")
const AllyMobilityDirector = preload("res://scripts/battle_ally_mobility_director.gd")
const AllyFollowDirector = preload("res://scripts/battle_ally_follow_director.gd")
const AllyDamageDirector = preload("res://scripts/battle_ally_damage_director.gd")
const AllyTraitDirector = preload("res://scripts/battle_ally_trait_director.gd")
const AllyLocomotionDirector = preload("res://scripts/battle_ally_locomotion_director.gd")
const AllyBufferDirector = preload("res://scripts/battle_ally_buffer_director.gd")
const COMBO_VARIANT_A := AllyMoveDirector.COMBO_VARIANT_A
const COMBO_VARIANT_B := AllyMoveDirector.COMBO_VARIANT_B
const COMBO_CORE_END := AllyMoveDirector.COMBO_CORE_END
const COMBO_A_AIR_START := AllyMoveDirector.COMBO_A_AIR_START
const COMBO_A_IDS := AllyMoveDirector.COMBO_A_IDS
const COMBO_B_IDS := AllyMoveDirector.COMBO_B_IDS
const MOVE_AERIAL := AllyMoveDirector.MOVE_AERIAL
const MOVE_DASH_SLASH := AllyMoveDirector.MOVE_DASH_SLASH
const MOVE_HEAVY := AllyMoveDirector.MOVE_HEAVY
## 连招窗口：一段收招之后这么久之内再按攻击才接下一段，否则归零。
const COMBO_WINDOW := 0.28
## 判定盒的默认前伸距离（.tres 里的 reach 优先）。
const ATTACK_REACH := 118.0
## 纵深容差：body_rect 是竖直薄片，判不出前后（代码地图 §三），
## 所以矩形相交之外还要单独卡一道 lane 距离，不然隔着两条带也能打到。
const ATTACK_DEPTH := 46.0
## 普攻目标感知垫步：只追正前方且同一条带附近的目标，太远不自动贴近。
const ASSIST_TRIGGER_RANGE := 230.0
const ASSIST_TRIGGER_DEPTH := 48.0
const ASSIST_HIT_MARGIN := 0.5
## 没有配 assist_step 的普通招式也补一小步：解决“差一点点够不到”的空挥。
const DEFAULT_ASSIST_STEP := 26.0
## F 追猎：只接屏幕附近的目标；到达攻击距离后自动出第一段普攻。
const FOLLOW_MAX_RANGE := 560.0
const FOLLOW_STOP_DISTANCE := 138.0
const FOLLOW_MIN_SPEED := 320.0
const FOLLOW_SPEED_MULTIPLIER := 1.35
## 「扇形斩」每侧额外放宽的纵深；判定中心距最多到 46 + 58 = 104px。
const CLEAVE_DEPTH_BONUS := 58.0
## 玩家被击中的硬直（T2）：比敌人短得多，而且翻滚能取消。
const HERO_HITSTUN := 0.08
## 强普攻击倒后的完整倒地时长；期间玩家不能操作，也不会被普通攻击继续锁血。
const KNOCKDOWN_TIME := 1.35
## 起身后的短无敌，避免刚站起来又被同一套攻击压回去。
const GETUP_INVULNERABLE_TIME := 0.55
## 米卡脚底血条仅受击后短暂露出，总时长 1.5s（末尾 0.35s 淡出）。
const FOOT_HP_REVEAL_TIME := 1.5
const FOOT_HP_FADE_TIME := 0.35
var hero_key := "mika"
var _foot_hp_reveal := 0.0
var display_name := "米卡"
var role := ROLE_MELEE
## 米卡当前只有近战数值。
var atk_melee := 6
var heal := 0
## 近战暴击概率（后续近战卡使用）。
var crit_chance_melee := 0.0
var attack_range := 120.0
var move_speed := 190.0
var attack_cooldown := 1.1
## 牵引绳：队伍最多往前推进多少像素，避免全队冲出去把"敌人走过来"变成"我冲过去"。
var leash := 200.0
## 跟班槽位索引（战场指派）：>=0 表示这是召唤物，走跟随/牵绳 AI；米卡为 -1。
var follow_slot := -1
## 槽位的世界坐标，每帧由战场按米卡位置刷新。
var slot_target := Vector2.ZERO
var home_x := 0.0
## 累计受到的伤害（成就"毫发无伤"要用）。
var damage_taken := 0
## 临时召唤单位的存活时间；0 = 永久（米卡本人）。
var lifetime := 0.0

## 由战场每帧指派：最近的目标（敌人）。敌人从右边来，队伍在左边。
var current_target: Node2D = null
## F 追猎的目标。移动键或目标死亡会立刻取消，避免系统抢走玩家控制。
var _follow_target: Node2D = null
var _follow_active := false

# ── 手动普攻 / 受击状态（T1 + T2）─────────────────────────────────
## 0 = 没在攻击；1~5 = 当前（或刚打完）那一段。
var combo_index := 0
## "" / "A" / "B"。当前这条连招走的路线；起手时从 combat_stance 取。
var combo_variant := ""
## 持久战斗姿态：翻滚落地切换，连招结束不消失；setup() 重置为手姿态。
var combat_stance := COMBO_VARIANT_A
## 测试/调试用：设置后只消费一次，下一条连招按指定 A/B 起手。
var forced_combo_variant := ""
## 连招窗口倒计时。
var combo_timer := 0.0
## "" / "startup" / "active" / "recovery"
var attack_state := ""
## 受击硬直剩余时间（>0 不能出手/走位）的公共逻辑在 LuckyBattleUnit。
## 当前 A/B 链的帧数据，setup() 时从 .tres 读进来。
var moves: Array = []
var combo_a_moves: Array = []
var combo_b_moves: Array = []
## 当前连段锁定的目标；目标死亡前不因最近敌人变化而中途换人。
var _combo_target: Node2D = null

## 击倒状态（只有 Boss 强普攻会进入）。is_alive 在倒地期间仍为 true。
var is_knocked_down := false
var knockdown_timer := 0.0
var getup_invulnerable_timer := 0.0
var knockdown_count := 0
## 最近一次受击被推飞的水平方向：攻击源在右侧为 -1.0 向左飞，反之 +1.0。
var last_hit_dir_x: float = -1.0
var _kd_vel_x: float = 0.0
var _kd_air_vel: float = 0.0
var _kd_bounces: int = 0
var _push_slide_vel_x: float = 0.0

var jump_height := 0.0
var is_invulnerable := false
## 四方向移动输入，由战场每帧写入（WASD / 方向键）。
var move_input := Vector2.ZERO
## 正在两条带之间滑步：表现层把待机替换成走路，避免换带看起来像冰面滑行。
var lane_sliding := false
var min_x := 40.0
var max_x := 1560.0
## 默认路面纵深与 realtime_battle 的 ROAD_FAR_Y / ROAD_NEAR_Y 对齐；
## 训练场/战斗都会在开场用 set_bounds 覆盖成各自的实际边界。
var min_y := -56.0
var max_y := 97.6

var _cooldown_left := 0.0
var _heal_cooldown := 0.0
## 近战挥击的命中延迟：用战斗时钟计时，这样倍速和暂停都对得上，
## 也不依赖引擎的真实时间。
var _pending_target: Node2D = null
var _pending_delay := 0.0
var _pending_damage := 0
var _jump_velocity := 0.0
var _dash_time := 0.0
var _dash_cooldown := 0.0
var _dash_cooldown_base := DASH_COOLDOWN
## 翻滚中提前按 J 的缓冲：没买冲刺斩时，落地自动出当前姿态的第一段。
var _roll_attack_buffered := false
var _throw_cooldown := 0.0
var _throw_cast_lock := 0.0
var _heavy_cooldown := 0.0
var _heavy_move = null
var has_charge_shot := true
var has_charge_shot_upgrade := false
var _charge_holding := false
var _charge_input_held := false
var _charge_fired_latch := false
var _charge_elapsed := 0.0
var _charge_cooldown := 0.0
## 记录本次释放时实际使用的总冷却，狗离场后 HUD 不会突然换分母。
var _charge_cooldown_total := CHARGE_COOLDOWN
var _dash_dir := Vector2.RIGHT
var _facing_right := true
var _shadow: Polygon2D = null
## 正在打的那一段的帧数据。
var _attack_move = null
## 当前阶段（起手/判定/收招）的剩余时间。
var _attack_phase := 0.0
## 本段已经打中过谁：一次挥击里同一个目标只结算一次。
var _attack_hit_ids := {}
## 出招期间按下的攻击键：收招瞬间接下一段，既不吃键也不会变快。
var _attack_buffered := false
## 这一段是否归连招管：手动普攻 true；自动挥击和招式卡 false（不占也不清 combo_index）。
var _attack_uses_combo := true
## 多段判定（T5）：已经打出去几下、离下一还有多久。
var _attack_sub_hits := 0
var _attack_sub_timer := 0.0
## 出招位移（冲刺斩）剩余距离。
var _attack_advance_left := 0.0
## 本次实际生效的总位移：advance 与目标感知垫步取较大值，不叠加。
var _attack_advance_total := 0.0
## 击飞敌人后的浮空追击窗口（秒）：A3 或重击把敌人挑飞后，下次按 J 自动起跳接 A5 空中三连。
var _launch_air_followup_timer := 0.0
## 当前攻击段是否至少命中过一个目标（用于收招取消判定）。
var _attack_hit_landed_this_segment := false
## 完美闪避后的反击强化窗口（秒）：下一记近战必暴且伤害 ×1.5。
var counter_buff_timer := 0.0
## 「闪避反击」★2+ 完美闪避清零重击冷却后的 3 秒重击增伤窗口。
var dodge_heavy_buff_timer := 0.0
## 轻量极限闪避冷却，避免密集弹幕一帧连刷。
var _graze_cooldown := 0.0
## 翻滚刚结束标记：战场下一帧据此同步离散换带索引，消除跨带翻滚回弹。
var _just_finished_dash := false
## F 追猎刚结束标记：战场下一帧同步离散带索引，防止跨带追猎结束后回弹原带。
var _just_finished_follow := false
## 主动切姿（Q / LT）后的换姿势能窗口（1.5s 内首击伤害 +20%；双姿同花额外必暴击）。
var stance_surge_timer := 0.0
var _stance_cooldown := 0.0
## 「幸运六面」词条的近战命中计数。
var _lucky_hit_counter := 0
## 当前激活的 4 大流派共鸣等级（{"lucky":0..3, "aerial":0..3, "brawler":0..3, "guardian":0..3}）。
var synergy_levels: Dictionary = {}
## 各机制核心词条的当前星级计数（card_id -> int，未持有时不存在）。
var trait_stars: Dictionary = {}

# ── T5 招式卡 ──────────────────────────────────────────────────────
## 解锁标记：没买卡就按不出来（任务书 T5 验收项）。
var has_aerial_followup := false
var has_dash_attack := false
var has_dash_shield := false
var has_kill_shield := false
var _aerial_move = null
var _dash_move = null
var _swoop_move = null
var _air_dive_active := false

# ── 黄 / 红词条卡 ──────────────────────────────────────────────────
var melee_reach_bonus := 0.0
var melee_knockback_scale := 1.0
var melee_attack_speed_scale := 1.0
var has_lifesteal := false
var dash_slash_damage_scale := 1.0
var heavy_damage_scale := 1.0
## 二期 2B：暴击倍率独立于概率，后续卡只改数值。
var melee_crit_multiplier := 2.0
var has_cleave := false
var has_combo_finisher := false
var has_domino_blast := false
var has_fireball_ricochet := false
var has_dodge_reset_heavy := false
var has_air_slam_wave := false
var has_lucky_six := false
var has_dodge_luck_drop := false
var has_stance_flush := false
var _stance_flush_cd := 0.0
var _lifesteal_cooldown := 0.0
## 扩充流派词条的独立成长系数（放开限购后用温和增量长线叠加）。
var fireball_damage_scale := 1.0
var fireball_cooldown_scale := 1.0
var charge_damage_scale := 1.0
var charge_speed_scale := 1.0
var flat_damage_reduction := 0
var pet_damage_scale := 1.0
var pet_speed_scale := 1.0
var air_damage_scale := 1.0
var combo_surge_stacks := 0
var luck_bonus_flat := 0


var _move_director = null
var _attack_director = null
var _skill_director = null
var _mobility_director = null
var _follow_director = null
var _damage_director = null
var _trait_director = null
var _locomotion_director = null
var _buffer_director = null


func _init() -> void:
	_move_director = AllyMoveDirector.new(self)
	_attack_director = AllyAttackDirector.new(self)
	_skill_director = AllySkillDirector.new(self)
	_mobility_director = AllyMobilityDirector.new(self)
	_follow_director = AllyFollowDirector.new(self)
	_damage_director = AllyDamageDirector.new(self)
	_trait_director = AllyTraitDirector.new(self)
	_locomotion_director = AllyLocomotionDirector.new(self)
	_buffer_director = AllyBufferDirector.new(self)
	hp = 50
	max_hp = 50


func setup(spec: Dictionary) -> void:
	hero_key = String(spec.get("key", "mika"))
	display_name = String(spec.get("name", hero_key))
	role = String(spec.get("role", ROLE_MELEE))
	max_hp = maxi(1, int(spec.get("hp", 50)))
	hp = max_hp
	var base_atk := maxi(0, int(spec.get("atk", 6)))
	atk_melee = maxi(0, int(spec.get("atk_melee", base_atk)))
	crit_chance_melee = clampf(float(spec.get("crit_chance_melee", 0.0)), 0.0, 1.0)
	heal = maxi(0, int(spec.get("heal", 0)))
	attack_range = float(spec.get("range", 120.0))
	move_speed = float(spec.get("speed", 190.0))
	attack_cooldown = float(spec.get("cooldown", 1.1))
	lifetime = float(spec.get("lifetime", 0.0))
	position = Vector2(float(spec.get("x", 200.0)), float(spec.get("y", 0.0)))
	home_x = position.x
	leash = float(spec.get("leash", 200.0))
	last_hit_dir_x = -1.0
	_kd_vel_x = 0.0
	_kd_air_vel = 0.0
	_kd_bounces = 0
	_push_slide_vel_x = 0.0
	_attack_hit_landed_this_segment = false
	counter_buff_timer = 0.0
	dodge_heavy_buff_timer = 0.0
	_graze_cooldown = 0.0
	_just_finished_dash = false
	_just_finished_follow = false
	has_charge_shot = true
	has_charge_shot_upgrade = false
	_charge_input_held = false
	_charge_fired_latch = false
	_air_dive_active = false
	stance_surge_timer = 0.0
	_stance_cooldown = 0.0
	_stance_flush_cd = 0.0
	_lucky_hit_counter = 0
	synergy_levels = {}
	trait_stars = {}
	fireball_damage_scale = 1.0
	fireball_cooldown_scale = 1.0
	charge_damage_scale = 1.0
	charge_speed_scale = 1.0
	flat_damage_reduction = 0
	pet_damage_scale = 1.0
	pet_speed_scale = 1.0
	air_damage_scale = 1.0
	combo_surge_stacks = 0
	luck_bonus_flat = 0
	if _buffer_director != null:
		_buffer_director.clear()
	if _locomotion_director != null:
		_locomotion_director.reset()
	var summon_unit: bool = hero_key != "mika" or lifetime > 0.0 or follow_slot >= 0 or bool(spec.get("is_summon", false))
	auto_free_on_death = summon_unit
	_load_moves()
	# 每次上场（含关卡重开）都回到手姿态；波次之间英雄不重建，姿态自然延续。
	combat_stance = COMBO_VARIANT_A
	_foot_hp_reveal = 0.0
	_build_actor(float(spec.get("scale", 1.0)))
	if actor != null:
		actor.set_hp(hp, max_hp)


func _build_actor(visual_scale: float) -> void:
	_build_shadow(visual_scale)
	actor = LuckyBattleActor.new()
	actor.name = "Actor_%s" % hero_key
	add_child(actor)
	actor.size = ACTOR_SIZE
	actor.position = Vector2(-ACTOR_SIZE.x * 0.5, -FOOT_OFFSET)
	var show_chrome: bool = hero_key != "mika"
	actor.configure(hero_key, display_name, false, visual_scale, show_chrome)


## 2.5D 影子：双层贴地椭圆（外柔影 + 内接地点），跳跃时留在原地并按高度缩小变淡（F2）。
func _build_shadow(visual_scale: float = 1.0) -> void:
	var is_summon: bool = hero_key != "mika"
	var outer_rad: Vector2 = (Vector2(40.0, 12.0) if is_summon else Vector2(54.0, 17.0)) * visual_scale
	var inner_rad: Vector2 = (Vector2(24.0, 7.0) if is_summon else Vector2(34.0, 10.0)) * visual_scale
	_shadow = LuckyBattleFx.make_ellipse(outer_rad)
	_shadow.name = "Shadow"
	_shadow.color = Color(0.01, 0.02, 0.05, 0.40 if is_summon else 0.43)
	_shadow.position = Vector2(0.0, -10.0 if is_summon else -5.0)
	var core := LuckyBattleFx.make_ellipse(inner_rad)
	core.name = "ShadowCore"
	core.color = Color(0.01, 0.01, 0.03, 0.30 if is_summon else 0.34)
	_shadow.add_child(core)
	add_child(_shadow)


## 透视缩放：越靠近镜头越大。
func apply_perspective(factor: float) -> void:
	if actor != null:
		actor.set_perspective_scale(factor)


func get_display_name() -> String:
	return display_name


func is_healer() -> bool:
	return role == ROLE_HEALER


## 由战场每帧调用。
func tick(delta: float) -> void:
	if not is_alive:
		return
	_cooldown_left = maxf(0.0, _cooldown_left - delta)
	_heal_cooldown = maxf(0.0, _heal_cooldown - delta)
	_lifesteal_cooldown = maxf(0.0, _lifesteal_cooldown - delta)
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_throw_cooldown = maxf(0.0, _throw_cooldown - delta)
	_throw_cast_lock = maxf(0.0, _throw_cast_lock - delta)
	_heavy_cooldown = maxf(0.0, _heavy_cooldown - delta)
	_charge_cooldown = maxf(0.0, _charge_cooldown - delta)
	if hero_key == "mika" and _foot_hp_reveal > 0.0:
		_foot_hp_reveal = maxf(0.0, _foot_hp_reveal - delta)
		if actor != null:
			if _foot_hp_reveal <= 0.0:
				actor.set_hp_only_visible(false, 1.0)
			elif _foot_hp_reveal < FOOT_HP_FADE_TIME:
				actor.set_hp_only_visible(true, _foot_hp_reveal / FOOT_HP_FADE_TIME)
			else:
				actor.set_hp_only_visible(true, 1.0)
	_launch_air_followup_timer = maxf(0.0, _launch_air_followup_timer - delta)
	var had_counter_buff: bool = counter_buff_timer > 0.0
	counter_buff_timer = maxf(0.0, counter_buff_timer - delta)
	dodge_heavy_buff_timer = maxf(0.0, dodge_heavy_buff_timer - delta)
	_graze_cooldown = maxf(0.0, _graze_cooldown - delta)
	stance_surge_timer = maxf(0.0, stance_surge_timer - delta)
	_stance_cooldown = maxf(0.0, _stance_cooldown - delta)
	_stance_flush_cd = maxf(0.0, _stance_flush_cd - delta)
	if had_counter_buff and counter_buff_timer <= 0.0 and actor != null and not is_dashing():
		actor.modulate = Color.WHITE
	# 受击或被击倒会立即夺回控制权，追猎不能顶着硬直继续往前冲。
	if _follow_active and (is_knocked_down or hitstun > 0.0):
		_cancel_follow()
	_tick_charge(delta)
	var had_getup_invuln: bool = getup_invulnerable_timer > 0.0
	getup_invulnerable_timer = maxf(0.0, getup_invulnerable_timer - delta)
	if getup_invulnerable_timer > 0.0:
		_apply_getup_blink(getup_invulnerable_timer)
	elif had_getup_invuln:
		_restore_getup_blink()
	if is_knocked_down:
		if _buffer_director != null:
			_buffer_director.clear()
		_tick_shield(delta)
		if _damage_director.tick_knockdown_motion(delta):
			knockdown_bounced.emit(self, _kd_bounces)
		knockdown_timer = maxf(0.0, knockdown_timer - delta)
		if knockdown_timer <= 0.0:
			_get_up()
		return
	if absf(_push_slide_vel_x) > 0.01:
		if is_dashing():
			_push_slide_vel_x = 0.0
		else:
			position.x = clampf(position.x + _push_slide_vel_x * 2.35 * delta, min_x, max_x)
			_push_slide_vel_x = move_toward(_push_slide_vel_x, 0.0, 980.0 * delta)
	_tick_hitstun(delta)
	_tick_shield(delta)
	_tick_attack(delta)
	_tick_pending_hit(delta)
	_tick_jump(delta)
	_tick_dash(delta)
	if _buffer_director != null:
		_buffer_director.tick(delta)
	if counter_buff_timer > 0.0 and actor != null and not is_dashing():
		actor.modulate = Color(1.08, 1.15, 1.0, 1.0)
	if lifetime > 0.0:
		lifetime -= delta
	# 追猎只在按键后接管一段路；玩家一推方向键就立即交还控制权。
	if _follow_active:
		if move_input != Vector2.ZERO:
			_cancel_follow()
		elif _tick_follow(delta):
			return
	# 召唤物：牵绳内有敌人就贴近开打，否则回到米卡身边的跟班槽位。
	if follow_slot >= 0:
		_tick_summon(delta)
		return
	if role == ROLE_HEALER:
		_set_anim("idle")
		return
	_apply_movement(delta)
	if move_input == Vector2.ZERO:
		_set_anim("idle")
	if current_target == null or not is_instance_valid(current_target):
		current_target = null
		return
	var to_target: Vector2 = current_target.position - position
	var distance := to_target.length()
	if distance <= attack_range:
		# 自动攻击降级（T1 §6）：出招期间不自动开火，手动打有优先权；
		# 米卡现在是纯手动近战：自动挥击会把玩家按下的节奏抢走。
		if hero_key != "mika" and _cooldown_left <= 0.0 and attack_state == "":
			_auto_attack(current_target)


## 召唤物 AI 与走位：实现整体搬到 BattleAllyLocomotionDirector，这里只留薄委托。
func _tick_summon(delta: float) -> void:
	_locomotion_director.tick_summon(delta)


func _steer_to_slot(delta: float) -> void:
	_locomotion_director.steer_to_slot(delta)


func _steer_toward(point: Vector2, delta: float, steer_speed: float = -1.0) -> void:
	_locomotion_director.steer_toward(point, delta, steer_speed)


func _apply_movement(delta: float) -> void:
	_locomotion_director.apply_movement(delta)


## 换带滑步期间把待机升级成走路动画；出招锁仍然优先，不抢攻击条带。
func _set_anim(state: String) -> void:
	if state == "idle" and lane_sliding:
		state = "walk"
	super._set_anim(state)


func set_bounds(left: float, right: float, near_y: float, far_y: float) -> void:
	min_x = left
	max_x = right
	min_y = far_y
	max_y = near_y


func _set_facing(right: bool) -> void:
	if attack_state != "":
		# 出招期间朝向锁死：不然边走边打时判定盒会跟着翻身，打到背后去。
		return
	if right == _facing_right:
		return
	_facing_right = right
	if actor != null:
		actor.set_facing_right(right)


func _attack(target_node: Node2D) -> void:
	if not _in_melee_reach(target_node):
		return
	var dx: float = target_node.position.x - position.x
	if absf(dx) > 4.0:
		_set_facing(dx >= 0.0)
	_cooldown_left = _attack_interval()
	if actor != null:
		# 召唤物普攻压缩到 0.36s 对齐 0.26s 挥击踏步，避免 0.67s 长收尾期间一边移动一边卡在攻击姿态漂移。
		actor.play_attack("", "", 0.36)
	if _locomotion_director != null:
		_locomotion_director.notify_summon_attack(0.26)
	# 近战：挥击动作走完一半再结算，命中感和动画对上。
	_pending_target = target_node
	_pending_delay = 0.22
	_pending_damage = atk_melee


func _tick_pending_hit(delta: float) -> void:
	if _pending_delay <= 0.0:
		return
	_pending_delay -= delta
	if _pending_delay > 0.0:
		return
	var raw_target = _pending_target
	_pending_target = null
	if raw_target == null or not is_instance_valid(raw_target):
		return
	var target_node: Node2D = raw_target as Node2D
	if target_node != null and bool(target_node.get("is_alive")) \
			and _in_melee_reach(target_node) \
			and target_node.has_method("take_damage"):
		target_node.call("take_damage", _pending_damage, self)


## 读招式帧数据：优先 resources/moves/*.tres，读不到才退回兜底表。
## 召唤物也读同一套 —— 它们不会手动出招，只是省一套分支。
func _load_moves() -> void:
	_move_director.load_moves()


func _pick_combo_variant() -> String:
	return _move_director.pick_combo_variant()


func force_next_combo_variant(variant: String) -> void:
	_move_director.force_next_combo_variant(variant)


func _clear_combo_state() -> void:
	_move_director.clear_combo_state()


## 冲刺 / 击倒时把正在跑的攻击状态完整作废，避免翻滚后判定还在后台结算。
func _cancel_attack() -> void:
	_move_director.cancel_attack()


# ── 手动普攻：A/B 双路线 ─────────────────────────────────────────────
#
# 设计要点：
#   · 每段必须走完 起手 → 判定 → 收招 才能出下一段，所以连点不会变成高速伤害；
#   · 出招期间按下的键会被记住，收招瞬间接上，所以也不会"吃键"；
#   · 收招后 COMBO_WINDOW(0.28s) 内不再按键 → 连招归零；
#   · 手姿态按 J 是 A：两拳 → A3 挑空 → A4/A5 空中追击；
#   · 脚姿态按 J 是 B：高踢 → 回旋踢 → 下劈，三段打完即止；
#   · 姿态在每次翻滚落地时切换；翻滚中按 J（无冲刺斩卡）缓冲为落地首段；
#   · 判定沿用矩形（决策 D5），命中后发 hit_landed 交给战场。

## 追猎（F）：实现整体搬到 BattleAllyFollowDirector，这里只留薄委托。
func follow_input() -> bool:
	return _follow_director.follow_input()


func is_following() -> bool:
	return _follow_director.is_following()


func display_lock_target() -> Node2D:
	return _follow_director.display_lock_target()


func _nearest_follow_target() -> Node2D:
	return _follow_director.nearest_follow_target()


## 返回 true 表示这一帧由追猎接管，不再走普通移动/自动攻击。
func _tick_follow(delta: float) -> bool:
	return _follow_director.tick_follow(delta)


func _cancel_follow() -> void:
	_follow_director.cancel_follow()


## 玩家按下攻击键。由 realtime_battle._unhandled_input() 转发。
func attack_input() -> void:
	_attack_director.attack_input()


func heavy_input() -> bool:
	return _attack_director.heavy_input()


func heavy_ready() -> bool:
	return _attack_director.heavy_ready()


func heavy_cooldown_left() -> float:
	return _attack_director.heavy_cooldown_left()


func heavy_cooldown_total() -> float:
	return _attack_director.heavy_cooldown_total()


func _start_attack_segment(index: int, is_auto := false, variant := "", face_target = null) -> void:
	_attack_director._start_attack_segment(index, is_auto, variant, face_target)


func _next_combo_index() -> int:
	return _attack_director._next_combo_index()


func _target_is_alive(target) -> bool:
	return _attack_director._target_is_alive(target)


func _start_special(move, face_target = null) -> void:
	_attack_director._start_special(move, face_target)


func _begin_attack(face_target = null) -> void:
	_attack_director._begin_attack(face_target)


func _tick_attack(delta: float) -> void:
	_attack_director._tick_attack(delta)


func _tick_sub_hits(delta: float) -> void:
	_attack_director._tick_sub_hits(delta)


func _tick_advance(delta: float) -> void:
	_attack_director._tick_advance(delta)


func _target_assist_step() -> float:
	return _attack_director._target_assist_step()


func _end_attack_segment() -> void:
	_attack_director._end_attack_segment()


func _auto_attack(target_node: Node2D) -> void:
	_attack_director._auto_attack(target_node)


func _in_melee_reach(target_node: Node2D) -> bool:
	return _attack_director._in_melee_reach(target_node)


func _airborne_target(require_actual_airborne := false, reach_override: float = -1.0):
	return _attack_director._airborne_target(require_actual_airborne, reach_override)


func _scan_attack_hits() -> void:
	_attack_director._scan_attack_hits()


func _deal_melee_hit(target) -> void:
	_attack_director._deal_melee_hit(target)


func attack_rect() -> Rect2:
	return _attack_director.attack_rect()


func attack_depth() -> float:
	return _attack_director.attack_depth()


func _move_time(seconds: float) -> float:
	return _attack_director._move_time(seconds)


func _effective_melee_speed_scale() -> float:
	return _attack_director._effective_melee_speed_scale()


func current_move():
	return _attack_director.current_move()


func current_move_id() -> String:
	return _attack_director.current_move_id()


func attack_hit_index() -> int:
	return _attack_director.attack_hit_index()


func _enemy_list() -> Array:
	return _attack_director._enemy_list()

## 治疗：由战场找到最需要治疗的队友后调用。
func try_heal(target_node: Node2D) -> bool:
	if not is_alive or heal <= 0 or _heal_cooldown > 0.0 or target_node == null:
		return false
	if not is_instance_valid(target_node) or not target_node.has_method("apply_heal"):
		return false
	_heal_cooldown = _attack_interval()
	if actor != null:
		actor.play_cast()
	target_node.call("apply_heal", maxi(1, heal))
	healed.emit(self, target_node)
	return true


## 跳跃 / 翻滚 / 姿态切换：实现整体搬到 BattleAllyMobilityDirector，这里只留薄委托。
func jump() -> bool:
	return _mobility_director.jump()


func _tick_jump(delta: float) -> void:
	_mobility_director.tick_jump(delta)


func dash(direction: Vector2 = Vector2.RIGHT) -> bool:
	return _mobility_director.dash(direction)


func _tick_dash(delta: float) -> void:
	_mobility_director.tick_dash(delta)


func is_dashing() -> bool:
	return _mobility_director.is_dashing()


func _toggle_stance() -> void:
	_mobility_director.toggle_stance()


func stance_switch_input() -> bool:
	return _mobility_director.stance_switch_input()


func synergy_level(archetype: String) -> int:
	return int(synergy_levels.get(archetype, 0))


func reset_stance() -> void:
	_mobility_director.reset_stance()


func dash_cooldown_left() -> float:
	return _mobility_director.dash_cooldown_left()


func dash_cooldown_total() -> float:
	return _mobility_director.dash_cooldown_total()


## 投掷火球（1B）与蓄力冲击：实现整体搬到 BattleAllySkillDirector，这里只留薄委托。
func throw_ready() -> bool:
	return _skill_director.throw_ready()


func begin_throw() -> bool:
	return _skill_director.begin_throw()


func throw_cooldown_left() -> float:
	return _skill_director.throw_cooldown_left()


func throw_cooldown_total() -> float:
	return _skill_director.throw_cooldown_total()


func charge_ready() -> bool:
	return _skill_director.charge_ready()


func begin_charge() -> bool:
	return _skill_director.begin_charge()


func set_charge_input_held(held: bool) -> void:
	_skill_director.set_charge_input_held(held)


func release_charge() -> void:
	_skill_director.release_charge()


func charge_progress() -> float:
	return _skill_director.charge_progress()


func is_charging() -> bool:
	return _skill_director.is_charging()


func charge_cooldown_left() -> float:
	return _skill_director.charge_cooldown_left()


func charge_cooldown_total() -> float:
	return _skill_director.charge_cooldown_total()


func _tick_charge(delta: float) -> void:
	_skill_director.tick_charge(delta)


func _cancel_charge() -> void:
	_skill_director.cancel_charge()


func facing_right() -> bool:
	return _facing_right


## 受击 / 倒地 / 起身：实现整体搬到 BattleAllyDamageDirector，这里只留薄委托。
func take_damage(amount: int, source = null, hit_options: Dictionary = {}) -> void:
	_damage_director.take_damage(amount, source, hit_options)


func _begin_knockdown() -> void:
	_damage_director.begin_knockdown()


func _get_up() -> void:
	_damage_director.get_up()


## 99B 破壳爆发等无伤震波推离：0 伤害、不改 hp、不进倒地，仅打断出招并高阻尼滑退约 130~150px。
func apply_shockwave_push(from_pos: Vector2, speed: float = 340.0) -> void:
	if not is_alive or is_invulnerable or is_knocked_down:
		return
	_cancel_follow()
	_cancel_charge()
	if attack_state != "":
		_cancel_attack()
	var dir_x: float = -1.0 if from_pos.x >= position.x else 1.0
	last_hit_dir_x = dir_x
	_set_facing(from_pos.x >= position.x)
	_push_slide_vel_x = dir_x * speed
	hitstun = maxf(hitstun, 0.22)
	if actor != null:
		actor.play_hit(0.24)


## 战败慢镜期间继续推进米卡被击飞的水平滑行与触地小弹跳。
func tick_post_death(delta: float) -> void:
	if is_alive or delta <= 0.0:
		return
	if _damage_director.tick_knockdown_motion(delta):
		knockdown_bounced.emit(self, _kd_bounces)


func _play_death_down() -> void:
	if actor == null:
		return
	if not auto_free_on_death:
		actor.play_hero_down()
	else:
		actor.play_down()


func _apply_getup_blink(time_left: float) -> void:
	if actor == null or actor.sprite == null or actor.is_placeholder_visual():
		return
	var elapsed: float = maxf(0.0, GETUP_INVULNERABLE_TIME - time_left)
	# 18Hz 方波闪烁：在 0.38 与 1.0 不透明度之间交替，带微亮薄荷白高光提示起身无敌窗。
	if sin(elapsed * TAU * 18.0) >= 0.0:
		actor.sprite.modulate = Color(1.08, 1.18, 1.14, 1.0)
	else:
		actor.sprite.modulate = Color(0.94, 1.06, 1.03, 0.38)


func _restore_getup_blink() -> void:
	if actor == null or actor.sprite == null:
		return
	actor.sprite.modulate = LuckyBattleActor.PLACEHOLDER_MODULATE if actor.is_placeholder_visual() else Color.WHITE


## 身体矩形（2.5D 判定用）：跳跃时要抬起来，不然"跳起来躲子弹"不成立。
func body_rect(_lift: float = 0.0) -> Rect2:
	return super.body_rect(jump_height)


## 守护协战 2 件共鸣：所有护盾量与护盾上限 +30%。
func grant_shield(amount: int, cap: int, duration: float = 0.0, source_id: String = "default") -> int:
	if synergy_level("guardian") >= 2:
		amount = int(round(float(amount) * 1.30))
		cap = int(round(float(cap) * 1.30))
	return super.grant_shield(amount, cap, duration, source_id)


## 回满（进商店的 15% 回复走 apply_heal，这里是极端情况用）。
func heal_to_full() -> void:
	hp = max_hp
	if actor != null:
		actor.set_hp(hp, max_hp)


func _attack_interval() -> float:
	var multiplier := 1.0
	if hero_key == "mika":
		multiplier = 1.0 / maxf(0.01, _effective_melee_speed_scale())
	return attack_cooldown * multiplier


func _knockback_multiplier() -> float:
	return 1.40 if hero_key == "mika" and _has_active_summon("shark") else 1.0


func _has_active_summon(summon_key: String) -> bool:
	if battle == null or not is_instance_valid(battle) or not battle.has_method("has_active_summon"):
		return false
	return bool(battle.call("has_active_summon", summon_key))


## 词条应用与全量重算：实现整体搬到 BattleAllyTraitDirector，这里只留薄委托。
func apply_trait(trait_id: String) -> bool:
	return _trait_director.apply_trait(trait_id)


func rebuild_traits(trait_ids: Array) -> void:
	_trait_director.rebuild_traits(trait_ids)


## 出招期间动画归 attack 槽管（表现层 play_attack 自己会收回 idle）。
func _anim_locked() -> bool:
	return attack_state != "" or is_knocked_down or _throw_cast_lock > 0.0 or _charge_holding


## 动作预输入缓冲与收招取消薄委托（P0 手感升级）。
func buffer_action(action: String, payload: Dictionary = {}) -> void:
	if _buffer_director != null:
		_buffer_director.queue_action(action, payload)


func clear_action_buffer() -> void:
	if _buffer_director != null:
		_buffer_director.clear()


func buffered_action() -> String:
	return _buffer_director.buffered_action() if _buffer_director != null else ""


func can_recovery_cancel(action: String) -> bool:
	return bool(_attack_director.can_recovery_cancel(action))


func grant_counter_buff(duration: float = 2.5) -> void:
	counter_buff_timer = maxf(counter_buff_timer, duration)


func star_of(card_id: String) -> int:
	var n: int = int(trait_stars.get(card_id, 0))
	if n <= 0:
		return 0
	return maxi(1, n)


func consume_just_finished_dash() -> bool:
	if not _just_finished_dash:
		return false
	_just_finished_dash = false
	return true


func consume_just_finished_follow() -> bool:
	if not _just_finished_follow:
		return false
	_just_finished_follow = false
	return true


func trigger_graze_dodge() -> bool:
	if not is_alive or not is_invulnerable or _graze_cooldown > 0.0:
		return false
	_graze_cooldown = 0.6
	graze_dodged.emit(self)
	return true
