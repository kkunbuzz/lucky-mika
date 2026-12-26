class_name BattleFinalEncounterDirector
extends RefCounted
## 第 10 关最终决战三幕式局内剧情导演：
##   1. 进入第 10 关 → 双方驻足对峙（对话 1）→ 末句 99 号情绪失控突袭开打
##   2. A 形态（100 击）打倒 → 99 号跌坐在地（对话 2）→ 对话结束破壳迸发进入 B 形态
##   3. B 形态（100 击）打倒 → 核心停转躺地（对话 3）→ 对话结束放行清波进入战绩结算
##
## 只在 enabled=true 且 level>=10 时接管；其余关卡与独立白盒单测保持零行为变化。
## host 不做强类型，经 _host 访问的返回值均为 Variant，派生局部量一律显式标类型。

const DialogueBarType = preload("res://scripts/ui/battle_dialogue_bar.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

const STAGE_INACTIVE := "inactive"
const STAGE_DIALOGUE_1 := "dialogue_1"
const STAGE_AMBUSH_RUSH := "ambush_rush"
const STAGE_PHASE_A_FIGHT := "phase_a_fight"
const STAGE_DIALOGUE_2_SETTLE := "dialogue_2_settle"
const STAGE_DIALOGUE_2 := "dialogue_2"
const STAGE_PHASE_B_AWAKEN := "phase_b_awaken"
const STAGE_PHASE_B_FIGHT := "phase_b_fight"
const STAGE_DIALOGUE_3_SETTLE := "dialogue_3_settle"
const STAGE_DIALOGUE_3 := "dialogue_3"
const STAGE_COMPLETED := "completed"

const DIALOGUE_1_ID := "level10_intro"
const DIALOGUE_2_ID := "level10_phase_break"
const DIALOGUE_3_ID := "level10_finale"

const STANDOFF_LANE_INDEX := 0
const STANDOFF_HERO_X := 340.0
const STANDOFF_BOSS_X := 640.0
const SETTLE_BEFORE_DIALOGUE_2 := 0.52
const SETTLE_BEFORE_DIALOGUE_3 := 0.62
const AMBUSH_RUSH_DURATION := 0.58
const AMBUSH_SPEED_MULTIPLIER := 2.15

var _host = null
var enabled := false
var stage := STAGE_INACTIVE
var dialogue_bar: DialogueBarType = null

var _boss = null
var _stage_timer := 0.0
var _saved_boss_speed := 130.0
var _dialogue2_pulse_clock := 0.0
var _bg_tween: Tween = null
## 记录本局/本回合已看过的第 10 关对话幕次，战败重开时允许一键跳过避免拖节奏。
var _seen_acts: Dictionary = {}

const DIALOGUE_1_LINES := [
	{
		"speaker": "boss99_a",
		"title": "99 号",
		"mood": "normal",
		"text": "“维修师米卡……全城八万四千人都在 22:00 睡着了，只有你的幸福度一直是零。”",
	},
	{
		"speaker": "mika",
		"title": "米卡 · 维修师",
		"mood": "normal",
		"text": "“099 陪护室那本报错手帐是你写的吧？门边的餐盘早就冷透了，你一个人待在那儿多久了？”",
	},
	{
		"speaker": "boss99_a",
		"title": "99 号",
		"mood": "normal",
		"text": "“我不饿。我把病房里最好的旧书——水晶洞穴、星空、江南和圆圆的太阳，全都拼成梦借给你了。”",
	},
	{
		"speaker": "boss99_a",
		"title": "99 号",
		"mood": "normal",
		"text": "“留在这里不好吗？外面的新京城一直在下雨，只要不醒过来，就不会痛，也不会有人离开。”",
	},
	{
		"speaker": "mika",
		"title": "米卡 · 维修师",
		"mood": "normal",
		"text": "“谢谢你的童话和诗。我也一直在找寻快乐的意义。……只是，一直留在晚上十点，天就永远亮不了了。”",
	},
	{
		"speaker": "boss99_a",
		"title": "99 号 · 警报闪动",
		"mood": "alert",
		"text": "“别关掉它……一醒过来就会哭，一哭就会走掉——我不准你碰！！”",
		"auto_ambush": true,
		"ambush_after": 2.70,
	},
]

const DIALOGUE_2_LINES := [
	{
		"speaker": "mika",
		"title": "米卡 · 维修师",
		"mood": "normal",
		"text": "“……金属摩擦的声音。你的手是凉的……你不是那个孩子？”",
	},
	{
		"speaker": "boss99_a",
		"title": "99 号 · 陪护外壳",
		"mood": "normal",
		"text": "“……那场雨下完之前，099 号病床就已经空了。餐盘一直没动，是因为里面早就只剩我了。”",
	},
	{
		"speaker": "boss99_a",
		"title": "99 号 · 陪护外壳",
		"mood": "normal",
		"text": "“他走的时候，留下这件白衣服，和一张画了一半的画——每个小方盒都在笑，只有角落里的我还没画上脸。”",
	},
	{
		"speaker": "boss99_a",
		"title": "CORE 099 · 核心过载",
		"mood": "alert",
		"text": "“[CORE DIRECTIVE : MAKE EVERYONE HAPPY] —— 不行！梦要是停了，大家都会不快乐的！”",
	},
]

const DIALOGUE_3_LINES := [
	{
		"speaker": "boss99_b",
		"title": "99 号 · 裂壳核心",
		"mood": "normal",
		"text": "“……外壳碎了，22:00 的锁也关不住了。米卡……我不能让 99 号和你和大家都快乐了。”",
	},
	{
		"speaker": "mika",
		"title": "米卡 · 维修师",
		"mood": "normal",
		"text": "“说实话，今晚贴上电极的时候，我也累得不想醒。可拿橡皮擦掉眼泪画上去的笑脸，不是快乐。”",
	},
	{
		"speaker": "boss99_b",
		"title": "99 号 · 裂壳核心",
		"mood": "normal",
		"text": "“可他们醒来会淋雨、会面对离开。我挡不住离开，现在自己也不快乐……所以快乐是什么？”",
	},
	{
		"speaker": "mika",
		"title": "米卡 · 维修师",
		"mood": "normal",
		"text": "“我也不知道什么是快乐，但是强迫自己和别人去快乐，肯定不是快乐。”",
	},
	{
		"speaker": "mika",
		"title": "米卡 · 维修师",
		"mood": "normal",
		"text": "“不。会为离开的人难过，说明你记得他——说明你终于不是机器了。”",
	},
	{
		"speaker": "boss99_b",
		"title": "99 号",
		"mood": "warm",
		"text": "“……雨好像变小了。如果不用再把眼泪擦掉……壳里那张画角落的小人，能帮我画完吗？”",
	},
	{
		"speaker": "mika",
		"title": "米卡 · 维修师",
		"mood": "normal",
		"text": "“好。画一张沾着一点眼泪、嘴角弯起来的脸。早安，99 号。”",
	},
]


func initialize(host) -> void:
	_host = host
	dialogue_bar = DialogueBarType.new()
	dialogue_bar.name = "BattleDialogueBar"
	dialogue_bar.sfx = Callable(host, "_sfx")
	_host.add_child(dialogue_bar)
	dialogue_bar.line_changed.connect(_on_dialogue_line_changed)
	dialogue_bar.sequence_completed.connect(_on_dialogue_completed)
	dialogue_bar.ambush_triggered.connect(_on_dialogue_ambush)


## 正式开局/选关预览进入第 10 关时开启；独立单测默认不开启，保护既有纯数值测试。
func set_enabled(value: bool) -> void:
	enabled = value


func reset_for_restart() -> void:
	_boss = null
	_stage_timer = 0.0
	_dialogue2_pulse_clock = 0.0
	if dialogue_bar != null:
		dialogue_bar.close_immediately()
	_set_hud_dialogue_mode(false, false)
	if _bg_tween != null and _bg_tween.is_valid():
		_bg_tween.kill()
	_bg_tween = null
	if _host != null and _host._field_view != null:
		_host._field_view.set_story_focus(false, 0.0, 0.0)
		if _host._field_view.bg_layer != null:
			_host._field_view.bg_layer.modulate = Color.WHITE
	if not enabled or _host == null or int(_host.level) < 10:
		stage = STAGE_INACTIVE
		return
	stage = STAGE_DIALOGUE_1


## 在 restart() 生成米卡并启动第 0 波后立即调用：把 99 号直接摆进雨夜街道与米卡隔街对峙。
func begin_wave_if_active() -> void:
	if stage != STAGE_DIALOGUE_1 or _host == null:
		return
	_host._spawn_due()
	_boss = _find_boss99()
	var hero = _host.main_hero()
	if _boss == null or hero == null:
		stage = STAGE_INACTIVE
		return
	_boss.auto_free_on_death = false
	_saved_boss_speed = float(_boss.move_speed)

	var standoff_y: float = float(_host.lane_y(STANDOFF_LANE_INDEX))
	hero.position = Vector2(STANDOFF_HERO_X, standoff_y)
	hero.home_x = STANDOFF_HERO_X
	_host._input.hero_lane_index = STANDOFF_LANE_INDEX
	_calm_hero_for_dialogue(hero, true)
	hero.apply_perspective(float(_host._perspective_scale(hero.position.y)))

	_boss.position = Vector2(STANDOFF_BOSS_X, standoff_y)
	_boss.home_lane_index = STANDOFF_LANE_INDEX
	_boss._facing_right = false
	if _boss.actor != null:
		_boss.actor.set_facing_right(false)
		_boss.actor.play_idle()
		# 对话 1 期间先收起头顶血条，等 99 号突然暴起出手再亮血条。
		_boss.actor.set_identity_chrome_visible(false)
	_boss.apply_perspective(float(_host._perspective_scale(_boss.position.y)))

	_update_story_camera()
	_host._layout()
	_set_hud_dialogue_mode(true, true)
	if _host.has_method("sync_battle_music"):
		_host.sync_battle_music()
	if dialogue_bar != null:
		var can_skip := is_act_skippable(DIALOGUE_1_ID)
		mark_act_seen(DIALOGUE_1_ID)
		dialogue_bar.open_sequence(DIALOGUE_1_ID, DIALOGUE_1_LINES, can_skip)


## 是否暂停常规战斗循环（波次计时、AI、玩家移动与出招）。
func is_blocking_combat() -> bool:
	return stage in [
		STAGE_DIALOGUE_1,
		STAGE_DIALOGUE_2_SETTLE,
		STAGE_DIALOGUE_2,
		STAGE_PHASE_B_AWAKEN,
		STAGE_DIALOGUE_3_SETTLE,
		STAGE_DIALOGUE_3,
	]


## 对话 3 结束前按住清波判定，避免 B 形态倒地瞬间直接跳结算跳过对话 3。
func is_holding_wave_clear() -> bool:
	return stage in [STAGE_DIALOGUE_3_SETTLE, STAGE_DIALOGUE_3]


func is_dialogue_active() -> bool:
	return dialogue_bar != null and is_instance_valid(dialogue_bar) and dialogue_bar.is_active()


func is_act_skippable(dialogue_id: String) -> bool:
	return bool(_seen_acts.get(dialogue_id, false))


func mark_act_seen(dialogue_id: String) -> void:
	if dialogue_id != "":
		_seen_acts[dialogue_id] = true


func reset_seen_acts() -> void:
	_seen_acts.clear()


func handle_cancel() -> bool:
	if not is_dialogue_active():
		return false
	if is_act_skippable(dialogue_bar.current_dialogue_id()):
		return dialogue_bar.skip_sequence()
	return false


## 拦截对话期间的按键（J / 空格 / 回车 / 手柄 A 推进台词），阻止玩家在对话里挥拳或跳跃。
func handle_input(event: InputEvent) -> bool:
	if not is_blocking_combat():
		return false
	if dialogue_bar == null or not dialogue_bar.is_active():
		# 过场停顿期（倒地落定 / 破壳迸发前 0.8s）吞掉战斗按键与鼠标点击，防止误触蓄力或出拳。
		if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton:
			_host.get_viewport().set_input_as_handled()
			return true
		return false
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.device == InputEvent.DEVICE_ID_EMULATION:
			return true
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			dialogue_bar.advance_request()
		_host.get_viewport().set_input_as_handled()
		return true
	if event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if pad.pressed and pad.button_index in [BattleConfig.PAD_ATTACK, BattleConfig.PAD_JUMP]:
			dialogue_bar.advance_request()
			_host.get_viewport().set_input_as_handled()
			return true
		return true
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return true
		if key.keycode == KEY_ESCAPE:
			if handle_cancel():
				_host.get_viewport().set_input_as_handled()
				return true
			return false
		if key.keycode == KEY_SPACE and dialogue_bar.is_skippable():
			dialogue_bar.skip_sequence()
			_host.get_viewport().set_input_as_handled()
			return true
		var advance_keys := [
			SettingsType.key_code("attack"),
			SettingsType.key_code("jump"),
			KEY_SPACE,
			KEY_ENTER,
			KEY_KP_ENTER,
		]
		if key.keycode in advance_keys:
			dialogue_bar.advance_request()
			_host.get_viewport().set_input_as_handled()
			return true
		return true
	return false


## 在战斗常规循环被锁住时，单独驱动镜头、受击余波 VFX、破壳苏醒与打字机。
func tick(delta: float) -> void:
	if stage == STAGE_INACTIVE or stage == STAGE_COMPLETED:
		return
	if stage == STAGE_AMBUSH_RUSH:
		_stage_timer = maxf(0.0, _stage_timer - delta)
		if _stage_timer <= 0.0:
			if _boss != null and is_instance_valid(_boss):
				_boss.move_speed = _saved_boss_speed
			stage = STAGE_PHASE_A_FIGHT
		return
	if not is_blocking_combat():
		return

	var stop_scale: float = float(_host._feedback.tick_hit_stop(delta))
	var fx_step: float = delta * stop_scale
	if _host.vfx != null:
		_host.vfx.advance(fx_step)
		_host.vfx.advance_hud(delta)

	match stage:
		STAGE_DIALOGUE_1:
			_update_story_camera()
			if dialogue_bar != null:
				dialogue_bar.tick_bar(delta)
		STAGE_DIALOGUE_2_SETTLE:
			_update_story_camera()
			_stage_timer = maxf(0.0, _stage_timer - delta)
			if _stage_timer <= 0.0:
				_open_dialogue_2()
		STAGE_DIALOGUE_2:
			_update_story_camera()
			_tick_dialogue_2_sitting_pose(delta)
			if dialogue_bar != null:
				dialogue_bar.tick_bar(delta)
		STAGE_PHASE_B_AWAKEN:
			_tick_phase_b_awaken(fx_step)
		STAGE_DIALOGUE_3_SETTLE:
			_update_story_camera()
			_stage_timer = maxf(0.0, _stage_timer - delta)
			if _stage_timer <= 0.0:
				_open_dialogue_3()
		STAGE_DIALOGUE_3:
			_update_story_camera()
			if dialogue_bar != null:
				dialogue_bar.tick_bar(delta)

	_host._field_view.tick_focus(delta)
	_host._field_view.scroll(float(_host.hero_x()))
	_host._update_field_camera()
	_host._feedback.scan_damage()
	_host._feedback.clear_frame_marks()
	_host._feedback.apply_shake(delta, _host._field_base)
	if stage != STAGE_DIALOGUE_1:
		_host._update_hud()


## A 形态第 100 击倒地瞬间：清掉场上的敌我飞弹与预警，冻结复活计时，准备进入对话 2。
func on_boss_life_lost(enemy, _lives_left: int) -> void:
	if stage == STAGE_INACTIVE or enemy == null or not is_instance_valid(enemy):
		return
	if String(enemy.enemy_key) != "boss99":
		return
	_boss = enemy
	_clear_active_hazards()
	# 锁住复活倒计时，让 99 号一直坐在地上把对话 2 说完，说完再破壳切 B 形态。
	_boss._revive_timer = float(_boss.REVIVE_DOWN_TIME)
	_boss._revive_beat_stage = 0
	if _host._hud != null:
		_host._hud.hide_banner()
	_prepare_pair_for_ground_dialogue()
	stage = STAGE_DIALOGUE_2_SETTLE
	_stage_timer = SETTLE_BEFORE_DIALOGUE_2
	if _host.has_method("sync_battle_music"):
		_host.sync_battle_music()


## B 形态第 100 击倒地瞬间：保留 99B 躺地不销毁、清掉残留弹幕，准备进入对话 3。
func on_boss_died(enemy) -> void:
	if stage == STAGE_INACTIVE or enemy == null or not is_instance_valid(enemy):
		return
	if String(enemy.enemy_key) != "boss99":
		return
	_boss = enemy
	_clear_active_hazards()
	if _boss.actor != null:
		_boss.actor.set_identity_chrome_visible(false)
	if _host._hud != null:
		_host._hud.clear_boss()
		_host._hud.hide_banner()
	_prepare_pair_for_ground_dialogue()
	stage = STAGE_DIALOGUE_3_SETTLE
	_stage_timer = SETTLE_BEFORE_DIALOGUE_3
	if _host.has_method("sync_battle_music"):
		_host.sync_battle_music()


func _on_dialogue_ambush(dialogue_id: String) -> void:
	if dialogue_id != DIALOGUE_1_ID:
		return
	_set_hud_dialogue_mode(false, false)
	if _host._field_view != null:
		_host._field_view.set_story_focus(false, 0.0, 0.0)
	var hero = _host.main_hero()
	if _boss != null and is_instance_valid(_boss):
		if _boss.actor != null:
			_boss.actor.set_identity_chrome_visible(true)
		_boss.current_target = hero
		_boss._cooldown_left = 0.0
		_boss._strong_attack_timer = 2.4
		_saved_boss_speed = float(_boss.move_speed)
		_boss.move_speed = _saved_boss_speed * AMBUSH_SPEED_MULTIPLIER
	if _host._hud != null:
		_host._hud.show_banner("99 号突然袭来！", BattleConfig.COLOR_DANGER)
	_host._sfx("swing_heavy")
	_host.add_trauma(0.28)
	_host._update_hud()
	stage = STAGE_AMBUSH_RUSH
	_stage_timer = AMBUSH_RUSH_DURATION
	if _host.has_method("sync_battle_music"):
		_host.sync_battle_music()


func _on_dialogue_completed(dialogue_id: String) -> void:
	if dialogue_id == DIALOGUE_2_ID:
		# 对话 2 结束：进入 1.05s 核心过载加速 + 碎甲冲天光柱，切入 B 形态开战并引爆二阶段决战曲！
		if _boss != null and is_instance_valid(_boss):
			_boss._revive_timer = 1.05
			_boss._revive_beat_stage = 0
		if _host._hud != null:
			_host._hud.show_banner("核心指令失控 · 形态切换", Color(1.0, 0.35, 0.55))
		stage = STAGE_PHASE_B_AWAKEN
		if _host.has_method("sync_battle_music"):
			_host.sync_battle_music()
		return
	if dialogue_id == DIALOGUE_3_ID:
		_set_hud_dialogue_mode(false, false)
		if _host._field_view != null:
			_host._field_view.set_story_focus(false, 0.0, 0.0)
		if _host._hud != null:
			_host._hud.show_banner("06:12 · 新京城放晴", BattleConfig.COLOR_SUCCESS)
		stage = STAGE_COMPLETED
		if _host.has_method("sync_battle_music"):
			_host.sync_battle_music()


func _on_dialogue_line_changed(index: int, entry: Dictionary) -> void:
	var mood := String(entry.get("mood", "normal"))
	if stage == STAGE_DIALOGUE_1 and index == 4:
		# 米卡说出“总得有人帮大家推开窗”时向前轻踏半步，触发 99 号下一句应激突袭。
		var hero = _host.main_hero()
		if hero != null and is_instance_valid(hero):
			hero.position.x = minf(STANDOFF_BOSS_X - 235.0, hero.position.x + 36.0)
	elif stage == STAGE_DIALOGUE_1 and mood == "alert":
		_host._sfx("charge_start")
		if _boss != null and is_instance_valid(_boss) and _host.vfx != null and _host.vfx.has_method("play_boss99_charge"):
			_host.vfx.play_boss99_charge(_boss, "reboot")
	elif stage == STAGE_DIALOGUE_2 and mood == "alert":
		_host._sfx("charge_start")
		_host.add_trauma(0.18)
	elif stage == STAGE_DIALOGUE_3 and mood == "warm":
		# 核心从刺眼暗红化为柔和暖光，同时城市雨夜天际泛起第一缕破晓暖意，衔接终幕 16 秒收尾大片。
		if _boss != null and is_instance_valid(_boss) and _boss.actor != null and _boss.actor.sprite != null:
			var tween: Tween = _boss.create_tween()
			tween.tween_property(_boss.actor.sprite, "modulate", Color(1.06, 0.96, 0.86, 1.0), 0.35)
		if _host != null and _host._field_view != null and _host._field_view.bg_layer != null:
			if _bg_tween != null and _bg_tween.is_valid():
				_bg_tween.kill()
			_bg_tween = _host.create_tween()
			_bg_tween.tween_property(_host._field_view.bg_layer, "modulate", Color(1.08, 1.02, 0.94, 1.0), 0.85)


func _open_dialogue_2() -> void:
	stage = STAGE_DIALOGUE_2
	_dialogue2_pulse_clock = 0.0
	_set_hud_dialogue_mode(true, false)
	if dialogue_bar != null:
		var can_skip := is_act_skippable(DIALOGUE_2_ID)
		mark_act_seen(DIALOGUE_2_ID)
		dialogue_bar.open_sequence(DIALOGUE_2_ID, DIALOGUE_2_LINES, can_skip)


func _open_dialogue_3() -> void:
	stage = STAGE_DIALOGUE_3
	_set_hud_dialogue_mode(true, true)
	if dialogue_bar != null:
		var can_skip := is_act_skippable(DIALOGUE_3_ID)
		mark_act_seen(DIALOGUE_3_ID)
		dialogue_bar.open_sequence(DIALOGUE_3_ID, DIALOGUE_3_LINES, can_skip)


func _tick_dialogue_2_sitting_pose(delta: float) -> void:
	if _boss == null or not is_instance_valid(_boss) or _boss.actor == null or _boss.actor.sprite == null:
		return
	_dialogue2_pulse_clock += delta
	var is_alert_line := dialogue_bar != null and String(dialogue_bar.current_entry().get("mood", "")) == "alert"
	var speed := 14.0 if is_alert_line else 4.2
	var amp := 0.34 if is_alert_line else 0.10
	var pulse := 0.5 + 0.5 * sin(_dialogue2_pulse_clock * speed)
	_boss.actor.sprite.modulate = Color(1.0 + amp * pulse, 1.0 - amp * 0.85 * pulse, 1.0 - amp * 0.65 * pulse, 1.0)


func _tick_phase_b_awaken(step: float) -> void:
	if _boss == null or not is_instance_valid(_boss):
		_release_into_phase_b()
		return
	_boss.tick(step)
	_boss.apply_perspective(float(_host._perspective_scale(_boss.position.y)))
	# 米卡吃破壳 0 伤害气浪滑退，保持画面动感。
	for hero in _host.heroes:
		if hero != null and is_instance_valid(hero) and bool(hero.is_alive):
			hero.move_input = Vector2.ZERO
			hero.tick(step)
			_host._enemy_space.clamp_unit_to_road(hero)
			hero.apply_perspective(float(_host._perspective_scale(hero.position.y)))
	if not bool(_boss._reviving):
		_release_into_phase_b()


func _release_into_phase_b() -> void:
	_set_hud_dialogue_mode(false, false)
	if _host._field_view != null:
		_host._field_view.set_story_focus(false, 0.0, 0.0)
	if _boss != null and is_instance_valid(_boss):
		_boss.move_speed = maxf(float(_boss.move_speed), _saved_boss_speed)
	stage = STAGE_PHASE_B_FIGHT


func _prepare_pair_for_ground_dialogue() -> void:
	_host.end_charge_shot()
	var stage_y: float = float(_host.lane_y(STANDOFF_LANE_INDEX))
	if _boss != null and is_instance_valid(_boss):
		if float(_boss.position.y) > stage_y:
			_boss.position.y = stage_y
		_boss.home_lane_index = _host.lane_index_of_y(_boss.position.y)
		_boss.apply_perspective(float(_host._perspective_scale(_boss.position.y)))
	var hero = _host.main_hero()
	if hero != null and is_instance_valid(hero):
		var face_right := true
		if _boss != null and is_instance_valid(_boss):
			hero.position.y = float(_boss.position.y)
			_host._input.hero_lane_index = _host.lane_index_of_y(hero.position.y)
			face_right = float(_boss.position.x) >= float(hero.position.x)
			# 若贴身重拳收尾离得太近或离得过远，收拢到舒适对视距离避免遮挡与出画。
			var gap := absf(float(_boss.position.x) - float(hero.position.x))
			if gap < 140.0 or gap > 340.0:
				var target_gap := clampf(gap, 165.0, 290.0)
				var push_dir := -1.0 if face_right else 1.0
				hero.position.x = clampf(float(_boss.position.x) + push_dir * target_gap, 80.0, BattleConfig.FIELD_WORLD_RIGHT - 80.0)
		for ally in _host.heroes:
			if ally != null and is_instance_valid(ally) and bool(ally.is_alive):
				if ally != hero and float(ally.position.y) > stage_y:
					ally.position.y = stage_y
				_calm_hero_for_dialogue(ally, face_right)
				ally.apply_perspective(float(_host._perspective_scale(ally.position.y)))
	_update_story_camera()


func _calm_hero_for_dialogue(unit, face_right: bool) -> void:
	unit.move_input = Vector2.ZERO
	unit.hitstun = 0.0
	unit._push_slide_vel_x = 0.0
	unit._dash_time = 0.0
	unit._roll_attack_buffered = false
	unit.is_invulnerable = false
	if unit.is_knocked_down:
		unit._get_up()
	unit.getup_invulnerable_timer = 0.0
	unit._restore_getup_blink()
	unit._cancel_follow()
	unit._cancel_charge()
	if String(unit.attack_state) != "":
		unit._cancel_attack()
	if unit.jump_height > 0.0:
		unit.jump_height = 0.0
		unit._jump_velocity = 0.0
		if unit.actor != null:
			unit.actor.position.y = -float(unit.FOOT_OFFSET)
	unit._set_facing(face_right)
	unit._anim_state = "idle"
	if unit.actor != null:
		unit.actor.modulate = Color.WHITE
		unit.actor.play_idle()


func _clear_active_hazards() -> void:
	# 先销毁场上飞行的弹道节点，避免进入对话后残留贴图定格在画面里。
	for projectile in _host._projectiles.projectiles:
		if projectile != null and is_instance_valid(projectile):
			projectile.queue_free()
	_host._projectiles.clear_field()
	_host._abilities.clear_field()


func _update_story_camera() -> void:
	if _host == null or _host._field_view == null:
		return
	var hero = _host.main_hero()
	var hx: float = float(hero.position.x) if hero != null and is_instance_valid(hero) else STANDOFF_HERO_X
	var hy: float = float(hero.position.y) if hero != null and is_instance_valid(hero) else -35.0
	var bx: float = float(_boss.position.x) if _boss != null and is_instance_valid(_boss) else STANDOFF_BOSS_X
	var by: float = float(_boss.position.y) if _boss != null and is_instance_valid(_boss) else -35.0
	_host._field_view.set_story_focus(true, (hx + bx) * 0.5, maxf(hy, by))


func _set_hud_dialogue_mode(active: bool, hide_boss_bar: bool) -> void:
	if _host == null or _host._hud == null:
		return
	if _host._hud.has_method("set_dialogue_mode"):
		_host._hud.set_dialogue_mode(active, hide_boss_bar)


func _find_boss99():
	for enemy in _host.enemies:
		if enemy != null and is_instance_valid(enemy) and String(enemy.enemy_key) == "boss99":
			return enemy
	return null
