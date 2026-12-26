class_name BattleOnboardingDirector
extends RefCounted
## 第 1 关首通非侵入式手帐教学导演：
##   - Wave 1：WASD 移动换带 + J 连击挑空接空中追击
##   - Wave 2：守卫 41 号正面减伤，按 L 重击破防或 Shift 翻滚绕背
##   - Wave 3：红圈预警避开，按 K 火球优先点杀远程敌人
##
## 默认 enabled = false（零干扰既有 57 套无头单测）；
## 仅在 MainLevelDirector.start_level() 首通第 1 关时开启，完成后自动打勾淡出。
## host 不做强类型，经 _host 访问的派生局部量一律显式标类型。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const StitchType = preload("res://scripts/ui/journal_stitch_overlay.gd")
const TapeType = preload("res://scripts/ui/journal_tape.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

const STEP_COMBO := "wave1_combo"
const STEP_GUARD_BREAK := "wave2_guard_break"
const STEP_FIREBALL := "wave3_fireball"

var _host = null
var enabled := false
var active_step_id := ""
var completed_steps: Dictionary = {}
var _note_root: Control = null
var _badge_label: Label = null
var _body_label: Label = null
var _fade_tween: Tween = null


func initialize(host) -> void:
	_host = host
	_build_note_ui()


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		hide_immediately()


func reset_for_restart() -> void:
	completed_steps.clear()
	active_step_id = ""
	hide_immediately()


func hide_immediately() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_tween = null
	if _note_root != null and is_instance_valid(_note_root):
		_note_root.visible = false
		_note_root.modulate = Color.WHITE


func on_wave_started(wave_idx: int) -> void:
	if not enabled or _host == null or int(_host.level) != 1:
		hide_immediately()
		return
	var step_id := _step_for_wave(wave_idx)
	if step_id == "" or completed_steps.has(step_id):
		hide_immediately()
		return
	active_step_id = step_id
	_show_step(step_id)


func on_hero_hit(move_id: String, combo_count: int) -> void:
	if not enabled or active_step_id == "" or completed_steps.has(active_step_id):
		return
	if active_step_id == STEP_COMBO:
		if move_id in ["mika_swoop_kick", "mika_aerial"] or combo_count >= 6:
			_complete_active("✓ 漂亮！已掌握连招与挑空追击")
	elif active_step_id == STEP_GUARD_BREAK:
		if move_id in ["mika_heavy", "mika_roundhouse_kick", "mika_cross_punch_b", "mika_dash_slash"]:
			_complete_active("✓ 漂亮！重击与破防技可直接击破护甲")


func on_hero_dashed() -> void:
	if not enabled or active_step_id != STEP_GUARD_BREAK or completed_steps.has(STEP_GUARD_BREAK):
		return
	_complete_active("✓ 漂亮！翻滚无敌帧可轻松绕到守卫背后")


func on_hero_threw_fireball() -> void:
	if not enabled or active_step_id != STEP_FIREBALL or completed_steps.has(STEP_FIREBALL):
		return
	_complete_active("✓ 漂亮！火球会自动优先锁定远程敌人")


func _step_for_wave(wave_idx: int) -> String:
	match wave_idx:
		0:
			return STEP_COMBO
		1:
			return STEP_GUARD_BREAK
		2:
			return STEP_FIREBALL
	return ""


func _text_for_step(step_id: String) -> Dictionary:
	var atk_key := SettingsType.key_name(SettingsType.key_code("attack"))
	var heavy_key := SettingsType.key_name(SettingsType.key_code("heavy"))
	var dash_key := SettingsType.key_name(SettingsType.key_code("dash"))
	var throw_key := SettingsType.key_name(SettingsType.key_code("throw"))
	match step_id:
		STEP_COMBO:
			return {
				"badge": "手帐提示 · 1/3",
				"body": "WASD 移动换带 · 连按 %s/左键 三段挑空后空中追击" % atk_key,
			}
		STEP_GUARD_BREAK:
			var stance_key := SettingsType.key_name(SettingsType.key_code("stance"))
			return {
				"badge": "手帐提示 · 2/3",
				"body": "守卫正面减伤！按 %s/右键 重击破防，或按 %s 切脚 / %s 绕背" % [heavy_key, stance_key, dash_key],
			}
		STEP_FIREBALL:
			return {
				"badge": "手帐提示 · 3/3",
				"body": "红圈预警及时走开 · 按 %s 发射火球优先点杀远程敌人" % throw_key,
			}
	return {"badge": "", "body": ""}


func _show_step(step_id: String) -> void:
	if _note_root == null or not is_instance_valid(_note_root):
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_tween = null
	var copy: Dictionary = _text_for_step(step_id)
	if _badge_label != null:
		_badge_label.text = String(copy.get("badge", ""))
	if _body_label != null:
		_body_label.text = String(copy.get("body", ""))
		_body_label.add_theme_color_override("font_color", ThemeType.COLOR_INK)
	_note_root.visible = true
	_note_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_fade_tween = _host.create_tween()
	_fade_tween.tween_property(_note_root, "modulate:a", 1.0, 0.24)


func _complete_active(done_text: String) -> void:
	if active_step_id == "":
		return
	completed_steps[active_step_id] = true
	active_step_id = ""
	if _note_root == null or not is_instance_valid(_note_root):
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_tween = null
	if _badge_label != null:
		_badge_label.text = "已掌握"
	if _body_label != null:
		_body_label.text = done_text
		_body_label.add_theme_color_override("font_color", ThemeType.COLOR_MOSS)
	if _host != null and _host.has_method("_sfx"):
		_host._sfx("stamp")
	_fade_tween = _host.create_tween()
	_fade_tween.tween_interval(1.35)
	_fade_tween.tween_property(_note_root, "modulate:a", 0.0, 0.35)
	_fade_tween.tween_callback(func() -> void:
		_fade_tween = null
		if _note_root != null and is_instance_valid(_note_root):
			_note_root.visible = false
	)


func _build_note_ui() -> void:
	if _host == null:
		return
	var parent_node: Control = _host._hud if _host._hud != null else _host
	if parent_node == null:
		return
	var wrapper := Control.new()
	wrapper.name = "OnboardingNote"
	wrapper.anchor_left = 0.5
	wrapper.anchor_top = 0.0
	wrapper.anchor_right = 0.5
	wrapper.anchor_bottom = 0.0
	wrapper.offset_left = -330.0
	wrapper.offset_right = 330.0
	# BossBlock 位于顶部 offset_top=20..104；教学便签统一置于 122..192 区间，避免第 3 波与 Boss 血条重叠。
	wrapper.offset_top = 122.0
	wrapper.offset_bottom = 192.0
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper.visible = false
	parent_node.add_child(wrapper)
	_note_root = wrapper

	var paper := PanelContainer.new()
	paper.name = "NotePaper"
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 12.0, 22.0))
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper.add_child(paper)

	var stitch := StitchType.new()
	stitch.name = "Stitch"
	stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stitch.stitch_color = ThemeType.COLOR_THREAD
	stitch.inset = 8.0
	stitch.corner_radius = 16.0
	stitch.dash_length = 9.0
	stitch.gap_length = 6.0
	stitch.stitch_width = 1.8
	wrapper.add_child(stitch)

	var tape := TapeType.new()
	tape.name = "MintTape"
	tape.position = Vector2(22.0, -10.0)
	tape.size = Vector2(76.0, 22.0)
	tape.rotation_degrees = -8.0
	wrapper.add_child(tape)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_child(row)

	var badge := ThemeType.make_badge("手帐提示 · 1/3", "mint", ThemeType.FONT_TINY - 1)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label = badge.get_child(0) as Label
	row.add_child(badge)

	_body_label = ThemeType.make_label("", ThemeType.FONT_TINY + 1, ThemeType.COLOR_INK)
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body_label.clip_text = true
	_body_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_body_label)
