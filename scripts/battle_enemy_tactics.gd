class_name BattleEnemyTactics
extends RefCounted
## 敌方战术性格表与纯逻辑决策助手：
## 把兵种差异（前摇、踏步、拉扯步、外圈踱步、切入换带速度、包夹倾向）和
## Boss/精英技能释放条件、99 号距离选招集中成纯数据与纯函数，
## 让 BattleEnemyAiDirector / EnemyAbilityDirector 保持薄而清晰，不污染宿主字段。

## 各兵种战术档案（按 enemy_key 命中，未列出的按 role/tier 兜底）。
const ARCHETYPE_PROFILES := {
	# 间谍机 12 号：游击刺客——快起手、大幅踏步、斜向滑步拉扯、强绕背倾向。
	"enemy_scout": {
		"windup": 0.24,
		"step_in": 24.0,
		"post_retreat_time": 0.34,
		"post_retreat_speed": 310.0,
		"post_retreat_lane_shift": true,
		"commit_lane_speed": 195.0,
		"commit_x_scale": 1.15,
		"pace_amplitude": 42.0,
		"pace_speed_scale": 0.52,
		"cooldown_jitter_min": 0.86,
		"cooldown_jitter_max": 1.12,
		"flank_bias": 0.85,
	},
	# 巡逻机 27 号：标准斗士——稳健牵制、打完小退一步、外圈试探步配合夹击。
	"enemy_worker": {
		"windup": 0.28,
		"step_in": 16.0,
		"post_retreat_time": 0.40,
		"post_retreat_speed": 115.0,
		"post_retreat_lane_shift": false,
		"commit_lane_speed": 165.0,
		"commit_x_scale": 1.10,
		"pace_amplitude": 30.0,
		"pace_speed_scale": 0.45,
		"cooldown_jitter_min": 0.88,
		"cooldown_jitter_max": 1.14,
		"flank_bias": 0.55,
	},
	# 守卫 41 号：重装坦克——前摇更重但踏步压迫强，不轻易后退，坚守正面挡线。
	"enemy_guard": {
		"windup": 0.36,
		"step_in": 22.0,
		"post_retreat_time": 0.0,
		"post_retreat_speed": 0.0,
		"post_retreat_lane_shift": false,
		"commit_lane_speed": 135.0,
		"commit_x_scale": 1.08,
		"pace_amplitude": 16.0,
		"pace_speed_scale": 0.38,
		"cooldown_jitter_min": 0.90,
		"cooldown_jitter_max": 1.12,
		"flank_bias": 0.15,
	},
	# 炮兵 78 号：远程压制——低速对齐射击带，靠墙被贴脸时换带脱身。
	"enemy_gunner": {
		"windup": 0.42,
		"step_in": 0.0,
		"post_retreat_time": 0.32,
		"post_retreat_speed": 58.0,
		"post_retreat_lane_shift": false,
		"commit_lane_speed": 88.0,
		"commit_x_scale": 1.0,
		"pace_amplitude": 22.0,
		"pace_speed_scale": 0.42,
		"cooldown_jitter_min": 0.90,
		"cooldown_jitter_max": 1.14,
		"flank_bias": 0.0,
		"ranged_align_speed": 85.0,
		"escape_lane_speed": 140.0,
	},
	# 投弹机 85 号：封路控场——轻度预判落点，被近身时优先换带撤离。
	"enemy_mortar": {
		"windup": 0.62,
		"step_in": 0.0,
		"post_retreat_time": 0.28,
		"post_retreat_speed": 50.0,
		"post_retreat_lane_shift": false,
		"commit_lane_speed": 70.0,
		"commit_x_scale": 1.0,
		"pace_amplitude": 18.0,
		"pace_speed_scale": 0.38,
		"cooldown_jitter_min": 0.90,
		"cooldown_jitter_max": 1.12,
		"flank_bias": 0.0,
		"ranged_align_speed": 0.0,
		"escape_lane_speed": 118.0,
	},
}

const DEFAULT_MINI_BOSS := {
	"windup": 0.28,
	"step_in": 20.0,
	"post_retreat_time": 0.30,
	"post_retreat_speed": 105.0,
	"post_retreat_lane_shift": false,
	"commit_lane_speed": 175.0,
	"commit_x_scale": 1.12,
	"pace_amplitude": 28.0,
	"pace_speed_scale": 0.45,
	"cooldown_jitter_min": 0.88,
	"cooldown_jitter_max": 1.12,
	"flank_bias": 0.40,
	"ranged_align_speed": 95.0,
	"escape_lane_speed": 145.0,
}

const DEFAULT_BOSS := {
	"windup": 0.28,
	"step_in": 24.0,
	"post_retreat_time": 0.26,
	"post_retreat_speed": 110.0,
	"post_retreat_lane_shift": false,
	"commit_lane_speed": 185.0,
	"commit_x_scale": 1.14,
	"pace_amplitude": 34.0,
	"pace_speed_scale": 0.48,
	"cooldown_jitter_min": 0.90,
	"cooldown_jitter_max": 1.10,
	"flank_bias": 0.35,
	"ranged_align_speed": 95.0,
	"escape_lane_speed": 150.0,
}

## 投弹机提前量上限：只给轻度预判逼玩家变奏，不让预警圈飞出视野或变得不公平。
const ARTILLERY_LEAD_TIME := 0.28
const ARTILLERY_LEAD_MAX_X := 88.0

## Boss 受压反制：连吃多段近战后略微缩短强普攻剩余冷却，防止被无限平 A 站桩打死。
const BOSS_PRESSURE_HIT_THRESHOLD := 4
const BOSS_PRESSURE_DECAY_TIME := 2.2
const BOSS_PRESSURE_SHAVE := 0.45
const BOSS_PRESSURE_MIN_TIMER := 0.25


static func profile_for(enemy_key: String, role: String, tier: String) -> Dictionary:
	if ARCHETYPE_PROFILES.has(enemy_key):
		return ARCHETYPE_PROFILES[enemy_key] as Dictionary
	if tier == "boss":
		return DEFAULT_BOSS
	if tier == "mini_boss":
		return DEFAULT_MINI_BOSS
	if role == "artillery":
		return ARCHETYPE_PROFILES["enemy_mortar"] as Dictionary
	if role == "ranged":
		return ARCHETYPE_PROFILES["enemy_gunner"] as Dictionary
	return ARCHETYPE_PROFILES["enemy_worker"] as Dictionary


static func jittered_cooldown(base_cooldown: float, profile: Dictionary) -> float:
	var lo: float = float(profile.get("cooldown_jitter_min", 0.88))
	var hi: float = float(profile.get("cooldown_jitter_max", 1.12))
	return maxf(0.15, base_cooldown * randf_range(lo, hi))


## 为远程/投弹或游击单位挑选远离目标的一条合法纵深带索引（用于靠墙脱身或斜向拉扯）。
static func pick_escape_lane(current_lane: int, target_lane: int, lane_count: int) -> int:
	if lane_count <= 1:
		return 0
	var best_lane: int = current_lane
	var best_dist: int = -1
	for lane in range(lane_count):
		if lane == current_lane:
			continue
		var dist: int = abs(lane - target_lane)
		if dist > best_dist:
			best_dist = dist
			best_lane = lane
	return best_lane


## 评估小 Boss / 精英的专属能力当前是否满足战术释放条件，避免全场满血空奶、隔带空扑或人满刷屏。
## 无战场引用（独立单测）时一律放行，保持单测语义不变。
static func should_trigger_ability(enemy, target_node: Node2D) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	var ability: String = String(enemy.get("ability"))
	if ability == "":
		return false
	var enemy_key: String = String(enemy.get("enemy_key"))
	if enemy_key == "boss99":
		return true
	var battle = enemy.get("battle")
	if battle == null or not is_instance_valid(battle):
		return true
	var enemies_arr = battle.get("enemies")
	var has_list: bool = enemies_arr is Array
	match ability:
		"heal":
			if not has_list:
				return true
			var radius: float = maxf(1.0, float(enemy.get("heal_radius")))
			for other in (enemies_arr as Array):
				if other == null or not is_instance_valid(other) or not bool(other.get("is_alive")):
					continue
				if other.position.distance_to(enemy.position) > radius:
					continue
				var missing: int = int(other.get("max_hp")) - int(other.get("hp"))
				if missing >= 5 or float(missing) >= float(maxi(1, int(other.get("max_hp")))) * 0.10:
					return true
			return false
		"shield":
			if not has_list:
				return true
			var radius: float = maxf(1.0, float(enemy.get("shield_radius")))
			var allies_near: int = 0
			for other in (enemies_arr as Array):
				if other == null or not is_instance_valid(other) or not bool(other.get("is_alive")):
					continue
				if other == enemy:
					continue
				if other.position.distance_to(enemy.position) <= radius:
					allies_near += 1
			if allies_near > 0:
				return true
			# 身边没有队友时，仅当自己已进入与玩家交战距离再开盾自保，不在屏外空开。
			if target_node != null and absf(target_node.position.x - float(enemy.position.x)) <= 420.0:
				return true
			return false
		"summon":
			if not has_list:
				return true
			var alive_count: int = 0
			for other in (enemies_arr as Array):
				if other != null and is_instance_valid(other) and bool(other.get("is_alive")):
					alive_count += 1
			return alive_count < 6
		"lunge":
			if target_node == null:
				return false
			var dy: float = absf(target_node.position.y - float(enemy.position.y))
			var dx: float = absf(target_node.position.x - float(enemy.position.x))
			return dy <= 28.0 and dx <= 420.0
		_:
			return true


## 计算投弹机对移动中目标的轻度提前量（仅水平方向，目标静止时为 0）。
static func artillery_lead_offset_x(target_node: Node2D) -> float:
	if target_node == null or not is_instance_valid(target_node):
		return 0.0
	var move_in = target_node.get("move_input")
	if not (move_in is Vector2):
		return 0.0
	var dir_x: float = (move_in as Vector2).x
	if absf(dir_x) < 0.1:
		return 0.0
	var spd: float = float(target_node.get("move_speed")) if target_node.get("move_speed") != null else 190.0
	return clampf(signf(dir_x) * spd * ARTILLERY_LEAD_TIME, -ARTILLERY_LEAD_MAX_X, ARTILLERY_LEAD_MAX_X)


## 99 号距离感知选招：每阶段第 1 招（step_idx == 0）固定保留标志性开场招式（99A 脉冲 / 99B 弹幕），
## 之后根据与米卡的水平距离和阶段智能选招，同时避免连续复读同一招。
## Phase 1（陪护外壳）：0=脉冲弹 / 1=快乐方盒 / 2=22:00 跳躲脉冲波
## Phase 2（裂壳核心）：0=扇形弹幕 / 1=全城红线扫射 / 2=22:00 跳躲脉冲波
static func pick_boss99_pattern(phase_index: int, gap_x: float, last_pattern: int, step_idx: int) -> int:
	if step_idx == 0:
		return 0
	var preferred: int
	if phase_index <= 0:
		if gap_x <= 210.0:
			preferred = 2
		elif gap_x <= 380.0:
			preferred = 1
		else:
			preferred = 0 if (step_idx % 2 == 0) else 1
	else:
		if gap_x <= 210.0:
			preferred = 2
		elif gap_x <= 380.0:
			preferred = 0 if (step_idx % 2 == 0) else 1
		else:
			preferred = 1
	if preferred == last_pattern:
		# 避免连续两轮复读同一招，按节奏切到最合理的备选招式。
		if preferred == 2:
			return 1 if phase_index <= 0 else 0
		if preferred == 1:
			return 0 if gap_x > 250.0 else 2
		return 1
	return preferred
