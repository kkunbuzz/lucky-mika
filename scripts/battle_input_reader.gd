class_name BattleInputReader
extends RefCounted
## 战斗输入读取：四方向采样与离散换带状态机。
#
# 只负责“玩家这一帧想往哪走、想换到哪条带”，不认识战斗节点；
# 出招/硬直期间是否锁移动由控制器在调用 tick_hero_lane 前判断。
# 测试可打开 use_input_override，用 input_override 代替真实外设。

const SettingsType = preload("res://scripts/ui/game_settings.gd")
const TouchInputType = preload("res://scripts/ui/touch_input_state.gd")

var use_input_override := false
var input_override := Vector2.ZERO
## 米卡当前所在的离散带索引。
var hero_lane_index := BattleConfig.HERO_START_LANE
var _lane_held_dir := 0
var _lane_hold_timer := 0.0
var _lane_repeat_timer := 0.0


## 重置到开局带（清场/重开时调用）。
func reset_lane() -> void:
	hero_lane_index = BattleConfig.HERO_START_LANE
	_lane_held_dir = 0
	_lane_hold_timer = 0.0
	_lane_repeat_timer = 0.0


## 径向死区重映射：把 [deadzone, 1] 线性拉回 [0, 1]，避免摇杆刚过死区就从 0 跳到 0.28。
static func rescale_stick(stick: Vector2, deadzone: float) -> Vector2:
	var length := stick.length()
	if length <= deadzone or deadzone >= 1.0:
		return Vector2.ZERO
	var scaled := clampf((length - deadzone) / (1.0 - deadzone), 0.0, 1.0)
	return (stick / length) * scaled


## 摇杆换带意图：要求纵轴足够深且不被横轴主导，避免左右走动时轻微手抖误换带。
static func stick_lane_intent(stick: Vector2, deadzone: float) -> int:
	var y_threshold := maxf(deadzone, 0.45)
	if absf(stick.y) < y_threshold:
		return 0
	if absf(stick.y) < absf(stick.x) * 0.55:
		return 0
	return -1 if stick.y < 0.0 else 1


## 换带意图：只返回 -1 / 0 / +1。键盘 W/S、方向键、十字键、左摇杆纵轴、
## 测试用 input_override 全部走这一个入口。
func read_lane_intent() -> int:
	if use_input_override:
		if input_override.y < -0.35:
			return -1
		if input_override.y > 0.35:
			return 1
		return 0
	var direction := 0
	if Input.is_key_pressed(SettingsType.key_code("move_up")) or Input.is_key_pressed(KEY_UP):
		direction -= 1
	if Input.is_key_pressed(SettingsType.key_code("move_down")) or Input.is_key_pressed(KEY_DOWN):
		direction += 1
	for device in Input.get_connected_joypads():
		var stick := Vector2(
			Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		direction += stick_lane_intent(stick, BattleConfig.PAD_DEADZONE)
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP):
			direction -= 1
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN):
			direction += 1
	# 触屏虚拟摇杆复用同一套防误换带阈值，避免横走时轻微拇指偏移切带。
	var touch_stick: Vector2 = TouchInputType.move_vector
	if touch_stick != Vector2.ZERO:
		direction += stick_lane_intent(touch_stick, BattleConfig.PAD_DEADZONE)
	return clampi(direction, -1, 1)


## 离散换带：按下立刻换一条并滑步到位；按住先等延迟再按固定节奏连换。
## 出招 / 硬直 / 倒地期间 intent 被控制器置 0，保留原有“出招不能自由移动”契约。
func tick_hero_lane(step: float, hero, locked: bool) -> void:
	var intent := 0 if locked else read_lane_intent()
	if intent != 0:
		if intent != _lane_held_dir:
			hero_lane_index = clampi(hero_lane_index + intent, 0, BattleConfig.BATTLE_LANE_COUNT - 1)
			_lane_held_dir = intent
			_lane_hold_timer = 0.0
			_lane_repeat_timer = BattleConfig.LANE_REPEAT_DELAY
		else:
			_lane_hold_timer += step
			if _lane_hold_timer >= BattleConfig.LANE_REPEAT_DELAY:
				_lane_repeat_timer -= step
				if _lane_repeat_timer <= 0.0:
					hero_lane_index = clampi(hero_lane_index + intent, 0, BattleConfig.BATTLE_LANE_COUNT - 1)
					_lane_repeat_timer = BattleConfig.LANE_REPEAT_INTERVAL
	else:
		_lane_held_dir = 0
		_lane_hold_timer = 0.0
		_lane_repeat_timer = 0.0
	if locked:
		hero.lane_sliding = false
		return
	var target_y := _lane_y(hero_lane_index)
	hero.position.y = move_toward(hero.position.y, target_y, BattleConfig.LANE_SWITCH_SPEED * step)
	# 还没落到带中心就继续滑：让表现层播走路而不是待机。
	hero.lane_sliding = absf(hero.position.y - target_y) > 0.5


## 四方向输入：WASD / 方向键 / 手柄左摇杆 + 十字键。
## x = 沿路左右，y = 纵深前后（控制器会把 y 交给离散换带）。
func read_move_input() -> Vector2:
	if use_input_override:
		return input_override.limit_length(1.0)
	var direction := Vector2.ZERO
	if Input.is_key_pressed(SettingsType.key_code("move_left")) or Input.is_key_pressed(KEY_LEFT):
		direction.x -= 1.0
	if Input.is_key_pressed(SettingsType.key_code("move_right")) or Input.is_key_pressed(KEY_RIGHT):
		direction.x += 1.0
	if Input.is_key_pressed(SettingsType.key_code("move_up")) or Input.is_key_pressed(KEY_UP):
		direction.y -= 1.0
	if Input.is_key_pressed(SettingsType.key_code("move_down")) or Input.is_key_pressed(KEY_DOWN):
		direction.y += 1.0
	for device in Input.get_connected_joypads():
		var stick := Vector2(
			Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		var scaled := rescale_stick(stick, BattleConfig.PAD_DEADZONE)
		if scaled != Vector2.ZERO:
			direction += scaled
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT):
			direction.x -= 1.0
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT):
			direction.x += 1.0
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP):
			direction.y -= 1.0
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN):
			direction.y += 1.0
	# 合并触屏虚拟摇杆；仅在未开启 use_input_override 时生效，保证离线测试零影响。
	var touch_stick: Vector2 = TouchInputType.move_vector
	if touch_stick != Vector2.ZERO:
		var touch_scaled := rescale_stick(touch_stick, BattleConfig.PAD_DEADZONE)
		if touch_scaled != Vector2.ZERO:
			direction += touch_scaled
	return direction.limit_length(1.0)


## 与控制器 lane_y() 同一口径：越界索引吸附到最近带。
func _lane_y(index: int) -> float:
	return BattleConfig.BATTLE_LANE_Y[clampi(index, 0, BattleConfig.BATTLE_LANE_COUNT - 1)]


## 翻滚跨带结束后，把离散换带索引同步到当前最近的纵深带，避免下一帧被拉回原带。
func sync_lane_to_y(y: float) -> void:
	var best_index := 0
	var best_dist := INF
	for i in range(BattleConfig.BATTLE_LANE_COUNT):
		var d: float = absf(float(BattleConfig.BATTLE_LANE_Y[i]) - y)
		if d < best_dist:
			best_dist = d
			best_index = i
	hero_lane_index = best_index
