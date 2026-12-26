extends SceneTree
## Batch G3 验收测试：选关页卡片插画占高 ~75%、未解锁奶油纸遮罩 + 火漆锁章、标题对比度 >= 4.5:1、125% 零碰撞零裁切、四档字号。

const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const ThemeType = preload("res://scripts/ui/journal_theme.gd")

const ALLOWED_TIERS := [17, 21, 28, 48]

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _run_at_scale(Vector2(1920.0, 1080.0), "100%")
	await _run_at_scale(Vector2(1536.0, 864.0), "125%")

	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _run_at_scale(vp_size: Vector2, tag: String) -> void:
	var host := Control.new()
	host.size = vp_size
	root.add_child(host)
	await process_frame

	var select := LevelSelectType.new()
	host.add_child(select)
	var ranks := {"1": "S", "2": "A", "3": "B", "4": "S", "5": "A", "6": "B"}
	select.set_progress(7, [1, 2, 3, 4, 5, 6], ranks)
	await process_frame
	await process_frame

	var sheet := select.find_child("ChapterIndexSheet", true, false) as Control
	_check(sheet != null, "%s 存在 ChapterIndexSheet" % tag)
	_check(select._cards.size() == 10, "%s 保持 10 张关卡卡" % tag)

	var min_ratio := 999.0
	var max_ratio := 0.0
	var sample_seal_ratio := 0.0
	var locked_title_contrast := 0.0

	for i in range(select._cards.size()):
		var card: PanelContainer = select._cards[i]
		var unlocked := (i + 1) <= 7
		var thumb_slot := card.find_child("ThumbSlot", true, false) as Control
		var mask := card.find_child("LockedMask", true, false) as ColorRect
		var seal := card.find_child("LockedSeal", true, false) as Control
		var title := card.find_child("ChapterTitle", true, false) as Label

		_check(thumb_slot != null, "%s 卡 %02d 存在 ThumbSlot" % [tag, i + 1])
		_check(mask != null, "%s 卡 %02d 存在 LockedMask" % [tag, i + 1])
		_check(seal != null, "%s 卡 %02d 存在 LockedSeal" % [tag, i + 1])
		if thumb_slot != null and card.size.y > 0.0:
			var ratio := thumb_slot.size.y / card.size.y
			min_ratio = minf(min_ratio, ratio)
			max_ratio = maxf(max_ratio, ratio)
			_check(ratio >= 0.68 and ratio <= 0.80,
				"%s 卡 %02d 插画占高比 %.3f 落入 [0.68, 0.80]" % [tag, i + 1, ratio])

		if unlocked:
			_check(mask != null and not mask.visible, "%s 解锁卡 %02d 隐藏 LockedMask" % [tag, i + 1])
			_check(seal != null and not seal.visible, "%s 解锁卡 %02d 隐藏 LockedSeal" % [tag, i + 1])
		else:
			_check(mask != null and mask.visible, "%s 未解锁卡 %02d 显示 LockedMask" % [tag, i + 1])
			_check(seal != null and seal.visible, "%s 未解锁卡 %02d 显示 LockedSeal" % [tag, i + 1])
			_check(card.modulate == Color.WHITE, "%s 未解锁卡 %02d 不灰化整卡 modulate" % [tag, i + 1])
			if mask != null:
				_check(mask.color.a >= 0.55 and mask.color.a <= 0.65,
					"%s 未解锁卡 %02d 奶油纸遮罩透明度 %.2f 在 [0.55, 0.65]" % [tag, i + 1, mask.color.a])
			if seal != null and card.size.x > 0.0:
				var seal_ratio := seal.size.x / card.size.x
				sample_seal_ratio = seal_ratio
				_check(seal_ratio >= 0.26 and seal_ratio <= 0.36,
					"%s 未解锁卡 %02d 火漆锁章宽占比 %.3f 在 [0.26, 0.36]" % [tag, i + 1, seal_ratio])
				_check(is_equal_approx(seal.rotation_degrees, -8.0),
					"%s 未解锁卡 %02d 火漆锁章旋转 -8°" % [tag, i + 1])
				_check(card.get_global_rect().grow(2.0).encloses(seal.get_global_rect()),
					"%s 未解锁卡 %02d 火漆锁章完整留在卡内" % [tag, i + 1])
			if title != null and mask != null:
				_check(not mask.get_global_rect().intersects(title.get_global_rect()),
					"%s 未解锁卡 %02d 标题区位于奶油遮罩外" % [tag, i + 1])
				var fg := title.get_theme_color("font_color")
				var bg := ThemeType.COLOR_CREAM
				locked_title_contrast = _wcag_contrast(fg, bg)
				_check(locked_title_contrast >= 4.5,
					"%s 未解锁卡 %02d 标题对比度 %.2f:1 >= 4.5:1" % [tag, i + 1, locked_title_contrast])

		if sheet != null:
			_check(sheet.get_global_rect().grow(2.0).encloses(card.get_global_rect()),
				"%s 卡 %02d 完整留在 ChapterIndexSheet 内" % [tag, i + 1])

	# 两两不重叠检查
	var overlaps: Array[String] = []
	for a in range(select._cards.size()):
		var ra := select._cards[a].get_global_rect()
		for b in range(a + 1, select._cards.size()):
			var rb := select._cards[b].get_global_rect()
			if ra.grow(-0.5).intersects(rb.grow(-0.5)):
				overlaps.append("%02d-%02d" % [a + 1, b + 1])
	_check(overlaps.is_empty(), "%s 10 张卡两两不重叠%s" % [
		tag, "" if overlaps.is_empty() else "：" + ", ".join(overlaps)
	])

	_check_four_tier_fonts(select, "%s 选关页" % tag)
	_check_text_fits(select, "%s 选关页" % tag)

	# 预览模式隐藏所有锁章，退出后恢复
	select.set_preview_mode(true)
	await process_frame
	var locked_card: PanelContainer = select._cards[8]
	_check(not (locked_card.find_child("LockedMask", true, false) as Control).visible,
		"%s 预览模式隐藏未解锁卡 LockedMask" % tag)
	_check(not (locked_card.find_child("LockedSeal", true, false) as Control).visible,
		"%s 预览模式隐藏未解锁卡 LockedSeal" % tag)
	select.set_preview_mode(false)
	await process_frame
	_check((locked_card.find_child("LockedMask", true, false) as Control).visible,
		"%s 退出预览恢复未解锁卡 LockedMask" % tag)
	_check((locked_card.find_child("LockedSeal", true, false) as Control).visible,
		"%s 退出预览恢复未解锁卡 LockedSeal" % tag)

	print("METRICS [%s]: thumb_ratio=%.4f..%.4f seal_w_ratio=%.4f locked_title_contrast=%.2f:1" % [
		tag, min_ratio, max_ratio, sample_seal_ratio, locked_title_contrast
	])

	select.queue_free()
	host.queue_free()
	await process_frame


func _wcag_contrast(fg: Color, bg: Color) -> float:
	var l1 := _rel_luminance(fg)
	var l2 := _rel_luminance(bg)
	var hi := maxf(l1, l2)
	var lo := minf(l1, l2)
	return (hi + 0.05) / (lo + 0.05)


func _rel_luminance(c: Color) -> float:
	return 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b)


func _lin(v: float) -> float:
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)


func _check_four_tier_fonts(panel: Control, label: String) -> void:
	var bad: Array[String] = []
	for type_name in ["Label", "Button"]:
		for node in panel.find_children("*", type_name, true, false):
			var ctrl := node as Control
			if ctrl == null or not ctrl.is_visible_in_tree():
				continue
			var txt := String(ctrl.get("text"))
			if txt.strip_edges() == "":
				continue
			var fs := ctrl.get_theme_font_size("font_size")
			if not ALLOWED_TIERS.has(fs):
				bad.append("%s:%d(%s)" % [ctrl.name, fs, txt.left(8)])
	_check(bad.is_empty(), "%s 全部可见文字遵守四档字号 {17,21,28,48}%s" % [
		label, "" if bad.is_empty() else "：" + ", ".join(bad)
	])


func _check_text_fits(panel: Control, label: String) -> void:
	var overflow: Array[String] = []
	for node in panel.find_children("*", "Label", true, false):
		var text_node := node as Label
		if text_node == null or not text_node.is_visible_in_tree():
			continue
		var minimum := text_node.get_combined_minimum_size()
		if minimum.x > text_node.size.x + 10.0 or minimum.y > text_node.size.y + 10.0:
			overflow.append("%s(min=%.0fx%.0f,sz=%.0fx%.0f)" % [
				text_node.text.left(10), minimum.x, minimum.y, text_node.size.x, text_node.size.y
			])
	_check(overflow.is_empty(), "%s 无运行时文字裁切%s" % [
		label, "" if overflow.is_empty() else "：" + ", ".join(overflow)
	])


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
