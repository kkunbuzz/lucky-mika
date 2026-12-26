class_name TrainingComboBlock
extends RefCounted
## 练习模式连击与伤害区块：连击计时、命中回调（招式 / VFX / 音效 / 里程碑）、
## 暴击标记与伤害数字。计数与计时字段仍挂在宿主（LuckyMikaTraining）上。

const DamageNumberType = preload("res://scripts/ui/damage_number.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func tick_combo(delta: float) -> void:
	if _host._combo_timer <= 0.0:
		return
	_host._combo_timer = maxf(0.0, _host._combo_timer - delta)
	if _host._combo_timer <= 0.0 and _host._combo_count > 0:
		_host._combo_count = 0
		_host._update_labels()


func on_hit_landed(target_node, damage: int) -> void:
	_host._combo_count += 1
	_host._max_combo = maxi(_host._max_combo, _host._combo_count)
	_host._total_damage += maxi(0, damage)
	_host._combo_timer = _host.COMBO_WINDOW
	var tier := 1
	var hit_index := 1
	var total_hits := 1
	var hero = _host._hero
	var move = hero.current_move()
	var finisher := false
	if move != null:
		_host._last_move_id = String(move.id)
		tier = int(move.hitstop_tier)
		hit_index = int(hero.attack_hit_index()) if hero.has_method("attack_hit_index") else 1
		total_hits = maxi(1, int(move.hits))
		if String(move.id) == "mika_aerial" and total_hits > 1 and hit_index >= total_hits:
			tier = 3
			finisher = true
		_host._hit_stop = maxf(_host._hit_stop, 0.09 if tier >= 2 else 0.05)
	_host._show_damage(target_node, damage)
	var facing_right: bool = bool(hero.facing_right()) if hero != null and hero.has_method("facing_right") else true
	var strike_dir := Vector2(1.0 if facing_right else -1.0, -0.22 if tier >= 2 else -0.08)
	if finisher:
		strike_dir = Vector2(0.45 if facing_right else -0.45, 0.85)
	if target_node != null and is_instance_valid(target_node):
		if target_node.has_method("squash"):
			target_node.squash(tier)
		var hit_pos := LuckyBattleFx.contact_point(hero, target_node, -90.0)
		var particles := 16 if tier >= 3 else (9 if tier >= 2 else 4)
		LuckyBattleFx.burst(_host._world, hit_pos,
			Color("#FFF9EA") if tier >= 2 else Color("#6AE1CC"), particles, strike_dir)
		_host.add_world_kick(strike_dir, 9.5 if tier >= 3 else (6.5 if tier >= 2 else 3.2))
		if move != null and String(move.id) == "mika_heavy":
			LuckyBattleFx.shockwave(_host._world, target_node.position + Vector2(0.0, -8.0),
				Color("#F6C85A"), 108.0, 7.0, 0.28)
		var vfx = _host._vfx
		if vfx != null and move != null:
			vfx.play_move_hit(String(move.id), target_node, tier, hit_index, hit_pos, facing_right)
	_host._sfx("hit_heavy" if tier >= 2 else "hit_light")
	if _host._combo_count == 10 or _host._combo_count == 20 or _host._combo_count == 30:
		_host._sfx("combo_milestone")
	_host._crit_pending = false
	_host._update_labels()


func on_critical_hit(target_node, _damage: int) -> void:
	_host._crit_pending = true
	_host._sfx("crit_snap")
	if target_node != null and is_instance_valid(target_node) and _host._world != null:
		var hit_pos := LuckyBattleFx.contact_point(_host._hero, target_node, -88.0)
		LuckyBattleFx.burst(_host._world, hit_pos, Color("#FFF9EA"), 12)
		LuckyBattleFx.shockwave(_host._world, target_node.position + Vector2(0.0, -8.0),
			Color("#F6C85A"), 72.0, 5.0, 0.22, "critical_shockwave")


func show_damage(target_node, damage: int) -> void:
	if target_node == null or not is_instance_valid(target_node) or damage <= 0:
		return
	var number := DamageNumberType.new()
	var air := float(target_node.get("air_height")) if target_node.get("air_height") != null else 0.0
	number.position = target_node.position + Vector2(0.0, -110.0 - air)
	_host._world.add_child(number)
	number.setup(damage, DamageNumberType.KIND_CRIT if _host._crit_pending else DamageNumberType.KIND_NORMAL, target_node.get_instance_id())
