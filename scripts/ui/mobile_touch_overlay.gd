class_name LuckyMobileTouchOverlay
extends CanvasLayer
## 移动端触屏操控层（C4 冒险手帐粉彩风）：多指触控虚拟摇杆 + 场景自适应拇指弧形按键。
#
# 设计原则：
#   - 独立 CanvasLayer（layer=2），不受内容层 UI 缩放影响，始终贴合安全区边角；
#   - 只消费真正命中左摇杆区或按钮的触摸事件，其余区域完全透传（不遮挡家中顶部按钮、难度条等）；
#   - 任何浮层/暂停/商店/对话/过场打开时自动切到 hidden，并强制归零摇杆与松开蓄力，防止卡键；
#   - 完整支持多指并发（InputEventScreenTouch / Drag 按 finger index 隔离），并在桌面开启触屏模式
#     或 ?touch=1 时提供鼠标兜底测试，同时过滤引擎触屏模拟鼠标事件避免双击重发。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const TouchInputType = preload("res://scripts/ui/touch_input_state.gd")

const MODE_HIDDEN := "hidden"
const MODE_BATTLE := "battle"
const MODE_TRAINING := "training"
const MODE_HOME := "home"

const VALID_MODES := [MODE_HIDDEN, MODE_BATTLE, MODE_TRAINING, MODE_HOME]

## 柔和粉彩色板（对齐 palette.soft.lock.json 与 C4 手帐主题，禁用纯黑 #000000）。
const COLOR_CREAM := Color("#FCEAE1")
const COLOR_CREAM_BRIGHT := Color("#FFF9EA")
const COLOR_INK := Color("#183B4A")
const COLOR_INK_DARK := Color("#2E2C32")
const COLOR_INK_OUTLINE := Color("#0D0C0E")
const COLOR_THREAD := Color("#B78D5F")
const COLOR_MINT := Color("#6AE1CC")
const COLOR_TEAL := Color("#50C4B0")
const COLOR_CORAL := Color("#E87A90")
const COLOR_CORAL_HOT := Color("#FB4F83")
const COLOR_GOLD := Color("#F2C96B")
const COLOR_PINK := Color("#F691AE")
const COLOR_LOCKED := Color("#8B9598")

const MOUSE_POINTER_ID := -99
const SCREEN_TOUCH_MOUSE_COOLDOWN_MS := 350

var _pad_view: _TouchPadCanvas = null
var _font: Font = null
var _pill_style: StyleBoxFlat = null

var _host = null
var _battle_override = null
var _home_override = null
var _training_override = null
var _on_pause: Callable = Callable()
var _on_build_overview: Callable = Callable()

var _requested_mode := MODE_HIDDEN
var _active_mode := MODE_HIDDEN
## -1 = 跟随设置/平台自动检测；0 = 强制关闭；1 = 强制开启（测试与桌面预览用）。
var _force_enabled_override := -1
var _last_viewport_size := Vector2.ZERO

## 左摇杆状态（浮动锚定：按下落在左下区域即居中贴合拇指，抬指回原位）。
var _stick_zone := Rect2()
var _stick_home := Vector2.ZERO
var _stick_origin := Vector2.ZERO
var _stick_radius := 108.0
var _stick_knob_radius := 46.0
var _stick_knob_offset := Vector2.ZERO
var _stick_finger := -1

## 右侧按钮表与多指绑定状态（finger_id -> action_id）。
var _buttons: Array[Dictionary] = []
var _button_fingers: Dictionary = {}
var _pressed_actions: Dictionary = {}
var _button_press_anim: Dictionary = {}

## 真实触屏与鼠标模拟防重发标记。
var _last_screen_touch_msec := -10000
var _web_touch_query_checked := false
var _web_touch_query_value := false
var _ui_scale := 1.0
var _dirty_draw := true


func _init() -> void:
	name = "MobileTouchOverlay"
	# 挂在主界面 CanvasLayer(1) 之上，确保战斗/家/练习可见；所有模态弹层出现时会立即切 hidden。
	layer = 2
	visible = false


func _ready() -> void:
	_font = ThemeType.build_theme().default_font
	_pad_view = _TouchPadCanvas.new()
	_pad_view.name = "TouchPadCanvas"
	_pad_view.owner_overlay = self
	_pad_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pad_view)
	_rebuild_layout(true)
	_apply_effective_mode()


func _exit_tree() -> void:
	release_all()
	_host = null
	_battle_override = null
	_home_override = null
	_training_override = null
	_on_pause = Callable()
	_on_build_overview = Callable()
	_pill_style = null
	_font = null
	if _pad_view != null and is_instance_valid(_pad_view):
		_pad_view.owner_overlay = null


## 绑定主外壳（main_v2），自动跟随状态与模态浮层显隐同步模式。
func bind_host(host) -> void:
	_host = host
	sync_from_host()


## 独立测试/调试用：直接绑定单个战斗场景。
func bind_battle(battle) -> void:
	_battle_override = battle


## 独立测试/调试用：直接绑定米卡的家场景。
func bind_home(home) -> void:
	_home_override = home


## 独立测试/调试用：直接绑定木桩练习场景。
func bind_training(training) -> void:
	_training_override = training


## 注入顶部快捷胶囊（暂停 / 构筑）回调。
func bind_callbacks(pause_cb: Callable, build_cb: Callable) -> void:
	_on_pause = pause_cb
	_on_build_overview = build_cb


## 外部请求切换上下文模式（hidden / battle / training / home）。
func set_mode(mode: String) -> void:
	var normalized := mode if mode in VALID_MODES else MODE_HIDDEN
	if normalized == _requested_mode and _active_mode == _compute_effective_mode(normalized):
		return
	_requested_mode = normalized
	_apply_effective_mode()


## 返回当前实际生效的模式（未开启触屏操控时始终返回 hidden）。
func get_active_mode() -> String:
	return _active_mode


func get_requested_mode() -> String:
	return _requested_mode


## 强制开启/关闭触屏操控（用于自动化测试或桌面预览，不修改磁盘设置）。
func set_force_enabled(enabled: bool) -> void:
	_force_enabled_override = 1 if enabled else 0
	_apply_effective_mode()


## 恢复跟随 GameSettings / 平台触屏自动检测。
func clear_force_enabled() -> void:
	_force_enabled_override = -1
	_apply_effective_mode()


func is_touch_enabled() -> bool:
	return _is_touch_enabled()


func is_overlay_visible() -> bool:
	return visible and _active_mode != MODE_HIDDEN


## 根据绑定的 main_v2 当前状态与所有模态浮层可见性，立即推导并同步模式。
func sync_from_host() -> void:
	if _host == null or not is_instance_valid(_host):
		return
	var desired := _resolve_host_mode()
	set_mode(desired)


## 释放所有按住的摇杆与按键（切 hidden、暂停、窗口失焦、退出时调用）。
func release_all() -> void:
	var had_charge := _pressed_actions.has("charge")
	_stick_finger = -1
	_stick_origin = _stick_home
	_stick_knob_offset = Vector2.ZERO
	_button_fingers.clear()
	_pressed_actions.clear()
	TouchInputType.reset()
	if had_charge:
		_release_charge_action()
	_dirty_draw = true
	if _pad_view != null and is_instance_valid(_pad_view):
		_pad_view.queue_redraw()


## 测试辅助：模拟虚拟摇杆推到指定方向（自动写入 TouchInputState）。
func simulate_stick(direction: Vector2) -> void:
	if _active_mode == MODE_HIDDEN:
		TouchInputType.reset()
		_stick_knob_offset = Vector2.ZERO
		return
	var clamped := direction.limit_length(1.0)
	if clamped.length_squared() <= 0.0001:
		_stick_knob_offset = Vector2.ZERO
		TouchInputType.reset()
	else:
		_stick_knob_offset = clamped * _stick_radius
		TouchInputType.set_move(clamped)
	_dirty_draw = true
	if _pad_view != null and is_instance_valid(_pad_view):
		_pad_view.queue_redraw()


## 测试辅助：模拟按下某个按钮（返回是否命中当前模式下的有效按钮）。
func trigger_action_press(action_id: String) -> bool:
	if _active_mode == MODE_HIDDEN or not _has_button(action_id):
		return false
	_pressed_actions[action_id] = true
	_button_press_anim[action_id] = 1.0
	_dispatch_action(action_id, true)
	_dirty_draw = true
	if _pad_view != null and is_instance_valid(_pad_view):
		_pad_view.queue_redraw()
	return true


## 测试辅助：模拟松开某个按钮（蓄力按钮会在此触发释放）。
func trigger_action_release(action_id: String) -> bool:
	if not _pressed_actions.has(action_id):
		if action_id == "charge" and _active_mode != MODE_HIDDEN and _has_button(action_id):
			_dispatch_action(action_id, false)
			return true
		return false
	_pressed_actions.erase(action_id)
	_dispatch_action(action_id, false)
	_dirty_draw = true
	if _pad_view != null and is_instance_valid(_pad_view):
		_pad_view.queue_redraw()
	return true


func get_button_ids() -> Array[String]:
	var ids: Array[String] = []
	for spec in _buttons:
		ids.append(String(spec.get("id", "")))
	return ids


func get_button_rect(action_id: String) -> Rect2:
	for spec in _buttons:
		if String(spec.get("id", "")) == action_id:
			if String(spec.get("shape", "circle")) == "pill":
				return spec.get("rect", Rect2())
			var center: Vector2 = spec.get("center", Vector2.ZERO)
			var r: float = float(spec.get("radius", 0.0))
			return Rect2(center - Vector2(r, r), Vector2(r * 2.0, r * 2.0))
	return Rect2()


func get_button_label(action_id: String) -> String:
	for spec in _buttons:
		if String(spec.get("id", "")) == action_id:
			return String(spec.get("label", ""))
	return ""


func get_joystick_zone() -> Rect2:
	return _stick_zone


func _process(delta: float) -> void:
	if _host != null and is_instance_valid(_host):
		sync_from_host()
	else:
		# 无主宿主时也检查设置热切换（如单测或独立挂载场景）。
		var expected := _compute_effective_mode(_requested_mode)
		if expected != _active_mode:
			_apply_effective_mode()
	if _active_mode == MODE_HIDDEN:
		return
	_rebuild_layout(false)
	var changed := _refresh_dynamic_visuals()
	var animating := _tick_press_anims(delta)
	if changed or animating or _dirty_draw:
		_dirty_draw = false
		if _pad_view != null and is_instance_valid(_pad_view):
			_pad_view.queue_redraw()


func _input(event: InputEvent) -> void:
	if _active_mode == MODE_HIDDEN or not visible:
		return
	if event is InputEventScreenTouch:
		_last_screen_touch_msec = Time.get_ticks_msec()
		var touch := event as InputEventScreenTouch
		var pos := _to_pad_pos(touch.position)
		if touch.pressed:
			if _handle_pointer_down(touch.index, pos):
				_consume_input()
		else:
			if _handle_pointer_up(touch.index):
				_consume_input()
		return
	if event is InputEventScreenDrag:
		_last_screen_touch_msec = Time.get_ticks_msec()
		var drag := event as InputEventScreenDrag
		var pos := _to_pad_pos(drag.position)
		if _handle_pointer_drag(drag.index, pos):
			_consume_input()
		return
	if not _allow_mouse_fallback():
		return
	# 严格忽略由真实触摸模拟出来的鼠标事件，防止手机端按钮一次点按触发两次。
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == -1 or _is_within_screen_touch_cooldown():
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var pos := _to_pad_pos(mb.position)
		if mb.pressed:
			if _handle_pointer_down(MOUSE_POINTER_ID, pos):
				_consume_input()
		else:
			if _handle_pointer_up(MOUSE_POINTER_ID):
				_consume_input()
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == -1 or _is_within_screen_touch_cooldown():
			return
		if _stick_finger == MOUSE_POINTER_ID or _button_fingers.has(MOUSE_POINTER_ID):
			var pos := _to_pad_pos(mm.position)
			if _handle_pointer_drag(MOUSE_POINTER_ID, pos):
				_consume_input()


func _consume_input() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _is_within_screen_touch_cooldown() -> bool:
	return Time.get_ticks_msec() - _last_screen_touch_msec < SCREEN_TOUCH_MOUSE_COOLDOWN_MS


func _to_pad_pos(event_pos: Vector2) -> Vector2:
	if _pad_view == null or not is_instance_valid(_pad_view):
		return event_pos
	return _pad_view.get_global_transform_with_canvas().affine_inverse() * event_pos


func _handle_pointer_down(pointer_id: int, pos: Vector2) -> bool:
	var hit_id := _hit_test_button(pos)
	if hit_id != "":
		_button_fingers[pointer_id] = hit_id
		_pressed_actions[hit_id] = true
		_button_press_anim[hit_id] = 1.0
		_dispatch_action(hit_id, true)
		_dirty_draw = true
		return true
	if _stick_finger == -1 and _stick_zone.has_point(pos):
		_stick_finger = pointer_id
		# 浮动摇杆：把基座贴到落指处（夹紧在安全区内），避免大拇指够不到固定圆心。
		var pad_margin := _stick_radius * 0.92
		var min_x := _stick_zone.position.x + pad_margin
		var max_x := maxf(min_x, _stick_zone.end.x - pad_margin * 0.65)
		var min_y := _stick_zone.position.y + pad_margin
		var max_y := maxf(min_y, _stick_zone.end.y - pad_margin * 0.85)
		_stick_origin = Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_y, max_y))
		_update_stick_from_pos(pos)
		_dirty_draw = true
		return true
	return false


func _handle_pointer_drag(pointer_id: int, pos: Vector2) -> bool:
	if pointer_id == _stick_finger:
		_update_stick_from_pos(pos)
		_dirty_draw = true
		return true
	if _button_fingers.has(pointer_id):
		# 按住蓄力或其他动作键时轻微抖指不提前松开，保证手感稳定。
		return true
	return false


func _handle_pointer_up(pointer_id: int) -> bool:
	if pointer_id == _stick_finger:
		_stick_finger = -1
		_stick_origin = _stick_home
		_stick_knob_offset = Vector2.ZERO
		TouchInputType.reset()
		_dirty_draw = true
		return true
	if _button_fingers.has(pointer_id):
		var action_id := String(_button_fingers[pointer_id])
		_button_fingers.erase(pointer_id)
		var still_held := false
		for other_action in _button_fingers.values():
			if String(other_action) == action_id:
				still_held = true
				break
		if not still_held:
			_pressed_actions.erase(action_id)
			_dispatch_action(action_id, false)
		_dirty_draw = true
		return true
	return false


func _update_stick_from_pos(pos: Vector2) -> void:
	var delta := pos - _stick_origin
	var radius := maxf(_stick_radius, 1.0)
	if delta.length() > radius:
		delta = delta.normalized() * radius
	_stick_knob_offset = delta
	var normalized := delta / radius
	if normalized.length_squared() <= 0.0001:
		TouchInputType.reset()
	else:
		TouchInputType.set_move(normalized)


func _hit_test_button(pos: Vector2) -> String:
	for index in range(_buttons.size() - 1, -1, -1):
		var spec: Dictionary = _buttons[index]
		var shape := String(spec.get("shape", "circle"))
		if shape == "pill":
			var rect: Rect2 = spec.get("rect", Rect2())
			if rect.grow(6.0).has_point(pos):
				return String(spec.get("id", ""))
		else:
			var center: Vector2 = spec.get("center", Vector2.ZERO)
			# 略放宽 8px 触摸热区（Fitts 定律），同时避免相邻键重叠区抢键。
			var radius := float(spec.get("radius", 0.0)) + 8.0 * _ui_scale
			if pos.distance_squared_to(center) <= radius * radius:
				return String(spec.get("id", ""))
	return ""


func _has_button(action_id: String) -> bool:
	for spec in _buttons:
		if String(spec.get("id", "")) == action_id:
			return true
	return false


func _compute_effective_mode(requested: String) -> String:
	if requested == MODE_HIDDEN:
		return MODE_HIDDEN
	if not _is_touch_enabled():
		return MODE_HIDDEN
	return requested


func _apply_effective_mode() -> void:
	var next_mode := _compute_effective_mode(_requested_mode)
	if next_mode == _active_mode:
		visible = (_active_mode != MODE_HIDDEN)
		return
	var prev_mode := _active_mode
	# 任何模式切换或隐藏都先清摇杆并松开蓄力，杜绝跨界面残留输入。
	if prev_mode != MODE_HIDDEN:
		release_all()
	_active_mode = next_mode
	visible = (_active_mode != MODE_HIDDEN)
	_rebuild_layout(true)
	if visible:
		_refresh_dynamic_visuals()
	_dirty_draw = true
	if _pad_view != null and is_instance_valid(_pad_view):
		_pad_view.queue_redraw()


## 读取共享设置契约（GameSettings 已集成，直接强类型调用）。
func _is_touch_enabled() -> bool:
	if _force_enabled_override >= 0:
		return _force_enabled_override == 1
	return SettingsType.should_show_touch_controls()


func _allow_mouse_fallback() -> bool:
	if _force_enabled_override == 1:
		return true
	if SettingsType.get_touch_controls_mode() == "on":
		return true
	if _is_web_touch_query_enabled():
		return true
	# 桌面浏览器若以其他方式开启触屏（无真实触摸屏），也允许鼠标调试。
	return _is_touch_enabled() and not DisplayServer.is_touchscreen_available()


func _is_web_touch_query_enabled() -> bool:
	if not OS.has_feature("web"):
		return false
	if _web_touch_query_checked:
		return _web_touch_query_value
	_web_touch_query_checked = true
	var result: Variant = JavaScriptBridge.eval(
		"typeof window !== 'undefined' && new URLSearchParams(window.location.search).get('touch') === '1'")
	_web_touch_query_value = bool(result)
	return _web_touch_query_value


## 解析主外壳状态：只要有任何弹窗、商店、暂停、剧情、过场或局内对话显示，立刻隐藏触控层。
func _resolve_host_mode() -> String:
	if _host == null or not is_instance_valid(_host):
		return MODE_HIDDEN
	if _is_node_visible(_host.confirm_dialog) \
			or _is_node_visible(_host.settings_panel) \
			or _is_node_visible(_host.pause_menu) \
			or _is_node_visible(_host.build_overview) \
			or _is_node_visible(_host.achievements_panel) \
			or _is_node_visible(_host.story_collection) \
			or _is_node_visible(_host.story_panel) \
			or _is_node_visible(_host.results_panel) \
			or _is_node_visible(_host.ending_panel) \
			or _is_node_visible(_host.ending_finale_panel) \
			or _is_node_visible(_host.level1_outro_panel) \
			or _is_node_visible(_host.boss99_memory_panel) \
			or _is_node_visible(_host.battle_shop) \
			or _is_node_visible(_host.lucky_stamp_panel):
		return MODE_HIDDEN
	var host_state: String = String(_host.state)
	if host_state == String(_host.STATE_BATTLE):
		var battle = _host.realtime_battle
		if battle == null or not is_instance_valid(battle):
			return MODE_HIDDEN
		if not bool(battle.visible) or battle.process_mode == Node.PROCESS_MODE_DISABLED:
			return MODE_HIDDEN
		if String(battle.state) != "running":
			return MODE_HIDDEN
		if _is_battle_dialogue_active(battle):
			return MODE_HIDDEN
		return MODE_BATTLE
	if host_state == String(_host.STATE_HOME):
		var home = _host.home
		if home == null or not is_instance_valid(home) or not bool(home.visible):
			return MODE_HIDDEN
		# 木桩练习激活时 home._modal_open 也为 true，必须优先判训练模式。
		if home.has_method("is_training_active") and bool(home.is_training_active()):
			return MODE_TRAINING
		if bool(home._ui_frozen) or bool(home._modal_open):
			return MODE_HIDDEN
		return MODE_HOME
	return MODE_HIDDEN


func _is_node_visible(node) -> bool:
	return node != null and is_instance_valid(node) and bool(node.visible)


func _is_battle_dialogue_active(battle) -> bool:
	if battle == null or not is_instance_valid(battle):
		return false
	if battle._final_encounter != null and bool(battle._final_encounter.is_blocking_combat()):
		return true
	if battle._banter != null and bool(battle._banter.is_blocking_combat()):
		return true
	return false


func _active_battle():
	if _battle_override != null and is_instance_valid(_battle_override):
		return _battle_override
	if _host != null and is_instance_valid(_host):
		return _host.realtime_battle
	return null


func _active_home():
	if _home_override != null and is_instance_valid(_home_override):
		return _home_override
	if _host != null and is_instance_valid(_host):
		return _host.home
	return null


func _active_training():
	if _training_override != null and is_instance_valid(_training_override):
		return _training_override
	var home = _active_home()
	if home != null and is_instance_valid(home):
		return home._training
	return null


func _dispatch_action(action_id: String, pressed: bool) -> void:
	match _active_mode:
		MODE_BATTLE:
			_dispatch_battle_action(action_id, pressed)
		MODE_TRAINING:
			_dispatch_training_action(action_id, pressed)
		MODE_HOME:
			if pressed and action_id == "interact":
				_dispatch_home_interact()


func _dispatch_battle_action(action_id: String, pressed: bool) -> void:
	if action_id == "pause":
		if pressed:
			if _on_pause.is_valid():
				_on_pause.call()
			elif _host != null and is_instance_valid(_host) and _host.has_method("_open_pause"):
				_host._open_pause()
		return
	if action_id == "build_overview":
		if pressed:
			if _on_build_overview.is_valid():
				_on_build_overview.call()
			elif _host != null and is_instance_valid(_host) and _host.has_method("_open_build_overview"):
				if _is_node_visible(_host.build_overview):
					_host._close_build_overview()
				else:
					_host._open_build_overview()
		return
	var battle = _active_battle()
	if battle == null or not is_instance_valid(battle):
		return
	if action_id == "charge":
		if pressed:
			if String(battle.state) == "running" and not _is_battle_dialogue_active(battle):
				battle.begin_charge_shot()
		else:
			battle.end_charge_shot()
		return
	if not pressed:
		return
	if String(battle.state) != "running" or _is_battle_dialogue_active(battle):
		return
	var hero = battle.main_hero()
	if hero == null or not is_instance_valid(hero):
		return
	match action_id:
		"attack":
			hero.attack_input()
		"jump":
			if hero.jump():
				battle._sfx("jump")
			else:
				hero.buffer_action("jump")
		"dash":
			var move_dir: Vector2 = battle._input.read_move_input()
			if not hero.dash(move_dir):
				hero.buffer_action("dash", {"direction": move_dir})
		"heavy":
			if not battle.heavy_attack():
				hero.buffer_action("heavy")
		"throw":
			if not battle.throw_skill():
				hero.buffer_action("throw")
		"follow":
			hero.follow_input()
		"stance":
			hero.stance_switch_input()


func _dispatch_training_action(action_id: String, pressed: bool) -> void:
	var training = _active_training()
	if training == null or not is_instance_valid(training):
		return
	if action_id == "charge":
		if pressed:
			if bool(training._active):
				training.begin_charge_shot()
		else:
			training.end_charge_shot()
		return
	if not pressed or not bool(training._active):
		return
	if action_id == "reset":
		training._reset_training()
		return
	var hero = training._hero
	if hero == null or not is_instance_valid(hero):
		return
	match action_id:
		"attack":
			hero.attack_input()
		"jump":
			if hero.jump():
				training._sfx("jump")
		"dash":
			hero.dash(training._dash_direction())
		"heavy":
			hero.heavy_input()
		"throw":
			training.throw_skill()
		"follow":
			hero.follow_input()
		"stance":
			hero.stance_switch_input()


func _dispatch_home_interact() -> void:
	var home = _active_home()
	if home == null or not is_instance_valid(home):
		return
	if bool(home._ui_frozen) or bool(home._modal_open):
		return
	home._interact()


## 隐藏或失焦时强制释放蓄力，防止松手事件被吞后卡在蓄力动作里。
func _release_charge_action() -> void:
	var battle = _active_battle()
	if battle != null and is_instance_valid(battle) and battle.has_method("end_charge_shot"):
		battle.end_charge_shot()
	var training = _active_training()
	if training != null and is_instance_valid(training) and training.has_method("end_charge_shot"):
		training.end_charge_shot()


func _viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var rect := vp.get_visible_rect()
		if rect.size.x > 1.0 and rect.size.y > 1.0:
			return rect.size
	return Vector2(1920.0, 1080.0)


func _compute_safe_insets(vp_size: Vector2, scale_factor: float) -> Dictionary:
	var left := 44.0 * scale_factor
	var right := 44.0 * scale_factor
	var top := 24.0 * scale_factor
	var bottom := 34.0 * scale_factor
	# 全面屏横屏手机（如 iPhone 14/15/16 刘海/灵动岛 + 底部手势条）额外留出侧边安全距。
	if vp_size.y > 1.0 and (vp_size.x / vp_size.y) >= 1.95:
		left = maxf(left, 78.0 * scale_factor)
		right = maxf(right, 78.0 * scale_factor)
		bottom = maxf(bottom, 42.0 * scale_factor)
	if DisplayServer.has_method("get_display_safe_area"):
		var win_size := Vector2(DisplayServer.window_get_size())
		var safe_rect := DisplayServer.get_display_safe_area()
		if win_size.x > 1.0 and win_size.y > 1.0 and safe_rect.size.x > 0 and safe_rect.size.y > 0 \
				and float(safe_rect.end.x) <= win_size.x + 2.0 and float(safe_rect.end.y) <= win_size.y + 2.0:
			var sx := vp_size.x / win_size.x
			var sy := vp_size.y / win_size.y
			left = maxf(left, float(safe_rect.position.x) * sx)
			top = maxf(top, float(safe_rect.position.y) * sy)
			right = maxf(right, maxf(0.0, win_size.x - float(safe_rect.end.x)) * sx)
			bottom = maxf(bottom, maxf(0.0, win_size.y - float(safe_rect.end.y)) * sy)
	if OS.has_feature("web"):
		# Web 安全区返回 CSS 像素，需按 Godot 逻辑视口 / CSS 视口比例换算（不受 DPR=2/3 影响）。
		var js_insets: Variant = JavaScriptBridge.eval(
			"(typeof window !== 'undefined' && window.luckyMikaWeb && typeof window.luckyMikaWeb.getSafeAreaInsets === 'function') ? (function(){var i=window.luckyMikaWeb.getSafeAreaInsets()||{};var c=document.getElementById('canvas');return JSON.stringify({left:i.left||0,right:i.right||0,top:i.top||0,bottom:i.bottom||0,vw:(c&&c.clientWidth)||window.innerWidth||0,vh:(c&&c.clientHeight)||window.innerHeight||0});})() : ''")
		if typeof(js_insets) == TYPE_STRING and String(js_insets) != "":
			var parsed: Variant = JSON.parse_string(String(js_insets))
			if typeof(parsed) == TYPE_DICTIONARY:
				var d := parsed as Dictionary
				var css_w := float(d.get("vw", 0.0))
				var css_h := float(d.get("vh", 0.0))
				var web_sx := (vp_size.x / css_w) if css_w > 1.0 else scale_factor
				var web_sy := (vp_size.y / css_h) if css_h > 1.0 else scale_factor
				left = maxf(left, float(d.get("left", 0.0)) * web_sx)
				right = maxf(right, float(d.get("right", 0.0)) * web_sx)
				top = maxf(top, float(d.get("top", 0.0)) * web_sy)
				bottom = maxf(bottom, float(d.get("bottom", 0.0)) * web_sy)
	var max_x := vp_size.x * 0.14
	var max_y := vp_size.y * 0.14
	return {
		"left": minf(left, max_x),
		"right": minf(right, max_x),
		"top": minf(top, max_y),
		"bottom": minf(bottom, max_y),
	}


func _rebuild_layout(force: bool) -> void:
	var vp_size := _viewport_size()
	if not force and vp_size.is_equal_approx(_last_viewport_size):
		return
	_last_viewport_size = vp_size
	var s := clampf(vp_size.y / 1080.0, 0.65, 1.35)
	_ui_scale = s
	var insets := _compute_safe_insets(vp_size, s)
	var safe_left: float = float(insets["left"])
	var safe_right: float = float(insets["right"])
	var safe_top: float = float(insets["top"])
	var safe_bottom: float = float(insets["bottom"])

	# 左下摇杆区：仅占左下象限，完全避开左上信息卡与家中右侧按钮。
	_stick_radius = 108.0 * s
	_stick_knob_radius = 45.0 * s
	_stick_zone = Rect2(
		0.0,
		vp_size.y * 0.42,
		vp_size.x * 0.40,
		vp_size.y * 0.58
	)
	_stick_home = Vector2(
		safe_left + 158.0 * s,
		vp_size.y - safe_bottom - 154.0 * s
	)
	if _stick_finger == -1:
		_stick_origin = _stick_home

	_buttons.clear()
	if _active_mode == MODE_BATTLE or _active_mode == MODE_TRAINING:
		# 右下拇指弧形排布：主攻位居大拇指自然落点，内弧跳/滚/重击，外弧火球/蓄力/追猎/切姿。
		# 最顶端的切姿键在 1080p 下 y≈582，完整让出右侧连击条（y<=516）和练习签注卡（y<=394）。
		var origin := Vector2(
			vp_size.x - safe_right - 138.0 * s,
			vp_size.y - safe_bottom - 140.0 * s
		)
		_buttons.append(_make_circle_btn("attack", "普攻", "", origin, 74.0 * s, COLOR_CORAL, false))
		_buttons.append(_make_circle_btn("jump", "跳跃", "", origin + Vector2(-156.0 * s, 20.0 * s), 54.0 * s, COLOR_MINT, false))
		_buttons.append(_make_circle_btn("dash", "翻滚", "", origin + Vector2(-132.0 * s, -108.0 * s), 54.0 * s, COLOR_TEAL, false))
		_buttons.append(_make_circle_btn("heavy", "重击", "", origin + Vector2(6.0 * s, -158.0 * s), 54.0 * s, COLOR_GOLD, false))
		_buttons.append(_make_circle_btn("throw", "火球", "", origin + Vector2(-282.0 * s, -34.0 * s), 46.0 * s, COLOR_CORAL, false))
		_buttons.append(_make_circle_btn("charge", "蓄力", "长按", origin + Vector2(-248.0 * s, -162.0 * s), 46.0 * s, COLOR_GOLD, true))
		_buttons.append(_make_circle_btn("follow", "追猎", "", origin + Vector2(-118.0 * s, -238.0 * s), 44.0 * s, COLOR_PINK, false))
		_buttons.append(_make_circle_btn("stance", "拳", "切姿", origin + Vector2(8.0 * s, -280.0 * s), 44.0 * s, COLOR_MINT, false))
		if _active_mode == MODE_BATTLE:
			# 右上安全区两枚紧凑胶囊键：Boss 条在 25%~75%，右侧完全留白且无原有按钮冲突。
			var pill_w := 104.0 * s
			var pill_h := 48.0 * s
			var pill_gap := 14.0 * s
			var top_y := safe_top + 4.0 * s
			var pause_x := vp_size.x - safe_right - pill_w
			var build_x := pause_x - pill_gap - pill_w
			_buttons.append(_make_pill_btn("build_overview", "构筑", Rect2(build_x, top_y, pill_w, pill_h), COLOR_MINT))
			_buttons.append(_make_pill_btn("pause", "暂停", Rect2(pause_x, top_y, pill_w, pill_h), COLOR_CREAM))
		else:
			# 练习模式顶部居中放重置胶囊，避开左上统计卡与右上原有操作卡。
			var reset_w := 116.0 * s
			var reset_h := 48.0 * s
			_buttons.append(_make_pill_btn(
				"reset",
				"重置",
				Rect2(vp_size.x * 0.5 - reset_w * 0.5, safe_top + 4.0 * s, reset_w, reset_h),
				COLOR_GOLD
			))
	elif _active_mode == MODE_HOME:
		# 家中互动键放在右下角「难度 / Boss Rush」按钮上方，完全不遮挡原有可点按钮。
		var interact_center := Vector2(
			vp_size.x - safe_right - 118.0 * s,
			vp_size.y - safe_bottom - 248.0 * s
		)
		_buttons.append(_make_circle_btn("interact", "互动", "E", interact_center, 66.0 * s, COLOR_MINT, false))
	_dirty_draw = true


func _make_circle_btn(id: String, label: String, sublabel: String, center: Vector2,
		radius: float, accent: Color, holdable: bool) -> Dictionary:
	return {
		"id": id,
		"label": label,
		"sublabel": sublabel,
		"shape": "circle",
		"center": center,
		"radius": radius,
		"accent": accent,
		"holdable": holdable,
		"cooldown_ratio": 0.0,
		"cooldown_text": "",
		"charge_ratio": 0.0,
		"locked": false,
		"highlighted": false,
	}


func _make_pill_btn(id: String, label: String, rect: Rect2, accent: Color) -> Dictionary:
	return {
		"id": id,
		"label": label,
		"sublabel": "",
		"shape": "pill",
		"rect": rect,
		"accent": accent,
		"holdable": false,
		"cooldown_ratio": 0.0,
		"cooldown_text": "",
		"charge_ratio": 0.0,
		"locked": false,
		"highlighted": false,
	}


func _refresh_dynamic_visuals() -> bool:
	var changed := false
	if _active_mode == MODE_BATTLE or _active_mode == MODE_TRAINING:
		var hero = null
		if _active_mode == MODE_BATTLE:
			var battle = _active_battle()
			if battle != null and is_instance_valid(battle):
				hero = battle.main_hero()
		else:
			var training = _active_training()
			if training != null and is_instance_valid(training):
				hero = training._hero
		if hero == null or not is_instance_valid(hero):
			return false
		for spec in _buttons:
			var bid := String(spec["id"])
			if bid == "stance":
				var is_kick := String(hero.combat_stance) == "B"
				var next_lbl := "脚" if is_kick else "拳"
				var next_acc := COLOR_GOLD if is_kick else COLOR_MINT
				if String(spec["label"]) != next_lbl or spec["accent"] != next_acc:
					spec["label"] = next_lbl
					spec["accent"] = next_acc
					changed = true
			elif bid == "dash":
				changed = _sync_cooldown(spec, float(hero.dash_cooldown_left()), float(hero.dash_cooldown_total())) or changed
			elif bid == "throw":
				changed = _sync_cooldown(spec, float(hero.throw_cooldown_left()), float(hero.throw_cooldown_total())) or changed
			elif bid == "heavy":
				changed = _sync_cooldown(spec, float(hero.heavy_cooldown_left()), float(hero.heavy_cooldown_total())) or changed
			elif bid == "charge":
				var unlocked := bool(hero.has_charge_shot)
				if bool(spec["locked"]) != (not unlocked):
					spec["locked"] = not unlocked
					changed = true
				var next_charge := float(hero.charge_progress()) if (unlocked and bool(hero.is_charging())) else 0.0
				if absf(float(spec["charge_ratio"]) - next_charge) > 0.01:
					spec["charge_ratio"] = next_charge
					changed = true
				var cd_left := float(hero.charge_cooldown_left()) if unlocked else 0.0
				var cd_total := float(hero.charge_cooldown_total()) if unlocked else 1.0
				changed = _sync_cooldown(spec, cd_left, cd_total) or changed
	elif _active_mode == MODE_HOME:
		var home = _active_home()
		if home == null or not is_instance_valid(home):
			return false
		var station: String = String(home._station_at_hero())
		var next_lbl := "互动"
		var next_sub := "E"
		var next_hi := station != ""
		if station == String(home.STATION_DESK):
			next_lbl = "手帐"
			next_sub = "出发"
		elif station == String(home.STATION_DUMMY):
			next_lbl = "木桩"
			next_sub = "练习"
		elif station == String(home.STATION_WINDOW):
			next_lbl = "窗边"
			next_sub = "看景"
		elif station == String(home.STATION_BOXES):
			next_lbl = "纸箱"
			next_sub = "查看"
		elif home.get("STATION_CAT") != null and station == String(home.STATION_CAT):
			next_lbl = "摸猫"
			next_sub = "互动"
		for spec in _buttons:
			if String(spec["id"]) == "interact":
				if String(spec["label"]) != next_lbl or String(spec["sublabel"]) != next_sub \
						or bool(spec["highlighted"]) != next_hi:
					spec["label"] = next_lbl
					spec["sublabel"] = next_sub
					spec["highlighted"] = next_hi
					changed = true
	return changed


func _sync_cooldown(spec: Dictionary, left: float, total: float) -> bool:
	var ratio := clampf(left / maxf(total, 0.001), 0.0, 1.0) if left > 0.02 else 0.0
	var text := "%.1f" % left if left >= 0.1 else ""
	if absf(float(spec["cooldown_ratio"]) - ratio) > 0.012 or String(spec["cooldown_text"]) != text:
		spec["cooldown_ratio"] = ratio
		spec["cooldown_text"] = text
		return true
	return false


func _tick_press_anims(delta: float) -> bool:
	var any_active := false
	for spec in _buttons:
		var bid := String(spec["id"])
		var target := 1.0 if _pressed_actions.has(bid) else 0.0
		var cur := float(_button_press_anim.get(bid, 0.0))
		if absf(cur - target) > 0.005:
			var next_val := move_toward(cur, target, delta * 9.5)
			_button_press_anim[bid] = next_val
			any_active = true
		elif cur != target:
			_button_press_anim[bid] = target
			any_active = true
	return any_active


func _draw_pad(canvas: Control) -> void:
	if _active_mode == MODE_HIDDEN:
		return
	_draw_joystick(canvas)
	for spec in _buttons:
		if String(spec.get("shape", "circle")) == "pill":
			_draw_pill_button(canvas, spec)
		else:
			_draw_circle_button(canvas, spec)


func _draw_joystick(canvas: Control) -> void:
	var center := _stick_origin
	var r := _stick_radius
	var knob_r := _stick_knob_radius
	var engaged := _stick_finger != -1 or _stick_knob_offset.length_squared() > 1.0
	var base_alpha := 0.44 if engaged else 0.28

	# 暖奶油半透底盘 + 柔和外投影
	canvas.draw_circle(center + Vector2(0.0, 4.0 * _ui_scale), r + 2.0 * _ui_scale,
		Color(COLOR_INK_DARK.r, COLOR_INK_DARK.g, COLOR_INK_DARK.b, 0.22))
	canvas.draw_circle(center, r, Color(COLOR_CREAM.r, COLOR_CREAM.g, COLOR_CREAM.b, base_alpha))
	# 手帐内圈缝线虚弧
	_draw_dashed_circle(canvas, center, r - 11.0 * _ui_scale,
		Color(COLOR_THREAD.r, COLOR_THREAD.g, COLOR_THREAD.b, 0.62 if engaged else 0.42),
		2.0 * _ui_scale, 20)
	# 深蓝灰墨线外环
	canvas.draw_arc(center, r, 0.0, TAU, 48,
		Color(COLOR_INK.r, COLOR_INK.g, COLOR_INK.b, 0.78 if engaged else 0.56),
		3.0 * _ui_scale, true)

	# 3 条纵深换带刻度（让玩家直觉感知上/中/下三带切换手感）
	var tick_color := Color(COLOR_INK.r, COLOR_INK.g, COLOR_INK.b, 0.55 if engaged else 0.36)
	var tick_half := 13.0 * _ui_scale
	for lane_offset in [-0.56, 0.0, 0.56]:
		var ty := center.y + r * float(lane_offset)
		var tw := tick_half if absf(float(lane_offset)) < 0.01 else tick_half * 0.75
		canvas.draw_line(Vector2(center.x - tw, ty), Vector2(center.x + tw, ty), tick_color, 2.2 * _ui_scale, true)
	# 上下换带小三角与左右走位提示箭头
	_draw_chevron(canvas, center + Vector2(0.0, -r * 0.78), Vector2.UP, 7.0 * _ui_scale, tick_color)
	_draw_chevron(canvas, center + Vector2(0.0, r * 0.78), Vector2.DOWN, 7.0 * _ui_scale, tick_color)
	_draw_chevron(canvas, center + Vector2(-r * 0.76, 0.0), Vector2.LEFT, 6.5 * _ui_scale, tick_color)
	_draw_chevron(canvas, center + Vector2(r * 0.76, 0.0), Vector2.RIGHT, 6.5 * _ui_scale, tick_color)

	# 推动方向薄荷高亮弧
	if _stick_knob_offset.length() > r * 0.18:
		var ang := _stick_knob_offset.angle()
		canvas.draw_arc(center, r - 3.0 * _ui_scale, ang - 0.48, ang + 0.48, 16,
			Color(COLOR_MINT.r, COLOR_MINT.g, COLOR_MINT.b, 0.90), 5.0 * _ui_scale, true)

	# 摇杆圆钮
	var knob_pos := center + _stick_knob_offset
	var knob_fill := COLOR_MINT if engaged else COLOR_CREAM_BRIGHT
	canvas.draw_circle(knob_pos + Vector2(0.0, 3.0 * _ui_scale), knob_r,
		Color(COLOR_INK_DARK.r, COLOR_INK_DARK.g, COLOR_INK_DARK.b, 0.28))
	canvas.draw_circle(knob_pos, knob_r,
		Color(knob_fill.r, knob_fill.g, knob_fill.b, 0.86 if engaged else 0.70))
	canvas.draw_circle(knob_pos, knob_r * 0.62,
		Color(COLOR_CREAM_BRIGHT.r, COLOR_CREAM_BRIGHT.g, COLOR_CREAM_BRIGHT.b, 0.55))
	canvas.draw_arc(knob_pos, knob_r, 0.0, TAU, 36,
		Color(COLOR_INK.r, COLOR_INK.g, COLOR_INK.b, 0.88), 3.0 * _ui_scale, true)


func _draw_circle_button(canvas: Control, spec: Dictionary) -> void:
	var bid := String(spec["id"])
	var center: Vector2 = spec["center"]
	var base_r := float(spec["radius"])
	var press_t := float(_button_press_anim.get(bid, 0.0))
	var r := base_r * lerpf(1.0, 0.90, press_t)
	var accent: Color = spec["accent"]
	var locked := bool(spec.get("locked", false))
	var cd_ratio := float(spec.get("cooldown_ratio", 0.0))
	var cd_text := String(spec.get("cooldown_text", ""))
	var charge_ratio := float(spec.get("charge_ratio", 0.0))
	var highlighted := bool(spec.get("highlighted", false))

	var rim_color := COLOR_LOCKED if locked else accent
	var fill_base := COLOR_CREAM_BRIGHT if (press_t > 0.2 or highlighted) else COLOR_CREAM
	var fill_alpha := 0.24 if locked else (0.76 if press_t > 0.2 else (0.58 if highlighted else 0.44))
	if bid == "attack":
		fill_base = COLOR_CORAL if press_t > 0.2 else COLOR_CREAM_BRIGHT
		fill_alpha = 0.84 if press_t > 0.2 else 0.56

	# 软投影 + 奶油底圆 + 色环强调
	canvas.draw_circle(center + Vector2(0.0, 3.5 * _ui_scale), r + 1.5 * _ui_scale,
		Color(COLOR_INK_DARK.r, COLOR_INK_DARK.g, COLOR_INK_DARK.b, 0.26))
	canvas.draw_circle(center, r, Color(fill_base.r, fill_base.g, fill_base.b, fill_alpha))
	# 柔和彩色内晕
	var tint_alpha := 0.14 if locked else (0.42 if press_t > 0.2 else (0.34 if highlighted else 0.24))
	canvas.draw_circle(center, r - 4.0 * _ui_scale,
		Color(rim_color.r, rim_color.g, rim_color.b, tint_alpha))
	# 手帐缝线内环
	_draw_dashed_circle(canvas, center, r - 9.0 * _ui_scale,
		Color(COLOR_THREAD.r, COLOR_THREAD.g, COLOR_THREAD.b, 0.45 if not locked else 0.22),
		1.8 * _ui_scale, 14)

	# 冷却遮罩扇区（顺时针扫过）
	if cd_ratio > 0.01 and not locked:
		_draw_cooldown_wedge(canvas, center, r - 2.0 * _ui_scale, cd_ratio,
			Color(COLOR_INK.r, COLOR_INK.g, COLOR_INK.b, 0.46))

	# 蓄力进度亮金环
	if charge_ratio > 0.01:
		var start_a := -PI * 0.5
		canvas.draw_arc(center, r + 4.0 * _ui_scale, start_a, start_a + TAU * clampf(charge_ratio, 0.0, 1.0),
			32, COLOR_GOLD, 5.5 * _ui_scale, true)

	# 外描边（彩环 + 墨线）
	canvas.draw_arc(center, r - 2.0 * _ui_scale, 0.0, TAU, 36,
		Color(rim_color.r, rim_color.g, rim_color.b, 0.88 if not locked else 0.45),
		3.6 * _ui_scale, true)
	canvas.draw_arc(center, r, 0.0, TAU, 36,
		Color(COLOR_INK.r, COLOR_INK.g, COLOR_INK.b, 0.85 if not locked else 0.48),
		2.4 * _ui_scale, true)

	# 主文字 + 副标/冷却秒数
	if _font == null:
		return
	var label := String(spec.get("label", ""))
	var sublabel := cd_text if cd_text != "" else ("未解" if locked else String(spec.get("sublabel", "")))
	var font_size := int(round((28.0 if bid == "attack" else (24.0 if base_r >= 52.0 * _ui_scale else 21.0)) * _ui_scale))
	var text_color := COLOR_CREAM_BRIGHT if (bid == "attack" and press_t > 0.2) else (COLOR_LOCKED if locked else COLOR_INK)
	var label_y := center.y - (5.0 * _ui_scale if sublabel != "" else 0.0)
	_draw_centered_text(canvas, label, Vector2(center.x, label_y), font_size, text_color)
	if sublabel != "":
		var sub_size := int(round(14.0 * _ui_scale))
		var sub_color := COLOR_CREAM_BRIGHT if cd_text != "" else Color(COLOR_INK.r, COLOR_INK.g, COLOR_INK.b, 0.78)
		_draw_centered_text(canvas, sublabel, Vector2(center.x, center.y + 18.0 * _ui_scale), sub_size, sub_color)


func _draw_pill_button(canvas: Control, spec: Dictionary) -> void:
	var bid := String(spec["id"])
	var base_rect: Rect2 = spec["rect"]
	var press_t := float(_button_press_anim.get(bid, 0.0))
	var inset := 2.5 * _ui_scale * press_t
	var rect := base_rect.grow(-inset)
	var accent: Color = spec["accent"]

	if _pill_style == null:
		_pill_style = StyleBoxFlat.new()
	_pill_style.bg_color = Color(COLOR_CREAM_BRIGHT.r, COLOR_CREAM_BRIGHT.g, COLOR_CREAM_BRIGHT.b,
		0.84 if press_t > 0.2 else 0.68)
	_pill_style.border_color = COLOR_INK
	_pill_style.set_border_width_all(int(maxf(2.0, round(2.5 * _ui_scale))))
	_pill_style.set_corner_radius_all(int(round(rect.size.y * 0.45)))
	_pill_style.shadow_color = Color(COLOR_INK_DARK.r, COLOR_INK_DARK.g, COLOR_INK_DARK.b, 0.22)
	_pill_style.shadow_size = int(round(3.0 * _ui_scale))
	_pill_style.shadow_offset = Vector2(0.0, 2.0 * _ui_scale)
	canvas.draw_style_box(_pill_style, rect)

	# 左侧色点装饰呼应手帐胶囊风格
	var dot_pos := Vector2(rect.position.x + 17.0 * _ui_scale, rect.get_center().y)
	canvas.draw_circle(dot_pos, 5.5 * _ui_scale, accent)
	canvas.draw_arc(dot_pos, 5.5 * _ui_scale, 0.0, TAU, 16, COLOR_INK, 1.5 * _ui_scale, true)

	if _font != null:
		var font_size := int(round(19.0 * _ui_scale))
		var text_center := Vector2(rect.get_center().x + 6.0 * _ui_scale, rect.get_center().y)
		_draw_centered_text(canvas, String(spec.get("label", "")), text_center, font_size, COLOR_INK)


func _draw_centered_text(canvas: Control, text: String, center: Vector2,
		font_size: int, color: Color) -> void:
	if _font == null or text == "":
		return
	var text_size := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, font_size)
	var ascent := _font.get_ascent(font_size)
	var descent := _font.get_descent(font_size)
	var baseline_y := center.y + (ascent - descent) * 0.5
	var draw_pos := Vector2(center.x - text_size.x * 0.5, baseline_y)
	# 浅奶油描边衬底让半透按钮在亮/暗战场上都清晰易读。
	canvas.draw_string_outline(_font, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		font_size, int(maxf(2.0, round(3.0 * _ui_scale))),
		Color(COLOR_CREAM_BRIGHT.r, COLOR_CREAM_BRIGHT.g, COLOR_CREAM_BRIGHT.b, 0.85))
	canvas.draw_string(_font, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


func _draw_dashed_circle(canvas: Control, center: Vector2, radius: float,
		color: Color, width: float, segments: int) -> void:
	if radius <= 2.0 or segments <= 0:
		return
	var step := TAU / float(segments)
	for i in range(segments):
		var a0 := float(i) * step
		var a1 := a0 + step * 0.54
		canvas.draw_arc(center, radius, a0, a1, 4, color, width, true)


func _draw_chevron(canvas: Control, tip: Vector2, dir: Vector2, size_px: float, color: Color) -> void:
	var n := dir.normalized()
	var perp := Vector2(-n.y, n.x)
	var p1 := tip - n * size_px + perp * size_px * 0.72
	var p2 := tip - n * size_px - perp * size_px * 0.72
	canvas.draw_line(p1, tip, color, 2.2 * _ui_scale, true)
	canvas.draw_line(p2, tip, color, 2.2 * _ui_scale, true)


func _draw_cooldown_wedge(canvas: Control, center: Vector2, radius: float,
		ratio: float, color: Color) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	if clamped <= 0.005:
		return
	var steps := maxi(6, int(round(28.0 * clamped)))
	var points := PackedVector2Array()
	points.append(center)
	var start_angle := -PI * 0.5
	var sweep := TAU * clamped
	for i in range(steps + 1):
		var angle := start_angle + sweep * (float(i) / float(steps))
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	canvas.draw_colored_polygon(points, color)


class _TouchPadCanvas:
	extends Control
	var owner_overlay = null

	func _draw() -> void:
		if owner_overlay != null and is_instance_valid(owner_overlay):
			owner_overlay._draw_pad(self)
