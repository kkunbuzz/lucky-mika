class_name BattleDebugPanel
extends RefCounted
## 开发期调试入口：难度 / 场景 / 倍速 / 关卡切换与战斗日志输出。
#
# 控制器保留同名薄委托（main_v2、白盒测试与各导演的 _host._log_event 契约不变）。
# host 不做强类型，避免类引用环；host 方法/属性返回 Variant，派生局部量一律显式标类型。

const SceneType = preload("res://scripts/parallax_scenes.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func toggle_difficulty() -> void:
	var next: String = "hard" if _host.difficulty == "simple" else "simple"
	_host.difficulty = next
	if _host._difficulty_button != null:
		_host._difficulty_button.text = "难度 困难" if next == "hard" else "难度 简单"
		_host.restart(true)


## 切换视差场景（预览用）。正式流程按关卡选场景。
func set_scene(new_scene_id: String) -> void:
	if not SceneType.has(new_scene_id) or new_scene_id == _host.scene_id:
		return
	_host.scene_id = new_scene_id
	_host._field_view.rebuild(new_scene_id)
	_host._layout()
	if _host.state == "running" and _host._stage_hazards != null:
		_host._stage_hazards.spawn_for_wave(_host.wave_index)
	if _host._scene_button != null:
		_host._scene_button.text = "场景 %s" % scene_display_name(_host.scene_id)


func cycle_scene() -> void:
	var ids: Array = SceneType.ids()
	var index: int = ids.find(_host.scene_id)
	var next_scene := String(ids[(index + 1) % ids.size()])
	_host.set_scene(next_scene)
	if _host.level < 10 and _host.has_method("_music"):
		_host._music(_host.music_kind_for_scene(next_scene))


func scene_display_name(id: String) -> String:
	return SceneType.label_of(id)


func cycle_speed() -> void:
	if _host.time_scale < 1.5:
		_host.time_scale = 2.0
	elif _host.time_scale < 2.5:
		_host.time_scale = 4.0
	else:
		_host.time_scale = 1.0
	if _host._speed_button != null:
		_host._speed_button.text = "速度 ×%d" % int(_host.time_scale)


## 换关卡 → 换第三波的小 boss（docs/025）。
func cycle_level() -> void:
	var next_lvl: int = _host.level % 10 + 1
	if _host.has_method("set_final_encounter_enabled"):
		_host.set_final_encounter_enabled(next_lvl >= 10)
	_host.set_level(next_lvl)


func refresh_level_button() -> void:
	if _host._level_button == null:
		return
	_host._level_button.text = "关卡 %d" % _host.level


func log_event(text: String, _color: Color) -> void:
	# 战斗日志已经从 UI 里删掉了（docs/025 §3.3）；仅在调试构建输出到控制台。
	if OS.is_debug_build():
		print("[battle] %s" % text)
