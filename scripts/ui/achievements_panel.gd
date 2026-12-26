class_name LuckyAchievementsPanel
extends Control
## 成就面板（12 枚印章三栏排版：战斗 / 收集 / 挑战）。
##
## 尺寸控制在 1320×748，确保 75% / 100% / 125%（1536×864）三档 UI 缩放均完整落在画布内且零文字裁切。

signal closed()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const AchievementsType = preload("res://scripts/achievements.gd")

const GROUPS := [
	{"id": "combat", "name": "战斗", "badge": "mint", "items": ["first_clear", "combo_30", "lucky_80", "allies_ready"]},
	{"id": "collection", "name": "收集", "badge": "gold", "items": ["untouched", "trait_collector", "codex_observer", "training_master"]},
	{"id": "challenge", "name": "挑战", "badge": "coral", "items": ["hard_clear", "swift", "clockwork_border", "dawn_0612"]},
]

const ICON_PATHS := {
	"first_clear": "res://assets/art/ui_journal_v4/shop/trait_melee_damage.png",
	"combo_30": "res://assets/art/ui_journal_v4/shop/trait_combo_surge.png",
	"lucky_80": "res://assets/art/ui_journal_v4/shop/trait_lucky_six.png",
	"allies_ready": "res://assets/art/ui_journal_v4/shop/trait_pet_bond.png",
	"untouched": "res://assets/art/ui_journal_v4/shop/trait_armor_plating.png",
	"trait_collector": "res://assets/art/ui_journal_v4/shop/trait_lucky_hand.png",
	"codex_observer": "res://assets/art/home/home_prop_journal_desk.png",
	"training_master": "res://assets/art/home/home_prop_training_dummy.png",
	"hard_clear": "res://assets/art/ui_journal_v4/shop/trait_heavy_damage.png",
	"swift": "res://assets/art/ui_journal_v4/shop/trait_move_speed.png",
	"clockwork_border": "res://assets/art/ui_journal_v4/shop/trait_air_mastery.png",
	"dawn_0612": "res://assets/art/ui_journal_v4/shop/trait_charge_power.png",
}

const SILHOUETTE_ALPHA_SCALE := 0.55
const ICON_SLOT_SIZE := Vector2(38.0, 38.0)

static var _color_icon_cache: Dictionary = {}
static var _silhouette_cache: Dictionary = {}
static var _silhouette_build_counts: Dictionary = {}

var _list: VBoxContainer = null
var _progress_label: Label = null
var _progress_badge: PanelContainer = null
var _close_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _build() -> void:
	theme = ThemeType.build_theme()
	add_child(ThemeType.make_dim(0.74))

	var total := AchievementsType.count()
	var sheet := ThemeType.make_sheet(Vector2(1320.0, 748.0), 24.0)
	var shell: Control = sheet["shell"]
	add_child(shell)
	var content: VBoxContainer = sheet["content"]
	content.add_theme_constant_override("separation", 10)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	content.add_child(header)
	var title_block := VBoxContainer.new()
	title_block.add_theme_constant_override("separation", 1)
	title_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_block)
	title_block.add_child(ThemeType.make_label("STAMP ALBUM  ·  冒险手帐",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))
	title_block.add_child(ThemeType.make_label("成 就 印 章", ThemeType.FONT_TITLE,
		ThemeType.COLOR_INK))
	_progress_label = ThemeType.make_label("已收集 0 / %d 枚印章" % total,
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	title_block.add_child(_progress_label)
	_progress_badge = ThemeType.make_badge("0 / %d" % total, "gold", ThemeType.FONT_CAPTION)
	_progress_badge.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(_progress_badge)
	_close_button = ThemeType.make_button("关闭", "cream", ThemeType.FONT_BODY)
	_close_button.custom_minimum_size = Vector2(132.0, 50.0)
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_close_button.pressed.connect(func() -> void: closed.emit())
	header.add_child(_close_button)

	_list = VBoxContainer.new()
	_list.name = "List"
	_list.add_theme_constant_override("separation", 10)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_list)

	var hint := ThemeType.make_label("战斗、图鉴收集与挑战印章会自动盖进手帐 · Esc 关闭",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(hint)

	set_unlocked([])


func focus_first() -> void:
	if _close_button != null and _close_button.is_inside_tree():
		_close_button.grab_focus()


## unlocked 是已解锁成就 id 列表。
func set_unlocked(unlocked: Array) -> void:
	if _list == null:
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var total := AchievementsType.count()
	var unlocked_count := 0
	for group in GROUPS:
		for achievement_id in group.get("items", []):
			if unlocked.has(String(achievement_id)):
				unlocked_count += 1
	if _progress_label != null:
		_progress_label.text = "已收集 %d / %d 枚印章" % [unlocked_count, total]
	if _progress_badge != null:
		var badge_label := _progress_badge.get_child(0) as Label
		if badge_label != null:
			badge_label.text = "%d / %d" % [unlocked_count, total]

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_child(columns)
	for group in GROUPS:
		columns.add_child(_make_group_card(group, unlocked))


func _make_group_card(group: Dictionary, unlocked: Array) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_PANEL_DARK_THIN, 12.0, 22.0))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	card.add_child(column)
	var group_name := String(group.get("name", ""))
	var badge_tone := String(group.get("badge", "mint"))
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	column.add_child(header_row)
	var badge := ThemeType.make_badge(group_name, badge_tone, ThemeType.FONT_CAPTION)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(badge)
	header_row.add_child(ThemeType.make_label("%s印章" % group_name,
		ThemeType.FONT_BODY, ThemeType.COLOR_CREAM_LIGHT))
	for achievement_id in group.get("items", []):
		var ach_id := String(achievement_id)
		var info := AchievementsType.by_id(ach_id)
		if info.is_empty():
			continue
		var is_unlocked := unlocked.has(ach_id)
		column.add_child(_make_stamp(ach_id, String(info.get("name", "")),
			AchievementsType.display_desc(info, is_unlocked), is_unlocked))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	return card


func _make_stamp(achievement_id: String, title: String, desc: String, unlocked: bool) -> PanelContainer:
	var stamp := PanelContainer.new()
	stamp.name = "AchievementStamp_%s" % achievement_id
	# 未解锁态使用柔和旧纸底配深石板字，既清晰可读又与已解锁的奶油金章区分明显。
	var tint := ThemeType.COLOR_CREAM if unlocked else Color("#dedad0")
	stamp.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 8.0, 18.0, tint))
	if not unlocked:
		stamp.modulate = Color(1.0, 1.0, 1.0, 0.90)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	stamp.add_child(row)
	var mark := ThemeType.make_badge("★" if unlocked else "—",
		"gold" if unlocked else "disabled", ThemeType.FONT_CAPTION)
	mark.name = "AchievementMark"
	mark.custom_minimum_size = Vector2(40.0, 0.0)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	var icon := TextureRect.new()
	icon.name = "AchievementIcon"
	icon.custom_minimum_size = ICON_SLOT_SIZE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = get_achievement_icon(achievement_id, unlocked)
	row.add_child(icon)
	var copy := VBoxContainer.new()
	copy.add_theme_constant_override("separation", 1)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 6)
	copy.add_child(top_line)
	var title_lbl := ThemeType.make_label(title, ThemeType.FONT_BODY,
		ThemeType.COLOR_INK if unlocked else Color("#34444b"))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_line.add_child(title_lbl)
	var state := ThemeType.make_label("已盖章" if unlocked else "未解锁",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MOSS if unlocked else Color("#58686f"))
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_line.add_child(state)
	var detail := ThemeType.make_label(desc, ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED if unlocked else Color("#46565d"))
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(detail)
	return stamp


static func get_achievement_icon(achievement_id: String, unlocked: bool) -> Texture2D:
	if unlocked:
		return _get_color_icon(achievement_id)
	return _get_silhouette_icon(achievement_id)


static func _get_color_icon(achievement_id: String) -> Texture2D:
	if _color_icon_cache.has(achievement_id):
		return _color_icon_cache[achievement_id] as Texture2D
	var path := String(ICON_PATHS.get(achievement_id, ""))
	if path == "":
		return null
	var tex := _load_icon_file(path)
	if tex != null:
		_color_icon_cache[achievement_id] = tex
	return tex


static func _get_silhouette_icon(achievement_id: String) -> Texture2D:
	if _silhouette_cache.has(achievement_id):
		return _silhouette_cache[achievement_id] as Texture2D
	var color_tex := _get_color_icon(achievement_id)
	if color_tex == null:
		return null
	var src_img := color_tex.get_image()
	if src_img == null or src_img.is_empty():
		return color_tex
	var img := src_img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var ink: Color = ThemeType.COLOR_INK_DEEP
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		for x in range(w):
			var px := img.get_pixel(x, y)
			if px.a <= 0.0:
				continue
			img.set_pixel(x, y, Color(ink.r, ink.g, ink.b, px.a * SILHOUETTE_ALPHA_SCALE))
	var sil_tex := ImageTexture.create_from_image(img)
	_silhouette_cache[achievement_id] = sil_tex
	_silhouette_build_counts[achievement_id] = int(_silhouette_build_counts.get(achievement_id, 0)) + 1
	return sil_tex


static func _load_icon_file(path: String) -> Texture2D:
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
