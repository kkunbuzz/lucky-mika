class_name BattleBanterDirector
extends RefCounted
## 第 2/4/6/8/9 关小 Boss 出场局内微对白导演（M3.2：第 2/4/6/8 关 2 句、第 9 关 97 号单句）：
##   - 复用 LuckyBattleDialogueBar，按 J / Space / Enter / 鼠标左键 / 手柄 A 即可秒过；
##   - 在小 Boss 进入第 3 波时自然抛出 99 号病房与梦盒线索，把章节战斗与终章悬念串成一线。
##
## 默认 enabled = false（保护全部离线白盒单测不被对话条暂停）；
## 正式关卡与全关预览在 MainLevelDirector.start_level() 中为第 2/4/6/8/9 关开启。

const DialogueBarType = preload("res://scripts/ui/battle_dialogue_bar.gd")

const BANTER_BY_LEVEL := {
	2: [
		{
			"speaker": "boss_v3_crystal",
			"title": "水晶守卫机 87 号",
			"mood": "normal",
			"text": "“警报。童话扇区已锁定为『安眠模式』——一切保持清醒的访客，视作故障清除。”",
		},
		{
			"speaker": "mika",
			"title": "米卡 · 维修师",
			"mood": "normal",
			"text": "“……我就想借一本旧童话睡个好觉。”",
		},
	],
	4: [
		{
			"speaker": "boss_lilliput_spider",
			"title": "蛛卫 84 号",
			"mood": "alert",
			"text": "“滴答、滴答……小人国晚上十点准时关灯。谁乱翻抽屉，就把谁拧进发条里。”",
		},
		{
			"speaker": "mika",
			"title": "米卡 · 维修师",
			"mood": "normal",
			"text": "“吃了蘑菇没睡着，还被八条腿追着催熄灯……行，今晚就当免费加班修发条。”",
		},
	],
	6: [
		{
			"speaker": "boss_v3_foreman",
			"title": "压铸监工机 92 号",
			"mood": "normal",
			"text": "“今晚配额：八万四千只标准快乐方盒。检测到一只情绪不合格品——立即返厂重铸。”",
		},
		{
			"speaker": "mika",
			"title": "米卡 · 维修师",
			"mood": "normal",
			"text": "“原来全城的笑脸都是在锈铁皮里压出来的。难怪戴上去，总觉得少了一点温度。”",
		},
	],
	8: [
		{
			"speaker": "boss_v3_poplar",
			"title": "胡杨看守机 95 号",
			"mood": "warm",
			"text": "“别往前走了。这片秋天他还没看够……风一停，太阳就会掉回雨里。”",
		},
		{
			"speaker": "mika",
			"title": "米卡 · 维修师",
			"mood": "normal",
			"text": "“……你守着的不是系统吧。可一直把太阳画得那么圆，窗外的雨也不会自己停。”",
		},
	],
	9: [
		{
			"speaker": "boss_v3_surgeon",
			"title": "手术主管机 97 号",
			"mood": "alert",
			"text": "“熄灯时间已过。走廊尽头的门早就锁死了——里面不需要访客，也不需要维修师。”",
		},
	],
}

var _host = null
var enabled := false
var dialogue_bar: DialogueBarType = null
var _shown_this_run := false


func initialize(host) -> void:
	_host = host


func set_enabled(flag: bool) -> void:
	enabled = flag
	if not enabled:
		close_immediately()


func reset_for_restart() -> void:
	_shown_this_run = false
	close_immediately()


func is_active() -> bool:
	return is_blocking_combat()


func is_blocking_combat() -> bool:
	return enabled and dialogue_bar != null and is_instance_valid(dialogue_bar) and dialogue_bar.is_active()


func handle_cancel() -> bool:
	if not is_blocking_combat():
		return false
	close_immediately()
	return true


func on_wave_started(wave_index: int) -> void:
	if not enabled or _shown_this_run or _host == null:
		return
	# 仅在第 3 波（小 Boss 登场波）触发 2 句微对白。
	if wave_index != 2:
		return
	var lvl: int = int(_host.level)
	if not BANTER_BY_LEVEL.has(lvl):
		return
	_shown_this_run = true
	var lines: Array = BANTER_BY_LEVEL[lvl]
	var speaker_key: String = String((lines[0] as Dictionary).get("speaker", ""))
	_bring_miniboss_into_stage_view(speaker_key)
	_ensure_bar()
	if _host._hud != null and _host._hud.has_method("set_dialogue_mode"):
		_host._hud.set_dialogue_mode(true, false)
	dialogue_bar.open_sequence("miniboss_banter_%d" % lvl, lines)


## 弹出小 Boss 开场微对白前先把它挪入当前可视舞台右侧并面向米卡，避免小 Boss 还在屏幕外就先开口说话。
func _bring_miniboss_into_stage_view(speaker_key: String) -> void:
	if _host == null:
		return
	var hero = _host.main_hero()
	var hx: float = float(hero.position.x) if hero != null and is_instance_valid(hero) else 200.0
	var cam_x: float = float(_host.camera_focus_x())
	var host_size: Vector2 = _host.size
	var view_w: float = host_size.x if host_size.x > 1.0 else 1280.0
	var zoom_val: float = maxf(0.1, float(_host.battle_zoom()))
	var half_vis: float = (view_w * 0.5) / zoom_val
	for enemy in _host.enemies:
		if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		var is_target_boss: bool = (speaker_key != "" and String(enemy.enemy_key) == speaker_key) or String(enemy.tier) != "minion"
		if not is_target_boss:
			continue
		var vis_left: float = cam_x - half_vis + 88.0
		var vis_right: float = cam_x + half_vis - 88.0
		if float(enemy.position.x) > vis_right:
			enemy.position.x = maxf(hx + 160.0, vis_right)
		elif float(enemy.position.x) < vis_left:
			enemy.position.x = minf(hx - 160.0, vis_left)
		var face_right: bool = hx > float(enemy.position.x)
		enemy._facing_right = face_right
		if enemy.actor != null:
			enemy.actor.set_facing_right(face_right)
		enemy.apply_perspective(float(_host._perspective_scale(enemy.position.y)))
	_host._update_hud()


func tick(delta: float) -> void:
	if not is_blocking_combat():
		return
	dialogue_bar.tick_bar(delta)


func handle_input(event: InputEvent) -> bool:
	if not is_blocking_combat():
		return false
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return true
		if key.keycode in [KEY_J, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_Z]:
			dialogue_bar.advance_request()
			_host.get_viewport().set_input_as_handled()
			return true
		if key.keycode == KEY_ESCAPE:
			close_immediately()
			_host.get_viewport().set_input_as_handled()
			return true
		return true
	if event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if not pad.pressed:
			return true
		if pad.button_index in [BattleConfig.PAD_JUMP, BattleConfig.PAD_ATTACK, JOY_BUTTON_B, JOY_BUTTON_START]:
			dialogue_bar.advance_request()
			_host.get_viewport().set_input_as_handled()
			return true
		return true
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.device == InputEvent.DEVICE_ID_EMULATION:
			return true
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			dialogue_bar.advance_request()
		_host.get_viewport().set_input_as_handled()
		return true
	return false


func close_immediately() -> void:
	var was_active := dialogue_bar != null and is_instance_valid(dialogue_bar) and dialogue_bar.is_active()
	if dialogue_bar != null and is_instance_valid(dialogue_bar):
		dialogue_bar.close_immediately()
	if was_active:
		_restore_hud_after_banter()


func _on_dialogue_completed(_sequence_id: String) -> void:
	_restore_hud_after_banter()


func _restore_hud_after_banter() -> void:
	if _host == null or _host._hud == null or not _host._hud.has_method("set_dialogue_mode"):
		return
	# 若终章剧情导演正在接管底部对话条，则不抢着把 HUD 放回。
	if _host.get("_story") != null and _host._story.is_active():
		return
	_host._hud.set_dialogue_mode(false)


func _ensure_bar() -> void:
	if dialogue_bar != null and is_instance_valid(dialogue_bar):
		return
	dialogue_bar = DialogueBarType.new()
	dialogue_bar.name = "MiniBossBanterBar"
	dialogue_bar.sfx = _host.sfx
	dialogue_bar.sequence_completed.connect(_on_dialogue_completed)
	_host.add_child(dialogue_bar)
