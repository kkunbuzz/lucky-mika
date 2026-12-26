class_name LuckyBattleActor
extends Control
const HitDownType = preload("res://scripts/battle_actor_hit_down.gd")
const ChromeType = preload("res://scripts/battle_actor_chrome.gd")
const PlaybackType = preload("res://scripts/battle_actor_playback.gd")
const SheetTableType = preload("res://scripts/battle_actor_sheet_table.gd")
const EnemyRigType = preload("res://scripts/battle_enemy_rig.gd")
const OUTLINE_RIM_SHADER = preload("res://shaders/actor_outline_rim.gdshader")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

## 原生 256px 升级敌人清单：渲染时自动按 1.0x 原生像素密度对齐米卡，不吃旧 128px 的 1.48x/1.25x 暴力拉伸。
const NATIVE_256_RENDER_UNITS := {
	"enemy_scout": true,
	"enemy_worker": true,
	"enemy_guard": true,
	"enemy_gunner": true,
	"enemy_mortar": true,
	"boss_lilliput_spider": true,
	"boss_v3_crystal": true,
	"boss_v3_foreman": true,
	"boss_v3_poplar": true,
	"boss_v3_surgeon": true,
}

const FRAME_SIZE := 160
const ENEMY_ACTION_LAYOUTS_PATH := "res://assets/art/cast/enemy_action_layouts.json"
const ENEMY_REQUIRED_ANIMATIONS := ["idle", "walk", "attack", "hurt", "down"]
const CELL_SIZES := {
	"mika": 256,
	"shark": 160,
	"dog": 160,
	"cat": 160,
	"enemy_worker": 256,
	"enemy_gunner": 256,
	"enemy_guard": 256,
	"enemy_scout": 256,
	"enemy_mortar": 256,
	"boss": 256,
	"boss_elite": 256,
	"boss_tv": 256,
	"boss_police": 256,
	"boss_doctor": 256,
	"boss_military": 256,
	"boss_v3_foreman": 256,
	"boss_v3_poplar": 256,
	"boss_v3_surgeon": 256,
	"boss_v3_crystal": 256,
	"boss_lilliput_spider": 256,
	"boss99": 320,
	"boss99_p1": 320,
	"boss99_p2": 320,
}
const SHEET_PATHS := {
	"mika": "res://assets/art/cast/mika_sheet_256.png",
	"shark": "res://assets/art/cast/shark_sheet_v3.png",
	"dog": "res://assets/art/cast/dog_sheet_v3.png",
	"cat": "res://assets/art/cast/cat_sheet_v3.png",
	"enemy_worker": "res://assets/art/cast/enemy_worker_sheet.png",
	"enemy_gunner": "res://assets/art/cast/enemy_gunner_sheet.png",
	"enemy_guard": "res://assets/art/cast/enemy_guard_sheet.png",
	"enemy_scout": "res://assets/art/cast/enemy_scout_sheet.png",
	"enemy_mortar": "res://assets/art/cast/enemy_mortar_sheet.png",
	"boss": "res://assets/art/cast/boss_sheet.png",
	"boss_elite": "res://assets/art/cast/boss_elite_sheet.png",
	"boss_tv": "res://assets/art/cast/boss_tv_sheet.png",
	"boss_police": "res://assets/art/cast/boss_police_sheet.png",
	"boss_doctor": "res://assets/art/cast/boss_doctor_sheet.png",
	"boss_military": "res://assets/art/cast/boss_military_sheet.png",
	"boss_v3_foreman": "res://assets/art/cast/boss_v3_foreman_sheet.png",
	"boss_v3_poplar": "res://assets/art/cast/boss_v3_poplar_sheet.png",
	"boss_v3_surgeon": "res://assets/art/cast/boss_v3_surgeon_sheet.png",
	"boss_v3_crystal": "res://assets/art/cast/boss_v3_crystal_sheet.png",
	"boss_lilliput_spider": "res://assets/art/cast/boss_lilliput_spider_sheet.png",
	"boss99": "res://assets/art/cast/boss99_sheet.png",
	"boss99_p1": "res://assets/art/cast/boss99_p1_sheet.png",
	"boss99_p2": "res://assets/art/cast/boss99_p2_sheet.png",
}
## 美术还没出来的角色先用 boss 占位条带，保证原型跑得起来。
const SHEET_FALLBACK := "boss"
const PLACEHOLDER_MODULATE := Color(0.68, 0.76, 0.88, 0.82)
## 新版小 boss 与 256px 升级敌人全部统一为朝右（east / south-east）绘制。
const BASE_ART_FACES_RIGHT := {
	"boss_v3_foreman": true,
	"boss_v3_poplar": true,
	"boss_v3_surgeon": true,
	"boss_v3_crystal": true,
	"boss_lilliput_spider": true,
	"boss99_p1": true,
	"boss99_p2": true,
}

## 米卡新总条带使用 45 格布局；独立动作缺图时才回退到这里。
const MIKA_BASE_LAYOUT := {
	"idle": {"start": 0, "frames": 7, "speed": 8.0, "loop": true},
	"walk": {"start": 7, "frames": 8, "speed": 10.0, "loop": true},
	"attack": {"start": 15, "frames": 8, "speed": 10.0, "loop": false},
	"hurt": {"start": 23, "frames": 6, "speed": 10.0, "loop": false},
	"down": {"start": 29, "frames": 7, "speed": 8.0, "loop": false},
	"cast": {"start": 36, "frames": 9, "speed": 12.0, "loop": false},
}

## 独立动作条带（可选）：文件存在才加载，不存在继续用 24 帧总条带的对应槽。
## 键名就是招式 id / 动作键，方便 battle_ally 直接用当前招式驱动表现。
const ACTION_STRIP_PATHS := {
	"mika_attack_1": "res://assets/art/cast/mika_attack_1.png",
	"mika_attack_1_se": "res://assets/art/cast/mika_attack_1_se.png",
	"mika_attack_1_sw": "res://assets/art/cast/mika_attack_1_sw.png",
	"mika_attack_2": "res://assets/art/cast/mika_attack_2.png",
	"mika_attack_2_se": "res://assets/art/cast/mika_attack_2_se.png",
	"mika_attack_2_sw": "res://assets/art/cast/mika_attack_2_sw.png",
	"mika_attack_3": "res://assets/art/cast/mika_attack_3.png",
	"mika_attack_3_se": "res://assets/art/cast/mika_attack_3_se.png",
	"mika_attack_3_sw": "res://assets/art/cast/mika_attack_3_sw.png",
	"mika_fireball_se": "res://assets/art/cast/mika_fireball_se.png",
	"mika_fireball_sw": "res://assets/art/cast/mika_fireball_sw.png",
	"mika_swoop_kick": "res://assets/art/cast/mika_swoop_kick.png",
	"mika_swoop_kick_se": "res://assets/art/cast/mika_swoop_kick_se.png",
	"mika_swoop_kick_sw": "res://assets/art/cast/mika_swoop_kick_sw.png",
	"mika_cross_punch_b": "res://assets/art/cast/mika_cross_punch_b.png",
	"mika_cross_punch_b_e": "res://assets/art/cast/mika_cross_punch_b_e.png",
	"mika_cross_punch_b_w": "res://assets/art/cast/mika_cross_punch_b_w.png",
	"mika_high_kick": "res://assets/art/cast/mika_high_kick.png",
	"mika_high_kick_e": "res://assets/art/cast/mika_high_kick_e.png",
	"mika_high_kick_w": "res://assets/art/cast/mika_high_kick_w.png",
	"mika_roundhouse_kick": "res://assets/art/cast/mika_roundhouse_kick.png",
	"mika_roundhouse_kick_e": "res://assets/art/cast/mika_roundhouse_kick_e.png",
	"mika_roundhouse_kick_w": "res://assets/art/cast/mika_roundhouse_kick_w.png",
	"mika_surprise_uppercut": "res://assets/art/cast/mika_surprise_uppercut.png",
	"mika_surprise_uppercut_e": "res://assets/art/cast/mika_surprise_uppercut_e.png",
	"mika_surprise_uppercut_w": "res://assets/art/cast/mika_surprise_uppercut_w.png",
	"mika_heavy_se": "res://assets/art/cast/mika_heavy_se.png",
	"mika_heavy_sw": "res://assets/art/cast/mika_heavy_sw.png",
	"mika_aerial": "res://assets/art/cast/mika_aerial.png",
	"mika_aerial_se": "res://assets/art/cast/mika_aerial_se.png",
	"mika_aerial_sw": "res://assets/art/cast/mika_aerial_sw.png",
	"mika_dash_slash": "res://assets/art/cast/mika_dash_slash.png",
	"mika_dash_slash_se": "res://assets/art/cast/mika_dash_slash_se.png",
	"mika_dash_slash_sw": "res://assets/art/cast/mika_dash_slash_sw.png",
	"mika_idle_se": "res://assets/art/cast/mika_idle_se.png",
	"mika_idle_sw": "res://assets/art/cast/mika_idle_sw.png",
	"mika_walk_se": "res://assets/art/cast/mika_walk_se.png",
	"mika_walk_sw": "res://assets/art/cast/mika_walk_sw.png",
	"mika_jump": "res://assets/art/cast/mika_jump.png",
	"mika_jump_se": "res://assets/art/cast/mika_jump_se.png",
	"mika_jump_sw": "res://assets/art/cast/mika_jump_sw.png",
	"mika_roll": "res://assets/art/cast/mika_roll.png",
	"mika_roll_se": "res://assets/art/cast/mika_roll_se.png",
	"mika_roll_sw": "res://assets/art/cast/mika_roll_sw.png",
	"mika_hurt": "res://assets/art/cast/mika_hurt.png",
	"mika_hurt_se": "res://assets/art/cast/mika_hurt_se.png",
	"mika_hurt_sw": "res://assets/art/cast/mika_hurt_sw.png",
	"mika_knockdown": "res://assets/art/cast/mika_knockdown.png",
	"mika_getup": "res://assets/art/cast/mika_getup.png",
	"mika_getup_se": "res://assets/art/cast/mika_getup_se.png",
	"mika_getup_sw": "res://assets/art/cast/mika_getup_sw.png",
	"enemy_scout_knockback": "res://assets/art/cast/enemy_scout_knockback.png",
	"enemy_worker_knockback": "res://assets/art/cast/enemy_worker_knockback.png",
	"enemy_guard_knockback": "res://assets/art/cast/enemy_guard_knockback.png",
	"enemy_mortar_knockback": "res://assets/art/cast/enemy_mortar_knockback.png",
	"enemy_gunner_knockback": "res://assets/art/cast/enemy_gunner_knockback.png",
	"boss_tv_knockback": "res://assets/art/cast/boss_tv_knockback.png",
	"boss_military_knockback": "res://assets/art/cast/boss_military_knockback.png",
	"boss_police_knockback": "res://assets/art/cast/boss_police_knockback.png",
	"boss_elite_knockback": "res://assets/art/cast/boss_elite_knockback.png",
	# ── 杂兵第二普攻（selected_characters-4，gunner 缺图不登记）──
	"enemy_scout_attack_2": "res://assets/art/cast/enemy_scout_attack_2.png",
	"enemy_worker_attack_2": "res://assets/art/cast/enemy_worker_attack_2.png",
	"enemy_guard_attack_2": "res://assets/art/cast/enemy_guard_attack_2.png",
	"enemy_mortar_attack_2": "res://assets/art/cast/enemy_mortar_attack_2.png",
	# ── v3 小 boss：第二普攻 / 重击 / 击退 ──
	"boss_v3_foreman_attack_2": "res://assets/art/cast/boss_v3_foreman_attack_2.png",
	"boss_v3_foreman_heavy": "res://assets/art/cast/boss_v3_foreman_heavy.png",
	"boss_v3_foreman_push": "res://assets/art/cast/boss_v3_foreman_push.png",
	"boss_v3_crystal_attack_2": "res://assets/art/cast/boss_v3_crystal_attack_2.png",
	"boss_v3_crystal_heavy": "res://assets/art/cast/boss_v3_crystal_heavy.png",
	"boss_v3_crystal_push": "res://assets/art/cast/boss_v3_crystal_push.png",
	"boss_v3_surgeon_attack_2": "res://assets/art/cast/boss_v3_surgeon_attack_2.png",
	"boss_v3_surgeon_heavy": "res://assets/art/cast/boss_v3_surgeon_heavy.png",
	"boss_v3_surgeon_push": "res://assets/art/cast/boss_v3_surgeon_push.png",
	"boss_v3_poplar_attack_2": "res://assets/art/cast/boss_v3_poplar_attack_2.png",
	"boss_v3_poplar_heavy": "res://assets/art/cast/boss_v3_poplar_heavy.png",
	"boss_v3_poplar_push": "res://assets/art/cast/boss_v3_poplar_push.png",
	# ── 蛛卫 84：A2 / 重击 / 击退 ──
	"boss_lilliput_spider_attack_2": "res://assets/art/cast/boss_lilliput_spider_attack_2.png",
	"boss_lilliput_spider_heavy": "res://assets/art/cast/boss_lilliput_spider_heavy.png",
	"boss_lilliput_spider_push": "res://assets/art/cast/boss_lilliput_spider_push.png",
	# ── 99 号双形态：第二普攻 / 重击（B 形态为 A3）/ 击退 ──
	"boss99_p1_attack_2": "res://assets/art/cast/boss99_p1_attack_2.png",
	"boss99_p1_heavy": "res://assets/art/cast/boss99_p1_heavy.png",
	"boss99_p1_push": "res://assets/art/cast/boss99_p1_push.png",
	"boss99_p2_attack_2": "res://assets/art/cast/boss99_p2_attack_2.png",
	"boss99_p2_heavy": "res://assets/art/cast/boss99_p2_heavy.png",
	"boss99_p2_push": "res://assets/art/cast/boss99_p2_push.png",
}
const ACTION_STRIP_SPEEDS := {
	"mika_idle_se": 8.0,
	"mika_idle_sw": 8.0,
	"mika_fireball_se": 18.0,
	"mika_fireball_sw": 18.0,
	"mika_heavy_se": 20.0,
	"mika_heavy_sw": 20.0,
	"mika_walk_se": 10.0,
	"mika_walk_sw": 10.0,
	"mika_jump_se": 20.0,
	"mika_jump_sw": 20.0,
	"mika_roll_se": 25.0,
	"mika_roll_sw": 25.0,
	"mika_hurt_se": 12.0,
	"mika_hurt_sw": 12.0,
	"mika_getup_se": 8.0,
	"mika_getup_sw": 8.0,
	"mika_knockdown": 12.6,
	"enemy_scout_knockback": 10.0,
	"enemy_worker_knockback": 10.0,
	"enemy_guard_knockback": 10.0,
	"enemy_mortar_knockback": 10.0,
	"enemy_gunner_knockback": 10.0,
	# 四套小 boss 击飞条带都含「落下 -> 爬起」，10fps 下 7~8 帧约 0.7~0.8s，
	# 和 460 初速的挑空滞空（约 0.6s）对得上，落地后还剩 2 帧起身。
	"boss_tv_knockback": 10.0,
	"boss_military_knockback": 10.0,
	"boss_police_knockback": 10.0,
	"boss_elite_knockback": 10.0,
	# 杂兵 attack_2 与主条带 attack 同速（20fps）。
	"enemy_scout_attack_2": 20.0,
	"enemy_worker_attack_2": 20.0,
	"enemy_guard_attack_2": 20.0,
	"enemy_mortar_attack_2": 20.0,
	# Boss 第二普攻 14fps；重击/击退 12fps，配合 0.72s 强前摇读招。
	"boss_v3_foreman_attack_2": 14.0,
	"boss_v3_crystal_attack_2": 14.0,
	"boss_v3_surgeon_attack_2": 14.0,
	"boss_v3_poplar_attack_2": 14.0,
	"boss_lilliput_spider_attack_2": 14.0,
	"boss99_p1_attack_2": 14.0,
	"boss99_p2_attack_2": 14.0,
	"boss_v3_foreman_heavy": 12.0,
	"boss_v3_foreman_push": 12.0,
	"boss_v3_crystal_heavy": 12.0,
	"boss_v3_crystal_push": 12.0,
	"boss_v3_surgeon_heavy": 12.0,
	"boss_v3_surgeon_push": 12.0,
	"boss_v3_poplar_heavy": 12.0,
	"boss_v3_poplar_push": 12.0,
	"boss_lilliput_spider_heavy": 12.0,
	"boss_lilliput_spider_push": 12.0,
	"boss99_p1_heavy": 12.0,
	"boss99_p1_push": 12.0,
	"boss99_p2_heavy": 12.0,
	"boss99_p2_push": 12.0,
}
const ACTION_STRIP_LOOPS := ["mika_idle_se", "mika_idle_sw", "mika_walk_se", "mika_walk_sw"]
## 超高帧密度的独立条带隔帧采样（保持播放时长不变，把有效帧率压回 20~32fps 区间，避免高速糊影）。
const ACTION_FRAME_STRIDES := {
	"mika_aerial_se": 2,
	"mika_aerial_sw": 2,
	"mika_dash_slash_se": 2,
	"mika_dash_slash_sw": 2,
}
## 当前没有玩家招式视觉别名；冲刺斩继续使用原来的 mika_dash_slash 条带。
const MOVE_VISUAL_ALIASES := {}
## 没有方向后缀的动作按这张表处理；倒地 GIF 是西南视角。
const ACTION_ART_FACES_RIGHT := {
	"mika_knockdown": false,
}

var sprite: AnimatedSprite2D
var name_label: Label
var hp_bar: ProgressBar
var unit_key := ""
## 当前角色的单帧格尺寸（docs/017 §4）。战场布局据此摆位。
var unit_cell_size := FRAME_SIZE
var facing_right := true
var _attack_tween: Tween
var _hit_tween: Tween
var _base_sprite_x := 0.0
var _cell_size := FRAME_SIZE
var _visual_scale := 1.0
## 脚下身份条（名字 + 血条）是否可见；普通杂兵默认关闭，受击/锁定/精英时再开。
var _identity_visible := true
var _is_enemy := false
var _hide_name_visual := false
var _hp_bar_compact := false
var _hp_bar_forced_visible := false
var _outline_material: ShaderMaterial = null
## 角色的美术自带缩放（鲨鲨 1.25 等），透视缩放要乘在它上面。
var _base_visual_scale := 1.0
## 原生 256px 升级单位的像素密度补偿倍率，保证同屏 1:1 对齐米卡而不破坏 _base_visual_scale 契约。
var _render_density_scale := 1.0
var _enemy_rig: Node2D = null
var _telegraph_star: Node2D = null
var _telegraph_tween: Tween = null
## 独立动作条带路径；测试可覆盖成 user:// 临时图，默认只认项目里的约定文件。
var action_strip_paths: Dictionary = ACTION_STRIP_PATHS.duplicate()
## 已成功注入的独立动画名 -> true。与总条带的 idle/walk/... 槽分开记账。
var _independent_actions := {}
## 正在播放的一次性独立动作。空串表示没有独立动作占用精灵。
var _active_action: StringName = &""
## 独立动作结束后要回到的走位状态和具体条带（由 play_walk / play_idle 更新）。
var _desired_locomotion: StringName = &"idle"
## 姿态锁：为 true 时动作播完就停在最后一帧，不回走位。
## 浮空且没有专属击飞条带的小 boss 用它 —— 空中走路是穿帮。
var _pose_locked := false
var _desired_animation: StringName = &"idle"
var _sheet_key := ""
## 最近一次请求的条带键；占位回退时它与 _sheet_key 不同（如 boss99_p1 回退成 boss）。
var _requested_sheet_key := ""
var _visual_is_placeholder := false
var _placeholder_warned: Dictionary = {}
var _uses_enemy_action_layout := false
var _base_art_faces_right := true
var _enemy_layouts_cache: Dictionary = {}

## 动作表与帧表构建收在 BattleActorSheetTable（帧表/独立条带/贴图加载）。
var _sheet_table := SheetTableType.new()


## 动画播放调度收在 BattleActorPlayback（方向条带选择/翻转/一次性动作/走位状态/挥击补间）。
var _playback := PlaybackType.new()


## 血盾表现收在 BattleActorChrome（身份条显隐/血量配色/名牌血条排版/透视缩放）。
var _chrome := ChromeType.new()


## 受击与倒地表现收在 BattleActorHitDown（受击条带/红闪/死亡下沉淡出/击倒/起身）。
var _hit_down := HitDownType.new()


func _init() -> void:
	_sheet_table.initialize(self)
	_playback.initialize(self)
	_chrome.initialize(self)
	_hit_down.initialize(self)


func _ready() -> void:
	custom_minimum_size = Vector2(136, 208)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout_nodes)
	_build_nodes()


func _build_nodes() -> void:
	sprite = AnimatedSprite2D.new()
	sprite.centered = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)

	name_label = Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	# F.2-1：2x 超采样字形（25px * 0.5 = 12.5px 局部字号、6px * 0.5 = 3px 描边），避免在 field.scale=2.25 下糊成色块。
	name_label.scale = Vector2(0.5, 0.5)
	name_label.add_theme_font_size_override("font_size", 25)
	name_label.add_theme_color_override("font_color", Color("#FFF9EA"))
	name_label.add_theme_constant_override("outline_size", 6)
	name_label.add_theme_color_override("font_outline_color", Color("#0D0C0E"))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(name_label)

	hp_bar = ProgressBar.new()
	hp_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.025, 0.04, 0.95)
	bg.border_color = Color(0.12, 0.22, 0.28, 1.0)
	bg.set_border_width_all(1)
	hp_bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.32, 1.0, 0.6, 1.0)
	hp_bar.add_theme_stylebox_override("fill", fill)
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hp_bar)
	sprite.animation_finished.connect(_on_animation_finished)


## ── 血盾表现：薄委托，逻辑全部在 BattleActorChrome，白盒测试直读的字段留在宿主 ──────────
func _apply_chrome() -> void:
	_chrome.apply_chrome()


func configure(key: String, display_name: String, is_enemy: bool = false, visual_scale: float = 1.0, show_hp: bool = false) -> void:
	unit_key = key
	_is_enemy = is_enemy
	_hide_name_visual = is_enemy or key == "mika"
	_hp_bar_compact = is_enemy or key == "mika"
	_hp_bar_forced_visible = false
	facing_right = not is_enemy
	name_label.text = display_name
	name_label.modulate = Color(1.0, 1.0, 1.0, 0.0) if _hide_name_visual else Color.WHITE
	_identity_visible = show_hp
	name_label.visible = _identity_visible
	hp_bar.visible = _identity_visible
	hp_bar.modulate = Color.WHITE
	_apply_hp_bar_chrome_style()
	sprite.scale = Vector2(visual_scale, visual_scale)
	sprite.flip_h = is_enemy
	_visual_scale = visual_scale
	_base_visual_scale = visual_scale
	_render_density_scale = (1.0 / maxf(1.0, visual_scale)) if NATIVE_256_RENDER_UNITS.has(key) else 1.0
	sprite.scale = Vector2(visual_scale * _render_density_scale, visual_scale * _render_density_scale)
	_apply_sheet(key)
	_sync_enemy_rig(key)
	_ensure_outline_material()
	_layout_nodes()


func _sync_enemy_rig(key: String) -> void:
	if _enemy_rig != null and is_instance_valid(_enemy_rig):
		_enemy_rig.queue_free()
		_enemy_rig = null
	if sprite == null:
		return
	if EnemyRigType.supports_unit(key):
		var rig := EnemyRigType.new()
		rig.name = "BattleEnemyRig2D"
		sprite.add_child(rig)
		if rig.setup(key, sprite):
			_enemy_rig = rig
			# 若底层兼容格为 160px 而部件图为 256px，向上补齐半格差值使脚底基线精确对齐。
			rig.position = Vector2(0.0, float(_cell_size - 256) * 0.5)
			# 隐藏底层旧条带纹理，让 256px 部件动画继承 sprite 的缩放、位移、白闪与动画状态名。
			sprite.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
			return
		rig.queue_free()
	sprite.self_modulate = Color.WHITE


func has_enemy_rig() -> bool:
	return _enemy_rig != null and is_instance_valid(_enemy_rig)


static func rim_color_for_level(level_index: int) -> Color:
	if level_index == 8:
		return Color("#9EB8D4")
	if level_index == 9:
		return Color("#A8BED6")
	return Color("#D4FAF0")


static func rim_strength_for_level(level_index: int) -> float:
	if level_index == 8 or level_index == 9:
		return 0.22
	return 0.15


func _ensure_outline_material() -> void:
	if sprite == null:
		return
	if _outline_material == null:
		_outline_material = ShaderMaterial.new()
		_outline_material.shader = OUTLINE_RIM_SHADER
	set_outline_rim(SettingsType.actor_outline(), rim_color_for_level(1), rim_strength_for_level(1))


## F1 角色外描边 + 场景轮廓光：仅作用到精灵本体（含部件动画），绝不挂到血条与名牌。
func set_outline_rim(enabled: bool, rim_color: Color = Color("#D4FAF0"), rim_strength: float = 0.32) -> void:
	if sprite == null:
		return
	if _outline_material == null:
		_outline_material = ShaderMaterial.new()
		_outline_material.shader = OUTLINE_RIM_SHADER
	_outline_material.set_shader_parameter("enabled", enabled)
	_outline_material.set_shader_parameter("rim_color", rim_color)
	_outline_material.set_shader_parameter("rim_strength", rim_strength)
	var mat: Material = _outline_material if enabled else null
	if _enemy_rig != null and is_instance_valid(_enemy_rig) and _enemy_rig.has_method("apply_sprite_material"):
		sprite.material = null
		_enemy_rig.apply_sprite_material(mat)
	else:
		sprite.material = mat


## 攻击前摇警示闪星（红/金高对比十字星）：统一提升全敌方攻防读招清晰度。
func play_telegraph_flash(duration: float = 0.28, is_strong: bool = false) -> void:
	if _enemy_rig != null and is_instance_valid(_enemy_rig) and _enemy_rig.has_method("trigger_telegraph_flash"):
		_enemy_rig.trigger_telegraph_flash(duration)
		return
	if sprite == null or not is_instance_valid(sprite):
		return
	if _telegraph_star == null or not is_instance_valid(_telegraph_star):
		_telegraph_star = Node2D.new()
		_telegraph_star.name = "TelegraphFlashStar"
		_telegraph_star.z_index = 8
		var outer := Polygon2D.new()
		outer.polygon = PackedVector2Array([
			Vector2(0.0, -24.0), Vector2(5.0, -5.0),
			Vector2(24.0, 0.0), Vector2(5.0, 5.0),
			Vector2(0.0, 24.0), Vector2(-5.0, 5.0),
			Vector2(-24.0, 0.0), Vector2(-5.0, -5.0),
		])
		outer.name = "Outer"
		_telegraph_star.add_child(outer)
		var inner := Polygon2D.new()
		inner.polygon = PackedVector2Array([
			Vector2(0.0, -11.0), Vector2(3.0, -3.0),
			Vector2(11.0, 0.0), Vector2(3.0, 3.0),
			Vector2(0.0, 11.0), Vector2(-3.0, 3.0),
			Vector2(-11.0, 0.0), Vector2(-3.0, -3.0),
		])
		inner.color = Color("#FFF9EA", 1.0)
		_telegraph_star.add_child(inner)
		sprite.add_child(_telegraph_star)
	var outer_poly := _telegraph_star.get_node_or_null("Outer") as Polygon2D
	if outer_poly != null:
		outer_poly.color = Color("#F3C220", 0.96) if is_strong else Color("#FF4D6D", 0.90)
	var dir_x: float = 1.0 if facing_right else -1.0
	_telegraph_star.position = Vector2(dir_x * 22.0, -float(_cell_size) * 0.16)
	_telegraph_star.visible = true
	_telegraph_star.scale = Vector2(0.35, 0.35)
	_telegraph_star.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if _telegraph_tween != null and _telegraph_tween.is_valid():
		_telegraph_tween.kill()
	var peak_s: float = 1.35 if is_strong else 1.0
	_telegraph_tween = create_tween()
	_telegraph_tween.tween_property(_telegraph_star, "scale", Vector2(peak_s, peak_s), duration * 0.45) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_telegraph_tween.parallel().tween_property(_telegraph_star, "rotation", 0.85, duration)
	_telegraph_tween.tween_property(_telegraph_star, "modulate:a", 0.0, duration * 0.55)
	_telegraph_tween.tween_callback(func() -> void:
		if _telegraph_star != null and is_instance_valid(_telegraph_star):
			_telegraph_star.visible = false
	)


func set_identity_chrome_visible(value: bool) -> void:
	_chrome.set_identity_chrome_visible(value)


## 仅控制脚底血条显隐与透明度（米卡受击短暂露出用，不显示脚下名字）。
func set_hp_only_visible(value: bool, alpha: float = 1.0) -> void:
	_hp_bar_forced_visible = value
	if hp_bar != null:
		hp_bar.visible = value
		hp_bar.modulate = Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0))


func _apply_hp_bar_chrome_style() -> void:
	if hp_bar == null:
		return
	var bg: StyleBoxFlat = hp_bar.get_theme_stylebox("background") as StyleBoxFlat
	if bg != null:
		if _hp_bar_compact:
			bg.bg_color = Color(0.04, 0.05, 0.07, 0.82)
			bg.border_color = Color(0.02, 0.02, 0.04, 0.94)
			bg.set_border_width_all(1)
			bg.set_corner_radius_all(2)
		else:
			bg.bg_color = Color(0.03, 0.04, 0.06, 0.88)
			bg.border_color = Color(0.02, 0.03, 0.05, 0.95)
			bg.set_border_width_all(1)
			bg.set_corner_radius_all(2)
	var fill: StyleBoxFlat = hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill != null:
		fill.set_corner_radius_all(2)


## ── 动作表与帧表：薄委托，逻辑全部在 BattleActorSheetTable，白盒测试接口不变 ──────────
func _resolve_sheet(key: String) -> Dictionary:
	return _sheet_table.resolve_sheet(key)


func _apply_sheet(key: String, resume_animation: StringName = &"", keep_action: StringName = &"") -> void:
	_sheet_table.apply_sheet(key, resume_animation, keep_action)


func _enemy_action_layout(key: String) -> Dictionary:
	return _sheet_table.enemy_action_layout(key)


func _enemy_layout_is_valid(layout: Dictionary, texture: Texture2D, frame_size: int) -> bool:
	return _sheet_table.enemy_layout_is_valid(layout, texture, frame_size)


func _add_enemy_layout_animations(frames: SpriteFrames, texture: Texture2D, frame_size: int, layout: Dictionary) -> void:
	_sheet_table.add_enemy_layout_animations(frames, texture, frame_size, layout)


func _add_mika_base_animations(frames: SpriteFrames, texture: Texture2D, frame_size: int) -> void:
	_sheet_table.add_mika_base_animations(frames, texture, frame_size)


func _add_independent_actions(frames: SpriteFrames, key: String, frame_size: int) -> void:
	_sheet_table.add_independent_actions(frames, key, frame_size)


func _resource_available(path: String) -> bool:
	return _sheet_table.resource_available(path)


func _load_texture(path: String) -> Texture2D:
	return _sheet_table.load_texture(path)


func set_action_strip_paths(overrides: Dictionary) -> void:
	_sheet_table.set_action_strip_paths(overrides)


func has_independent_action(action: StringName) -> bool:
	return _sheet_table.has_independent_action(action)


func action_frame_count(action: StringName) -> int:
	return _sheet_table.action_frame_count(action)


func is_placeholder_visual() -> bool:
	return _sheet_table.is_placeholder_visual()


func set_sheet(key: String) -> void:
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	modulate = Color.WHITE
	_sheet_table.set_sheet(key)
	_sync_enemy_rig(key)


func _add_animation(frames: SpriteFrames, texture: Texture2D, animation: StringName, indices: Array, speed: float, loop: bool, frame_size: int = FRAME_SIZE) -> void:
	_sheet_table.add_animation(frames, texture, animation, indices, speed, loop, frame_size)


func _layout_nodes() -> void:
	_chrome.layout_nodes()


func set_hp(current: int, maximum: int) -> void:
	_chrome.set_hp(current, maximum)


## ── 动画播放：薄委托，逻辑全部在 BattleActorPlayback，白盒测试与外部调用点不变 ──────────
func _direction_suffixes(pose_direction: String) -> Array[String]:
	return _playback.direction_suffixes(pose_direction)


func _action_art_faces_right(action_name: String) -> int:
	return _playback.action_art_faces_right(action_name)


func _apply_action_flip(action_name: String, art_faces_right: int = -1) -> void:
	_playback.apply_action_flip(action_name, art_faces_right)


func _set_base_flip() -> void:
	_playback.set_base_flip()


func _choose_directional_action(base: String, pose_direction: String = "") -> Dictionary:
	return _playback.choose_directional_action(base, pose_direction)


func _set_independent_speed(action: StringName, duration: float = 0.0) -> void:
	_playback.set_independent_speed(action, duration)


func _play_independent(action: StringName, duration: float = 0.0, art_faces_right: int = -1) -> void:
	_playback.play_independent(action, duration, art_faces_right)


func play_attack(move_id: String = "", pose_direction: String = "", duration: float = 0.0) -> void:
	_playback.play_attack(move_id, pose_direction, duration)


func play_attack_2(duration: float = 0.0) -> bool:
	return _playback.play_attack_2(duration)


func play_heavy(duration: float = 0.0) -> bool:
	return _playback.play_heavy(duration)


func play_push(duration: float = 0.0) -> bool:
	return _playback.play_push(duration)


func _play_enemy_strip_action(suffix: String, duration: float) -> bool:
	return _playback.play_enemy_strip_action(suffix, duration)


func play_jump() -> bool:
	return _playback.play_jump()


func play_roll() -> bool:
	return _playback.play_roll()


func _play_directional(base: String, duration: float = 0.0, pose_direction: String = "") -> bool:
	return _playback.play_directional(base, duration, pose_direction)


func play_knockback() -> bool:
	return _playback.play_knockback()


## 姿态锁（懒人版击飞）：锁定期间动作播完停在最后一帧，不会自动回走位。
## 解锁时立刻把当前动作放掉并回到该回的走位状态。
func set_pose_lock(value: bool) -> void:
	if _pose_locked == value:
		return
	_pose_locked = value
	if value:
		return
	_active_action = &""
	_refresh_desired_locomotion()
	_play_desired_locomotion()


func is_pose_locked() -> bool:
	return _pose_locked


func play_action(action: StringName, duration: float = 0.0, art_faces_right: int = -1) -> bool:
	return _playback.play_action(action, duration, art_faces_right)


func _on_animation_finished() -> void:
	_playback.on_animation_finished()


func _refresh_desired_locomotion() -> void:
	_playback.refresh_desired_locomotion()


func _play_desired_locomotion() -> void:
	_playback.play_desired_locomotion()


func play_fireball(duration: float = 0.32) -> bool:
	return _playback.play_fireball(duration)


func play_cast(duration: float = 0.0) -> void:
	_playback.play_cast(duration)


func cancel_cast() -> void:
	_playback.cancel_cast()


func play_walk() -> void:
	_playback.play_walk()


func play_idle() -> void:
	if modulate.a < 1.0 and _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	modulate = Color.WHITE
	_playback.play_idle()


func set_facing_right(right: bool) -> void:
	_playback.set_facing_right(right)


func set_perspective_scale(factor: float, anchor_feet: bool = false) -> void:
	_chrome.set_perspective_scale(factor, anchor_feet)


## ── 受击与倒地表现：薄委托，逻辑全部在 BattleActorHitDown ──────────
func play_hit(duration: float = 0.42) -> void:
	_hit_down.play_hit(duration)


func play_down() -> void:
	_hit_down.play_down()


func play_hero_down() -> void:
	_hit_down.play_hero_down()


func play_revive_down() -> void:
	_hit_down.play_revive_down()


func play_knockdown(duration: float = 1.35) -> void:
	_hit_down.play_knockdown(duration)


func play_getup(duration: float = 0.65) -> void:
	_hit_down.play_getup(duration)
