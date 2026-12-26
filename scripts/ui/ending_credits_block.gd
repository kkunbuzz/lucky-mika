class_name EndingCreditsBlock
extends RefCounted
## 制作人员表与通关留档：STAFF & ARCHIVE 精致静态双栏手帐纸张装配、人员名单、小贴纸与留档条填充。
# 节点仍挂在宿主（LuckyEndingPanel）下，层级与绘制顺序不变。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")

const STAFF_ENTRIES := [
	{"role": "剧本", "name": "小眠", "tag": "coral"},
	{"role": "程序", "name": "小眠", "tag": "ink"},
	{"role": "美术", "name": "软狗", "tag": "mint"},
	{"role": "美术支持", "name": "Max, Meowa, framer", "tag": "mint"},
	{"role": "声音", "name": "Gemini", "tag": "gold"},
	{"role": "测试", "name": "UCL25届群友", "tag": "ink"},
	{"role": "审核", "name": "CC", "tag": "ink"},
	{"role": "特别鸣谢", "name": "小埋", "tag": "coral"},
]

const DEDICATION_TEXT := "做游戏一直是我的梦想之一。窗外大雪过，数片片繁花落，祝快乐随君身。"
const ARCHIVE_SUBTITLE := "第 10 章 · 通关留档\n06:12 · 早安，新京城"

const STICKER_PATHS := [
	"res://assets/art/ui_paper/avatar_mika.png",
	"res://assets/art/ui_journal_v4/shop/trait_summon_cat.png",
	"res://assets/art/ui_journal_v4/shop/trait_summon_shark.png",
	"res://assets/art/ui_journal_v4/shop/trait_summon_dog.png",
]

var _host = null


func initialize(host) -> void:
	_host = host


func build_credits() -> void:
	var sheet: Dictionary = ThemeType.make_sheet(_host.CREDITS_SIZE, 34.0)
	_host._credits_sheet = sheet["shell"]
	_host._credits_sheet.name = "EndingCredits"
	_host._credits_sheet.visible = false
	_host.add_child(_host._credits_sheet)
	var content: VBoxContainer = sheet["content"]

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	content.add_child(header)
	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", 0)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	title_column.add_child(ThemeType.make_label("制作人员  ·  通关留档", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_CORAL))
	var title := ThemeType.make_label("LUCKY MIKA", ThemeType.FONT_TITLE, ThemeType.COLOR_INK)
	title.add_theme_font_override("font", _host._hand_font)
	title_column.add_child(title)
	title_column.add_child(ThemeType.make_label("幸运米卡  ·  ENDING 010", ThemeType.FONT_HEAD,
		ThemeType.COLOR_MUTED))
	var badge := ThemeType.make_badge("GAME CLEAR", "gold", ThemeType.FONT_CAPTION)
	badge.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(badge)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)

	# 左侧：精致双列制作人员手帐卡（色签角色列 + 清晰署名列 + 手绘虚线 + 寄语与伙伴贴纸角）
	var staff_panel := PanelContainer.new()
	staff_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	staff_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 16.0))
	body.add_child(staff_panel)
	var staff_box := VBoxContainer.new()
	staff_box.add_theme_constant_override("separation", 6)
	staff_panel.add_child(staff_box)

	var staff_head := HBoxContainer.new()
	staff_head.add_theme_constant_override("separation", 10)
	staff_box.add_child(staff_head)
	var staff_title := ThemeType.make_label("制作人员", ThemeType.FONT_HEAD, ThemeType.COLOR_INK)
	staff_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	staff_head.add_child(staff_title)
	staff_box.add_child(_DashedRule.new(ThemeType.COLOR_THREAD))

	var rows_box := VBoxContainer.new()
	rows_box.add_theme_constant_override("separation", 5)
	rows_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	staff_box.add_child(rows_box)
	for entry in STAFF_ENTRIES:
		rows_box.add_child(_make_staff_row(
			String(entry["role"]), String(entry["name"]), String(entry["tag"])))

	staff_box.add_child(_DashedRule.new(ThemeType.COLOR_THREAD))

	# 底部寄语 + 米卡与宠物小贴纸角
	var quote_footer := HBoxContainer.new()
	quote_footer.add_theme_constant_override("separation", 14)
	quote_footer.alignment = BoxContainer.ALIGNMENT_CENTER
	staff_box.add_child(quote_footer)

	var quote_accent := ColorRect.new()
	quote_accent.custom_minimum_size = Vector2(4.0, 52.0)
	quote_accent.color = ThemeType.COLOR_CORAL
	quote_accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	quote_footer.add_child(quote_accent)

	var quote_col := VBoxContainer.new()
	quote_col.add_theme_constant_override("separation", 2)
	quote_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quote_col.alignment = BoxContainer.ALIGNMENT_CENTER
	quote_footer.add_child(quote_col)
	var quote := ThemeType.make_label("不快乐不是故障。", ThemeType.FONT_HEAD, ThemeType.COLOR_CORAL)
	quote.add_theme_font_override("font", _host._hand_font)
	quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quote_col.add_child(quote)
	quote_col.add_child(ThemeType.make_label("06:12 · NEW BEIJING", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED))

	var stickers := _build_sticker_strip()
	if stickers != null:
		quote_footer.add_child(stickers)

	# 右侧：深海军蓝通关留档卡
	var archive_panel := PanelContainer.new()
	archive_panel.custom_minimum_size = Vector2(430.0, 0.0)
	var archive_style := ThemeType.flat_panel_style(Color("#173846"), Color("#2d5a68"), 2, 14)
	archive_style.set_content_margin_all(16.0)
	archive_panel.add_theme_stylebox_override("panel", archive_style)
	body.add_child(archive_panel)
	var archive_box := VBoxContainer.new()
	archive_box.add_theme_constant_override("separation", 8)
	archive_panel.add_child(archive_box)
	archive_box.add_child(ThemeType.make_label("通关留档", ThemeType.FONT_HEAD,
		ThemeType.COLOR_CREAM_LIGHT))
	_host._credits_date = ThemeType.make_label("", ThemeType.FONT_CAPTION,
		ThemeType.COLOR_MUTED_ON_DARK)
	_host._credits_date.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	archive_box.add_child(_host._credits_date)
	archive_box.add_child(_DashedRule.new(Color("#4c7b88")))
	_host._archive_box = VBoxContainer.new()
	_host._archive_box.add_theme_constant_override("separation", 6)
	_host._archive_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	archive_box.add_child(_host._archive_box)
	archive_box.add_child(_DashedRule.new(Color("#4c7b88")))
	var dedication_lbl := ThemeType.make_label(DEDICATION_TEXT, ThemeType.FONT_CAPTION,
		ThemeType.COLOR_GOLD)
	dedication_lbl.name = "CreditsDedication"
	dedication_lbl.custom_minimum_size = Vector2(360.0, 0.0)
	dedication_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dedication_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dedication_lbl.add_theme_constant_override("line_spacing", 4)
	archive_box.add_child(dedication_lbl)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	content.add_child(footer)
	_host._results_button = ThemeType.make_button("查看本局战绩", "cream", ThemeType.FONT_BODY)
	_host._results_button.name = "ViewResultsButton"
	_host._results_button.custom_minimum_size = Vector2(210.0, 56.0)
	_host._results_button.pressed.connect(Callable(_host, "_on_view_results"))
	footer.add_child(_host._results_button)
	_host._return_button = ThemeType.make_button("回到晴天小屋", "mint", ThemeType.FONT_HEAD)
	_host._return_button.custom_minimum_size = Vector2(260.0, 58.0)
	_host._return_button.pressed.connect(Callable(_host, "_on_return_home"))
	footer.add_child(_host._return_button)


func _make_staff_row(role_text: String, member_text: String, tag_kind: String) -> Control:
	var card := PanelContainer.new()
	var card_style := ThemeType.flat_panel_style(Color("#fff9ed"), Color("#e2d2b5"), 1, 10)
	card_style.content_margin_left = 12.0
	card_style.content_margin_right = 14.0
	card_style.content_margin_top = 4.0
	card_style.content_margin_bottom = 4.0
	card.add_theme_stylebox_override("panel", card_style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(row)

	var tag_bg := Color("#e9eef0")
	var tag_fg := ThemeType.COLOR_INK
	match tag_kind:
		"coral":
			tag_bg = Color("#f7dfe2")
			tag_fg = ThemeType.COLOR_CORAL
		"mint":
			tag_bg = Color("#ddf2ee")
			tag_fg = Color("#1e645b")
		"gold":
			tag_bg = Color("#f7ecd0")
			tag_fg = Color("#7c5b17")
		_:
			tag_bg = Color("#e3ecee")
			tag_fg = ThemeType.COLOR_INK
	var role_pill := PanelContainer.new()
	role_pill.custom_minimum_size = Vector2(106.0, 26.0)
	role_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pill_style := ThemeType.flat_panel_style(tag_bg, tag_fg.lightened(0.45), 1, 8)
	pill_style.content_margin_left = 10.0
	pill_style.content_margin_right = 10.0
	pill_style.content_margin_top = 2.0
	pill_style.content_margin_bottom = 2.0
	role_pill.add_theme_stylebox_override("panel", pill_style)
	var role_lbl := ThemeType.make_label(role_text, ThemeType.FONT_CAPTION, tag_fg)
	role_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role_pill.add_child(role_lbl)
	row.add_child(role_pill)

	var name_lbl := ThemeType.make_label(member_text, ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(name_lbl)
	return card


func _build_sticker_strip() -> Control:
	var strip := HBoxContainer.new()
	strip.name = "CreditsStickerStrip"
	strip.add_theme_constant_override("separation", 6)
	strip.alignment = BoxContainer.ALIGNMENT_END
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var added := 0
	for path in STICKER_PATHS:
		var tex := _load_sticker_texture(String(path))
		if tex == null:
			continue
		var holder := PanelContainer.new()
		holder.custom_minimum_size = Vector2(46.0, 46.0)
		var st := ThemeType.flat_panel_style(Color("#fff9ea"), Color("#cbb796"), 2, 10)
		st.set_content_margin_all(4.0)
		holder.add_theme_stylebox_override("panel", st)
		var rect := TextureRect.new()
		rect.texture = tex
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rect.custom_minimum_size = Vector2(36.0, 36.0)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		holder.add_child(rect)
		strip.add_child(holder)
		added += 1
	if added == 0:
		strip.queue_free()
		return null
	return strip


func _load_sticker_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var imported := ResourceLoader.load(path) as Texture2D
		if imported != null:
			return imported
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null


func fill_archive() -> void:
	if _host._archive_box == null:
		return
	for child in _host._archive_box.get_children():
		_host._archive_box.remove_child(child)
		child.queue_free()
	var rows := [
		["通关日期", String(_host._archive.get("date", "—")), "DATE", "mint"],
		["难度", String(_host._archive.get("difficulty", "—")), "MODE", "gold"],
		["用时", String(_host._archive.get("time", "—")), "TIME", "mint"],
		["受到伤害", String(_host._archive.get("damage", "—")), "HURT", "coral"],
		["剩余生命", String(_host._archive.get("hp", "—")), "HP", "mint"],
		["词条", String(_host._archive.get("traits", "—")), "BUILD", "gold"],
		["结局编号", "ENDING 010", "END", "coral"],
	]
	for row in rows:
		_host._archive_box.add_child(ThemeType.make_stat_strip(
			String(row[0]), String(row[1]), "", String(row[3]),
			ThemeType.COLOR_CORAL if String(row[0]) == "受到伤害" else ThemeType.COLOR_INK))
	_host._credits_date.text = ARCHIVE_SUBTITLE


class _DashedRule:
	extends Control

	var line_color := Color("#b78d5f")

	func _init(col: Color = Color("#b78d5f")) -> void:
		line_color = col
		custom_minimum_size = Vector2(0.0, 8.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := size.y * 0.5
		var x := 0.0
		while x < size.x:
			var seg_end := minf(x + 9.0, size.x)
			draw_line(Vector2(x, y), Vector2(seg_end, y), line_color, 2.0)
			x += 15.0
