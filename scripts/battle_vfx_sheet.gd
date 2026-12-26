class_name BattleVfxSheet
extends Sprite2D
## P0 VFX 条带播放器：只按战斗 step  seek，不使用引擎进程时间。

var asset_id := ""
var elapsed := 0.0
var play_duration := 0.0
var loop := false
var anchor_offset := Vector2.ZERO
var base_scale := Vector2.ONE

var _atlas: AtlasTexture = null
var _start_frame := 0
var _frame_count := 1
var _columns := 1
var _cell_size := Vector2.ZERO
var _anchor := Vector2.ZERO
var _render_scale := 1.0

const PLAY_CAP_T1 := 0.55
const PLAY_CAP_T2 := 0.75
const PLAY_CAP_T3 := 1.0


func setup(entry: Dictionary, cue_duration: float, reduced_flash: bool, render_scale: float = 1.0, tier: int = 1) -> bool:
	asset_id = String(entry.get("asset_id", entry.get("texture", "")))
	var texture_path := String(entry.get("texture", ""))
	var metadata_path := String(entry.get("metadata", ""))
	if texture_path == "" or metadata_path == "" or not FileAccess.file_exists(metadata_path):
		return false
	var metadata = _load_json(metadata_path)
	if metadata.is_empty():
		return false
	var sheet_texture := _load_texture(texture_path)
	if sheet_texture == null:
		return false
	_atlas = AtlasTexture.new()
	_atlas.atlas = sheet_texture
	# Sprite2D.texture must be assigned to the AtlasTexture, otherwise the
	# node has no texture at all and every sheet-based VFX stays invisible.
	self.texture = _atlas
	_frame_count = maxi(1, int(metadata.get("frames", 1)))
	_columns = maxi(1, int(metadata.get("columns", 1)))
	_cell_size = Vector2(float(metadata.get("cell_w", 0)), float(metadata.get("cell_h", 0)))
	if _cell_size.x <= 0.0 or _cell_size.y <= 0.0:
		return false
	var anchor: Dictionary = metadata.get("anchor", {})
	_anchor = Vector2(float(anchor.get("x", _cell_size.x * 0.5)), float(anchor.get("y", _cell_size.y * 0.5)))
	loop = bool(metadata.get("loop", false))
	var source_fps := maxf(1.0, float(metadata.get("fps", 30)))
	var fps_scale := maxf(0.25, float(entry.get("fps_scale", 1.0)))
	var effective_fps := source_fps * fps_scale
	var source_frames := _frame_count
	_start_frame = clampi(int(entry.get("start_frame", 0)), 0, maxi(0, source_frames - 1))
	var available_frames := maxi(1, source_frames - _start_frame)
	var source_duration := float(available_frames) / effective_fps
	if loop:
		# Loops (shield/charge auras) must keep their authored 30fps speed.
		_frame_count = available_frames
		play_duration = source_duration
	elif int(entry.get("trim_frames", 0)) > 0:
		# 招式/命中专属裁剪：跳过源条带开头的空白前摇帧，只取峰值爆发段快进快出。
		_frame_count = mini(available_frames, maxi(1, int(entry.get("trim_frames", 0))))
		play_duration = float(_frame_count) / effective_fps
	else:
		# Play at the authored frame speed instead of compressing 30-160
		# frames into a 0.16-0.5s cue (which made most effects a 1-frame blink).
		var tier_cap := PLAY_CAP_T1
		if tier >= 3:
			tier_cap = PLAY_CAP_T3
		elif tier == 2:
			tier_cap = PLAY_CAP_T2
		var max_duration := maxf(maxf(0.08, cue_duration), tier_cap)
		var max_frames := maxi(1, int(floor(max_duration * effective_fps)))
		_frame_count = mini(available_frames, max_frames)
		play_duration = float(_frame_count) / effective_fps
	_render_scale = maxf(0.05, render_scale)
	scale = Vector2.ONE * _render_scale
	base_scale = scale
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	centered = false
	anchor_offset = -_anchor * _render_scale
	position = anchor_offset
	modulate = Color(0.84, 0.92, 0.90, 1.0) if reduced_flash else Color.WHITE
	seek(0.0)
	return true


func advance(step: float) -> void:
	elapsed += maxf(0.0, step)
	seek(elapsed)


func seek(time: float) -> void:
	if _atlas == null or play_duration <= 0.0:
		return
	var normalized := fmod(maxf(0.0, time) / play_duration, 1.0) if loop else clampf(time / play_duration, 0.0, 1.0)
	var index := _start_frame + mini(_frame_count - 1, int(normalized * _frame_count))
	var column := index % _columns
	var row := int(index / _columns)
	_atlas.region = Rect2(Vector2(column * _cell_size.x, row * _cell_size.y), _cell_size)


func _load_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


func _load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var imported := ResourceLoader.load(path) as Texture2D
		if imported != null:
			return imported
	if not FileAccess.file_exists(path):
		return null
	# Web .pck 虚拟文件系统下优先从字节流解码，避免 globalize_path 找不到宿主机路径。
	var bytes := FileAccess.get_file_as_bytes(path)
	if not bytes.is_empty():
		var buf_img := Image.new()
		if buf_img.load_png_from_buffer(bytes) == OK and not buf_img.is_empty():
			return ImageTexture.create_from_image(buf_img)
	if OS.has_feature("web"):
		return null
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)
