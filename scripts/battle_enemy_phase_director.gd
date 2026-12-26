class_name BattleEnemyPhaseDirector
extends RefCounted
## 敌方能力表现：阶段切换（Boss 形态）、多命复活（99 号）、身份条显隐。
#
# 不持有状态：全部字段与常量都属于宿主 battle_enemy.gd，本类只经 _host 读写。
# 宿主不做强类型，经 _host 取到的值都是 Variant，派生局部量一律显式标类型（不能 :=）。
# 阶段阈值、无敌窗口、复活时长、覆盖字段的上下限全部沿用宿主常量与阵营表，本模块不改任何数值。

const EnemyRosterType = preload("res://scripts/enemy_roster.gd")

var _host


func _init(host) -> void:
	_host = host


## 玩家锁定目标时，让普通杂兵的名字/血条常亮。
func set_identity_locked(value: bool) -> void:
	if _host.identity_locked == value:
		return
	_host.identity_locked = value
	sync_identity_chrome()


func sync_identity_chrome() -> void:
	if _host.actor == null:
		return
	var reveal: float = _host._identity_reveal
	var visible: bool = _host.tier != "minion" or _host.identity_locked or reveal > 0.0
	_host.actor.set_identity_chrome_visible(visible)


## 一条命耗尽：播倒地演出并进入复活倒计时。is_alive 保持 true，
## 场上清场计数不会把它当成已击杀，波次不会提前结束。
func start_revive() -> void:
	_host._reviving = true
	var revive_down_time: float = _host.REVIVE_DOWN_TIME
	_host._revive_timer = revive_down_time
	_host._revive_beat_stage = 0
	var prev_pop_tween: Tween = _host._revive_pop_tween
	if prev_pop_tween != null and prev_pop_tween.is_valid():
		prev_pop_tween.kill()
	_host._revive_pop_tween = null
	_host._revive_pop_scale = Vector2.ONE
	var lives: int = _host.lives_remaining - 1
	_host.lives_remaining = lives
	_host._release_attack_slot()
	# 收掉所有行动/受控状态，避免躺着还在前摇、滑步或浮空。
	_host._attack_phase = 0.0
	_host._strong_attack_active = false
	_host.hitstun = 0.0
	_host._getup_lock = 0.0
	_host.knockback_vel = Vector2.ZERO
	_host.air_height = 0.0
	_host._air_velocity = 0.0
	_host._slam_pending = false
	# 整个倒地 + 起身过程都不可被攻击，finish_revive 再保留 1.2s 形态切换无敌。
	_host.invulnerable_timer = revive_down_time + 1.2
	if _host.actor != null:
		var foot_offset: float = _host.FOOT_OFFSET
		_host.actor.position.y = -foot_offset
		_host._revive_sprite_base_x = float(_host.actor.sprite.position.x) if _host.actor.sprite != null else 0.0
		if _host.actor.has_method("play_revive_down"):
			_host.actor.play_revive_down()
			_host.actor.modulate = Color.WHITE
		else:
			_host.actor.play_down()
			_host.actor.modulate = Color.WHITE
			if _host.actor.sprite != null:
				_host.actor.sprite.modulate = Color.WHITE
	else:
		_host._revive_sprite_base_x = 0.0
	_host.life_lost.emit(_host, lives)


## 倒地复活第二幕（0.48s~1.79s）：躯壳电流痉挛、胸口暗红核心心跳加速与两段蓄压报警。
## 严守坐标契约：只改视觉子节点 actor.sprite，绝不改动 _host.position.x 或 _base_visual_scale。
func tick_revive(_step: float) -> void:
	var total_time: float = maxf(0.01, float(_host.REVIVE_DOWN_TIME))
	var elapsed: float = total_time - float(_host._revive_timer)
	var p: float = clampf(elapsed / total_time, 0.0, 1.0)
	if elapsed >= 0.48 and _host.actor != null and _host.actor.sprite != null:
		var jitter: float = sin(elapsed * 54.0) * lerpf(1.2, 5.5, p)
		_host.actor.sprite.position.x = float(_host._revive_sprite_base_x) + jitter
		var pulse: float = 0.5 + 0.5 * sin(elapsed * lerpf(18.0, 78.0, p))
		_host.actor.sprite.modulate = Color(
			1.0 + 0.42 * pulse,
			1.0 - 0.52 * pulse,
			1.0 - 0.40 * pulse,
			1.0)
	var beat_stage: int = _host._revive_beat_stage
	if elapsed >= 0.58 and beat_stage < 1:
		_host._revive_beat_stage = 1
		beat_stage = 1
		_host.revive_beat.emit(_host, 1)
	if elapsed >= 1.24 and beat_stage < 2:
		_host._revive_beat_stage = 2
		_host.revive_beat.emit(_host, 2)


## 复活倒计时结束：滤镜与精灵坐标彻底归位，血条回满，切到机器人 B 形态并播破壳张臂亮相。
func finish_revive() -> void:
	_host._reviving = false
	_host._revive_beat_stage = 0
	if _host.actor != null:
		_host.actor.modulate = Color.WHITE
		var foot_offset: float = _host.FOOT_OFFSET
		_host.actor.position.y = -foot_offset
		if _host.actor.sprite != null:
			_host.actor.sprite.modulate = Color.WHITE
			var base_x: float = float(_host._revive_sprite_base_x)
			if is_zero_approx(base_x) and float(_host.actor._base_sprite_x) != 0.0:
				base_x = float(_host.actor._base_sprite_x)
			_host.actor.sprite.position.x = base_x
	_host.stagger_timer = 0.0
	_host._boss99_pattern_step = 0
	var phases: Array = _host.phases
	if phases.size() > 1:
		var next_phase: Dictionary = phases[1]
		if next_phase.has("phase_hp"):
			var hp_scale: float = maxf(1.0, float(_host._hard_hp_scale))
			_host.max_hp = maxi(1, int(round(float(next_phase["phase_hp"]) * hp_scale)))
		_host.hp = _host.max_hp
		apply_phase(1)
		_host.phase_changed.emit(_host, next_phase)
	else:
		_host.hp = _host.max_hp
	if _host.actor != null:
		_host.actor.set_hp(_host.hp, _host.max_hp)
		_host.actor.play_idle()
		if _host.actor.has_independent_action(&"boss99_p2_push"):
			_host.actor.play_action(&"boss99_p2_push", 0.48)
		_play_revive_burst_scale()
	var invulnerable: float = _host.invulnerable_timer
	_host.invulnerable_timer = maxf(invulnerable, 1.2)


## 破壳起身 0.22s 纵向爆发张力回弹：(0.42, 0.58) -> (0.55, 0.46) -> (0.50, 0.50)，不改 _base_visual_scale。
func _play_revive_burst_scale() -> void:
	if _host.actor == null or _host.actor.sprite == null or not _host.is_inside_tree():
		return
	var prev_tween: Tween = _host._revive_pop_tween
	if prev_tween != null and prev_tween.is_valid():
		prev_tween.kill()
	_apply_revive_pop_ratio(Vector2(0.84, 1.16))
	var tween: Tween = _host.create_tween()
	_host._revive_pop_tween = tween
	tween.tween_method(_apply_revive_pop_ratio, Vector2(0.84, 1.16), Vector2(1.10, 0.92), 0.10) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_apply_revive_pop_ratio, Vector2(1.10, 0.92), Vector2.ONE, 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		_host._revive_pop_tween = null
		_apply_revive_pop_ratio(Vector2.ONE)
	)


func _apply_revive_pop_ratio(ratio: Vector2) -> void:
	_host._revive_pop_scale = ratio
	if _host.actor != null and _host.actor.sprite != null:
		var base_scale: float = float(_host.actor._base_visual_scale)
		_host.actor.sprite.scale = Vector2(base_scale * ratio.x, base_scale * ratio.y)


## 血量比例跨过阈值就切形态。
func check_phase() -> void:
	var phases: Array = _host.phases
	if phases.is_empty():
		return
	var max_hp: int = maxi(1, _host.max_hp)
	var ratio: float = float(_host.hp) / float(max_hp)
	var index: int = _host.phase_index
	while index + 1 < phases.size() and ratio <= float((phases[index + 1] as Dictionary).get("at", 0.0)):
		index += 1
		_host.phase_index = index
		apply_phase(index)
		_host.invulnerable_timer = 1.2
		_host.phase_changed.emit(_host, phases[index])


## 应用一个阶段的设定：换贴图、改数值、换能力。
func apply_phase(index: int) -> void:
	var phases: Array = _host.phases
	if index < 0 or index >= phases.size():
		return
	_host.phase_index = index
	var phase: Dictionary = phases[index]
	if phase.has("name"):
		_host.display_name = String(phase["name"])
	var display_name: String = _host.display_name
	if _host.actor != null:
		_host.actor.name_label.text = display_name
	var sheet: String = String(phase.get("sheet", ""))
	if sheet != "":
		_host._sheet_key = sheet
		if _host.actor != null:
			_host.actor.set_sheet(sheet)
	apply_overrides(phase.get("overrides", {}))


## 阶段覆盖：只改表里列出的字段，没写到的保持原值。
func apply_overrides(overrides: Dictionary) -> void:
	for field in EnemyRosterType.OVERRIDE_FIELDS:
		if not overrides.has(field):
			continue
		var value = overrides[field]
		match field:
			"atk":
				var atk_scale: float = maxf(1.0, float(_host._hard_atk_scale))
				_host.atk = maxi(0, roundi(float(value) * atk_scale))
			"cooldown":
				_host.attack_cooldown = maxf(0.1, float(value))
			"range":
				_host.attack_range = maxf(1.0, float(value))
			"speed":
				_host.move_speed = maxf(1.0, float(value))
			"role":
				_host.role = String(value)
			"ability":
				_host.ability = String(value)
				var ability_interval: float = _host.ability_interval
				_host._ability_timer = ability_interval * 0.5
			"ability_interval":
				_host.ability_interval = maxf(0.5, float(value))
				if overrides.has("ability"):
					var next_interval: float = _host.ability_interval
					_host._ability_timer = next_interval * 0.5
			"burst":
				_host.burst = maxi(1, int(value))
			"burst_spread":
				_host.burst_spread = float(value)
			"summon_key":
				_host.summon_key = String(value)
			"summon_count":
				_host.summon_count = maxi(0, int(value))
			"heal_amount":
				_host.heal_amount = maxi(0, int(value))
			"heal_radius":
				_host.heal_radius = float(value)
			"shield_reduction":
				_host.shield_reduction = clampf(float(value), 0.0, 0.9)
			"shield_duration":
				_host.shield_duration = maxf(0.0, float(value))
			"shield_radius":
				_host.shield_radius = float(value)
			"flight_time":
				_host.flight_time = maxf(0.0, float(value))
			"blast_radius":
				_host.blast_radius = maxf(0.0, float(value))
			"max_hit_ratio":
				_host.max_hit_ratio = maxf(0.0, float(value))
