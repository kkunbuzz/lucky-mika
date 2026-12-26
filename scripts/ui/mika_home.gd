class_name LuckyMikaHome
extends Control
## 米卡的家 —— 2.5D 横版剖屋大厅。
##
## 空间、换带和三个互动站位已验收。正式美术按脚点替换占位形状；
## 成品图未落盘时继续使用 blockout，保证美术分批交付时始终可运行。

signal journal_pressed()
signal collection_pressed()
signal new_game_pressed()
signal settings_pressed()
signal achievements_pressed()
signal quit_pressed()
signal difficulty_changed(value: String)
signal replay_ending_pressed()
signal training_completed()
signal boss_rush_pressed()

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
## 家猫陪伴（条带加载/状态机/节拍），显式 preload 不依赖全局类名缓存。
const PetType = preload("res://scripts/ui/home_pet_companion.gd")
## 家具（成品图/blockout 切换与脚点排版），显式 preload 不依赖全局类名缓存。
const PropsType = preload("res://scripts/ui/home_props.gd")
## HUD（信息卡/顶部按钮/提示条/难度条/站位标签），显式 preload 不依赖全局类名缓存。
const HudType = preload("res://scripts/ui/home_hud.gd")
## 浮层与练习模式（窗景/纸箱/木桩练习），显式 preload 不依赖全局类名缓存。
const OverlaysType = preload("res://scripts/ui/home_overlays.gd")
## 走动/换带/书桌碰撞，显式 preload 不依赖全局类名缓存。
const MovementType = preload("res://scripts/ui/home_movement.gd")
## 房间壳/世界/浮尘/雨痕与 blockout 自绘，显式 preload 不依赖全局类名缓存。
const BackdropType = preload("res://scripts/ui/home_backdrop.gd")
## 展示米卡（锚点/影子/Actor/透视缩放），显式 preload 不依赖全局类名缓存。
const HeroViewType = preload("res://scripts/ui/home_hero_view.gd")

const LANE_COUNT := 3
## 和 realtime_battle.gd 的 BATTLE_LANE_Y 保持一致；家与战斗共用换带肌肉记忆。
const LANE_Y := [-37.0, 7.0, 51.0]
const HERO_START_LANE := 1
const MOVE_SPEED := 300.0
const LANE_SWITCH_SPEED := 460.0
const LANE_REPEAT_DELAY := 0.20
const LANE_REPEAT_INTERVAL := 0.14
const PAD_DEADZONE := 0.28
const HERO_MARGIN := 96.0
const STATION_RANGE := 150.0
const GROUND_RATIO := 0.79
const ACTOR_SIZE := Vector2(136.0, 208.0)
const FOOT_OFFSET := 196.0
## 家中是静态主界面，米卡需要比战斗场景更接近主视觉；只放大表现，不动脚点和判定。
const HERO_VISUAL_SCALE := 0.98
## 1280×720 时家具会被 _home_art_scale() 的 0.75 下限托住，米卡与家具的比例最好；
## 高分辨率按同一比例补回米卡，避免 1920 下她相对桌柜显得很小。
const HERO_REFERENCE_ART_SCALE := 0.75
const WINDOW_VIEW_BG := "res://assets/art/backgrounds/parallax_rain_street/background.png"
const HOME_ROOM_SHELL := "res://assets/art/home/home_room_shell.png"
const HOME_PROP_SOFA := "res://assets/art/home/home_prop_sofa.png"
const HOME_PROP_DUMMY := "res://assets/art/home/home_prop_training_dummy.png"
const HOME_PROP_DESK := "res://assets/art/home/home_prop_journal_desk.png"
const HOME_PROP_BOXES := "res://assets/art/home/home_prop_pet_boxes.png"
const HOME_PROP_PET_NEST := "res://assets/art/home/home_prop_pet_nest.png"
## 家猫美术：新版按 idle / groom / sleep 三条独立条带加载；缺图时回退战斗小白猫 idle。
## 家猫只做氛围，不进入任何战斗/站位逻辑。
const CAT_SHEET := "res://assets/art/cast/cat_sheet_v3.png"
const CAT_CELL := 160
const CAT_IDLE_FRAME_COUNT := 4
const HOME_CAT_IDLE := "res://assets/art/home/home_cat_idle.png"
const HOME_CAT_GROOM := "res://assets/art/home/home_cat_groom.png"
const HOME_CAT_SLEEP := "res://assets/art/home/home_cat_sleep.png"
## 家猫显示高度（1080p 基准），与米卡约 1:3.6。
const CAT_TARGET_HEIGHT := 56.0
## 客厅常驻伙伴（累计召唤后入住）：复用正式 32 色 160px 战斗条带前 4 帧待机。
const DOG_SHEET := "res://assets/art/cast/dog_sheet_v3.png"
const SHARK_SHEET := "res://assets/art/cast/shark_sheet_v3.png"
const COMPANION_CELL := 160
const COMPANION_IDLE_FRAMES := 4
const DOG_TARGET_HEIGHT := 80.0
const SHARK_TARGET_HEIGHT := 84.0
## 猫窝放在沙发右侧、窗下空地，和沙发留出间隔。
const PET_NEST_X_RATIO := 0.235
const PET_NEST_GROUND_OFFSET := 34.0
const PET_NEST_WIDTH := 118.0
## 书桌是实体家具：后三条带不能穿过桌脚占位，最前一条带从桌前走过。
## 半宽按 146x150 原图在 360x250 槽位内的实际显示宽度估算。
const DESK_BLOCK_HALF_W := 126.0
## 桌脚必须比最前带更靠后，米卡站到桌前时才会画在桌子前面。
const DESK_GROUND_OFFSET := 38.0
## 窗玻璃雨痕：只在窗框内部，层级低于站位标签和 HUD。
## 窗玻璃在房间壳里的实测范围约 x 10.2%–43.2%、y 8.1%–38.7%；
## 雨痕留 1% 内缩，避免落到窗框或墙上。
const RAIN_LEFT_RATIO := 0.105
const RAIN_RIGHT_RATIO := 0.40
const RAIN_TOP_RATIO := 0.10
const RAIN_BOTTOM_RATIO := 0.375
const STATION_WINDOW := "window"
const STATION_DUMMY := "dummy"
const STATION_DESK := "desk"
const STATION_BOXES := "boxes"
const STATION_CAT := "cat"
const STATION_DOG := "dog"
const STATION_SHARK := "shark"
const STATION_ORDER := [STATION_BOXES, STATION_WINDOW, STATION_DUMMY, STATION_DESK]

var hero_x := 0.0
var lane_index := HERO_START_LANE
## 测试和自动预览用：绕开真实键盘输入。
var use_input_override := false
var input_override := Vector2.ZERO

## 展示米卡收在 HomeHeroView；下面属性保留原名，供排版与白盒访问。
var _hero_view := HeroViewType.new()
var _hero_anchor: Node2D:
	get: return _hero_view.anchor
var _actor:
	get: return _hero_view.actor
var _shadow: Polygon2D:
	get: return _hero_view.shadow
## 房间底图与氛围收在 HomeBackdrop；下面属性保留原名，供布局与白盒访问。
var _backdrop := BackdropType.new()
var _room_backdrop: TextureRect:
	get: return _backdrop.room_backdrop
var _world: Node2D:
	get: return _backdrop.world
var _dust: CPUParticles2D:
	get: return _backdrop.dust
var _rain:
	get: return _backdrop.rain
var _sunbeam: Control:
	get: return _backdrop.sunbeam
## 家猫陪伴收在 HomePetCompanion；下面属性保留原名，供白盒测试与预览工具访问。
var _pet := PetType.new()
var _cat_anchor: Node2D:
	get: return _pet.anchor
var _cat_sprite: AnimatedSprite2D:
	get: return _pet.sprite
var _cat_clock: float:
	get: return _pet.clock
var _cat_cell_size: float:
	get: return _pet.cell_size
var _cat_sprite_scale: float:
	get: return _pet.sprite_scale
var _cat_base_y: float:
	get: return _pet.base_y
var _cat_content_height: float:
	get: return _pet.content_height
var _cat_content_center_x: float:
	get: return _pet.content_center_x
var _cat_content_bottom: float:
	get: return _pet.content_bottom
var _cat_state: String:
	get: return _pet.state
var _cat_anims: Dictionary:
	get: return _pet.anims
var _cat_groom_timer: float:
	get: return _pet.groom_timer
	set(value): _pet.groom_timer = value
var _cat_far_timer: float:
	get: return _pet.far_timer
## 仅预览/测试用：{"idle": path, "groom": path, "sleep": path}，未验收前不接正式目录。
var home_cat_strips: Dictionary:
	get: return _pet.home_cat_strips
	set(value): _pet.home_cat_strips = value
## 家具收在 HomeProps；下面属性保留原名，供白盒测试与预览工具访问。
var _props_module := PropsType.new()
var _props: Dictionary:
	get: return _props_module.props
## 仅预览/测试用：指向 review 里的候选猫窝，未验收前不接正式目录。
var pet_nest_override_path: String:
	get: return _props_module.pet_nest_override_path
	set(value): _props_module.pet_nest_override_path = value
## 仅预览/测试用：指向 review 里的候选训练木桩，未验收前不接正式目录。
var training_dummy_override_path: String:
	get: return _props_module.training_dummy_override_path
	set(value): _props_module.training_dummy_override_path = value
var _ground_y := 0.0
## 走动与换带收在 HomeMovement；hero_x / lane_index 仍由宿主持有（站位与排版共用）。
var _movement := MovementType.new()
var _hero_initialized := false
var _ui_frozen := false
var _morning_clear := false
## 鼠标点地轻涟漪视觉反馈（不增加节点负担，0.42s 后自动淡出）。
var _click_ripple_pos := Vector2.ZERO
var _click_ripple_timer := 0.0

## HUD 收在 HomeHud；下面属性保留原名，供布局与白盒访问。
var _hud := HudType.new()
var _info_panel: PanelContainer:
	get: return _hud.info_panel
var _status_label: Label:
	get: return _hud.status_label
var _prompt_panel: PanelContainer:
	get: return _hud.prompt_panel
var _prompt_label: Label:
	get: return _hud.prompt_label
var _easy_button: Button:
	get: return _hud.easy_button
var _hard_button: Button:
	get: return _hud.hard_button
var _journal_button: Button:
	get: return _hud.journal_button
var _reset_save_button: Button:
	get: return _hud.reset_save_button
var _hotspots: Dictionary:
	get: return _hud.hotspots

## 浮层与练习模式收在 HomeOverlays；下面属性保留原名，供输入路由与白盒访问。
var _overlays := OverlaysType.new()
var _window_overlay: Control:
	get: return _overlays.window_overlay
var _boxes_overlay: Control:
	get: return _overlays.boxes_overlay
var _training:
	get: return _overlays.training
var _modal_open: bool:
	get: return _overlays.modal_open
var _zone_labels: Dictionary:
	get: return _hud.zone_labels
## 由 main_v2 注入；无头测试中保持空 Callable 即静音。
var sfx: Callable = Callable()


func _init() -> void:
	_pet.initialize(self)
	_props_module.initialize(self)
	_hud.initialize(self)
	_overlays.initialize(self)
	_movement.initialize(self)
	_backdrop.initialize(self)
	_hero_view.initialize(self)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = ThemeType.build_theme()
	_build_backdrop()
	_build_world()
	_build_ambient()
	_build_window_rain()
	_build_morning_sunbeam()
	_build_props()
	_build_pet_companion()
	_build_actor()
	_build_zone_labels()
	_build_hud()
	_build_window_overlay()
	_build_boxes_overlay()
	_build_training_mode()
	if _morning_clear:
		set_morning_clear(true)
	resized.connect(_layout_home)
	call_deferred("_layout_home")


## 成品房间壳单独铺底，不参与家具和米卡的 y-sort。
func _build_backdrop() -> void:
	_backdrop.build_backdrop()


func _build_actor() -> void:
	_hero_view.build()


## 2.5D 世界的父节点：家具和米卡都按脚底 y 排序，前挡后。
func _build_world() -> void:
	_backdrop.build_world()


func _build_ambient() -> void:
	_backdrop.build_ambient()


## 家具：占位形状与成品图切换收在 HomeProps，下面保留同名薄委托。
func _build_props() -> void:
	_props_module.build()


## 家猫陪伴：建造/状态机实现收在 HomePetCompanion，下面保留同名薄委托。
func _build_pet_companion() -> void:
	_pet.build()


func _set_cat_state(next_state: String) -> void:
	_pet.set_state(next_state)


func _on_cat_animation_finished() -> void:
	_pet.on_animation_finished()


func pet_cat() -> bool:
	return _pet.pet_cat()


func pet_companion(ally_key: String) -> bool:
	return _pet.pet_companion(ally_key)


func set_unlocked_companions(keys: Array) -> void:
	_pet.set_unlocked_companions(keys)


func is_companion_present(ally_key: String) -> bool:
	return _pet.is_companion_present(ally_key)


## 窗玻璃上的雨痕：自绘短线，只存在于窗框矩形内，不生成节点粒子。
func _build_window_rain() -> void:
	_backdrop.build_window_rain()


func _build_morning_sunbeam() -> void:
	_backdrop.build_morning_sunbeam()


## HUD 与站位标签：建造收在 HomeHud，下面保留同名薄委托。
func _build_zone_labels() -> void:
	_hud.build_zone_labels()


func _build_hud() -> void:
	_hud.build()


## 浮层与练习模式：建造收在 HomeOverlays，下面保留同名薄委托。
func _build_window_overlay() -> void:
	_overlays.build_window_overlay()


func _build_training_mode() -> void:
	_overlays.build_training_mode()


func _build_boxes_overlay() -> void:
	_overlays.build_boxes_overlay()


func _layout_home() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	_ground_y = size.y * GROUND_RATIO
	if not _hero_initialized:
		hero_x = size.x * 0.35
		_hero_initialized = true
	else:
		hero_x = clampf(hero_x, HERO_MARGIN, size.x - HERO_MARGIN)
	_place_props()
	_place_pet_companion()
	_place_hero()
	_place_zone_labels()
	_place_window_rain()
	_backdrop.place_morning_sunbeam()
	_backdrop.place_ambient()
	queue_redraw()


func _place_hero() -> void:
	_hero_view.place()


## 以 1280×720 的米卡/家具比例为基准：家具被放大多少，米卡也放大多少。
func _home_actor_resolution_scale() -> float:
	return _hero_view.resolution_scale()


func _home_art_scale() -> float:
	return clampf(size.y / 1080.0, 0.75, 1.5)


func _place_props() -> void:
	_props_module.place()


func _place_pet_companion() -> void:
	_pet.place()


func _place_window_rain() -> void:
	_backdrop.place_window_rain()


func _place_zone_labels() -> void:
	_hud.place_zone_labels()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _ui_frozen or _modal_open:
		_set_actor_idle()
		return
	if _click_ripple_timer > 0.0:
		_click_ripple_timer = maxf(0.0, _click_ripple_timer - delta)
		queue_redraw()
	var direction := _read_move_input()
	var lane_intent := _read_lane_intent()
	var manual_moving := absf(direction.x) > 0.01
	var moving := false
	var arrived_station := ""
	var should_trigger := false
	if manual_moving or lane_intent != 0:
		# 玩家手动方向输入立即打断自动寻路，手感无缝交还。
		_movement.cancel_auto_walk()
		if manual_moving:
			var next_x := clampf(hero_x + direction.x * MOVE_SPEED * delta,
				HERO_MARGIN, size.x - HERO_MARGIN)
			hero_x = _resolve_desk_collision(next_x)
			_set_facing(direction.x > 0.0)
			moving = true
		_tick_lane(delta)
	elif _movement.is_auto_walking():
		var step_result := _movement.tick_auto_walk(delta)
		moving = bool(step_result.get("moving", false))
		arrived_station = String(step_result.get("arrived_station", ""))
		should_trigger = bool(step_result.get("trigger", false))
	else:
		_tick_lane(delta)
	_place_hero()
	var lane_sliding := absf(_hero_anchor.position.y - (_ground_y + float(LANE_Y[lane_index]))) > 0.5
	if moving or lane_sliding:
		if _actor != null:
			_actor.play_walk()
	else:
		_set_actor_idle()
	_update_prompt()
	_tick_cat(delta)
	if arrived_station != "":
		var dest := _station_destination(arrived_station)
		var face_x := float(dest.get("face_x", hero_x))
		if absf(face_x - hero_x) > 4.0:
			_set_facing(hero_x < face_x)
		if should_trigger:
			_trigger_station(arrived_station)


func _tick_cat(delta: float) -> void:
	_pet.tick(delta)


## 走动/换带/书桌碰撞：实现收在 HomeMovement，下面保留同名薄委托。
func _tick_lane(delta: float) -> void:
	_movement.tick_lane(delta)


func _step_lane(intent: int) -> void:
	_movement.step_lane(intent)


func _desk_block_half() -> float:
	return _movement.desk_block_half()


func _desk_blocks_x(x: float, lane: int) -> bool:
	return _movement.desk_blocks_x(x, lane)


func _resolve_desk_collision(next_x: float) -> float:
	return _movement.resolve_desk_collision(next_x)


func _read_move_input() -> Vector2:
	return _movement.read_move_input()


func _read_lane_intent() -> int:
	return _movement.read_lane_intent()


func _set_facing(right: bool) -> void:
	_hero_view.set_facing(right)


func _set_actor_idle() -> void:
	_hero_view.set_idle()


func _perspective_scale(depth_y: float) -> float:
	return _hero_view.perspective_scale(depth_y)


func _station_at_hero() -> String:
	if size.x <= 1.0:
		return ""
	if lane_index == 0 and absf(hero_x - size.x * 0.055) <= STATION_RANGE * 0.8:
		return STATION_BOXES
	if absf(hero_x - size.x * 0.20) <= STATION_RANGE and lane_index <= 1:
		return STATION_WINDOW
	if absf(hero_x - size.x * 0.48) <= STATION_RANGE:
		return STATION_DUMMY
	if absf(hero_x - size.x * 0.82) <= STATION_RANGE:
		return STATION_DESK
	# 最前带走到猫窝或已入住伙伴前可按 E 互动，不与后/中带的窗边和纸箱冲突。
	if lane_index == 2 and absf(hero_x - size.x * PET_NEST_X_RATIO) <= 135.0:
		return STATION_CAT
	if lane_index == 2 and is_companion_present("dog") and absf(hero_x - size.x * 0.325) <= 95.0:
		return STATION_DOG
	if lane_index == 2 and is_companion_present("shark") and absf(hero_x - size.x * 0.635) <= 105.0:
		return STATION_SHARK
	return ""


func _update_prompt() -> void:
	_hud.update_prompt(_station_at_hero())


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _ui_frozen:
		return
	if _modal_open:
		if event is InputEventKey:
			var modal_key := event as InputEventKey
			if modal_key.pressed and not modal_key.echo and modal_key.keycode == KEY_E \
					and _boxes_overlay != null and _boxes_overlay.visible:
				_close_boxes_view()
				get_viewport().set_input_as_handled()
			elif modal_key.pressed and not modal_key.echo and modal_key.keycode == KEY_E \
					and _window_overlay != null and _window_overlay.visible:
				_close_window_view()
				get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton:
			var modal_pad := event as InputEventJoypadButton
			if modal_pad.pressed and modal_pad.button_index == JOY_BUTTON_A:
				if _boxes_overlay != null and _boxes_overlay.visible:
					_close_boxes_view()
					get_viewport().set_input_as_handled()
				elif _window_overlay != null and _window_overlay.visible:
					_close_window_view()
					get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT and mouse.device != InputEvent.DEVICE_ID_EMULATION:
			# 使用控件局部坐标，兼容 75%/125% UI 缩放后的画布坐标系。
			var local_pos := get_local_mouse_position()
			if local_pos.y >= 112.0 and size.x > 1.0:
				var target_lane := _nearest_lane_for_y(local_pos.y)
				walk_to_point(local_pos.x, target_lane)
				get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_E:
			_interact()
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if not pad.pressed:
			return
		match pad.button_index:
			JOY_BUTTON_A:
				_interact()
			JOY_BUTTON_LEFT_SHOULDER:
				_cycle_station_auto_walk(-1)
			JOY_BUTTON_RIGHT_SHOULDER:
				_cycle_station_auto_walk(1)
			JOY_BUTTON_START:
				settings_pressed.emit()
			_:
				return
		get_viewport().set_input_as_handled()


func _nearest_lane_for_y(y_pos: float) -> int:
	var best_lane := 1
	var best_dist := INF
	for idx in range(LANE_COUNT):
		var d := absf((_ground_y + float(LANE_Y[idx])) - y_pos)
		if d < best_dist:
			best_dist = d
			best_lane = idx
	return best_lane


func _station_destination(station: String) -> Dictionary:
	var art_scale := _home_art_scale()
	var w := maxf(1.0, size.x)
	match station:
		STATION_BOXES:
			return {"x": w * 0.055, "lane": 0, "face_x": w * 0.055}
		STATION_WINDOW:
			return {"x": w * 0.20, "lane": 0, "face_x": w * 0.20}
		STATION_CAT:
			var cx := w * PET_NEST_X_RATIO
			return {"x": cx + 54.0 * art_scale, "lane": 2, "face_x": cx}
		STATION_DOG:
			var dx := w * 0.325
			return {"x": dx + 54.0 * art_scale, "lane": 2, "face_x": dx}
		STATION_DUMMY:
			var mx := w * 0.48
			return {"x": mx - 58.0 * art_scale, "lane": 2, "face_x": mx}
		STATION_SHARK:
			var sx := w * 0.635
			return {"x": sx - 56.0 * art_scale, "lane": 2, "face_x": sx}
		STATION_DESK:
			return {"x": w * 0.82, "lane": 2, "face_x": w * 0.82}
	return {"x": hero_x, "lane": lane_index, "face_x": hero_x}


func _interactive_stations_ordered() -> Array[String]:
	var list: Array[String] = [STATION_BOXES, STATION_WINDOW, STATION_CAT]
	if is_companion_present("dog"):
		list.append(STATION_DOG)
	list.append(STATION_DUMMY)
	if is_companion_present("shark"):
		list.append(STATION_SHARK)
	list.append(STATION_DESK)
	return list


## 手柄 LB / RB 在客厅互动点之间顺次切目标并自动走过去，按 A（或到达后）即可触发。
func _cycle_station_auto_walk(step_dir: int) -> void:
	var stations := _interactive_stations_ordered()
	if stations.is_empty():
		return
	var current_target: String = _movement.auto_target_station if _movement.is_auto_walking() else _station_at_hero()
	var idx := stations.find(current_target)
	if idx < 0:
		# 尚未在某站位上时，按米卡当前 x 找最近目标的前/后一个。
		var nearest_idx := 0
		var best_dx := INF
		for i in range(stations.size()):
			var dest_x := float(_station_destination(stations[i]).get("x", 0.0))
			var d := absf(dest_x - hero_x)
			if d < best_dx:
				best_dx = d
				nearest_idx = i
		idx = nearest_idx
	var next_idx := posmod(idx + step_dir, stations.size())
	walk_to_station(stations[next_idx], false)


## 点击地面任意处：米卡顺滑走到点击点，不强行触发站位。
func walk_to_point(target_x: float, target_lane: int) -> void:
	var clamped_x := clampf(target_x, HERO_MARGIN, maxf(HERO_MARGIN, size.x - HERO_MARGIN))
	var clamped_lane := clampi(target_lane, 0, LANE_COUNT - 1)
	if _movement.desk_blocks_x(clamped_x, clamped_lane):
		clamped_lane = LANE_COUNT - 1
	_click_ripple_pos = Vector2(clamped_x, _ground_y + float(LANE_Y[clamped_lane]))
	_click_ripple_timer = 0.42
	queue_redraw()
	_movement.start_auto_walk(clamped_x, clamped_lane, "", false)


## 点击家具/伙伴或手柄切点：米卡自动走过去，抵达后按需触发互动（若已在跟前则直接触发）。
func walk_to_station(station: String, trigger_on_arrive: bool = true) -> void:
	if station == "":
		return
	var dest := _station_destination(station)
	var target_x := float(dest.get("x", hero_x))
	var target_lane := int(dest.get("lane", lane_index))
	var face_x := float(dest.get("face_x", target_x))
	if absf(hero_x - target_x) <= 28.0 and lane_index == target_lane:
		_movement.cancel_auto_walk()
		if absf(face_x - hero_x) > 4.0:
			_set_facing(hero_x < face_x)
		if trigger_on_arrive:
			_trigger_station(station)
		return
	_click_ripple_pos = Vector2(target_x, _ground_y + float(LANE_Y[target_lane]))
	_click_ripple_timer = 0.42
	queue_redraw()
	_movement.start_auto_walk(target_x, target_lane, station, trigger_on_arrive)


func is_auto_walking() -> bool:
	return _movement.is_auto_walking()


func _interact() -> void:
	if _movement.is_auto_walking() and _movement.auto_target_station != "":
		# 手柄/键盘在自动走去目标途中按 A / E，记为抵达后立刻触发。
		_movement.auto_trigger_on_arrive = true
		return
	var station := _station_at_hero()
	if station != "":
		_trigger_station(station)


func _activate_station(station: String) -> void:
	walk_to_station(station, true)


func _trigger_station(station: String) -> void:
	if station == "":
		return
	if station in [STATION_CAT, STATION_DOG, STATION_SHARK]:
		var dest := _station_destination(station)
		var face_x := float(dest.get("face_x", hero_x))
		if absf(face_x - hero_x) > 4.0:
			_set_facing(hero_x < face_x)
		pet_companion(station)
		return
	match station:
		STATION_BOXES:
			_open_boxes_view()
		STATION_WINDOW:
			_open_window_view()
		STATION_DUMMY:
			_open_training()
		STATION_DESK:
			journal_pressed.emit()


## 浮层开关与 Esc 路由：实现收在 HomeOverlays，下面保留同名薄委托。
func _open_window_view() -> void:
	_overlays.open_window_view()


func _open_boxes_view() -> void:
	_overlays.open_boxes_view()


func _close_boxes_view() -> void:
	_overlays.close_boxes_view()


func _close_window_view() -> void:
	_overlays.close_window_view()


func _open_training() -> void:
	_overlays.open_training()


func _on_training_closed() -> void:
	_overlays.on_training_closed()


func is_training_active() -> bool:
	return _overlays.is_training_active()


## 交给 main_v2：Esc 先关掉大厅里的局部浮层，再轮到全局设置。
func handle_cancel() -> bool:
	return _overlays.handle_cancel()


func close_overlays() -> void:
	_overlays.close_overlays()
	_pet.hide_bubble()


func set_frozen(value: bool) -> void:
	_ui_frozen = value
	_movement.reset_hold()
	if value:
		_set_actor_idle()
		_pet.hide_bubble()


func set_session_summary(cleared_count: int, unlocked_level: int,
		has_run: bool, difficulty: String) -> void:
	_hud.set_session_summary(cleared_count, unlocked_level, has_run, difficulty)


## 通关第 10 关后解锁 06:12 清晨放晴的「米卡的家」：窗雨停歇、晨光斜照入屋、窗景可重温结局。
func set_morning_clear(cleared: bool) -> void:
	_morning_clear = cleared
	_backdrop.set_morning_clear(cleared)
	_hud.set_morning_clear(cleared)
	_overlays.set_morning_clear(cleared)
	queue_redraw()


func is_morning_clear() -> bool:
	return _morning_clear


func set_difficulty(value: String) -> void:
	_hud.set_difficulty(value)


func set_boss_rush_state(unlocked: bool, best_rank: String = "") -> void:
	_hud.set_boss_rush_state(unlocked, best_rank)


func _request_difficulty(value: String) -> void:
	SettingsType.set_difficulty(value)
	set_difficulty(value)
	difficulty_changed.emit(value)


func focus_first() -> void:
	_hud.focus_first()


func _ellipse_points(radius: Vector2, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		points.append(Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	return points


func _draw() -> void:
	_backdrop.draw_fallback_room(self)
	if _click_ripple_timer > 0.0:
		var t := 1.0 - (_click_ripple_timer / 0.42)
		var alpha := (1.0 - t) * 0.65
		var rx := lerpf(10.0, 34.0, t)
		var ry := lerpf(4.0, 13.0, t)
		var pts := _ellipse_points(Vector2(rx, ry), 24)
		for i in range(pts.size()):
			pts[i] += _click_ripple_pos
		if pts.size() >= 3:
			pts.append(pts[0])
			draw_polyline(pts, Color(0.416, 0.882, 0.800, alpha), 2.5, true)
