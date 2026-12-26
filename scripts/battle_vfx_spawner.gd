class_name BattleVfxSpawner
extends RefCounted
## 生成：按 cue spec 搭世界特效节点（条带或程序化形状）、活跃节点上限腾位、
## 以及每帧按 age 推进节点表现。
# 不持有节点：活跃列表、field、reduce_flash、颜色与粒子上限常量都属于宿主
# BattleVfxDirector；cue 表查询走宿主的 _cue_table。host 不做强类型，且只持弱引用
# （WeakRef），避免与宿主形成 RefCounted 环而在退出时泄漏。

const SheetType = preload("res://scripts/battle_vfx_sheet.gd")

var _host_ref: WeakRef = null


func initialize(host) -> void:
	_host_ref = weakref(host)


func _manifest() -> Dictionary:
	var _host = _host_ref.get_ref()
	var data: Dictionary = _host._cue_table.manifest()
	return data


func _cue_spec(cue_id: String) -> Dictionary:
	var _host = _host_ref.get_ref()
	var spec: Dictionary = _host._cue_table.cue_spec(cue_id)
	return spec


func _asset_entry(asset_id: String) -> Dictionary:
	var _host = _host_ref.get_ref()
	var entry: Dictionary = _host._cue_table.asset_entry(asset_id)
	return entry


func spawn_cue_node(cue_id: String, position: Vector2, spec: Dictionary, params: Dictionary) -> Node2D:
	var _host = _host_ref.get_ref()
	var active: Array[Node2D] = _host._active
	active = active.filter(func(node): return node != null and is_instance_valid(node))
	_host._active = active
	if _host._active.size() >= int(_host.active_cap) and not make_room(int(spec.get("tier", 1))):
		return null
	var root := Node2D.new()
	root.name = "VFX_" + cue_id.replace(".", "_")
	root.position = position
	root.z_index = int(params.get("z_index", 18))
	var render_scale := float(params.get("scale", 1.0))
	var facing_right := bool(params.get("facing", true))
	root.scale = Vector2(-render_scale if not facing_right else render_scale, render_scale)
	root.rotation = float(params.get("rotation", 0.0)) * (1.0 if facing_right else -1.0)
	root.set_meta("vfx_age", 0.0)
	var duration := float(params.get("duration_override", spec.get("duration", 0.25)))
	root.set_meta("vfx_life", maxf(0.08, duration))
	root.set_meta("vfx_tier", int(spec.get("tier", 1)))
	root.set_meta("vfx_id", cue_id)
	var field: Node2D = _host.field
	field.add_child(root)
	var sheet := make_sheet_node(cue_id, int(spec.get("tier", 1)))
	if sheet != null:
		root.add_child(sheet)
		root.set_meta("vfx_uses_sheet", true)
		if not sheet.loop and not params.has("duration_override"):
			# 裁剪后的街机短促特效以实际播放时长为准，播完立收，不在尾帧原地定格；
			# 预警类 cue 自带 duration_override，不覆盖它的显示窗口。
			var mapping_dict: Variant = _manifest().get("cue_sheets", {}).get(cue_id, null)
			if mapping_dict is Dictionary and (mapping_dict.has("trim_frames") or mapping_dict.has("fps_scale")):
				root.set_meta("vfx_life", maxf(0.08, sheet.play_duration))
			else:
				root.set_meta("vfx_life", maxf(float(root.get_meta("vfx_life")), sheet.play_duration))
	else:
		match cue_id:
			"move.start.light", "move.start.air", "jump.land":
				build_ground_dust(root, cue_id)
			"warning.strong", "warning.barrage":
				build_wedge(root, cue_id, params)
			"warning.artillery":
				build_artillery_warning(root, params)
			"heal.beam":
				build_beam(root, params)
			"summon.portal.enemy":
				build_portal(root)
			_:
				build_burst(root, cue_id, spec, params)
	_host._active.append(root)
	return root


func make_sheet_node(cue_id: String, tier: int = 1) -> SheetType:
	var _host = _host_ref.get_ref()
	var mapping: Variant = _manifest().get("cue_sheets", {}).get(cue_id, null)
	if mapping == null:
		return null
	var asset_id := ""
	var render_scale := 0.45
	var cue_overrides := {}
	if mapping is String:
		asset_id = String(mapping)
	elif mapping is Dictionary:
		asset_id = String(mapping.get("asset_id", ""))
		render_scale = float(mapping.get("render_scale", render_scale))
		cue_overrides = mapping
	if asset_id == "":
		return null
	var entry := _asset_entry(asset_id)
	if entry.is_empty():
		return null
	if not cue_overrides.is_empty():
		entry = entry.duplicate()
		for extra_key in ["start_frame", "trim_frames", "fps_scale"]:
			if cue_overrides.has(extra_key):
				entry[extra_key] = cue_overrides[extra_key]
	var sheet := SheetType.new()
	# 1.25x readability boost: the authored sheets were tuned as small
	# texture details, which read far too quietly at gameplay camera scale.
	if not sheet.setup(entry, float(_cue_spec(cue_id).get("duration", 0.25)), bool(_host.reduce_flash), render_scale * 1.25, tier):
		sheet.queue_free()
		return null
	return sheet


## 活跃节点满额时腾一个不高于本档的旧节点出来。
func make_room(tier: int) -> bool:
	var _host = _host_ref.get_ref()
	var active: Array[Node2D] = _host._active
	for index in range(active.size()):
		var node := active[index] as Node2D
		if int(node.get_meta("vfx_tier", 1)) <= tier:
			active.remove_at(index)
			node.queue_free()
			return true
	return false


## 2.5D 脚底起步/落地尘土：仅在脚后跟低位生成双层平涂卡通烟团与擦地线，绝不遮挡米卡身躯。
func build_ground_dust(root: Node2D, cue_id: String) -> void:
	var _host = _host_ref.get_ref()
	var reduced := bool(_host.reduce_flash)
	var shadow_col := Color("#3F3E40")
	var base_col := Color("#CCCBC8")
	var hi_col := Color("#9DD8C9") if reduced else Color("#FFF9EA")
	var is_land := cue_id == "jump.land"
	var puff_specs := [
		{"pos": Vector2(-28.0, -2.0), "vel": Vector2(-42.0, -10.0), "r": 5.5},
		{"pos": Vector2(-14.0, -3.0), "vel": Vector2(-24.0, -12.0), "r": 6.5},
	]
	if is_land:
		puff_specs.append({"pos": Vector2(18.0, -2.0), "vel": Vector2(36.0, -10.0), "r": 5.8})
	for spec_item in puff_specs:
		var r := float(spec_item["r"])
		var puff := Node2D.new()
		puff.position = Vector2(spec_item["pos"])
		puff.set_meta("velocity", Vector2(spec_item["vel"]))
		puff.set_meta("dust_puff", true)
		var rim := _make_cloud_poly(r + 1.2, r * 0.65 + 1.0, shadow_col)
		var body := _make_cloud_poly(r, r * 0.62, base_col)
		var cap := _make_cloud_poly(r * 0.70, r * 0.42, hi_col)
		cap.position = Vector2(0.0, -r * 0.15)
		puff.add_child(rim)
		puff.add_child(body)
		puff.add_child(cap)
		root.add_child(puff)
	# 脚跟后撤擦地高速线
	var skid := Polygon2D.new()
	skid.polygon = PackedVector2Array([
		Vector2(-38.0, -1.5), Vector2(-6.0, -1.0),
		Vector2(-6.0, 0.8), Vector2(-38.0, 1.2),
	])
	skid.color = hi_col
	skid.set_meta("velocity", Vector2(-36.0, 0.0))
	root.add_child(skid)


func _make_cloud_poly(rx: float, ry: float, col: Color) -> Polygon2D:
	var pts := PackedVector2Array()
	for i in range(10):
		var ang := TAU * float(i) / 10.0
		pts.append(Vector2(cos(ang) * rx, sin(ang) * ry))
	var poly := Polygon2D.new()
	poly.polygon = pts
	poly.color = col
	return poly


func build_burst(root: Node2D, cue_id: String, spec: Dictionary, params: Dictionary) -> void:
	var _host = _host_ref.get_ref()
	var color := color_for(cue_id, params)
	var amount := mini(int(spec.get("particles", 8)), int(_host.MAX_T4_PARTICLES))
	if int(spec.get("tier", 1)) == 3:
		amount = mini(amount, int(_host.MAX_T3_PARTICLES))
	if bool(_host.reduce_flash):
		amount = maxi(4, amount - 2)
		color = color.darkened(0.12)
	var ring := make_ring(42.0 if int(spec.get("tier", 1)) >= 2 else 26.0, color, 3.0)
	ring.set_meta("start_scale", Vector2(0.35, 0.22))
	ring.set_meta("end_scale", Vector2(1.25, 0.62))
	root.add_child(ring)
	for index in range(amount):
		var angle := TAU * float(index) / maxf(1.0, float(amount))
		var shard := Polygon2D.new()
		var size := 4.0 + float(index % 3) * 1.5
		shard.polygon = PackedVector2Array([Vector2(0, -size), Vector2(size * 0.7, 0), Vector2(0, size), Vector2(-size * 0.7, 0)])
		shard.color = color if index % 2 == 0 else dark_for(cue_id)
		shard.position = Vector2.ZERO
		shard.set_meta("velocity", Vector2(cos(angle), sin(angle) * 0.55) * (42.0 + float(index % 4) * 18.0))
		root.add_child(shard)


func build_wedge(root: Node2D, cue_id: String, params: Dictionary) -> void:
	var _host = _host_ref.get_ref()
	var direction: Vector2 = params.get("direction", Vector2.LEFT)
	if direction == Vector2.ZERO:
		direction = Vector2.LEFT
	direction = direction.normalized()
	var warning: Color = _host.WARNING_COLOR
	if cue_id == "warning.strong":
		# 强普攻贴地 2.5D 前方半圆预警：半透明红底 + 亮粉边 + 从中心向外填满进度，填满瞬间出手。
		var fwd_x: float = 1.0 if direction.x >= 0.0 else -1.0
		var rx: float = float(params.get("radius", 190.0))
		var ry: float = float(params.get("radius_y", rx * 0.52))
		var semi_points := PackedVector2Array([Vector2.ZERO])
		var rim_points := PackedVector2Array()
		for index in range(19):
			var theta: float = -PI * 0.5 + PI * float(index) / 18.0
			var pt := Vector2(cos(theta) * rx * fwd_x, sin(theta) * ry)
			semi_points.append(pt)
			rim_points.append(pt)
		# 闭合直径切线（穿过 Boss 脚底中心），明确标出正面危险半圆与背后安全分界线
		rim_points.append(rim_points[0])
		var reduce := bool(_host.reduce_flash)
		var semi_fill := Polygon2D.new()
		semi_fill.polygon = semi_points
		semi_fill.color = Color("#CD3C63", 0.28 if not reduce else 0.16)
		root.add_child(semi_fill)
		var progress_fill := Polygon2D.new()
		progress_fill.polygon = semi_points
		progress_fill.color = Color("#FB4F83", 0.34 if not reduce else 0.20)
		progress_fill.scale = Vector2(0.06, 0.06)
		progress_fill.set_meta("warning_progress_fill", true)
		root.add_child(progress_fill)
		var ink_edge := Line2D.new()
		ink_edge.width = 6.5
		ink_edge.points = rim_points
		ink_edge.default_color = Color("#0D0C0E", 0.72)
		ink_edge.joint_mode = Line2D.LINE_JOINT_ROUND
		root.add_child(ink_edge)
		var semi_edge := Line2D.new()
		semi_edge.width = 3.5
		semi_edge.points = rim_points
		semi_edge.default_color = Color("#FB4F83", 0.92)
		semi_edge.joint_mode = Line2D.LINE_JOINT_ROUND
		semi_edge.set_meta("warning_rim", true)
		root.add_child(semi_edge)
		root.set_meta("vfx_warning_zone", true)
		return
	var base_angle := direction.angle()
	var half_angle := deg_to_rad(28.0)
	var radius := 360.0
	if params.has("radius"):
		radius = float(params["radius"])
	var points := PackedVector2Array([Vector2.ZERO])
	for index in range(13):
		var angle := base_angle - half_angle + (2.0 * half_angle) * float(index) / 12.0
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	var reduce_fan := bool(_host.reduce_flash)
	var fill := Polygon2D.new()
	fill.polygon = points
	fill.color = Color("#CD3C63", 0.26 if not reduce_fan else 0.15)
	root.add_child(fill)
	var fan_progress := Polygon2D.new()
	fan_progress.polygon = points
	fan_progress.color = Color("#FB4F83", 0.32 if not reduce_fan else 0.18)
	fan_progress.scale = Vector2(0.06, 0.06)
	fan_progress.set_meta("warning_progress_fill", true)
	root.add_child(fan_progress)
	var line_points := PackedVector2Array([Vector2.ZERO])
	for index in range(13):
		var angle := base_angle - half_angle + (2.0 * half_angle) * float(index) / 12.0
		line_points.append(Vector2(cos(angle), sin(angle)) * radius)
	line_points.append(Vector2.ZERO)
	var edge := make_ring(radius, Color("#FB4F83", 0.92), 3.5, 28)
	edge.points = line_points
	edge.set_meta("warning_rim", true)
	root.add_child(edge)
	root.set_meta("vfx_warning_zone", true)


func build_artillery_warning(root: Node2D, params: Dictionary) -> void:
	var _host = _host_ref.get_ref()
	var rx := float(params.get("radius", 48.0))
	var ry := rx * 0.56
	var reduce := bool(_host.reduce_flash)
	var pts := PackedVector2Array()
	var rim_pts := PackedVector2Array()
	for idx in range(32):
		var ang := TAU * float(idx) / 32.0
		var pt := Vector2(cos(ang) * rx, sin(ang) * ry)
		pts.append(pt)
		rim_pts.append(pt)
	rim_pts.append(rim_pts[0])
	var base_fill := Polygon2D.new()
	base_fill.polygon = pts
	base_fill.color = Color("#CD3C63", 0.28 if not reduce else 0.16)
	root.add_child(base_fill)
	var progress_fill := Polygon2D.new()
	progress_fill.polygon = pts
	progress_fill.color = Color("#FB4F83", 0.34 if not reduce else 0.20)
	progress_fill.scale = Vector2(0.06, 0.06)
	progress_fill.set_meta("warning_progress_fill", true)
	root.add_child(progress_fill)
	var ink_rim := Line2D.new()
	ink_rim.points = rim_pts
	ink_rim.width = 6.5
	ink_rim.default_color = Color("#0D0C0E", 0.72)
	ink_rim.joint_mode = Line2D.LINE_JOINT_ROUND
	root.add_child(ink_rim)
	var rim := Line2D.new()
	rim.points = rim_pts
	rim.width = 3.5
	rim.default_color = Color("#FB4F83", 0.92)
	rim.joint_mode = Line2D.LINE_JOINT_ROUND
	rim.set_meta("warning_rim", true)
	root.add_child(rim)
	root.set_meta("vfx_warning_zone", true)


func build_beam(root: Node2D, params: Dictionary) -> void:
	var _host = _host_ref.get_ref()
	var from: Vector2 = params.get("from", Vector2.ZERO)
	var to: Vector2 = params.get("to", Vector2.RIGHT * 120.0)
	var heal: Color = _host.HEAL_COLOR
	var line := Line2D.new()
	line.points = PackedVector2Array([from - root.position, to - root.position])
	line.width = 5.0
	line.default_color = Color(heal.r, heal.g, heal.b, 0.78)
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	root.add_child(line)
	var bloom := make_ring(20.0, heal, 3.0)
	bloom.position = to - root.position
	root.add_child(bloom)


func build_portal(root: Node2D) -> void:
	var _host = _host_ref.get_ref()
	var enemy_color: Color = _host.ENEMY_COLOR
	var player_dark: Color = _host.PLAYER_DARK
	var outer := make_ring(42.0, enemy_color, 4.0)
	outer.scale = Vector2(1.0, 0.62)
	root.add_child(outer)
	var inner := make_ring(24.0, player_dark, 3.0)
	inner.scale = Vector2(1.0, 0.62)
	root.add_child(inner)
	var shard := Polygon2D.new()
	shard.polygon = PackedVector2Array([Vector2(0, -14), Vector2(10, 0), Vector2(0, 14), Vector2(-10, 0)])
	shard.color = enemy_color
	root.add_child(shard)


## 重击抬手第 1 帧拳位预兆：4 帧（0.18s）白转金带墨色描边小星闪，清晰传达蓄劲起手。
func spawn_heavy_glint(position: Vector2, facing_right: bool) -> Node2D:
	var _host = _host_ref.get_ref()
	var field: Node2D = _host.field
	if field == null or not is_instance_valid(field) or not field.is_inside_tree():
		return null
	if _host._active.size() >= int(_host.active_cap) and not make_room(1):
		return null
	var root := Node2D.new()
	root.name = "VFX_heavy_glint"
	root.position = position
	root.z_index = 22
	root.set_meta("vfx_age", 0.0)
	root.set_meta("vfx_life", 0.18)
	root.set_meta("vfx_tier", 2)
	root.set_meta("vfx_id", "heavy.telegraph.glint")
	root.set_meta("vfx_heavy_glint", true)
	var ink_star := _make_glint_star(48.0, 14.0, Color("#0D0C0E"))
	ink_star.name = "GlintInk"
	var core_star := _make_glint_star(41.0, 9.5, Color("#FFF9EA"))
	core_star.name = "GlintCore"
	root.add_child(ink_star)
	root.add_child(core_star)
	# 4 枚外飞描边金火花，提升实机缩略图可读性
	var dir_x := 1.0 if facing_right else -1.0
	var spark_dirs := [
		Vector2(dir_x * 46.0, -32.0),
		Vector2(dir_x * 52.0, 26.0),
		Vector2(-dir_x * 28.0, -34.0),
		Vector2(-dir_x * 24.0, 30.0),
	]
	for vel in spark_dirs:
		var spark_holder := Node2D.new()
		spark_holder.set_meta("glint_spark", true)
		spark_holder.set_meta("velocity", vel)
		spark_holder.add_child(_make_square_poly(10.0, Color("#0D0C0E")))
		spark_holder.add_child(_make_square_poly(6.5, Color("#F6C85A")))
		root.add_child(spark_holder)
	field.add_child(root)
	_host._active.append(root)
	return root


## 火球尾部薄荷方块残影：带墨色描边，在 0.26s 内平滑缩小淡出。
func spawn_fireball_afterimage(position: Vector2) -> Node2D:
	var _host = _host_ref.get_ref()
	var field: Node2D = _host.field
	if field == null or not is_instance_valid(field) or not field.is_inside_tree():
		return null
	if _host._active.size() >= int(_host.active_cap) and not make_room(1):
		return null
	var root := Node2D.new()
	root.name = "VFX_fireball_trail"
	root.position = position + Vector2(randf_range(-2.0, 2.0), randf_range(-5.0, 5.0))
	root.rotation = randf_range(-0.35, 0.35)
	root.z_index = 18
	root.set_meta("vfx_age", 0.0)
	root.set_meta("vfx_life", 0.26)
	root.set_meta("vfx_tier", 1)
	root.set_meta("vfx_id", "projectile.trail.player")
	root.set_meta("vfx_afterimage", true)
	root.add_child(_make_square_poly(18.0, Color("#0D0C0E")))
	root.add_child(_make_square_poly(13.0, Color("#6AE1CC")))
	root.add_child(_make_square_poly(5.5, Color("#FFF9EA")))
	field.add_child(root)
	_host._active.append(root)
	return root


func _make_glint_star(outer_r: float, inner_r: float, col: Color) -> Polygon2D:
	var pts := PackedVector2Array()
	for i in range(8):
		var ang := TAU * float(i) / 8.0
		var r := outer_r if i % 2 == 0 else inner_r
		pts.append(Vector2(cos(ang) * r, sin(ang) * r))
	var poly := Polygon2D.new()
	poly.polygon = pts
	poly.color = col
	return poly


func _make_square_poly(size: float, col: Color) -> Polygon2D:
	var h := size * 0.5
	var poly := Polygon2D.new()
	poly.polygon = PackedVector2Array([
		Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h),
	])
	poly.color = col
	return poly


func update_cue_node(node: Node2D, age: float) -> void:
	var life := maxf(0.001, float(node.get_meta("vfx_life", 0.25)))
	var progress := clampf(age / life, 0.0, 1.0)
	if bool(node.get_meta("vfx_afterimage", false)):
		var s := lerpf(1.0, 0.16, progress)
		node.scale = Vector2(s, s)
		node.modulate.a = 1.0 - progress * 0.85
		return
	if bool(node.get_meta("vfx_heavy_glint", false)):
		# 4 帧节奏：前两帧纯白撑开，后两帧转力量金收缩淡出。
		var s := lerpf(0.85, 1.35, progress * 2.2) if progress < 0.45 else lerpf(1.35, 0.35, (progress - 0.45) / 0.55)
		node.scale = Vector2(s, s)
		node.rotation = progress * 0.45
		var core := node.get_node_or_null("GlintCore") as Polygon2D
		if core != null:
			core.color = Color("#FFF9EA") if progress < 0.48 else Color("#F6C85A")
		for child in node.get_children():
			if child.has_meta("glint_spark") and child.has_meta("velocity"):
				child.position += Vector2(child.get_meta("velocity")) * 0.04
		node.modulate.a = 1.0 if progress < 0.78 else lerpf(1.0, 0.0, (progress - 0.78) / 0.22)
		return
	if bool(node.get_meta("vfx_warning_zone", false)):
		var fill_scale := lerpf(0.06, 1.0, progress)
		for child in node.get_children():
			if child.has_meta("warning_progress_fill"):
				child.scale = Vector2(fill_scale, fill_scale)
			elif child is Line2D and child.has_meta("warning_rim"):
				(child as Line2D).default_color = Color("#FFF9EA", 0.96) if progress >= 0.88 else Color("#FB4F83", lerpf(0.80, 0.98, progress))
		node.modulate.a = 1.0
		return
	if bool(node.get_meta("vfx_uses_sheet", false)):
		for child in node.get_children():
			if child is SheetType:
				child.seek(age)
		var fade := 0.0
		if progress > 0.78:
			fade = (progress - 0.78) / 0.22
		node.modulate.a = 1.0 - clampf(fade, 0.0, 1.0)
		return
	for child in node.get_children():
		if child.has_meta("velocity"):
			child.position += Vector2(child.get_meta("velocity")) * (life / maxi(1, node.get_child_count())) * 0.16
		if child.has_meta("dust_puff"):
			child.scale = Vector2.ONE * lerpf(0.75, 1.28, progress)
			child.modulate.a = 1.0 if progress < 0.45 else lerpf(1.0, 0.0, (progress - 0.45) / 0.55)
		elif child is Line2D and child.has_meta("start_scale"):
			var start: Vector2 = child.get_meta("start_scale")
			var finish: Vector2 = child.get_meta("end_scale")
			child.scale = start.lerp(finish, progress)
			child.modulate.a = lerpf(0.92, 0.08, progress)
		elif child is Polygon2D:
			child.modulate.a = lerpf(0.95, 0.12, progress)
	node.modulate.a = lerpf(1.0, 0.72, progress)


func make_ring(radius: float, color: Color, width: float, segments: int = 28) -> Line2D:
	var line := Line2D.new()
	var points := PackedVector2Array()
	for index in range(segments + 1):
		var angle := TAU * float(index) / float(segments)
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	line.points = points
	line.width = width
	line.default_color = color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	return line


func color_for(cue_id: String, params: Dictionary) -> Color:
	var _host = _host_ref.get_ref()
	var heal: Color = _host.HEAL_COLOR
	var enemy: Color = _host.ENEMY_COLOR
	var player: Color = _host.PLAYER_COLOR
	if cue_id.begins_with("heal"):
		return heal
	if cue_id.begins_with("warning") or cue_id.begins_with("explosion") or cue_id.ends_with(".enemy"):
		return enemy
	if cue_id.begins_with("shield") and "enemy" in cue_id:
		return Color("#FA7DA2")
	if cue_id.begins_with("shield"):
		return player
	if params.has("color") and params["color"] is Color:
		return params["color"]
	return player


func dark_for(cue_id: String) -> Color:
	var _host = _host_ref.get_ref()
	var enemy_dark: Color = _host.ENEMY_DARK
	var player_dark: Color = _host.PLAYER_DARK
	return enemy_dark if "enemy" in cue_id or "warning" in cue_id else player_dark
