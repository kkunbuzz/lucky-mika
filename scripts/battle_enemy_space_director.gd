class_name BattleEnemySpaceDirector
extends RefCounted
## 敌方空间编排：围攻攻击名额池、贴身空间预算、侧翼/纵队分配、同带软分离、
## 路面钳制、召唤物跟班槽位、治疗者调度与最近单位查询。
#
# 不持有节点：只持有两个纯逻辑预算对象与侧翼游标。host 不做强类型，避免类
# 引用环（同其他导演）；host 方法/数组访问返回 Variant，派生局部量显式标类型。

const AttackSlotsType = preload("res://scripts/battle_attack_slots.gd")
const SpaceBudgetType = preload("res://scripts/battle_space_budget.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

var _host = null
## 攻击名额池（T3），细节在 scripts/battle_attack_slots.gd。
var _attack_pool := AttackSlotsType.new()
## 贴身心智预算，细节在 scripts/battle_space_budget.gd。
var _space_budget := SpaceBudgetType.new()
## 围攻侧翼分配游标（按生成顺序轮流）。
var _flank_cursor := 0


func initialize(host) -> void:
	_host = host


## 清场：两个预算池复位，侧翼游标归零。
func clear_field() -> void:
	_attack_pool.clear()
	_space_budget.clear()
	_flank_cursor = 0


# ── 围攻名额（任务书 T3）──────────────────────────────────────────
#
# 同一时刻只允许 attack_slot_limit() 个近战敌人处于"攻击中"，
# 其他的退到外圈绕着走。名额池由战场统一管，敌人每帧来问。

## 现在允许几个近战敌人同时出手：同屏最多两个，强普攻也占这个池。
func attack_slot_limit() -> int:
	return mini(_attack_pool.limit(_host.difficulty, _host.wave_index), BattleConfig.MAX_SIMULTANEOUS_ATTACKS)


## 申请一个攻击名额。返回 true = 现在就可以出手。
## 近战必须是贴身空间预算持有者；远程/投弹仍按原逻辑不抢近战名额。
func request_attack_slot(enemy) -> bool:
	var is_melee := (
		enemy != null
		and is_instance_valid(enemy)
		and String(enemy.get("role")) == LuckyBattleEnemy.ROLE_MELEE
	)
	if is_melee and not enemy_has_space(enemy):
		return false
	return _attack_pool.request(enemy, _host.battle_clock, attack_slot_limit())


func release_attack_slot(enemy) -> void:
	_attack_pool.release(enemy)


## 敌人是否正握着近战攻击名额：只有持有者才允许把纵深换到米卡当前带。
func enemy_holds_attack_slot(enemy) -> bool:
	return _attack_pool.holds(enemy)


func try_begin_enemy_windup() -> bool:
	return _attack_pool.try_begin_windup(_host.battle_clock)


func tick_attack_slots(step: float) -> void:
	_attack_pool.tick(step, _host.battle_clock, attack_slot_limit())


## 贴身心智预算：每帧刷新谁是“当前允许近身的大体型敌人”。
func tick_enemy_space(step: float) -> void:
	_space_budget.tick(_host.enemies, _host.main_hero(), step, locked_identity_target())


func enemy_has_space(enemy) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if String(enemy.get("role")) != LuckyBattleEnemy.ROLE_MELEE:
		return true
	return _space_budget.is_allowed(enemy)


## 候场目标：左右画面边缘各排一列；rank 0 露在边缘，后面的往屏外排。
## 三区域锁区期间夹紧在可交战区内，避免候场近战也卡在右墙外。
func enemy_queue_goal(enemy) -> Vector2:
	var hero = _host.main_hero()
	if hero == null or not is_instance_valid(hero) or enemy == null or not is_instance_valid(enemy):
		return enemy.position if enemy != null and is_instance_valid(enemy) else Vector2.ZERO
	var half_visible: float = (_host.size.x * 0.5) / _host._field_view.view_zoom
	var edge_distance := maxf(130.0, half_visible - BattleConfig.ENEMY_EDGE_INSET)
	var side := 1.0 if enemy.position.x >= hero.position.x else -1.0
	var rank := maxi(0, _space_budget.queue_rank(enemy))
	var lane := clampi(
		int(enemy.home_lane_index) + int(round(float(enemy.lane_offset))),
		0, _host.lane_count() - 1)
	var center_x: float = float(_host.camera_focus_x()) \
		if (_host._stage_advance != null and bool(_host._stage_advance.enabled)) else float(hero.position.x)
	var goal_x := center_x + side * (edge_distance + float(rank) * BattleConfig.ENEMY_QUEUE_GAP)
	if _host._stage_advance != null and bool(_host._stage_advance.enabled):
		var hb: Vector2 = _host._stage_advance.hero_x_bounds()
		goal_x = clampf(goal_x, hb.x + 28.0, hb.y - 28.0)
	return Vector2(goal_x, _host.lane_y(lane))


func locked_identity_target() -> Node2D:
	var hero = _host.main_hero()
	if hero != null and hero.has_method("display_lock_target"):
		return hero.display_lock_target()
	return null


## 围攻站位（T3）：按生成顺序轮流分配侧翼和纵队。
## 远程和投弹机自己就保持距离，不参与围攻站位，行为和改动前一样。
func assign_flank(enemy) -> void:
	if enemy.role != LuckyBattleEnemy.ROLE_MELEE:
		return
	var index := _flank_cursor
	_flank_cursor += 1
	enemy.flank_side = 1.0 if index % 2 == 0 else -1.0
	enemy.lane_offset = float(BattleConfig.FLANK_LANE_OFFSETS[index % BattleConfig.FLANK_LANE_OFFSETS.size()])


## 兜底：不管走位、击退、翻滚还是以后的传送技能，脚线都不许离开道路带。
## min/max 由战场每帧 set_bounds 指派（窗口缩放后 field_width 会变）。
func clamp_unit_to_road(unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	unit.position.x = clampf(unit.position.x, unit.min_x, unit.max_x)
	unit.position.y = clampf(unit.position.y, unit.min_y, unit.max_y)


## 近战敌人会往同一个点挤，做一次软分离，别叠在一起。
func separate_enemies(step: float) -> void:
	var count: int = _host.enemies.size()
	for i in range(count):
		var first = _host.enemies[i]
		if not is_instance_valid(first) or not first.is_alive:
			continue
		for j in range(i + 1, count):
			var second = _host.enemies[j]
			if not is_instance_valid(second) or not second.is_alive:
				continue
			var diff: Vector2 = first.position - second.position
			var depth_gap := absf(diff.y)
			# 隔带（>=40px）互不挤压；同带保持大队间距，邻带（滑带中途）留小间距。
			# 旧阈值 58px 是 1 倍体型时代的数，2 倍近景 + 1.65 倍小兵下必然叠图。
			if depth_gap >= 40.0:
				continue
			var min_gap := BattleConfig.SAME_LANE_GAP if depth_gap < 24.0 else BattleConfig.NEAR_LANE_GAP
			var overlap := min_gap - absf(diff.x)
			if overlap <= 0.0:
				continue
			var direction := 1.0 if diff.x >= 0.0 else -1.0
			var push := direction * overlap * 0.5 * minf(1.0, step * 8.0)
			first.position.x = clampf(first.position.x + push, first.min_x, first.max_x)
			second.position.x = clampf(second.position.x - push, second.min_x, second.max_x)


func run_healers() -> void:
	for hero in _host.heroes:
		if not is_instance_valid(hero) or not hero.is_alive or not hero.is_healer():
			continue
		var needy: LuckyBattleAlly = null
		var missing := 0
		for other in _host.heroes:
			if not is_instance_valid(other) or not other.is_alive:
				continue
			var gap: int = other.max_hp - other.hp
			if gap > missing:
				missing = gap
				needy = other
		if needy != null:
			hero.try_heal(needy)


## 在场召唤物（不含米卡），按召唤顺序稳定排列。
func active_summons() -> Array:
	var out: Array = []
	for unit in _host.heroes:
		if is_instance_valid(unit) and unit.is_alive and String(unit.hero_key) != "mika":
			out.append(unit)
	return out


## 按召唤顺序给每只召唤物指派跟班槽位；有召唤物到期时其余自动补位。
func assign_summon_slots() -> void:
	var mika = _host.main_hero()
	if mika == null:
		return
	var summons: Array = active_summons()
	for index in range(summons.size()):
		var slot: Dictionary = BattleConfig.SUMMON_SLOTS[mini(index, BattleConfig.SUMMON_SLOTS.size() - 1)]
		var lane_index := clampi(
			_host._input.hero_lane_index + int(slot.lane_delta), 0, BattleConfig.BATTLE_LANE_COUNT - 1)
		summons[index].follow_slot = index
		summons[index].slot_target = Vector2(
			mika.position.x + float(slot.dx), _host.lane_y(lane_index))


## 牵绳选目标：只返回 from 周围 radius 内最近的活敌人，超出范围返回 null。
func nearest_enemy_in_leash(from: Vector2, radius: float) -> Node2D:
	var best: Node2D = null
	var best_distance := radius
	for enemy in _host.enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		var distance: float = from.distance_to(enemy.position)
		if distance <= best_distance:
			best_distance = distance
			best = enemy
	return best


func nearest_enemy(from: Vector2) -> Node2D:
	var best: Node2D = null
	var best_distance := INF
	for enemy in _host.enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		var distance: float = from.distance_to(enemy.position)
		if distance < best_distance:
			best_distance = distance
			best = enemy
	return best


func nearest_hero(from: Vector2) -> Node2D:
	var best: Node2D = null
	var best_distance := INF
	for hero in _host.heroes:
		if not is_instance_valid(hero) or not hero.is_alive:
			continue
		var distance: float = from.distance_to(hero.position)
		if distance < best_distance:
			best_distance = distance
			best = hero
	return best


## 击退多米诺碰撞：高速被踹飞的敌人撞到同带同伴时，默认即传递溅射伤害、硬直与击退；
## 撞击流派共鸣（2/3 件）进一步强化破甲与连锁弹飞，「撞击爆裂」词条升级为范围薄荷冲击波。
func resolve_domino_collision(flying_enemy) -> void:
	if flying_enemy == null or not is_instance_valid(flying_enemy) or not bool(flying_enemy.is_alive):
		return
	var vel: Vector2 = flying_enemy.knockback_vel
	if absf(vel.x) < 105.0:
		return
	var hero = _host.main_hero()
	var base_atk: int = int(hero.atk_melee) if hero != null and is_instance_valid(hero) else 10
	var brawler_syn: int = hero.synergy_level("brawler") if hero != null and is_instance_valid(hero) and hero.has_method("synergy_level") else 0
	var dmg_mult: float = 1.15 if brawler_syn >= 2 else 0.65
	var splash_dmg: int = maxi(5, int(round(float(base_atk) * dmg_mult)))
	var has_blast: bool = hero != null and is_instance_valid(hero) and hero.get("has_domino_blast") == true
	var hit_ids: Dictionary = flying_enemy._domino_hit_ids
	for other in _host.enemies:
		if other == flying_enemy or not is_instance_valid(other) or not bool(other.is_alive):
			continue
		var other_id: int = other.get_instance_id()
		if hit_ids.has(other_id):
			continue
		if absf(float(other.position.y) - float(flying_enemy.position.y)) > 44.0:
			continue
		if absf(float(other.position.x) - float(flying_enemy.position.x)) > 60.0:
			continue
		hit_ids[other_id] = true
		var kb_transfer: float = absf(vel.x) * (0.95 if brawler_syn >= 3 else 0.72)
		var reaction := {
			"hitstun": 0.28,
			"knockback": kb_transfer,
		}
		if brawler_syn >= 2:
			reaction["guard_break"] = true
		var hp_before: int = int(other.hp)
		other.take_damage(splash_dmg, flying_enemy, reaction)
		if int(other.hp) < hp_before:
			var impact_pos: Vector2 = (flying_enemy.position + other.position) * 0.5 + Vector2(0.0, -78.0)
			_host._feedback.feedback(BattleConfig.FX_SMALL, impact_pos, Color("#FFF9EA"), "hit_light",
				Vector2(signf(vel.x), -0.15))
			_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_LIGHT)
			_host._add_combo(1)
			if has_blast or brawler_syn >= 3:
				# 同时拥有「撞击冲击波」与「撞击保龄 3 件」时叠加大范围强化震荡，避免词条槽位被吞。
				var stacked := has_blast and brawler_syn >= 3
				var db_star: int = hero.star_of("domino_blast") if (has_blast and hero != null and hero.has_method("star_of")) else 1
				var blast_radius: float = TraitsType.domino_blast_radius(db_star, stacked) if has_blast else 110.0
				var blast_dmg := roundi(float(splash_dmg) * 1.35) if stacked else splash_dmg
				_trigger_domino_blast(other.position, blast_dmg, hero, other, blast_radius)


func _trigger_domino_blast(center: Vector2, damage: int, hero, exclude_enemy, radius: float = 110.0) -> void:
	LuckyBattleFx.shockwave(_host.field, center + Vector2(0.0, -40.0),
		Color("#6AE1CC"), radius, 5.5 if radius > 120.0 else 5.0, 0.24, "domino_blast")
	_host._sfx("hit_heavy")
	for enemy in _host.enemies:
		if enemy == exclude_enemy or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		if enemy.position.distance_to(center) <= radius:
			enemy.take_damage(maxi(4, damage), hero, {"hitstun": 0.22, "knockback": 70.0})
