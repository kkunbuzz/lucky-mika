class_name LuckyStoryCollectionPanel
extends Control
## 剧情收集册：通关后可在家中书桌（手帐）里回看已解锁的十页关前剧情。
##
## 未收集的剧情显示锁定占位；已收集的点击后通过 story_chosen 交给主流程，
## 复用现有 story_panel 播放，不另造一套阅读 UI。

signal story_chosen(story_id: String)
signal closed()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const LibraryType = preload("res://scripts/story_library.gd")
const CodexBlockType = preload("res://scripts/ui/monster_codex_block.gd")

const LEVEL_COUNT := 10
const TAB_STORY := "story"
const TAB_CODEX := "codex"
const CARD_MIN := Vector2(196.0, 224.0)

var _grid: GridContainer = null
var _codex_block: CodexBlockType = null
var _title_label: Label = null
var _hint_label: Label = null
var _tab_story_btn: Button = null
var _tab_codex_btn: Button = null
var _close_button: Button = null
var _active_tab := TAB_STORY
var _progress_label: Label = null
var _progress_badge_label: Label = null
var _cards: Dictionary = {}
var _seen: Array[String] = []
var _story_collected_count := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _build() -> void:
	theme = ThemeType.build_theme()
	add_child(ThemeType.make_dim(0.74))

	var sheet := ThemeType.make_sheet(Vector2(1180.0, 720.0), 30.0)
	add_child(sheet["shell"])
	var content: VBoxContainer = sheet["content"]

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	content.add_child(header)
	var title_block := VBoxContainer.new()
	title_block.add_theme_constant_override("separation", 1)
	title_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_block)
	title_block.add_child(ThemeType.make_label("FIELD ALBUM  ·  手帐收集册",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))
	_title_label = ThemeType.make_label("手帐里的十页梦", ThemeType.FONT_TITLE,
		ThemeType.COLOR_INK)
	title_block.add_child(_title_label)
	_progress_label = ThemeType.make_label("已收集 0 / %d 页" % LEVEL_COUNT,
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_progress_label.name = "ProgressLabel"
	title_block.add_child(_progress_label)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	tab_row.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(tab_row)
	_tab_story_btn = ThemeType.make_button("梦境手帐", "mint", ThemeType.FONT_BODY)
	_tab_story_btn.name = "TabStoryButton"
	_tab_story_btn.custom_minimum_size = Vector2(136.0, 48.0)
	_tab_story_btn.pressed.connect(func() -> void: switch_tab(TAB_STORY))
	tab_row.add_child(_tab_story_btn)
	_tab_codex_btn = ThemeType.make_button("编号图鉴", "cream", ThemeType.FONT_BODY)
	_tab_codex_btn.name = "TabCodexButton"
	_tab_codex_btn.custom_minimum_size = Vector2(136.0, 48.0)
	_tab_codex_btn.pressed.connect(func() -> void: switch_tab(TAB_CODEX))
	tab_row.add_child(_tab_codex_btn)

	var progress_badge := ThemeType.make_badge("0 / %d" % LEVEL_COUNT, "mint",
		ThemeType.FONT_CAPTION)
	progress_badge.name = "ProgressBadge"
	progress_badge.size_flags_vertical = Control.SIZE_SHRINK_END
	_progress_badge_label = progress_badge.get_child(0) as Label
	header.add_child(progress_badge)
	_close_button = ThemeType.make_button("合上册子", "cream", ThemeType.FONT_BODY)
	_close_button.custom_minimum_size = Vector2(148.0, 50.0)
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_close_button.pressed.connect(func() -> void: closed.emit())
	header.add_child(_close_button)

	_grid = GridContainer.new()
	_grid.name = "StoryGrid"
	_grid.columns = 5
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	content.add_child(_grid)
	for level_index in range(1, LEVEL_COUNT + 1):
		_grid.add_child(_build_card(level_index))

	_codex_block = CodexBlockType.new()
	_codex_block.name = "MonsterCodexBlock"
	_codex_block.visible = false
	content.add_child(_codex_block)

	_hint_label = ThemeType.make_label("点击已收集的剧情页重读 · 顶部可切换「编号图鉴」 · Esc 合上册子",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_hint_label)

	_refresh_cards()


func focus_first() -> void:
	if not is_inside_tree():
		return
	if _active_tab == TAB_STORY:
		for level_index in range(1, LEVEL_COUNT + 1):
			var info: Dictionary = _cards.get(level_index, {})
			var btn := info.get("button") as Button
			if btn != null and not btn.disabled and btn.is_visible_in_tree():
				btn.grab_focus()
				return
	if _tab_story_btn != null and _tab_story_btn.is_visible_in_tree():
		_tab_story_btn.grab_focus()
	elif _close_button != null and _close_button.is_visible_in_tree():
		_close_button.grab_focus()


func _build_card(level_index: int) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "StoryCard_%d" % level_index
	card.custom_minimum_size = CARD_MIN
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM_BAND, 12.0, 22.0))
	card.clip_contents = true

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	card.add_child(column)

	var thumb_slot := PanelContainer.new()
	thumb_slot.name = "ThumbSlot"
	thumb_slot.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 5.0, 18.0))
	thumb_slot.custom_minimum_size = Vector2(0.0, 118.0)
	thumb_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumb_slot.size_flags_stretch_ratio = 2.2
	column.add_child(thumb_slot)
	var thumb := TextureRect.new()
	thumb.name = "Thumb"
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_slot.add_child(thumb)
	var lock_label := ThemeType.make_label("? ? ?", ThemeType.FONT_TITLE,
		ThemeType.COLOR_MUTED_ON_DARK)
	lock_label.name = "LockLabel"
	lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lock_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_slot.add_child(lock_label)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 7)
	column.add_child(title_row)
	var level_badge := ThemeType.make_badge("%02d" % level_index, "coral",
		ThemeType.FONT_CAPTION)
	level_badge.custom_minimum_size = Vector2(46.0, 0.0)
	level_badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	title_row.add_child(level_badge)
	var chapter_label := ThemeType.make_label("", ThemeType.FONT_BODY,
		ThemeType.COLOR_INK)
	chapter_label.name = "ChapterTitle"
	chapter_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chapter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chapter_label.max_lines_visible = 2
	chapter_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chapter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(chapter_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)

	var status := ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	status.name = "Status"
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(status)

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
	var story_id := LibraryType.story_id_for_level(level_index)
	hit.pressed.connect(func() -> void: story_chosen.emit(story_id))
	card.add_child(hit)

	_cards[level_index] = {"card": card, "thumb": thumb, "lock": lock_label,
		"title": chapter_label, "status": status, "button": hit}
	return card


## 用存档里的 codex_seen 刷新伏特克斯编号图鉴。
func set_codex_seen(seen_keys: Array) -> void:
	if _codex_block != null:
		_codex_block.set_seen(seen_keys)
	_sync_header_for_tab()


func switch_tab(tab_id: String) -> void:
	_active_tab = TAB_CODEX if tab_id == TAB_CODEX else TAB_STORY
	if _grid != null:
		_grid.visible = (_active_tab == TAB_STORY)
	if _codex_block != null:
		_codex_block.visible = (_active_tab == TAB_CODEX)
	if _tab_story_btn != null:
		_apply_tab_button_tone(_tab_story_btn, "mint" if _active_tab == TAB_STORY else "cream")
	if _tab_codex_btn != null:
		_apply_tab_button_tone(_tab_codex_btn, "mint" if _active_tab == TAB_CODEX else "cream")
	_sync_header_for_tab()


static func _apply_tab_button_tone(btn: Button, tone: String) -> void:
	btn.add_theme_stylebox_override("normal", ThemeType.button_style(tone, 14.0))
	btn.add_theme_stylebox_override("hover", ThemeType.button_style(tone, 14.0, Color("#fffdf7")))
	btn.add_theme_stylebox_override("pressed", ThemeType.button_style(tone, 14.0, Color("#e8dcc9")))


func active_tab() -> String:
	return _active_tab


func _sync_header_for_tab() -> void:
	if _active_tab == TAB_CODEX and _codex_block != null:
		var c_seen := _codex_block.seen_count()
		var c_total := _codex_block.total_count()
		if _title_label != null:
			_title_label.text = "伏特克斯编号图鉴"
		if _progress_label != null:
			_progress_label.text = "已记录 %d / %d 种型号" % [c_seen, c_total]
		if _progress_badge_label != null:
			_progress_badge_label.text = "%d / %d" % [c_seen, c_total]
		if _hint_label != null:
			if _codex_block.is_seen("boss99"):
				_hint_label.text = "点击编号贴纸查看机械特征与应对提示 · 99 号支持切换双形态 · Esc 合上册子"
			else:
				_hint_label.text = "点击编号贴纸查看机械特征与应对提示 · Esc 合上册子"
	else:
		if _title_label != null:
			_title_label.text = "手帐里的十页梦"
		if _progress_label != null:
			_progress_label.text = "已收集 %d / %d 页" % [_story_collected_count, LEVEL_COUNT]
		if _progress_badge_label != null:
			_progress_badge_label.text = "%d / %d" % [_story_collected_count, LEVEL_COUNT]
		if _hint_label != null:
			_hint_label.text = "点击已收集的剧情页重读 · 顶部可切换「编号图鉴」 · Esc 合上册子"
## 用存档里的 story_seen 刷新锁定/可重读状态。
func set_seen(seen: Array) -> void:
	_seen.clear()
	for story_id in seen:
		_seen.append(String(story_id))
	if _grid == null:
		return
	_refresh_cards()


func _refresh_cards() -> void:
	var collected := 0
	for level_index in range(1, LEVEL_COUNT + 1):
		var story_id := LibraryType.story_id_for_level(level_index)
		var unlocked := _seen.has(story_id)
		if unlocked:
			collected += 1
		var entry: Dictionary = _cards[level_index]
		var thumb: TextureRect = entry["thumb"]
		var lock_label: Label = entry["lock"]
		var title_label: Label = entry["title"]
		var status_label: Label = entry["status"]
		var hit: Button = entry["button"]
		hit.disabled = not unlocked
		if unlocked:
			var image_path := LibraryType.image_path_for_level(level_index)
			if ResourceLoader.exists(image_path):
				thumb.texture = load(image_path) as Texture2D
			lock_label.visible = false
			title_label.text = LibraryType.level_title(level_index)
			title_label.add_theme_color_override("font_color", ThemeType.COLOR_INK)
			status_label.text = "已收集 · 点击重读"
			status_label.add_theme_color_override("font_color", ThemeType.COLOR_CORAL)
		else:
			thumb.texture = null
			lock_label.visible = true
			title_label.text = "未收集的梦"
			title_label.add_theme_color_override("font_color", ThemeType.COLOR_DISABLED_INK)
			status_label.text = "第 %d 关前解锁" % level_index
			status_label.add_theme_color_override("font_color", ThemeType.COLOR_DISABLED)
	_story_collected_count = collected
	_sync_header_for_tab()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if pad.pressed:
			if pad.button_index == JOY_BUTTON_LEFT_SHOULDER:
				switch_tab(TAB_STORY)
				get_viewport().set_input_as_handled()
				return
			elif pad.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				switch_tab(TAB_CODEX)
				get_viewport().set_input_as_handled()
				return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			closed.emit()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()
