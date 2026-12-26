class_name LuckySaveManager
extends RefCounted

const SAVE_PATH := "user://lucky_mika_mvp_save.json"
const SAVE_TMP_PATH := "user://lucky_mika_mvp_save.json.tmp"


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


static func save_game(data: Dictionary) -> bool:
	var payload := JSON.stringify(data, "\t")
	# Web 端 user:// 位于 Emscripten IDBFS，globalize_path + rename_absolute 易触发虚拟文件系统边界异常；
	# 浏览器直接写正式路径，桌面端保留临时文件原子替换防止断电截断。
	if not OS.has_feature("web"):
		var tmp_file := FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
		if tmp_file != null:
			tmp_file.store_string(payload)
			tmp_file.flush()
			tmp_file.close()
			var src := ProjectSettings.globalize_path(SAVE_TMP_PATH)
			var dst := ProjectSettings.globalize_path(SAVE_PATH)
			if DirAccess.rename_absolute(src, dst) == OK:
				return true
			DirAccess.remove_absolute(src)
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("LuckySaveManager.save_game: cannot open %s" % SAVE_PATH)
		return false
	file.store_string(payload)
	file.flush()
	file.close()
	return true


static func load_game() -> Dictionary:
	if not has_save():
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_error("LuckySaveManager.load_game: cannot open %s" % SAVE_PATH)
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("LuckySaveManager.load_game: save JSON is invalid")
		return {}
	return parsed as Dictionary


static func delete_save() -> void:
	if not has_save():
		return
	# 优先通过 user:// 虚拟目录删档（兼容 Web IDBFS 与桌面端），失败再退回绝对路径删除。
	var user_dir := DirAccess.open("user://")
	if user_dir != null and user_dir.remove(SAVE_PATH.get_file()) == OK:
		return
	if DirAccess.remove_absolute(SAVE_PATH) == OK:
		return
	if not OS.has_feature("web"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
