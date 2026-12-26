class_name BattleUnitTicker
extends RefCounted
## 单位逐帧推进：帧循环里我方（米卡 + 召唤物）与敌方两个 for 循环——边界、目标、换带、
## tick、路面钳制、透视、召唤物限时回收、身份锁定。
#
# 只搬循环体，调用顺序与搬迁前一致；host 不做强类型，避免类引用环；
# host 方法/属性返回 Variant，派生局部量一律显式标类型，不用 := 推断。

var _host = null


func initialize(host) -> void:
	_host = host


## 我方逐帧：米卡读输入换带，召唤物刷新跟班槽位；寿命到点的召唤物在这里收回。
func tick_heroes(step: float) -> void:
	# 帧初先剔除上一帧已 queue_free() 释放的失效单位，避免任何循环接触悬空引用。
	_host._feedback.prune_invalid_units()
	var hero_bounds: Vector2 = _host._stage_advance.hero_x_bounds() \
		if _host._stage_advance != null else Vector2(40.0, BattleConfig.FIELD_WORLD_RIGHT - 40.0)
	var slots_refreshed := false
	for hero in _host.heroes:
		if not is_instance_valid(hero) or not hero.is_alive:
			continue
		# 召唤物限时：tick 内把 lifetime 减到 0 后，必须在这里收回。
		# （旧写法在 tick 之后才比较 lifetime > 0，条件永远不成立。）
		var expiring: bool = hero.lifetime > 0.0
		# 不再用“前排敌人”当硬墙：玩家可以左右换位，并在三区推进时按当前区锁边。
		hero.set_bounds(hero_bounds.x, hero_bounds.y, BattleConfig.ROAD_NEAR_Y, BattleConfig.ROAD_FAR_Y)
		if hero.hero_key == "mika":
			# 翻滚或 F 追猎刚结束时先把离散带索引对齐到当前纵深，消除跨带后的橡皮筋回弹。
			if hero.has_method("consume_just_finished_dash") and bool(hero.consume_just_finished_dash()):
				_host._input.sync_lane_to_y(hero.position.y)
			if hero.has_method("consume_just_finished_follow") and bool(hero.consume_just_finished_follow()):
				_host._input.sync_lane_to_y(hero.position.y)
			# 纵深改成离散换带：move_input 只保留左右，y 由输入助手的换带状态机管。
			hero.current_target = _host._enemy_space.nearest_enemy(hero.position)
			var planar_input: Vector2 = _host._input.read_move_input()
			hero.move_input = Vector2(planar_input.x, 0.0)
			# 收招最后 0.08s 提前放开换带，走位更轻快；斜向跨带翻滚与 F 追猎期间锁住换带，避免 460px/s 拉扯回原带。
			var attack_locks_lane: bool = hero.attack_state != "" \
				and not (hero.attack_state == "recovery" and float(hero._attack_phase) <= 0.08)
			var diagonal_dash: bool = hero.is_dashing() and absf(float(hero._dash_dir.y)) > 0.05
			var lane_locked: bool = attack_locks_lane or hero.hitstun > 0.0 or hero.is_knocked_down or diagonal_dash or hero.is_following()
			_host._input.tick_hero_lane(step, hero, lane_locked)
		else:
			# 召唤物：每帧只统一刷新一次跟班槽位（避免多召唤物重复计算），只选牵绳范围内的敌人。
			if not slots_refreshed:
				_host._enemy_space.assign_summon_slots()
				slots_refreshed = true
			hero.current_target = _host._enemy_space.nearest_enemy_in_leash(hero.position, BattleConfig.SUMMON_LEASH)
		hero.tick(step)
		_host._enemy_space.clamp_unit_to_road(hero)
		hero.apply_perspective(_host._perspective_scale(hero.position.y))
		if expiring and hero.lifetime <= 0.0 and hero.is_alive:
			hero.is_alive = false
			_clear_enemy_refs_to(hero)
			hero.queue_free()


## 敌方逐帧：身份锁定、目标、tick、路面钳制、透视。
func tick_enemies(step: float) -> void:
	var locked_identity = _host._enemy_space.locked_identity_target()
	for enemy in _host.enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		# 单向门边界：刚从画面外刷出的敌人可顺滑走入当前战区，跨入后便锁在米卡可交战区间内。
		var enemy_bounds: Vector2 = _host._stage_advance.enemy_x_bounds_for(enemy.position.x) \
			if _host._stage_advance != null else Vector2(40.0, BattleConfig.FIELD_WORLD_RIGHT - 40.0)
		enemy.set_bounds(enemy_bounds.x, enemy_bounds.y, BattleConfig.ROAD_NEAR_Y, BattleConfig.ROAD_FAR_Y)
		enemy.current_target = _host._enemy_space.nearest_hero(enemy.position)
		enemy.set_identity_locked(enemy == locked_identity)
		enemy.tick(step)
		_host._enemy_space.clamp_unit_to_road(enemy)
		enemy.apply_perspective(_host._perspective_scale(enemy.position.y))


## 本波清场时统一收回所有在场助战宠物（持续一轮规则）：
## 必须在进入 intermission 打开波间商店前调用，确保商店新买的宠物留到下一波完整参战。
func dismiss_wave_summons() -> int:
	var dismissed := 0
	for index in range(_host.heroes.size() - 1, -1, -1):
		var hero = _host.heroes[index]
		if hero == null or not is_instance_valid(hero):
			_host.heroes.remove_at(index)
			continue
		if String(hero.hero_key) == "mika":
			continue
		hero.is_alive = false
		_clear_enemy_refs_to(hero)
		hero.queue_free()
		_host.heroes.remove_at(index)
		dismissed += 1
	if dismissed > 0 and _host._unit_factory != null:
		_host._unit_factory.cat_shield_timer = 0.0
	return dismissed


## 召唤物到期销毁前主动摘除敌人身上的目标引用，从根源阻断前摇结束后读到 freed 实例。
func _clear_enemy_refs_to(expired_unit) -> void:
	for enemy in _host.enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.current_target == expired_unit:
			enemy.current_target = null
		if enemy._attack_target == expired_unit:
			enemy._attack_target = null
