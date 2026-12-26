class_name BattleStageAdvanceDirector
extends RefCounted
## 横版清版「前进 GO ▸」三区域推进导演（M3.1）：
##   - 把 4200px 关卡长街切成 3 段战斗区（Zone 0 / 1 / 2），每清空一波并关闭商店后解锁右边界；
##   - 屏幕右侧弹出手帐风格跳动「前进 GO ▸」路标，并在街角刷新一只可击碎补给箱（掉回血糖或幸运小骰）；
##   - 米卡一路跑进下一区触发线后自动锁区、刷新新区地面机关并开启下一波。
##
## 默认 enabled = false（保护 60+ 套离线白盒单测行为不变）；
## 正式第 1~9 关在 MainLevelDirector.start_level() 中开启，第 10 关与梦境连战保持单区决斗。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")

## 3 个战斗区：每区宽 1400px，中心分别在 900 / 1960 / 3020（紧贴 4200px 走廊）。
const ZONES := [
	{"min_x": 140.0, "max_x": 1540.0, "center_x": 900.0, "trigger_x": 0.0},
	{"min_x": 1260.0, "max_x": 2660.0, "center_x": 1960.0, "trigger_x": 1620.0},
	{"min_x": 2380.0, "max_x": 3860.0, "center_x": 3020.0, "trigger_x": 2700.0},
]

var _host = null
var enabled := false
var zone_index := 0
var advancing := false
var pending_wave_index := -1
var _pulse_time := 0.0
var _go_badge: Control = null


func initialize(host) -> void:
	_host = host


func set_enabled(flag: bool) -> void:
	enabled = flag
	if not enabled:
		reset_for_restart()


func reset_for_restart() -> void:
	zone_index = 0
	advancing = false
	pending_wave_index = -1
	_pulse_time = 0.0
	hide_go_badge()


## 当前激活区的偏移量（相对默认 Zone 0 中心 900.0），供地面机关随区落位。
func zone_offset_x() -> float:
	if not enabled:
		return 0.0
	var z: Dictionary = ZONES[clampi(zone_index, 0, ZONES.size() - 1)]
	return float(z["center_x"]) - float(ZONES[0]["center_x"])


## 米卡横向可移动区间；推进中放开右边界直到目标区右沿。
func hero_x_bounds() -> Vector2:
	if not enabled:
		return Vector2(40.0, BattleConfig.FIELD_WORLD_RIGHT - 40.0)
	var cur: Dictionary = ZONES[clampi(zone_index, 0, ZONES.size() - 1)]
	var min_x: float = float(cur["min_x"])
	var max_x: float = float(cur["max_x"])
	if advancing:
		var next_idx: int = clampi(zone_index + 1, 0, ZONES.size() - 1)
		max_x = float((ZONES[next_idx] as Dictionary)["max_x"])
	return Vector2(min_x, max_x)


## 敌人横向区间比米卡宽 260px，保证能从镜头外沿顺滑走进当前战斗区而不卡边。
func enemy_x_bounds() -> Vector2:
	if not enabled:
		return Vector2(40.0, BattleConfig.FIELD_WORLD_RIGHT - 40.0)
	var hb := hero_x_bounds()
	return Vector2(
		maxf(40.0, hb.x - 260.0),
		minf(BattleConfig.FIELD_WORLD_RIGHT - 40.0, hb.y + 260.0)
	)


## 单向门敌方横向区间：刚在屏幕外刷出的敌人可顺滑走入当前战区，
## 一旦跨入 hero_x_bounds 后便锁在可交战范围内，杜绝远程兵撤出空气墙外或被击退到近战盲区。
func enemy_x_bounds_for(current_x: float) -> Vector2:
	if not enabled:
		return Vector2(40.0, BattleConfig.FIELD_WORLD_RIGHT - 40.0)
	var hb := hero_x_bounds()
	var outer := enemy_x_bounds()
	var eff_min := clampf(minf(hb.x, current_x), outer.x, hb.x)
	var eff_max := clampf(maxf(hb.y, current_x), hb.y, outer.y)
	return Vector2(eff_min, eff_max)


## 商店关闭后尝试进入「前进 GO ▸」推进段。返回 true 表示交由本导演接管开波。
func begin_advance(next_wave: int) -> bool:
	if not enabled or _host == null:
		return false
	if next_wave <= 0 or next_wave >= ZONES.size():
		return false
	if int(_host.level) >= 10:
		return false
	advancing = true
	pending_wave_index = next_wave
	_pulse_time = 0.0
	_host.state = "running"
	_show_go_badge(next_wave)
	# 在两区交界的街角放一只可击碎补给箱：第 1→2 区掉回血糖，第 2→3 区掉幸运小骰。
	if _host._pickups != null:
		var target_zone: Dictionary = ZONES[clampi(next_wave, 0, ZONES.size() - 1)]
		var crate_x: float = float(target_zone["trigger_x"]) - 120.0
		var drop_kind: String = "candy" if next_wave == 1 else "lucky_die"
		_host._pickups.spawn_crate(Vector2(crate_x, float(_host.lane_y(1))), drop_kind)
	_host._sfx("combo")
	return true


func tick(step: float) -> void:
	if not enabled or not advancing or _host == null:
		return
	_pulse_time += step
	if _go_badge != null and is_instance_valid(_go_badge):
		var bob_x: float = sin(_pulse_time * 6.5) * 8.0
		_go_badge.offset_left = -296.0 + bob_x
		_go_badge.offset_right = -24.0 + bob_x
		_go_badge.modulate.a = 0.78 + 0.22 * sin(_pulse_time * 6.5)
	var hero = _host.main_hero()
	if hero == null or not is_instance_valid(hero) or not bool(hero.is_alive):
		return
	var next_idx: int = clampi(pending_wave_index, 0, ZONES.size() - 1)
	var trigger_x: float = float((ZONES[next_idx] as Dictionary)["trigger_x"])
	if float(hero.position.x) >= trigger_x:
		_complete_advance()


func _complete_advance() -> void:
	var wave_to_start: int = pending_wave_index
	zone_index = clampi(wave_to_start, 0, ZONES.size() - 1)
	advancing = false
	pending_wave_index = -1
	hide_go_badge()
	if _host._hud != null:
		_host._hud.show_banner("区域 %d · 敌军接近！" % (zone_index + 1), Color("#6ae1cc"))
	_host._sfx("dash")
	_host._start_wave(wave_to_start)


func _show_go_badge(next_wave: int) -> void:
	hide_go_badge()
	if _host == null or _host._hud == null:
		return
	var panel := PanelContainer.new()
	panel.name = "StageGoBadge"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.42
	panel.anchor_bottom = 0.42
	# 向左扩展，防止副标题撑宽面板时越过右屏边界。
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -296.0
	panel.offset_right = -24.0
	panel.offset_top = -42.0
	panel.offset_bottom = 42.0
	panel.add_theme_stylebox_override("panel", ThemeType.badge_style("mint", 12.0))
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 2)
	panel.add_child(vbox)
	var main_lbl := ThemeType.make_label("前进  GO ▸", ThemeType.FONT_VALUE + 2, ThemeType.COLOR_INK)
	main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(main_lbl)
	var sub_lbl := ThemeType.make_label("前往第 %d 战区 · 途中可打碎补给箱" % (next_wave + 1),
		ThemeType.FONT_TINY - 1, ThemeType.COLOR_MUTED)
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub_lbl)
	_host._hud.add_child(panel)
	_go_badge = panel


func hide_go_badge() -> void:
	if _go_badge != null and is_instance_valid(_go_badge):
		_go_badge.queue_free()
	_go_badge = null
