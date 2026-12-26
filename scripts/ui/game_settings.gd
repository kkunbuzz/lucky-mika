class_name LuckyGameSettings
extends RefCounted
## 全局设置（画面 / 音频 / 按键 / 语言）。
#
# 单独存 user://lucky_mika_settings.json，跟游戏存档分开：
# 存档会被"新游戏"覆盖，设置不能。
#
# 只做 PC 端要用的东西（用户 2026-11-25 拍板）：
# 分辨率、窗口模式、音量三档、UI 缩放、语言（中/英）、按键绑定、难度。

const PATH := "user://lucky_mika_settings.json"

## 语言选项：只做中文和英文。
const LANGUAGES := {"zh": "中文", "en": "English"}

## 分辨率选项（索引 → [宽, 高]）。
const RESOLUTIONS := [
	[1280, 720],
	[1600, 900],
	[1920, 1080],
	[2560, 1440],
]

const WINDOW_MODES := {"windowed": "窗口", "borderless": "无边框", "fullscreen": "全屏"}

## 触屏操控开关：auto 按设备或 Web 查询参数自动探测，on 强制开启，off 强制关闭。
const TOUCH_CONTROLS_MODES := {"auto": "自动", "on": "开启", "off": "关闭"}

## 键位表：动作 → 物理键码。默认 WASD + 空格 + Shift。
const DEFAULT_BINDINGS := {
	"move_left": KEY_A,
	"move_right": KEY_D,
	"move_up": KEY_W,
	"move_down": KEY_S,
	"jump": KEY_SPACE,
	"dash": KEY_SHIFT,
	# T1：横版清关要手动打人，J 是主键（决策 D1）。
	"attack": KEY_J,
	# 1B：投掷火球，Y / E（挪到左手 WASD 旁，配鼠标左右键时右手无需离开鼠标）。
	"throw": KEY_E,
	# 二期 2A：独立重击，RB / L。
	"heavy": KEY_L,
	# 蓄力冲击：LB / R。
	"charge": KEY_R,
	# 追猎：F / 右摇杆按下。自动贴近当前最近的敌人并出第一击。
	"follow": KEY_F,
	# 主动拳/脚切姿：Q / 手柄 LT。拳（浮空连击）↔ 脚（破防推群）瞬切并触发换姿势能。
	"stance": KEY_Q,
}

const BINDING_LABELS := {
	"move_left": "向左",
	"move_right": "向右",
	"move_up": "向前",
	"move_down": "向后",
	"jump": "跳跃",
	"dash": "翻滚",
	"attack": "攻击",
	"throw": "投掷",
	"heavy": "重击",
	"charge": "蓄力",
	"follow": "追猎",
	"stance": "切姿",
}

const DEFAULTS := {
	"resolution_index": 2,
	"window_mode": "borderless",
	"vsync": true,
	"ui_scale": 1.0,
	"volume_master": 80.0,
	"volume_bgm": 70.0,
	"volume_sfx": 90.0,
	"language": "zh",
	"difficulty": "simple",
	# 手感 / 无障碍（game-feel skill §4：这两个开关要随功能一起出，不是事后补）。
	# 震屏强度 0~1，默认 0.8；晕 3D 的人可以调到 0。
	"shake_strength": 0.8,
	# 减少闪光：把命中白闪换成静态着色（光敏，WCAG 2.3.1）。
	"reduce_flash": false,
	# 角色描边与场景轮廓光（F1）：默认开启，可在设置页「画面」中关闭。
	"actor_outline": true,
	# 选关页“全关预览”入口默认隐藏，避免首次游玩像工程版；通关第 10 关或在此开启后显示。
	"show_preview_shortcut": false,
	# 触屏虚拟操控默认自动：手机/平板或 Web ?touch=1 显现，纯桌面保持干净画面。
	"touch_controls_mode": "auto",
	# 键位迁移版本：v2 迁投掷 K→E；v3 将旧默认蓄力 U 迁至左手 R（保留玩家手动改过的其他键位）。
	"bindings_version": 3,
	"bindings": DEFAULT_BINDINGS,
}

static var _data: Dictionary = {}


static func _ensure_loaded() -> void:
	if not _data.is_empty():
		return
	_data = DEFAULTS.duplicate(true)
	if not FileAccess.file_exists(PATH):
		return
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var loaded := parsed as Dictionary
	for key in _data.keys():
		if not loaded.has(key) or loaded[key] == null:
			continue
		var def_type := typeof(_data[key])
		var val: Variant = loaded[key]
		if def_type == TYPE_BOOL and typeof(val) == TYPE_BOOL:
			_data[key] = val
		elif def_type == TYPE_STRING and typeof(val) == TYPE_STRING:
			_data[key] = val
		elif def_type in [TYPE_INT, TYPE_FLOAT] and typeof(val) in [TYPE_INT, TYPE_FLOAT]:
			_data[key] = val
	# 防止手动改动或损坏的设置文件写入越界数值导致窗口/音频异常。
	_data["resolution_index"] = clampi(int(_data.get("resolution_index", 2)), 0, RESOLUTIONS.size() - 1)
	if not WINDOW_MODES.has(String(_data.get("window_mode", "borderless"))):
		_data["window_mode"] = "borderless"
	_data["ui_scale"] = clampf(float(_data.get("ui_scale", 1.0)), 0.75, 1.25)
	_data["volume_master"] = clampf(float(_data.get("volume_master", 80.0)), 0.0, 100.0)
	_data["volume_bgm"] = clampf(float(_data.get("volume_bgm", 70.0)), 0.0, 100.0)
	_data["volume_sfx"] = clampf(float(_data.get("volume_sfx", 90.0)), 0.0, 100.0)
	_data["shake_strength"] = clampf(float(_data.get("shake_strength", 0.8)), 0.0, 1.0)
	if not LANGUAGES.has(String(_data.get("language", "zh"))):
		_data["language"] = "zh"
	if String(_data.get("difficulty", "simple")) not in ["simple", "hard"]:
		_data["difficulty"] = "simple"
	if not TOUCH_CONTROLS_MODES.has(String(_data.get("touch_controls_mode", "auto"))):
		_data["touch_controls_mode"] = "auto"
	# 键位表单独合并，避免老存档缺字段导致按键失效，并执行一次性默认键位迁移。
	_data["bindings"] = resolve_loaded_bindings(loaded)
	_data["bindings_version"] = int(DEFAULTS["bindings_version"])


## 合并磁盘读出的键位配置：兼容旧设置文件缺字段，并把 v1 旧默认投掷键 K 迁至左手 E。
static func resolve_loaded_bindings(loaded: Dictionary) -> Dictionary:
	var bindings: Dictionary = DEFAULT_BINDINGS.duplicate()
	if loaded.has("bindings") and typeof(loaded["bindings"]) == TYPE_DICTIONARY:
		var source: Dictionary = loaded["bindings"]
		for key in DEFAULT_BINDINGS.keys():
			if source.has(key) and typeof(source[key]) in [TYPE_INT, TYPE_FLOAT]:
				var code := int(source[key])
				if code > 0:
					bindings[key] = code
	var raw_ver: Variant = loaded.get("bindings_version", 1)
	var version := int(raw_ver) if typeof(raw_ver) in [TYPE_INT, TYPE_FLOAT] else 1
	if version < 2 and int(bindings.get("throw", KEY_E)) == KEY_K:
		bindings["throw"] = KEY_E
	if version < 3 and int(bindings.get("charge", KEY_R)) == KEY_U:
		bindings["charge"] = KEY_R
	return bindings


static func get_value(key: String, fallback: Variant = null) -> Variant:
	_ensure_loaded()
	if _data.has(key):
		return _data[key]
	return fallback


static func set_value(key: String, value: Variant) -> void:
	_ensure_loaded()
	_data[key] = value
	save()


static func save() -> void:
	_ensure_loaded()
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_warning("LuckyGameSettings: 无法写入 " + PATH)
		return
	file.store_string(JSON.stringify(_data, "\t"))
	file.flush()
	file.close()


## 音频总线：项目原本只有 Master，这里补 BGM / SFX 两条。
static func _ensure_buses() -> void:
	for bus_name in ["BGM", "SFX"]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var index := AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")


static func apply_audio() -> void:
	_ensure_loaded()
	_ensure_buses()
	var master_idx := AudioServer.get_bus_index("Master")
	var master := clampf(float(_data.get("volume_master", 80.0)), 0.0, 100.0) / 100.0
	AudioServer.set_bus_mute(master_idx, master <= 0.001)
	AudioServer.set_bus_volume_db(master_idx, linear_to_db(maxf(master, 0.0001)))
	var bgm_idx := AudioServer.get_bus_index("BGM")
	var bgm := clampf(float(_data.get("volume_bgm", 70.0)), 0.0, 100.0) / 100.0
	AudioServer.set_bus_mute(bgm_idx, bgm <= 0.001)
	AudioServer.set_bus_volume_db(bgm_idx, linear_to_db(maxf(bgm, 0.0001)))
	var sfx_idx := AudioServer.get_bus_index("SFX")
	var sfx := clampf(float(_data.get("volume_sfx", 90.0)), 0.0, 100.0) / 100.0
	AudioServer.set_bus_mute(sfx_idx, sfx <= 0.001)
	AudioServer.set_bus_volume_db(sfx_idx, linear_to_db(maxf(sfx, 0.0001)))


static func apply_display() -> void:
	_ensure_loaded()
	# Web 与移动端由浏览器视口或系统合成器接管画布尺寸与刷新率，调用桌面窗口接口会报错或破坏自适应缩放。
	if is_web_or_mobile():
		return
	var index := clampi(int(_data.get("resolution_index", 2)), 0, RESOLUTIONS.size() - 1)
	var size: Array = RESOLUTIONS[index]
	var mode := String(_data.get("window_mode", "borderless"))
	match mode:
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var target_size := Vector2i(int(size[0]), int(size[1]))
			DisplayServer.window_set_size(target_size)
			# 切到窗口模式时居中到当前屏幕可用区，避免切小分辨率后窗口贴在左上角或半截出屏。
			var screen := DisplayServer.window_get_current_screen()
			var usable := DisplayServer.screen_get_usable_rect(screen)
			if usable.size.x > 0 and usable.size.y > 0:
				var centered := usable.position + (usable.size - target_size) / 2
				centered.x = maxi(centered.x, usable.position.x)
				centered.y = maxi(centered.y, usable.position.y)
				DisplayServer.window_set_position(centered)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if bool(_data.get("vsync", true)) else DisplayServer.VSYNC_DISABLED)


## UI 缩放：改根 Control 的 scale（配合 1920×1080 基准分辨率）。
static func ui_scale() -> float:
	_ensure_loaded()
	return clampf(float(_data.get("ui_scale", 1.0)), 0.75, 1.25)


static func language() -> String:
	_ensure_loaded()
	return String(_data.get("language", "zh"))


## 震屏强度（0~1）：trauma 输出乘这个系数，衰减速度不变。
static func shake_strength() -> float:
	_ensure_loaded()
	return clampf(float(_data.get("shake_strength", 0.8)), 0.0, 1.0)


## 减少闪光：命中不做强白闪，改成一层静态着色。
static func reduce_flash() -> bool:
	_ensure_loaded()
	return bool(_data.get("reduce_flash", false))


## 角色描边与场景轮廓光开关（默认开启）。
static func actor_outline() -> bool:
	_ensure_loaded()
	return bool(_data.get("actor_outline", true))


## 选关页“全关预览”入口显隐：默认关闭以维持初见成品感，通关或手动开启后展示。
static func show_preview_shortcut() -> bool:
	_ensure_loaded()
	return bool(_data.get("show_preview_shortcut", false))


static func difficulty() -> String:
	_ensure_loaded()
	return String(_data.get("difficulty", "simple"))


static func set_difficulty(value: String) -> void:
	if value != "simple" and value != "hard":
		return
	set_value("difficulty", value)


## 是否运行在 Web（HTML5）或移动平台，用于屏蔽桌面独占窗口调用并切换触屏友好交互。
static func is_web_or_mobile() -> bool:
	return OS.has_feature("web") or OS.has_feature("mobile") \
		or OS.has_feature("android") or OS.has_feature("ios")


static func get_touch_controls_mode() -> String:
	_ensure_loaded()
	var mode := String(_data.get("touch_controls_mode", "auto"))
	if not TOUCH_CONTROLS_MODES.has(mode):
		return "auto"
	return mode


static func set_touch_controls_mode(mode: String) -> void:
	if not TOUCH_CONTROLS_MODES.has(mode):
		return
	set_value("touch_controls_mode", mode)


## 决定虚拟触屏叠层是否应当显示：on/off 强制覆盖，auto 按触屏设备、移动 Web 特征或 ?touch=1 判定。
static func should_show_touch_controls() -> bool:
	var mode := get_touch_controls_mode()
	if mode == "on":
		return true
	if mode == "off":
		return false
	if DisplayServer.is_touchscreen_available() or OS.has_feature("web_android") \
			or OS.has_feature("web_ios") or OS.has_feature("android") or OS.has_feature("ios"):
		return true
	if OS.has_feature("web"):
		# 仅在 Web 导出环境中访问 JavaScriptBridge，允许桌面浏览器用 ?touch=1 调试手机触控叠层。
		var forced: Variant = JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('touch') === '1'")
		if typeof(forced) == TYPE_BOOL and bool(forced):
			return true
	return false


## 取某个动作绑定的键码。
static func key_code(action: String) -> int:
	_ensure_loaded()
	var bindings: Dictionary = _data.get("bindings", DEFAULT_BINDINGS)
	return int(bindings.get(action, DEFAULT_BINDINGS.get(action, KEY_NONE)))


static func set_key_code(action: String, code: int) -> void:
	_ensure_loaded()
	var bindings: Dictionary = _data.get("bindings", DEFAULT_BINDINGS).duplicate()
	bindings[action] = code
	_data["bindings"] = bindings
	save()


## 把键码显示成人看得懂的名字。
static func key_name(code: int) -> String:
	if code == KEY_NONE:
		return "—"
	return OS.get_keycode_string(code)


## 返回带鼠标默认映射说明的动作键位显示（供设置页按键列表使用）。
static func action_display_name(action: String) -> String:
	var base := key_name(key_code(action))
	if action == "attack":
		return "%s / 左键" % base
	if action == "heavy":
		return "%s / 右键" % base
	return base
