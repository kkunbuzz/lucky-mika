class_name LuckyBattleProjectile
extends Node2D
## 弹道节点。
#
# docs/020 §3 第二层：弹道必须是独立节点，不能只是扣血。
# 子弹自己飞，命中才结算 —— 这样"看到子弹飞过去"的紧张感才成立。
#
# 坐标约定：弹道、敌人、队伍单位都是同一个 field（Node2D）的子节点，
# 所以彼此的 position 是同一套局部坐标，可以直接相减算方向。

signal impact(target_node, damage)
## 每真正打中一个目标发一次（穿透会发多次），投掷技能用它加连击。
signal hit(target_node, damage)

const CHEST_OFFSET := -95.0
const HIT_RADIUS := 12.0

var speed := 620.0
var damage := 4
var hostile := true
var target: Node2D = null
var target_point := Vector2.ZERO
## 依次命中的目标（穿透用）。第一个就是当前目标。
var targets: Array = []
var target_index := 0
## 还能额外贯穿几个敌人。
var pierce := 0
## 暴击子弹（双倍伤害，金色）。
var crit := false
## 是否追踪目标。敌弹不追踪 —— 玩家靠走位和跳跃躲开，这是操作感的来源。
var homing := true
## 是否启用 2.5D 纵深带判定（敌方直线弹开启，避免向上换带仍被邻带子弹打中）。
var check_lane_depth := false
## 命中点的横向偏移：多发散射时让每颗子弹围着一个圈命中同一目标。
var target_offset := Vector2.ZERO
## 固定飞行方向（多发散射时用）。为零则追踪目标。
var direction := Vector2.ZERO
## 抛物线模式（投弹机）：gravity > 0 时按初速度积分，落点固定。
var gravity := 0.0
var launch_velocity := Vector2.ZERO
var flight_time := 0.0
var elapsed := 0.0
## 落点爆炸半径（投弹机）。大于 0 时由战场负责范围结算。
var impact_radius := 0.0
## 地面预警圈：落弹前告诉玩家「这里要炸」。
var telegraph: Node2D = null
## 黄/红词条卡的命中效果。分裂弹自身关闭 can_split，避免无限连锁。
var source: Node2D = null
var can_split := false
var execute_bonus := false
var launch_round := false
## 玩家投掷物：按命中次序衰减伤害（如 [1.0, 0.7, 0.5]）。
var damage_scales: Array = []
## 对远程/炮兵单位的伤害倍率（1.0 = 不额外加成）。
var ranged_multiplier := 1.0
## 对 Boss 的伤害倍率（1.0 = 不额外加成）。
var boss_multiplier := 1.0
## 自定义特效颜色；透明 = 按敌我默认配色。
var visual_color := Color.TRANSPARENT
## 最后一颗真正命中的目标；战场用它生成分裂弹和延迟摔伤。
var last_hit_victim = null

var _life := 3.2
var _trail: Line2D = null
## 命中结算只允许一次：queue_free 要到帧末才生效，中间这一帧不能再打一次。
var _resolved := false
## 已经打中几个目标（衰减倍率按这个走）。
var _hits_done := 0


func _ready() -> void:
	z_index = 20
	# 时间缩放由战场统一控制，这里不自己走 _process。
	set_process(false)
	_build_visual()
	if targets.is_empty() and target != null and is_instance_valid(target):
		targets = [target]
	_refresh_target()


func _build_visual() -> void:
	var color := bullet_color()
	if crit:
		color = Color(1.0, 0.86, 0.28)
	add_child(LuckyBattleFx.make_glow_shape(color, 15.0))
	add_child(LuckyBattleFx.make_bullet_shape(color, 8.0))
	_trail = Line2D.new()
	_trail.width = 3.0
	_trail.default_color = Color(color.r, color.g, color.b, 0.45)
	_trail.z_index = -1
	add_child(_trail)


## 由战场每帧调用（而不是自己 _process），这样倍速/暂停都能统一生效。
func advance(delta: float) -> void:
	if _resolved:
		return
	_life -= delta
	if _life <= 0.0:
		_expire()
		return
	if flight_time > 0.0:
		# 抛物线：不追踪，按初速度 + 重力积分，飞满 flight_time 就落地。
		elapsed += delta
		position += launch_velocity * delta
		launch_velocity += Vector2(0.0, gravity) * delta
		_push_trail()
		if elapsed >= flight_time:
			_impact()
		return
	var aim_point := target_point
	var fixed := direction != Vector2.ZERO
	if homing:
		_refresh_target()
		if target == null:
			_expire()
			return
		aim_point = target.position + Vector2(0.0, CHEST_OFFSET) + target_offset
	var to_target := aim_point - position
	if fixed:
		to_target = direction.normalized() * 900.0
	var distance := to_target.length()
	if not fixed and distance <= HIT_RADIUS:
		_impact()
		return
	position += to_target.normalized() * speed * delta
	# 直线弹（敌弹）逐帧用身体矩形判定：玩家走开了就打不到。
	if fixed and target != null and is_instance_valid(target) and _hits_victim(target):
		_impact()
		return
	_push_trail()


func bullet_color() -> Color:
	if visual_color.a > 0.0:
		return visual_color
	if crit:
		return Color(1.0, 0.86, 0.28)
	# 色彩纪律（docs/027 §8）：敌弹统一品红/红，玩家弹薄荷/青绿，0.2s 内可区分。
	return Color("#FB4F83") if hostile else Color("#6AE1CC")


## 推进到下一个还活着的目标。
func _refresh_target() -> void:
	while target_index < targets.size():
		var candidate = targets[target_index]
		if candidate != null and is_instance_valid(candidate):
			# get() 在 Godot 4 只接受一个参数；没有这个字段时返回 null，按存活处理。
			var alive_value = candidate.get("is_alive")
			if alive_value == null or bool(alive_value):
				target = candidate
				return
		target_index += 1
	target = null


func _impact() -> void:
	if _resolved:
		return
	var victim = target
	var safe_source = source if (source != null and is_instance_valid(source)) else null
	if flight_time <= 0.0 and victim != null and is_instance_valid(victim) and victim.has_method("take_damage"):
		# 敌弹是直线飞：用身体矩形判定，打偏了（玩家已经走开）就不算命中。
		if _hits_victim(victim):
			if hostile and bool(victim.get("is_invulnerable")) and victim.has_method("trigger_graze_dodge"):
				victim.call("trigger_graze_dodge")
			var hp_before := int(victim.get("hp"))
			var dealt := _damage_for(victim)
			if launch_round and last_hit_victim == null:
				# 900 初速 / 1500 重力 = 1.2 秒滞空；落地摔伤由战场计时结算。
				victim.call("take_damage", dealt, safe_source,
					{"hitstun": 0.18, "launch": 900.0})
			else:
				victim.call("take_damage", dealt, safe_source)
			if is_instance_valid(victim) and int(victim.get("hp")) < hp_before:
				last_hit_victim = victim
				_hits_done += 1
				hit.emit(victim, hp_before - int(victim.get("hp")))
	if flight_time <= 0.0 and pierce > 0:
		# 还能再贯穿一个：换下一个目标继续飞。
		pierce -= 1
		target_index += 1
		_refresh_target()
		if target != null and is_instance_valid(target):
			return
	_resolved = true
	impact.emit(target if is_instance_valid(target) else null, damage)
	_free_telegraph()
	var parent := get_parent()
	if parent != null:
		LuckyBattleFx.burst(parent, position, bullet_color(), 8)
	queue_free()


## 命中判定：敌弹走矩形（2.5D），我方子弹是追踪的，直接算。
func _hits_victim(victim) -> bool:
	if homing:
		return true
	if check_lane_depth:
		# 投射回地面纵深（发弹高度固定为 CHEST_OFFSET = -95），邻带间距 48px > 38px 容差，换带可干净躲弹。
		var proj_ground_y := position.y - CHEST_OFFSET
		if absf(float(victim.position.y) - proj_ground_y) > 38.0:
			return false
	if victim.has_method("body_rect"):
		var rect: Rect2 = victim.call("body_rect")
		return rect.has_point(position)
	return victim.position.distance_to(position) <= 46.0


## 伤害在命中瞬间读取目标血量：「处决弹」不能拿开火前的血量判断。
func _damage_for(victim) -> int:
	var result := damage
	if not damage_scales.is_empty():
		var index := mini(_hits_done, damage_scales.size() - 1)
		result = maxi(1, int(round(float(result) * float(damage_scales[index]))))
	if execute_bonus and victim != null and is_instance_valid(victim):
		var max_hp := maxi(1, int(victim.get("max_hp")))
		if float(int(victim.get("hp"))) / float(max_hp) < 0.25:
			result = maxi(1, int(round(float(result) * 1.40)))
	if victim != null and is_instance_valid(victim):
		var remote := false
		if victim.has_method("is_ranged") and bool(victim.call("is_ranged")):
			remote = true
		if victim.has_method("is_artillery") and bool(victim.call("is_artillery")):
			remote = true
		if remote and ranged_multiplier != 1.0:
			result = maxi(1, int(round(float(result) * ranged_multiplier)))
		if boss_multiplier != 1.0 and victim.has_method("is_boss") and bool(victim.call("is_boss")):
			result = maxi(1, int(round(float(result) * boss_multiplier)))
	return result


func _expire() -> void:
	_free_telegraph()
	var parent := get_parent()
	if parent != null:
		LuckyBattleFx.burst(parent, position, bullet_color(), 4)
	queue_free()


func _free_telegraph() -> void:
	if telegraph != null and is_instance_valid(telegraph):
		telegraph.queue_free()
	telegraph = null


func _push_trail() -> void:
	if _trail == null:
		return
	var points := _trail.points
	points.append(position)
	while points.size() > 8:
		points.remove_at(0)
	_trail.points = points
