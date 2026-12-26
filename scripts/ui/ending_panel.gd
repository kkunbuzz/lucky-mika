class_name LuckyEndingPanel
extends Control
## 第 10 关结局演出 + 制作人员表 / 通关留档。
##
## 无新美术：左页复用第 10 关剧情插图，叠加黑白遮罩、红色核心与裂缝；
## 右页沿用米卡手帐 + 系统日志双纸。全程运行时文字，不读图、不生成图。

signal sequence_finished()
signal results_requested()
signal finished()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const SequenceBuilderType = preload("res://scripts/ui/ending_sequence_builder.gd")
const SequenceDirectorType = preload("res://scripts/ui/ending_sequence_director.gd")
const CreditsBlockType = preload("res://scripts/ui/ending_credits_block.gd")

const TOTAL_DURATION := 40.0
const PHASES := [
	{"id": "shell", "start": 0.0, "end": 6.0,
		"title": "外壳裂开", "kicker": "01 / SHELL BREAK"},
	{"id": "directive", "start": 6.0, "end": 13.0,
		"title": "核心指令报错", "kicker": "02 / CORE DIRECTIVE"},
	{"id": "hand", "start": 13.0, "end": 21.0,
		"title": "手覆核心", "kicker": "03 / CONTACT"},
	{"id": "shutdown", "start": 21.0, "end": 27.5,
		"title": "梦境逐层解封", "kicker": "04 / SHUTDOWN"},
	{"id": "dawn", "start": 27.5, "end": 33.5,
		"title": "清晨新京", "kicker": "05 / MORNING"},
	{"id": "journal", "start": 33.5, "end": 40.0,
		"title": "手帐最后一页", "kicker": "06 / FINAL PAGE"},
]

const SHEET_SIZE := Vector2(1680.0, 900.0)
const CREDITS_SIZE := Vector2(1240.0, 960.0)

var _first_view := true
var _playing := false
var _credits_visible := false
var _sequence_finished_emitted := false
var _time := 0.0
var _phase_index := -1
var _archive: Dictionary = {}

var _sheet_root: Control = null
var _credits_sheet: Control = null
var _visual_stage: PanelContainer = null
var _stage_control: Control = null
var _level_image: TextureRect = null
var _scene_dim: ColorRect = null
var _shutdown_mask: ColorRect = null
var _warm_wash: ColorRect = null
var _sun: PanelContainer = null
var _core: PanelContainer = null
var _core_warm: PanelContainer = null
var _core_label: Label = null
var _hand: Control = null
var _cracks: Array[Line2D] = []
var _pulse_cables: Array[Line2D] = []
var _directive_tint: ColorRect = null
var _clock_ghost: Label = null
var _shell_sketch: Control = null
var _final_card: PanelContainer = null
var _final_sketch: Control = null
var _final_line: Label = null
var _final_greeting: Label = null

var _phase_kicker: Label = null
var _phase_title: Label = null
var _phase_clock: Label = null
var _mika_body: Label = null
var _system_body: RichTextLabel = null
var _progress_bar: ProgressBar = null
var _skip_button: Button = null
var _hand_font: Font = null
var _system_font: Font = null

var _confirm_overlay: Control = null
var _confirm_message: Label = null
var _confirm_button: Button = null
var _confirm_cancel_button: Button = null

var _archive_box: VBoxContainer = null
var _credits_date: Label = null
var _results_button: Button = null
var _return_button: Button = null

var _sequence_builder = null
var _sequence_director = null
var _credits_block = null


func _init() -> void:
	_sequence_builder = SequenceBuilderType.new()
	_sequence_director = SequenceDirectorType.new()
	_credits_block = CreditsBlockType.new()
	_sequence_builder.initialize(self)
	_sequence_director.initialize(self)
	_credits_block.initialize(self)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hand_font = ThemeType.make_story_hand_font()
	_system_font = ThemeType.make_story_system_font()
	_build_sequence()
	_build_credits()
	_build_confirm()
	visible = false
	resized.connect(_fit_sheets)


func _process(delta: float) -> void:
	if not visible or not _playing or _credits_visible:
		return
	_time = minf(TOTAL_DURATION, _time + delta)
	_update_stage()
	if _time >= TOTAL_DURATION:
		_finish_sequence_now()


## 主流程入口。first_view=false 时 Esc / 跳过可直接进制作人员表。
func start(first_view: bool, archive: Dictionary = {}) -> void:
	_first_view = first_view
	_archive = archive.duplicate(true)
	_playing = true
	_credits_visible = false
	_sequence_finished_emitted = false
	_time = 0.0
	_phase_index = -1
	_confirm_overlay.visible = false
	_sheet_root.visible = true
	_credits_sheet.visible = false
	_skip_button.text = "跳过结局（需确认）" if _first_view else "跳过结局"
	visible = true
	_apply_phase(0)
	_update_stage()
	_fit_sheets()
	_skip_button.grab_focus()


## 跳过 40 秒双纸自动播片，直接展示通关留档与制作人员表（局内对话已承载终幕剧情）。
func start_credits_only(archive: Dictionary = {}) -> void:
	_first_view = false
	_archive = archive.duplicate(true)
	_playing = false
	_credits_visible = false
	_sequence_finished_emitted = false
	_time = TOTAL_DURATION
	_confirm_overlay.visible = false
	visible = true
	_enter_credits()


func is_credits_visible() -> bool:
	return _credits_visible


func current_phase_id() -> String:
	if _phase_index < 0 or _phase_index >= PHASES.size():
		return ""
	return String(PHASES[_phase_index]["id"])


func current_time() -> float:
	return _time


func total_duration() -> float:
	return TOTAL_DURATION


func set_autoplay(enabled: bool) -> void:
	_playing = enabled and not _credits_visible


## 截图 / 测试用：ratio<0 跳到某段开头（+0.15s），传入 0..1 则跳到段内对应比例位置。
func seek_to_phase(index: int, ratio: float = -1.0) -> void:
	var clamped := clampi(index, 0, PHASES.size() - 1)
	_playing = false
	var start := float(PHASES[clamped]["start"])
	var end := float(PHASES[clamped]["end"])
	if ratio < 0.0:
		_time = start + 0.15
	else:
		_time = lerpf(start, maxf(start, end - 0.02), clampf(ratio, 0.0, 1.0))
	_apply_phase(clamped)
	_update_stage()


func final_face_progress() -> float:
	if _final_sketch == null:
		return 0.0
	return float(_final_sketch.get("face_progress"))


func finish_sequence_now() -> void:
	_finish_sequence_now()


## 主流程 Esc 层：确认框 → 演出 → 制作人员表，都被本层消费。
func handle_cancel() -> bool:
	if not visible:
		return false
	if _confirm_overlay.visible:
		_close_skip_confirm()
		return true
	if _credits_visible:
		return true
	_request_skip()
	return true


func _build_sequence() -> void:
	_sequence_builder.build_sequence()


func _build_credits() -> void:
	_credits_block.build_credits()


func _build_confirm() -> void:
	_sequence_builder.build_confirm()


func _make_circle(diameter: float, fill: Color, border: Color, border_width: int) -> PanelContainer:
	return _sequence_builder.make_circle(diameter, fill, border, border_width)


func _place_centered(control: Control, diameter: float) -> void:
	_sequence_builder.place_centered(control, diameter)


func _build_hand() -> Control:
	return _sequence_builder.build_hand()


func _apply_phase(index: int) -> void:
	_sequence_director.apply_phase(index)


func _update_stage() -> void:
	_sequence_director.update_stage()


func _layout_stage_fx() -> void:
	_sequence_director.layout_stage_fx()


func _mika_text(index: int) -> String:
	return _sequence_director.mika_text(index)


func _system_text(index: int) -> String:
	return _sequence_director.system_text(index)


func _fill_archive() -> void:
	_credits_block.fill_archive()


func _load_texture(path: String) -> Texture2D:
	return _sequence_builder.load_texture(path)


func _request_skip() -> void:
	if _credits_visible:
		return
	if _first_view:
		_open_skip_confirm()
	else:
		_finish_sequence_now()


func _open_skip_confirm() -> void:
	_confirm_message.text = "首次通关建议完整看完。\n确认跳过后，会直接进入制作人员表与通关留档。"
	_confirm_overlay.visible = true
	_confirm_cancel_button.grab_focus()


func _close_skip_confirm() -> void:
	_confirm_overlay.visible = false
	if _skip_button != null and is_instance_valid(_skip_button):
		_skip_button.grab_focus()


func _on_skip_confirmed() -> void:
	_confirm_overlay.visible = false
	_finish_sequence_now()


func _finish_sequence_now() -> void:
	if _credits_visible:
		return
	_time = TOTAL_DURATION
	_playing = false
	_enter_credits()


func _enter_credits() -> void:
	_credits_visible = true
	_playing = false
	_sheet_root.visible = false
	_credits_sheet.visible = true
	_fill_archive()
	_fit_sheets()
	if not _sequence_finished_emitted:
		_sequence_finished_emitted = true
		sequence_finished.emit()
	_return_button.grab_focus()


func _on_return_home() -> void:
	visible = false
	_playing = false
	finished.emit()


func _on_view_results() -> void:
	visible = false
	_playing = false
	results_requested.emit()


func _fit_sheets() -> void:
	_fit_sheet(_sheet_root, SHEET_SIZE)
	_fit_sheet(_credits_sheet, CREDITS_SIZE)


func _fit_sheet(control: Control, base_size: Vector2) -> void:
	if control == null:
		return
	var available := size
	if available.x <= 0.0 or available.y <= 0.0:
		available = get_viewport_rect().size
	available -= Vector2(44.0, 44.0)
	var factor := minf(1.0, minf(available.x / base_size.x, available.y / base_size.y))
	factor = maxf(factor, 0.1)
	control.pivot_offset = base_size * 0.5
	control.scale = Vector2(factor, factor)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		handle_cancel()
		get_viewport().set_input_as_handled()
