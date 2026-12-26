class_name LuckyBattleFx
extends RefCounted
## 实时战斗用的占位特效工具。
#
# 全部用引擎自带图形绘制（CPUParticles2D / Polygon2D），不依赖任何新美术资源，
# 这样实时战斗的骨架可以先跑起来，美术之后再替换（docs/021 §4）。

static var _spark_texture: ImageTexture = null
static var _melee_die_tex_cache: Dictionary = {}


static func _load_melee_die_texture(face: int) -> Texture2D:
	var clamped := clampi(face, 1, 6)
	if _melee_die_tex_cache.has(clamped):
		return _melee_die_tex_cache[clamped] as Texture2D
	var path := "res://assets/art/props/prop_lucky_die_melee_%d.png" % clamped
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex == null and not OS.has_feature("web"):
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var disk_img := Image.load_from_file(abs_path)
			if disk_img != null and not disk_img.is_empty():
				tex = ImageTexture.create_from_image(disk_img)
	_melee_die_tex_cache[clamped] = tex
	return tex


## 生成并缓存 7×2 细锐像素破片贴图，受击飞溅更像高速火星而非圆块。
static func _get_spark_texture() -> Texture2D:
	if _spark_texture != null:
		return _spark_texture
	var img := Image.create(7, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for x in range(7):
		img.set_pixel(x, 0, Color.WHITE)
	for x in range(1, 6):
		img.set_pixel(x, 1, Color.WHITE)
	_spark_texture = ImageTexture.create_from_image(img)
	return _spark_texture


## 计算攻击者与目标的真实拳脚接触点（含挑空高度），避免特效死板地炸在敌人脚底固定偏移。
static func contact_point(attacker: Node2D, target: Node2D, fallback_y: float = -88.0) -> Vector2:
	if target == null or not is_instance_valid(target):
		return Vector2.ZERO
	if target.has_method("body_rect"):
		var target_rect: Rect2 = target.body_rect()
		if attacker != null and is_instance_valid(attacker) and attacker.has_method("attack_rect"):
			var atk_rect: Rect2 = attacker.attack_rect()
			if atk_rect.size.x > 0.0 and atk_rect.size.y > 0.0:
				var overlap := atk_rect.intersection(target_rect)
				if overlap.size.x > 0.0 and overlap.size.y > 0.0:
					return overlap.get_center()
		var from_left := true
		if attacker != null and is_instance_valid(attacker):
			from_left = attacker.position.x <= target.position.x
		var contact_x := lerpf(target_rect.position.x, target_rect.end.x, 0.28 if from_left else 0.72)
		var contact_y := target_rect.position.y + target_rect.size.y * 0.42
		return Vector2(contact_x, contact_y)
	var air := float(target.get("air_height")) if target.get("air_height") != null else 0.0
	return target.position + Vector2(0.0, fallback_y - air)


## 在 parent 的坐标系里放一次短促硬派像素飞溅（快进快出，不挂半空糊画面）。
static func burst(parent: Node, position: Vector2, color: Color, amount: int = 12, direction: Vector2 = Vector2.ZERO) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var particle := CPUParticles2D.new()
	particle.texture = _get_spark_texture()
	particle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	particle.position = position
	particle.amount = maxi(1, amount)
	particle.lifetime = 0.16
	particle.one_shot = true
	particle.explosiveness = 0.98
	if direction != Vector2.ZERO:
		particle.direction = direction.normalized()
		particle.spread = 52.0
	else:
		particle.direction = Vector2(0.0, -1.0)
		particle.spread = 165.0
	particle.particle_flag_align_y = true
	particle.initial_velocity_min = 145.0
	particle.initial_velocity_max = 295.0
	particle.damping_min = 520.0
	particle.damping_max = 680.0
	particle.gravity = Vector2(0.0, 90.0)
	particle.scale_amount_min = 1.0
	particle.scale_amount_max = 1.8
	particle.color = color
	# 特效画在角色之上（战场开了 y 排序）。
	particle.z_index = 19
	parent.add_child(particle)
	particle.emitting = true
	var timer := parent.get_tree().create_timer(0.32, false)
	timer.timeout.connect(particle.queue_free)


## 造一个菱形子弹精灵。纯几何图形，等美术到位后换成 Sprite2D 即可。
static func make_bullet_shape(color: Color, radius: float = 8.0) -> Polygon2D:
	var shape := Polygon2D.new()
	shape.polygon = PackedVector2Array([
		Vector2(0.0, -radius),
		Vector2(radius * 0.72, 0.0),
		Vector2(0.0, radius),
		Vector2(-radius * 0.72, 0.0),
	])
	shape.color = color
	return shape


## 子弹外圈的光晕，用来做"敌我颜色对比"（敌橙 / 我薄荷绿）。
static func make_glow_shape(color: Color, radius: float = 16.0) -> Polygon2D:
	var shape := Polygon2D.new()
	shape.polygon = PackedVector2Array([
		Vector2(0.0, -radius),
		Vector2(radius * 0.72, 0.0),
		Vector2(0.0, radius),
		Vector2(-radius * 0.72, 0.0),
	])
	shape.color = Color(color.r, color.g, color.b, 0.22)
	return shape


## 椭圆（影子用）。纯几何图形，不需要美术资源。
static func make_ellipse(radius: Vector2, segments: int = 20) -> Polygon2D:
	var polygon := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		polygon.append(Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	var shape := Polygon2D.new()
	shape.polygon = polygon
	return shape


## 圆环：投弹机的落地预警圈。用 Line2D 画，边缘是圆的。
static func make_ring(radius: float, segments: int = 28, width: float = 4.0, color: Color = Color(1.0, 0.42, 0.22, 0.85)) -> Line2D:
	var line := Line2D.new()
	var points := PackedVector2Array()
	for index in range(segments + 1):
		var angle := TAU * float(index) / float(segments)
		points.append(Vector2(cos(angle) * radius, sin(angle) * radius))
	line.points = points
	line.width = width
	line.default_color = color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	return line


## 地面冲击环：墨色描边 + 主色 + 奶油亮芯的 2.5D 贴地扁椭圆环，扩大并淡出。
## 不缩放节点，而是每帧按半径重建椭圆点，线宽始终不变，避免上下两侧被压成细线像 UI 选中框。
static func shockwave(parent: Node, position: Vector2, color: Color,
		radius: float = 96.0, width: float = 6.0, duration: float = 0.30,
		kind: String = "shockwave") -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var main_w := maxf(width, 5.0)
	# 外层主 Line2D 保持节点类型与 fx_kind 元数据，兼容旧测试。
	var ring := make_ring(radius * 0.36, 36, main_w + 4.0, Color("#0D0C0E", 0.94))
	ring.position = position
	ring.z_index = 12
	ring.set_meta("fx_kind", kind)
	var body := make_ring(radius * 0.36, 36, main_w, color)
	ring.add_child(body)
	var hi := make_ring(radius * 0.36, 36, maxf(2.0, main_w * 0.40), Color("#FFF9EA", 0.90))
	ring.add_child(hi)
	_set_shockwave_radius(ring, radius * 0.36)
	parent.add_child(ring)
	var tween := ring.create_tween()
	tween.set_parallel(true)
	tween.tween_method(func(r: float) -> void: _set_shockwave_radius(ring, r),
		radius * 0.36, radius * 1.12, duration).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "modulate:a", 0.0, duration * 0.65).set_delay(duration * 0.35)
	tween.set_parallel(false)
	tween.tween_callback(ring.queue_free)


## 按半径重建冲击环（及其子层）的扁椭圆点；纵向比例固定 0.30。
static func _set_shockwave_radius(ring: Line2D, r: float) -> void:
	if ring == null or not is_instance_valid(ring):
		return
	var pts := PackedVector2Array()
	for index in range(37):
		var angle := TAU * float(index) / 36.0
		pts.append(Vector2(cos(angle) * r, sin(angle) * r * 0.30))
	ring.points = pts
	for child in ring.get_children():
		if child is Line2D:
			(child as Line2D).points = pts


## 战斗内浮空幸运骰（幸运六点触发）：使用 PixelLab 32 色像素六面骰升起淡出（缺图回退几何绘制）。
static func die_popup(parent: Node, position: Vector2, face: int, color: Color) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var clamped_face := clampi(face, 1, 6)
	var badge := _DiePopupNode.new()
	badge.face = clamped_face
	badge.border_color = color
	badge.apply_texture(_load_melee_die_texture(clamped_face))
	badge.position = position
	badge.z_index = 26
	badge.scale = Vector2(0.45, 0.45)
	parent.add_child(badge)
	var tween := badge.create_tween()
	tween.set_parallel(true)
	tween.tween_property(badge, "position", position + Vector2(0.0, -42.0), 0.52).set_ease(Tween.EASE_OUT)
	tween.tween_property(badge, "scale", Vector2(1.15, 1.15) if clamped_face >= 6 else Vector2(1.0, 1.0), 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(badge, "modulate:a", 0.0, 0.24).set_delay(0.28)
	tween.set_parallel(false)
	tween.tween_callback(badge.queue_free)


## 战场世界空间短浮字（地面机关触发、破盾等）：挂在 field 上，原地升起淡出，不遮挡 HUD。
static func callout(parent: Node, position: Vector2, text: String,
		color: Color = Color("#6AE1CC")) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if text.strip_edges() == "":
		return
	var holder := Node2D.new()
	holder.position = position
	holder.z_index = 29
	holder.scale = Vector2(0.76, 0.76)
	holder.set_meta("fx_kind", "stage_callout")
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(260.0, 38.0)
	label.position = Vector2(-130.0, -19.0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color("#0D0C0E", 0.94))
	holder.add_child(label)
	parent.add_child(holder)
	var tween := holder.create_tween()
	tween.set_parallel(true)
	tween.tween_property(holder, "position", position + Vector2(0.0, -44.0), 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder, "scale", Vector2(1.04, 1.04), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.34).set_delay(0.50).set_ease(Tween.EASE_IN)
	tween.set_parallel(false)
	tween.tween_callback(holder.queue_free)


class _DiePopupNode:
	extends Node2D

	var face := 6
	var border_color := Color("#f3c220")
	var _sprite: Sprite2D = null

	func apply_texture(tex: Texture2D) -> void:
		if tex == null:
			return
		if _sprite == null:
			_sprite = Sprite2D.new()
			_sprite.name = "DiePopupSprite"
			_sprite.centered = true
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_sprite.scale = Vector2(1.45, 1.45)
			add_child(_sprite)
		_sprite.texture = tex
		queue_redraw()

	func _draw() -> void:
		if _sprite != null and _sprite.texture != null:
			# 保留分档柔和光晕（金 6 点 / 薄荷 4-5 点 / 奶油 1-3 点），强化近战弹出辨识度。
			draw_circle(Vector2.ZERO, 20.0, Color(border_color.r, border_color.g, border_color.b, 0.28))
			return
		var rect := Rect2(Vector2(-15.0, -15.0), Vector2(30.0, 30.0))
		draw_rect(rect, Color("#fff8e8"), true)
		draw_rect(rect, border_color, false, 3.5)
		var pips: Array = []
		match face:
			1:
				pips = [Vector2(0, 0)]
			2:
				pips = [Vector2(-6, -6), Vector2(6, 6)]
			3:
				pips = [Vector2(-6, -6), Vector2(0, 0), Vector2(6, 6)]
			4:
				pips = [Vector2(-6, -6), Vector2(6, -6), Vector2(-6, 6), Vector2(6, 6)]
			5:
				pips = [Vector2(-6, -6), Vector2(6, -6), Vector2(0, 0), Vector2(-6, 6), Vector2(6, 6)]
			_:
				pips = [Vector2(-6, -7), Vector2(6, -7), Vector2(-6, 0), Vector2(6, 0), Vector2(-6, 7), Vector2(6, 7)]
		var pip_color := Color("#e07a5f") if face == 1 or face == 6 else Color("#2c3840")
		for p in pips:
			draw_circle(p, 2.7, pip_color)
