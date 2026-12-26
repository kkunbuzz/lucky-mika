class_name BattleEnemyRig2D
extends Node2D
## 256px 非人形机械敌人的轻量化部件动画节点，挂在 LuckyBattleActor.sprite 下。
#
# 挂在 sprite 下并隐藏 sprite.self_modulate，可无缝继承宿主的 scale（透视/挤压）、
# position（挥击位移/抖动）、modulate（受击白闪）与全部白盒测试对 sprite 的契约。

const RIG_SPECS := {
	"enemy_scout": {
		"kind": "hover_drone",
		"body": "res://assets/art/cast/rigs/en12_scout_body.png",
		"hover_amp": 7.5,
		"hover_speed": 4.6,
		"thruster_offset": Vector2(-8.0, 56.0),
		"eye_offset": Vector2(20.0, -4.0),
	},
	"boss_v3_crystal": {
		"kind": "crystal_guardian",
		"body": "res://assets/art/cast/rigs/en87_crystal_core.png",
		"prism": "res://assets/art/cast/rigs/en87_crystal_prism.png",
		"prism_count": 4,
		"orbit_rx": 106.0,
		"orbit_ry": 34.0,
		"orbit_speed": 1.85,
		"hover_amp": 6.5,
		"hover_speed": 2.9,
		"eye_offset": Vector2(12.0, -14.0),
	},
	"enemy_mortar": {
		"kind": "mortar_walker",
		"body": "res://assets/art/cast/rigs/en85_mortar_body.png",
		"hover_amp": 2.2,
		"hover_speed": 3.4,
		"eye_offset": Vector2(22.0, 22.0),
		"muzzle_offset": Vector2(34.0, -18.0),
	},
	"boss_lilliput_spider": {
		"kind": "mech_spider",
		"body": "res://assets/art/cast/rigs/en84_spider_body.png",
		"hover_amp": 3.8,
		"hover_speed": 4.2,
		"eye_offset": Vector2(54.0, 14.0),
	},
}

const ENEMY_ACTION_LAYOUTS_PATH := "res://assets/art/cast/enemy_action_layouts.json"

static var _layouts_cache: Dictionary = {}

var _unit_key: String = ""
var _spec: Dictionary = {}
var _sprite: AnimatedSprite2D = null
var _body_pivot: Node2D = null
var _body_sprite: Sprite2D = null
var _prisms: Array[Sprite2D] = []
var _thruster_poly: Polygon2D = null
var _telegraph_star: Node2D = null
var _time: float = 0.0
var _anim_time: float = 0.0
var _last_anim: StringName = &""
var _telegraph_timer: float = 0.0


static func _layout_for_unit(key: String) -> Dictionary:
	if _layouts_cache.is_empty() and FileAccess.file_exists(ENEMY_ACTION_LAYOUTS_PATH):
		var file := FileAccess.open(ENEMY_ACTION_LAYOUTS_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				var chars: Variant = (parsed as Dictionary).get("characters", {})
				if typeof(chars) == TYPE_DICTIONARY:
					_layouts_cache = chars as Dictionary
	var entry: Variant = _layouts_cache.get(key, {})
	return entry as Dictionary if typeof(entry) == TYPE_DICTIONARY else {}


static func layout_disables_static_rig(layout: Dictionary) -> bool:
	if layout.is_empty():
		return false
	if bool(layout.get("disable_static_rig", false)) or bool(layout.get("m5_animated", false)):
		return true
	var src_char: String = String(layout.get("source_character", ""))
	if src_char.contains("M5 Rework 256"):
		return true
	return false


static func supports_unit(key: String) -> bool:
	if not RIG_SPECS.has(key):
		return false
	if layout_disables_static_rig(_layout_for_unit(key)):
		return false
	var spec: Dictionary = RIG_SPECS[key]
	var body_path: String = String(spec.get("body", ""))
	return body_path != "" and (ResourceLoader.exists(body_path) or FileAccess.file_exists(body_path))


## 供图鉴与立绘面板复用新 256px 部件本体，保证 UI 与战场视觉一致、绝不回显旧条带。
## 即使 M5b 启用真帧动画关闭了战斗静态 Rig，图鉴与对话头像仍继续复用 rigs/* 立绘。
static func portrait_path(key: String) -> String:
	if not RIG_SPECS.has(key):
		return ""
	var spec: Dictionary = RIG_SPECS[key]
	var body_path: String = String(spec.get("body", ""))
	if body_path == "" or (not ResourceLoader.exists(body_path) and not FileAccess.file_exists(body_path)):
		return ""
	return body_path


func setup(key: String, host_sprite: AnimatedSprite2D) -> bool:
	if not supports_unit(key):
		return false
	_unit_key = key
	_spec = RIG_SPECS[key]
	_sprite = host_sprite
	_clear_children()
	_build_parts()
	return true


## 同步 F1 外描边 + 轮廓光材质到部件精灵节点（不影响血条与名牌）。
func apply_sprite_material(mat: Material) -> void:
	if _body_sprite != null and is_instance_valid(_body_sprite):
		_body_sprite.material = mat
	for prism in _prisms:
		if prism != null and is_instance_valid(prism):
			prism.material = mat


func trigger_telegraph_flash(duration: float = 0.28) -> void:
	_telegraph_timer = maxf(_telegraph_timer, duration)


func _clear_children() -> void:
	for child in get_children():
		child.queue_free()
	_prisms.clear()
	_body_pivot = null
	_body_sprite = null
	_thruster_poly = null
	_telegraph_star = null


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	if FileAccess.file_exists(path):
		# Web .pck 内贴图需通过 FileAccess 字节流解码，不能依赖宿主机 globalize_path。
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


func _build_parts() -> void:
	_body_pivot = Node2D.new()
	_body_pivot.name = "RigBodyPivot"
	add_child(_body_pivot)

	var body_tex: Texture2D = _load_tex(String(_spec.get("body", "")))
	_body_sprite = Sprite2D.new()
	_body_sprite.name = "RigBodySprite"
	_body_sprite.texture = body_tex
	_body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_body_pivot.add_child(_body_sprite)

	var kind: String = String(_spec.get("kind", ""))
	if kind == "hover_drone":
		_build_hover_thruster()
	elif kind == "crystal_guardian":
		_build_crystal_prisms()

	_build_telegraph_star()


func _build_hover_thruster() -> void:
	# 悬浮无人机底部的高频尾焰脉冲，赋予明显的悬空与冲刺速度感。
	_thruster_poly = Polygon2D.new()
	_thruster_poly.name = "ThrusterFlame"
	_thruster_poly.polygon = PackedVector2Array([
		Vector2(-10.0, 0.0),
		Vector2(10.0, 0.0),
		Vector2(4.0, 18.0),
		Vector2(0.0, 26.0),
		Vector2(-4.0, 18.0),
	])
	_thruster_poly.color = Color("#FF6B6B", 0.78)
	_thruster_poly.position = _spec.get("thruster_offset", Vector2(-8.0, 56.0))
	_thruster_poly.z_index = -1
	_body_pivot.add_child(_thruster_poly)


func _build_crystal_prisms() -> void:
	var prism_tex: Texture2D = _load_tex(String(_spec.get("prism", "")))
	if prism_tex == null:
		return
	var count: int = int(_spec.get("prism_count", 4))
	for i in range(count):
		var prism := Sprite2D.new()
		prism.name = "CrystalPrism%d" % i
		prism.texture = prism_tex
		prism.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(prism)
		_prisms.append(prism)


func _build_telegraph_star() -> void:
	_telegraph_star = Node2D.new()
	_telegraph_star.name = "TelegraphStar"
	_telegraph_star.visible = false
	_telegraph_star.z_index = 6
	var outer := Polygon2D.new()
	outer.polygon = PackedVector2Array([
		Vector2(0.0, -28.0), Vector2(6.0, -6.0),
		Vector2(28.0, 0.0), Vector2(6.0, 6.0),
		Vector2(0.0, 28.0), Vector2(-6.0, 6.0),
		Vector2(-28.0, 0.0), Vector2(-6.0, -6.0),
	])
	outer.color = Color("#FF4D6D", 0.92)
	_telegraph_star.add_child(outer)
	var inner := Polygon2D.new()
	inner.polygon = PackedVector2Array([
		Vector2(0.0, -14.0), Vector2(3.5, -3.5),
		Vector2(14.0, 0.0), Vector2(3.5, 3.5),
		Vector2(0.0, 14.0), Vector2(-3.5, 3.5),
		Vector2(-14.0, 0.0), Vector2(-3.5, -3.5),
	])
	inner.color = Color("#FFF9EA", 1.0)
	_telegraph_star.add_child(inner)
	_telegraph_star.position = _spec.get("eye_offset", Vector2(14.0, -10.0))
	_body_pivot.add_child(_telegraph_star)


func _normalize_anim_name(anim: StringName) -> String:
	var raw: String = String(anim)
	if _unit_key != "" and raw.begins_with(_unit_key + "_"):
		return raw.substr(_unit_key.length() + 1)
	return raw


func _process(delta: float) -> void:
	if _sprite == null or not is_instance_valid(_sprite) or _body_pivot == null:
		return
	# 持续锁死底层旧条带完全透明，防止任何外部状态切换意外露出旧图集。
	if _sprite.self_modulate.a > 0.0:
		_sprite.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	_time += delta
	var anim: StringName = _sprite.animation
	if anim != _last_anim:
		_last_anim = anim
		_anim_time = 0.0
	else:
		_anim_time += delta

	# 跟随宿主 sprite.flip_h 水平翻转，保持 3/4 侧身朝向一致。
	var dir_sign: float = -1.0 if _sprite.flip_h else 1.0
	scale.x = dir_sign

	var hover_amp: float = float(_spec.get("hover_amp", 6.0))
	var hover_speed: float = float(_spec.get("hover_speed", 3.5))
	var base_bob: float = sin(_time * hover_speed) * hover_amp

	var body_pos := Vector2(0.0, base_bob)
	var body_rot: float = 0.0
	var body_scale := Vector2.ONE
	var orbit_expand: float = 1.0
	var orbit_speed_mult: float = 1.0
	var collapse_ratio: float = 0.0

	var anim_str: String = _normalize_anim_name(anim)
	var kind: String = String(_spec.get("kind", ""))
	if kind == "mortar_walker":
		# 三脚迫击炮：待机稳重呼吸、移动小步颠簸、开火先深蹲蓄力再剧烈后坐力回弹。
		body_pos.y = absf(sin(_time * hover_speed)) * -hover_amp
		if anim_str == "walk":
			body_pos.y = absf(sin(_time * 10.5)) * -7.0
			body_rot = sin(_time * 10.5) * 0.08
		elif anim_str == "cast" or anim_str == "attack" or anim_str == "attack_2":
			if _anim_time < 0.22:
				var t: float = _anim_time / 0.22
				body_scale = Vector2(lerpf(1.0, 1.14, t), lerpf(1.0, 0.84, t))
				body_pos.y = lerpf(0.0, 14.0, t)
				body_rot = lerpf(0.0, -0.10, t)
			elif _anim_time < 0.42:
				var t2: float = (_anim_time - 0.22) / 0.20
				body_scale = Vector2(lerpf(0.86, 1.0, t2), lerpf(1.18, 1.0, t2))
				body_pos = Vector2(lerpf(-16.0, 0.0, t2), lerpf(-10.0, 0.0, t2))
				body_rot = lerpf(-0.18, 0.0, t2)
		elif anim_str == "hurt":
			var shake: float = sin(_anim_time * 52.0) * exp(-_anim_time * 7.0)
			body_pos.x = -12.0 + shake * 7.0
			body_rot = -0.18 + shake * 0.08
		elif anim_str == "knockback":
			# 击飞浮空姿态：向后掀仰翻滚并在落地期回稳，不下沉穿地。
			var kb_t: float = clampf(_anim_time / 0.65, 0.0, 1.0)
			var kb_arc: float = sin(kb_t * PI)
			body_pos = Vector2(-14.0 * kb_arc, -10.0 * kb_arc)
			body_rot = lerpf(-0.35, -0.92, kb_arc)
			body_scale = Vector2(lerpf(1.0, 0.90, kb_arc), lerpf(1.0, 1.10, kb_arc))
		elif anim_str == "down":
			collapse_ratio = clampf(_anim_time / 0.42, 0.0, 1.0)
			body_pos.y = lerpf(0.0, 34.0, collapse_ratio * collapse_ratio)
			body_rot = lerpf(0.0, -1.15, collapse_ratio)
	elif kind == "mech_spider":
		# 巨型机械蛛卫：高频率步态起伏、蓄力压低躯干并后拉、扑击猛烈前冲拉伸。
		body_pos.y = sin(_time * hover_speed) * hover_amp
		if anim_str == "walk":
			body_pos.y = absf(sin(_time * 13.0)) * -9.0
			body_rot = sin(_time * 13.0) * 0.07
		elif anim_str == "attack" or anim_str == "attack_2" or anim_str == "heavy" or anim_str == "push" or anim_str == "cast":
			var punch_boost: float = 1.25 if (anim_str == "heavy" or anim_str == "push") else 1.0
			if _anim_time < 0.16:
				var t: float = _anim_time / 0.16
				body_pos = Vector2(lerpf(0.0, -24.0 * punch_boost, t), lerpf(0.0, 16.0 * punch_boost, t))
				body_scale = Vector2(lerpf(1.0, 1.12, t), lerpf(1.0, 0.84, t))
				body_rot = lerpf(0.0, -0.14 * punch_boost, t)
			elif _anim_time < 0.34:
				var t2: float = (_anim_time - 0.16) / 0.18
				body_pos = Vector2(lerpf(-24.0 * punch_boost, 34.0 * punch_boost, minf(1.0, t2 * 1.6)), lerpf(16.0 * punch_boost, -14.0, minf(1.0, t2 * 1.4)))
				body_scale = Vector2(lerpf(1.18, 1.0, t2), lerpf(0.86, 1.0, t2))
				body_rot = lerpf(-0.14 * punch_boost, 0.16 * punch_boost, minf(1.0, t2 * 1.5))
			else:
				var t3: float = clampf((_anim_time - 0.34) / 0.18, 0.0, 1.0)
				body_pos = Vector2(lerpf(34.0 * punch_boost, 0.0, t3), lerpf(-14.0, 0.0, t3))
				body_rot = lerpf(0.16 * punch_boost, 0.0, t3)
		elif anim_str == "hurt":
			var shake: float = sin(_anim_time * 52.0) * exp(-_anim_time * 7.0)
			body_pos.x = -16.0 + shake * 8.0
			body_rot = -0.16 + shake * 0.08
			body_scale = Vector2(0.92, 1.08)
		elif anim_str == "knockback":
			var kb_t: float = clampf(_anim_time / 0.65, 0.0, 1.0)
			var kb_arc: float = sin(kb_t * PI)
			body_pos = Vector2(-18.0 * kb_arc, -12.0 * kb_arc)
			body_rot = lerpf(-0.28, -0.82, kb_arc)
			body_scale = Vector2(lerpf(1.0, 0.90, kb_arc), lerpf(1.0, 1.10, kb_arc))
		elif anim_str == "down":
			collapse_ratio = clampf(_anim_time / 0.45, 0.0, 1.0)
			body_pos.y = lerpf(0.0, 42.0, collapse_ratio * collapse_ratio)
			body_rot = lerpf(0.0, -1.45, collapse_ratio)
			body_scale = Vector2(1.0, lerpf(1.0, 0.86, collapse_ratio))
	elif anim_str == "walk":
		body_pos.y = sin(_time * hover_speed * 1.45) * (hover_amp * 0.85)
		body_rot = 0.14
	elif anim_str == "attack" or anim_str == "attack_2" or anim_str == "heavy" or anim_str == "push":
		# 先蓄力后拉（0~0.14s）→ 再爆发前冲与拉伸（0.14~0.32s）→ 回弹，打出鲜明的打击节奏。
		var strong_mult: float = 1.28 if (anim_str == "heavy" or anim_str == "push") else 1.0
		if _anim_time < 0.14:
			var t: float = _anim_time / 0.14
			body_pos.x = lerpf(0.0, -18.0 * strong_mult, t)
			body_rot = lerpf(0.0, -0.22 * strong_mult, t)
			body_scale = Vector2(lerpf(1.0, 0.90, t), lerpf(1.0, 1.10, t))
			orbit_expand = lerpf(1.0, 0.78, t)
			orbit_speed_mult = 2.4 * strong_mult
		elif _anim_time < 0.30:
			var t2: float = (_anim_time - 0.14) / 0.16
			body_pos.x = lerpf(-18.0 * strong_mult, 26.0 * strong_mult, minf(1.0, t2 * 1.6))
			body_rot = lerpf(-0.22 * strong_mult, 0.24 * strong_mult, minf(1.0, t2 * 1.5))
			body_scale = Vector2(lerpf(1.16, 1.0, t2), lerpf(0.88, 1.0, t2))
			orbit_expand = lerpf(0.78, 1.38 * strong_mult, minf(1.0, t2 * 1.4))
			orbit_speed_mult = 3.2 * strong_mult
		else:
			var t3: float = clampf((_anim_time - 0.30) / 0.18, 0.0, 1.0)
			body_pos.x = lerpf(26.0 * strong_mult, 0.0, t3)
			body_rot = lerpf(0.24 * strong_mult, 0.0, t3)
			orbit_expand = lerpf(1.38 * strong_mult, 1.0, t3)
	elif anim_str == "cast":
		var pulse: float = sin(_anim_time * 16.0)
		body_pos.y = base_bob - 10.0 + pulse * 3.0
		body_scale = Vector2(1.0 + pulse * 0.05, 1.0 - pulse * 0.05)
		orbit_expand = 1.42 + pulse * 0.12
		orbit_speed_mult = 3.6
	elif anim_str == "hurt":
		var shake: float = sin(_anim_time * 52.0) * exp(-_anim_time * 7.0)
		body_pos.x = -14.0 + shake * 8.0
		body_rot = -0.26 + shake * 0.12
		body_scale = Vector2(0.88, 1.12)
		orbit_expand = 1.25
	elif anim_str == "knockback":
		# 无人机/水晶被击飞浮空：后仰翻滚 + 棱晶外扩震荡，落地前不坠穿脚底基线。
		var kb_t: float = clampf(_anim_time / 0.65, 0.0, 1.0)
		var kb_arc: float = sin(kb_t * PI)
		body_pos = Vector2(-16.0 * kb_arc, -12.0 * kb_arc)
		body_rot = lerpf(-0.32, -0.96, kb_arc)
		body_scale = Vector2(lerpf(1.0, 0.88, kb_arc), lerpf(1.0, 1.12, kb_arc))
		orbit_expand = lerpf(1.0, 1.48, kb_arc)
		orbit_speed_mult = 2.6
	elif anim_str == "down":
		collapse_ratio = clampf(_anim_time / 0.42, 0.0, 1.0)
		body_pos.y = lerpf(base_bob, 64.0, collapse_ratio * collapse_ratio)
		body_rot = lerpf(0.0, -1.25, collapse_ratio)
		body_scale = Vector2(1.0, lerpf(1.0, 0.85, collapse_ratio))
		orbit_expand = lerpf(1.0, 1.55, collapse_ratio)

	_body_pivot.position = body_pos
	_body_pivot.rotation = body_rot
	_body_pivot.scale = body_scale

	if _thruster_poly != null:
		var flame_scale: float = 0.85 + 0.35 * sin(_time * 28.0)
		if anim_str == "walk" or anim_str == "attack":
			flame_scale *= 1.35
		_thruster_poly.scale = Vector2(1.0, flame_scale)
		_thruster_poly.visible = collapse_ratio < 0.7

	if not _prisms.is_empty():
		var rx: float = float(_spec.get("orbit_rx", 106.0)) * orbit_expand
		var ry: float = float(_spec.get("orbit_ry", 34.0)) * orbit_expand
		var base_speed: float = float(_spec.get("orbit_speed", 1.85)) * orbit_speed_mult
		var count: int = _prisms.size()
		for i in range(count):
			var prism: Sprite2D = _prisms[i]
			var angle: float = _time * base_speed + (TAU * float(i) / float(count))
			var px: float = cos(angle) * rx
			var py: float = sin(angle) * ry + body_pos.y - 8.0
			if collapse_ratio > 0.0:
				py = lerpf(py, 78.0, collapse_ratio * collapse_ratio)
			prism.position = Vector2(px, py)
			var depth: float = (sin(angle) + 1.0) * 0.5
			var pscale: float = lerpf(0.76, 1.08, depth)
			prism.scale = Vector2(pscale, pscale)
			prism.z_index = 2 if sin(angle) >= 0.0 else -2
			prism.rotation = sin(_time * 3.0 + float(i)) * 0.14 + collapse_ratio * 1.1
			prism.modulate = Color(1.0, 1.0, 1.0, lerpf(1.0, 0.35, collapse_ratio))

	if _telegraph_star != null:
		if _telegraph_timer > 0.0:
			_telegraph_timer = maxf(0.0, _telegraph_timer - delta)
			_telegraph_star.visible = true
			var pulse_s: float = 0.75 + 0.55 * sin(_time * 34.0)
			_telegraph_star.scale = Vector2(pulse_s, pulse_s)
			_telegraph_star.rotation = _time * 4.5
		else:
			_telegraph_star.visible = false
