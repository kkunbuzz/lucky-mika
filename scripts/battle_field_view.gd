class_name BattleFieldView
extends RefCounted
## 战场视图层：背景视差、程序化路面、镜头缩放与横向滚动。
#
# 只负责“战场背景怎么画、镜头怎么摆”，不碰单位与战斗判定。
# 节点仍挂在战斗控制器（host）下，本类持有引用并负责排版；
# 控制器每帧调用 scroll()，窗口变化时调用 layout()。

const SceneType = preload("res://scripts/parallax_scenes.gd")

var _host: Control = null
var _scene_id := "rain_street"

## 背景容器（视差层和调试用纯背景都在里面）。
var bg_layer: Node2D = null
var _bg_copies: Array[TextureRect] = []
var _bg_tile_w := 0.0
## 每层一条字典：node / copies / source_texture / rate / zoom / lift / tile_w 等。
var parallax_layers: Array = []
var _road: Polygon2D = null
var _road_edge: Polygon2D = null
var _road_dashes: Array[Polygon2D] = []
## 当前窗口高度换算出的实际镜头缩放（720p 时等于 BATTLE_ZOOM）。
var view_zoom := BattleConfig.BATTLE_ZOOM
## 战场在屏幕上的基准位置，震动时在它上面叠加偏移。
var field_base := Vector2.ZERO
## 99 号破壳复活期间的镜头偏焦权重（0=纯追米卡，1=向 99 号平滑偏移 32%）。
var _boss_focus_weight: float = 0.0
var _boss_focus_x: float = 0.0
var _boss_focus_hold: float = 0.0
## 第 10 关局内对话期间的双人居中对焦状态（非对话期权重严格为 0）。
var _story_focus_active: bool = false
var _story_focus_weight: float = 0.0
var _story_focus_x: float = 0.0
## 三区域推进开启时，镜头夹紧在当前战区左右沿（留少量边距让米卡可走到画面边缘而非撞在屏幕正中的空气墙）。
const ZONE_CAMERA_EDGE_PAD := 36.0
var _zone_camera_x: float = 0.0
var _zone_camera_ready: bool = false


## 首次构建：背景分层 + （没有视差包时的）程序化路面。
func build(host: Control, new_scene_id: String) -> void:
	_host = host
	_scene_id = new_scene_id
	_build_background()
	_build_ground()


## 切换视差场景（调试预览用）：清掉旧背景层后重建，路面层保持不动。
func rebuild(new_scene_id: String) -> void:
	_scene_id = new_scene_id
	if bg_layer != null:
		for child in bg_layer.get_children():
			child.queue_free()
	_build_parallax_layers()


## 窗口尺寸变化 / 开场：重算镜头并排版所有背景层；返回战场 Node2D 基准位置。
func layout(view_size: Vector2, field: Node2D, hero_x_pos: float) -> Vector2:
	view_zoom = _compute_view_zoom(view_size)
	var ground_y := view_size.y * BattleConfig.GROUND_RATIO
	if field != null:
		field.scale = Vector2(view_zoom, view_zoom)
	field_base = _camera_base_position(view_size, ground_y, hero_x_pos)
	if field != null:
		field.position = field_base
	_layout_background(view_size)
	_layout_road(view_size, ground_y)
	return field_base


## 重置 Boss 破壳镜头偏焦（重开战斗或清场时归零）。
func reset_focus() -> void:
	_boss_focus_weight = 0.0
	_boss_focus_x = 0.0
	_boss_focus_hold = 0.0
	_story_focus_active = false
	_story_focus_weight = 0.0
	_story_focus_x = 0.0
	_zone_camera_x = 0.0
	_zone_camera_ready = false


## 局内对话双人对焦：开启时平滑将两人中点移至画面正中，关闭后平滑归还给米卡追焦。
func set_story_focus(active: bool, world_x: float, _world_y: float = 0.0) -> void:
	_story_focus_active = active
	if active:
		_story_focus_x = world_x
		if _story_focus_weight <= 0.001:
			_story_focus_weight = 1.0


## 逐帧平滑推进 99 号破壳镜头偏焦权重；无复活演出时权重严格为 0，零行为变化。
func tick_focus(delta: float) -> void:
	var has_reviving_boss: bool = false
	if _host != null and is_instance_valid(_host):
		var enemies_var = _host.get("enemies")
		if enemies_var is Array:
			var enemy_list: Array = enemies_var
			for enemy in enemy_list:
				if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
					continue
				if String(enemy.enemy_key) != "boss99":
					continue
				if bool(enemy._reviving):
					has_reviving_boss = true
					_boss_focus_x = float(enemy.position.x)
					_boss_focus_hold = 0.45
					break
				elif _boss_focus_hold > 0.0 or _boss_focus_weight > 0.0:
					_boss_focus_x = float(enemy.position.x)
	if not has_reviving_boss and _boss_focus_hold > 0.0:
		_boss_focus_hold = maxf(0.0, _boss_focus_hold - delta)
	var target_weight: float = 1.0 if (has_reviving_boss or _boss_focus_hold > 0.0) else 0.0
	_boss_focus_weight = move_toward(_boss_focus_weight, target_weight, delta * 2.4)
	var story_target: float = 1.0 if _story_focus_active else 0.0
	_story_focus_weight = move_toward(_story_focus_weight, story_target, delta * 3.2)
	var hero_x_val: float = float(_host.call("hero_x")) \
		if (_host != null and is_instance_valid(_host) and _host.has_method("hero_x")) else 0.0
	var raw_tracked := _raw_focus_x(hero_x_val)
	var zoned := _zone_clamped_target(raw_tracked)
	if bool(zoned["active"]):
		var target_x: float = float(zoned["x"])
		if not _zone_camera_ready:
			_zone_camera_x = target_x
			_zone_camera_ready = true
		else:
			var blend: float = 1.0 - exp(-maxf(0.0, delta) * 9.0)
			_zone_camera_x = lerpf(_zone_camera_x, target_x, blend)
			if absf(_zone_camera_x - target_x) < 0.25:
				_zone_camera_x = target_x
	else:
		_zone_camera_ready = false


func _raw_focus_x(hero_x_pos: float) -> float:
	var tracked := hero_x_pos
	if _boss_focus_weight > 0.0001:
		tracked = lerpf(tracked, _boss_focus_x, 0.32 * _boss_focus_weight)
	if _story_focus_weight > 0.0001:
		tracked = lerpf(tracked, _story_focus_x, _story_focus_weight)
	return tracked


func _zone_clamped_target(raw_x: float) -> Dictionary:
	if _host == null or not is_instance_valid(_host):
		return {"active": false, "x": raw_x}
	var stage_adv = _host.get("_stage_advance")
	if stage_adv == null or not bool(stage_adv.enabled):
		return {"active": false, "x": raw_x}
	var view_w: float = maxf(1.0, float(_host.size.x))
	var half_visible: float = (view_w * 0.5) / maxf(0.01, view_zoom)
	var bounds: Vector2 = stage_adv.hero_x_bounds()
	var cam_min: float = bounds.x + half_visible - ZONE_CAMERA_EDGE_PAD
	var cam_max: float = bounds.y - half_visible + ZONE_CAMERA_EDGE_PAD
	if cam_min > cam_max:
		return {"active": true, "x": (bounds.x + bounds.y) * 0.5}
	return {"active": true, "x": clampf(raw_x, cam_min, cam_max)}


## 当前镜头的横向追踪焦点：平时 100% 跟随米卡，99 号破壳时偏转 32%，局内对话时居中双人中点；
## 三区域推进开启时夹紧在当前战区左右沿，直到 GO ▸ 解锁右沿后再平滑放行。
func focus_x(hero_x_pos: float) -> float:
	var raw_tracked := _raw_focus_x(hero_x_pos)
	var zoned := _zone_clamped_target(raw_tracked)
	if bool(zoned["active"]):
		if not _zone_camera_ready:
			_zone_camera_x = float(zoned["x"])
			_zone_camera_ready = true
		return _zone_camera_x
	return raw_tracked


## 战斗中每帧：路面虚线和背景跟着当前镜头焦点横向滚动（视差：背景慢，路面快）。
func scroll(hero_x_pos: float) -> void:
	# 镜头跟着追踪焦点平移，因此背景位移也要乘镜头倍率，路面才和脚底严丝合缝同步。
	var travel := focus_x(hero_x_pos) * view_zoom
	var offset := -travel
	for index in range(_road_dashes.size()):
		_road_dashes[index].position.x = float(index) * BattleConfig.DASH_SPACING + offset
	# 视差三层：各按自己的速度滚。
	for layer in parallax_layers:
		var tile_w := float(layer.get("tile_w", 0.0))
		if tile_w <= 0.0:
			continue
		var rate := float(layer.get("rate", 0.2))
		var copies: Array = layer["copies"]
		var shift := fposmod(-travel * rate, tile_w * 2.0)
		for index in range(copies.size()):
			var copy := copies[index] as TextureRect
			copy.position.x = shift + float(index - 2) * tile_w
	if bg_layer == null or _bg_tile_w <= 0.0:
		return
	var bg_offset := fposmod(-travel * BattleConfig.BACKGROUND_SCROLL_RATE, _bg_tile_w * 2.0)
	for index in range(_bg_copies.size()):
		_bg_copies[index].position.x = bg_offset + float(index - 2) * _bg_tile_w


## 震屏时背景层同步位移；field 由控制器自己抖（判定坐标在 field 内，不能交给视图层）。
func apply_shake_offset(offset: Vector2) -> void:
	if bg_layer != null:
		bg_layer.position = offset


## 震动结束精确回零：残偏移会被读成“画面歪了”。
func rest_shake() -> void:
	if bg_layer != null and bg_layer.position != Vector2.ZERO:
		bg_layer.position = Vector2.ZERO


## 不考虑震动的镜头基准；host 的震动逻辑在这个位置上叠加偏移。
func camera_base(view_size: Vector2, hero_x_pos: float) -> Vector2:
	var ground_y := view_size.y * BattleConfig.GROUND_RATIO
	return _camera_base_position(view_size, ground_y, hero_x_pos)


# ── 构建 ──────────────────────────────────────────────────────────

func _build_background() -> void:
	# 背景做成分层视差：三层从远到近，速度比路面慢（docs/024 §4）。
	bg_layer = Node2D.new()
	bg_layer.name = "BackgroundLayer"
	_host.add_child(bg_layer)
	_build_parallax_layers()
	var tint := ColorRect.new()
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.01, 0.02, 0.04, 0.28)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(tint)


## 前景图里「真正的路面」在裁切区内的相对高度（0=裁切上沿，1=图底）。
##
## 每张 AI 前景图最上面都有稀疏装饰：草丛、碎石、蘑菇、晶体。它们只占
## 几列宽，第一行不透明像素可能比路面高出几十像素。直接拿裁切上沿对齐
## 脚线，角色就会站在装饰上、看起来跑进了背景（2026-11-30 复现）。
## 这里按「整行基本铺满」找路面行，找不到就退回 0（等于旧行为）。
func _foreground_surface_rel(texture: Texture2D, crop_y: int) -> float:
	if texture == null:
		return 0.0
	var image := texture.get_image()
	if image == null or image.is_empty():
		return 0.0
	var width := image.get_width()
	var height := image.get_height()
	var cropped_h := height - crop_y
	if width <= 0 or cropped_h <= 1:
		return 0.0
	var need := int(ceil(float(BattleConfig.SURFACE_COLUMNS) * BattleConfig.SURFACE_COVERAGE))
	var xs: Array[int] = []
	for column in range(BattleConfig.SURFACE_COLUMNS):
		xs.append(clampi(
			int((float(column) + 0.5) * float(width) / float(BattleConfig.SURFACE_COLUMNS)),
			0, width - 1))
	for y in range(crop_y, height):
		var solid := 0
		for x in xs:
			if image.get_pixel(x, y).a > 0.06:
				solid += 1
				if solid >= need:
					return float(y - crop_y) / float(cropped_h)
	return 0.0


## 视差三层：每层四块拼图，左右交替翻转，接缝就不明显了。
func _build_parallax_layers() -> void:
	parallax_layers.clear()
	var scene: Dictionary = SceneType.get_scene(_scene_id)
	var scene_dir := String(scene.get("dir", ""))
	var foreground_road_top := clampf(float(scene.get("road_top", 0.706)), 0.0, 0.99)
	for layer in scene.get("layers", []):
		var file := String(layer.get("file", ""))
		var path := scene_dir + file
		if not ResourceLoader.exists(path):
			continue
		var source_texture := load(path) as Texture2D
		if source_texture == null:
			continue
		var is_foreground := file.begins_with("foreground")
		var draw_texture: Texture2D = source_texture
		var surface_rel := 0.0
		if is_foreground:
			# 每张 AI 前景图上方都有一段透明留白。先裁掉留白，
			# 否则平铺后各场景会得到完全不同的路面高度。
			var crop_y := clampi(
				roundi(foreground_road_top * float(source_texture.get_height())),
				0, source_texture.get_height() - 1)
			# 裁切后最上面往往还有草丛/碎石/晶体等装饰（只占几列宽），
			# 真正的路面要更往下才开始。量出来存着，排版时用它对齐脚线。
			surface_rel = _foreground_surface_rel(source_texture, crop_y)
			var atlas := AtlasTexture.new()
			atlas.atlas = source_texture
			atlas.region = Rect2(
				0.0,
				float(crop_y),
				float(source_texture.get_width()),
				float(source_texture.get_height()) - float(crop_y))
			atlas.filter_clip = true
			draw_texture = atlas
		var node := Node2D.new()
		node.name = "Parallax_%s" % file.get_basename()
		bg_layer.add_child(node)
		var copies: Array[TextureRect] = []
		for index in range(4):
			var copy := TextureRect.new()
			copy.texture = draw_texture
			copy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			copy.stretch_mode = TextureRect.STRETCH_SCALE
			copy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
			node.add_child(copy)
			copies.append(copy)
		parallax_layers.append({
			"node": node,
			"copies": copies,
			"file": file,
			"is_foreground": is_foreground,
			"surface_rel": surface_rel,
			"source_texture": source_texture,
			"rate": float(layer.get("rate", 0.2)),
			"zoom": float(layer.get("zoom", 1.0)),
			"lift": float(layer.get("lift", 0.0)),
			"tile_w": 0.0,
		})


func _build_ground() -> void:
	if not parallax_layers.is_empty():
		return  # 视差包的 foreground 就是路面，不用再画程序化的带子
	# 路面画成梯形：远端窄、近端宽（docs/024 §3）。
	_road = Polygon2D.new()
	_road.name = "Road"
	_road.color = BattleConfig.COLOR_GROUND
	_host.add_child(_road)
	_road_edge = Polygon2D.new()
	_road_edge.name = "RoadFarEdge"
	_road_edge.color = Color(0.26, 0.58, 0.70, 0.55)
	_host.add_child(_road_edge)
	_road_dashes.clear()
	for index in range(BattleConfig.DASH_COUNT):
		var dash := Polygon2D.new()
		dash.name = "Dash%d" % index
		dash.color = Color(0.78, 0.86, 0.92, 0.30)
		_host.add_child(dash)
		_road_dashes.append(dash)


# ── 排版 ──────────────────────────────────────────────────────────

func _compute_view_zoom(view_size: Vector2) -> float:
	## 720p 基准 1.5，1080p 为 2.25，保证取景比例不随分辨率变化。
	return BattleConfig.BATTLE_ZOOM * maxf(view_size.y, 1.0) / BattleConfig.FRAMING_BASE_HEIGHT


func _camera_base_position(view_size: Vector2, ground_y: float, hero_x_pos: float) -> Vector2:
	var tracked_x: float = focus_x(hero_x_pos)
	var anchor_ratio: float = lerpf(BattleConfig.CAMERA_ANCHOR_RATIO, 0.50, _story_focus_weight)
	return Vector2(
		view_size.x * anchor_ratio - tracked_x * view_zoom,
		ground_y)


## 背景：按屏幕尺寸铺满，每隔一格左右翻转一次，接缝就不明显了。
func _layout_background(view_size: Vector2) -> void:
	if not parallax_layers.is_empty():
		_layout_parallax(view_size)
		return
	if bg_layer == null:
		return
	var path := "res://assets/art/backgrounds/level_01_border.png"
	if not ResourceLoader.exists(path):
		return
	var texture := load(path) as Texture2D
	if texture == null:
		return
	var scale_factor := maxf(view_size.x / float(texture.get_width()), view_size.y / float(texture.get_height()))
	var tile_w := float(texture.get_width()) * scale_factor
	var tile_h := float(texture.get_height()) * scale_factor
	while _bg_copies.size() < 4:
		var copy := TextureRect.new()
		copy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		copy.stretch_mode = TextureRect.STRETCH_SCALE
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_layer.add_child(copy)
		_bg_copies.append(copy)
	for index in range(_bg_copies.size()):
		var copy := _bg_copies[index]
		copy.texture = texture
		copy.size = Vector2(tile_w, tile_h)
		copy.position = Vector2(float(index) * tile_w, 0.0)
		copy.flip_h = (index % 2) == 1
	_bg_tile_w = tile_w


## 三层的排版：底部对齐屏幕，路面那层正好铺在角色的脚线上。
func _layout_parallax(view_size: Vector2) -> void:
	for layer in parallax_layers:
		var copies: Array = layer["copies"]
		if copies.is_empty():
			continue
		var source_texture := layer.get("source_texture") as Texture2D
		if source_texture == null:
			continue
		var scale_factor := maxf(
			view_size.x / float(source_texture.get_width()),
			view_size.y / float(source_texture.get_height()))
		# 中景/远景可以单独缩一点或上移；数值按屏幕高度比例保存，换分辨率不跑位。
		scale_factor *= clampf(float(layer.get("zoom", 1.0)), 0.85, 1.0)
		var tile_w := float(source_texture.get_width()) * scale_factor
		var tile_h := float(source_texture.get_height()) * scale_factor
		var is_foreground := bool(layer.get("is_foreground", false))
		# 正常情况下贴底；缩图后高度不足时改为顶部对齐，底部空出的部分由路面盖住。
		var layer_y := minf(0.0, view_size.y - tile_h)
		layer_y -= view_size.y * clampf(float(layer.get("lift", 0.0)), 0.0, 0.15)
		var copy_h := tile_h
		if is_foreground:
			# 32% 路面下前景不再纵向压扁：保持原始纵横比铺宽度，
			# 路面行对齐角色最远脚线；路面区更高时整张等比放大，
			# 多出的部分裁到屏幕底部之外。
			# 注意对齐的是「路面行」而不是图片上沿：上沿上面还挂着装饰。
			var road_far_y := view_size.y * BattleConfig.GROUND_RATIO + BattleConfig.ROAD_FAR_Y * view_zoom
			var surface_rel := clampf(float(layer.get("surface_rel", 0.0)), 0.0, 0.6)
			var road_h := maxf(1.0, view_size.y - road_far_y)
			var surface_span := maxf(0.05, 1.0 - surface_rel)
			var min_scale := road_h / (surface_span * maxf(1.0, float(source_texture.get_height())))
			var foreground_scale := maxf(scale_factor, min_scale)
			tile_w = float(source_texture.get_width()) * foreground_scale
			copy_h = float(source_texture.get_height()) * foreground_scale
			layer_y = road_far_y - surface_rel * copy_h
		for index in range(copies.size()):
			var copy := copies[index] as TextureRect
			copy.size = Vector2(tile_w, copy_h)
			copy.position = Vector2(float(index) * tile_w, layer_y)
			copy.flip_h = (index % 2) == 1
		layer["tile_w"] = tile_w


## 路面：上窄下宽的梯形 + 中线的虚线段。
func _layout_road(view_size: Vector2, ground_y: float) -> void:
	if not parallax_layers.is_empty():
		return
	if _road != null:
		_road.polygon = PackedVector2Array([
			Vector2(0.0, ground_y + BattleConfig.ROAD_FAR_Y * view_zoom),
			Vector2(view_size.x, ground_y + BattleConfig.ROAD_FAR_Y * view_zoom),
			Vector2(view_size.x + 80.0, ground_y + BattleConfig.ROAD_NEAR_Y * view_zoom),
			Vector2(-80.0, ground_y + BattleConfig.ROAD_NEAR_Y * view_zoom),
		])
	if _road_edge != null:
		_road_edge.polygon = PackedVector2Array([
			Vector2(0.0, ground_y + BattleConfig.ROAD_FAR_Y * view_zoom),
			Vector2(view_size.x, ground_y + BattleConfig.ROAD_FAR_Y * view_zoom),
			Vector2(view_size.x, ground_y + BattleConfig.ROAD_FAR_Y * view_zoom + 3.0),
			Vector2(0.0, ground_y + BattleConfig.ROAD_FAR_Y * view_zoom + 3.0),
		])
	var dash_y := ground_y - 18.0 * view_zoom
	for dash in _road_dashes:
		dash.polygon = PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(72.0, 0.0),
			Vector2(72.0, 5.0),
			Vector2(0.0, 5.0),
		])
		dash.position = Vector2(dash.position.x, dash_y)
