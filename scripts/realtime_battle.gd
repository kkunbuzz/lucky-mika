class_name LuckyRealtimeBattle
extends Control
## PC 实时战斗（docs/022）。
#
# 结构和 docs/021 的原型一致，但现在：
#   - 队伍只有米卡一人（单主角），鲨鲨等改成词条召唤的临时助战
#   - 战斗按"波"推进，一波打完发 wave_cleared，主游戏弹商店
#   - 米卡会跳跃（空格）和翻滚（Shift，带无敌帧），自动开火
#   - 子弹数量、伤害、射速、生命上限都是词条

signal wave_cleared(wave_index: int, is_last: bool)
signal battle_finished(won)

const TraitsType = preload("res://scripts/battle_traits.gd")
const VfxDirectorType = preload("res://scripts/battle_vfx_director.gd")
const BattleFxType = preload("res://scripts/battle_fx.gd")
## 调参常量与单位规格统一放在 scripts/battle_config.gd（全局类 BattleConfig）。

## P1 抽出的纯逻辑（显式 preload，不依赖全局类名缓存）。
## 敌方空间编排（攻击名额/贴身预算/分离/槽位/查询），显式 preload。
const EnemySpaceType = preload("res://scripts/battle_enemy_space_director.gd")
const LuckType = preload("res://scripts/battle_luck.gd")
## 幸运/印章门面（连击里程碑、盖章呈现），显式 preload；纯逻辑仍在 BattleLuck。
const LuckFacadeType = preload("res://scripts/battle_luck_facade.gd")
const WaveDirectorType = preload("res://scripts/battle_wave_director.gd")
## 反馈层（命中停顿/震屏/伤害数字/受击表现），显式 preload 不依赖全局类名缓存。
const FeedbackType = preload("res://scripts/battle_feedback.gd")
## 敌方能力编排（开火/炮击/召唤/治疗/护盾/Boss 形态），显式 preload 不依赖全局类名缓存。
const AbilityDirectorType = preload("res://scripts/battle_enemy_ability_director.gd")
## 投掷与弹道编排（米卡火球/蓄力/重击/敌方弹道），显式 preload 不依赖全局类名缓存。
const ProjectileDirectorType = preload("res://scripts/battle_projectile_director.gd")
## 米卡/助战信号回调与 VFX 节拍（击倒/起身/命中/暴击/残影/挥空监视），显式 preload。
const HeroEventType = preload("res://scripts/battle_hero_event_director.gd")
## 单位实例化/信号接线/召唤光环（米卡、敌人、召唤物、猫盾）收在 BattleUnitFactory，显式 preload。
const UnitFactoryType = preload("res://scripts/battle_unit_factory.gd")
## 手柄/键盘事件路由（按键→动作分发）收在 BattleInputRouter，无状态、显式 preload。
const InputRouterType = preload("res://scripts/battle_input_router.gd")
## HUD 状态推送（关卡/波次/计时/血盾/冷却/连击/Boss 血条）收在 BattleHudDirector，显式 preload。
const HudDirectorType = preload("res://scripts/battle_hud_director.gd")
## 敌人死亡结算（击杀停顿/击杀护盾/名额回池/战报/Boss 残骸）收在 BattleEnemyDeathDirector，显式 preload。
const EnemyDeathType = preload("res://scripts/battle_enemy_death_director.gd")
## 新 UI 放在 scripts/ui/（docs/025 §7）。这里用 preload 引用，不依赖全局类名缓存。
const HudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")
## 键位和难度从设置里读（docs/026 §5 的按键页）。
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const TraitBlockType = preload("res://scripts/battle_trait_block.gd")
const DebugPanelType = preload("res://scripts/battle_debug_panel.gd")
const WaveFlowType = preload("res://scripts/battle_wave_flow.gd")
const UnitTickerType = preload("res://scripts/battle_unit_ticker.gd")
const FinalEncounterType = preload("res://scripts/battle_final_encounter_director.gd")
const StageHazardType = preload("res://scripts/battle_stage_hazard_director.gd")
const OnboardingType = preload("res://scripts/battle_onboarding_director.gd")
const PickupDirectorType = preload("res://scripts/battle_pickup_director.gd")
const StageAdvanceType = preload("res://scripts/battle_stage_advance_director.gd")
const BanterDirectorType = preload("res://scripts/battle_banter_director.gd")
const BossRushType = preload("res://scripts/boss_rush_director.gd")

var field: Node2D = null
## STEP2 Phase A：统一 VFX cue 调度（世界特效跟战斗 step，HUD cue 跟真实时间）。
var vfx: BattleVfxDirector = null
var heroes: Array[LuckyBattleAlly] = []
var enemies: Array[LuckyBattleEnemy] = []
## 弹道簿记已移入 _projectiles；只读属性保留原名，供白盒测试与敌方能力导演访问。
var projectiles: Array[LuckyBattleProjectile]:
	get: return _projectiles.projectiles
## 单位实例化/信号接线/召唤光环收在 BattleUnitFactory；猫盾计时只读属性保留原名供白盒测试。
var _unit_factory := UnitFactoryType.new()
var _cat_shield_timer: float:
	get: return _unit_factory.cat_shield_timer
## 波次编排收在 scripts/battle_wave_director.gd；下面三个属性保留原名字。
var _waves := WaveDirectorType.new()
var wave_index: int:
	get:
		return _waves.index
	set(value):
		_waves.index = value
var wave_clock: float:
	get:
		return _waves.clock
	set(value):
		_waves.clock = value
var wave_spawn_index: int:
	get:
		return _waves.spawn_index
	set(value):
		_waves.spawn_index = value
var battle_clock := 0.0
var time_scale := 1.0
var state := "idle"
var field_width := 1600.0
var owned_traits: Array[String] = []
## 本场战斗实际刷出/遭遇过的敌人 key（供非预览局结算时写入手帐编号图鉴）。
var encountered_enemies: Array[String] = []
## 本场战斗实际召唤过的伙伴 key（供非预览局结算时同步客厅常驻与「热闹客厅」成就）。
var summoned_allies_this_run: Array[String] = []
## 难度：simple 过剧情，hard 用来挑战（加敌人 + 加数值）。
var difficulty := "simple"
## 关卡号决定第三波的小 boss 是谁（docs/025）。
var level := 7
## 是否处于「梦境连战（Boss Rush）」6 首领车轮战模式。
var boss_rush_mode := false
## 波次表只读视图；数值全部来自 LuckyEnemyRoster。
var WAVES: Array:
	get:
		return _waves.waves
## 当前视差场景（背景分层）。见 scripts/parallax_scenes.gd。
var scene_id := "rain_street"
var _current_wave: Array:
	get:
		return _waves.current
## 手动接管移动输入（测试 / 过场用）。打开后忽略键盘；状态收在 BattleInputReader。
var use_input_override: bool:
	get: return _input.use_input_override
	set(value): _input.use_input_override = value
var input_override: Vector2:
	get: return _input.input_override
	set(value): _input.input_override = value
## 测试钩子：冻结时间轴、手动摆敌人的单测里，空场不能被误判成清波。
var block_wave_clear := false

## 背景视差 / 路面 / 镜头排版全部收在 BattleFieldView。
var _field_view := BattleFieldView.new()
## 战斗 HUD（docs/025 §3 方案 B）。敌我列表和战斗日志已经删掉了。
var _hud: HudType = null
## 命中停顿 / 震屏 / 伤害数字 / 受击表现全部收在 BattleFeedback。
var _feedback := FeedbackType.new()
## 米卡/助战信号回调（命中反馈/暴击/残影节拍/挥空监视）收在 BattleHeroEventDirector。
var _hero_events := HeroEventType.new()
## 战场在屏幕上的基准位置，震动时在它上面叠加偏移（值由 _field_view 算出）。
var _field_base := Vector2.ZERO
## 敌方空间编排（名额池/贴身预算/侧翼/分离/槽位/查询）收在 BattleEnemySpaceDirector。
var _enemy_space := EnemySpaceType.new()
## 以下两个预算对象已移入 _enemy_space；只读属性保留原名，供白盒测试访问。
var _attack_pool:
	get: return _enemy_space._attack_pool
var _space_budget:
	get: return _enemy_space._space_budget
## 换带状态机与四方向采样收在 BattleInputReader。
var _input := BattleInputReader.new()
var _input_router := InputRouterType.new()
## 刷怪 x 位置簿记收在 BattleSpawnDirector（按镜头外沿 + 同带排队）。
var _spawn_director := BattleSpawnDirector.new()
## 敌方能力编排（开火/炮击预警/召唤/治疗/护盾/Boss 形态/护盾可视化）收在 EnemyAbilityDirector。
var _abilities := AbilityDirectorType.new()
## 投掷/弹道编排（火球/蓄力/重击/弹道推进/落点爆炸）收在 BattleProjectileDirector。
var _projectiles := ProjectileDirectorType.new()
## 以下两表簿记已移入 _abilities；只读属性保留原名，供白盒测试访问。
var _telegraphs: Array[Dictionary]:
	get: return _abilities.telegraphs
var _pending_summons: Array[Dictionary]:
	get: return _abilities.pending_summons
## HUD 呈现推送收在 BattleHudDirector；控制器只保留 _update_hud() 薄委托。
var _hud_director := HudDirectorType.new()
## 敌人死亡结算收在 BattleEnemyDeathDirector；控制器只保留 _on_enemy_died() 薄委托。
var _enemy_death := EnemyDeathType.new()
## 幸运/印章门面：呈现层收在 BattleLuckFacade，纯逻辑对象经 _luck 只读暴露。
var _luck_facade := LuckFacadeType.new()
## 反馈导演的 _host._luck.take_damage() 与白盒测试仍按原名访问纯逻辑对象。
var _luck: BattleLuck:
	get: return _luck_facade.luck
## 词条与回复：实现收在 BattleTraitBlock，薄委托保持 main_v2 / 商店 / 白盒接口不变。
var _traits := TraitBlockType.new()
## 开发期调试入口（难度 / 场景 / 倍速 / 关卡 / 日志）：实现收在 BattleDebugPanel。
var _debug_panel := DebugPanelType.new()
## 波次推进与收束：实现收在 BattleWaveFlow，薄委托保持 main_battle_flow / 白盒接口不变。
var _wave_flow := WaveFlowType.new()
## 单位逐帧推进：实现收在 BattleUnitTicker，帧循环只留编排。
var _unit_ticker := UnitTickerType.new()
## 第 10 关三幕式局内手帐对话与对决编排（开场对峙突袭 / 破壳对话 / 终幕释然）。
var _final_encounter := FinalEncounterType.new()
## 关卡轻量 2.5D 地面微机制导演（默认关闭保护纯数值单测，正式关卡与全关预览开启）。
var _stage_hazards := StageHazardType.new()
## 第 1 关首通非侵入式手帐教学导演（默认关闭保护离线单测，正式第 1 关首次游玩开启）。
var _onboarding := OnboardingType.new()
## 地面掉落物（赌运小骰）与街角可击碎补给箱导演。
var _pickups := PickupDirectorType.new()
## 横版清版「前进 GO ▸」三区域推进导演（默认关闭保护离线单测，正式第 1~9 关开启）。
var _stage_advance := StageAdvanceType.new()
## 第 2/4/6/8/9 关小 Boss 局内 2 句微对白导演（默认关闭保护离线单测）。
var _banter := BanterDirectorType.new()
## 当前连击数（HUD 上要看得见）。
var combo: int:
	get:
		return _luck.combo
	set(value):
		_luck.combo = value
## 本波最高连击：幸运按它结算，不按瞬时值。
var combo_max: int:
	get:
		return _luck.combo_max
	set(value):
		_luck.combo_max = value
var combo_timer: float:
	get:
		return _luck.combo_timer
	set(value):
		_luck.combo_timer = value
## 本波受到的伤害（无伤分用）和本波用时（高速分用）。
var _wave_damage: int:
	get:
		return _luck.wave_damage
	set(value):
		_luck.wave_damage = value
var _wave_time: float:
	get:
		return _luck.wave_time
	set(value):
		_luck.wave_time = value
## 音效与配乐回调，由 main_v2 注入（战场自己不建音频节点）。
## 无头单测里默认为空 Callable，自动静音零副作用。
var sfx: Callable = Callable()
var music: Callable = Callable()
var _speed_button: Button = null
var _difficulty_button: Button = null
var _scene_button: Button = null
var _level_button: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_rebuild_waves()
	_field_view.build(self, scene_id)
	_spawn_director.initialize(func() -> Vector2: return size, battle_zoom, camera_focus_x)
	_feedback.initialize(self)
	_abilities.initialize(self)
	_projectiles.initialize(self)
	_hero_events.initialize(self)
	_enemy_space.initialize(self)
	_unit_factory.initialize(self)
	_luck_facade.initialize(self)
	_hud_director.initialize(self)
	_enemy_death.initialize(self)
	_traits.initialize(self)
	_debug_panel.initialize(self)
	_wave_flow.initialize(self)
	_unit_ticker.initialize(self)
	field = Node2D.new()
	field.name = "Field"
	# 2.5D：按 y 排序，靠前的单位画在靠后的单位之上（docs/023 §2）。
	field.y_sort_enabled = true
	add_child(field)
	# H1：重击/暴击白闪遮罩夹在战场之上、HUD 之下。
	_feedback.ensure_hit_flash_overlay()
	# HUD 最后建，保证压在战场之上。
	_build_hud()
	vfx = VfxDirectorType.new()
	vfx.initialize(field, _hud)
	_final_encounter.initialize(self)
	_stage_hazards.initialize(self)
	_onboarding.initialize(self)
	_pickups.initialize(self)
	_stage_advance.initialize(self)
	_banter.initialize(self)
	resized.connect(_layout)
	call_deferred("_layout")
	restart()


## 按当前关卡重建波次（docs/025）。
func _rebuild_waves() -> void:
	_waves.rebuild(level)


## 换关卡 → 换第三波的小 boss。
func set_level(new_level: int) -> void:
	boss_rush_mode = false
	level = new_level
	_rebuild_waves()
	restart()
	sync_actor_outline_settings()


## 同步 F1 角色外描边与按关卡匹配的场景轮廓光到所有在场单位。
func apply_actor_outline_for_unit(unit) -> void:
	if unit == null or not is_instance_valid(unit) or unit.actor == null:
		return
	var on: bool = SettingsType.actor_outline()
	var rim_col: Color = LuckyBattleActor.rim_color_for_level(level)
	var rim_str: float = LuckyBattleActor.rim_strength_for_level(level)
	unit.actor.set_outline_rim(on, rim_col, rim_str)


func sync_actor_outline_settings() -> void:
	for h in heroes:
		apply_actor_outline_for_unit(h)
	for e in enemies:
		apply_actor_outline_for_unit(e)


## 启动「梦境连战（Boss Rush）」：6 波纯 1v1 Boss 车轮战，自动按波切换对应主题视差与配乐。
func start_boss_rush() -> void:
	boss_rush_mode = true
	level = 10
	_final_encounter.set_enabled(false)
	_onboarding.set_enabled(false)
	_stage_advance.set_enabled(false)
	_banter.set_enabled(false)
	_stage_hazards.set_enabled(true)
	_waves.load_custom_waves(BossRushType.build_waves(), 10)
	set_scene(BossRushType.scene_for_wave(0))
	restart()



func _build_hud() -> void:
	# 新 HUD 在 scripts/ui/battle_hud_journal_v4.gd（docs/025 §3 方案 B）。
	# 敌我列表、战斗日志、加点面板全部删掉：实时动作游戏里它们只是噪音。
	_hud = HudType.new()
	_hud.name = "BattleHud"
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	# 重开 / 难度 / 场景 / 速度这几个按钮是开发期的调试入口，
	# 战斗中不该占屏幕（docs/025 §3.3）。函数都留着，等 P1 的暂停菜单来接。
	_refresh_level_button()


## 镜头横向跟住米卡；缩放以脚线为锚点，不会把角色推到屏幕外。
func _update_field_camera() -> void:
	if field == null:
		return
	_field_base = _field_view.camera_base(size, hero_x())
	if _feedback.trauma <= 0.0:
		field.position = _field_base


## 窗口尺寸变化 / 开场：视图层负责镜头与背景排版，这里只保留战场宽度口径。
func _layout() -> void:
	_field_base = _field_view.layout(size, field, hero_x())
	field_width = maxf(760.0, size.x)


## 启用或停用第 10 关三幕式局内对话演出（正式开局与选关全关预览开启，独立单测默认关闭）。
func set_final_encounter_enabled(enabled_flag: bool) -> void:
	_final_encounter.set_enabled(enabled_flag)


## 启用或停用关卡 2.5D 地面轻量微机制（正式开局与全关预览开启，离线白盒单测默认关闭）。
func set_stage_hazards_enabled(enabled_flag: bool) -> void:
	_stage_hazards.set_enabled(enabled_flag)


## 启用或停用第 1 关首通非侵入式手帐教学（仅首次第 1 关开启，离线白盒单测默认关闭）。
func set_onboarding_enabled(enabled_flag: bool) -> void:
	_onboarding.set_enabled(enabled_flag)


## 启用或停用「前进 GO ▸」三区域街区推进与街角补给箱（正式第 1~9 关开启，单测与决战关闭）。
func set_stage_advance_enabled(enabled_flag: bool) -> void:
	_stage_advance.set_enabled(enabled_flag)


## 启用或停用第 2/4/6/8/9 关小 Boss 出场局内微对白（正式关卡开启，离线单测关闭）。
func set_banter_enabled(enabled_flag: bool) -> void:
	_banter.set_enabled(enabled_flag)


## 当前是否正处于局内微对白或第 10 关三幕剧情对话中（供主流程拦截 Tab 构筑面板等快捷键）。
func is_dialogue_active() -> bool:
	return (_banter != null and _banter.is_active()) \
		or (_final_encounter != null and _final_encounter.is_dialogue_active())


## Esc 优先跳过当前局内微对白或已看过的第 10 关剧情幕次；返回 true 时不再打开暂停菜单。
func try_skip_dialogue() -> bool:
	if _banter != null and _banter.handle_cancel():
		return true
	if _final_encounter != null and _final_encounter.handle_cancel():
		return true
	return false


func stage_props() -> Array:
	return _stage_hazards.props


func record_enemy_encountered(enemy_key: String) -> void:
	if enemy_key == "":
		return
	if not encountered_enemies.has(enemy_key):
		encountered_enemies.append(enemy_key)


func run_max_combo() -> int:
	return maxi(_luck.run_max_combo, _luck.combo_max)


func run_max_luck() -> int:
	return _luck.run_max_luck


## 重开一场：清场、放米卡、从第一波开始。
## preserve_traits=true 用于调试难度切换；正常换关由 main_v2 从存档层恢复持久卡。
func restart(preserve_traits := false) -> void:
	var carried_traits: Array[String] = []
	var carried_stamps := 0
	if preserve_traits:
		for trait_id in owned_traits:
			carried_traits.append(trait_id)
		carried_stamps = int(_luck_facade.stamps)
	_clear_field()
	owned_traits.clear()
	encountered_enemies.clear()
	summoned_allies_this_run.clear()
	_abilities.reset_run()
	if vfx != null:
		vfx.initialize(field, _hud)
	battle_clock = 0.0
	state = "running"
	_feedback.reset_run()
	_luck_facade.reset_run()
	if preserve_traits:
		_luck_facade.set_stamps(carried_stamps)
	_unit_factory.reset_run()
	_hero_events.reset_run()
	if _hud != null:
		_hud.hide_banner()
		_hud.clear_boss()
		if _hud.has_method("clear_pickup_toast"):
			_hud.clear_pickup_toast()
	_final_encounter.reset_for_restart()
	_onboarding.reset_for_restart()
	_stage_advance.reset_for_restart()
	_banter.reset_for_restart()
	_spawn_hero()
	if preserve_traits:
		restore_persistent_traits(carried_traits)
	_start_wave(0)
	_final_encounter.begin_wave_if_active()
	_log_event("战斗开始。", BattleConfig.COLOR_CYAN)


func _clear_field() -> void:
	heroes.clear()
	enemies.clear()
	_projectiles.clear_field()
	_enemy_space.clear_field()
	_input.reset_lane()
	_spawn_director.reset()
	_abilities.clear_field()
	_stage_hazards.clear_field()
	_pickups.clear_field()
	_field_view.reset_focus()
	if field == null:
		return
	for child in field.get_children():
		child.set_process(false)
		child.queue_free()


# ── 单位实例化与召唤：实现收在 BattleUnitFactory，薄委托保持白盒与 _host 契约接口不变 ──────

func _spawn_hero() -> void:
	_unit_factory.spawn_hero()

func _start_wave(index: int) -> void:
	_wave_flow.start_wave(index)


func _toggle_difficulty() -> void:
	_debug_panel.toggle_difficulty()


## 切换视差场景（预览用）。正式流程按关卡选场景。
func set_scene(new_scene_id: String) -> void:
	_debug_panel.set_scene(new_scene_id)


func _cycle_scene() -> void:
	_debug_panel.cycle_scene()


func _scene_display_name(id: String) -> String:
	return _debug_panel.scene_display_name(id)


## 商店结算完成后调用：进入下一波。
func resume_next_wave() -> void:
	_wave_flow.resume_next_wave()


## 世界 VFX 会盖过普通 Control；进商店前清掉冻结中的短命特效与新手便签。
func clear_intermission_vfx() -> void:
	if vfx != null:
		vfx.clear_transient_world()
	if _onboarding != null:
		_onboarding.hide_immediately()


## 当前波是否打完（全部刷完 + 场上没有活着的敌人）。
func is_wave_cleared() -> bool:
	return _wave_flow.is_wave_cleared()


func _living_enemy_count() -> int:
	return _wave_flow.living_enemy_count()


## 当前镜头缩放：720p 基准 1.5，1080p 为 2.25，保证取景比例不随分辨率变化。
func battle_zoom() -> float:
	return _field_view.view_zoom

## 离散带工具：最近带索引 / 带 y / 任意 y 吸附到带上。
func lane_count() -> int:
	return BattleConfig.BATTLE_LANE_COUNT


func lane_y(index: int) -> float:
	return BattleConfig.BATTLE_LANE_Y[clampi(index, 0, BattleConfig.BATTLE_LANE_COUNT - 1)]


func lane_index_of_y(depth_y: float) -> int:
	var best := 0
	var best_dist := INF
	for index in range(BattleConfig.BATTLE_LANE_COUNT):
		var dist := absf(BattleConfig.BATTLE_LANE_Y[index] - depth_y)
		if dist < best_dist:
			best_dist = dist
			best = index
	return best


func snap_to_lane_y(depth_y: float) -> float:
	return lane_y(lane_index_of_y(depth_y))


func _spawn_due() -> void:
	_unit_factory.spawn_due()


func _spawn_enemy(spec: Dictionary) -> LuckyBattleEnemy:
	return _unit_factory.spawn_enemy(spec)


## 敌方能力导演经 _host 契约调用：召唤出来的小兵不占波次名额，但算进清场。
func _spawn_extra_enemy(spec: Dictionary, at_position: Vector2) -> LuckyBattleEnemy:
	return _unit_factory.spawn_extra_enemy(spec, at_position)


## 小兵立绘比例高于米卡；Boss 再高一档。白盒测试直接调用，保留薄委托。
func _with_combat_visual_scale(spec: Dictionary) -> Dictionary:
	return _unit_factory.with_combat_visual_scale(spec)


## 召唤临时助战（词条"召唤鲨鲨"）。
func summon(key: String) -> LuckyBattleAlly:
	return _unit_factory.summon(key)


func has_active_summon(key: String) -> bool:
	return _unit_factory.has_active_summon(key)


func _tick_summon_auras(step: float) -> void:
	_unit_factory.tick_summon_auras(step)


## 应用一张词条卡。返回是否成功。
func apply_trait(card_id: String) -> bool:
	return _traits.apply_trait(card_id)


## 8/8 核心栏位替换：移除旧词条全部堆叠并写入新词条。
func replace_trait(old_id: String, new_id: String) -> bool:
	return _traits.replace_trait(old_id, new_id)


## 从持久存档恢复整套构筑。换关/失败重打时由 main_v2 调用。
func restore_persistent_traits(trait_ids: Array) -> void:
	_traits.restore_persistent_traits(trait_ids)


## 跨关恢复持有的幸运印章（上限 3 枚）。
func restore_stamps(count: int) -> void:
	_luck_facade.set_stamps(count)


## 进商店的固定回复（15%）。
func heal_percent(ratio: float) -> void:
	_traits.heal_percent(ratio)


func main_hero() -> LuckyBattleAlly:
	for hero in heroes:
		if is_instance_valid(hero) and hero.hero_key == "mika":
			return hero
	return null


func hero_x() -> float:
	var hero := main_hero()
	return hero.position.x if hero != null else 200.0


## 当前可交战区域的横向边界（供敌方 AI 与候场目标对齐，避免远程兵退到空气墙外）。
func playable_x_bounds() -> Vector2:
	if _stage_advance != null:
		return _stage_advance.hero_x_bounds()
	return Vector2(40.0, BattleConfig.FIELD_WORLD_RIGHT - 40.0)


## 当前镜头中心的世界 x（三区域锁定期间供刷怪外沿与候场边缘对齐真实可见画面）。
func camera_focus_x() -> float:
	if _field_view != null:
		return _field_view.focus_x(hero_x())
	return hero_x()


## 米卡累计受到的伤害（成就"毫发无伤"用）。
func total_damage_taken() -> int:
	var hero := main_hero()
	return int(hero.damage_taken) if hero != null else 0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if state == "lost":
		_tick_lost_aftermath(delta)
		return
	if state != "running":
		return
	if _final_encounter.is_blocking_combat():
		_final_encounter.tick(delta)
		return
	if _banter.is_blocking_combat():
		_banter.tick(delta)
		return
	_final_encounter.tick(delta)
	# 命中停顿：全局时间短暂降到 0.1 倍（docs/025 §3.4）。
	# 停顿计时用真实 delta，所以不受倍速影响。
	var stop_scale := _feedback.tick_hit_stop(delta)
	var step := delta * time_scale * stop_scale
	battle_clock += step
	# 世界 VFX 走战斗时钟：hit-stop / 倍速下与判定同速，不会抢跑。
	if vfx != null:
		vfx.advance(step)
	_abilities.tick_pending_summons(step)
	_waves.advance(step)
	_tick_combo(step)
	_spawn_due()
	_unit_ticker.tick_heroes(step)
	_hero_events.tick_vfx_trails(step)
	_tick_summon_auras(step)
	_enemy_space.tick_enemy_space(step)
	_unit_ticker.tick_enemies(step)
	_enemy_space.tick_attack_slots(step)
	_enemy_space.separate_enemies(step)
	_projectiles.tick(step)
	_abilities.tick_telegraphs(step)
	_stage_hazards.tick(step)
	_pickups.tick(step)
	_stage_advance.tick(step)
	_enemy_space.run_healers()
	_field_view.tick_focus(delta)
	_field_view.scroll(hero_x())
	_update_field_camera()
	_feedback.scan_damage()
	_feedback.clear_frame_marks()
	_feedback.apply_shake(delta, _field_base)
	_feedback.tick_hit_flash(delta)
	if vfx != null:
		vfx.advance_hud(delta)
	_update_hud()
	if _all_heroes_dead():
		_finish(false)
		return
	if not block_wave_clear and not _final_encounter.is_holding_wave_clear() and is_wave_cleared():
		# 波末切场景前先松手并清空残留敌弹/延迟召唤/陷阱，同时收回本波助战宠物（持续一轮）。
		end_charge_shot()
		_projectiles.clear_field()
		_abilities.clear_field()
		_unit_ticker.dismiss_wave_summons()
		state = "intermission"
		var is_last := wave_index + 1 >= WAVES.size()
		_log_event("第 %d 波清空。" % (wave_index + 1), BattleConfig.COLOR_SUCCESS)
		if _hud != null:
			_hud.show_banner("第 %d 波清空" % (wave_index + 1), BattleConfig.COLOR_SUCCESS)
		# 无伤清波印章：只在非最终波（后续还有商店）时结算，避免第 3 波结算前夕弹出幽灵印章与音效。
		if not is_last:
			_luck_facade.award_clean_wave()
		wave_cleared.emit(wave_index, is_last)
		return


## 战败留白期的慢镜余韵帧推进：不推进波次与敌方 AI，只让倒地抛物线、战场烟尘与余震自然落定。
func _tick_lost_aftermath(delta: float) -> void:
	_feedback.tick_hit_stop(delta)
	if vfx != null:
		vfx.advance(delta * 0.45)
		vfx.advance_hud(delta)
	for hero in heroes:
		if hero == null or not is_instance_valid(hero):
			continue
		if not hero.is_alive and hero.has_method("tick_post_death"):
			hero.tick_post_death(delta * 0.55)
			_enemy_space.clamp_unit_to_road(hero)
			hero.apply_perspective(_perspective_scale(hero.position.y))
	_field_view.tick_focus(delta)
	_field_view.scroll(hero_x())
	_update_field_camera()
	_feedback.apply_shake(delta, _field_base)
	_feedback.tick_hit_flash(delta)


func _unhandled_input(event: InputEvent) -> void:
	_input_router.handle_event(event, self)


## 伪 3D 透视：纵深越靠前（y 越大）画得越大。
## 路面 y ∈ [-56 远, +97.6 近] → 缩放 [0.82, 1.18]。
func _perspective_scale(depth_y: float) -> float:
	return lerpf(0.82, 1.18,
		clampf((depth_y - BattleConfig.ROAD_FAR_Y) / (BattleConfig.ROAD_NEAR_Y - BattleConfig.ROAD_FAR_Y), 0.0, 1.0))


# ── 敌方空间编排：实现收在 BattleEnemySpaceDirector，薄委托保持白盒与敌人脚本接口不变 ──────────

## 现在允许几个近战敌人同时出手：同屏最多两个，强普攻也占这个池。
func attack_slot_limit() -> int:
	return _enemy_space.attack_slot_limit()


## 申请一个攻击名额。返回 true = 现在就可以出手。
func request_attack_slot(enemy) -> bool:
	return _enemy_space.request_attack_slot(enemy)


func release_attack_slot(enemy) -> void:
	_enemy_space.release_attack_slot(enemy)


## 击退多米诺碰撞薄委托（实现在 BattleEnemySpaceDirector）。
func resolve_domino_collision(enemy) -> void:
	_enemy_space.resolve_domino_collision(enemy)


## 敌人是否正握着近战攻击名额：只有持有者才允许把纵深换到米卡当前带。
func enemy_holds_attack_slot(enemy) -> bool:
	return _enemy_space.enemy_holds_attack_slot(enemy)


func try_begin_enemy_windup() -> bool:
	return _enemy_space.try_begin_enemy_windup()


func _tick_attack_slots(step: float) -> void:
	_enemy_space.tick_attack_slots(step)


## 贴身心智预算：每帧刷新谁是“当前允许近身的大体型敌人”。
func _tick_enemy_space(step: float) -> void:
	_enemy_space.tick_enemy_space(step)


func enemy_has_space(enemy) -> bool:
	return _enemy_space.enemy_has_space(enemy)


## 候场目标：左右画面边缘各排一列；rank 0 露在边缘，后面的往屏外排。
func enemy_queue_goal(enemy) -> Vector2:
	return _enemy_space.enemy_queue_goal(enemy)


## 近战敌人会往同一个点挤，做一次软分离，别叠在一起。
func _separate_enemies(step: float) -> void:
	_enemy_space.separate_enemies(step)


## 在场召唤物（不含米卡），按召唤顺序稳定排列。
func _active_summons() -> Array:
	return _enemy_space.active_summons()


func _nearest_enemy(from: Vector2) -> Node2D:
	return _enemy_space.nearest_enemy(from)


## ── 敌方能力事件：薄委托，逻辑全部在 EnemyAbilityDirector，信号接线保持原样 ──────────

func _on_enemy_fired(enemy, target_node, damage, aim_angle: float = 0.0) -> void:
	_abilities.on_enemy_fired(enemy, target_node, damage, aim_angle)


func _on_ability_used(enemy, ability: String) -> void:
	_abilities.on_ability_used(enemy, ability)


func _on_phase_changed(enemy, phase: Dictionary) -> void:
	_abilities.on_phase_changed(enemy, phase)
	if enemy != null and is_instance_valid(enemy) and String(enemy.enemy_key) == "boss99":
		sync_battle_music()


func _on_boss_life_lost(enemy, lives_left: int) -> void:
	_abilities.on_boss_life_lost(enemy, lives_left)
	_final_encounter.on_boss_life_lost(enemy, lives_left)


func _on_boss_revive_beat(enemy, stage: int) -> void:
	_abilities.on_boss_revive_beat(enemy, stage)


func _on_enemy_attack_vfx_requested(enemy, is_strong: bool, is_second: bool) -> void:
	_abilities.on_enemy_attack_vfx_requested(enemy, is_strong, is_second)


func _show_banner(text: String, color: Color) -> void:
	if _hud != null:
		_hud.show_banner(text, color)


func _show_pickup_toast(text: String, color: Color = Color("#f3c220")) -> void:
	if _hud != null and _hud.has_method("show_pickup_toast"):
		_hud.show_pickup_toast(text, color)


func _on_telegraph_started(enemy, kind, _target_position, direction: Vector2, duration: float) -> void:
	_abilities.on_telegraph_started(enemy, kind, _target_position, direction, duration)


## 世界空间警戒区朝向（强普攻预警也在用），实现移到 EnemyAbilityDirector。
func _warning_direction(enemy) -> Vector2:
	return _abilities.warning_direction(enemy)


func _on_unit_shield_changed(current: int, unit) -> void:
	_abilities.on_unit_shield_changed(current, unit)


func _on_enemy_shield_absorbed(enemy) -> void:
	_abilities.on_enemy_shield_absorbed(enemy)


func _on_enemy_shield_broken(enemy) -> void:
	_abilities.on_enemy_shield_broken(enemy)


## ── 投掷 / 蓄力 / 重击：实现收在 BattleProjectileDirector，薄委托保持输入接线与白盒接口不变 ──
func throw_skill() -> bool:
	return _projectiles.throw_skill()


func begin_charge_shot() -> bool:
	return _projectiles.begin_charge_shot()


func end_charge_shot() -> void:
	_projectiles.end_charge_shot()


func heavy_attack() -> bool:
	return _projectiles.heavy_attack()


## 敌方能力导演经 _host 契约调用本方法生成敌弹。
func _spawn_projectile(from: Vector2, targets: Array, damage: int, hostile: bool,
		direction: Vector2 = Vector2.ZERO, spec: Dictionary = {}) -> LuckyBattleProjectile:
	return _projectiles.spawn_projectile(from, targets, damage, hostile, direction, spec)


## 白盒测试（luck_test）直接调这两个命中回调，保留同名薄委托。
func _on_player_throw_hit(victim, dealt: int) -> void:
	_projectiles.on_player_throw_hit(victim, dealt)


func _on_projectile_impact(projectile, damage: int) -> void:
	_projectiles.on_projectile_impact(projectile, damage)


## 敌人死亡结算：薄委托，逻辑全部在 BattleEnemyDeathDirector（单位工厂信号接线保持原样）。
func _on_enemy_died(enemy) -> void:
	_enemy_death.on_enemy_died(enemy)
	_final_encounter.on_boss_died(enemy)


## 敌人落地（T5）：被挑空后自己掉下来是 small 档，被浮空追击砸下来是 medium 档。
func _on_enemy_landed(enemy, hard: bool) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	feedback(BattleConfig.FX_MEDIUM if hard else BattleConfig.FX_SMALL, enemy.position + Vector2(0.0, -6.0),
		Color(0.72, 0.80, 0.86, 0.85), "hit" if hard else "")


## Boss 强普攻起手与结算：实现收在 EnemyAbilityDirector，控制器保留同名薄委托。
func _on_strong_attack_started(enemy) -> void:
	_abilities.on_strong_attack_started(enemy)


func _on_strong_attack_resolved(enemy, dodged: bool) -> void:
	_abilities.on_strong_attack_resolved(enemy, dodged)


## ── 米卡/助战事件：薄委托，逻辑全部在 BattleHeroEventDirector，信号接线保持原样 ──────────

func _on_hero_knocked_down(hero) -> void:
	_hero_events.on_hero_knocked_down(hero)


func _on_hero_got_up(hero) -> void:
	_hero_events.on_hero_got_up(hero)


func _on_hero_graze_dodged(hero) -> void:
	_hero_events.on_hero_graze_dodged(hero)


func _on_hero_counter_strike_landed(target_node, damage: int) -> void:
	_hero_events.on_hero_counter_strike_landed(target_node, damage)


func _on_hero_air_dive_landed(hero) -> void:
	_hero_events.on_hero_air_dive_landed(hero)


func _on_hero_stance_surge_landed(target_node, damage: int, flush: bool) -> void:
	_hero_events.on_hero_stance_surge_landed(target_node, damage, flush)


func _on_hero_lucky_six_triggered(target_node, die_face: int, bonus_damage: int) -> void:
	_hero_events.on_hero_lucky_six_triggered(target_node, die_face, bonus_damage)


func _on_hero_died(hero) -> void:
	_hero_events.on_hero_died(hero)


func _on_hero_healed(hero, target_node) -> void:
	_hero_events.on_hero_healed(hero, target_node)


func _on_hero_stance_changed(hero, stance: String) -> void:
	_hero_events.on_hero_stance_changed(hero, stance)


func _on_hero_dashed(hero) -> void:
	_hero_events.on_hero_dashed(hero)


func _on_hero_charge_fired(hero) -> void:
	_hero_events.on_hero_charge_fired(hero)


func _on_hero_landed(hero) -> void:
	_hero_events.on_hero_landed(hero)


func _on_hero_hit_landed(target_node, _damage: int, hero) -> void:
	_hero_events.on_hero_hit_landed(target_node, _damage, hero)


func _on_hero_attack_started(hero, move_id: String) -> void:
	_hero_events.on_hero_attack_started(hero, move_id)


func _on_hero_attack_sub_hit_started(hero, move_id: String, hit_index: int) -> void:
	_hero_events.on_hero_attack_sub_hit_started(hero, move_id, hit_index)


func _on_hero_follow_started(hero, target) -> void:
	_hero_events.on_hero_follow_started(hero, target)


## 白盒测试保留同名入口；实现移到 BattleHeroEventDirector。
func _tick_hero_vfx_trails(step: float) -> void:
	_hero_events.tick_vfx_trails(step)


func _on_hero_critical_hit(target_node, _damage: int) -> void:
	_hero_events.on_hero_critical_hit(target_node, _damage)


## 连击窗口计时（T4）。归零就断连击。
func _tick_combo(step: float) -> void:
	_luck_facade.tick(step)


func _add_combo(amount: int) -> void:
	_luck_facade.add_combo(amount)


## 波末幸运结算（决策 D6 的公式，一个字没改）。
func _calc_luck() -> int:
	return _luck_facade.calc()


## 当前持有的幸运印章数（跨波保留）。
func stamp_count() -> int:
	return _luck_facade.stamps


## 波末印章面板消费入口：返回 false 表示余额不足，UI 不得改骰面。
func spend_stamps(cost: int) -> bool:
	return _luck_facade.spend(cost)


func grant_bonus_stamp() -> bool:
	return _luck_facade.grant_bonus_stamp()


## 测试/UI 只读快照，避免外部直接改状态。
func stamp_state() -> Dictionary:
	return _luck_facade.stamp_state()


## 获得印章时只给短促盖章 + 音效，不弹大窗打断战斗。
func _on_stamp_awarded(label: String) -> void:
	_luck_facade.on_stamp_awarded(label)


## 幸运拆解：商店面板要把这行明细打出来（T4 §4，"整个机制的命门"）。
func luck_breakdown() -> Dictionary:
	return _luck_facade.breakdown()


## 幸运 → 骰子数：0-33 掷 3 个，34-66 掷 4 个，67-100 掷 5 个。
static func dice_count_for_luck(luck: int) -> int:
	return LuckType.dice_count_for_luck(luck)


## 优势骰（决策 D6）：多于 3 颗时降序排，前 3 颗进结算，剩下的画成金色。
## dice_v2.evaluate() 的规则一个字不改 —— 它只认 3 个数。
static func order_roll(faces: Array) -> Array:
	return LuckType.order_roll(faces)


## HUD 状态推送：薄委托，逻辑全部在 BattleHudDirector（白盒测试接口不变）。
func _update_hud() -> void:
	_hud_director.refresh()


func _refresh_trait_label() -> void:
	_traits.refresh_trait_label()


func _all_heroes_dead() -> bool:
	return _wave_flow.all_heroes_dead()


func _finish(won: bool) -> void:
	_wave_flow.finish(won)


func _cycle_speed() -> void:
	_debug_panel.cycle_speed()


## 换关卡 → 换第三波的小 boss（docs/025）。
func _cycle_level() -> void:
	_debug_panel.cycle_level()


func _refresh_level_button() -> void:
	_debug_panel.refresh_level_button()


func _log_event(text: String, color: Color) -> void:
	_debug_panel.log_event(text, color)


# ── 打击感（docs/025 §3.4）────────────────────────────────
# 命中停顿 / 震屏 / 伤害数字 / 白闪 / 受击挤压全部收在 BattleFeedback；
# 控制器只保留高频入口与测试读数的薄委托。

func hit_stop_left() -> float:
	return _feedback.hit_stop_left


func hit_stop_id() -> int:
	return _feedback.hit_stop_id


func add_trauma(amount: float) -> void:
	_feedback.add_trauma(amount)


func trigger_hit_flash(is_crit: bool = false) -> bool:
	return _feedback.trigger_hit_flash(is_crit)


func hit_flash_overlay() -> ColorRect:
	return _feedback.hit_flash_overlay()


func hit_flash_count() -> int:
	return _feedback.flash_count


func _exit_tree() -> void:
	_feedback.cleanup_hit_flash()


## 一次事件的全部反馈：从一个入口发一整包，别东拼西凑（skill workflow 第 2 步）。
func feedback(bundle: Dictionary, at: Vector2, color: Color, sfx_name: String = "") -> void:
	_feedback.feedback(bundle, at, color, sfx_name)


func _sfx(sfx_name: String) -> void:
	_feedback.sfx(sfx_name)


func _music(kind: String) -> void:
	if music.is_valid():
		music.call(kind)


func sync_battle_music() -> void:
	_music(resolve_current_music_kind())


## 按当前关卡、波次与第 10 关三幕决战阶段计算应播放的主题配乐 key（实现收在 BattleWaveFlow）。
func resolve_current_music_kind() -> String:
	return _wave_flow.resolve_current_music_kind()


static func music_kind_for_level(level_index: int) -> String:
	return WaveFlowType.music_kind_for_level(level_index)


static func music_kind_for_scene(target_scene_id: String) -> String:
	return WaveFlowType.music_kind_for_scene(target_scene_id)
