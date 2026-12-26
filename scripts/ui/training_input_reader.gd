class_name TrainingInputReader
extends RefCounted
## 练习模式输入读取：四方向移动采样、离散换带状态机、鼠标左右键、键盘与手柄按键分发。
# 只读宿主的输入覆盖与常量；按键触发的招式仍走宿主薄委托，行为与原实现一致。

const SettingsType = preload("res://scripts/ui/game_settings.gd")
const InputReaderType = preload("res://scripts/battle_input_reader.gd")
const TouchInputType = preload("res://scripts/ui/touch_input_state.gd")

var _host = null
var _lt_pressed := false
var _rt_pressed := false


func initialize(host) -> void:
	_host = host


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
	# 木桩练习合并触屏虚拟摇杆，未开启 use_input_override 时才读取。
	var touch_stick: Vector2 = TouchInputType.move_vector
	if touch_stick != Vector2.ZERO:
		var touch_scaled: Vector2 = InputReaderType.rescale_stick(touch_stick, deadzone)
		if touch_scaled != Vector2.ZERO:
			direction += touch_scaled
	return direction.limit_length(1.0)


func tick_lane(delta: float) -> void:
	var hero = _host._hero
	var locked: bool = hero.attack_state != "" or hero.hitstun > 0.0
	var intent := 0 if locked else read_lane_intent()
	if intent != 0:
		if intent != _host._lane_held_dir:
			_host._hero_lane_index = clampi(_host._hero_lane_index + intent, 0, _host.LANE_COUNT - 1)
			_host._lane_held_dir = intent
			_host._lane_hold_timer = 0.0
			_host._lane_repeat_timer = _host.LANE_REPEAT_DELAY
		else:
			_host._lane_hold_timer += delta
			if _host._lane_hold_timer >= _host.LANE_REPEAT_DELAY:
				_host._lane_repeat_timer -= delta
				if _host._lane_repeat_timer <= 0.0:
					_host._hero_lane_index = clampi(_host._hero_lane_index + intent, 0, _host.LANE_COUNT - 1)
					_host._lane_repeat_timer = _host.LANE_REPEAT_INTERVAL
	else:
		_host._lane_held_dir = 0
		_host._lane_hold_timer = 0.0
		_host._lane_repeat_timer = 0.0
	if locked:
		_host._lane_held_dir = 0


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
	# 木桩练习复用防误换带摇杆意图，与正式战斗肌肉记忆一致。
	var touch_stick: Vector2 = TouchInputType.move_vector
	if touch_stick != Vector2.ZERO:
		direction += InputReaderType.stick_lane_intent(touch_stick, deadzone)
	return clampi(direction, -1, 1)


func handle_event(event: InputEvent) -> void:
	if not _host._active or not _host.is_visible_in_tree():
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.keycode == SettingsType.key_code("charge"):
			if key.echo:
				return
			if key.pressed:
				_host.begin_charge_shot()
			else:
				_host.end_charge_shot()
			_host.get_viewport().set_input_as_handled()
			return
		if not key.pressed or key.echo:
			return
		if key.keycode == SettingsType.key_code("attack"):
			_host._hero.attack_input()
			_host.get_viewport().set_input_as_handled()
		elif key.keycode == SettingsType.key_code("throw"):
			_host.throw_skill()
			_host.get_viewport().set_input_as_handled()
		elif key.keycode == SettingsType.key_code("heavy"):
			if not _host._hero.heavy_input():
				_host._hero.buffer_action("heavy")
			_host.get_viewport().set_input_as_handled()
		elif key.keycode == SettingsType.key_code("jump"):
			if _host._hero.jump():
				_host._sfx("jump")
			_host.get_viewport().set_input_as_handled()
		elif key.keycode == SettingsType.key_code("dash") or key.keycode == KEY_CTRL:
			_host._hero.dash(_host._dash_direction())
			_host.get_viewport().set_input_as_handled()
		elif key.keycode == SettingsType.key_code("follow"):
			_host._hero.follow_input()
			_host.get_viewport().set_input_as_handled()
		elif key.keycode == SettingsType.key_code("stance"):
			if _host._hero.stance_switch_input():
				_host.get_viewport().set_input_as_handled()
		elif key.keycode == KEY_F5:
			_host._reset_training()
			_host.get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		# 忽略触屏合成的模拟鼠标事件，避免移动端虚拟按键外点触误攻。
		if mouse.device == InputEvent.DEVICE_ID_EMULATION or not mouse.pressed:
			return
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			_host._hero.attack_input()
			_host.get_viewport().set_input_as_handled()
		elif mouse.button_index == MOUSE_BUTTON_RIGHT:
			if not _host._hero.heavy_input():
				_host._hero.buffer_action("heavy")
			_host.get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if motion.axis == JOY_AXIS_TRIGGER_LEFT:
			var pressed_now := motion.axis_value >= 0.55
			if pressed_now and not _lt_pressed:
				if _host._hero.stance_switch_input():
					_host.get_viewport().set_input_as_handled()
			_lt_pressed = pressed_now
		elif motion.axis == JOY_AXIS_TRIGGER_RIGHT:
			if motion.axis_value >= 0.55 and not _rt_pressed:
				_rt_pressed = true
				if not _host._hero.heavy_input():
					_host._hero.buffer_action("heavy")
				_host.get_viewport().set_input_as_handled()
			elif motion.axis_value < 0.35:
				_rt_pressed = false
	elif event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if pad.button_index == _host.PAD_CHARGE:
			if pad.pressed:
				_host.begin_charge_shot()
			else:
				_host.end_charge_shot()
			_host.get_viewport().set_input_as_handled()
			return
		if not pad.pressed:
			return
		if pad.button_index == JOY_BUTTON_START:
			_host.close()
		elif pad.button_index == JOY_BUTTON_BACK:
			_host._reset_training()
		elif pad.button_index == _host.PAD_ATTACK:
			_host._hero.attack_input()
		elif pad.button_index == _host.PAD_THROW:
			_host.throw_skill()
		elif pad.button_index == _host.PAD_HEAVY:
			_host._hero.heavy_input()
		elif pad.button_index == _host.PAD_JUMP:
			if _host._hero.jump():
				_host._sfx("jump")
		elif pad.button_index == _host.PAD_DASH:
			_host._hero.dash(_host._dash_direction())
		elif pad.button_index == _host.PAD_FOLLOW:
			_host._hero.follow_input()
		else:
			return
		_host.get_viewport().set_input_as_handled()
