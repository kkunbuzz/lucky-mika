class_name LuckyLevelSelect
extends Control
## 选关（docs/026 §2）。
#
# 10 关横排卡片。不做"关卡地图"——一关只有 3 波，地图叙事撑不起来，
# 卡片条更直接（docs/025 §2）。

signal level_chosen(level_index: int)
signal back_pressed()
## 全关预览模式开关：开启时 10 关临时全可选，不写通关进度。
signal preview_mode_changed(enabled: bool)
## 书桌手帐里的剧情收集册入口（通关后回看关前剧情）。
signal collection_pressed()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const StitchType = preload("res://scripts/ui/journal_stitch_overlay.gd")
const TapeType = preload("res://scripts/ui/journal_tape.gd")
const StoryType = preload("res://scripts/story_library.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const BattleRankType = preload("res://scripts/battle_rank.gd")
const ResultsPanelType = preload("res://scripts/ui/results_panel.gd")

const CARD_MIN := Vector2(236.0, 266.0)
const LOCKED_MASK_ALPHA := 0.60
const LOCKED_SEAL_FILL := Color("#2c4a5e")
const LOCKED_SEAL_RIM := Color("#9bb8c4")

var _grid: GridContainer = null
var _cards: Array[PanelContainer] = []
var _level_count := 10
var _unlocked_count := 1
var _cleared: Array = []
var _level_ranks: Dictionary = {}
var _progress_label: Label = null
var _preview_button: Button = null
var _preview_mode := false
var _hover_card: PanelContainer = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	theme = ThemeType.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shell := Control.new()
	shell.name = "ChapterIndexSheet"
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.offset_left = 42.0
	shell.offset_top = 30.0
	shell.offset_right = -42.0
	shell.offset_bottom = -30.0
	add_child(shell)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM, 24.0))
	shell.add_child(panel)

	var stitch := StitchType.new()
	stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stitch.stitch_color = ThemeType.COLOR_THREAD
	stitch.inset = 15.0
	stitch.corner_radius = 28.0
	stitch.dash_length = 13.0
	stitch.gap_length = 8.0
	stitch.stitch_width = 2.4
	shell.add_child(stitch)
	var left_tape := TapeType.new()
	left_tape.position = Vector2(-18.0, -18.0)
	left_tape.size = Vector2(168.0, 44.0)
	left_tape.rotation_degrees = -13.0
	shell.add_child(left_tape)
	var right_tape := TapeType.new()
	right_tape.anchor_left = 1.0
	right_tape.anchor_right = 1.0
	right_tape.offset_left = -156.0
	right_tape.offset_top = -14.0
	right_tape.offset_right = 0.0
	right_tape.offset_bottom = 30.0
	right_tape.rotation_degrees = 9.0
	shell.add_child(right_tape)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	column.add_child(header)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(ThemeType.make_label("CHAPTER INDEX  ·  梦境手帐",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))
	titles.add_child(ThemeType.make_label("选择关卡", ThemeType.FONT_TITLE,
		ThemeType.COLOR_INK))
	titles.add_child(ThemeType.make_label("十页梦境，按顺序翻过去；通关后再回来补打。",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))
	_preview_button = ThemeType.make_button("全关预览", "gold", ThemeType.FONT_BODY)
	_preview_button.custom_minimum_size = Vector2(150.0, 54.0)
	_preview_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_preview_button.pressed.connect(_toggle_preview_mode)
	header.add_child(_preview_button)
	var collection_button := ThemeType.make_button("剧情收集册", "cream", ThemeType.FONT_BODY)
	collection_button.custom_minimum_size = Vector2(168.0, 54.0)
	collection_button.size_flags_vertical = Control.SIZE_SHRINK_END
	collection_button.pressed.connect(func() -> void: collection_pressed.emit())
	header.add_child(collection_button)
	var back_button := ThemeType.make_button("返回", "cream", ThemeType.FONT_BODY)
	back_button.custom_minimum_size = Vector2(142.0, 54.0)
	back_button.size_flags_vertical = Control.SIZE_SHRINK_END
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	header.add_child(back_button)

	var progress_panel := PanelContainer.new()
	progress_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 9.0, 24.0))
	column.add_child(progress_panel)
	var progress_row := HBoxContainer.new()
	progress_row.add_theme_constant_override("separation", 10)
	progress_panel.add_child(progress_row)
	_progress_label = ThemeType.make_label("", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CREAM_LIGHT)
	_progress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	progress_row.add_child(_progress_label)
	var hint := ThemeType.make_label("方向键选择 · Enter 翻开 · Esc 返回",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED_ON_DARK)
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	progress_row.add_child(hint)

	_grid = GridContainer.new()
	_grid.name = "ChapterGrid"
	_grid.columns = 5
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	column.add_child(_grid)
	_build_cards()


func _build_cards() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_cards.clear()
	for index in range(1, _level_count + 1):
		var card := _build_card(index)
		_grid.add_child(card)
		_cards.append(card)


func _build_card(level_index: int) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_MIN
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _card_panel_style(false))
	card.clip_contents = true

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)

	var thumb_slot := PanelContainer.new()
	thumb_slot.name = "ThumbSlot"
	thumb_slot.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 5.0, 18.0))
	thumb_slot.custom_minimum_size = Vector2(0.0, 140.0)
	thumb_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumb_slot.size_flags_stretch_ratio = 3.6
	column.add_child(thumb_slot)
	var thumb := TextureRect.new()
	thumb.name = "ThumbImage"
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var thumb_path := StoryType.image_path_for_level(level_index)
	if ResourceLoader.exists(thumb_path):
		thumb.texture = load(thumb_path) as Texture2D
	thumb_slot.add_child(thumb)
	# 通关火漆评级徽章（S / A / B / C）：贴在章节封面右上角，不改变卡片尺寸。
	var rank_overlay := Control.new()
	rank_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rank_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_slot.add_child(rank_overlay)
	var rank_badge := ThemeType.make_badge("S", "gold", ThemeType.FONT_CAPTION)
	rank_badge.name = "RankMedal"
	rank_badge.anchor_left = 1.0
	rank_badge.anchor_right = 1.0
	rank_badge.anchor_top = 0.0
	rank_badge.anchor_bottom = 0.0
	rank_badge.offset_left = -46.0
	rank_badge.offset_right = -6.0
	rank_badge.offset_top = 6.0
	rank_badge.offset_bottom = 42.0
	rank_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rank_badge.visible = false
	rank_overlay.add_child(rank_badge)

	# 未解锁遮罩：奶油纸半透覆盖插画区，中央盖深墨蓝火漆锁章，不灰化整张卡。
	var locked_mask := ColorRect.new()
	locked_mask.name = "LockedMask"
	locked_mask.color = Color(ThemeType.COLOR_CREAM.r, ThemeType.COLOR_CREAM.g,
		ThemeType.COLOR_CREAM.b, LOCKED_MASK_ALPHA)
	locked_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	locked_mask.visible = false
	thumb_slot.add_child(locked_mask)
	var locked_seal: Control = ResultsPanelType._WaxSealNode.new()
	locked_seal.name = "LockedSeal"
	locked_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	locked_seal.rotation_degrees = -8.0
	locked_seal.configure(LOCKED_SEAL_FILL, LOCKED_SEAL_RIM)
	locked_seal.visible = false
	locked_mask.add_child(locked_seal)
	var lock_label := ThemeType.make_label("锁", ThemeType.FONT_HEAD, Color("#fff8e8"))
	lock_label.name = "LockedSealLabel"
	lock_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	locked_seal.add_child(lock_label)
	var sync_seal := func() -> void:
		_layout_locked_seal(card, thumb_slot, locked_seal)
	thumb_slot.resized.connect(sync_seal)
	card.resized.connect(sync_seal)
	_layout_locked_seal(card, thumb_slot, locked_seal)

	var footer := VBoxContainer.new()
	footer.name = "CardFooter"
	footer.add_theme_constant_override("separation", 3)
	footer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	footer.size_flags_stretch_ratio = 1.0
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(footer)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 7)
	footer.add_child(title_row)
	var level_badge := ThemeType.make_badge("%02d" % level_index, "coral",
		ThemeType.FONT_CAPTION)
	level_badge.custom_minimum_size = Vector2(46.0, 0.0)
	level_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(level_badge)
	var chapter_label := ThemeType.make_label(StoryType.level_title(level_index),
		ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	chapter_label.name = "ChapterTitle"
	chapter_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chapter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chapter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chapter_label.max_lines_visible = 2
	chapter_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chapter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(chapter_label)

	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 6)
	footer.add_child(status_row)
	var status := ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	status.name = "Status"
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(status)
	var open_label := ThemeType.make_label("翻开 →", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL)
	open_label.name = "OpenHint"
	open_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	open_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(open_label)

	var hit := Button.new()
	hit.name = "CardButton"
	hit.flat = true
	hit.text = ""
	hit.focus_mode = Control.FOCUS_ALL
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.add_theme_stylebox_override("focus", ThemeType.focus_ring())
	hit.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	hit.pressed.connect(func() -> void: level_chosen.emit(level_index))
	hit.focus_entered.connect(func() -> void: _set_card_state(card, "focus"))
	hit.focus_exited.connect(func() -> void:
		_set_card_state(card, "hover" if card == _hover_card else "normal")
	)
	hit.mouse_entered.connect(func() -> void:
		_hover_card = card
		if not hit.has_focus():
			_set_card_state(card, "hover")
	)
	hit.mouse_exited.connect(func() -> void:
		if _hover_card == card:
			_hover_card = null
		if not hit.has_focus():
			_set_card_state(card, "normal")
	)
	hit.button_down.connect(func() -> void:
		if not hit.disabled:
			card.scale = Vector2(0.985, 0.985)
	)
	hit.button_up.connect(func() -> void: card.scale = Vector2.ONE)
	card.add_child(hit)

	card.set_meta("level_index", level_index)
	return card


func _layout_locked_seal(card: PanelContainer, thumb_slot: PanelContainer,
		locked_seal: Control) -> void:
	if card == null or thumb_slot == null or locked_seal == null:
		return
	var card_w := card.size.x if card.size.x > 0.0 else CARD_MIN.x
	var slot_h := thumb_slot.size.y if thumb_slot.size.y > 0.0 else 180.0
	var seal_d := clampf(card_w * 0.30, 74.0, 140.0)
	seal_d = minf(seal_d, maxf(74.0, slot_h * 0.72))
	var half := seal_d * 0.5
	locked_seal.anchor_left = 0.5
	locked_seal.anchor_right = 0.5
	locked_seal.anchor_top = 0.5
	locked_seal.anchor_bottom = 0.5
	locked_seal.offset_left = -half
	locked_seal.offset_right = half
	locked_seal.offset_top = -half
	locked_seal.offset_bottom = half
	locked_seal.pivot_offset = Vector2(half, half)


func _card_panel_style(active: bool, disabled: bool = false) -> StyleBoxTexture:
	if disabled:
		return ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 7.0, 24.0,
			Color.WHITE)
	return ThemeType.panel_style(
		ThemeType.TEX_CARD_RARE if active else ThemeType.TEX_CARD_COMMON,
		7.0, 38.0
	)


func _set_card_state(card: PanelContainer, state: String) -> void:
	var disabled := not bool(card.get_meta("is_unlocked", true))
	card.add_theme_stylebox_override("panel",
		_card_panel_style(state == "focus", disabled))
	card.modulate = Color(1.03, 1.02, 0.98, 1.0) if (state == "hover" and not disabled) else Color.WHITE


## 设置关卡状态。unlocked_count = 可选关卡数；cleared = 已通关关卡号；level_ranks = 各关最佳火漆评级。
func set_progress(unlocked_count: int, cleared: Array, level_ranks: Dictionary = {}) -> void:
	_level_count = 10
	_unlocked_count = clampi(unlocked_count, 1, _level_count)
	_cleared = cleared.duplicate()
	_level_ranks = level_ranks.duplicate(true)
	_apply_progress()


## 全关预览：临时把 10 张卡全部解锁；退出预览立即恢复真实解锁状态。
func set_preview_mode(enabled: bool) -> void:
	if _preview_mode == enabled:
		return
	_preview_mode = enabled
	_apply_progress()
	preview_mode_changed.emit(enabled)


func is_preview_mode() -> bool:
	return _preview_mode


func _toggle_preview_mode() -> void:
	set_preview_mode(not _preview_mode)


func _apply_progress() -> void:
	for index in range(_cards.size()):
		var card := _cards[index]
		var level_index := index + 1
		var status: Label = card.find_child("Status", true, false) as Label
		if status == null:
			continue
		var unlocked := _preview_mode or level_index <= _unlocked_count
		var is_cleared := _cleared.has(level_index)
		card.set_meta("is_unlocked", unlocked)
		card.set_meta("is_cleared", is_cleared)
		if _preview_mode:
			status.text = "已通关" if is_cleared else "预览可用"
			status.add_theme_color_override("font_color",
				ThemeType.COLOR_MOSS if is_cleared else ThemeType.COLOR_GOLD)
		elif is_cleared:
			status.text = "已通关"
			status.add_theme_color_override("font_color", ThemeType.COLOR_MOSS)
		elif unlocked:
			status.text = "可挑战"
			status.add_theme_color_override("font_color", ThemeType.COLOR_CORAL)
		else:
			status.text = "未解锁"
			status.add_theme_color_override("font_color", ThemeType.COLOR_MUTED)
		var hit := card.find_child("CardButton", true, false) as Button
		if hit != null:
			hit.disabled = not unlocked
			hit.focus_mode = Control.FOCUS_ALL if unlocked else Control.FOCUS_NONE
		var open_hint := card.find_child("OpenHint", true, false) as Label
		if open_hint != null:
			open_hint.visible = unlocked
			open_hint.text = "预览 →" if _preview_mode else "翻开 →"
		var locked_mask := card.find_child("LockedMask", true, false) as ColorRect
		if locked_mask != null:
			locked_mask.visible = not unlocked
		var locked_seal := card.find_child("LockedSeal", true, false) as Control
		if locked_seal != null:
			locked_seal.visible = not unlocked
		var rank_medal := card.find_child("RankMedal", true, false) as PanelContainer
		if rank_medal != null:
			var best_rank := String(_level_ranks.get(str(level_index), "")).to_upper()
			rank_medal.visible = is_cleared and best_rank != ""
			if rank_medal.visible:
				var meta := BattleRankType.meta_for(best_rank)
				rank_medal.add_theme_stylebox_override("panel",
					ThemeType.badge_style(String(meta.get("badge", "gold"))))
				var r_lbl := rank_medal.get_child(0) as Label
				if r_lbl != null:
					r_lbl.text = best_rank
		_set_card_state(card, "normal")
	if _preview_button != null:
		_preview_button.text = "退出预览" if _preview_mode else "全关预览"
		# 首轮未通关前隐藏开发向预览入口，保持选关页精品观感；通关第 10 关、已开预览或在设置开启后可见。
		_preview_button.visible = _preview_mode or _cleared.has(_level_count) or SettingsType.show_preview_shortcut()
	if _progress_label != null:
		if _preview_mode:
			_progress_label.text = "预览模式 · 全关可选（不写进度）"
		else:
			_progress_label.text = "已通关 %d / %d 页 · 已解锁第 %d 关" % [
				_cleared.size(), _level_count, _unlocked_count
			]


## 进入选关时把焦点放到当前最新解锁的一关；键盘/手柄可直接左右选择。
func focus_default() -> void:
	if _cards.is_empty():
		return
	var index := clampi(_unlocked_count - 1, 0, _cards.size() - 1)
	if _preview_mode:
		index = _cards.size() - 1
	var hit := _cards[index].find_child("CardButton", true, false) as Button
	if hit != null and not hit.disabled:
		hit.grab_focus()


## 手柄 B = 返回。键盘 Esc 由 main_v2 统一处理。
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if pad.pressed and pad.button_index == JOY_BUTTON_B:
			back_pressed.emit()
			get_viewport().set_input_as_handled()
