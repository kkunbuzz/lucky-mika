class_name MonsterCodexBlock
extends Control
## 伏特克斯反叛机器人编号图鉴（No.12 -> No.99，共 11 种主线登场型号）。
##
## 左侧为 4 列手帐贴纸网格，右侧为详细观测笔记卡（立绘直接裁取 BattleActor 正式条带首帧，
## 保持 TEXTURE_FILTER_NEAREST 锐利像素质感；99 号解锁后支持切换「陪护外壳 / 裂壳核心」双形态）。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const ActorType = preload("res://scripts/battle_actor.gd")
const EnemyRigType = preload("res://scripts/battle_enemy_rig.gd")

const ABILITY_LABELS := {
	"": "常规巡逻压制",
	"shield": "折射减伤护场",
	"lunge": "直线蓄力扑击",
	"summon": "产线增援呼叫",
	"barrage": "扇形弹幕封锁",
	"heal": "战场伴随修补",
}

const TIER_LABELS := {
	"minion": "量产型号",
	"mini_boss": "梦境守卫",
	"boss": "伏特克斯主脑",
}

const PORTRAIT_ALPHA_THRESHOLD := 0.05
const PORTRAIT_PAD_RATIO := 0.07

var _seen: Array[String] = []
var _selected_key := "enemy_scout"
var _boss99_alt_phase := false
var _cards: Dictionary = {}
var _portrait_cache: Dictionary = {}

var _grid: GridContainer = null
var _detail_badge_lbl: Label = null
var _detail_tier_lbl: Label = null
var _detail_portrait: TextureRect = null
var _detail_lock_lbl: Label = null
var _detail_name_lbl: Label = null
var _detail_stats_lbl: Label = null
var _detail_desc_lbl: Label = null
var _phase_toggle_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build()


func _build() -> void:
	var split := HBoxContainer.new()
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 14)
	add_child(split)

	_grid = GridContainer.new()
	_grid.name = "CodexGrid"
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.size_flags_stretch_ratio = 1.65
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 6)
	split.add_child(_grid)

	for key in RosterType.codex_keys():
		_grid.add_child(_build_sticker_card(key))

	var detail_card := PanelContainer.new()
	detail_card.name = "CodexDetailCard"
	detail_card.custom_minimum_size = Vector2(356.0, 0.0)
	detail_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_card.size_flags_stretch_ratio = 1.0
	detail_card.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM_BAND, 16.0, 24.0))
	split.add_child(detail_card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	detail_card.add_child(col)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	col.add_child(top_row)
	var num_badge := ThemeType.make_badge("No.12", "coral", ThemeType.FONT_CAPTION)
	_detail_badge_lbl = num_badge.get_child(0) as Label
	top_row.add_child(num_badge)
	_detail_tier_lbl = ThemeType.make_label("量产型号", ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	_detail_tier_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_detail_tier_lbl)

	var portrait_slot := PanelContainer.new()
	portrait_slot.name = "DetailPortraitSlot"
	portrait_slot.custom_minimum_size = Vector2(0.0, 178.0)
	var detail_slot_style := ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 10.0, 20.0)
	detail_slot_style.content_margin_top = 14.0
	detail_slot_style.content_margin_bottom = 14.0
	portrait_slot.add_theme_stylebox_override("panel", detail_slot_style)
	col.add_child(portrait_slot)

	_detail_portrait = TextureRect.new()
	_detail_portrait.name = "DetailPortrait"
	_detail_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_detail_portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_slot.add_child(_detail_portrait)

	_detail_lock_lbl = ThemeType.make_label("未 遭 遇", ThemeType.FONT_HEAD, ThemeType.COLOR_MUTED_ON_DARK)
	_detail_lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_lock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail_lock_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_detail_lock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_slot.add_child(_detail_lock_lbl)

	_detail_name_lbl = ThemeType.make_label("", ThemeType.FONT_HEAD, ThemeType.COLOR_INK)
	_detail_name_lbl.name = "DetailName"
	col.add_child(_detail_name_lbl)

	_detail_stats_lbl = ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_CORAL)
	_detail_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_detail_stats_lbl)

	var rule := HSeparator.new()
	col.add_child(rule)

	_detail_desc_lbl = ThemeType.make_label("", ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	_detail_desc_lbl.name = "DetailDesc"
	_detail_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_detail_desc_lbl)

	_phase_toggle_btn = ThemeType.make_button("切换形态：裂壳核心 ▸", "mint", ThemeType.FONT_CAPTION)
	_phase_toggle_btn.name = "PhaseToggleButton"
	_phase_toggle_btn.custom_minimum_size = Vector2(0.0, 42.0)
	_phase_toggle_btn.visible = false
	_phase_toggle_btn.pressed.connect(_on_toggle_boss99_phase)
	col.add_child(_phase_toggle_btn)

	_refresh_all()


func _build_sticker_card(enemy_key: String) -> PanelContainer:
	var info := RosterType.unit(enemy_key)
	var num := int(info.get("number", 0))
	var card := PanelContainer.new()
	card.name = "CodexCard_%s" % enemy_key
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 6.0, 16.0))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	card.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	var badge := ThemeType.make_badge("No.??", "disabled", ThemeType.FONT_CAPTION)
	var badge_lbl := badge.get_child(0) as Label
	head.add_child(badge)

	var slot := PanelContainer.new()
	slot.name = "ThumbSlot"
	slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slot.custom_minimum_size = Vector2(0.0, 50.0)
	var thumb_slot_style := ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 6.0, 14.0)
	thumb_slot_style.content_margin_top = 8.0
	thumb_slot_style.content_margin_bottom = 8.0
	slot.add_theme_stylebox_override("panel", thumb_slot_style)
	col.add_child(slot)

	var icon := TextureRect.new()
	icon.name = "SpriteThumb"
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = _portrait_texture(enemy_key, false)
	slot.add_child(icon)

	var lock_lbl := ThemeType.make_label("?", ThemeType.FONT_HEAD, ThemeType.COLOR_MUTED_ON_DARK)
	lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lock_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(lock_lbl)

	var name_lbl := ThemeType.make_label("", ThemeType.FONT_CAPTION, ThemeType.COLOR_INK)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(name_lbl)

	var btn := Button.new()
	btn.name = "SelectButton"
	btn.flat = true
	btn.text = ""
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn.add_theme_stylebox_override("focus", ThemeType.focus_ring())
	btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	btn.pressed.connect(func() -> void: select_entry(enemy_key))
	card.add_child(btn)

	_cards[enemy_key] = {
		"card": card,
		"badge": badge,
		"badge_label": badge_lbl,
		"num": num,
		"tier": String(info.get("tier", "minion")),
		"icon": icon,
		"lock": lock_lbl,
		"name": name_lbl,
		"button": btn,
	}
	return card


func set_seen(seen_keys: Array) -> void:
	_seen.clear()
	for k in seen_keys:
		var s := String(k)
		if RosterType.CODEX_KEYS.has(s) and not _seen.has(s):
			_seen.append(s)
	if not _seen.is_empty() and not _seen.has(_selected_key):
		_selected_key = _seen[0]
	if _grid != null:
		_refresh_all()


func seen_count() -> int:
	return _seen.size()


func is_seen(enemy_key: String) -> bool:
	return _seen.has(enemy_key)


func total_count() -> int:
	return RosterType.codex_count()


func select_entry(enemy_key: String) -> void:
	if not RosterType.CODEX_KEYS.has(enemy_key):
		return
	_selected_key = enemy_key
	_boss99_alt_phase = false
	_refresh_detail()
	_refresh_selection_highlight()


func _on_toggle_boss99_phase() -> void:
	_boss99_alt_phase = not _boss99_alt_phase
	_refresh_detail()


func _refresh_all() -> void:
	for key in RosterType.codex_keys():
		var info := RosterType.unit(key)
		var entry: Dictionary = _cards[key]
		var unlocked := _seen.has(key)
		var icon: TextureRect = entry["icon"]
		var lock_lbl: Label = entry["lock"]
		var name_lbl: Label = entry["name"]
		var badge: PanelContainer = entry["badge"]
		var badge_lbl: Label = entry["badge_label"]
		var num := int(entry["num"])
		var tier := String(entry["tier"])
		if unlocked:
			icon.modulate = Color.WHITE
			lock_lbl.visible = false
			if badge_lbl != null:
				badge_lbl.text = "No.%02d" % num
				badge_lbl.add_theme_color_override("font_color",
					ThemeType.COLOR_INK if num >= 99 else (ThemeType.COLOR_CREAM_LIGHT if tier != "minion" else ThemeType.COLOR_INK))
			if badge != null:
				var tone_kind := "gold" if num >= 99 else ("coral" if tier != "minion" else "mint")
				badge.add_theme_stylebox_override("panel", ThemeType.badge_style(tone_kind))
			name_lbl.text = String(info.get("name", key))
			name_lbl.add_theme_color_override("font_color", ThemeType.COLOR_INK)
		else:
			icon.modulate = Color(0.05, 0.08, 0.11, 0.85)
			lock_lbl.visible = true
			if badge_lbl != null:
				badge_lbl.text = "No.??"
				badge_lbl.add_theme_color_override("font_color", ThemeType.COLOR_DISABLED_INK)
			if badge != null:
				var locked_style := ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 14.0, 14.0, Color("#cfc6b4"))
				locked_style.content_margin_top = 4.0
				locked_style.content_margin_bottom = 4.0
				badge.add_theme_stylebox_override("panel", locked_style)
			name_lbl.text = "??? · 未遭遇目标"
			name_lbl.add_theme_color_override("font_color", ThemeType.COLOR_DISABLED_INK)
	_refresh_selection_highlight()
	_refresh_detail()


func _refresh_selection_highlight() -> void:
	for key in _cards.keys():
		var card: PanelContainer = _cards[key]["card"]
		var is_sel := String(key) == _selected_key
		var tint := Color(1.0, 0.98, 0.91, 1.0) if is_sel else Color.WHITE
		card.add_theme_stylebox_override("panel",
			ThemeType.panel_style(ThemeType.TEX_PANEL_CREAM if is_sel else ThemeType.TEX_SLOT_CREAM, 8.0, 18.0, tint))


func _refresh_detail() -> void:
	if _detail_name_lbl == null:
		return
	var info := RosterType.unit(_selected_key)
	var num := int(info.get("number", 0))
	var tier := String(info.get("tier", "minion"))
	var unlocked := _seen.has(_selected_key)

	if not unlocked:
		# 未遭遇目标严禁剧透 099 编号与“伏特克斯主脑”阶级标签。
		_detail_badge_lbl.text = "No.??"
		_detail_tier_lbl.text = "未知型号"
		_detail_portrait.texture = _portrait_texture(_selected_key, false)
		_detail_portrait.modulate = Color(0.04, 0.07, 0.10, 0.88)
		_detail_lock_lbl.visible = true
		_detail_name_lbl.text = "??? · 未遭遇目标"
		_detail_stats_lbl.text = "生命 ??   ·   攻击 ??   ·   特长 未知"
		_detail_desc_lbl.text = "在梦境关卡中遭遇或击败该型号机器人后，米卡会把它的结构速写与弱点贴进手帐。"
		_phase_toggle_btn.visible = false
		return

	_detail_badge_lbl.text = "No.%02d" % num
	_detail_tier_lbl.text = String(TIER_LABELS.get(tier, "量产型号"))
	_detail_portrait.texture = _portrait_texture(_selected_key, _boss99_alt_phase)
	_detail_portrait.modulate = Color.WHITE
	_detail_lock_lbl.visible = false

	var disp_name := String(info.get("name", _selected_key))
	var hp_text := "%d" % int(info.get("hp", 0))
	var atk_val := int(info.get("atk", 0))
	var ability_key := String(info.get("ability", ""))
	if _selected_key == "boss99":
		var phases: Array = info.get("phases", [])
		var p1_hp := int(info.get("hp", 680))
		var p2_hp := int((phases[1] as Dictionary).get("phase_hp", 880)) if phases.size() > 1 else 880
		hp_text = "%d / %d HP（双阶段）" % [p1_hp, p2_hp]
		if _boss99_alt_phase:
			disp_name = "99 号 · 裂壳核心"
			var p2_ov: Dictionary = (phases[1] as Dictionary).get("overrides", {}) if phases.size() > 1 else {}
			atk_val = int(p2_ov.get("atk", 12))
			ability_key = "barrage"
		else:
			disp_name = "99 号 · 陪护外壳"
			var p1_ov: Dictionary = (phases[0] as Dictionary).get("overrides", {}) if phases.size() > 0 else {}
			atk_val = int(p1_ov.get("atk", info.get("atk", 8)))
			ability_key = "summon"

	var specialty := String(ABILITY_LABELS.get(ability_key, "常规巡逻压制"))
	if _selected_key == "boss99":
		specialty = "扇形弹幕 / 激光横扫" if _boss99_alt_phase else "梦盒落雨 / 22:00 脉冲"
	elif _selected_key == "enemy_guard":
		specialty = "正面减伤护甲（绕背/重击破防）"
	elif _selected_key == "enemy_gunner":
		specialty = "远距定点射击"
	elif _selected_key == "enemy_mortar":
		specialty = "高抛曲射炸弹（带落地预警圈）"

	_detail_name_lbl.text = disp_name
	_detail_stats_lbl.text = "生命 %s   ·   攻击 %d   ·   特长：%s" % [hp_text, atk_val, specialty]
	_detail_desc_lbl.text = String(info.get("desc", ""))

	_phase_toggle_btn.visible = (_selected_key == "boss99")
	if _phase_toggle_btn.visible:
		_phase_toggle_btn.text = "切换形态：陪护外壳 ▸" if _boss99_alt_phase else "切换形态：裂壳核心 ▸"


func _portrait_texture(enemy_key: String, alt_phase: bool) -> Texture2D:
	var sheet_lookup := enemy_key
	if enemy_key == "boss99":
		sheet_lookup = "boss99_p2" if alt_phase else "boss99_p1"
	if _portrait_cache.has(sheet_lookup):
		return _portrait_cache[sheet_lookup] as Texture2D
	# 已升级 256px 部件动画（BattleEnemyRig2D）的非人形敌人优先展示新部件本体，避免图鉴回显旧条带。
	var rig_path := EnemyRigType.portrait_path(sheet_lookup)
	if rig_path != "":
		var rig_tex := _load_portrait_file(rig_path)
		if rig_tex != null:
			var cropped_rig := _crop_portrait_texture(rig_tex, false)
			_portrait_cache[sheet_lookup] = cropped_rig
			return cropped_rig
	var path := String(ActorType.SHEET_PATHS.get(sheet_lookup, ""))
	if path == "":
		return null
	var sheet := _load_portrait_file(path)
	if sheet == null:
		return null
	var cropped := _crop_portrait_texture(sheet, true)
	_portrait_cache[sheet_lookup] = cropped
	return cropped


static func _crop_portrait_texture(tex: Texture2D, first_frame_only: bool) -> Texture2D:
	if tex == null:
		return null
	var src_img := tex.get_image()
	if src_img == null or src_img.is_empty():
		return tex
	if src_img.is_compressed():
		src_img.decompress()
	if src_img.get_format() != Image.FORMAT_RGBA8:
		src_img.convert(Image.FORMAT_RGBA8)
	var frame_img := src_img
	if first_frame_only:
		var cell := maxi(16, src_img.get_height())
		var frame_w := mini(cell, src_img.get_width())
		frame_img = src_img.get_region(Rect2i(0, 0, frame_w, cell))
	var bbox := _compute_alpha_bbox(frame_img, PORTRAIT_ALPHA_THRESHOLD)
	var pad_x := maxi(2, int(round(float(bbox.size.x) * PORTRAIT_PAD_RATIO)))
	var pad_y := maxi(2, int(round(float(bbox.size.y) * PORTRAIT_PAD_RATIO)))
	var out_w := bbox.size.x + pad_x * 2
	var out_h := bbox.size.y + pad_y * 2
	var out_img := Image.create(out_w, out_h, false, Image.FORMAT_RGBA8)
	out_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	out_img.blit_rect(frame_img, bbox, Vector2i(pad_x, pad_y))
	return ImageTexture.create_from_image(out_img)


static func _compute_alpha_bbox(img: Image, alpha_threshold: float) -> Rect2i:
	var w := img.get_width()
	var h := img.get_height()
	if w <= 0 or h <= 0:
		return Rect2i(0, 0, maxi(1, w), maxi(1, h))
	var min_y := -1
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > alpha_threshold:
				min_y = y
				break
		if min_y != -1:
			break
	if min_y == -1:
		return Rect2i(0, 0, w, h)
	var max_y := min_y
	for y in range(h - 1, min_y - 1, -1):
		var found := false
		for x in range(w):
			if img.get_pixel(x, y).a > alpha_threshold:
				max_y = y
				found = true
				break
		if found:
			break
	var min_x := w - 1
	for x in range(w):
		var found := false
		for y in range(min_y, max_y + 1):
			if img.get_pixel(x, y).a > alpha_threshold:
				min_x = x
				found = true
				break
		if found:
			break
	var max_x := min_x
	for x in range(w - 1, min_x - 1, -1):
		var found := false
		for y in range(min_y, max_y + 1):
			if img.get_pixel(x, y).a > alpha_threshold:
				max_x = x
				found = true
				break
		if found:
			break
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func _load_portrait_file(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	if FileAccess.file_exists(path):
		# Web 导出包内立绘位于 .pck 虚拟文件系统，优先走字节流解码再兜底桌面路径。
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
