class_name BattleFeedback
extends RefCounted
## 战斗反馈层：命中停顿、震屏 trauma、伤害数字与受击表现。
#
# 不持有节点：field / hud / vfx 都属于战斗控制器 host，本类只在事件发生时取用。
# 全部计时用真实 delta：hit-stop 把逻辑时间压到 0.1 倍时，反馈计时不会被一起冻结。
# host 不做强类型，避免与 LuckyRealtimeBattle 形成类引用环。

const DamageNumberType = preload("res://scripts/ui/damage_number.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

## H1：重击 / 暴击全屏短白闪参数（WCAG 2.3.1：每秒最多 3 次，冷却 >= 0.34s，alpha <= 0.22）。
const HIT_FLASH_COOLDOWN := 0.34
const HIT_FLASH_DURATION_HEAVY := 0.025
const HIT_FLASH_DURATION_CRIT := 0.032
const HIT_FLASH_ALPHA_HEAVY := 0.16
const HIT_FLASH_ALPHA_CRIT := 0.20

var _host = null
## 命中停顿剩余时间（秒）。全局时间短暂降到 0.1 倍，打击感的关键（docs/025 §3.4）。
var hit_stop_left := 0.0
## 当前生效那次停顿的 id（T2）：只有 id 对得上的那次能把它清零。
## 旧实现没有 id，两次命中挨太近时前一次的计时会把后一次提前掐断。
var hit_stop_id := 0
## 停顿请求的自增序号。
var _hit_stop_seq := 0
## H1：全屏白闪遮罩与节流计数（位于战场之上、HUD 之下）。
var flash_count := 0
var _hit_flash_overlay: ColorRect = null
var _hit_flash_left := 0.0
var _hit_flash_duration := 0.0
var _hit_flash_peak_alpha := 0.0
var _hit_flash_clock := 0.0
var _last_hit_flash_time := -10.0
var _hit_flash_hitstop_id := -1
## 短促慢镜（如完美闪避子弹时间）：真实 delta 计时，与 hit-stop 取较小时间缩放。
var slow_motion_left := 0.0
var slow_motion_scale := 1.0
## 震屏的 trauma（0~1）：事件往上加，每帧线性衰减，实际抖动量是它的平方。
var trauma := 0.0
## 震动的时间累加器（真实秒），驱动两个正弦 —— 不用每帧 randf（那是静电噪点）。
var _shake_t := 0.0
## 顺着出拳/重击方向的瞬态推镜位移（屏幕像素）：命中瞬间推一把并快速回弹，比纯随机乱晃更有拳劲。
var _kick_offset := Vector2.ZERO
## 每个单位上一次的血量，用来算这一帧掉了多少血 → 伤害数字。
var _last_hp: Dictionary = {}
## 这一帧被暴击命中的目标（instance id → true）。
var crit_hits: Dictionary = {}
## 这一帧被近战招式命中的目标（instance id → true）：分级停顿已经排好，
## on_enemy_hurt 不要再用通用值把它盖掉。
var melee_hits: Dictionary = {}


func initialize(host) -> void:
	_host = host


## 重开一场：全部反馈状态归零。
func reset_run() -> void:
	hit_stop_left = 0.0
	hit_stop_id = 0
	slow_motion_left = 0.0
	slow_motion_scale = 1.0
	trauma = 0.0
	_shake_t = 0.0
	_kick_offset = Vector2.ZERO
	_last_hp.clear()
	crit_hits.clear()
	melee_hits.clear()
	reset_hit_flash_state()


## H1：确保全屏白闪遮罩已挂在战场（field）之上、HUD 之下。
func ensure_hit_flash_overlay() -> ColorRect:
	if _hit_flash_overlay != null and is_instance_valid(_hit_flash_overlay):
		return _hit_flash_overlay
	if _host == null or not is_instance_valid(_host):
		return null
	var overlay := ColorRect.new()
	overlay.name = "HitFlashOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.color = Color(1.0, 1.0, 1.0, 0.0)
	overlay.visible = false
	_host.add_child(overlay)
	# 精确夹在 field 之上、_hud 之下。
	if _host.get("_hud") != null and is_instance_valid(_host._hud):
		_host.move_child(overlay, _host._hud.get_index())
	elif _host.get("field") != null and is_instance_valid(_host.field):
		_host.move_child(overlay, _host.field.get_index() + 1)
	_hit_flash_overlay = overlay
	return _hit_flash_overlay


func hit_flash_overlay() -> ColorRect:
	return ensure_hit_flash_overlay()


func reset_hit_flash_state() -> void:
	flash_count = 0
	_hit_flash_left = 0.0
	_hit_flash_duration = 0.0
	_hit_flash_peak_alpha = 0.0
	_hit_flash_clock = 0.0
	_last_hit_flash_time = -10.0
	_hit_flash_hitstop_id = -1
	if _hit_flash_overlay != null and is_instance_valid(_hit_flash_overlay):
		_hit_flash_overlay.color = Color(1.0, 1.0, 1.0, 0.0)
		_hit_flash_overlay.visible = false


## H1：场景退出时清理白闪遮罩，确保不会残留。
func cleanup_hit_flash() -> void:
	_hit_flash_left = 0.0
	_hit_flash_duration = 0.0
	_hit_flash_peak_alpha = 0.0
	if _hit_flash_overlay != null and is_instance_valid(_hit_flash_overlay):
		_hit_flash_overlay.color = Color(1.0, 1.0, 1.0, 0.0)
		_hit_flash_overlay.visible = false
	_hit_flash_overlay = null


## H1：重击 / 暴击触发 1~2 帧全屏短白闪（遵守 reduce_flash、WCAG 2.3.1 >= 0.34s 节流与 hitstop 防重复）。
func trigger_hit_flash(is_crit: bool = false) -> bool:
	if SettingsType.reduce_flash():
		return false
	if _hit_flash_clock - _last_hit_flash_time < HIT_FLASH_COOLDOWN:
		return false
	if hit_stop_left > 0.0 and ((hit_stop_id != 0 and _hit_flash_hitstop_id == hit_stop_id) or _hit_flash_left > 0.0):
		return false
	var overlay := ensure_hit_flash_overlay()
	if overlay == null:
		return false
	_last_hit_flash_time = _hit_flash_clock
	_hit_flash_hitstop_id = hit_stop_id if hit_stop_left > 0.0 else -1
	_hit_flash_peak_alpha = minf(0.22, HIT_FLASH_ALPHA_CRIT if is_crit else HIT_FLASH_ALPHA_HEAVY)
	_hit_flash_duration = HIT_FLASH_DURATION_CRIT if is_crit else HIT_FLASH_DURATION_HEAVY
	_hit_flash_left = _hit_flash_duration
	flash_count += 1
	overlay.color = Color(1.0, 1.0, 1.0, _hit_flash_peak_alpha)
	overlay.visible = true
	return true


## H1：推进白闪时钟与衰减（用真实 delta，确保 1~2 帧很快消散，不会在 hitstop 下停滞）。
func tick_hit_flash(delta: float) -> void:
	if delta > 0.0:
		_hit_flash_clock += delta
	if _hit_flash_left <= 0.0:
		return
	_hit_flash_left = maxf(0.0, _hit_flash_left - maxf(0.0, delta))
	if _hit_flash_overlay == null or not is_instance_valid(_hit_flash_overlay):
		return
	if _hit_flash_left <= 0.0 or _hit_flash_duration <= 0.0:
		_hit_flash_overlay.color = Color(1.0, 1.0, 1.0, 0.0)
		_hit_flash_overlay.visible = false
	else:
		var ratio := clampf(_hit_flash_left / _hit_flash_duration, 0.0, 1.0)
		_hit_flash_overlay.color = Color(1.0, 1.0, 1.0, _hit_flash_peak_alpha * ratio)
		_hit_flash_overlay.visible = true


## 新一波单位全是新实例，旧血量快照留着只会让字典跨波增长。
func clear_hp_snapshot() -> void:
	_last_hp.clear()


## 帧末清掉本帧命中标记（伤害扫描已经消费过）。
func clear_frame_marks() -> void:
	crit_hits.clear()
	melee_hits.clear()


## 排一次命中停顿（T2）。带自增 id（或显式传入的事件专属 id）：
## 更长的停顿接管并重新计时，更短的直接忽略 —— 谁也不能把别人提前掐断。
func request_hit_stop(duration: float, custom_id: int = 0) -> void:
	if duration <= 0.0:
		return
	_hit_stop_seq += 1
	if duration > hit_stop_left:
		hit_stop_left = duration
		hit_stop_id = custom_id if custom_id != 0 else _hit_stop_seq


## 申请短促子弹时间（如完美闪避 0.18s @ 0.25x），不覆盖更强烈的 hit-stop。
func request_slow_motion(duration: float, scale: float = 0.25) -> void:
	if duration <= 0.0:
		return
	var clamped_scale: float = clampf(scale, 0.05, 1.0)
	if slow_motion_left <= 0.0 or clamped_scale < slow_motion_scale:
		slow_motion_scale = clamped_scale
	slow_motion_left = maxf(slow_motion_left, duration)


## 每帧推进停顿与慢镜计时，返回这一帧的时间缩放（0.1 = 命中停顿，0.25 = 完美闪避慢镜）。
## 用真实 delta，不跟 time_scale 走，否则永远结束不了（代码地图 §六 6）。
func tick_hit_stop(delta: float) -> float:
	var scale := 1.0
	if hit_stop_left > 0.0:
		hit_stop_left -= delta
		if hit_stop_left <= 0.0:
			hit_stop_left = 0.0
			# 只有当前 id 的那次负责收尾。
			hit_stop_id = 0
		scale = minf(scale, 0.1)
	if slow_motion_left > 0.0:
		slow_motion_left -= delta
		if slow_motion_left <= 0.0:
			slow_motion_left = 0.0
			slow_motion_scale = 1.0
		else:
			scale = minf(scale, slow_motion_scale)
	return scale


func scan_damage() -> void:
	# queue_free() 到帧末才真正释放，但下一帧的类型化数组里仍可能留下失效引用。
	# 先清掉再传给强类型参数，避免 "previously freed" 把整段战斗扫描打断。
	prune_invalid_units()
	for hero in _host.heroes:
		_track_hp(hero)
	for enemy in _host.enemies:
		_track_hp(enemy)


func prune_invalid_units() -> void:
	for index in range(_host.heroes.size() - 1, -1, -1):
		if not is_instance_valid(_host.heroes[index]):
			_host.heroes.remove_at(index)
	for index in range(_host.enemies.size() - 1, -1, -1):
		if not is_instance_valid(_host.enemies[index]):
			_host.enemies.remove_at(index)


func _track_hp(unit: Node2D) -> void:
	if not is_instance_valid(unit):
		return
	var key := unit.get_instance_id()
	var current := int(unit.get("hp"))
	var previous := int(_last_hp.get(key, current))
	if current < previous:
		var amount := previous - current
		var crit := crit_hits.has(key)
		if unit is LuckyBattleEnemy:
			_show_damage(unit, amount, DamageNumberType.KIND_CRIT if crit else DamageNumberType.KIND_NORMAL)
			on_enemy_hurt(unit)
		else:
			_show_damage(unit, amount, DamageNumberType.KIND_PLAYER)
			on_hero_hurt(unit, amount)
	elif current > previous:
		_show_damage(unit, current - previous, DamageNumberType.KIND_HEAL)
	_last_hp[key] = current


## 伤害数字从命中点（含浮空高度）飘起来。
func _show_damage(unit: Node2D, amount: int, kind: String) -> void:
	if _host.field == null or amount <= 0:
		return
	var number := DamageNumberType.new()
	var air := float(unit.get("air_height")) if unit.get("air_height") != null else 0.0
	number.position = unit.position + Vector2(0.0, -95.0 - air)
	_host.field.add_child(number)
	number.setup(amount, kind, unit.get_instance_id())


## 玩家打中敌人：敌人白闪一帧 + 命中停顿 0.04s。
func on_enemy_hurt(unit: Node2D) -> void:
	flash_white(unit)
	if not melee_hits.has(unit.get_instance_id()):
		squash(unit)
	else:
		# 近战那一帧的停顿/挤压/震动/音效已经按招式档位在命中点同步发过了，这里不要重复发。
		return
	# 多发子弹同时命中时只吃一次停顿，不然画面会黏住。
	request_hit_stop(BattleConfig.HIT_STOP_DEFAULT)
	var hit_pos := LuckyBattleFx.contact_point(null, unit, -90.0)
	feedback(BattleConfig.FX_SMALL, hit_pos, Color("#6AE1CC"), "hit_light")
	if _host.vfx != null:
		_host.vfx.play_hit(unit, 1, hit_pos, {"variant": "player"})


## 米卡挨打：屏幕轻微震动 + 红边闪一下。
func on_hero_hurt(unit: Node2D, amount: int = 0) -> void:
	# 只算米卡本人挨的打：召唤物（鲨鲨/哈士奇）替玩家挡刀是好事，
	# 不该因此砍玩家的连击。
	if unit == _host.main_hero():
		# 记无伤分扣减，并把连击减半（不清零，决策 D6）。
		_host._luck.take_damage(amount)
	feedback(BattleConfig.FX_MEDIUM, unit.position + Vector2(0.0, -90.0), Color("#FB4F83"), "bad")
	if _host.vfx != null:
		var hit_tier := 2 if amount >= 18 else 1
		_host.vfx.play_hit(unit, hit_tier, unit.position + Vector2(0.0, -90.0), {"variant": "enemy"})
		if hit_tier >= 2 and _host.field != null:
			# 重击星爆素材不再内置地面椭圆；贴地粉色冲击环由代码在米卡脚底生成。
			LuckyBattleFx.shockwave(_host.field, unit.position + Vector2(0.0, -6.0),
				Color("#FB4F83"), 84.0, 5.0, 0.24, "enemy_heavy_hit_ring")
	# 红边是全屏大面积闪光，开了"减少闪光"就不闪（WCAG 2.3.1：大面积闪光每秒不超过 3 次）。
	if _host._hud != null and not SettingsType.reduce_flash():
		_host._hud.flash_hurt()


## 加 trauma（不是覆盖）：连打几下会叠上去，但平方曲线保证小命中几乎不动。
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


## 叠加一次顺出拳方向的短促镜头推击（Directional Camera Kick）。
func add_directional_kick(direction: Vector2, pixels: float) -> void:
	if direction == Vector2.ZERO or pixels <= 0.0:
		return
	_kick_offset = (_kick_offset + direction.normalized() * pixels).limit_length(18.0)


## 一维噪声采样：两个不相关频率的正弦叠加。
## 每帧换一个新的 randf 会"滋滋"响得像静电，不像震动（skill 的 gotcha）。
func shake_axis(seed_value: float, t: float) -> float:
	return 0.6 * sin(t * 11.0 + seed_value) + 0.4 * sin(t * 23.0 + seed_value * 2.0)


## 受击震动：抖的是 field（所有战斗单位的父节点），HUD 不抖。
## 判定用的是 field 内坐标，所以抖 field 不会让碰撞和瞄准错位。
## field_base 是控制器算出的镜头静止位，震动在它上面叠加偏移。
func apply_shake(delta: float, field_base: Vector2) -> void:
	if _kick_offset != Vector2.ZERO:
		_kick_offset *= exp(-26.0 * delta)
		if _kick_offset.length_squared() < 0.04:
			_kick_offset = Vector2.ZERO
	if trauma <= 0.0 and _kick_offset == Vector2.ZERO:
		rest_shake(field_base)
		return
	# 衰减用真实 delta：hit-stop 期间逻辑时间被压到 0.1 倍，
	# 如果跟着 step 走，画面定住了、镜头却停在偏的位置。
	if trauma > 0.0:
		trauma = maxf(0.0, trauma - BattleConfig.SHAKE_DECAY * delta)
		_shake_t += delta
	if trauma <= 0.0 and _kick_offset == Vector2.ZERO:
		_shake_t = 0.0
		rest_shake(field_base)
		return
	# 强度是玩家设置项（无障碍：晕镜头的人可以调到 0），只缩输出不改衰减。
	var strength := SettingsType.shake_strength()
	var shake := trauma * trauma * strength
	var screen_offset := Vector2(
		BattleConfig.SHAKE_MAX_OFFSET.x * shake * shake_axis(0.0, _shake_t),
		BattleConfig.SHAKE_MAX_OFFSET.y * shake * shake_axis(2.1, _shake_t)) + _kick_offset * strength
	if _host.field != null:
		# field 已被近景缩放，喂给它的位移要先除回去，屏幕震幅才不会被放大三倍。
		_host.field.position = field_base + screen_offset / _host._field_view.view_zoom
	_host._field_view.apply_shake_offset(screen_offset)


## 震动结束必须精确回到静止值：留一点残偏移的话，"反馈"就读成"画面歪了"。
func rest_shake(field_base: Vector2) -> void:
	_kick_offset = Vector2.ZERO
	if _host.field != null and _host.field.position != field_base:
		_host.field.position = field_base
	_host._field_view.rest_shake()


## 一次事件的全部反馈：从一个入口发一整包，别东拼西凑（skill workflow 第 2 步）。
func feedback(bundle: Dictionary, at: Vector2, color: Color, sfx_name: String = "", direction: Vector2 = Vector2.ZERO) -> void:
	add_trauma(float(bundle.get("trauma", 0.0)))
	var particles := int(bundle.get("particles", 0))
	if particles > 0:
		LuckyBattleFx.burst(_host.field, at, color, particles, direction)
	if sfx_name != "":
		sfx(sfx_name)


func sfx(sfx_name: String) -> void:
	if _host.sfx.is_valid():
		_host.sfx.call(sfx_name)


## 单位白闪一帧：把精灵调亮再淡回白色。
## 开了"减少闪光"就换成静态着色 + 更长的回落（光敏，WCAG 2.3.1）：不做亮度尖峰。
func flash_white(unit: Node2D, duration: float = 0.09) -> void:
	var actor = unit.get("actor")
	if actor == null or not is_instance_valid(actor):
		return
	var sprite = actor.get("sprite")
	if sprite == null or not is_instance_valid(sprite):
		return
	var reduce := SettingsType.reduce_flash()
	sprite.modulate = Color(1.45, 1.12, 1.16, 1.0) if reduce else Color(2.2, 2.2, 2.2, 1.0)
	var fade_time: float = maxf(0.22, duration) if reduce else maxf(0.02, duration)
	var tween := unit.create_tween()
	tween.tween_property(sprite, "modulate", Color.WHITE, fade_time)


## 受击挤压（skill §3 squash & stretch）：横向撑一下再弹回，TRANS_BACK 过冲收尾。
## 单位 Node2D 的原点就在脚底，所以直接缩放它 = 以脚为轴；
## 透视缩放写在 sprite 上，两者不冲突。
func squash(unit: Node2D, tier: int = 1) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	# 重复受击要先杀掉上一条 tween：两条抢同一个属性，节点最后会停在错误的缩放上。
	var previous: Tween = null
	if unit.has_meta("squash_tween"):
		previous = unit.get_meta("squash_tween") as Tween
	if previous != null and previous.is_valid():
		previous.kill()
	unit.scale = Vector2(1.25, 0.78) if tier >= 2 else Vector2(1.16, 0.86)
	var tween := unit.create_tween()
	tween.tween_property(unit, "scale", Vector2.ONE, 0.17 if tier >= 2 else 0.13) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# 重击受创追加瞬态后仰旋转，让"打痛了/被击飞了"更立体（只动 sprite 局部旋转，不碰碰撞盒与 unit.scale）。
	if tier >= 2 and unit is LuckyBattleEnemy:
		var actor = unit.get("actor")
		var sprite = actor.get("sprite") if actor != null and is_instance_valid(actor) else null
		if sprite != null and is_instance_valid(sprite):
			var hero = _host.main_hero() if _host != null else null
			var push_dir := 1.0
			if hero != null and is_instance_valid(hero) and hero.position.x > unit.position.x:
				push_dir = -1.0
			sprite.rotation = push_dir * (0.11 if tier >= 3 else 0.075)
			tween.parallel().tween_property(sprite, "rotation", 0.0, 0.15) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	elif tier >= 2 and unit is LuckyBattleAlly and (unit.is_knocked_down or not unit.is_alive):
		var raw_actor = unit.get("actor")
		var ally_actor: LuckyBattleActor = raw_actor as LuckyBattleActor if (raw_actor != null and is_instance_valid(raw_actor)) else null
		var ally_sprite: AnimatedSprite2D = ally_actor.sprite if ally_actor != null and is_instance_valid(ally_actor.sprite) else null
		if ally_sprite != null and is_instance_valid(ally_sprite):
			var recoil_dir: float = unit.last_hit_dir_x
			if absf(recoil_dir) < 0.01:
				recoil_dir = -1.0 if unit.facing_right() else 1.0
			ally_sprite.rotation = recoil_dir * (0.18 if tier >= 3 else 0.13)
			tween.parallel().tween_property(ally_sprite, "rotation", 0.0, 0.22) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	unit.set_meta("squash_tween", tween)
