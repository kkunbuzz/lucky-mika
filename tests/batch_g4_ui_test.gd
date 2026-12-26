extends SceneTree
## Batch G4 验收测试：图鉴非透明裁切与填充率 + 12 枚成就剪影/彩图图标 + 1080p/125% 零裁切。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const AchievementsType = preload("res://scripts/achievements.gd")
const CollectionPanelType = preload("res://scripts/ui/story_collection_panel.gd")
const CodexBlockType = preload("res://scripts/ui/monster_codex_block.gd")
const AchievementsPanelType = preload("res://scripts/ui/achievements_panel.gd")

const ALLOWED_FONT_TIERS := [17, 21, 28, 48]
const SPOTLIGHT_ENEMIES := ["boss_lilliput_spider", "boss_v3_crystal", "enemy_scout"]
const ALL_ACHIEVEMENT_IDS := [
	"first_clear", "combo_30", "lucky_80", "allies_ready",
	"untouched", "trait_collector", "codex_observer", "training_master",
	"hard_clear", "swift", "clockwork_border", "dawn_0612",
]

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_codex_cropped_portraits_and_ratios()
	await _test_achievement_icons_and_silhouette_cache()
	await _test_layout_and_zero_clipping(Vector2(1920.0, 1080.0), "1080p")
	await _test_layout_and_zero_clipping(Vector2(1536.0, 864.0), "125%")

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_codex_cropped_portraits_and_ratios() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var album := CollectionPanelType.new()
	host.add_child(album)
	await process_frame
	await process_frame

	album.switch_tab(CollectionPanelType.TAB_CODEX)
	var codex: CodexBlockType = album._codex_block
	codex.set_seen([])
	await process_frame
	await process_frame

	# 记录未遭遇时的贴图引用与尺寸，校验解锁后零尺寸跳变
	var locked_textures := {}
	for key in SPOTLIGHT_ENEMIES:
		var card_entry: Dictionary = codex._cards[key]
		var icon: TextureRect = card_entry["icon"]
		locked_textures[key] = icon.texture

	# 解锁全部 11 种型号
	codex.set_seen(RosterType.codex_keys())
	await process_frame
	await process_frame

	for key in RosterType.codex_keys():
		var card_entry: Dictionary = codex._cards[key]
		var icon: TextureRect = card_entry["icon"]
		_check(icon.texture != null, "图鉴 %s 缩略图非空" % key)
		_check(icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"图鉴 %s 缩略图使用 NEAREST 过滤" % key)
		_check(icon.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"图鉴 %s 缩略图使用 STRETCH_KEEP_ASPECT_CENTERED" % key)

	for key in SPOTLIGHT_ENEMIES:
		var card_entry: Dictionary = codex._cards[key]
		var icon: TextureRect = card_entry["icon"]
		var slot: Control = icon.get_parent() as Control
		var tex: Texture2D = icon.texture
		_check(tex == locked_textures[key], "图鉴 %s 解锁前后复用同一裁切贴图（零跳变）" % key)

		var img := tex.get_image()
		var bbox := CodexBlockType._compute_alpha_bbox(img, CodexBlockType.PORTRAIT_ALPHA_THRESHOLD)
		var pad_left := bbox.position.x
		var pad_top := bbox.position.y
		var pad_right := img.get_width() - (bbox.position.x + bbox.size.x)
		var pad_bottom := img.get_height() - (bbox.position.y + bbox.size.y)
		_check(pad_left >= 2 and pad_top >= 2 and pad_right >= 2 and pad_bottom >= 2,
			"图鉴 %s 四周留白零裁边 (L=%d T=%d R=%d B=%d)" % [key, pad_left, pad_top, pad_right, pad_bottom])

		var bbox_ratio := float(bbox.size.y) / float(img.get_height())
		_check(bbox_ratio >= 0.78, "图鉴 %s 裁切后主体占贴图高度 %.3f >= 0.78" % [key, bbox_ratio])

		var thumb_fill := _rendered_enemy_height_ratio(icon, slot, img, bbox)
		_check(thumb_fill >= 0.62 and thumb_fill <= 0.78,
			"图鉴 %s 左侧缩略图主体占槽位高度 %.3f 在 [0.62, 0.78]" % [key, thumb_fill])

		codex.select_entry(key)
		await process_frame
		var detail_icon: TextureRect = codex._detail_portrait
		var detail_slot: Control = detail_icon.get_parent() as Control
		_check(detail_icon.texture == tex, "图鉴 %s 详情立绘复用同一裁切贴图" % key)
		_check(detail_icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
			and detail_icon.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"图鉴 %s 详情立绘过滤与拉伸模式正确" % key)
		var detail_fill := _rendered_enemy_height_ratio(detail_icon, detail_slot, img, bbox)
		_check(detail_fill >= 0.68 and detail_fill <= 0.80,
			"图鉴 %s 右侧详情立绘主体占槽位高度 %.3f 在 [0.68, 0.80]" % [key, detail_fill])
		print("CODEX_METRIC %s tex=%dx%d bbox=%dx%d bbox_h_ratio=%.3f thumb_fill=%.3f detail_fill=%.3f" % [
			key, img.get_width(), img.get_height(), bbox.size.x, bbox.size.y,
			bbox_ratio, thumb_fill, detail_fill,
		])

	# Boss 99 双形态切换与缓存键保留
	codex.select_entry("boss99")
	await process_frame
	var p1_tex: Texture2D = codex._detail_portrait.texture
	_check(codex._portrait_cache.has("boss99_p1") and p1_tex != null, "Boss 99 一阶段立绘缓存键正确")
	codex._on_toggle_boss99_phase()
	await process_frame
	var p2_tex: Texture2D = codex._detail_portrait.texture
	_check(codex._portrait_cache.has("boss99_p2") and p2_tex != null and p2_tex != p1_tex,
		"Boss 99 二阶段切换立绘缓存键正确且与一阶段区分")

	host.queue_free()
	await process_frame


func _rendered_enemy_height_ratio(icon: TextureRect, slot: Control, img: Image, bbox: Rect2i) -> float:
	if slot == null or slot.size.y <= 0.0 or icon.size.x <= 0.0 or icon.size.y <= 0.0:
		return 0.0
	var tex_w := float(img.get_width())
	var tex_h := float(img.get_height())
	if tex_w <= 0.0 or tex_h <= 0.0:
		return 0.0
	var scale_fit := minf(icon.size.x / tex_w, icon.size.y / tex_h)
	var rendered_enemy_h := float(bbox.size.y) * scale_fit
	return rendered_enemy_h / slot.size.y


func _test_achievement_icons_and_silhouette_cache() -> void:
	AchievementsPanelType._color_icon_cache.clear()
	AchievementsPanelType._silhouette_cache.clear()
	AchievementsPanelType._silhouette_build_counts.clear()

	_check(AchievementsPanelType.ICON_PATHS.size() == 12, "12 枚成就全部配置图标路径")

	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var panel := AchievementsPanelType.new()
	host.add_child(panel)
	await process_frame
	await process_frame

	# 连续两次未解锁刷新，验证每枚剪影仅生成 1 次
	panel.set_unlocked([])
	panel.set_unlocked([])
	await process_frame

	var ink := ThemeType.COLOR_INK_DEEP
	for ach_id in ALL_ACHIEVEMENT_IDS:
		var sil := AchievementsPanelType.get_achievement_icon(ach_id, false)
		var col := AchievementsPanelType.get_achievement_icon(ach_id, true)
		_check(sil != null and col != null, "成就 %s 剪影与彩色图标均非空" % ach_id)
		_check(sil != col, "成就 %s 剪影与彩色图标为独立贴图" % ach_id)
		_check(int(AchievementsPanelType._silhouette_build_counts.get(ach_id, 0)) == 1,
			"成就 %s 剪影缓存仅生成 1 次" % ach_id)
		if sil != null:
			var sil_img := sil.get_image()
			var sample_ok := false
			var max_alpha := 0.0
			var has_transparent := false
			for y in range(0, sil_img.get_height(), 2):
				for x in range(0, sil_img.get_width(), 2):
					var px := sil_img.get_pixel(x, y)
					if px.a <= 0.001:
						has_transparent = true
					else:
						max_alpha = maxf(max_alpha, px.a)
						if absf(px.r - ink.r) < 0.02 and absf(px.g - ink.g) < 0.02 and absf(px.b - ink.b) < 0.02:
							sample_ok = true
			_check(sample_ok and max_alpha <= 0.56 and has_transparent,
				"成就 %s 剪影着色=COLOR_INK_DEEP 且 alpha<=0.56 且保留透明外廓 (maxA=%.2f)" % [ach_id, max_alpha])

		var stamp := panel.find_child("AchievementStamp_%s" % ach_id, true, false) as PanelContainer
		_check(stamp != null, "成就卡片存在：%s" % ach_id)
		if stamp != null:
			var row := stamp.get_child(0) as HBoxContainer
			_check(row != null and row.get_child_count() >= 3, "成就 %s 行布局含 徽章+图标+文案" % ach_id)
			if row != null and row.get_child_count() >= 3:
				var mark := row.get_child(0)
				var icon := row.get_child(1) as TextureRect
				_check(mark.name == "AchievementMark", "成就 %s 保留 ★/— 徽章在首位" % ach_id)
				_check(icon != null and icon.name == "AchievementIcon"
					and icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
					and icon.texture == sil
					and icon.custom_minimum_size.x >= 36.0 and icon.custom_minimum_size.x <= 40.0,
					"成就 %s 未解锁态展示 36~40px NEAREST 剪影图标" % ach_id)

	# 全部解锁后校验切换为彩色原图，且剪影构建计数不增加
	panel.set_unlocked(ALL_ACHIEVEMENT_IDS)
	await process_frame
	for ach_id in ALL_ACHIEVEMENT_IDS:
		var col := AchievementsPanelType.get_achievement_icon(ach_id, true)
		var stamp := panel.find_child("AchievementStamp_%s" % ach_id, true, false) as PanelContainer
		var icon := stamp.find_child("AchievementIcon", true, false) as TextureRect if stamp != null else null
		_check(icon != null and icon.texture == col, "成就 %s 已解锁态切换为彩色原图" % ach_id)
		_check(int(AchievementsPanelType._silhouette_build_counts.get(ach_id, 0)) == 1,
			"成就 %s 切换解锁态未重复构建剪影" % ach_id)

	host.queue_free()
	await process_frame


func _test_layout_and_zero_clipping(vp_size: Vector2, tag: String) -> void:
	var host := Control.new()
	host.size = vp_size
	root.add_child(host)
	await process_frame

	# 1. Codex
	var album := CollectionPanelType.new()
	host.add_child(album)
	album.set_codex_seen(RosterType.codex_keys())
	album.switch_tab(CollectionPanelType.TAB_CODEX)
	await process_frame
	await process_frame
	_check_panel_no_clipping(host, album, "%s 编号图鉴" % tag)
	album.queue_free()
	await process_frame

	# 2. Achievements (both locked & unlocked)
	var ach := AchievementsPanelType.new()
	host.add_child(ach)
	ach.set_unlocked(["first_clear", "combo_30", "allies_ready", "codex_observer", "dawn_0612"])
	await process_frame
	await process_frame
	_check_panel_no_clipping(host, ach, "%s 成就印章" % tag)
	ach.queue_free()
	await process_frame

	host.queue_free()
	await process_frame


func _check_panel_no_clipping(host: Control, panel: Control, label_prefix: String) -> void:
	var sheet := panel.find_child("JournalSheet", true, false) as Control
	var host_rect := host.get_global_rect().grow(2.0)
	_check(sheet != null and host_rect.encloses(sheet.get_global_rect()),
		"%s 纸张完整落在视口内" % label_prefix)
	var sheet_rect := sheet.get_global_rect().grow(2.0) if sheet != null else host_rect
	var bad_fonts: Array[String] = []
	var clipped: Array[String] = []
	for node in panel.find_children("*", "Label", true, false):
		var lbl := node as Label
		if lbl == null or not lbl.is_visible_in_tree() or lbl.text.is_empty():
			continue
		var fs := lbl.get_theme_font_size("font_size")
		if not ALLOWED_FONT_TIERS.has(fs):
			bad_fonts.append("%s=%d" % [lbl.text.left(8), fs])
		var r := lbl.get_global_rect()
		if not sheet_rect.encloses(r):
			clipped.append("越界:%s" % lbl.text.left(10))
		var min_sz := lbl.get_combined_minimum_size()
		if r.size.y + 1.5 < min_sz.y:
			clipped.append("纵裁:%s(%.1f<%.1f)" % [lbl.text.left(10), r.size.y, min_sz.y])
		if lbl.autowrap_mode == TextServer.AUTOWRAP_OFF and lbl.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
			if r.size.x + 2.0 < min_sz.x:
				clipped.append("横裁:%s(%.1f<%.1f)" % [lbl.text.left(10), r.size.x, min_sz.x])
	_check(bad_fonts.is_empty(), "%s 字号严格符合 G2 四档 {17,21,28,48}%s" % [
		label_prefix, "" if bad_fonts.is_empty() else "：" + ", ".join(bad_fonts)])
	_check(clipped.is_empty(), "%s 零文字裁切%s" % [
		label_prefix, "" if clipped.is_empty() else "：" + ", ".join(clipped)])


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)
