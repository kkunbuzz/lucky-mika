class_name BattleActorSheetTable
extends RefCounted
## 动作表与帧表构建：条带解析、旧 24 帧 / 新版敌人布局 / 米卡 45 格帧表、独立动作条带注入、贴图加载。
#
# 不持有节点：sprite、帧表缓存与全部字段都属于宿主 battle_actor.gd，本类只经 _host 读写。
# 宿主不做强类型，经 _host 取到的值都是 Variant，派生局部量一律显式标类型（不能 :=）。

var _host = null


func initialize(host) -> void:
	_host = host


## 找条带：优先用角色自己的，画还没出就退回 boss 占位条带。
func resolve_sheet(key: String) -> Dictionary:
	var path: String = String(_host.SHEET_PATHS.get(key, ""))
	if path != "" and resource_available(path):
		var cell: int = int(_host.CELL_SIZES.get(key, _host.FRAME_SIZE))
		if key != "mika":
			var layout: Dictionary = enemy_action_layout(key)
			if not layout.is_empty() and layout.has("frame_size"):
				var declared_cell: int = int(layout.get("frame_size", cell))
				if declared_cell == 160 or declared_cell == 256 or declared_cell == 320:
					var tex: Texture2D = load_texture(path)
					if tex != null and tex.get_height() == declared_cell:
						cell = declared_cell
		return {"path": path, "cell": cell, "key": key, "placeholder": false}
	var fallback_path: String = String(_host.SHEET_PATHS.get(_host.SHEET_FALLBACK, ""))
	if fallback_path != "" and resource_available(fallback_path):
		return {"path": fallback_path, "cell": int(_host.CELL_SIZES.get(_host.SHEET_FALLBACK, _host.FRAME_SIZE)),
			"key": _host.SHEET_FALLBACK, "placeholder": true}
	return {"path": "", "cell": int(_host.CELL_SIZES.get(key, _host.FRAME_SIZE)), "key": key, "placeholder": false}


## 装条带并建帧表。
func apply_sheet(key: String, resume_animation: StringName = &"", keep_action: StringName = &"") -> void:
	_host._requested_sheet_key = key
	var resolved: Dictionary = resolve_sheet(key)
	_host._cell_size = int(resolved["cell"])
	_host.unit_cell_size = _host._cell_size
	_host._sheet_key = String(resolved.get("key", key))
	_host._visual_is_placeholder = bool(resolved.get("placeholder", false))
	_host.sprite.modulate = _host.PLACEHOLDER_MODULATE if _host._visual_is_placeholder else Color.WHITE
	if _host._visual_is_placeholder and not _host._placeholder_warned.has(key):
		_host._placeholder_warned[key] = true
		push_warning("角色缺少独立条带，使用 Boss 占位：%s" % key)
	_host._independent_actions.clear()
	var path: String = String(resolved["path"])
	if path == "":
		_host.sprite.sprite_frames = null
		_host._active_action = &""
		return
	var texture: Texture2D = load_texture(path)
	if texture == null:
		_host.sprite.sprite_frames = null
		_host._active_action = &""
		return
	var frames := SpriteFrames.new()
	var frame_size: int = _host._cell_size
	_host._uses_enemy_action_layout = false
	_host._base_art_faces_right = bool(_host.BASE_ART_FACES_RIGHT.get(_host._sheet_key, true))
	if _host._sheet_key == "mika":
		add_mika_base_animations(frames, texture, frame_size)
	else:
		var enemy_layout: Dictionary = enemy_action_layout(_host._sheet_key)
		if enemy_layout.is_empty() or not enemy_layout_is_valid(enemy_layout, texture, frame_size):
			if not enemy_layout.is_empty():
				push_warning("敌人动作布局无效，退回旧 24 帧格式：%s" % key)
			# 没有新版清单的敌人继续遵守旧 24 帧契约：
			# idle 4 / walk 6 / attack 4 / hurt 3 / down 4 / cast 3
			add_animation(frames, texture, "idle", [0, 1, 2, 3], 4.0, true, frame_size)
			add_animation(frames, texture, "walk", [4, 5, 6, 7, 8, 9], 8.0, true, frame_size)
			add_animation(frames, texture, "attack", [10, 11, 12, 13], 10.0, false, frame_size)
			add_animation(frames, texture, "hurt", [14, 15, 16], 10.0, false, frame_size)
			add_animation(frames, texture, "down", [17, 18, 19, 20], 7.0, false, frame_size)
			add_animation(frames, texture, "cast", [21, 22, 23], 12.0, false, frame_size)
		else:
			frame_size = int(enemy_layout.get("frame_size", frame_size))
			_host._cell_size = frame_size
			_host.unit_cell_size = frame_size
			_host._uses_enemy_action_layout = true
			_host._base_art_faces_right = bool(enemy_layout.get("art_faces_right", true))
			add_enemy_layout_animations(frames, texture, frame_size, enemy_layout)
	add_independent_actions(frames, key, frame_size)
	_host.sprite.sprite_frames = frames

	# 换贴图时如果独立动作还在播，连动画名一起保留；否则回到换贴图前的状态。
	if keep_action != &"" and _host._independent_actions.has(String(keep_action)):
		_host._active_action = keep_action
		_host.sprite.play(keep_action)
	elif resume_animation != &"" and frames.has_animation(resume_animation):
		_host._active_action = &""
		_host.sprite.play(resume_animation)
		if not has_independent_action(resume_animation):
			_host._set_base_flip()
	else:
		_host._active_action = &""
		_host.sprite.play("idle")
		_host._set_base_flip()
	_host._layout_nodes()
	if _host.has_enemy_rig():
		_host.sprite.self_modulate = Color(1.0, 1.0, 1.0, 0.0)


func enemy_action_layout(key: String) -> Dictionary:
	if _host._enemy_layouts_cache.is_empty():
		var file := FileAccess.open(_host.ENEMY_ACTION_LAYOUTS_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				var parsed_dict: Dictionary = parsed
				var characters: Dictionary = parsed_dict.get("characters", {})
				if typeof(characters) == TYPE_DICTIONARY:
					_host._enemy_layouts_cache = characters
	var entry: Dictionary = _host._enemy_layouts_cache.get(key, {})
	return entry


## 新布局必须覆盖基础动作，且每段帧都落在贴图范围内；坏清单一律回退旧格式。
## 兼容 160px 旧条带与 M5b 升级后的 256px 条带：按布局声明的 frame_size 与实际贴图高度校验。
func enemy_layout_is_valid(layout: Dictionary, texture: Texture2D, frame_size: int) -> bool:
	if texture == null:
		return false
	var declared_size: int = int(layout.get("frame_size", frame_size))
	if declared_size != 160 and declared_size != 256 and declared_size != 320:
		return false
	if texture.get_height() != declared_size:
		return false
	# 若外部传入明确格宽与布局不一致，仅在贴图确为已升级 256px 时放行（供 160→256 平滑晋升）。
	if declared_size != frame_size and not (declared_size == 256 and frame_size == 160):
		return false
	var animations: Variant = layout.get("animations")
	if typeof(animations) != TYPE_DICTIONARY:
		return false
	var animation_map: Dictionary = animations
	var available_frames: int = int(texture.get_width() / float(declared_size))
	for action in _host.ENEMY_REQUIRED_ANIMATIONS:
		if not animation_map.has(action):
			return false
	for action in animation_map.keys():
		var spec: Variant = animation_map[action]
		if typeof(spec) != TYPE_DICTIONARY:
			return false
		var spec_dict: Dictionary = spec
		var start: int = int(spec_dict.get("start", -1))
		var count: int = int(spec_dict.get("frames", 0))
		var speed: float = float(spec_dict.get("speed", 0.0))
		if start < 0 or count <= 0 or speed <= 0.0 or start + count > available_frames:
			return false
	return true


func add_enemy_layout_animations(frames: SpriteFrames, texture: Texture2D, frame_size: int, layout: Dictionary) -> void:
	var animations: Dictionary = layout.get("animations", {})
	if typeof(animations) != TYPE_DICTIONARY:
		_host._uses_enemy_action_layout = false
		return
	for action in animations.keys():
		var spec: Dictionary = animations[action]
		if typeof(spec) != TYPE_DICTIONARY:
			continue
		var start: int = int(spec.get("start", 0))
		var count: int = int(spec.get("frames", 0))
		if count <= 0:
			continue
		var indices: Array = []
		for index in range(start, start + count):
			indices.append(index)
		add_animation(
			frames,
			texture,
			StringName(action),
			indices,
			float(spec.get("speed", 10.0)),
			bool(spec.get("loop", false)),
			frame_size,
		)


func add_mika_base_animations(frames: SpriteFrames, texture: Texture2D, frame_size: int) -> void:
	for action in _host.MIKA_BASE_LAYOUT.keys():
		var spec: Dictionary = _host.MIKA_BASE_LAYOUT[action]
		var start: int = int(spec["start"])
		var count: int = int(spec["frames"])
		var indices: Array = []
		for index in range(start, start + count):
			indices.append(index)
		add_animation(
			frames,
			texture,
			StringName(action),
			indices,
			float(spec["speed"]),
			bool(spec["loop"]),
			frame_size,
		)


## 独立条带是横向排布，帧数按贴图宽度 / 格子宽度推算；高度沿用格子尺寸。
func add_independent_actions(frames: SpriteFrames, key: String, frame_size: int) -> void:
	var strip_paths: Dictionary = _host.action_strip_paths
	for action in strip_paths.keys():
		var action_name: StringName = StringName(action)
		var action_str: String = String(action_name)
		# 只给当前角色挂它自己的动作，避免米卡的七套条带污染每个敌人；
		# boss99 占位键不抢挂 boss99_p1_* / boss99_p2_* 变体条带。
		if action_str != key and not action_str.begins_with(key + "_"):
			continue
		if key == "boss99" and (action_str.begins_with("boss99_p1_") or action_str.begins_with("boss99_p2_")):
			continue
		var path: String = String(strip_paths[action])
		if path == "" or not resource_available(path):
			continue
		var texture: Texture2D = load_texture(path)
		if texture == null:
			continue
		# 强守卫：项目内正式独立条带（res://）的格高必须与当前角色主条带 frame_size 严格一致，
		# 临时测试图亦禁止把 160px 旧规格混入 256px+ 角色，彻底杜绝旧美术错切露馅。
		var is_project_asset: bool = path.begins_with("res://")
		var legacy_size_mismatch: bool = texture.get_height() < 256 and frame_size >= 256
		if (is_project_asset and texture.get_height() != frame_size) or legacy_size_mismatch or texture.get_width() < frame_size:
			push_warning("忽略格高不匹配的独立条带 %s (%dx%d != %d): %s" % [
				action_str, texture.get_width(), texture.get_height(), frame_size, path
			])
			continue
		var count: int = maxi(1, int(texture.get_width() / float(frame_size)))
		var stride: int = maxi(1, int(_host.ACTION_FRAME_STRIDES.get(action_str, 1))) if count >= 16 else 1
		frames.add_animation(action_name)
		frames.set_animation_speed(action_name, float(_host.ACTION_STRIP_SPEEDS.get(action, 10.0)))
		frames.set_animation_loop(action_name, String(action) in _host.ACTION_STRIP_LOOPS)
		for index in range(0, count, stride):
			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2(index * frame_size, 0, frame_size, frame_size)
			frames.add_frame(action_name, atlas)
		_host._independent_actions[String(action_name)] = true


func resource_available(path: String) -> bool:
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)


func load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var imported := ResourceLoader.load(path) as Texture2D
		if imported != null:
			return imported
	if not FileAccess.file_exists(path):
		return null
	# 优先通过 FileAccess 字节流解码：同时兼容 Web .pck 虚拟文件系统与测试用 user:// 临时 PNG。
	var bytes := FileAccess.get_file_as_bytes(path)
	if not bytes.is_empty():
		var buf_img := Image.new()
		if buf_img.load_png_from_buffer(bytes) == OK and not buf_img.is_empty():
			return ImageTexture.create_from_image(buf_img)
	if OS.has_feature("web"):
		return null
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		var global_path := ProjectSettings.globalize_path(path)
		if global_path != path:
			image = Image.load_from_file(global_path)
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


## 测试 / 后续美术管线可以替换独立条带路径；已经配置过的角色会立即重建帧表。
func set_action_strip_paths(overrides: Dictionary) -> void:
	for key in overrides.keys():
		_host.action_strip_paths[String(key)] = String(overrides[key])
	if _host.sprite != null and _host.sprite.sprite_frames != null and _host.unit_key != "":
		set_sheet(_host.unit_key)


func has_independent_action(action: StringName) -> bool:
	return _host._independent_actions.has(String(action)) and _host.sprite != null \
		and _host.sprite.sprite_frames != null and _host.sprite.sprite_frames.has_animation(action)


func action_frame_count(action: StringName) -> int:
	if not has_independent_action(action):
		return 0
	return _host.sprite.sprite_frames.get_frame_count(action)


func is_placeholder_visual() -> bool:
	return _host._visual_is_placeholder


## 换贴图：Boss 切形态时用。保留当前动作，不打断演出。
func set_sheet(key: String) -> void:
	if _host.sprite == null:
		return
	var previous: StringName = &"idle"
	if _host.sprite.sprite_frames != null and _host.sprite.animation != "":
		previous = _host.sprite.animation
	# 关键修复：重建总条带时必须把已注入的独立动作一起带过去，
	# 不能让 Boss 切形态 / 换贴图把招式动画静默清掉。
	apply_sheet(key, previous, _host._active_action)


func add_animation(frames: SpriteFrames, texture: Texture2D, animation: StringName, indices: Array, speed: float, loop: bool, frame_size: int) -> void:
	frames.add_animation(animation)
	frames.set_animation_speed(animation, speed)
	frames.set_animation_loop(animation, loop)
	for index in indices:
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(int(index) * frame_size, 0, frame_size, frame_size)
		frames.add_frame(animation, atlas)
