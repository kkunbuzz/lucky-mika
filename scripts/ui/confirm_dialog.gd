class_name LuckyConfirmDialog
extends Control
## 二次确认弹窗（docs/026 §4）。
##
## 消耗资源 / 删除 / 覆盖存档 / 退出游戏 之前必须弹一次。
## 危险动作用红色按钮，并且默认焦点落在"取消"上，避免手快按回车就删了。

signal confirmed()
signal cancelled()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")

var _title_label: Label = null
var _message_label: Label = null
var _confirm_button: Button = null
var _cancel_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _build() -> void:
	theme = ThemeType.build_theme()
	add_child(ThemeType.make_dim(0.78))

	var sheet := ThemeType.make_sheet(Vector2(790.0, 402.0), 30.0, false)
	var shell: Control = sheet["shell"]
	add_child(shell)
	var content: VBoxContainer = sheet["content"]

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	content.add_child(header)
	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", 1)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	title_column.add_child(ThemeType.make_label("小心操作",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))
	_title_label = ThemeType.make_label("请再确认一次", ThemeType.FONT_HEAD,
		ThemeType.COLOR_INK)
	title_column.add_child(_title_label)
	title_column.add_child(ThemeType.make_label("这张便签不会替你决定；确认或取消，都由你落笔。",
		ThemeType.FONT_CAPTION, ThemeType.COLOR_MUTED))

	var message_panel := PanelContainer.new()
	message_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	message_panel.add_theme_stylebox_override("panel",
		ThemeType.panel_style(ThemeType.TEX_SLOT_CREAM, 14.0, 24.0))
	content.add_child(message_panel)
	_message_label = ThemeType.make_label("", ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_panel.add_child(_message_label)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 14)
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(button_row)

	_cancel_button = ThemeType.make_button("取消", "cream", ThemeType.FONT_BODY)
	_cancel_button.custom_minimum_size = Vector2(190, 56)
	_cancel_button.pressed.connect(_on_cancel)
	button_row.add_child(_cancel_button)

	_confirm_button = ThemeType.make_button("确定", "mint", ThemeType.FONT_BODY)
	_confirm_button.custom_minimum_size = Vector2(190, 56)
	_confirm_button.pressed.connect(_on_confirm)
	button_row.add_child(_confirm_button)



## 打开弹窗。destructive = true 时确认按钮变红。
func open(title: String, message: String, destructive: bool = false) -> void:
	_title_label.text = title
	_message_label.text = message
	var kind := "coral" if destructive else "mint"
	_confirm_button.text = "确认" if destructive else "好的"
	_confirm_button.add_theme_stylebox_override("normal", ThemeType.button_style(kind))
	_confirm_button.add_theme_stylebox_override("hover",
		ThemeType.button_style(kind, 14.0, Color("#fffdf6")))
	_confirm_button.add_theme_stylebox_override("pressed",
		ThemeType.button_style(kind, 14.0, Color("#eadcc6")))
	_confirm_button.add_theme_stylebox_override("focus", ThemeType.focus_ring())
	_confirm_button.add_theme_color_override("font_color",
		ThemeType.COLOR_CREAM_LIGHT if destructive else ThemeType.COLOR_INK)
	_confirm_button.add_theme_color_override("font_hover_color",
		ThemeType.COLOR_CREAM_LIGHT if destructive else ThemeType.COLOR_INK)
	_confirm_button.add_theme_color_override("font_pressed_color",
		ThemeType.COLOR_CREAM_LIGHT if destructive else ThemeType.COLOR_INK)
	_confirm_button.add_theme_color_override("font_focus_color",
		ThemeType.COLOR_CREAM_LIGHT if destructive else ThemeType.COLOR_INK)
	# 必须先设为 visible 再 grab_focus，否则 Godot 会忽略隐藏控件的焦点请求。
	visible = true
	# 默认焦点给"取消"：危险操作不该一按回车就执行。
	_cancel_button.grab_focus()
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.12)


func _on_confirm() -> void:
	visible = false
	confirmed.emit()


func _on_cancel() -> void:
	visible = false
	cancelled.emit()
