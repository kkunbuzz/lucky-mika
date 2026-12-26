class_name LuckyBattleDialogueBar
extends Control
## 第 10 关局内底部手帐对话条（C4「冒险手帐」风格）。
##
## 负责三段局内对话（开场对峙→突袭 / A 形态跌坐破壳 / B 形态停转释然）的纸面切换、
## 角色头像框、逐字打字机与按键/点击翻句；时间推进统一由战斗导演驱动，保证无头测试确定性。

signal line_changed(index: int, entry: Dictionary)
signal sequence_completed(dialogue_id: String)
signal ambush_triggered(dialogue_id: String)

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const StitchType = preload("res://scripts/ui/journal_stitch_overlay.gd")
const TapeType = preload("res://scripts/ui/journal_tape.gd")
const EnemyRigType = preload("res://scripts/battle_enemy_rig.gd")
const ActorType = preload("res://scripts/battle_actor.gd")

const MIKA_AVATAR_PATH := "res://assets/art/ui_paper/avatar_mika.png"
const BOSS99_P1_SHEET_PATH := "res://assets/art/cast/boss99_p1_sheet.png"
const BOSS99_P2_SHEET_PATH := "res://assets/art/cast/boss99_p2_sheet.png"

const CHARS_PER_SECOND := 40.0
const BLIP_CHAR_STRIDE := 2
const BLIP_MIN_INTERVAL := 0.052
const PUNCTUATION_PAUSE_INTERVAL := 0.085
const SILENT_GLYPHS := " \t\n\r“”\"'‘’—…，。、！？；：（）()[]【】·-"
const PAUSE_GLYPHS := "，。！？；：—…"
const BAR_MAX_WIDTH := 920.0
const BAR_MIN_WIDTH := 620.0
const BAR_HEIGHT := 172.0
const BOTTOM_MARGIN := 20.0

## 由战斗决战导演注入（无头单测默认空 Callable，保持纯 UI 测试零副作用）。
var sfx: Callable = Callable()

var _dialogue_id := ""
var _entries: Array = []
var _line_index := -1
var _active := false
var _char_progress := 0.0
var _line_elapsed := 0.0
var _total_chars := 0
var _last_revealed_chars := 0
var _spoken_step_counter := 0
var _blip_cooldown := 0.0
var _line_is_question := false
var _line_starts_with_sigh := false

var _card_root: Control = null
var _paper: PanelContainer = null
var _stitch: StitchType = null
var _accent_bar: ColorRect = null
var _avatar_frame: PanelContainer = null
var _avatar_rect: TextureRect = null
var _speaker_badge: PanelContainer = null
var _speaker_label: Label = null
var _step_label: Label = null
var _skip_button: Button = null
var _skippable := false
var _body_label: Label = null
var _prompt_label: Label = null
var _hand_font: Font = null
var _system_font: Font = null
var _cream_style: StyleBox = null
var _dark_style: StyleBox = null
var _alert_style: StyleBox = null
var _portrait_cache: Dictionary = {}
var _shake_phase := 0.0
var _shake_amp := 0.0
var _base_card_pos := Vector2.ZERO
var _touch_advance_guard_until_ms := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 62
	theme = ThemeType.build_theme()
	_hand_font = ThemeType.make_story_hand_font()
	_system_font = ThemeType.make_story_system_font()
	_cream_style = ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 20.0)
	_dark_style = ThemeType.panel_style(ThemeType.TEX_PANEL_DARK, 20.0)
	_alert_style = ThemeType.panel_style(ThemeType.TEX_PANEL_DARK, 20.0)
	_build_nodes()
	resized.connect(_layout_card)
	visible = false


func _build_nodes() -> void:
	_card_root = Control.new()
	_card_root.name = "DialogueCardRoot"
	_card_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_root.gui_input.connect(_on_card_gui_input)
	add_child(_card_root)

	_paper = PanelContainer.new()
	_paper.name = "DialoguePaper"
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paper.add_theme_stylebox_override("panel", _cream_style)
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_root.add_child(_paper)

	_stitch = StitchType.new()
	_stitch.name = "DialogueStitch"
	_stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stitch.stitch_color = ThemeType.COLOR_THREAD
	_stitch.inset = 10.0
	_stitch.corner_radius = 22.0
	_stitch.dash_length = 11.0
	_stitch.gap_length = 7.0
	_stitch.stitch_width = 2.2
	_card_root.add_child(_stitch)

	var tape_left := TapeType.new()
	tape_left.name = "TapeLeft"
	tape_left.position = Vector2(18.0, -13.0)
	tape_left.size = Vector2(104.0, 26.0)
	tape_left.rotation_degrees = -9.0
	_card_root.add_child(tape_left)

	var tape_right := TapeType.new()
	tape_right.name = "TapeRight"
	tape_right.anchor_left = 1.0
	tape_right.anchor_right = 1.0
	tape_right.offset_left = -124.0
	tape_right.offset_top = -12.0
	tape_right.offset_right = -20.0
	tape_right.offset_bottom = 14.0
	tape_right.rotation_degrees = 8.0
	_card_root.add_child(tape_right)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.add_child(row)

	var avatar_holder := CenterContainer.new()
	avatar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(avatar_holder)

	_avatar_frame = PanelContainer.new()
	_avatar_frame.name = "SpeakerAvatarFrame"
	_avatar_frame.custom_minimum_size = Vector2(96.0, 96.0)
	_avatar_frame.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_AVATAR_FRAME, 10.0, 18.0))
	_avatar_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_holder.add_child(_avatar_frame)

	_avatar_rect = TextureRect.new()
	_avatar_rect.name = "SpeakerAvatar"
	_avatar_rect.custom_minimum_size = Vector2(76.0, 76.0)
	_avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_avatar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_avatar_frame.add_child(_avatar_rect)

	_accent_bar = ColorRect.new()
	_accent_bar.custom_minimum_size = Vector2(4.0, 0.0)
	_accent_bar.color = ThemeType.COLOR_MINT
	_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_accent_bar)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 6)
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text_col)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(top_bar)

	_speaker_badge = ThemeType.make_badge("米卡 · 维修师", "mint", ThemeType.FONT_CAPTION)
	_speaker_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_label = _speaker_badge.get_child(0) as Label
	top_bar.add_child(_speaker_badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	_step_label = ThemeType.make_label("1 / 1", ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_step_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(_step_label)

	_skip_button = ThemeType.make_button("跳过 ▸", "cream", ThemeType.FONT_CAPTION)
	_skip_button.name = "DialogueSkipButton"
	_skip_button.custom_minimum_size = Vector2(84.0, 28.0)
	_skip_button.visible = false
	_skip_button.pressed.connect(skip_sequence)
	top_bar.add_child(_skip_button)

	_body_label = ThemeType.make_label("", ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	_body_label.name = "DialogueBody"
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(_body_label)

	_prompt_label = ThemeType.make_label("按 J / 空格 / 点击 继续 ▸",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_prompt_label.name = "DialoguePrompt"
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(_prompt_label)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var guard_mouse := event as InputEventMouseButton
		# 触屏翻句（含末句收起对话条）后屏蔽紧随其后的模拟鼠标事件，防止单点连翻两句或穿透点击。
		if guard_mouse.device == InputEvent.DEVICE_ID_EMULATION \
				and Time.get_ticks_msec() <= _touch_advance_guard_until_ms:
			get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not _active:
		return
	if _handle_pointer_advance(event):
		accept_event()


func _on_card_gui_input(event: InputEvent) -> void:
	if not _active:
		return
	if _handle_pointer_advance(event):
		accept_event()


func _handle_pointer_advance(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touch_advance_guard_until_ms = Time.get_ticks_msec() + 260
			advance_request()
			return true
		return false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.device == InputEvent.DEVICE_ID_EMULATION \
					and Time.get_ticks_msec() <= _touch_advance_guard_until_ms:
				return true
			advance_request()
			return true
	return false


func open_sequence(dialogue_id: String, entries: Array, skippable: bool = false) -> void:
	_dialogue_id = dialogue_id
	_entries = entries.duplicate(true)
	_line_index = -1
	_skippable = skippable
	_active = not _entries.is_empty()
	mouse_filter = Control.MOUSE_FILTER_STOP if _active else Control.MOUSE_FILTER_IGNORE
	visible = _active
	if _skip_button != null:
		_skip_button.visible = _active and _skippable
	_layout_card()
	if not _active:
		return
	_show_line(0)


func close_immediately() -> void:
	_active = false
	_skippable = false
	_dialogue_id = ""
	_entries.clear()
	_line_index = -1
	_shake_amp = 0.0
	if _skip_button != null:
		_skip_button.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func is_skippable() -> bool:
	return _skippable


## 重打已看过的幕次时一键跳过整段对话，维持第 1 幕突袭或后续幕次完成回调。
func skip_sequence() -> bool:
	if not _active:
		return false
	var finished_id := _dialogue_id
	var ends_in_ambush := false
	if not _entries.is_empty():
		ends_in_ambush = bool((_entries[_entries.size() - 1] as Dictionary).get("auto_ambush", false))
	_emit_sfx("dialogue_next")
	close_immediately()
	if ends_in_ambush:
		ambush_triggered.emit(finished_id)
	else:
		sequence_completed.emit(finished_id)
	return true


func is_active() -> bool:
	return _active and visible


func current_dialogue_id() -> String:
	return _dialogue_id


func current_line_index() -> int:
	return _line_index


func line_count() -> int:
	return _entries.size()


func current_entry() -> Dictionary:
	if _line_index < 0 or _line_index >= _entries.size():
		return {}
	return _entries[_line_index] as Dictionary


func current_text() -> String:
	return _body_label.text if _body_label != null else ""


func is_typing() -> bool:
	if not _active or _body_label == null:
		return false
	return _body_label.visible_characters >= 0 and _body_label.visible_characters < _total_chars


## 逐帧推进打字机、角色逐字发声粒子、警报微颤与末句自动突袭计时。
func tick_bar(delta: float) -> void:
	if not _active or _line_index < 0 or _line_index >= _entries.size():
		return
	_line_elapsed += delta
	_blip_cooldown = maxf(0.0, _blip_cooldown - delta)
	if is_typing():
		_char_progress = minf(float(_total_chars), _char_progress + delta * CHARS_PER_SECOND)
		var now_chars := int(floor(_char_progress))
		_body_label.visible_characters = now_chars
		if now_chars > _last_revealed_chars:
			_process_voice_blips(_last_revealed_chars, now_chars)
			_last_revealed_chars = now_chars
		if _body_label.visible_characters >= _total_chars:
			_body_label.visible_characters = -1
	if _shake_amp > 0.01 and _card_root != null:
		_shake_phase += delta * 46.0
		_card_root.position = _base_card_pos + Vector2(sin(_shake_phase) * _shake_amp, 0.0)
		_shake_amp = maxf(0.0, _shake_amp - delta * 9.5)
	elif _card_root != null:
		_card_root.position = _base_card_pos

	var entry: Dictionary = current_entry()
	if bool(entry.get("auto_ambush", false)):
		var ambush_delay: float = float(entry.get("ambush_after", 1.15))
		if _line_elapsed >= ambush_delay:
			_trigger_ambush()


## 玩家按下 J / 空格 / 回车 / 鼠标左键：未打完字先补全整句，已打完则翻到下一句。
func advance_request() -> bool:
	if not _active or _line_index < 0 or _line_index >= _entries.size():
		return false
	var entry: Dictionary = current_entry()
	if is_typing():
		_char_progress = float(_total_chars)
		_last_revealed_chars = _total_chars
		if _body_label != null:
			_body_label.visible_characters = -1
		_emit_sfx("dialogue_next")
		return true
	_emit_sfx("dialogue_next")
	if bool(entry.get("auto_ambush", false)):
		_trigger_ambush()
		return true
	if _line_index + 1 < _entries.size():
		_show_line(_line_index + 1)
		return true
	var finished_id := _dialogue_id
	close_immediately()
	sequence_completed.emit(finished_id)
	return true


func _trigger_ambush() -> void:
	if not _active:
		return
	var finished_id := _dialogue_id
	close_immediately()
	ambush_triggered.emit(finished_id)


func _show_line(index: int) -> void:
	_line_index = index
	_line_elapsed = 0.0
	var entry: Dictionary = _entries[index] as Dictionary
	var text := String(entry.get("text", ""))
	var speaker := String(entry.get("speaker", "mika"))
	var speaker_title := String(entry.get("title", "米卡 · 维修师"))
	var mood := String(entry.get("mood", "normal"))
	var auto_ambush := bool(entry.get("auto_ambush", false))

	_total_chars = text.length()
	_char_progress = 0.0
	_last_revealed_chars = 0
	_spoken_step_counter = 0
	_blip_cooldown = 0.0
	var clean_tail := text.strip_edges().trim_suffix("”").trim_suffix("\"")
	var clean_head := text.strip_edges().trim_prefix("“").trim_prefix("\"")
	_line_is_question = clean_tail.ends_with("？") or clean_tail.ends_with("?")
	_line_starts_with_sigh = clean_head.begins_with("…") or clean_head.begins_with("...")
	_body_label.text = text
	_body_label.visible_characters = 0 if _total_chars > 0 else -1
	_step_label.text = "%d / %d" % [index + 1, _entries.size()]

	_apply_speaker_theme(speaker, speaker_title, mood)
	if _skippable:
		if auto_ambush:
			_prompt_label.text = "! 情绪失控中… · [Space / Esc / 跳过]"
			_shake_amp = 4.5
		else:
			_prompt_label.text = "按 J / 点击 继续 · [Space / Esc / 跳过]"
	elif auto_ambush:
		_prompt_label.text = "! 情绪失控中…"
		_shake_amp = 4.5
	elif index + 1 >= _entries.size():
		_prompt_label.text = "按 J / 空格 / 点击 结束对话 ▸"
	else:
		_prompt_label.text = "按 J / 空格 / 点击 继续 ▸"
	# 新句切出首帧即轻吐第一颗起音粒子（若整句非空），让点击翻句与角色开口立刻呼应。
	if _total_chars > 0:
		_emit_sfx(voice_cue_for_entry(entry, false, _line_starts_with_sigh))
		_blip_cooldown = BLIP_MIN_INTERVAL
	line_changed.emit(index, entry)


func _process_voice_blips(from_idx: int, to_idx: int) -> void:
	if not sfx.is_valid() or _body_label == null:
		return
	var text := _body_label.text
	var entry: Dictionary = current_entry()
	var upper := mini(to_idx, text.length())
	for idx in range(maxi(0, from_idx), upper):
		var ch := text.substr(idx, 1)
		if PAUSE_GLYPHS.contains(ch):
			_blip_cooldown = maxf(_blip_cooldown, PUNCTUATION_PAUSE_INTERVAL)
			continue
		if SILENT_GLYPHS.contains(ch):
			continue
		_spoken_step_counter += 1
		if (_spoken_step_counter % BLIP_CHAR_STRIDE) != 0:
			continue
		if _blip_cooldown > 0.0:
			continue
		var near_tail := _line_is_question and (idx >= maxi(0, _total_chars - 7))
		var near_head := _line_starts_with_sigh and (_spoken_step_counter <= 4)
		_emit_sfx(voice_cue_for_entry(entry, near_tail, near_head))
		_blip_cooldown = BLIP_MIN_INTERVAL


static func voice_cue_for_entry(entry: Dictionary, is_question_tail: bool = false, is_sigh_head: bool = false) -> String:
	var speaker := _normalize_speaker_key(String(entry.get("speaker", "mika")))
	var mood := String(entry.get("mood", "normal"))
	var base := "voice_mika"
	match speaker:
		"mika":
			base = "voice_mika"
		"boss_v3_crystal":
			base = "voice_crystal"
		"boss_lilliput_spider":
			base = "voice_spider"
		"boss_v3_foreman":
			base = "voice_foreman"
		"boss_v3_poplar":
			base = "voice_poplar"
		"boss_v3_surgeon":
			base = "voice_surgeon"
		_:
			if mood == "alert":
				base = "voice_99_alert"
			elif mood == "warm":
				base = "voice_99_warm"
			elif speaker == "boss99_b":
				base = "voice_99b"
			else:
				base = "voice_99a"
	if base != "voice_99_alert":
		if is_question_tail:
			return base + "_q"
		if is_sigh_head:
			return base + "_low"
	return base


static func _normalize_speaker_key(raw: String) -> String:
	match raw:
		"crystal":
			return "boss_v3_crystal"
		"spider":
			return "boss_lilliput_spider"
		"foreman":
			return "boss_v3_foreman"
		"poplar":
			return "boss_v3_poplar"
		"surgeon":
			return "boss_v3_surgeon"
		"99", "boss99":
			return "boss99_a"
	return raw


func _emit_sfx(cue_name: String) -> void:
	if cue_name != "" and sfx.is_valid():
		sfx.call(cue_name)


func _apply_speaker_theme(speaker: String, speaker_title: String, mood: String) -> void:
	var is_mika := speaker == "mika"
	var is_alert := mood == "alert"
	if _paper != null:
		_paper.add_theme_stylebox_override("panel", _cream_style if is_mika else (_alert_style if is_alert else _dark_style))
	if _stitch != null:
		_stitch.stitch_color = ThemeType.COLOR_THREAD if is_mika else (ThemeType.COLOR_CORAL_LIGHT if is_alert else ThemeType.COLOR_THREAD_LIGHT)
		_stitch.queue_redraw()
	if _accent_bar != null:
		if is_mika:
			_accent_bar.color = ThemeType.COLOR_MINT
		elif is_alert:
			_accent_bar.color = ThemeType.COLOR_CORAL
		elif mood == "warm":
			_accent_bar.color = ThemeType.COLOR_GOLD
		else:
			_accent_bar.color = ThemeType.COLOR_MINT_LIGHT

	var badge_kind := "mint"
	if not is_mika:
		badge_kind = "coral" if is_alert else ("gold" if mood == "warm" else "ink")
	var badge_tex := ThemeType.TEX_BADGE_MINT
	match badge_kind:
		"coral":
			badge_tex = ThemeType.TEX_BADGE_CORAL
		"gold":
			badge_tex = ThemeType.TEX_BADGE_GOLD
		"ink":
			badge_tex = ThemeType.TEX_BADGE_INK
	if _speaker_badge != null:
		_speaker_badge.add_theme_stylebox_override("panel", ThemeType.panel_style(badge_tex, 12.0, 16.0))
	if _speaker_label != null:
		_speaker_label.text = speaker_title
		_speaker_label.add_theme_color_override("font_color",
			ThemeType.COLOR_INK if badge_kind in ["mint", "gold"] else ThemeType.COLOR_CREAM_LIGHT)

	if _body_label != null:
		_body_label.add_theme_font_override("font", _hand_font if is_mika else _system_font)
		_body_label.add_theme_color_override("font_color",
			ThemeType.COLOR_INK if is_mika else (Color("#ffd8de") if is_alert else ThemeType.COLOR_CREAM_LIGHT))
	if _step_label != null:
		_step_label.add_theme_color_override("font_color",
			ThemeType.COLOR_MUTED if is_mika else ThemeType.COLOR_MUTED_ON_DARK)
	if _prompt_label != null:
		var prompt_color := ThemeType.COLOR_MUTED if is_mika else ThemeType.COLOR_MINT_LIGHT
		if is_alert:
			prompt_color = ThemeType.COLOR_CORAL_LIGHT
		_prompt_label.add_theme_color_override("font_color", prompt_color)

	if _avatar_rect != null:
		_avatar_rect.texture = _portrait_for(speaker)
	if is_alert:
		_shake_amp = maxf(_shake_amp, 3.6)


func _portrait_for(speaker: String) -> Texture2D:
	var resolved := _normalize_speaker_key(speaker)
	if _portrait_cache.has(resolved):
		return _portrait_cache[resolved] as Texture2D
	var result: Texture2D = null
	if resolved == "mika":
		result = _load_portrait_file(MIKA_AVATAR_PATH)
	elif resolved == "boss99_b":
		result = _make_sheet_portrait(BOSS99_P2_SHEET_PATH, Rect2(72.0, 18.0, 176.0, 176.0))
	elif resolved == "boss99_a":
		result = _make_sheet_portrait(BOSS99_P1_SHEET_PATH, Rect2(72.0, 14.0, 176.0, 176.0))
	else:
		# 优先取 BattleEnemyRig2D 部件立绘，避免水晶/蛛卫等升级单位回显旧占位条带。
		var rig_path := EnemyRigType.portrait_path(resolved)
		if rig_path != "":
			result = _load_portrait_file(rig_path)
		if result == null:
			var candidate_paths: Array[String] = []
			var actor_sheet := String(ActorType.SHEET_PATHS.get(resolved, ""))
			if actor_sheet != "":
				candidate_paths.append(actor_sheet)
			candidate_paths.append("res://assets/art/cast/%s_sheet.png" % resolved)
			var cell := int(ActorType.CELL_SIZES.get(resolved, 256))
			var crop := Rect2(16.0, 8.0, 128.0, 128.0) if cell <= 160 else Rect2(32.0, 16.0, 192.0, 192.0)
			for path in candidate_paths:
				result = _make_sheet_portrait(path, crop)
				if result != null:
					break
		if result == null:
			result = _make_sheet_portrait(BOSS99_P1_SHEET_PATH, Rect2(72.0, 14.0, 176.0, 176.0))
	if result != null:
		_portrait_cache[resolved] = result
	return result


func _load_portrait_file(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var buf_img := Image.new()
			if buf_img.load_png_from_buffer(bytes) == OK and not buf_img.is_empty():
				return ImageTexture.create_from_image(buf_img)
		if not OS.has_feature("web"):
			var img := Image.load_from_file(ProjectSettings.globalize_path(path))
			if img != null and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null


func _make_sheet_portrait(sheet_path: String, region: Rect2) -> Texture2D:
	var tex := _load_portrait_file(sheet_path)
	if tex == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	var safe_w := minf(region.size.x, maxf(16.0, float(tex.get_width()) - region.position.x))
	var safe_h := minf(region.size.y, maxf(16.0, float(tex.get_height()) - region.position.y))
	atlas.region = Rect2(region.position.x, region.position.y, safe_w, safe_h)
	return atlas


func _layout_card() -> void:
	if _card_root == null:
		return
	var view := size
	if view.x <= 1.0 or view.y <= 1.0:
		view = get_viewport_rect().size
	if view.x <= 1.0:
		view = Vector2(1280.0, 720.0)
	var bar_w := clampf(view.x * 0.68, BAR_MIN_WIDTH, minf(BAR_MAX_WIDTH, view.x - 56.0))
	var bar_h := BAR_HEIGHT if view.y >= 820.0 else 156.0
	_card_root.size = Vector2(bar_w, bar_h)
	_base_card_pos = Vector2((view.x - bar_w) * 0.5, view.y - bar_h - BOTTOM_MARGIN)
	_card_root.position = _base_card_pos
