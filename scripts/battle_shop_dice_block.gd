class_name ShopDiceBlock
extends RefCounted
## 骰子舞台区块：深色内嵌页（命运骰面 / 结算文案 / 点数徽章）的装配、骰子翻滚动画、
## 骰面贴图。优势骰（第 4、5 颗）金色半透明并晚 0.15s 落桌的节拍原样搬运。
# 节点仍挂在宿主（LuckyBattleShop）下；tween 仍由宿主节点创建，回调里用同一份
# _animation_generation 作废旧流程。

const JournalThemeType = preload("res://scripts/ui/journal_theme.gd")

var _host = null
var _reveal_tween: Tween = null


func initialize(host) -> void:
	_host = host


func build_stage(column: VBoxContainer) -> void:
	# 精简单行骰子/点数舞台：左侧命运骰面，右侧结算文案与金色点数徽章，去掉过时说明废话。
	var dice_stage := PanelContainer.new()
	dice_stage.add_theme_stylebox_override("panel",
		JournalThemeType.panel_style(JournalThemeType.TEX_PANEL_DARK, 12.0, 26.0))
	column.add_child(dice_stage)
	var stage_row := HBoxContainer.new()
	stage_row.add_theme_constant_override("separation", 20)
	dice_stage.add_child(stage_row)

	var dice_row := HBoxContainer.new()
	dice_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dice_row.add_theme_constant_override("separation", 14)
	_host._dice_row = dice_row
	stage_row.add_child(dice_row)

	var result_column := VBoxContainer.new()
	result_column.custom_minimum_size = Vector2(460.0, 0.0)
	result_column.alignment = BoxContainer.ALIGNMENT_CENTER
	result_column.add_theme_constant_override("separation", 6)
	stage_row.add_child(result_column)
	var result_label := JournalThemeType.make_label("", JournalThemeType.FONT_BODY,
		JournalThemeType.COLOR_CREAM_LIGHT)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host._result_label = result_label
	result_column.add_child(result_label)
	var points_badge := JournalThemeType.make_badge("点数 0", "gold",
		JournalThemeType.FONT_HEAD)
	points_badge.name = "PointsBadge"
	points_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_host._points_label = points_badge.get_child(0) as Label
	result_column.add_child(points_badge)


func play_dice(faces: Array, result_text: String) -> void:
	_host._animation_generation += 1
	var generation: int = _host._animation_generation
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
		_reveal_tween = null
	var dice_row: HBoxContainer = _host._dice_row
	var dice_nodes: Array = _host._dice_nodes
	var dice_size: float = _host.DICE_SIZE
	for child in dice_row.get_children():
		child.queue_free()
	dice_nodes.clear()
	for index in range(faces.size()):
		var die := TextureRect.new()
		die.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		die.custom_minimum_size = Vector2(dice_size, dice_size)
		die.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		die.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		die.pivot_offset = Vector2(dice_size, dice_size) * 0.5
		die.texture = face_texture(int(faces[index]))
		dice_row.add_child(die)
		dice_nodes.append(die)
	var result_label: Label = _host._result_label
	if result_label != null:
		result_label.text = ""
	# 骰子翻滚：每颗骰子随机换 6 次面，最后定在结果上。
	for index in range(dice_nodes.size()):
		var die: TextureRect = dice_nodes[index]
		var final_face := int(faces[index]) if index < faces.size() else 1
		# 第 4、5 颗是幸运换来的优势骰（T4 §3）：金色半透明、晚 0.15s 落桌，
		# 让玩家看出"这几颗是我打出来的，不是白给的"。它们不进结算。
		var is_bonus := index >= 3
		if is_bonus:
			die.modulate = Color(1.0, 0.84, 0.36, 0.55)
		var tween: Tween = die.create_tween()
		tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if is_bonus:
			tween.tween_interval(0.15)
		for _step in range(6):
			var roll_face := randi_range(1, 6)
			tween.tween_callback(func() -> void:
				if generation == _host._animation_generation and is_instance_valid(die):
					die.texture = face_texture(roll_face)
					die.rotation = randf_range(-0.5, 0.5)
			)
			tween.tween_interval(0.05)
		tween.tween_callback(func() -> void:
			if generation == _host._animation_generation and is_instance_valid(die):
				die.texture = face_texture(final_face)
				die.rotation = 0.0
				die.scale = Vector2(1.35, 1.35)
		)
		tween.tween_property(die, "scale", Vector2.ONE, 0.16)
	var reveal: Tween = _host.create_tween()
	_reveal_tween = reveal
	reveal.tween_interval(0.55)
	reveal.tween_callback(func() -> void:
		_reveal_tween = null
		if generation == _host._animation_generation:
			if is_instance_valid(_host._result_label):
				_host._result_label.text = result_text
			_host._reveal_cards()
	)


func face_texture(face: int) -> Texture2D:
	var face_format: String = _host.DICE_FACE_TEXTURE
	var path := face_format % clampi(face, 1, 6)
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
