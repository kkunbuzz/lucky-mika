class_name HomeMovement
extends RefCounted
## 家中走动与换带：四方向采样、离散换带状态机、书桌实体碰撞。
#
# 与战斗共用同一套换带肌肉记忆（LANE_Y / 换带节拍由 host 统一给）。
# host 不做强类型，避免类引用环；host 常量/属性访问返回 Variant，派生局部量显式标类型。

const SettingsType = preload("res://scripts/ui/game_settings.gd")
const InputReaderType = preload("res://scripts/battle_input_reader.gd")
const TouchInputType = preload("res://scripts/ui/touch_input_state.gd")

var _host = null
var lane_held_dir := 0
var lane_hold_timer := 0.0
var lane_repeat_timer := 0.0
## 点击/手柄切点自动寻路状态：平滑走到目标位置并按需自动触发互动，手动输入随时打断。
var auto_active := false
var auto_target_x := 0.0
var auto_target_lane := 1
var auto_target_station := ""
var auto_trigger_on_arrive := false


func initialize(host) -> void:
	_host = host


func tick_lane(delta: float) -> void:
	var intent := read_lane_intent()
	if intent != 0:
		if intent != lane_held_dir:
			step_lane(intent)
			lane_held_dir = intent
			lane_hold_timer = 0.0
			var repeat_delay: float = _host.LANE_REPEAT_DELAY
			lane_repeat_timer = repeat_delay
		else:
			lane_hold_timer += delta
			var hold_delay: float = _host.LANE_REPEAT_DELAY
			if lane_hold_timer >= hold_delay:
				lane_repeat_timer -= delta
				if lane_repeat_timer <= 0.0:
					step_lane(intent)
					var repeat_interval: float = _host.LANE_REPEAT_INTERVAL
					lane_repeat_timer = repeat_interval
	else:
		lane_held_dir = 0
		lane_hold_timer = 0.0
		lane_repeat_timer = 0.0


## 冻结/失焦时清掉换带按住状态与未完成的自动寻路，避免恢复后连跳。
func reset_hold() -> void:
	lane_held_dir = 0
	lane_hold_timer = 0.0
	lane_repeat_timer = 0.0
	cancel_auto_walk()


func start_auto_walk(target_x: float, target_lane: int,
		station: String = "", trigger_on_arrive: bool = false) -> void:
	var host_size: Vector2 = _host.size
	var margin: float = _host.HERO_MARGIN
	var max_x := maxf(margin, host_size.x - margin)
	auto_target_x = clampf(target_x, margin, max_x)
	auto_target_lane = clampi(target_lane, 0, int(_host.LANE_COUNT) - 1)
	auto_target_station = station
	auto_trigger_on_arrive = trigger_on_arrive
	auto_active = true


func cancel_auto_walk() -> void:
	auto_active = false
	auto_target_station = ""
	auto_trigger_on_arrive = false


func is_auto_walking() -> bool:
	return auto_active


## 推进自动寻路：自动绕开书桌后带碰撞、顺滑换带并走向目标点，抵达时回传待触发站位。
func tick_auto_walk(delta: float) -> Dictionary:
	if not auto_active:
		return {"moving": false, "arrived_station": "", "trigger": false}
	var lane_count: int = int(_host.LANE_COUNT)
	var cur_lane: int = int(_host.lane_index)
	var cur_x: float = float(_host.hero_x)
	var desk_in_way := false
	if cur_lane < lane_count - 1:
		var desk: Node2D = _host._props.get("JournalDesk")
		if desk != null:
			var half := desk_block_half() + 8.0
			var lo := minf(cur_x, auto_target_x)
			var hi := maxf(cur_x, auto_target_x)
			desk_in_way = hi > desk.position.x - half and lo < desk.position.x + half
	var desired_lane := (lane_count - 1) if desk_in_way else auto_target_lane
	var anchor: Node2D = _host._hero_anchor
	var ground_y: float = float(_host._ground_y)
	var lanes: Array = _host.LANE_Y
	var cur_lane_y := ground_y + float(lanes[cur_lane])
	var near_lane_y := anchor == null or absf(anchor.position.y - cur_lane_y) <= 8.0
	if cur_lane != desired_lane and near_lane_y:
		step_lane(1 if desired_lane > cur_lane else -1)
		cur_lane = int(_host.lane_index)

	var moved_x := false
	var speed: float = float(_host.MOVE_SPEED) * 1.15
	var dx := auto_target_x - cur_x
	if absf(dx) > 4.0:
		var step_x := move_toward(cur_x, auto_target_x, speed * delta)
		var resolved_x := resolve_desk_collision(step_x)
		if absf(resolved_x - cur_x) > 0.05:
			_host.hero_x = resolved_x
			_host._set_facing(dx > 0.0)
			moved_x = true

	var now_x: float = float(_host.hero_x)
	var now_lane: int = int(_host.lane_index)
	var now_lane_y := ground_y + float(lanes[now_lane])
	var sliding := anchor != null and absf(anchor.position.y - now_lane_y) > 2.0
	if absf(now_x - auto_target_x) <= 5.0 and now_lane == auto_target_lane and not sliding:
		_host.hero_x = auto_target_x
		var station := auto_target_station
		var trigger := auto_trigger_on_arrive
		cancel_auto_walk()
		return {"moving": false, "arrived_station": station, "trigger": trigger}
	return {"moving": moved_x or sliding or now_lane != desired_lane, "arrived_station": "", "trigger": false}


## 书桌占掉的后带位置不能直接踏进去：否则米卡会站到桌面下方穿模。
func step_lane(intent: int) -> void:
	var lane_count: int = _host.LANE_COUNT
	var lane_index: int = _host.lane_index
	var next_lane := clampi(lane_index + intent, 0, lane_count - 1)
	if next_lane == lane_index:
		return
	var hero_x: float = _host.hero_x
	if desk_blocks_x(hero_x, next_lane):
		return
	_host.lane_index = next_lane


func desk_block_half() -> float:
	var half_width: float = _host.DESK_BLOCK_HALF_W
	var art_scale: float = _host._home_art_scale()
	return half_width * art_scale


func desk_blocks_x(x: float, lane: int) -> bool:
	var lane_count: int = _host.LANE_COUNT
	# 最前带在桌脚之前，属于“从桌子前面走过”，不算穿过桌体。
	if lane >= lane_count - 1:
		return false
	var desk: Node2D = _host._props.get("JournalDesk")
	if desk == null:
		return false
	var half := desk_block_half()
	return x > desk.position.x - half and x < desk.position.x + half


## 后带走到桌沿时停住；不会瞬移，也不会把米卡塞进桌子下面。
func resolve_desk_collision(next_x: float) -> float:
	var lane_index: int = _host.lane_index
	if not desk_blocks_x(next_x, lane_index):
		return next_x
	var desk: Node2D = _host._props.get("JournalDesk")
	if desk == null:
		return next_x
	var half := desk_block_half()
	var hero_x: float = _host.hero_x
	if hero_x <= desk.position.x:
		return minf(next_x, desk.position.x - half)
	return maxf(next_x, desk.position.x + half)


func read_move_input() -> Vector2:
	if _host.use_input_override:
		var override: Vector2 = _host.input_override
		return override.limit_length(1.0)
	var direction := Vector2.ZERO
	if Input.is_key_pressed(SettingsType.key_code("move_left")) or Input.is_key_pressed(KEY_LEFT):
		direction.x -= 1.0
	if Input.is_key_pressed(SettingsType.key_code("move_right")) or Input.is_key_pressed(KEY_RIGHT):
		direction.x += 1.0
	if Input.is_key_pressed(SettingsType.key_code("move_up")) or Input.is_key_pressed(KEY_UP):
		direction.y -= 1.0
	if Input.is_key_pressed(SettingsType.key_code("move_down")) or Input.is_key_pressed(KEY_DOWN):
		direction.y += 1.0
	var deadzone: float = _host.PAD_DEADZONE
	for device in Input.get_connected_joypads():
		var stick := Vector2(
			Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		var scaled: Vector2 = InputReaderType.rescale_stick(stick, deadzone)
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
	# 家中走动合并触屏虚拟摇杆，复用战斗径向死区重映射保持同一套手感。
	var touch_stick: Vector2 = TouchInputType.move_vector
	if touch_stick != Vector2.ZERO:
		var touch_scaled: Vector2 = InputReaderType.rescale_stick(touch_stick, deadzone)
		if touch_scaled != Vector2.ZERO:
			direction += touch_scaled
	return direction.limit_length(1.0)


func read_lane_intent() -> int:
	if _host.use_input_override:
		var override: Vector2 = _host.input_override
		if override.y < -0.35:
			return -1
		if override.y > 0.35:
			return 1
		return 0
	var direction := 0
	if Input.is_key_pressed(SettingsType.key_code("move_up")) or Input.is_key_pressed(KEY_UP):
		direction -= 1
	if Input.is_key_pressed(SettingsType.key_code("move_down")) or Input.is_key_pressed(KEY_DOWN):
		direction += 1
	var deadzone: float = _host.PAD_DEADZONE
	for device in Input.get_connected_joypads():
		var stick := Vector2(
			Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		direction += InputReaderType.stick_lane_intent(stick, deadzone)
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP):
			direction -= 1
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN):
			direction += 1
	# 触屏摇杆纵轴换带与手柄同一口径，横走不会误撞书桌后带。
	var touch_stick: Vector2 = TouchInputType.move_vector
	if touch_stick != Vector2.ZERO:
		direction += InputReaderType.stick_lane_intent(touch_stick, deadzone)
	return clampi(direction, -1, 1)
