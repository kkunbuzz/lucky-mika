class_name TrainingProjectileBlock
extends RefCounted
## 练习模式投掷 / 蓄力区块：火球生成与命中回调、蓄力冲击固定伤害、每帧弹道推进与清理。
# 弹道数组仍挂在宿主（LuckyMikaTraining）上，这里只做读写；VFX 与音效走宿主薄委托。

const ThrowProjectileType = preload("res://scripts/battle_projectile.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func throw_skill() -> bool:
	if not _host._active or _host._hero == null or not _host._hero.is_alive or _host._dummy == null:
		return false
	if not _host._hero.begin_throw():
		return false
	var hero = _host._hero
	var dummy = _host._dummy
	var forward := Vector2.RIGHT if hero.facing_right() else Vector2.LEFT
	var from: Vector2 = hero.position + Vector2(56.0 * forward.x, -88.0)
	var projectile := ThrowProjectileType.new()
	projectile.hostile = false
	projectile.homing = true
	projectile.pierce = 0
	projectile.damage = maxi(1, int(hero.atk_melee))
	projectile.speed = _host.THROW_SPEED
	projectile.visual_color = _host.THROW_COLOR
	projectile.source = hero
	projectile.z_index = 12
	projectile.position = from
	if hero.position.distance_to(dummy.position) <= _host.THROW_RANGE:
		projectile.targets = [dummy]
		projectile.target = dummy
	else:
		projectile.homing = false
		projectile.direction = forward
	_host._world.add_child(projectile)
	_host._projectiles.append(projectile)
	# 经宿主 _on_throw_hit 回调，确保火球命中木桩同时更新伤害/音效与「掌心火球」出招签注。
	projectile.hit.connect(Callable(_host, "_on_throw_hit"))
	if _host._vfx != null:
		_host._vfx.play_projectile_fired(false, "fireball", from, forward)
		_host._vfx.attach_projectile_visual(projectile, false)
	LuckyBattleFx.burst(_host._world, from, Color("#FFF9EA"), 8, forward)
	_host._sfx("fireball_cast")
	return true


func begin_charge_shot() -> bool:
	if not _host._active or _host._hero == null or not _host._hero.is_alive:
		return false
	if _host._hero.has_method("set_charge_input_held"):
		_host._hero.set_charge_input_held(true)
	var ok: bool = _host._hero.begin_charge()
	if ok:
		_host._sfx("charge_start")
		if _host._vfx != null:
			_host._vfx.play_cue("charge.gather", _host._hero.position + Vector2(0.0, -8.0),
				{"z_index": 9, "scale": 0.58, "facing": _host._hero.facing_right()})
	return ok


func end_charge_shot() -> void:
	if _host._hero != null and _host._hero.has_method("release_charge"):
		_host._hero.release_charge()


func tick_projectiles(delta: float) -> void:
	if _host._projectiles.is_empty():
		return
	var alive: Array = []
	for projectile in _host._projectiles:
		if not is_instance_valid(projectile):
			continue
		if projectile.is_queued_for_deletion():
			continue
		projectile.advance(delta)
		if _host._vfx != null:
			_host._vfx.advance_projectile(projectile, delta)
		if is_instance_valid(projectile) and not projectile.is_queued_for_deletion():
			alive.append(projectile)
	_host._projectiles = alive


func clear_projectiles() -> void:
	for projectile in _host._projectiles:
		if is_instance_valid(projectile):
			projectile.queue_free()
	_host._projectiles.clear()


func on_throw_hit(victim, dealt: int) -> void:
	if victim == null or not is_instance_valid(victim) or dealt <= 0:
		return
	_host._combo_count += 1
	_host._max_combo = maxi(_host._max_combo, _host._combo_count)
	_host._total_damage += dealt
	_host._combo_timer = _host.COMBO_WINDOW
	_host._last_move_id = "mika_fireball"
	_host._crit_pending = false
	_host._hit_stop = maxf(_host._hit_stop, 0.05)
	_host._show_damage(victim, dealt)
	if victim.has_method("squash"):
		victim.squash(1)
	if victim is Node2D:
		var hit_pos := LuckyBattleFx.contact_point(_host._hero, victim as Node2D, -90.0)
		var facing_right := true
		if _host._hero != null:
			facing_right = _host._hero.position.x <= (victim as Node2D).position.x
		var dir := Vector2(1.0 if facing_right else -1.0, -0.1)
		LuckyBattleFx.burst(_host._world, hit_pos, _host.THROW_COLOR, 4, dir)
		_host.add_world_kick(dir, 3.0)
		if _host._vfx != null:
			_host._vfx.play_hit(victim, 1, hit_pos, {"variant": "player", "facing": facing_right, "scale": 0.7})
	_host._sfx("hit_light")
	_host._update_labels()


## 蓄力冲击：练习场对木桩造成固定 30 伤害，和战斗普通敌人一致。
func on_charge_fired(hero) -> void:
	if not _host._active or hero == null:
		return
	if _host._vfx != null:
		_host._vfx.play_charge_release(hero)
	if _host._dummy == null or not _host._dummy.is_alive:
		return
	var before: int = _host._dummy.hp
	var mult: float = 3.5 if bool(hero.get("has_charge_shot_upgrade")) else 2.5
	var dmg: int = maxi(_host.CHARGE_SHOT_DAMAGE, roundi(float(hero.atk_melee) * mult))
	_host._dummy.take_damage(dmg, hero, {"hitstun": 0.26, "knockback": 180.0})
	var dealt: int = before - _host._dummy.hp
	if dealt <= 0:
		_host._sfx("whiff")
		return
	_host._combo_count += 1
	_host._max_combo = maxi(_host._max_combo, _host._combo_count)
	_host._total_damage += dealt
	_host._combo_timer = _host.COMBO_WINDOW
	_host._last_move_id = "mika_charge"
	_host._crit_pending = false
	_host._hit_stop = maxf(_host._hit_stop, 0.08)
	_host._show_damage(_host._dummy, dealt)
	if _host._dummy.has_method("squash"):
		_host._dummy.squash(2)
	var hit_pos := LuckyBattleFx.contact_point(hero, _host._dummy, -90.0)
	LuckyBattleFx.burst(_host._world, hit_pos, Color("#FFF9EA"), 18)
	_host.add_world_kick(Vector2(0.0, -1.0), 10.0)
	if _host._vfx != null:
		_host._vfx.play_hit(_host._dummy, 2, hit_pos, {"variant": "player"})
	_host._sfx("charge_release")
	_host._update_labels()
