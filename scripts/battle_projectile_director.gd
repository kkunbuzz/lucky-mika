class_name BattleProjectileDirector
extends RefCounted
## 投掷与弹道编排：米卡火球/蓄力/重击入口、软锁目标选择、玩家与敌方弹道的
## 生成、每帧推进与落点范围爆炸。
#
# 不持有节点：弹道节点仍挂战斗控制器的 field，本类只簿记弹道数组与蓄力 gather
# 脉冲计时。host 不做强类型，避免类引用环（同 EnemyAbilityDirector）。

const TraitsType = preload("res://scripts/battle_traits.gd")

var _host = null
## 场上全部弹道（米卡火球 + 敌方子弹/炮弹）。
var projectiles: Array[LuckyBattleProjectile] = []
## 蓄力 gather 脉冲计时（由战斗 step 驱动，见 tick_charge_pulse）。
var charge_vfx_timer := 0.0


func initialize(host) -> void:
	_host = host


## 清场：弹道节点由 field 统一 queue_free，这里只丢掉引用并复位脉冲。
func clear_field() -> void:
	projectiles.clear()
	charge_vfx_timer = 0.0


## 每帧推进弹道，失效实例顺手摘掉；VFX 导演同步拖尾。
func tick(step: float) -> void:
	var alive: Array[LuckyBattleProjectile] = []
	for projectile in projectiles:
		if not is_instance_valid(projectile) or projectile.is_queued_for_deletion():
			continue
		projectile.advance(step)
		if _host.vfx != null:
			_host.vfx.advance_projectile(projectile, step)
		if is_instance_valid(projectile) and not projectile.is_queued_for_deletion():
			alive.append(projectile)
	projectiles = alive


## 1B 投掷火球：优先软锁面向 30° 内的远程敌人，其次最近的敌人。
## 命中按穿透顺序吃 100% / 70% / 50%；对远程 3 倍、对 Boss 减半。
func throw_skill() -> bool:
	if _host.state != "running":
		return false
	var hero = _host.main_hero()
	if hero == null or not hero.is_alive:
		return false
	if not hero.begin_throw():
		return false
	var forward: Vector2 = Vector2.RIGHT if hero.facing_right() else Vector2.LEFT
	var from: Vector2 = hero.position + Vector2(56.0 * forward.x, -88.0)
	var targets: Array = throw_targets(hero, forward)
	if targets.is_empty():
		spawn_player_throw(from, [], forward, hero)
	else:
		spawn_player_throw(from, targets, Vector2.ZERO, hero)
	LuckyBattleFx.burst(_host.field, from, Color("#FFF9EA"), 8, forward)
	_host._sfx("fireball_cast")
	if _host._onboarding != null:
		_host._onboarding.on_hero_threw_fireball()
	_host._log_event("米卡投出火球。", BattleConfig.COLOR_YELLOW)
	return true


## 蓄力冲击：按下开始，蓄满 1.2 秒自动释放；提前松手取消且不进冷却。
func begin_charge_shot() -> bool:
	if _host.state != "running":
		return false
	var hero = _host.main_hero()
	if hero == null or not hero.is_alive:
		return false
	if hero.has_method("set_charge_input_held"):
		hero.set_charge_input_held(true)
	var ok: bool = hero.begin_charge()
	if ok:
		_host._sfx("charge_start")
		if _host.vfx != null:
			_host.vfx.play_cue("charge.gather", hero.position + Vector2(0.0, -8.0),
				{"z_index": 9, "scale": 0.58, "facing": hero.facing_right()})
			charge_vfx_timer = 0.30
	return ok


func end_charge_shot() -> void:
	var hero = _host.main_hero()
	if hero != null and hero.has_method("release_charge"):
		hero.release_charge()


## 二期 2A：重击单独走 RB/L，不经过 J 的连招输入。
func heavy_attack() -> bool:
	if _host.state != "running":
		return false
	var hero = _host.main_hero()
	if hero == null or not hero.is_alive:
		return false
	return hero.heavy_input()


## 蓄力 gather 脉冲：由战斗 step 驱动，与翻滚/冲刺残影同节拍。
func tick_charge_pulse(step: float, hero) -> void:
	if _host.vfx == null or hero == null or not is_instance_valid(hero) or not hero.is_alive:
		charge_vfx_timer = 0.0
		return
	if hero.is_charging():
		charge_vfx_timer -= step
		if charge_vfx_timer <= 0.0:
			charge_vfx_timer = 0.30
			_host.vfx.play_cue("charge.gather", hero.position + Vector2(0.0, -8.0),
				{"z_index": 9, "scale": 0.58, "facing": hero.facing_right()})
	else:
		charge_vfx_timer = 0.0


## 软锁目标：锥形范围内优先远程/炮兵，顺序按离米卡的距离。
func throw_targets(hero, forward: Vector2) -> Array:
	var candidates: Array = []
	for enemy in _host.enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		var to: Vector2 = enemy.position - hero.position
		var distance: float = to.length()
		if distance < 1.0 or distance > BattleConfig.THROW_RANGE:
			continue
		if absf(rad_to_deg(forward.angle_to(to))) > BattleConfig.THROW_CONE_DEGREES:
			continue
		var remote: bool = enemy.is_ranged() or enemy.is_artillery()
		# 按朝向前进的距离排序：穿透必须顺着火球飞行的方向，不能打完又倒回去。
		candidates.append({"node": enemy, "along": to.dot(forward), "remote": remote})
	if candidates.is_empty():
		return []
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["along"]) < float(b["along"]))
	# 软锁只改“第一发打谁”：锥形里有远程就先射远程，让火球替玩家解掉风筝位。
	var primary_index := 0
	for index in range(candidates.size()):
		if bool(candidates[index]["remote"]):
			primary_index = index
			break
	var result: Array = []
	for index in range(primary_index, candidates.size()):
		result.append(candidates[index]["node"])
		if result.size() >= BattleConfig.THROW_PIERCE + 1:
			break
	# 「火球折跃」词条：在折跃范围内自动向未命中的附近敌人折跃弹射（★1 最多 2 敌 / 340px，升星递增）。
	if hero.get("has_fireball_ricochet") == true and not result.is_empty():
		var fr_star: int = hero.star_of("fireball_ricochet") if hero.has_method("star_of") else 1
		var fr_vals: Dictionary = TraitsType.fireball_ricochet_values(fr_star)
		var max_extra: int = int(fr_vals["extra_targets"])
		var bounce_range: float = float(fr_vals["range"])
		var extra_added := 0
		while extra_added < max_extra:
			var anchor: Node2D = result[result.size() - 1]
			var best_next = null
			var best_score := INF
			for enemy in _host.enemies:
				if not is_instance_valid(enemy) or not bool(enemy.is_alive) or result.has(enemy):
					continue
				var dist: float = anchor.position.distance_to(enemy.position)
				if dist > bounce_range:
					continue
				var is_rem: bool = enemy.is_ranged() or enemy.is_artillery()
				var score: float = dist - (140.0 if is_rem else 0.0)
				if score < best_score:
					best_score = score
					best_next = enemy
			if best_next == null:
				break
			result.append(best_next)
			extra_added += 1
	return result


func spawn_player_throw(from: Vector2, targets: Array, direction: Vector2, hero) -> void:
	var projectile := LuckyBattleProjectile.new()
	projectile.hostile = false
	projectile.homing = not targets.is_empty()
	projectile.targets = targets
	if not targets.is_empty():
		projectile.target = targets[0]
	projectile.direction = direction
	var extra_pierce := 0
	if hero.get("has_fireball_ricochet") == true:
		var fr_star: int = hero.star_of("fireball_ricochet") if hero.has_method("star_of") else 1
		extra_pierce = int(TraitsType.fireball_ricochet_values(fr_star)["extra_targets"])
	var base_pierce: int = BattleConfig.THROW_PIERCE + extra_pierce
	projectile.pierce = base_pierce if not targets.is_empty() else 0
	var fb_scale: float = float(hero.get("fireball_damage_scale")) if hero.get("fireball_damage_scale") != null else 1.0
	var brawler_mult: float = 1.15 if (hero.has_method("synergy_level") and int(hero.synergy_level("brawler")) >= 2) else 1.0
	projectile.damage = maxi(1, roundi(float(hero.atk_melee) * maxf(1.0, fb_scale) * brawler_mult))
	projectile.damage_scales = BattleConfig.THROW_DAMAGE_FALLOFF.duplicate()
	projectile.ranged_multiplier = BattleConfig.THROW_RANGED_MULTIPLIER
	projectile.boss_multiplier = BattleConfig.THROW_BOSS_MULTIPLIER
	projectile.speed = BattleConfig.THROW_SPEED
	projectile.visual_color = BattleConfig.THROW_COLOR
	projectile.source = hero
	projectile.z_index = 10
	projectile.position = from
	_host.field.add_child(projectile)
	projectiles.append(projectile)
	if _host.vfx != null:
		_host.vfx.play_projectile_fired(false, "fireball", from, direction if direction != Vector2.ZERO else Vector2.RIGHT)
		_host.vfx.attach_projectile_visual(projectile, false)
	projectile.hit.connect(func(victim, dealt: int) -> void:
		on_player_throw_hit(victim, dealt))


## 火球命中：走和近战同一套连击/反馈，让“持续输出”真的能刷幸运。
func on_player_throw_hit(victim, dealt: int) -> void:
	if victim == null or not is_instance_valid(victim) or dealt <= 0:
		return
	# 用近战同款标记压掉 BattleFeedback.on_enemy_hurt 的通用反馈，避免一帧双份停顿。
	_host._feedback.melee_hits[victim.get_instance_id()] = true
	_host._feedback.flash_white(victim)
	_host._feedback.squash(victim, 1)
	var hero = _host.main_hero()
	var hit_pos := LuckyBattleFx.contact_point(hero, victim, -90.0)
	var facing_right: bool = true
	if hero != null and is_instance_valid(hero):
		facing_right = hero.position.x <= victim.position.x
	_host._feedback.feedback(BattleConfig.FX_SMALL, hit_pos, BattleConfig.THROW_COLOR, "hit_light",
		Vector2(1.0 if facing_right else -1.0, -0.1))
	_host._feedback.add_directional_kick(Vector2(1.0 if facing_right else -1.0, 0.0), 3.2)
	if _host.vfx != null:
		_host.vfx.play_hit(victim, 1, hit_pos, {"variant": "player", "facing": facing_right, "scale": 0.7})
	_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_LIGHT)
	_host._add_combo(1)


## 弹道生成（敌方子弹与玩家火球共用；敌弹直线飞，玩家靠走位和跳跃躲开）。
func spawn_projectile(from: Vector2, targets: Array, damage: int, hostile: bool,
		direction: Vector2 = Vector2.ZERO, spec: Dictionary = {}) -> LuckyBattleProjectile:
	var projectile := LuckyBattleProjectile.new()
	projectile.hostile = hostile
	projectile.damage = damage
	projectile.targets = targets
	if not targets.is_empty():
		projectile.target = targets[0]
	projectile.direction = direction
	if spec.has("speed"):
		projectile.speed = maxf(1.0, float(spec["speed"]))
	if spec.has("color") and spec["color"] is Color:
		var custom_color: Color = spec["color"]
		projectile.visual_color = custom_color
	# 敌弹是直线飞：玩家靠换带、走位和跳跃躲开。
	projectile.homing = not hostile
	projectile.check_lane_depth = hostile
	# 子弹永远画在最上层，不被角色挡住。
	projectile.z_index = 10
	projectile.position = from
	var vfx_kind: String = String(spec.get("kind", "orb"))
	projectile.set_meta("vfx_kind", vfx_kind)
	if spec.has("radius"):
		projectile.set_meta("hit_radius", float(spec["radius"]))
	_host.field.add_child(projectile)
	projectiles.append(projectile)
	if _host.vfx != null:
		_host.vfx.attach_projectile_visual(projectile, hostile)
	projectile.impact.connect(func(_victim, dealt: int) -> void:
		on_projectile_impact(projectile, dealt))
	return projectile


## 落点爆炸：范围内的队伍单位一起吃伤害。
func on_projectile_impact(projectile, damage: int) -> void:
	if projectile == null or not is_instance_valid(projectile):
		return
	if projectile.impact_radius <= 0.0:
		return
	for hero in _host.heroes:
		if not is_instance_valid(hero) or not hero.is_alive:
			continue
		# 2.5D 椭圆地面范围判定（纵深压缩 0.65）且允许跳跃越过地面爆心、翻滚触发擦弹奖励。
		var dx: float = float(hero.position.x) - float(projectile.position.x)
		var dy: float = (float(hero.position.y) - float(projectile.position.y)) / 0.65
		var jump_h: float = float(hero.get("jump_height")) if hero.get("jump_height") != null else 0.0
		if jump_h >= 36.0:
			continue
		if sqrt(dx * dx + dy * dy) <= projectile.impact_radius:
			if bool(hero.get("is_invulnerable")):
				if hero.has_method("trigger_graze_dodge"):
					hero.call("trigger_graze_dodge")
				continue
			hero.take_damage(damage, projectile)
			LuckyBattleFx.burst(_host.field, hero.position + Vector2(0.0, -80.0), BattleConfig.VFX_ENEMY_COLOR, 12)
	if _host.vfx != null:
		_host.vfx.play_cue("explosion.enemy", projectile.position + Vector2(0.0, -20.0))
