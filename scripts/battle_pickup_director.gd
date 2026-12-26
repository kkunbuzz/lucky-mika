class_name BattlePickupDirector
extends RefCounted
## 战场地面掉落物与可击碎补给箱导演（M2.2 赌运小骰掉落 + M3.1 街角补给箱）。
#
# 纯程序化 32 色软色盘绘制（零 #000000，无 Area2D），由战场 step 统一推进与回收。
# host 保持弱类型，派生局部量显式标类型。

const TraitsType = preload("res://scripts/battle_traits.gd")

const PICKUP_RADIUS := 62.0
const PICKUP_LIFETIME := 14.0
const CRATE_HIT_RADIUS_X := 64.0
const CRATE_HIT_RADIUS_Y := 52.0

const CRATE_TEX_PATH := "res://assets/art/props/prop_supply_crate.png"
const MEDKIT_TEX_PATH := "res://assets/art/props/prop_medkit.png"
const LUCKY_DIE_TEX_PATH := "res://assets/art/props/prop_lucky_die_ground.png"

static var _prop_tex_cache: Dictionary = {}


static func load_prop_texture(path: String) -> Texture2D:
	if _prop_tex_cache.has(path):
		return _prop_tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		# Web .pck 与无头运行兼容：优先通过 FileAccess 字节流解码 PNG。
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
	_prop_tex_cache[path] = tex
	return tex

var _host = null
## 地面可拾取物：{node, kind, pos, age, lifetime, bob_phase}
var pickups: Array[Dictionary] = []
## 街角可击碎补给箱：{node, pos, hp, drop_kind, broken}
var crates: Array[Dictionary] = []


func initialize(host) -> void:
	_host = host


func clear_field() -> void:
	for item in pickups:
		var raw_node = item.get("node", null)
		if raw_node != null and is_instance_valid(raw_node):
			(raw_node as Node).queue_free()
	pickups.clear()
	for crate in crates:
		var raw_node = crate.get("node", null)
		if raw_node != null and is_instance_valid(raw_node):
			(raw_node as Node).queue_free()
	crates.clear()


## 在战场路面生成一枚可拾取物：kind = "lucky_die" | "candy"。
func spawn_pickup(world_pos: Vector2, kind: String = "lucky_die") -> Node2D:
	if _host == null or _host.field == null:
		return null
	var clamped_pos := Vector2(world_pos.x, _host.snap_to_lane_y(world_pos.y))
	var node := _PickupVisual.new()
	node.kind = kind
	node.position = clamped_pos
	node.z_index = 14
	var tex_path := MEDKIT_TEX_PATH if kind == "candy" else LUCKY_DIE_TEX_PATH
	node.apply_texture(load_prop_texture(tex_path))
	_host.field.add_child(node)
	pickups.append({
		"node": node,
		"kind": kind,
		"pos": clamped_pos,
		"age": 0.0,
		"lifetime": PICKUP_LIFETIME,
	})
	return node


## 生成一只街角可击碎补给箱（M3.1 推进段中途奖励）：米卡靠近挥击或冲撞即可打碎掉落补给。
func spawn_crate(world_pos: Vector2, drop_kind: String = "candy") -> Node2D:
	if _host == null or _host.field == null:
		return null
	var clamped_pos := Vector2(world_pos.x, _host.snap_to_lane_y(world_pos.y))
	var node := _CrateVisual.new()
	node.position = clamped_pos
	node.z_index = 12
	node.apply_texture(load_prop_texture(CRATE_TEX_PATH))
	_host.field.add_child(node)
	crates.append({
		"node": node,
		"pos": clamped_pos,
		"hp": 1,
		"drop_kind": drop_kind,
		"broken": false,
	})
	return node


## 尝试用米卡当前挥击/重击/冲刺敲碎附近的街角补给箱。
func hit_nearby_crates(hero) -> int:
	if hero == null or not is_instance_valid(hero) or crates.is_empty():
		return 0
	var broken_count := 0
	var facing: float = 1.0 if bool(hero.facing_right()) else -1.0
	var reach_x: float = float(hero.attack_range) + 46.0
	for index in range(crates.size() - 1, -1, -1):
		var crate: Dictionary = crates[index]
		if bool(crate.get("broken", false)):
			crates.remove_at(index)
			continue
		var pos: Vector2 = crate["pos"]
		var dx: float = pos.x - hero.position.x
		var dy: float = absf(pos.y - hero.position.y)
		if dy <= CRATE_HIT_RADIUS_Y and dx * facing >= -36.0 and absf(dx) <= reach_x:
			_break_crate(index)
			broken_count += 1
	return broken_count


func _break_crate(index: int) -> void:
	var crate: Dictionary = crates[index]
	crate["broken"] = true
	var pos: Vector2 = crate["pos"]
	var drop_kind := String(crate.get("drop_kind", "candy"))
	var raw_node = crate.get("node", null)
	if raw_node != null and is_instance_valid(raw_node):
		(raw_node as Node).queue_free()
	crates.remove_at(index)
	LuckyBattleFx.burst(_host.field, pos + Vector2(0.0, -24.0), Color("#f3c220"), 12, Vector2(0.0, -0.5))
	LuckyBattleFx.shockwave(_host.field, pos + Vector2(0.0, -14.0), Color("#6ae1cc"), 76.0, 3.5, 0.22, "crate_break")
	_host._sfx("hit_heavy")
	_host.add_trauma(0.14)
	spawn_pickup(pos + Vector2(18.0, 0.0), drop_kind)


func tick(step: float) -> void:
	var hero = _host.main_hero()
	var hero_valid: bool = hero != null and is_instance_valid(hero) and bool(hero.is_alive)
	# 米卡处于攻击判定帧或翻滚穿箱时自动击碎街角补给箱，零手感门槛。
	if hero_valid and not crates.is_empty():
		var attacking: bool = String(hero.attack_state) == "active" or bool(hero.is_dashing())
		if attacking:
			hit_nearby_crates(hero)
	for index in range(pickups.size() - 1, -1, -1):
		var item: Dictionary = pickups[index]
		var raw_node = item.get("node", null)
		if raw_node == null or not is_instance_valid(raw_node):
			pickups.remove_at(index)
			continue
		var node: Node2D = raw_node as Node2D
		var age: float = float(item.get("age", 0.0)) + step
		item["age"] = age
		if node.has_method("set_age"):
			node.set_age(age)
		if age >= float(item.get("lifetime", PICKUP_LIFETIME)):
			node.queue_free()
			pickups.remove_at(index)
			continue
		if hero_valid:
			var hero_pos: Vector2 = hero.position
			var pos: Vector2 = item["pos"]
			var dist: float = hero_pos.distance_to(pos)
			# 靠近时轻微磁吸，跑过即收不卡手。
			if dist <= PICKUP_RADIUS * 1.9 and dist > PICKUP_RADIUS * 0.65:
				var pull_dir: Vector2 = (hero_pos - pos).normalized()
				pos += pull_dir * 260.0 * step
				item["pos"] = pos
				node.position = pos
				dist = hero_pos.distance_to(pos)
			if dist <= PICKUP_RADIUS:
				_collect_pickup(hero, item)
				node.queue_free()
				pickups.remove_at(index)


func _collect_pickup(hero, item: Dictionary) -> void:
	var kind := String(item.get("kind", "lucky_die"))
	var pos: Vector2 = item["pos"]
	if kind == "candy":
		hero.apply_heal(18)
		LuckyBattleFx.burst(_host.field, pos + Vector2(0.0, -32.0), Color("#6ae1cc"), 10, Vector2(0.0, -0.6))
		_host._sfx("heal")
		if _host.has_method("_show_pickup_toast"):
			_host._show_pickup_toast("街角补给 · 回复 18 生命", BattleConfig.COLOR_SUCCESS)
		elif _host._hud != null and _host._hud.has_method("show_pickup_toast"):
			_host._hud.show_pickup_toast("街角补给 · 回复 18 生命", BattleConfig.COLOR_SUCCESS)
	else:
		var dld_star: int = hero.star_of("dodge_luck_drop") if hero.has_method("star_of") else 0
		var dld_vals: Dictionary = TraitsType.dodge_luck_drop_values(dld_star)
		var heal_amt: int = int(dld_vals["heal"])
		var cd_cut: float = float(dld_vals["cd_reduce"])
		hero.apply_heal(heal_amt)
		hero._heavy_cooldown = maxf(0.0, float(hero._heavy_cooldown) - cd_cut)
		hero._throw_cooldown = maxf(0.0, float(hero._throw_cooldown) - cd_cut)
		_host._add_combo(2)
		LuckyBattleFx.burst(_host.field, pos + Vector2(0.0, -36.0), Color("#f3c220"), 12, Vector2(0.0, -0.7))
		LuckyBattleFx.shockwave(_host.field, pos + Vector2(0.0, -24.0), Color("#6ae1cc"), 64.0, 3.0, 0.20, "lucky_pickup")
		_host._sfx("stamp")
		if _host.has_method("_show_pickup_toast"):
			_host._show_pickup_toast("幸运小骰 · 回血 + 冷却缩减", Color("#f3c220"))
		elif _host._hud != null and _host._hud.has_method("show_pickup_toast"):
			_host._hud.show_pickup_toast("幸运小骰 · 回血 + 冷却缩减", Color("#f3c220"))


class _PickupVisual:
	extends Node2D

	var kind := "lucky_die"
	var _age := 0.0
	var _sprite: Sprite2D = null

	func apply_texture(tex: Texture2D) -> void:
		if tex == null:
			return
		if _sprite == null:
			_sprite = Sprite2D.new()
			_sprite.name = "PickupSprite"
			_sprite.centered = true
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_sprite.scale = Vector2(1.45, 1.45)
			add_child(_sprite)
		_sprite.texture = tex
		_sprite.position = Vector2(0.0, -24.0)
		queue_redraw()

	func set_age(value: float) -> void:
		_age = value
		if _sprite != null:
			var bob := sin(_age * 5.2) * 5.0
			_sprite.position = Vector2(0.0, -24.0 + bob)
		queue_redraw()

	func _draw() -> void:
		var bob := sin(_age * 5.2) * 5.0
		var center := Vector2(0.0, -24.0 + bob)
		# 地面软阴影（绝不用纯黑）。
		draw_colored_polygon(
			_ellipse_pts(Vector2(0.0, -2.0), 17.0, 6.0, 12),
			Color("#2c3840", 0.35))
		# 薄荷/暖金呼吸光环，保证激战中掉落物一目了然。
		var glow_r := 19.0 + sin(_age * 7.0) * 2.5
		var glow_col := Color("#6ae1cc", 0.22) if kind == "candy" else Color("#f3c220", 0.22)
		draw_circle(center, glow_r, glow_col)
		if _sprite != null and _sprite.texture != null:
			return
		if kind == "candy":
			# 缺图回退：奶油薄荷急救盒。
			var rect := Rect2(center - Vector2(11.0, 11.0), Vector2(22.0, 22.0))
			draw_rect(rect, Color("#fff8e8"), true)
			draw_rect(rect, Color("#2c3840"), false, 2.5)
			draw_line(center + Vector2(-5.0, 0.0), center + Vector2(5.0, 0.0), Color("#e07a5f"), 3.5)
			draw_line(center + Vector2(0.0, -5.0), center + Vector2(0.0, 5.0), Color("#e07a5f"), 3.5)
		else:
			# 缺图回退：幸运小骰。
			var rect := Rect2(center - Vector2(12.0, 12.0), Vector2(24.0, 24.0))
			draw_rect(rect, Color("#fff8e8"), true)
			draw_rect(rect, Color("#f3c220"), false, 3.0)
			for pip in [Vector2(-5, -5), Vector2(5, -5), Vector2(-5, 0), Vector2(5, 0), Vector2(-5, 5), Vector2(5, 5)]:
				draw_circle(center + pip, 2.1, Color("#2c3840"))

	func _ellipse_pts(c: Vector2, rx: float, ry: float, segs: int) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in range(segs):
			var a := TAU * float(i) / float(segs)
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		return pts


class _CrateVisual:
	extends Node2D

	var _sprite: Sprite2D = null

	func apply_texture(tex: Texture2D) -> void:
		if tex == null:
			return
		if _sprite == null:
			_sprite = Sprite2D.new()
			_sprite.name = "CrateSprite"
			_sprite.centered = true
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_sprite.scale = Vector2(1.25, 1.25)
			add_child(_sprite)
		_sprite.texture = tex
		var half_h: float = float(tex.get_height()) * 0.5 * 1.25
		_sprite.position = Vector2(0.0, -half_h + 2.0)
		queue_redraw()

	func _draw() -> void:
		# 地面软阴影。
		var shadow := PackedVector2Array()
		for i in range(12):
			var a := TAU * float(i) / 12.0
			shadow.append(Vector2(cos(a) * 28.0, -2.0 + sin(a) * 8.5))
		draw_colored_polygon(shadow, Color("#2c3840", 0.34))
		if _sprite != null and _sprite.texture != null:
			return
		# 缺图回退：手帐木纹补给箱。
		var box := Rect2(Vector2(-22.0, -44.0), Vector2(44.0, 42.0))
		draw_rect(box, Color("#d4a373"), true)
		draw_rect(Rect2(Vector2(-22.0, -44.0), Vector2(44.0, 12.0)), Color("#e8c39e"), true)
		draw_rect(box, Color("#2c3840"), false, 3.0)
		draw_line(Vector2(-22.0, -32.0), Vector2(22.0, -32.0), Color("#2c3840"), 2.0)
		draw_rect(Rect2(Vector2(-7.0, -44.0), Vector2(14.0, 42.0)), Color("#6ae1cc", 0.85), true)
		draw_rect(Rect2(Vector2(-7.0, -44.0), Vector2(14.0, 42.0)), Color("#2c3840"), false, 2.0)
		draw_circle(Vector2(0.0, -20.0), 4.5, Color("#f3c220"))
