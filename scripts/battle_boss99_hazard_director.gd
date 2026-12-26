class_name BattleBoss99HazardDirector
extends RefCounted
## 99 号决战专属场域招式导演（从 EnemyAbilityDirector 抽出）：
##   - 快乐方盒落雨（3 条纵深带交错落箱预警与砸伤）
##   - 22:00 钟摆贴地脉冲波（按 Space 跳起即可无伤跃过并 +1 连击）
##   - 全城红线扫射（W/S 换带躲避，结束后触发 99 号 1.15s 核心过载破绽）
#
# 不持有节点：视觉节点挂在 _host.field 下，本类只维护待结算事件数组与清理。
# host 保持弱类型，避免类引用环；派生局部量显式标类型。

const HAZARD_ART_DIR := "res://assets/art/vfx/boss99/"
const PX_GRID := 3.0

# 严格对齐 palette.soft.lock.json（零 #000000）
const C_INK := Color("#0D0C0E")
const C_DARK := Color("#2E2C32")
const C_WHITE := Color("#FFF9EA")
const C_CREAM := Color("#FCEAE1")
const C_PINK_LT := Color("#F691AE")
const C_PINK_HOT := Color("#FB4F83")
const C_RED := Color("#CD3C63")
const C_TEAL_LT := Color("#6AE1CC")

static var _hazard_tex_cache: Dictionary = {}

var _host = null
var pending_hazards: Array[Dictionary] = []


static func load_hazard_texture(path: String) -> Texture2D:
	if _hazard_tex_cache.has(path):
		return _hazard_tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_hazard_tex_cache[path] = tex
	return tex


func initialize(host) -> void:
	_host = host


func clear_field() -> void:
	for hazard in pending_hazards:
		var raw_node = hazard.get("node", null)
		if raw_node != null and is_instance_valid(raw_node):
			(raw_node as Node).queue_free()
	pending_hazards.clear()


func tick(step: float) -> void:
	if pending_hazards.is_empty():
		return
	var hero = _host.main_hero() if _host != null and _host.has_method("main_hero") else null
	var hero_valid: bool = hero != null and is_instance_valid(hero) and bool(hero.is_alive)
	var kept: Array[Dictionary] = []
	for hazard in pending_hazards:
		var kind := String(hazard.get("kind", ""))
		var raw_node = hazard.get("node", null)
		var node: Node2D = raw_node as Node2D if (raw_node != null and is_instance_valid(raw_node)) else null
		var elapsed: float = float(hazard.get("elapsed", 0.0)) + step
		hazard["elapsed"] = elapsed
		var duration: float = maxf(0.05, float(hazard.get("duration", 0.9)))
		var keep := false
		match kind:
			"happiness_box":
				keep = _tick_happiness_box(hazard, node, elapsed, duration, hero, hero_valid)
			"ground_wave":
				keep = _tick_ground_wave(hazard, node, elapsed, duration, hero, hero_valid)
			"red_cable_sweep":
				keep = _tick_red_cable_sweep(hazard, node, elapsed, duration, hero, hero_valid)
		if keep:
			kept.append(hazard)
	pending_hazards = kept


func _tick_happiness_box(hazard: Dictionary, node: Node2D, elapsed: float, duration: float, hero, hero_valid: bool) -> bool:
	if node != null and node.has_method("set_progress"):
		node.set_progress(clampf(elapsed / duration, 0.0, 1.0))
	if elapsed < duration:
		return true
	var center: Vector2 = hazard["pos"]
	var radius: float = float(hazard.get("radius", 70.0))
	var dmg: int = int(hazard.get("damage", 8))
	if node != null:
		node.queue_free()
	LuckyBattleFx.burst(_host.field, center + Vector2(0.0, -18.0), Color("#f06b7e"), 14, Vector2(0.0, -0.6))
	LuckyBattleFx.shockwave(_host.field, center, Color("#f06b7e"), radius, 4.5, 0.24, "boss99_box_slam")
	_host._sfx("hit_heavy")
	_host.add_trauma(0.18)
	if hero_valid:
		var hpos: Vector2 = hero.position
		# 2.5D 椭圆范围贴合红色预警框（高 ±28px，纵深缩放 0.55），相邻纵深带可干净躲开。
		var dx: float = hpos.x - center.x
		var dy: float = (hpos.y - center.y) / 0.55
		if sqrt(dx * dx + dy * dy) <= radius:
			var raw_source = hazard.get("enemy", null)
			var safe_source = raw_source if (raw_source != null and is_instance_valid(raw_source)) else null
			if bool(hero.is_invulnerable):
				hero.trigger_graze_dodge()
			else:
				hero.take_damage(dmg, safe_source)
	return false


func _tick_ground_wave(hazard: Dictionary, node: Node2D, elapsed: float, duration: float, hero, hero_valid: bool) -> bool:
	var progress := clampf(elapsed / duration, 0.0, 1.0)
	var cur_r := lerpf(6.0, float(hazard.get("max_radius", 460.0)), progress)
	hazard["radius"] = cur_r
	if node != null and node.has_method("set_radius"):
		node.set_radius(cur_r, 1.0 - progress * 0.6)
	if hero_valid and not bool(hazard.get("hit_checked", false)):
		var origin: Vector2 = hazard["pos"]
		var hpos: Vector2 = hero.position
		# 2.5D 椭圆距离（纵深压缩 0.65，贴合路面透视）。
		var dx: float = hpos.x - origin.x
		var dy: float = (hpos.y - origin.y) / 0.65
		var dist := sqrt(dx * dx + dy * dy)
		if absf(dist - cur_r) <= 24.0 or (progress < 0.12 and dist <= cur_r + 24.0):
			hazard["hit_checked"] = true
			if float(hero.jump_height) >= 24.0:
				# 跳跃（Space）完美越过贴地脉冲波！
				LuckyBattleFx.burst(_host.field, hpos + Vector2(0.0, -34.0), Color("#6ae1cc"), 10, Vector2(0.0, -0.8))
				_host._sfx("dash")
				_host._add_combo(1)
				if _host._hud != null:
					_host._hud.show_banner("跃过 22:00 脉冲波！", Color("#6ae1cc"))
			elif bool(hero.is_invulnerable):
				hero.trigger_graze_dodge()
			else:
				var raw_source = hazard.get("enemy", null)
				var safe_source = raw_source if (raw_source != null and is_instance_valid(raw_source)) else null
				hero.take_damage(int(hazard.get("damage", 7)), safe_source)
	if elapsed < duration:
		return true
	if node != null:
		node.queue_free()
	return false


func _tick_red_cable_sweep(hazard: Dictionary, node: Node2D, elapsed: float, duration: float, hero, hero_valid: bool) -> bool:
	if node != null and node.has_method("set_progress"):
		node.set_progress(clampf(elapsed / duration, 0.0, 1.0))
	if elapsed < duration:
		return true
	# 全城红线横扫结算 + 触发 Boss 99 核心过载散热破绽（1.15s）！
	var lane_y: float = float(hazard.get("lane_y", 0.0))
	var center_x: float = float(hazard.get("center_x", 800.0))
	var dmg: int = int(hazard.get("damage", 11))
	if node != null:
		node.queue_free()
	var beam := _RedCableBeamVisual.new()
	beam.position = Vector2(center_x, lane_y - 10.0)
	beam.z_index = 18
	beam.apply_texture(load_hazard_texture(HAZARD_ART_DIR + "boss99_lane_sweep_beam.png"))
	_host.field.add_child(beam)
	var tween := beam.create_tween()
	tween.tween_property(beam, "modulate:a", 0.0, 0.28)
	tween.tween_callback(beam.queue_free)
	_host._sfx("charge_release")
	_host.add_trauma(0.32)
	var boss_ref = hazard.get("enemy", null)
	var safe_boss = boss_ref if (boss_ref != null and is_instance_valid(boss_ref)) else null
	if hero_valid:
		var hpos: Vector2 = hero.position
		if absf(hpos.y - lane_y) <= 28.0:
			if bool(hero.is_invulnerable):
				hero.trigger_graze_dodge()
			else:
				hero.take_damage(dmg, safe_boss)
	if safe_boss != null and bool(safe_boss.is_alive) and not bool(safe_boss._reviving):
		safe_boss.stagger_timer = 1.15
		LuckyBattleFx.shockwave(_host.field, safe_boss.position + Vector2(0.0, -48.0),
			Color("#f3c220"), 118.0, 4.5, 0.35, "boss99_overheat")
		if _host._hud != null:
			_host._hud.show_banner("核心过载 · 破绽！", Color("#f3c220"))
	return false


## 99A 专属招式：快乐方盒落雨（在 3 条纵深带交错落 3 只红色预警方盒，0.95s 读招后坠地砸伤）。
func trigger_happiness_boxes(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy) or _host == null or _host.field == null:
		return
	if enemy.actor != null:
		enemy.actor.play_cast()
	var hero = _host.main_hero() if _host.has_method("main_hero") else null
	var anchor_x: float = float(hero.position.x) if (hero != null and is_instance_valid(hero)) else (float(enemy.position.x) - 180.0)
	var lanes: Array[int] = [0, 1, 2]
	var offsets: Array[float] = [-110.0, 0.0, 110.0]
	var dmg: int = maxi(6, int(enemy.atk) + 2)
	for i in range(3):
		var lane_idx: int = lanes[i % lanes.size()]
		var drop_pos := Vector2(anchor_x + offsets[i], _host.lane_y(lane_idx))
		var vis := _HappinessBoxVisual.new()
		vis.position = drop_pos
		vis.z_index = 9
		vis.apply_textures(
			load_hazard_texture(HAZARD_ART_DIR + "boss99_box_warning_decal.png"),
			load_hazard_texture(HAZARD_ART_DIR + "boss99_happiness_box.png")
		)
		_host.field.add_child(vis)
		pending_hazards.append({
			"kind": "happiness_box",
			"enemy": enemy,
			"node": vis,
			"pos": drop_pos,
			"radius": 68.0,
			"damage": dmg,
			"elapsed": 0.0,
			"duration": 0.90 + float(i) * 0.14,
		})
	_host._sfx("charge_start")
	if _host._hud != null:
		_host._hud.show_banner("快乐方盒坠落！移出红框", Color("#f06b7e"))


## 99A / 99B 专属招式：22:00 钟摆贴地脉冲波（低空扩散红荷双环，按 Space 跳起即可无伤跃过并 +1 连击！）。
func trigger_ground_wave(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy) or _host == null or _host.field == null:
		return
	if enemy.actor != null:
		enemy.actor.play_cast()
	var origin: Vector2 = enemy.position
	var vis := _GroundWaveVisual.new()
	vis.position = origin
	vis.z_index = 9
	vis.apply_texture(
		load_hazard_texture(HAZARD_ART_DIR + "boss99_ground_wave_ring.png"),
		load_hazard_texture(HAZARD_ART_DIR + "boss99_cross_reticle.png")
	)
	_host.field.add_child(vis)
	pending_hazards.append({
		"kind": "ground_wave",
		"enemy": enemy,
		"node": vis,
		"pos": origin,
		"radius": 6.0,
		"max_radius": 460.0,
		"damage": maxi(6, int(enemy.atk)),
		"hit_checked": false,
		"elapsed": 0.0,
		"duration": 1.15,
	})
	_host._sfx("combo")
	if _host._hud != null:
		_host._hud.show_banner("22:00 贴地脉冲！按 Space 跳过", Color("#6ae1cc"))


## 99B 专属招式：全城红线扫射（0.85s 全带红警线，逼出 W/S 换带；射完进入 1.15s 核心过载破绽！）。
func trigger_red_cable_sweep(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy) or _host == null or _host.field == null:
		return
	if enemy.actor != null:
		enemy.actor.play_cast()
	var hero = _host.main_hero() if _host.has_method("main_hero") else null
	var target_lane_y: float = _host.snap_to_lane_y(float(hero.position.y)) \
		if (hero != null and is_instance_valid(hero)) else float(enemy.position.y)
	var center_x: float = float(enemy.position.x)
	var warn := _RedCableWarningVisual.new()
	warn.position = Vector2(center_x, target_lane_y - 10.0)
	warn.z_index = 9
	warn.apply_texture(
		load_hazard_texture(HAZARD_ART_DIR + "boss99_lane_sweep_warn.png"),
		load_hazard_texture(HAZARD_ART_DIR + "boss99_cross_reticle.png")
	)
	_host.field.add_child(warn)
	pending_hazards.append({
		"kind": "red_cable_sweep",
		"enemy": enemy,
		"node": warn,
		"lane_y": target_lane_y,
		"center_x": center_x,
		"damage": maxi(9, int(enemy.atk) + 3),
		"elapsed": 0.0,
		"duration": 0.85,
	})
	_host._sfx("charge_start")
	if _host._hud != null:
		_host._hud.show_banner("全城红线扫射！W/S 换带", Color("#f06b7e"))


class _HappinessBoxVisual:
	extends Node2D

	var _progress := 0.0
	var _decal_sprite: Sprite2D = null
	var _box_sprite: Sprite2D = null

	func apply_textures(decal_tex: Texture2D, box_tex: Texture2D) -> void:
		if decal_tex != null:
			_decal_sprite = Sprite2D.new()
			_decal_sprite.texture = decal_tex
			_decal_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			add_child(_decal_sprite)
		if box_tex != null:
			_box_sprite = Sprite2D.new()
			_box_sprite.texture = box_tex
			_box_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			add_child(_box_sprite)

	func set_progress(p: float) -> void:
		_progress = p
		if _box_sprite != null:
			_box_sprite.position = Vector2(0.0, lerpf(-220.0, -28.0, _progress * _progress))
		queue_redraw()

	func _snap(v: float) -> float:
		return roundf(v / 4.0) * 4.0

	func _draw() -> void:
		var r := 52.0
		var fill_a := lerpf(0.16, 0.44, _progress)
		if _decal_sprite == null:
			# 像素格地面红框预警与四角折角标记（零平滑矢量线）
			draw_rect(Rect2(Vector2(-r, -28.0), Vector2(r * 2.0, 56.0)), Color("#FB4F83", fill_a), true)
			for bx in [-r, r - 12.0]:
				draw_rect(Rect2(bx, -28.0, 12.0, 4.0), Color("#CD3C63", 0.95), true)
				draw_rect(Rect2(bx, 24.0, 12.0, 4.0), Color("#CD3C63", 0.95), true)
			for by in [-28.0, 16.0]:
				draw_rect(Rect2(-r, by, 4.0, 12.0), Color("#CD3C63", 0.95), true)
				draw_rect(Rect2(r - 4.0, by, 4.0, 12.0), Color("#CD3C63", 0.95), true)
		if _box_sprite != null:
			return
		var drop_y := _snap(lerpf(-220.0, -28.0, _progress * _progress))
		# 像素格坠落快乐方盒（#0D0C0E 描边 + #FCEAE1 盒身 + 像素笑脸）
		draw_rect(Rect2(-24.0, drop_y - 24.0, 48.0, 48.0), Color("#0D0C0E", 0.95), true)
		draw_rect(Rect2(-20.0, drop_y - 20.0, 40.0, 40.0), Color("#FCEAE1", 0.98), true)
		draw_rect(Rect2(-20.0, drop_y - 20.0, 40.0, 8.0), Color("#FB4F83", 0.95), true)
		draw_rect(Rect2(-12.0, drop_y - 6.0, 4.0, 8.0), Color("#2E2C32"), true)
		draw_rect(Rect2(8.0, drop_y - 6.0, 4.0, 8.0), Color("#2E2C32"), true)
		draw_rect(Rect2(-8.0, drop_y + 6.0, 4.0, 4.0), Color("#CD3C63"), true)
		draw_rect(Rect2(-4.0, drop_y + 10.0, 8.0, 4.0), Color("#CD3C63"), true)
		draw_rect(Rect2(4.0, drop_y + 6.0, 4.0, 4.0), Color("#CD3C63"), true)


class _GroundWaveVisual:
	extends Node2D

	var _radius := 6.0
	var _alpha := 0.95
	var _sprite: Sprite2D = null
	var _reticle: Sprite2D = null

	func apply_texture(tex: Texture2D, reticle_tex: Texture2D = null) -> void:
		if tex != null:
			_sprite = Sprite2D.new()
			_sprite.texture = tex
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			add_child(_sprite)
		if reticle_tex != null:
			_reticle = Sprite2D.new()
			_reticle.texture = reticle_tex
			_reticle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_reticle.position = Vector2(0.0, -6.0)
			add_child(_reticle)

	func set_radius(r: float, a: float) -> void:
		_radius = r
		_alpha = clampf(a, 0.0, 1.0)
		if _sprite != null and _sprite.texture != null:
			var tw := maxf(1.0, float(_sprite.texture.get_width()) * 0.5)
			var s := _radius / tw
			_sprite.scale = Vector2(s, s * 0.65)
			_sprite.modulate.a = _alpha
		if _reticle != null:
			_reticle.modulate.a = _alpha
			_reticle.rotation = _radius * 0.012
		queue_redraw()

	func _snap(v: float) -> float:
		return roundf(v / 4.0) * 4.0

	func _draw() -> void:
		if _sprite != null:
			return
		# 像素化 2.5D 椭圆脉冲波环：4px 像素块步进采样（零平滑线条）
		var segs := maxi(28, int(roundf(_radius * 0.35)))
		var seen := {}
		var outer_col := Color("#FB4F83", _alpha)
		var inner_col := Color("#FFF9EA", _alpha * 0.88)
		var rim_col := Color("#CD3C63", _alpha * 0.72)
		for i in range(segs):
			var ang := TAU * float(i) / float(segs)
			var ox := _snap(cos(ang) * _radius)
			var oy := _snap(sin(ang) * _radius * 0.65 - 6.0)
			var key := "%d,%d" % [int(ox), int(oy)]
			if not seen.has(key):
				seen[key] = true
				draw_rect(Rect2(ox - 4.0, oy - 4.0, 8.0, 8.0), outer_col, true)
				draw_rect(Rect2(ox - 4.0, oy + 4.0, 8.0, 4.0), rim_col, true)
			var ir := maxf(8.0, _radius - 8.0)
			var ix := _snap(cos(ang) * ir)
			var iy := _snap(sin(ang) * ir * 0.65 - 6.0)
			draw_rect(Rect2(ix - 2.0, iy - 2.0, 4.0, 4.0), inner_col, true)


class _RedCableWarningVisual:
	extends Node2D

	var _progress := 0.0
	var _sprite: Sprite2D = null
	var _reticle_left: Sprite2D = null
	var _reticle_right: Sprite2D = null

	func apply_texture(tex: Texture2D, reticle_tex: Texture2D = null) -> void:
		if tex != null:
			_sprite = Sprite2D.new()
			_sprite.texture = tex
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			add_child(_sprite)
		if reticle_tex != null:
			_reticle_left = Sprite2D.new()
			_reticle_left.texture = reticle_tex
			_reticle_left.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_reticle_left.position = Vector2(-360.0, 0.0)
			add_child(_reticle_left)
			_reticle_right = Sprite2D.new()
			_reticle_right.texture = reticle_tex
			_reticle_right.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_reticle_right.position = Vector2(360.0, 0.0)
			add_child(_reticle_right)

	func set_progress(p: float) -> void:
		_progress = p
		if _sprite != null:
			_sprite.modulate.a = lerpf(0.45, 0.95, _progress)
		for r in [_reticle_left, _reticle_right]:
			if r != null:
				(r as Sprite2D).modulate.a = lerpf(0.55, 1.0, _progress)
				var s := lerpf(1.15, 0.72, _progress)
				(r as Sprite2D).scale = Vector2(s, s)
		queue_redraw()

	func _draw() -> void:
		if _sprite != null:
			return
		var h: float = roundf(lerpf(36.0, 16.0, _progress) / 4.0) * 4.0
		draw_rect(Rect2(-1000.0, -h * 0.5, 2000.0, h), Color("#CD3C63", lerpf(0.20, 0.55, _progress)), true)
		draw_rect(Rect2(-1000.0, -h * 0.5, 2000.0, 4.0), Color("#FB4F83", 0.85), true)
		draw_rect(Rect2(-1000.0, h * 0.5 - 4.0, 2000.0, 4.0), Color("#FB4F83", 0.85), true)
		# 像素虚线预警中心线
		for dx in range(-960, 960, 32):
			draw_rect(Rect2(float(dx), -2.0, 16.0, 4.0), Color("#FFF9EA", lerpf(0.45, 0.95, _progress)), true)


class _RedCableBeamVisual:
	extends Node2D

	var _sprite: Sprite2D = null

	func apply_texture(tex: Texture2D) -> void:
		if tex == null:
			return
		_sprite = Sprite2D.new()
		_sprite.texture = tex
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_sprite)

	func _draw() -> void:
		if _sprite != null:
			return
		draw_rect(Rect2(-1000.0, -24.0, 2000.0, 48.0), Color("#CD3C63", 0.65), true)
		draw_rect(Rect2(-1000.0, -16.0, 2000.0, 32.0), Color("#FB4F83", 0.85), true)
		draw_rect(Rect2(-1000.0, -8.0, 2000.0, 16.0), Color("#FFF9EA", 0.96), true)
