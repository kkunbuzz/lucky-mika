class_name LuckyBattleStageProp
extends Node2D
## 战场 2.5D 轻量地面微机制节点：直接挂在 RealtimeBattle.field（y_sort_enabled）内，
## 无需切割或重绘视差背景 PNG，全部颜色严格取自 palette.soft.lock.json（32 色柔和粉彩，零 #000000）。
##
## 支持四类微机制：
##   - "puddle"      : 雨夜街 / 江南水乡 贴地反光水洼（翻滚增距减冷却、敌人滑退增距）
##   - "crystal"     : 水晶洞穴 可碎共鸣晶簇（2 击碎裂造成棱镜溅射 + 给米卡套短护盾）
##   - "spore_pad"   : 蘑菇花园 弹性孢子伞垫（踩垫出招或击退落垫弹起周围杂兵接空连）
##   - "steam_grate" : 发条城 / 齿轮工厂 间歇蒸汽格栅（对米卡 0 扣血轻托，对敌人破盾顶飞）

const KIND_PUDDLE := "puddle"
const KIND_CRYSTAL := "crystal"
const KIND_SPORE_PAD := "spore_pad"
const KIND_STEAM_GRATE := "steam_grate"
const KIND_SPRING_PAD := "spring_pad"
const KIND_SAND_VORTEX := "sand_vortex"

const STEAM_IDLE := "idle"
const STEAM_WARN := "warn"
const STEAM_ERUPT := "erupt"

const PX_GRID := 3.0
const PROP_ART_DIR := "res://assets/art/props/"

static var _prop_tex_cache: Dictionary = {}

# 严格锁定 palette.soft.lock.json 色值
const C_INK := Color("#0D0C0E")
const C_DARK := Color("#2E2C32")
const C_DARK2 := Color("#3F3E40")
const C_GREY := Color("#CCCBC8")
const C_WHITE := Color("#FFF9EA")
const C_CREAM := Color("#FCEAE1")
const C_WARM := Color("#F2A58E")
const C_TAN := Color("#ECCBAF")
const C_PINK_DK := Color("#AD5A70")
const C_PINK := Color("#F691AE")
const C_PINK_HOT := Color("#FB4F83")
const C_RED := Color("#CD3C63")
const C_TEAL_DK := Color("#294B48")
const C_TEAL_D := Color("#36A592")
const C_TEAL := Color("#51A79F")
const C_TEAL_LT := Color("#6AE1CC")
const C_MINT_PALE := Color("#9DD8C9")
const C_MINT := Color("#50C4B0")

const STEAM_IDLE_DURATION := 3.4
const STEAM_WARN_DURATION := 0.95
const STEAM_ERUPT_DURATION := 0.45
const VORTEX_IDLE_DURATION := 2.6
const VORTEX_ACTIVE_DURATION := 1.75
const CRYSTAL_SHATTER_ANIM_DURATION := 0.42
const BOUNCE_COOLDOWN_DURATION := 1.8

var kind := KIND_PUDDLE
var lane_index := 1
var hp := 2
var max_hp := 2
var is_broken := false
var hit_cooldown := 0.0
var bounce_cooldown := 0.0

var steam_state := STEAM_IDLE
var steam_timer := STEAM_IDLE_DURATION
var steam_erupt_dispatched := false
var vortex_active := false
var vortex_timer := VORTEX_IDLE_DURATION

var _anim_clock := 0.0
var _ripple_timer := 0.0
var _bounce_squash := 0.0
var _hit_flash := 0.0
var _shatter_anim_timer := 0.0
var _proximity_focus := false
var _proximity_glow := 0.0
var _persp_scale := 1.0
var _sprite: Sprite2D = null
var _sprite_state_key := ""
var _strip_frame_timer := 0.0


static func load_prop_texture(path: String) -> Texture2D:
	if _prop_tex_cache.has(path):
		return _prop_tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_prop_tex_cache[path] = tex
	return tex


func configure(prop_kind: String, world_pos: Vector2, lane_idx: int, phase_offset: float = 0.0) -> void:
	kind = prop_kind
	position = world_pos
	lane_index = lane_idx
	_anim_clock = phase_offset
	is_broken = false
	hit_cooldown = 0.0
	bounce_cooldown = 0.0
	_ripple_timer = 0.0
	_bounce_squash = 0.0
	_hit_flash = 0.0
	_shatter_anim_timer = 0.0
	_proximity_focus = false
	_proximity_glow = 0.0
	_strip_frame_timer = 0.0
	match kind:
		KIND_PUDDLE:
			# 贴地水洼压在角色脚底之下、路面之上
			z_index = -1
		KIND_STEAM_GRATE:
			z_index = -1
			steam_state = STEAM_IDLE
			steam_timer = maxf(1.2, STEAM_IDLE_DURATION - fmod(phase_offset, 1.8))
			steam_erupt_dispatched = false
		KIND_SPORE_PAD:
			z_index = -1
		KIND_SPRING_PAD:
			z_index = -1
		KIND_SAND_VORTEX:
			z_index = -1
			vortex_active = false
			vortex_timer = maxf(1.0, VORTEX_IDLE_DURATION - fmod(phase_offset, 1.4))
		KIND_CRYSTAL:
			# 立面小晶簇保持 z_index=0 参与 field.y_sort 纵深前后遮挡
			z_index = 0
			hp = 2
			max_hp = 2
	_sprite_state_key = ""
	_sync_prop_sprite()
	_sync_sprite_fx()
	queue_redraw()


func set_proximity_focus(is_near: bool) -> void:
	_proximity_focus = is_near


func _current_visual_state() -> String:
	match kind:
		KIND_CRYSTAL:
			if is_broken:
				# 碎裂瞬间先播 4 帧 stage_crystal_erupt.png 炸裂动画，再落定为残晶底座。
				return "erupt" if _shatter_anim_timer > 0.0 else "broken"
			return "warn" if hp < max_hp else "idle"
		KIND_STEAM_GRATE:
			return steam_state
		KIND_SAND_VORTEX:
			return "erupt" if vortex_active else "idle"
		KIND_SPORE_PAD, KIND_SPRING_PAD:
			if _bounce_squash > 0.05:
				return "erupt"
			return "warn" if bounce_cooldown > 0.0 else "idle"
		KIND_PUDDLE:
			return "erupt" if _ripple_timer > 0.0 else "idle"
	return "idle"


static func detect_strip_hframes(tex: Texture2D, state_name: String) -> int:
	if tex == null:
		return 1
	var tw: int = tex.get_width()
	var th: int = tex.get_height()
	if th <= 0 or tw < 4:
		return 1
	# M5 地形机关 erupt 条带为 4 帧横向拼接（如 512x56、384x96、448x112）；单帧宽比均 <= 2.3。
	if (state_name == "erupt" and tw >= th * 2 and tw % 4 == 0) or (tw >= th * 4 and tw % 4 == 0):
		return 4
	return 1


func _sync_prop_sprite() -> void:
	var state_name := _current_visual_state()
	var cache_key := "%s:%s" % [kind, state_name]
	if cache_key == _sprite_state_key:
		return
	_sprite_state_key = cache_key
	var candidates: Array[String] = [
		"%sstage_%s_%s.png" % [PROP_ART_DIR, kind, state_name],
		"%sstage_%s_idle.png" % [PROP_ART_DIR, kind],
		"%sprop_%s_%s.png" % [PROP_ART_DIR, kind, state_name],
		"%sprop_%s.png" % [PROP_ART_DIR, kind],
	]
	var tex: Texture2D = null
	for path in candidates:
		tex = load_prop_texture(path)
		if tex != null:
			break
	if tex == null:
		if _sprite != null:
			_sprite.visible = false
		return
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "PropSprite"
		_sprite.centered = true
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_sprite)
	_sprite.texture = tex
	var hframes_count: int = detect_strip_hframes(tex, state_name)
	_sprite.hframes = hframes_count
	_sprite.frame = 0
	_strip_frame_timer = 0.0
	_sprite.visible = true
	_sprite.position = Vector2(0.0, -24.0 if kind == KIND_CRYSTAL else -4.0)


func apply_perspective(scale_value: float) -> void:
	_persp_scale = scale_value
	scale = Vector2.ONE * scale_value


func tick_prop(step: float) -> void:
	_anim_clock += step
	hit_cooldown = maxf(0.0, hit_cooldown - step)
	bounce_cooldown = maxf(0.0, bounce_cooldown - step)
	if _ripple_timer > 0.0:
		_ripple_timer = maxf(0.0, _ripple_timer - step)
	if _bounce_squash > 0.0:
		_bounce_squash = maxf(0.0, _bounce_squash - step * 3.2)
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - step * 5.2)
	if _shatter_anim_timer > 0.0:
		_shatter_anim_timer = maxf(0.0, _shatter_anim_timer - step)
	var target_glow := 1.0 if _proximity_focus else 0.0
	_proximity_glow = move_toward(_proximity_glow, target_glow, step * 5.5)

	if kind == KIND_STEAM_GRATE:
		steam_timer -= step
		if steam_timer <= 0.0:
			match steam_state:
				STEAM_IDLE:
					steam_state = STEAM_WARN
					steam_timer = STEAM_WARN_DURATION
					steam_erupt_dispatched = false
				STEAM_WARN:
					steam_state = STEAM_ERUPT
					steam_timer = STEAM_ERUPT_DURATION
					steam_erupt_dispatched = false
				_:
					steam_state = STEAM_IDLE
					steam_timer = STEAM_IDLE_DURATION
					steam_erupt_dispatched = false
	elif kind == KIND_SAND_VORTEX:
		vortex_timer -= step
		if vortex_timer <= 0.0:
			vortex_active = not vortex_active
			vortex_timer = VORTEX_ACTIVE_DURATION if vortex_active else VORTEX_IDLE_DURATION
	_sync_prop_sprite()
	if _sprite != null and _sprite.visible and _sprite.hframes > 1:
		_strip_frame_timer += step
		_sprite.frame = int(floor(_strip_frame_timer * 10.0)) % _sprite.hframes
	_sync_sprite_fx()
	queue_redraw()


## 把受击闪白、震颤、弹性压扁与就绪高光直接驱动到像素精灵，避免有贴图后反馈被吞。
func _sync_sprite_fx() -> void:
	if _sprite == null or not _sprite.visible:
		return
	var base_y := -24.0 if kind == KIND_CRYSTAL else -4.0
	var offset_x := 0.0
	var offset_y := 0.0
	var sx := 1.0
	var sy := 1.0
	var mod := Color.WHITE

	if _hit_flash > 0.0:
		var lift := _hit_flash * 0.85
		mod = Color(1.0 + lift, 1.0 + lift, 1.0 + lift, 1.0)
		offset_x += sin(_hit_flash * 42.0) * 5.5 * _hit_flash
	elif kind == KIND_CRYSTAL and not is_broken:
		var pulse := 0.5 + 0.5 * sin(_anim_clock * (7.0 if hp < max_hp else 3.2))
		var boost := (0.16 if hp < max_hp else 0.06) * pulse + _proximity_glow * 0.14
		mod = Color(1.0 + boost, 1.0 + boost, 1.0 + boost, 1.0)
	elif kind == KIND_STEAM_GRATE and steam_state == STEAM_WARN:
		offset_x += sin(_anim_clock * 46.0) * 2.4
		var warn_pulse := 0.5 + 0.5 * sin(_anim_clock * 16.0)
		mod = Color(1.0 + warn_pulse * 0.22, 1.0 - warn_pulse * 0.08, 1.0 - warn_pulse * 0.08, 1.0)
	elif _proximity_glow > 0.01:
		var g := _proximity_glow * 0.14
		mod = Color(1.0 + g, 1.0 + g, 1.0 + g, 1.0)

	if _bounce_squash > 0.0:
		var sq := sin(_bounce_squash * PI)
		sx = 1.0 + sq * 0.28
		sy = 1.0 - sq * 0.24
		offset_y += sq * 4.5

	_sprite.position = Vector2(offset_x, base_y + offset_y)
	_sprite.scale = Vector2(sx, sy)
	_sprite.self_modulate = mod


func trigger_ripple() -> void:
	_ripple_timer = 0.50
	_sync_prop_sprite()
	_sync_sprite_fx()
	queue_redraw()


func trigger_bounce() -> void:
	bounce_cooldown = BOUNCE_COOLDOWN_DURATION
	_bounce_squash = 1.0
	_ripple_timer = 0.48
	_sync_prop_sprite()
	_sync_sprite_fx()
	queue_redraw()


func register_crystal_hit(dmg_hits: int = 1) -> bool:
	if kind != KIND_CRYSTAL or is_broken or hit_cooldown > 0.0:
		return false
	hp = maxi(0, hp - maxi(1, dmg_hits))
	hit_cooldown = 0.16
	_hit_flash = 1.0
	if hp <= 0:
		is_broken = true
		_shatter_anim_timer = CRYSTAL_SHATTER_ANIM_DURATION
		_ripple_timer = 0.45
	_sync_prop_sprite()
	_sync_sprite_fx()
	queue_redraw()
	return is_broken


## 地面脚印判定框（用于踩踏、翻滚滑过、击退滑入与蒸汽格栅覆盖）。
func footprint_rect() -> Rect2:
	match kind:
		KIND_PUDDLE:
			return Rect2(position.x - 68.0, position.y - 22.0, 136.0, 44.0)
		KIND_SPORE_PAD:
			return Rect2(position.x - 46.0, position.y - 20.0, 92.0, 40.0)
		KIND_STEAM_GRATE:
			return Rect2(position.x - 50.0, position.y - 22.0, 100.0, 44.0)
		KIND_SPRING_PAD:
			return Rect2(position.x - 46.0, position.y - 20.0, 92.0, 40.0)
		KIND_SAND_VORTEX:
			return Rect2(position.x - 62.0, position.y - 24.0, 124.0, 48.0)
		KIND_CRYSTAL:
			return Rect2(position.x - 36.0, position.y - 18.0, 72.0, 36.0)
	return Rect2(position.x - 40.0, position.y - 18.0, 80.0, 36.0)


## 立体受击判定框（供米卡近战拳脚与火球打碎水晶簇）。
func body_rect() -> Rect2:
	if kind == KIND_CRYSTAL:
		return Rect2(position.x - 34.0, position.y - 54.0, 68.0, 60.0)
	return footprint_rect()


func _draw() -> void:
	if _sprite != null and _sprite.visible and _sprite.texture != null:
		# 有像素贴图时跳过几何回退图形，但保留贴地互动提示环、预警环与扩散波纹，确保机制一眼可读。
		_draw_sprite_ground_fx()
		return
	match kind:
		KIND_PUDDLE:
			_draw_puddle()
		KIND_CRYSTAL:
			_draw_crystal()
		KIND_SPORE_PAD:
			_draw_spore_pad()
		KIND_STEAM_GRATE:
			_draw_steam_grate()
		KIND_SPRING_PAD:
			_draw_spring_pad()
		KIND_SAND_VORTEX:
			_draw_sand_vortex()


## 贴地像素互动光环（画在 PropSprite 之下，不遮挡机关本体像素画）。
func _draw_sprite_ground_fx() -> void:
	var pulse := 0.5 + 0.5 * sin(_anim_clock * 4.8)
	match kind:
		KIND_CRYSTAL:
			if not is_broken:
				var ring_col := C_PINK_HOT if hp < max_hp else C_TEAL_LT
				var base_a := (0.48 + 0.28 * pulse) if hp < max_hp else (0.18 + 0.16 * pulse + _proximity_glow * 0.34)
				_px_ellipse_ring(Vector2(0.0, 2.0), 42.0 + pulse * 4.0, 14.0 + pulse * 1.5,
					Color(ring_col.r, ring_col.g, ring_col.b, base_a), PX_GRID)
			if _ripple_timer > 0.0:
				var p := 1.0 - (_ripple_timer / 0.45)
				_px_ellipse_ring(Vector2.ZERO, lerpf(26.0, 142.0, p), lerpf(10.0, 56.0, p),
					Color(C_TEAL_LT.r, C_TEAL_LT.g, C_TEAL_LT.b, (1.0 - p) * 0.92), PX_GRID)
		KIND_PUDDLE:
			if _proximity_glow > 0.05:
				_px_ellipse_ring(Vector2(0.0, 1.0), 66.0 + pulse * 3.0, 20.0 + pulse * 1.0,
					Color(C_TEAL_LT.r, C_TEAL_LT.g, C_TEAL_LT.b, _proximity_glow * (0.36 + 0.22 * pulse)), PX_GRID)
			if _ripple_timer > 0.0:
				var p := 1.0 - (_ripple_timer / 0.50)
				_px_ellipse_ring(Vector2.ZERO, lerpf(28.0, 86.0, p), lerpf(10.0, 28.0, p),
					Color(C_TEAL_LT.r, C_TEAL_LT.g, C_TEAL_LT.b, (1.0 - p) * 0.88), PX_GRID)
		KIND_SPORE_PAD:
			if bounce_cooldown <= 0.0:
				var a := 0.22 + 0.14 * pulse + _proximity_glow * 0.40
				_px_ellipse_ring(Vector2(0.0, 2.0), 48.0 + pulse * 3.5, 16.0 + pulse * 1.2,
					Color(C_PINK_HOT.r, C_PINK_HOT.g, C_PINK_HOT.b, a), PX_GRID)
			if _ripple_timer > 0.0:
				var p := 1.0 - (_ripple_timer / 0.48)
				_px_ellipse_ring(Vector2(0.0, -2.0), lerpf(30.0, 118.0, p), lerpf(10.0, 42.0, p),
					Color(C_PINK.r, C_PINK.g, C_PINK.b, (1.0 - p) * 0.90), PX_GRID)
		KIND_SPRING_PAD:
			if bounce_cooldown <= 0.0:
				var a := 0.22 + 0.14 * pulse + _proximity_glow * 0.40
				_px_ellipse_ring(Vector2(0.0, 2.0), 48.0 + pulse * 3.5, 16.0 + pulse * 1.2,
					Color(C_TEAL_LT.r, C_TEAL_LT.g, C_TEAL_LT.b, a), PX_GRID)
			if _ripple_timer > 0.0:
				var p := 1.0 - (_ripple_timer / 0.48)
				_px_ellipse_ring(Vector2.ZERO, lerpf(30.0, 124.0, p), lerpf(10.0, 42.0, p),
					Color(C_WARM.r, C_WARM.g, C_WARM.b, (1.0 - p) * 0.90), PX_GRID)
		KIND_STEAM_GRATE:
			if steam_state == STEAM_WARN:
				var fast := 0.5 + 0.5 * sin(_anim_clock * 18.0)
				_px_ellipse_ring(Vector2.ZERO, 56.0 + fast * 10.0, 20.0 + fast * 3.5,
					Color(C_RED.r, C_RED.g, C_RED.b, 0.72 + 0.24 * fast), PX_GRID)
			elif steam_state == STEAM_ERUPT:
				var p := clampf(1.0 - (steam_timer / STEAM_ERUPT_DURATION), 0.0, 1.0)
				_px_ellipse_ring(Vector2.ZERO, lerpf(40.0, 112.0, p), lerpf(14.0, 40.0, p),
					Color(C_WHITE.r, C_WHITE.g, C_WHITE.b, (1.0 - p) * 0.92), PX_GRID)
		KIND_SAND_VORTEX:
			if vortex_active:
				var spin := _anim_clock * 6.5
				_px_ellipse_ring(Vector2.ZERO, 76.0 + pulse * 10.0, 26.0 + pulse * 3.0,
					Color(C_WARM.r, C_WARM.g, C_WARM.b, 0.72), PX_GRID)
				for i in range(6):
					var a := spin + TAU * float(i) / 6.0
					var pt := Vector2(cos(a) * 66.0, sin(a) * 22.0 - 6.0)
					_px_rect(pt.x - 3.0, pt.y - 3.0, 6.0, 6.0, C_WHITE if i % 2 == 0 else C_WARM)


func _snap(v: float, grid: float = PX_GRID) -> float:
	return roundf(v / grid) * grid


func _px_rect(x: float, y: float, w: float, h: float, col: Color, grid: float = PX_GRID) -> void:
	var sx := _snap(x, grid)
	var sy := _snap(y, grid)
	var sw := maxf(grid, _snap(w, grid))
	var sh := maxf(grid, _snap(h, grid))
	draw_rect(Rect2(sx, sy, sw, sh), col, true)


func _px_ellipse(center: Vector2, rx: float, ry: float, col: Color, grid: float = PX_GRID) -> void:
	if rx <= 0.0 or ry <= 0.0:
		return
	var cy := _snap(center.y, grid)
	var cx := _snap(center.x, grid)
	var steps := maxi(1, int(ceil(ry / grid)))
	for row in range(-steps, steps + 1):
		var dy := float(row) * grid
		var ny := dy / ry
		if absf(ny) >= 1.0:
			continue
		var half_w := _snap(rx * sqrt(maxf(0.0, 1.0 - ny * ny)), grid)
		if half_w >= grid * 0.5:
			draw_rect(Rect2(cx - half_w, cy + dy - grid * 0.5, half_w * 2.0, grid), col, true)


func _px_ellipse_ring(center: Vector2, rx: float, ry: float, col: Color, thickness: float = 3.0, grid: float = PX_GRID) -> void:
	if rx <= 0.0 or ry <= 0.0:
		return
	var cx := _snap(center.x, grid)
	var cy := _snap(center.y, grid)
	var segs := maxi(20, int(roundf((rx + ry) * 0.55)))
	var t := maxf(grid, _snap(thickness, grid))
	var prev_key := ""
	for i in range(segs):
		var ang := TAU * float(i) / float(segs)
		var px := _snap(cx + cos(ang) * rx, grid)
		var py := _snap(cy + sin(ang) * ry, grid)
		var key := "%d,%d" % [int(px), int(py)]
		if key == prev_key:
			continue
		prev_key = key
		draw_rect(Rect2(px - t * 0.5, py - t * 0.5, t, t), col, true)


func _draw_puddle() -> void:
	var shimmer := 0.5 + 0.5 * sin(_anim_clock * 2.6)
	_px_ellipse(Vector2(0.0, 2.0), 63.0, 18.0, Color(C_TEAL_DK.r, C_TEAL_DK.g, C_TEAL_DK.b, 0.48))
	_px_ellipse(Vector2(-3.0, 0.0), 54.0, 15.0, Color(C_TEAL.r, C_TEAL.g, C_TEAL.b, 0.38))
	_px_ellipse_ring(Vector2(0.0, 0.0), 57.0, 16.0, Color(C_MINT_PALE.r, C_MINT_PALE.g, C_MINT_PALE.b, 0.35), PX_GRID)
	_px_ellipse(Vector2(-15.0, -3.0), 24.0 + _snap(shimmer * 3.0), 5.0, Color(C_MINT_PALE.r, C_MINT_PALE.g, C_MINT_PALE.b, 0.46))
	_px_rect(12.0, 2.0, 15.0, 3.0, Color(C_WHITE.r, C_WHITE.g, C_WHITE.b, 0.42))
	_px_rect(-27.0, -6.0, 12.0, 3.0, Color(C_WHITE.r, C_WHITE.g, C_WHITE.b, 0.36))
	if _ripple_timer > 0.0:
		var p := 1.0 - (_ripple_timer / 0.48)
		_px_ellipse_ring(Vector2.ZERO, lerpf(24.0, 72.0, p), lerpf(8.0, 24.0, p),
			Color(C_TEAL_LT.r, C_TEAL_LT.g, C_TEAL_LT.b, (1.0 - p) * 0.88), PX_GRID)


func _draw_crystal() -> void:
	if is_broken:
		# 碎裂后只留几粒阶梯像素残晶底座，不挡视线
		_px_ellipse(Vector2(0.0, 3.0), 24.0, 9.0, Color(C_TEAL_DK.r, C_TEAL_DK.g, C_TEAL_DK.b, 0.34))
		_px_rect(-15.0, -6.0, 6.0, 9.0, C_TEAL_D)
		_px_rect(-12.0, -9.0, 3.0, 3.0, C_MINT_PALE)
		_px_rect(6.0, -3.0, 9.0, 6.0, C_MINT_PALE)
		_px_rect(9.0, -6.0, 3.0, 3.0, C_WHITE)
		if _ripple_timer > 0.0:
			var p := 1.0 - (_ripple_timer / 0.35)
			_px_ellipse_ring(Vector2.ZERO, lerpf(22.0, 126.0, p), lerpf(10.0, 54.0, p),
				Color(C_TEAL_LT.r, C_TEAL_LT.g, C_TEAL_LT.b, (1.0 - p) * 0.9), PX_GRID)
		return

	_px_ellipse(Vector2(0.0, 4.0), 30.0, 9.0, Color(C_INK.r, C_INK.g, C_INK.b, 0.30))
	var pulse := 0.5 + 0.5 * sin(_anim_clock * 3.4)
	var main_col := C_WHITE if _hit_flash > 0.25 else (C_TEAL_LT if hp >= 2 else C_PINK)
	var side_col := C_WHITE if _hit_flash > 0.25 else (C_TEAL_D if hp >= 2 else C_PINK_DK)
	var hi_col := C_WHITE

	# 左侧阶梯像素晶柱（#0D0C0E 软描边）
	_px_rect(-27.0, -24.0, 15.0, 27.0, C_INK)
	_px_rect(-24.0, -33.0, 9.0, 9.0, C_INK)
	_px_rect(-24.0, -21.0, 12.0, 21.0, side_col)
	_px_rect(-21.0, -30.0, 6.0, 9.0, main_col)

	# 右侧阶梯像素小晶柱
	_px_rect(9.0, -21.0, 18.0, 24.0, C_INK)
	_px_rect(15.0, -30.0, 9.0, 9.0, C_INK)
	_px_rect(12.0, -18.0, 12.0, 18.0, side_col)
	_px_rect(18.0, -27.0, 6.0, 9.0, main_col)

	# 中央主晶柱（3 档像素平涂切面）
	_px_rect(-12.0, -30.0, 24.0, 33.0, C_INK)
	_px_rect(-9.0, -42.0, 18.0, 12.0, C_INK)
	_px_rect(-3.0, -48.0, 6.0, 6.0, C_INK)
	_px_rect(-9.0, -27.0, 18.0, 27.0, side_col)
	_px_rect(-9.0, -27.0, 9.0, 27.0, main_col)
	_px_rect(-6.0, -39.0, 12.0, 12.0, main_col)
	_px_rect(-3.0, -45.0, 3.0, 9.0, Color(hi_col.r, hi_col.g, hi_col.b, 0.72 + 0.25 * pulse))
	_px_rect(-6.0, -33.0, 3.0, 18.0, Color(hi_col.r, hi_col.g, hi_col.b, 0.55 + 0.20 * pulse))


func _draw_spore_pad() -> void:
	var sq := sin(_bounce_squash * PI) * 0.26
	var rx := _snap(39.0 * (1.0 + sq))
	var ry := _snap(15.0 * (1.0 - sq * 0.55))
	var cap_y := _snap(-6.0 + sq * 5.0)
	var ready := bounce_cooldown <= 0.0

	_px_ellipse(Vector2(0.0, 4.0), 36.0, 12.0, Color(C_INK.r, C_INK.g, C_INK.b, 0.26))
	# 短菌柄（像素块）
	_px_rect(-15.0, -3.0, 30.0, 9.0, C_INK)
	_px_rect(-12.0, -3.0, 24.0, 6.0, C_CREAM)
	# 粉彩蘑菇伞盖（像素阶梯椭圆 + 描边）
	var cap_col := C_PINK_HOT if ready else C_PINK_DK
	_px_ellipse(Vector2(0.0, cap_y), rx + PX_GRID, ry + PX_GRID, C_INK)
	_px_ellipse(Vector2(0.0, cap_y), rx, ry, cap_col)
	_px_ellipse(Vector2(0.0, cap_y - PX_GRID), rx - 6.0, maxf(3.0, ry - 6.0), C_PINK if ready else C_PINK_DK)
	# 像素斑点
	_px_rect(-21.0, cap_y - 6.0, 9.0, 6.0, C_WHITE)
	_px_rect(9.0, cap_y - 6.0, 9.0, 6.0, C_WHITE)
	_px_rect(-3.0, cap_y + 3.0, 6.0, 3.0, C_CREAM)
	if _ripple_timer > 0.0:
		var p := 1.0 - (_ripple_timer / 0.42)
		_px_ellipse_ring(Vector2(0.0, -4.0), lerpf(26.0, 96.0, p), lerpf(10.0, 36.0, p),
			Color(C_WHITE.r, C_WHITE.g, C_WHITE.b, (1.0 - p) * 0.85), PX_GRID)


func _draw_steam_grate() -> void:
	# 贴地工业黄铜/深铁像素圆角格栅
	_px_ellipse(Vector2(0.0, 2.0), 45.0, 15.0, C_INK)
	_px_ellipse(Vector2(0.0, 0.0), 42.0, 14.0, C_TAN if steam_state == STEAM_IDLE else C_WARM)
	_px_ellipse(Vector2(0.0, 0.0), 33.0, 10.0, C_DARK2)
	for slot_x in [-18.0, -6.0, 6.0, 18.0]:
		_px_rect(slot_x - 1.5, -6.0, 3.0, 12.0, C_INK)

	if steam_state == STEAM_WARN:
		var pulse := 0.5 + 0.5 * sin(_anim_clock * 18.0)
		_px_ellipse_ring(Vector2.ZERO, 48.0 + pulse * 6.0, 17.0 + pulse * 2.5,
			Color(C_RED.r, C_RED.g, C_RED.b, 0.78), PX_GRID)
		var puff_y := _snap(-12.0 - pulse * 6.0)
		_px_rect(-12.0, puff_y, 9.0, 6.0, Color(C_WHITE.r, C_WHITE.g, C_WHITE.b, 0.65))
		_px_rect(9.0, puff_y - 3.0, 9.0, 6.0, Color(C_MINT_PALE.r, C_MINT_PALE.g, C_MINT_PALE.b, 0.58))
	elif steam_state == STEAM_ERUPT:
		var p := clampf(1.0 - (steam_timer / 0.35), 0.0, 1.0)
		var alpha := clampf(1.15 - p * 0.85, 0.2, 0.92)
		_px_ellipse_ring(Vector2.ZERO, lerpf(36.0, 84.0, p), lerpf(13.0, 30.0, p),
			Color(C_MINT_PALE.r, C_MINT_PALE.g, C_MINT_PALE.b, alpha), PX_GRID)
		_px_ellipse(Vector2(0.0, _snap(-21.0 - p * 36.0)), 21.0 + p * 6.0, 12.0 + p * 3.0,
			Color(C_WHITE.r, C_WHITE.g, C_WHITE.b, alpha))
		_px_ellipse(Vector2(-15.0, _snap(-33.0 - p * 42.0)), 15.0 + p * 6.0, 9.0,
			Color(C_MINT_PALE.r, C_MINT_PALE.g, C_MINT_PALE.b, alpha * 0.88))
		_px_ellipse(Vector2(15.0, _snap(-30.0 - p * 38.0)), 15.0 + p * 6.0, 9.0,
			Color(C_CREAM.r, C_CREAM.g, C_CREAM.b, alpha * 0.88))


func _draw_spring_pad() -> void:
	# 第 4 关小人国玩具发条弹簧板（像素阶梯底座 + 薄荷推进箭头）
	var sq := sin(_bounce_squash * PI) * 0.30
	var ready := bounce_cooldown <= 0.0
	_px_ellipse(Vector2(0.0, 4.0), 42.0, 14.0, Color(C_INK.r, C_INK.g, C_INK.b, 0.28))
	_px_ellipse(Vector2(0.0, 1.0), 39.0, 12.0, C_DARK2)
	var plate_y := _snap(-6.0 + sq * 6.0)
	var rx := _snap(36.0 * (1.0 + sq * 0.4))
	var ry := _snap(12.0 * (1.0 - sq * 0.3))
	_px_ellipse(Vector2(0.0, plate_y), rx + PX_GRID, ry + PX_GRID, C_INK)
	_px_ellipse(Vector2(0.0, plate_y), rx, ry, C_WARM if ready else C_TAN)
	var chevron_col := C_TEAL_LT if ready else C_GREY
	for cx in [-15.0, 3.0]:
		_px_rect(cx - 3.0, plate_y - 6.0, 6.0, 3.0, chevron_col)
		_px_rect(cx + 3.0, plate_y - 3.0, 6.0, 3.0, chevron_col)
		_px_rect(cx - 3.0, plate_y, 6.0, 3.0, chevron_col)
	if _ripple_timer > 0.0:
		var p := 1.0 - (_ripple_timer / 0.42)
		_px_ellipse_ring(Vector2.ZERO, lerpf(28.0, 108.0, p), lerpf(10.0, 36.0, p),
			Color(C_TEAL_LT.r, C_TEAL_LT.g, C_TEAL_LT.b, (1.0 - p) * 0.85), PX_GRID)


func _draw_sand_vortex() -> void:
	# 第 8 关胡杨林金色风沙回旋阵（像素同心椭圆环 + 旋转沙粒块）
	var spin := _anim_clock * (6.2 if vortex_active else 1.8)
	var base_a := 0.56 if vortex_active else 0.30
	_px_ellipse(Vector2(0.0, 2.0), 57.0, 18.0, Color(C_TAN.r, C_TAN.g, C_TAN.b, base_a * 0.55))
	_px_ellipse_ring(Vector2.ZERO, 51.0, 17.0, Color(C_WARM.r, C_WARM.g, C_WARM.b, base_a + 0.18), PX_GRID)
	_px_ellipse_ring(Vector2.ZERO, 30.0, 10.0, Color(C_WHITE.r, C_WHITE.g, C_WHITE.b, base_a + 0.24), PX_GRID)
	var leaf_count := 6 if vortex_active else 3
	for i in range(leaf_count):
		var a := spin + TAU * float(i) / float(leaf_count)
		var r := 42.0 if i % 2 == 0 else 24.0
		var pos := Vector2(cos(a) * r, sin(a) * r * 0.34 - (8.0 if vortex_active else 2.0))
		var sz := 6.0 if vortex_active else 3.0
		_px_rect(pos.x - sz * 0.5, pos.y - sz * 0.5, sz, sz, C_WHITE if i % 2 == 0 else C_WARM)
