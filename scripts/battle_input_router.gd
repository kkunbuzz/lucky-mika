class_name BattleInputRouter
extends RefCounted
## 战斗输入路由：手柄按键、鼠标左右键与键盘事件 → 米卡动作 / 投掷 / 蓄力 / 重击。
#
# 无状态，每次调用把战斗控制器 host 传进来；host 不做强类型，避免类引用环。
# 换带状态机在 BattleInputReader，本类只管“按下哪个键做哪个动作”的事件分发。

const SettingsType = preload("res://scripts/ui/game_settings.gd")

var _lt_pressed := false
var _rt_pressed := false


func handle_event(event: InputEvent, host) -> void:
	# 蓄力松手即使在对话/非运行期间也要清空按住状态，防止恢复战斗后自动起蓄。
	if event is InputEventKey:
		var release_key := event as InputEventKey
		if release_key.keycode == SettingsType.key_code("charge") and not release_key.pressed:
			host.end_charge_shot()
	elif event is InputEventJoypadButton:
		var release_pad := event as InputEventJoypadButton
		if release_pad.button_index == BattleConfig.PAD_CHARGE and not release_pad.pressed:
			host.end_charge_shot()
	if host.state != "running" or not host.is_visible_in_tree():
		return
	if host._final_encounter != null and bool(host._final_encounter.handle_input(event)):
		return
	if host._banter != null and bool(host._banter.handle_input(event)):
		return
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if motion.axis == JOY_AXIS_TRIGGER_LEFT:
			var pressed_now := motion.axis_value >= 0.55
			if pressed_now and not _lt_pressed:
				var lt_hero = host.main_hero()
				if lt_hero != null and lt_hero.stance_switch_input():
					host.get_viewport().set_input_as_handled()
			_lt_pressed = pressed_now
		elif motion.axis == JOY_AXIS_TRIGGER_RIGHT:
			if motion.axis_value >= 0.55 and not _rt_pressed:
				_rt_pressed = true
				var rt_hero = host.main_hero()
				if rt_hero != null:
					if not host.heavy_attack():
						rt_hero.buffer_action("heavy")
					host.get_viewport().set_input_as_handled()
			elif motion.axis_value < 0.35:
				_rt_pressed = false
		return
	if event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if pad.button_index == BattleConfig.PAD_CHARGE:
			if pad.pressed:
				host.begin_charge_shot()
			else:
				host.end_charge_shot()
			host.get_viewport().set_input_as_handled()
			return
		if not pad.pressed:
			return
		var pad_hero = host.main_hero()
		if pad_hero == null:
			return
		match pad.button_index:
			BattleConfig.PAD_ATTACK:
				pad_hero.attack_input()
			BattleConfig.PAD_JUMP:
				if pad_hero.jump():
					host._sfx("jump")
				else:
					pad_hero.buffer_action("jump")
			BattleConfig.PAD_DASH:
				var pad_dir: Vector2 = host._input.read_move_input()
				if not pad_hero.dash(pad_dir):
					pad_hero.buffer_action("dash", {"direction": pad_dir})
			BattleConfig.PAD_THROW:
				if not host.throw_skill():
					pad_hero.buffer_action("throw")
			BattleConfig.PAD_HEAVY:
				if not host.heavy_attack():
					pad_hero.buffer_action("heavy")
			BattleConfig.PAD_FOLLOW:
				pad_hero.follow_input()
			_:
				return
		host.get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		# 忽略触屏合成的模拟鼠标事件，防止移动端触摸误触发桌面鼠标攻击。
		if mouse.device == InputEvent.DEVICE_ID_EMULATION or not mouse.pressed:
			return
		var mouse_hero = host.main_hero()
		if mouse_hero == null:
			return
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			mouse_hero.attack_input()
			host.get_viewport().set_input_as_handled()
		elif mouse.button_index == MOUSE_BUTTON_RIGHT:
			if not host.heavy_attack():
				mouse_hero.buffer_action("heavy")
			host.get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.keycode == SettingsType.key_code("charge"):
		if key.echo:
			return
		if key.pressed:
			host.begin_charge_shot()
		else:
			host.end_charge_shot()
		host.get_viewport().set_input_as_handled()
		return
	if not key.pressed or key.echo:
		return
	var hero = host.main_hero()
	if hero == null:
		return
	if key.keycode == SettingsType.key_code("attack"):
		# T1：手动打人。连招节奏、判定和帧数据都在 battle_ally 里。
		hero.attack_input()
		host.get_viewport().set_input_as_handled()
	elif key.keycode == SettingsType.key_code("jump"):
		if hero.jump():
			host._sfx("jump")
		else:
			hero.buffer_action("jump")
		host.get_viewport().set_input_as_handled()
	elif key.keycode == SettingsType.key_code("dash") or key.keycode == KEY_CTRL:
		var move_dir: Vector2 = host._input.read_move_input()
		if not hero.dash(move_dir):
			hero.buffer_action("dash", {"direction": move_dir})
		host.get_viewport().set_input_as_handled()
	elif key.keycode == SettingsType.key_code("throw"):
		if not host.throw_skill():
			hero.buffer_action("throw")
		host.get_viewport().set_input_as_handled()
	elif key.keycode == SettingsType.key_code("heavy"):
		if not host.heavy_attack():
			hero.buffer_action("heavy")
		host.get_viewport().set_input_as_handled()
	elif key.keycode == SettingsType.key_code("follow"):
		hero.follow_input()
		host.get_viewport().set_input_as_handled()
	elif key.keycode == SettingsType.key_code("stance"):
		if hero.stance_switch_input():
			host.get_viewport().set_input_as_handled()
