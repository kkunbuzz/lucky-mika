class_name LuckyMikaTraining
extends Control
## 家中的木桩练习模式。
##
## 直接复用 battle_ally 的真实 A/B 连招、重击、翻滚、跳跃和 3 条换带；
## 木桩只负责挨打、浮空、击退和重置，没有 AI、不会还手、不会死。
## 宿主只保留世界装配、开关 / 重置、帧循环与 battle_ally 契约；HUD、输入、
## 投掷 / 蓄力、连击与伤害数字分别由四个 RefCounted 模块承载（零行为变化）。

signal closed()
signal checklist_completed()

const UiBlockType = preload("res://scripts/ui/training_ui_block.gd")
const InputReaderType = preload("res://scripts/ui/training_input_reader.gd")
const ProjectileBlockType = preload("res://scripts/ui/training_projectile_block.gd")
const ComboBlockType = preload("res://scripts/ui/training_combo_block.gd")
const HeroType = preload("res://scripts/battle_ally.gd")
const DummyType = preload("res://scripts/ui/training_dummy.gd")
const VfxDirectorType = preload("res://scripts/battle_vfx_director.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

const HEAVY_SWING_MOVES := {
	"mika_heavy": true,
	"mika_attack_3": true,
	"mika_roundhouse_kick": true,
	"mika_cross_punch_b": true,
	"mika_surprise_uppercut": true,
	"mika_dash_slash": true,
}

const LANE_COUNT := 3
const LANE_Y := [-37.0, 7.0, 51.0]
const HERO_START_LANE := 1
const LANE_SWITCH_SPEED := 620.0
const LANE_REPEAT_DELAY := 0.20
const LANE_REPEAT_INTERVAL := 0.14
const PAD_DEADZONE := 0.28
const COMBO_WINDOW := 2.5
const HERO_START_OFFSET := 210.0
const TRAINING_HALF_WIDTH := 360.0
const PAD_JUMP := JOY_BUTTON_A
const PAD_ATTACK := JOY_BUTTON_X
const PAD_DASH := JOY_BUTTON_B
const PAD_THROW := JOY_BUTTON_Y
const PAD_HEAVY := JOY_BUTTON_RIGHT_SHOULDER
const PAD_CHARGE := JOY_BUTTON_LEFT_SHOULDER
const PAD_FOLLOW := JOY_BUTTON_RIGHT_STICK
const THROW_RANGE := 500.0
const THROW_SPEED := 520.0
const THROW_COLOR := Color("#6AE1CC")
const CHARGE_SHOT_DAMAGE := 30

const MOVE_LABELS := {
	"mika_attack_1": "A1 · 直拳",
	"mika_attack_2": "A2 · 追拳",
	"mika_attack_3": "A3 · 挑空",
	"mika_swoop_kick": "A4 · 空中下劈",
	"mika_aerial": "A5 · 空中三连",
	"mika_cross_punch_b": "K3 · 回身重拳",
	"mika_high_kick": "K1 · 高踢",
	"mika_roundhouse_kick": "K2 · 回旋踢",
	"mika_surprise_uppercut": "上勾拳（B4）",
	"mika_dash_slash": "冲刺斩（翻滚中 J/左键）",
	"mika_heavy": "重击",
	"mika_fireball": "E · 火球",
	"mika_charge": "R · 蓄力冲击",
}

const CHECKLIST_SPECS := [
	{"id": "stance_switch", "label": "主动切姿（Q 切拳/脚破防）"},
	{"id": "heavy_hit", "label": "重击破防（L/右键 重击）"},
	{"id": "aerial_followup", "label": "挑空空连（挑空后 J/左键）"},
	{"id": "fireball_hit", "label": "掌心火球（E 命中木桩）"},
	{"id": "charge_blast", "label": "蓄力震地（长按 R 释放）"},
]

## battle_ally 通过 battle.get("enemies") 取目标；这里只需要一个数组。
var enemies: Array = []
var use_input_override := false
var input_override := Vector2.ZERO
## 由 main_v2 注入；无头测试中保持空 Callable 即静音。
var sfx: Callable = Callable()

var _active := false
var _ground_y := 0.0
var _practice_center_x := 0.0
var _training_left := 0.0
var _training_right := 0.0
var _hero_start := Vector2.ZERO
var _hero = null
var _dummy = null
var _world: Node2D = null
var _vfx: BattleVfxDirector = null
var _hero_lane_index := HERO_START_LANE
var _lane_held_dir := 0
var _lane_hold_timer := 0.0
var _lane_repeat_timer := 0.0

var _combo_count := 0
var _max_combo := 0
var _combo_timer := 0.0
var _total_damage := 0
var _last_move_id := ""
var _crit_pending := false
var _hit_stop := 0.0
var _kick_offset := Vector2.ZERO

var _combo_label: Label = null
var _max_label: Label = null
var _move_label: Label = null
var _route_label: Label = null
var _damage_label: Label = null
var _ability_label: Label = null
var _ability_text := ""
var _projectiles: Array = []
var _checklist_done: Dictionary = {}
var _checklist_notified := false

var _ui = null
var _input = null
var _projectile_block = null
var _combo_block = null


func _init() -> void:
	_ui = UiBlockType.new()
	_ui.initialize(self)
	_input = InputReaderType.new()
	_input.initialize(self)
	_projectile_block = ProjectileBlockType.new()
	_projectile_block.initialize(self)
	_combo_block = ComboBlockType.new()
	_combo_block.initialize(self)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	_build_world()
	_build_ui()


func _build_world() -> void:
	_world = Node2D.new()
	_world.name = "TrainingWorld"
	_world.y_sort_enabled = true
	_world.z_index = 10
	add_child(_world)
	_vfx = VfxDirectorType.new()
	_vfx.initialize(_world, self)

	_dummy = DummyType.new()
	_dummy.name = "PracticeDummy"
	_world.add_child(_dummy)

	_hero = HeroType.new()
	_hero.name = "TrainingMika"
	_world.add_child(_hero)
	_hero.setup({
		"key": "mika",
		"name": "米卡",
		"role": "melee",
		"hp": 180,
		"atk": 14,
		"range": 150.0,
		"speed": 140.0,
		"cooldown": 0.8,
		"scale": 0.98,
	})
	_hero.battle = self
	# 练习场默认解锁全部基础招式，包括战斗里要靠卡牌拿到的蓄力冲击。
	_hero.has_charge_shot = true
	_hero.hit_landed.connect(_on_hit_landed)
	_hero.critical_hit.connect(_on_critical_hit)
	_hero.charge_fired.connect(_on_charge_fired)
	_hero.attack_started.connect(_on_attack_started)
	_hero.attack_sub_hit_started.connect(_on_attack_sub_hit_started)
	_hero.follow_started.connect(_on_follow_started)
	_hero.dashed.connect(_on_dashed)
	_hero.landed.connect(_on_landed)
	_hero.stance_changed.connect(_on_stance_changed)
	_hero.died.connect(func(_unit) -> void: close())
	enemies = [_dummy]


func _build_ui() -> void:
	_ui.build()


func open(ground_y: float, practice_center_x: float,
		room_left: float, room_right: float) -> void:
	_ground_y = ground_y
	_practice_center_x = practice_center_x
	_training_left = maxf(room_left, practice_center_x - TRAINING_HALF_WIDTH)
	_training_right = minf(room_right, practice_center_x + TRAINING_HALF_WIDTH)
	_hero_start = Vector2(practice_center_x - HERO_START_OFFSET,
		ground_y + float(LANE_Y[HERO_START_LANE]))
	_hero_lane_index = HERO_START_LANE
	_lane_held_dir = 0
	_lane_hold_timer = 0.0
	_lane_repeat_timer = 0.0
	_dummy.setup_at(
		Vector2(practice_center_x, ground_y + float(LANE_Y[LANE_COUNT - 1])),
		_training_left,
		_training_right
	)
	_hero.set_bounds(_training_left, _training_right,
		ground_y + float(LANE_Y[LANE_COUNT - 1]), ground_y + float(LANE_Y[0]))
	_clear_projectiles()
	if _vfx != null:
		_vfx.clear_transient_world()
	_reset_training()
	visible = true
	set_process(true)
	modal_open_changed(true)


func close() -> void:
	if not _active:
		return
	end_charge_shot()
	_clear_projectiles()
	if _vfx != null:
		_vfx.clear_transient_world()
	_kick_offset = Vector2.ZERO
	if _world != null:
		_world.position = Vector2.ZERO
	_active = false
	visible = false
	set_process(false)
	modal_open_changed(false)
	closed.emit()


func modal_open_changed(open_value: bool) -> void:
	# 给测试和外部查询用的轻量状态钩子。
	if open_value:
		_active = true
	elif _active:
		_active = false


func is_active() -> bool:
	return _active


func _reset_training() -> void:
	if _hero == null or _dummy == null:
		return
	_clear_projectiles()
	if _vfx != null:
		_vfx.clear_transient_world()
	_dummy.reset()
	_hero.position = _hero_start
	_hero._cancel_follow()
	_hero.release_charge()
	_hero._cancel_attack()
	_hero.reset_stance()
	_hero.has_charge_shot = true
	_hero.hp = _hero.max_hp
	_hero.is_invulnerable = false
	_hero._heavy_cooldown = 0.0
	_hero._dash_cooldown = 0.0
	_hero._cooldown_left = 0.0
	_hero._throw_cooldown = 0.0
	_hero._charge_cooldown = 0.0
	_hero._charge_cooldown_total = 0.0
	_hero._launch_air_followup_timer = 0.0
	_hero.current_target = _dummy
	_hero._set_facing(true)
	_enemies_refresh()
	_combo_count = 0
	_max_combo = 0
	_combo_timer = 0.0
	_total_damage = 0
	_last_move_id = ""
	_crit_pending = false
	_hit_stop = 0.0
	_kick_offset = Vector2.ZERO
	if _world != null:
		_world.position = Vector2.ZERO
	_update_labels()


func _enemies_refresh() -> void:
	enemies.clear()
	enemies.append(_dummy)


func _process(delta: float) -> void:
	if not _active or not is_visible_in_tree():
		return
	var step := delta
	if _hit_stop > 0.0:
		_hit_stop = maxf(0.0, _hit_stop - delta)
		step *= 0.1
	_tick_combo(delta)
	var direction := _read_move_input()
	_hero.move_input = Vector2(direction.x, 0.0)
	_tick_lane(step)
	_hero.current_target = _dummy
	var target_y := _ground_y + float(LANE_Y[_hero_lane_index])
	_hero.lane_sliding = absf(_hero.position.y - target_y) > 0.5
	_hero.tick(step)
	var finished_dash: bool = _hero.has_method("consume_just_finished_dash") and bool(_hero.consume_just_finished_dash())
	var finished_follow: bool = _hero.has_method("consume_just_finished_follow") and bool(_hero.consume_just_finished_follow())
	if finished_dash or finished_follow:
		# 斜向翻滚或追猎落地后把目标带对齐到当前最近带，防止每帧被强行拉回原带。
		var best_idx := _hero_lane_index
		var best_dist := INF
		for li in range(LANE_Y.size()):
			var ly := _ground_y + float(LANE_Y[li])
			var d := absf(_hero.position.y - ly)
			if d < best_dist:
				best_dist = d
				best_idx = li
		_hero_lane_index = best_idx
		target_y = _ground_y + float(LANE_Y[_hero_lane_index])
	var free_y: bool = _hero.is_dashing() or _hero.is_following()
	if not free_y:
		_hero.position.y = move_toward(_hero.position.y, target_y, LANE_SWITCH_SPEED * step)
	_hero.lane_sliding = not free_y and absf(_hero.position.y - target_y) > 0.5
	_hero.apply_perspective(_perspective_scale(_hero.position.y))
	_dummy.tick(step)
	_tick_projectiles(step)
	if _vfx != null:
		_vfx.advance(step)
		_vfx.advance_hud(delta)
	_tick_world_kick(delta)
	_update_ability_label()


func add_world_kick(direction: Vector2, pixels: float) -> void:
	if direction == Vector2.ZERO or pixels <= 0.0:
		return
	_kick_offset = (_kick_offset + direction.normalized() * pixels).limit_length(14.0)


func _tick_world_kick(delta: float) -> void:
	if _world == null:
		return
	if _kick_offset != Vector2.ZERO:
		_kick_offset *= exp(-26.0 * delta)
		if _kick_offset.length_squared() < 0.04:
			_kick_offset = Vector2.ZERO
	_world.position = _kick_offset * SettingsType.shake_strength()


func _tick_combo(delta: float) -> void:
	_combo_block.tick_combo(delta)


func _read_move_input() -> Vector2:
	return _input.read_move_input()


func _tick_lane(delta: float) -> void:
	_input.tick_lane(delta)


func _read_lane_intent() -> int:
	return _input.read_lane_intent()


func _perspective_scale(depth_y: float) -> float:
	var local_y := depth_y - _ground_y
	var back_y := float(LANE_Y[0])
	var front_y := float(LANE_Y[LANE_COUNT - 1])
	return lerpf(0.88, 1.12,
		clampf((local_y - back_y) / (front_y - back_y), 0.0, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	_input.handle_event(event)


func throw_skill() -> bool:
	return _projectile_block.throw_skill()


func begin_charge_shot() -> bool:
	return _projectile_block.begin_charge_shot()


func end_charge_shot() -> void:
	_projectile_block.end_charge_shot()


func _tick_projectiles(delta: float) -> void:
	_projectile_block.tick_projectiles(delta)


func _clear_projectiles() -> void:
	_projectile_block.clear_projectiles()


func _on_throw_hit(victim, dealt: int) -> void:
	_projectile_block.on_throw_hit(victim, dealt)
	if dealt > 0:
		mark_checklist_item("fireball_hit")


func _on_charge_fired(hero) -> void:
	_projectile_block.on_charge_fired(hero)
	mark_checklist_item("charge_blast")


func _update_ability_label() -> void:
	_ui.update_ability_label()


func _sfx(cue_name: String) -> void:
	if sfx.is_valid():
		sfx.call(cue_name)


func _dash_direction() -> Vector2:
	if _hero.move_input.length() > 0.01:
		return _hero.move_input
	return Vector2.RIGHT if _hero.facing_right() else Vector2.LEFT


func _on_attack_started(hero, move_id: String) -> void:
	_sfx("swing_heavy" if HEAVY_SWING_MOVES.has(move_id) else "whiff")
	if _vfx != null and hero != null:
		_vfx.play_move_startup(move_id, hero)


func _on_attack_sub_hit_started(hero, move_id: String, hit_index: int) -> void:
	if _vfx != null and hero != null:
		_vfx.play_move_active(move_id, hero, hit_index)


func _on_follow_started(hero, target) -> void:
	if _vfx != null and hero != null:
		_vfx.play_follow_lock(hero, target)


func _on_dashed(hero) -> void:
	_sfx("dash")
	if hero != null and _world != null:
		var back_dir := Vector2(-1.0 if hero.facing_right() else 1.0, -0.3)
		LuckyBattleFx.burst(_world, hero.position + Vector2(0.0, -18.0), Color("#9DD8C9"), 4, back_dir)
	if _vfx != null and hero != null:
		_vfx.play_cue("dash.afterimage", hero.position + Vector2(0.0, -60.0),
			{"facing": hero.facing_right(), "scale": 0.72, "z_index": 16})


func _on_landed(hero) -> void:
	_sfx("land")
	if _vfx != null and hero != null:
		_vfx.play_cue("jump.land", hero.position + Vector2(0.0, -6.0))


func _on_hit_landed(target_node, damage: int) -> void:
	_combo_block.on_hit_landed(target_node, damage)
	if _last_move_id == "mika_heavy":
		mark_checklist_item("heavy_hit")
	elif _last_move_id == "mika_aerial":
		mark_checklist_item("aerial_followup")


func _on_stance_changed(_h, _stance: String) -> void:
	_update_labels()
	mark_checklist_item("stance_switch")


func mark_checklist_item(item_id: String) -> bool:
	if _checklist_done.has(item_id):
		return false
	var valid := false
	for spec in CHECKLIST_SPECS:
		if String((spec as Dictionary).get("id", "")) == item_id:
			valid = true
			break
	if not valid:
		return false
	_checklist_done[item_id] = true
	_sfx("stamp")
	if _ui != null and _ui.has_method("update_checklist"):
		_ui.update_checklist()
	if is_checklist_complete() and not _checklist_notified:
		_checklist_notified = true
		checklist_completed.emit()
	return true


func checklist_completed_count() -> int:
	return _checklist_done.size()


func is_checklist_complete() -> bool:
	return _checklist_done.size() >= CHECKLIST_SPECS.size()


func _on_critical_hit(_target_node, _damage: int) -> void:
	_combo_block.on_critical_hit(_target_node, _damage)


func _show_damage(target_node, damage: int) -> void:
	_combo_block.show_damage(target_node, damage)


func _update_labels() -> void:
	_ui.update_labels()


## 木桩练习没有召唤物；battle_ally 会用这个方法查攻速光环。
func has_active_summon(_summon_key: String) -> bool:
	return false


func lane_count() -> int:
	return LANE_COUNT


func lane_y(index: int) -> float:
	return _ground_y + float(LANE_Y[clampi(index, 0, LANE_COUNT - 1)])


func lane_index_of_y(depth_y: float) -> int:
	var local_y := depth_y - _ground_y
	var best := 0
	var best_distance := INF
	for index in range(LANE_COUNT):
		var distance := absf(float(LANE_Y[index]) - local_y)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best
