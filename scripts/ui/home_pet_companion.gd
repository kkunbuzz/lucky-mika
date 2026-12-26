class_name HomePetCompanion
extends RefCounted
## 家猫与已解锁伙伴陪伴：
## - 家猫：idle / groom / sleep 三条独立条带（缺图回退战斗小白猫 idle）、靠近轻反应、
##   以及「E / 点击摸猫」的弹跳撒娇、粉色像素爱心粒子与柔声猫叫音效（纯动作/粒子/音效表达，不弹解释文字）；
## - 已解锁伙伴（哈士奇 / 鲨鲨）：累计在实战中召唤过对应伙伴后入住客厅，与小白猫共同陪伴并支持轻拍互动。
#
# host 不做强类型，避免类引用环（同其他导演）；host 常量/属性访问返回 Variant，
# 派生局部量一律显式标类型。

var _host = null

var anchor: Node2D = null
var sprite: AnimatedSprite2D = null
var clock := 0.0
var cell_size := 160.0
var sprite_scale := 0.38
var base_y := -60.0
var content_height := 148.0
var content_center_x := 80.0
var content_bottom := 154.0
var state := "idle"
var anims: Dictionary = {}
var groom_timer := 20.0
var far_timer := 0.0
var rng := RandomNumberGenerator.new()
## 仅预览/测试用：{"idle": path, "groom": path, "sleep": path}，未验收前不接正式目录。
var home_cat_strips: Dictionary = {}

## 摸猫与客厅伙伴互动状态（零文字，纯动作/粒子/音效反馈）。
var pet_count := 0
var unlocked_companions: Array[String] = []
var companions: Dictionary = {}

var _hop_timer := 0.0
var _happy_timer := 0.0
var _hearts_canvas: _PetHeartsCanvas = null


func initialize(host) -> void:
	_host = host


func build() -> void:
	rng.seed = 20261205
	groom_timer = rng.randf_range(14.0, 24.0)
	var frames := SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")
	var custom_idle := add_strip(frames, "idle", strip_path("idle"), true)
	if custom_idle:
		add_strip(frames, "groom", strip_path("groom"), false)
		add_strip(frames, "sleep", strip_path("sleep"), true)
	else:
		add_battle_cat_idle(frames)
	var target_height: float = _host.CAT_TARGET_HEIGHT
	sprite_scale = target_height / maxf(1.0, content_height)
	base_y = -content_bottom * sprite_scale
	anchor = Node2D.new()
	anchor.name = "HomeCat"
	var world: Node2D = _host._world
	world.add_child(anchor)
	sprite = AnimatedSprite2D.new()
	sprite.name = "CatIdle"
	sprite.sprite_frames = frames
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * sprite_scale
	sprite.position = Vector2(-content_center_x * sprite_scale, base_y)
	anchor.add_child(sprite)
	sprite.animation_finished.connect(on_animation_finished)
	sprite.play("idle")

	_hearts_canvas = _PetHeartsCanvas.new()
	_hearts_canvas.name = "PetHearts"
	_hearts_canvas.z_index = 6
	anchor.add_child(_hearts_canvas)

	_build_extra_companion("dog", "HomeDog", String(_host.DOG_SHEET), float(_host.DOG_TARGET_HEIGHT), false)
	_build_extra_companion("shark", "HomeShark", String(_host.SHARK_SHEET), float(_host.SHARK_TARGET_HEIGHT), true)


func _build_extra_companion(key: String, node_name: String, sheet_path: String,
		target_height: float, flip_h: bool) -> void:
	var frames := SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")
	var cell: int = int(_host.COMPANION_CELL)
	var frame_count: int = int(_host.COMPANION_IDLE_FRAMES)
	var metrics := {"height": 120.0, "center_x": float(cell) * 0.5, "bottom": float(cell) - 6.0}
	var loaded_sheet := _load_texture_safe(sheet_path)
	if loaded_sheet != null:
		frames.add_animation("idle")
		frames.set_animation_loop("idle", true)
		frames.set_animation_speed("idle", 4.5)
		for index in range(frame_count):
			var atlas := AtlasTexture.new()
			atlas.atlas = loaded_sheet
			atlas.region = Rect2(float(index * cell), 0.0, float(cell), float(cell))
			frames.add_frame("idle", atlas)
		metrics = _measure_frame_metrics(loaded_sheet, cell)

	var c_scale := target_height / maxf(1.0, float(metrics["height"]))
	var c_base_y := -float(metrics["bottom"]) * c_scale
	var c_anchor := Node2D.new()
	c_anchor.name = node_name
	c_anchor.visible = false
	var world: Node2D = _host._world
	world.add_child(c_anchor)

	var shadow := Polygon2D.new()
	shadow.name = "GroundShadow"
	var shadow_points: PackedVector2Array = _host._ellipse_points(Vector2(36.0, 10.0), 20)
	shadow.polygon = shadow_points
	shadow.color = Color(0.02, 0.04, 0.05, 0.22)
	shadow.position = Vector2(0.0, -2.0)
	shadow.z_index = -1
	c_anchor.add_child(shadow)

	var c_sprite := AnimatedSprite2D.new()
	c_sprite.name = "CompanionIdle"
	c_sprite.sprite_frames = frames
	c_sprite.centered = false
	c_sprite.flip_h = flip_h
	c_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	c_sprite.scale = Vector2.ONE * c_scale
	var cx := float(cell) - float(metrics["center_x"]) if flip_h else float(metrics["center_x"])
	c_sprite.position = Vector2(-cx * c_scale, c_base_y)
	c_anchor.add_child(c_sprite)
	if frames.has_animation("idle"):
		c_sprite.play("idle")

	var hearts := _PetHeartsCanvas.new()
	hearts.name = "CompanionHearts"
	hearts.z_index = 6
	c_anchor.add_child(hearts)

	companions[key] = {
		"anchor": c_anchor,
		"sprite": c_sprite,
		"hearts": hearts,
		"scale": c_scale,
		"base_y": c_base_y,
		"base_x": c_sprite.position.x,
		"target_height": target_height,
		"hop_timer": 0.0,
		"happy_timer": 0.0,
		"pet_count": 0,
	}


func strip_path(anim_name: String) -> String:
	if home_cat_strips.has(anim_name):
		return String(home_cat_strips[anim_name])
	match anim_name:
		"idle":
			return String(_host.HOME_CAT_IDLE)
		"groom":
			return String(_host.HOME_CAT_GROOM)
		"sleep":
			return String(_host.HOME_CAT_SLEEP)
	return ""


func add_strip(frames: SpriteFrames, anim_name: String, path: String,
		should_loop: bool) -> bool:
	var texture := _load_texture_safe(path)
	if texture == null:
		return false
	var cell := texture.get_height()
	if cell <= 0:
		return false
	var count := int(round(float(texture.get_width()) / float(cell)))
	if count <= 0:
		return false
	frames.add_animation(anim_name)
	frames.set_animation_loop(anim_name, should_loop)
	var speed := 5.0
	match anim_name:
		"groom":
			speed = 7.0
		"sleep":
			speed = 3.5
	frames.set_animation_speed(anim_name, speed)
	for index in range(count):
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(float(index * cell), 0.0, float(cell), float(cell))
		frames.add_frame(anim_name, atlas)
	anims[anim_name] = {"frames": count, "loop": should_loop}
	if anim_name == "idle":
		cell_size = float(cell)
		measure_frame(texture, cell)
	return true


func add_battle_cat_idle(frames: SpriteFrames) -> void:
	var sheet_path: String = _host.CAT_SHEET
	var sheet := _load_texture_safe(sheet_path)
	if sheet == null:
		return
	var cell: int = _host.CAT_CELL
	var frame_count: int = _host.CAT_IDLE_FRAME_COUNT
	frames.add_animation("idle")
	frames.set_animation_loop("idle", true)
	frames.set_animation_speed("idle", 4.5)
	for index in range(frame_count):
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(float(index * cell), 0.0, float(cell), float(cell))
		frames.add_frame("idle", atlas)
	anims["idle"] = {"frames": frame_count, "loop": true}
	cell_size = float(cell)
	measure_frame(sheet, cell)


func _load_texture_safe(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var buf_img := Image.new()
			if buf_img.load_png_from_buffer(bytes) == OK and not buf_img.is_empty():
				return ImageTexture.create_from_image(buf_img)
		if not OS.has_feature("web"):
			var img := Image.load_from_file(ProjectSettings.globalize_path(path))
			if img != null and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null


func _measure_frame_metrics(texture: Texture2D, cell: int) -> Dictionary:
	var fallback := {"height": 148.0, "center_x": float(cell) * 0.5, "bottom": float(cell) - 6.0}
	var image := texture.get_image()
	if image == null or image.get_width() < cell or image.get_height() < cell:
		return fallback
	var frame := image.get_region(Rect2i(0, 0, cell, cell))
	var used := frame.get_used_rect()
	if used.size.y <= 0:
		return fallback
	return {
		"height": float(used.size.y),
		"center_x": float(used.position.x) + float(used.size.x) * 0.5,
		"bottom": float(used.position.y + used.size.y),
	}


## 用 idle 第一帧的实际像素包围盒定脚点和视觉高度，避免画布留白把猫缩小。
func measure_frame(texture: Texture2D, cell: int) -> void:
	var metrics := _measure_frame_metrics(texture, cell)
	content_height = float(metrics["height"])
	content_center_x = float(metrics["center_x"])
	content_bottom = float(metrics["bottom"])


func set_unlocked_companions(keys: Array) -> void:
	var clean: Array[String] = []
	for raw_key in keys:
		var k := String(raw_key)
		if k in ["shark", "dog", "cat"] and not clean.has(k):
			clean.append(k)
	unlocked_companions = clean
	for key in ["dog", "shark"]:
		if not companions.has(key):
			continue
		var entry: Dictionary = companions[key]
		var c_anchor: Node2D = entry["anchor"]
		if c_anchor != null:
			c_anchor.visible = clean.has(key)
	if _host != null and _host._hud != null and _host._hud.has_method("sync_companion_hotspots"):
		_host._hud.sync_companion_hotspots()


func is_companion_present(ally_key: String) -> bool:
	if ally_key == "cat":
		return anchor != null
	if not companions.has(ally_key):
		return false
	var entry: Dictionary = companions[ally_key]
	var c_anchor: Node2D = entry["anchor"]
	return c_anchor != null and c_anchor.visible


func pet_cat() -> bool:
	if sprite == null or anchor == null:
		return false
	pet_count += 1
	_hop_timer = 0.44
	_happy_timer = 1.8
	far_timer = 0.0
	if anims.has("groom"):
		state = "groom"
		sprite.play("groom")
		sprite.speed_scale = 1.15
		groom_timer = rng.randf_range(22.0, 38.0)
	else:
		set_state("idle")
		sprite.speed_scale = 2.0
	if _hearts_canvas != null:
		_hearts_canvas.spawn_burst(Vector2(0.0, -float(_host.CAT_TARGET_HEIGHT) * 0.85), 6)
	if _host.sfx.is_valid():
		_host.sfx.call("cat_pet")
	return true


func pet_companion(ally_key: String) -> bool:
	if ally_key == "cat":
		return pet_cat()
	if not is_companion_present(ally_key):
		return false
	var entry: Dictionary = companions[ally_key]
	entry["pet_count"] = int(entry.get("pet_count", 0)) + 1
	entry["hop_timer"] = 0.42
	entry["happy_timer"] = 1.6
	var hearts: _PetHeartsCanvas = entry["hearts"]
	var target_h: float = float(entry["target_height"])
	if hearts != null:
		hearts.spawn_burst(Vector2(0.0, -target_h * 0.90), 5)
	if _host.sfx.is_valid():
		_host.sfx.call("stamp")
	return true


## 保留空接口兼容旧调用；宠物互动只靠动作、爱心粒子和音效表达，不弹文字气泡。
func hide_bubble() -> void:
	pass


func set_state(next_state: String) -> void:
	if sprite == null:
		return
	if next_state != "idle" and not anims.has(next_state):
		return
	if state == next_state and sprite.is_playing():
		return
	state = next_state
	far_timer = 0.0
	sprite.play(next_state)
	sprite.speed_scale = 1.0
	if next_state == "groom":
		groom_timer = rng.randf_range(22.0, 38.0)


func on_animation_finished() -> void:
	if state == "groom":
		set_state("idle")


## 猫画在窝的前面，才会像坐在垫子上而不是被窝沿吞掉；已解锁伙伴安排在客厅留白处不遮挡家具。
func place() -> void:
	var nest: Node2D = _host._props.get("PetNest")
	var art_scale: float = _host._home_art_scale()
	if anchor != null and nest != null:
		anchor.position = nest.position + Vector2(0.0, 2.0)
		anchor.scale = Vector2.ONE * art_scale
	var host_size: Vector2 = _host.size
	var ground_y: float = _host._ground_y
	if companions.has("dog"):
		var dog_anchor: Node2D = companions["dog"]["anchor"]
		if dog_anchor != null:
			dog_anchor.position = Vector2(host_size.x * 0.325, ground_y + 24.0)
			dog_anchor.scale = Vector2.ONE * art_scale
	if companions.has("shark"):
		var shark_anchor: Node2D = companions["shark"]["anchor"]
		if shark_anchor != null:
			shark_anchor.position = Vector2(host_size.x * 0.635, ground_y + 26.0)
			shark_anchor.scale = Vector2.ONE * art_scale


func tick(delta: float) -> void:
	if sprite == null or anchor == null:
		return
	clock += delta
	var hero_x: float = _host.hero_x
	var near := absf(hero_x - anchor.position.x) <= 190.0

	if _happy_timer > 0.0:
		_happy_timer = maxf(0.0, _happy_timer - delta)
	var hop_offset := 0.0
	if _hop_timer > 0.0:
		_hop_timer = maxf(0.0, _hop_timer - delta)
		var progress := 1.0 - (_hop_timer / 0.44)
		hop_offset = -absf(sin(progress * PI * 1.5)) * 12.0 * (1.0 - progress * 0.55)
		var stretch := 1.0 + sin(progress * PI * 2.0) * 0.09
		sprite.scale = Vector2(sprite_scale / stretch, sprite_scale * stretch)
	else:
		sprite.scale = Vector2.ONE * sprite_scale

	if _hearts_canvas != null:
		_hearts_canvas.step(delta)

	match state:
		"sleep":
			sprite.position.y = base_y + hop_offset
			if near:
				set_state("idle")
		"groom":
			sprite.position.y = base_y + hop_offset
		_:
			# 呼吸：脚点不动，只让身体轻轻起伏 0.7px。
			sprite.speed_scale = 2.0 if _happy_timer > 0.0 else (1.8 if near else 1.0)
			sprite.position.y = base_y + sin(clock * 2.1) * 0.7 + hop_offset
			if anims.has("sleep"):
				if near:
					far_timer = 0.0
				else:
					far_timer += delta
					if far_timer >= 35.0:
						set_state("sleep")
						return
			if state == "idle" and anims.has("groom"):
				groom_timer -= delta
				if groom_timer <= 0.0:
					set_state("groom")

	_tick_extra_companions(delta, hero_x)


func _tick_extra_companions(delta: float, hero_x: float) -> void:
	for key in ["dog", "shark"]:
		if not companions.has(key):
			continue
		var entry: Dictionary = companions[key]
		var c_anchor: Node2D = entry["anchor"]
		var c_sprite: AnimatedSprite2D = entry["sprite"]
		var hearts: _PetHeartsCanvas = entry["hearts"]
		if c_anchor == null or not c_anchor.visible or c_sprite == null:
			continue
		var c_near := absf(hero_x - c_anchor.position.x) <= 170.0
		var h_timer: float = maxf(0.0, float(entry["happy_timer"]) - delta)
		entry["happy_timer"] = h_timer
		c_sprite.speed_scale = 1.9 if h_timer > 0.0 else (1.55 if c_near else 1.0)
		var hop_t: float = maxf(0.0, float(entry["hop_timer"]) - delta)
		entry["hop_timer"] = hop_t
		var c_hop := 0.0
		var base_s: float = float(entry["scale"])
		if hop_t > 0.0:
			var p := 1.0 - (hop_t / 0.42)
			c_hop = -absf(sin(p * PI * 1.5)) * 11.0 * (1.0 - p * 0.5)
			var stretch := 1.0 + sin(p * PI * 2.0) * 0.08
			c_sprite.scale = Vector2(base_s / stretch, base_s * stretch)
		else:
			c_sprite.scale = Vector2.ONE * base_s
		var phase := 1.4 if key == "dog" else 3.1
		c_sprite.position.y = float(entry["base_y"]) + sin(clock * 2.0 + phase) * 0.9 + c_hop
		if hearts != null:
			hearts.step(delta)


## 轻量柔和粉彩像素爱心粒子层（纯 _draw，无重粒子节点开销，适配无头测试与 Web 端）。
class _PetHeartsCanvas:
	extends Node2D

	const HEART_COLORS := [
		Color("#F691AE"),
		Color("#FB4F83"),
		Color("#FCEAE1"),
	]

	var _particles: Array[Dictionary] = []
	var _rng := RandomNumberGenerator.new()

	func _init() -> void:
		_rng.seed = 20261223

	func spawn_burst(origin: Vector2, count: int = 6) -> void:
		for i in range(count):
			var spread_x := _rng.randf_range(-28.0, 28.0)
			var spread_y := _rng.randf_range(-12.0, 6.0)
			_particles.append({
				"pos": origin + Vector2(spread_x, spread_y),
				"vy": _rng.randf_range(-34.0, -52.0),
				"sway_amp": _rng.randf_range(6.0, 14.0),
				"sway_phase": _rng.randf_range(0.0, TAU),
				"age": 0.0,
				"life": _rng.randf_range(0.95, 1.35),
				"size": _rng.randf_range(4.2, 6.4),
				"color": HEART_COLORS[i % HEART_COLORS.size()],
			})
		queue_redraw()

	func active_count() -> int:
		return _particles.size()

	func step(delta: float) -> void:
		if _particles.is_empty():
			return
		var kept: Array[Dictionary] = []
		for p in _particles:
			var age := float(p["age"]) + delta
			var life := float(p["life"])
			if age >= life:
				continue
			p["age"] = age
			var pos: Vector2 = p["pos"]
			pos.y += float(p["vy"]) * delta
			p["pos"] = pos
			kept.append(p)
		_particles = kept
		queue_redraw()

	func _draw() -> void:
		for p in _particles:
			var age := float(p["age"])
			var life := maxf(0.01, float(p["life"]))
			var t := clampf(age / life, 0.0, 1.0)
			var alpha := 1.0 - maxf(0.0, (t - 0.55) / 0.45)
			var pos: Vector2 = p["pos"]
			var sway := sin(age * 4.2 + float(p["sway_phase"])) * float(p["sway_amp"])
			var center := pos + Vector2(sway, 0.0)
			var s := float(p["size"]) * (0.75 + 0.35 * sin(minf(1.0, t * 4.0) * PI * 0.5))
			var col: Color = p["color"]
			col.a = alpha
			_draw_heart(center, s, col)

	func _draw_heart(c: Vector2, s: float, col: Color) -> void:
		var r := s * 0.52
		draw_circle(c + Vector2(-r * 0.78, -r * 0.25), r, col)
		draw_circle(c + Vector2(r * 0.78, -r * 0.25), r, col)
		var tri := PackedVector2Array([
			c + Vector2(-r * 1.62, 0.0),
			c + Vector2(r * 1.62, 0.0),
			c + Vector2(0.0, s * 1.25),
		])
		draw_colored_polygon(tri, col)
