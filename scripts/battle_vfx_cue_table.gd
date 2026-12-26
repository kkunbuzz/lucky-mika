class_name BattleVfxCueTable
extends RefCounted
## cue 表：p0_vfx_manifest.json 的载入与查询（cue / 招式 / 敌人 / 能力 / 弹道档）、
## asset 条目与贴图缓存、条目里「单值或按段数组」的取值。
# 不持有数据：manifest、asset 条目缓存、贴图缓存都属于宿主 BattleVfxDirector，
# 本类只做查询与缓存写入。host 不做强类型，且只持弱引用（WeakRef），
# 避免与宿主形成 RefCounted 环而在退出时泄漏。

var _host_ref: WeakRef = null


func initialize(host) -> void:
	_host_ref = weakref(host)


## 读 manifest；文件缺失或解析失败都返回空表。
func load_manifest() -> Dictionary:
	var _host = _host_ref.get_ref()
	var path := String(_host.MANIFEST_PATH)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


func manifest() -> Dictionary:
	var _host = _host_ref.get_ref()
	if _host._manifest.is_empty():
		_host._manifest = load_manifest()
	return _host._manifest


func cue_spec(cue_id: String) -> Dictionary:
	var cues: Dictionary = manifest().get("cues", {})
	return cues.get(cue_id, {})


func resolve_move(move_id: String, phase: String = "hit", hit_index: int = 1) -> String:
	var entry := move_entry(move_id)
	if phase == "active" and entry.get("active_cues", []) is Array:
		var active_cues: Array = entry.get("active_cues", [])
		if not active_cues.is_empty():
			return String(active_cues[clampi(hit_index - 1, 0, active_cues.size() - 1)])
	var key := phase + "_cue"
	return String(entry.get(key, entry.get("hit_cue", "impact.light.player")))


func move_entry(move_id: String) -> Dictionary:
	return manifest().get("move_vfx", {}).get(move_id, {})


func resolve_enemy(enemy_key: String, phase: String = "role") -> String:
	var entry: Dictionary = manifest().get("enemy_vfx", {}).get(enemy_key, {})
	var key := phase + "_cue"
	if entry.has(key):
		return String(entry[key])
	return String(entry.get("role_cue", "impact.light.enemy"))


func resolve_ability(ability: String) -> String:
	return String(manifest().get("ability_vfx", {}).get(ability, {}).get("warning_cue", ""))


func projectile_profile(hostile: bool) -> Dictionary:
	var side := "enemy" if hostile else "player"
	return manifest().get("projectile_profiles", {}).get(side, {})


## asset 条目（带贴图资源），按 asset_id 缓存。
func asset_entry(asset_id: String) -> Dictionary:
	var _host = _host_ref.get_ref()
	if _host._sheet_entries.has(asset_id):
		return _host._sheet_entries[asset_id]
	var source: Dictionary = manifest().get("asset_sheets", {}).get(asset_id, {})
	if source.is_empty():
		return {}
	var entry := source.duplicate()
	entry["asset_id"] = asset_id
	var texture_path := String(entry.get("texture", ""))
	if texture_path != "":
		entry["texture_resource"] = load_texture_cached(texture_path)
	_host._sheet_entries[asset_id] = entry
	return entry


func load_texture_cached(path: String) -> Texture2D:
	var _host = _host_ref.get_ref()
	if _host._texture_cache.has(path):
		return _host._texture_cache[path]
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = ResourceLoader.load(path) as Texture2D
	if texture == null and FileAccess.file_exists(path):
		# Web .pck 虚拟文件系统下优先字节流解码，再回退桌面绝对路径读取。
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var buf_img := Image.new()
			if buf_img.load_png_from_buffer(bytes) == OK and not buf_img.is_empty():
				texture = ImageTexture.create_from_image(buf_img)
		if texture == null and not OS.has_feature("web"):
			var image := Image.load_from_file(path)
			if image == null or image.is_empty():
				image = Image.load_from_file(ProjectSettings.globalize_path(path))
			if image != null and not image.is_empty():
				texture = ImageTexture.create_from_image(image)
	_host._texture_cache[path] = texture
	return texture


func entry_vec2(entry: Dictionary, key: String, fallback: Vector2) -> Vector2:
	var value = entry.get(key, null)
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return fallback


func entry_vec2_indexed(entry: Dictionary, list_key: String, single_key: String, index: int, fallback: Vector2) -> Vector2:
	var values = entry.get(list_key, [])
	if values is Array and not values.is_empty():
		var item = values[clampi(index - 1, 0, values.size() - 1)]
		if item is Array and item.size() >= 2:
			return Vector2(float(item[0]), float(item[1]))
	return entry_vec2(entry, single_key, fallback)


func entry_float_indexed(entry: Dictionary, list_key: String, single_key: String, index: int, fallback: float) -> float:
	var values = entry.get(list_key, [])
	if values is Array and not values.is_empty():
		return float(values[clampi(index - 1, 0, values.size() - 1)])
	return float(entry.get(single_key, fallback))
