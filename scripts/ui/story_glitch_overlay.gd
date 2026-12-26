class_name LuckyStoryGlitchOverlay
extends Control
## 第 5 关「旧代码边境城」入场故障：短促卡顿 + 黑白代码报错闪烁。
##
## 叙事目标是让玩家感到“梦境设备正在加载一段被遗弃的旧代码”，
## 而不是单纯做一次屏闪。减少闪光模式下改为低对比度暗场与错位，
## 不出现大面积白闪（WCAG 2.3.1）。

signal finished()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")

const NORMAL_DURATION := 1.30
const REDUCED_DURATION := 1.05

## [时间点, 黑场透明度, 白闪透明度, 错位像素, 代码文字透明度, 故障条]
const NORMAL_FRAMES: Array = [
	[0.00, 0.88, 0.00, 0.0, 1.0, false],
	[0.05, 0.08, 0.62, 8.0, 1.0, true],
	[0.10, 0.98, 0.00, 0.0, 0.0, false],
	[0.20, 0.12, 0.00, 7.0, 1.0, true],
	[0.28, 0.00, 0.00, 0.0, 0.0, false],
	[0.38, 0.95, 0.00, 0.0, 1.0, true],
	[0.46, 0.05, 0.44, 12.0, 0.0, true],
	[0.54, 0.90, 0.00, 0.0, 1.0, false],
	[0.66, 0.22, 0.00, 6.0, 0.7, true],
	[0.78, 0.88, 0.00, 0.0, 0.0, false],
	[0.90, 0.30, 0.00, 4.0, 1.0, true],
	[1.02, 0.72, 0.00, 0.0, 0.0, false],
	[1.16, 0.00, 0.00, 0.0, 0.0, false],
]

## 减少闪光：只保留暗场和两次轻微错位，不出现白闪。
const REDUCED_FRAMES: Array = [
	[0.00, 0.52, 0.00, 0.0, 1.0, false],
	[0.18, 0.34, 0.00, 0.0, 1.0, true],
	[0.42, 0.58, 0.00, 0.0, 0.0, false],
	[0.64, 0.30, 0.00, 0.0, 1.0, true],
	[0.86, 0.48, 0.00, 0.0, 0.0, false],
	[1.02, 0.00, 0.00, 0.0, 0.0, false],
]

const CODE_LINES: Array[String] = [
	"LEGACY_BORDER_05 :: mount -r /old/edge",
	"verify checksum ................ FAIL",
	"asset manifest ................. 0x5F2A",
	"rollback request ............... DENIED",
	"handoff source ................. UNKNOWN",
	"loading border city ............ ####",
	"// 旧代码拒绝被修补。",
]

const BAR_SPECS: Array = [
	[0.12, 0.34, 0.55, 0.34, 4],
	[0.31, 0.61, 0.30, 0.26, 6],
	[0.55, 0.22, 0.72, 0.30, 3],
	[0.73, 0.48, 0.42, 0.24, 5],
	[0.84, 0.66, 0.22, 0.28, 3],
]

var reduced_flash := false

var _running := false
var _elapsed := 0.0
var _duration := NORMAL_DURATION
var _frames: Array = NORMAL_FRAMES
var _frame_index := -1
var _current_jitter := 0.0
var _black: ColorRect = null
var _flash: ColorRect = null
var _code_root: VBoxContainer = null
var _bars: Array[ColorRect] = []
var _jitter_target: Control = null
var _jitter_origin := Vector2.ZERO
var _sfx: Callable = Callable()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	_build()
	resized.connect(_layout)
	call_deferred("_layout")


func _build() -> void:
	_black = ColorRect.new()
	_black.name = "GlitchBlack"
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.color = Color.BLACK
	_black.modulate.a = 0.0
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.z_index = 0
	add_child(_black)

	_code_root = VBoxContainer.new()
	_code_root.name = "GlitchCode"
	_code_root.add_theme_constant_override("separation", 3)
	_code_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_code_root.z_index = 2
	add_child(_code_root)
	var font := ThemeType.make_story_system_font()
	for index in range(CODE_LINES.size()):
		var line := Label.new()
		line.text = String(CODE_LINES[index])
		line.add_theme_font_override("font", font)
		line.add_theme_font_size_override("font_size", 20 if index < 6 else 23)
		var tone := ThemeType.COLOR_MINT_LIGHT if index % 3 != 2 else ThemeType.COLOR_CORAL_LIGHT
		if index == 6:
			tone = ThemeType.COLOR_CREAM_LIGHT
		line.add_theme_color_override("font_color", tone)
		line.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
		line.add_theme_constant_override("outline_size", 5)
		_code_root.add_child(line)

	for spec in BAR_SPECS:
		var bar := ColorRect.new()
		bar.name = "GlitchBar"
		bar.color = Color(0.78, 0.98, 0.94, 0.0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.z_index = 3
		add_child(bar)
		_bars.append(bar)

	_flash = ColorRect.new()
	_flash.name = "GlitchWhite"
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(0.96, 1.0, 0.98)
	_flash.modulate.a = 0.0
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.z_index = 4
	add_child(_flash)


func _layout() -> void:
	if _code_root == null:
		return
	_code_root.position = Vector2(size.x * 0.18, size.y * 0.28)
	_code_root.size = Vector2(size.x * 0.64, size.y * 0.44)
	for index in range(_bars.size()):
		var spec: Array = BAR_SPECS[index]
		var bar := _bars[index]
		bar.position = Vector2(size.x * float(spec[1]), size.y * float(spec[0]))
		bar.size = Vector2(size.x * float(spec[2]), float(spec[4]))


## 播放故障；target 会被短暂错位抖动，结束后恢复原位置。
func play(target: Control = null, reduced: bool = false, sfx: Callable = Callable()) -> void:
	stop()
	reduced_flash = reduced
	_frames = REDUCED_FRAMES if reduced else NORMAL_FRAMES
	_duration = REDUCED_DURATION if reduced else NORMAL_DURATION
	_jitter_target = target
	if _jitter_target != null:
		_jitter_origin = _jitter_target.position
	_sfx = sfx
	_running = true
	_elapsed = 0.0
	_frame_index = -1
	visible = true
	set_process(true)
	_layout()
	_apply_frame(0)
	_frame_index = 0
	if _sfx.is_valid():
		_sfx.call("phase_shift")


func advance(delta: float) -> void:
	if not _running:
		return
	_elapsed += delta
	var index := _frame_for(_elapsed)
	if index != _frame_index:
		_frame_index = index
		_apply_frame(index)
	if _current_jitter > 0.0 and _jitter_target != null:
		var wobble := _elapsed * 92.0
		_jitter_target.position = _jitter_origin + Vector2(
			sin(wobble * 1.31) * _current_jitter,
			cos(wobble * 1.87) * _current_jitter * 0.42)
	if _elapsed >= _duration:
		_finish()


func stop() -> void:
	_running = false
	set_process(false)
	visible = false
	_elapsed = 0.0
	_frame_index = -1
	_current_jitter = 0.0
	if _black != null:
		_black.modulate.a = 0.0
	if _flash != null:
		_flash.modulate.a = 0.0
	if _code_root != null:
		_code_root.modulate.a = 0.0
	for bar in _bars:
		_set_bar_alpha(bar, 0.0)
	if _jitter_target != null and is_instance_valid(_jitter_target):
		_jitter_target.position = _jitter_origin
	_jitter_target = null


func is_running() -> bool:
	return _running


func flash_count() -> int:
	var count := 0
	for frame in _frames:
		if float(frame[2]) > 0.01:
			count += 1
	return count


func max_white_alpha() -> float:
	var maximum := 0.0
	for frame in _frames:
		maximum = maxf(maximum, float(frame[2]))
	return maximum


func max_black_alpha() -> float:
	var maximum := 0.0
	for frame in _frames:
		maximum = maxf(maximum, float(frame[1]))
	return maximum


func _process(delta: float) -> void:
	advance(delta)


func _finish() -> void:
	stop()
	finished.emit()


func _frame_for(time: float) -> int:
	var last := 0
	for index in range(_frames.size()):
		if float(_frames[index][0]) <= time + 0.0001:
			last = index
		else:
			break
	return last


func _apply_frame(index: int) -> void:
	if index < 0 or index >= _frames.size():
		return
	var frame: Array = _frames[index]
	if _black != null:
		_black.modulate.a = float(frame[1])
	if _flash != null:
		_flash.modulate.a = float(frame[2])
	_current_jitter = float(frame[3])
	if _code_root != null:
		_code_root.modulate.a = float(frame[4])
	var show_bars := bool(frame[5])
	for bar_index in range(_bars.size()):
		var alpha := float(BAR_SPECS[bar_index][3]) if show_bars else 0.0
		_set_bar_alpha(_bars[bar_index], alpha)


func _set_bar_alpha(bar: ColorRect, alpha: float) -> void:
	var color := bar.color
	color.a = alpha
	bar.color = color
