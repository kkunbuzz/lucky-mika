class_name LuckyJournalBattleHud
extends Control
## C4「冒险手账」战斗 HUD。
##
## 只覆盖视觉层，公开接口与旧 HUD 保持一致。左上为头像/关卡/生命/护盾，
## 左列是词条，右下四行技能面板，顶部 Boss 手帐条；所有缝线按控件最终尺寸绘制。

const ThemeType = preload("res://scripts/ui/journal_theme.gd")
const HudWidgetsType = preload("res://scripts/ui/journal_hud_widgets.gd")
const HudAvatarBlockType = preload("res://scripts/ui/journal_hud_avatar_block.gd")
const HudSkillBlockType = preload("res://scripts/ui/journal_hud_skill_block.gd")
const HudBossBlockType = preload("res://scripts/ui/journal_hud_boss_block.gd")
const HudComboBlockType = preload("res://scripts/ui/journal_hud_combo_block.gd")
const HudOverlayBlockType = preload("res://scripts/ui/journal_hud_overlay_block.gd")

const AVATAR_PATH := "res://assets/art/ui_paper/avatar_mika.png"
const ICON_DIR := "res://addons/pixel_ui_scifi/icons/"
const TRAIT_ICON_DIR := "res://assets/art/ui_journal_v4/shop/"

const MAX_TRAIT_SLOTS := 6
const TRAIT_CELL := 46.0
const HP_CELLS := 10
const MARGIN := 28.0
const AVATAR_WIDTH := 352.0
const AVATAR_HEIGHT := 172.0
const AVATAR_HEIGHT_SHIELD := 198.0
const SKILL_PANEL_WIDTH := 286.0
const SKILL_ROW_HEIGHT := 54.0
const SKILL_ROW_GAP := 10.0
const SKILL_PADDING := 16.0
## 32% 取景下近带脚线约在 92.6% 高度；底部面板停在 90%，
## 让出最下方近带安全区，避免技能/提示条压住近带。
const SAFE_BOTTOM_RATIO := 0.90

var _avatar_wrapper: Control = null
var _avatar_card: PanelContainer = null
var _wave_label: Label = null
var _time_label: Label = null
var _shield_row: HBoxContainer = null
var _shield_bar: ProgressBar = null
var _shield_value: Label = null
var _trait_column: VBoxContainer = null
var _hp_cells: Array[Dictionary] = []
var _hp_value: Label = null
var _hp_low := false

var _skill_wrapper: Control = null
var _skill_panel: PanelContainer = null
var _skill_column: BoxContainer = null
var _dash_bar: ProgressBar = null
var _dash_label: Label = null
var _dash_icon: TextureRect = null
var _dash_ready_style: StyleBoxTexture = null
var _dash_cool_style: StyleBoxTexture = null
var _throw_bar: ProgressBar = null
var _throw_label: Label = null
var _throw_ready_style: StyleBoxTexture = null
var _throw_cool_style: StyleBoxTexture = null
var _throw_left := 0.0
var _throw_total := 6.0
var _throw_ready := true
var _heavy_bar: ProgressBar = null
var _heavy_label: Label = null
var _heavy_ready_style: StyleBoxTexture = null
var _heavy_cool_style: StyleBoxTexture = null
var _heavy_left := 0.0
var _heavy_total := 4.0
var _heavy_ready := true
var _charge_root: HBoxContainer = null
var _charge_label: Label = null
var _charge_bar: ProgressBar = null
var _charge_ready_style: StyleBoxTexture = null
var _charge_active_style: StyleBoxTexture = null
var _charge_cool_style: StyleBoxTexture = null

var _boss_root: Control = null
var _boss_fill: ProgressBar = null
var _boss_name: Label = null
var _boss_value: Label = null
var _boss_tag: PanelContainer = null
var _banner_wrapper: Control = null
var _banner_root: PanelContainer = null
var _banner: Label = null
var _pickup_toast_wrapper: Control = null
var _pickup_toast_root: PanelContainer = null
var _pickup_toast_label: Label = null
var _hint_wrapper: Control = null
var _hint_label: Label = null
var _dialogue_mode := false
var _dialogue_hide_boss := false
var _current_level := 1
var _hurt_frame: Panel = null
var _low_hp_edge: Panel = null
var _low_hp_pulse := 0.0
var _shield_low := false
var _shield_note: Label = null
var _shield_pulse := 0.0
var _traits: Array[String] = []
var _dash_left := 0.0
var _dash_total := 1.0
var _dash_ready := true
var _dash_was_ready := true
var _blink := 0.0
## 手/脚姿态指示章；_stance_cache 让 set_stance 每帧调用也只在变化时刷新。
var _stance_chip: PanelContainer = null
var _stance_label: Label = null
## 米卡上场即手姿态，缓存预置 A，开场第一次 set_stance 不触发弹动。
var _stance_cache := "A"

var _combo_root: Control = null
var _combo_panel: PanelContainer = null
var _combo_label: Label = null
var _combo_bar: ProgressBar = null
var _combo_stamp: PanelContainer = null
var _combo_stamp_label: Label = null
var _combo_stamp_tween: Tween = null
var _combo_last := -1
## 幸运印章获得时的小贴纸，独立于连击块，避免连击隐藏时一起消失。
var _stamp_feed: PanelContainer = null
var _stamp_feed_label: Label = null
var _stamp_feed_tween: Tween = null

# 每帧 set_* 的输入缓存：值没变就跳过 Label/Theme 重排，只更新会滚动变化的条。
var _wave_cache := Vector2i(-1, -1)
var _timer_cache := Vector2i(-1, -1)
var _health_cache := Vector2i(-1, -1)
var _shield_cache := Vector2i(-1, -1)
var _throw_state_cache := Vector2i(-1, -1)
var _heavy_state_cache := Vector2i(-1, -1)
var _charge_state_cache := Vector3i(-1, -1, -1)
var _boss_name_cache := ""
var _boss_hp_cache := -1
var _boss_max_cache := -1
var _combo_text_cache := -1


var _widgets = null
var _avatar_block = null
var _skill_block = null
var _boss_block = null
var _combo_block = null
var _overlay_block = null


func _init() -> void:
	_widgets = HudWidgetsType.new()
	_avatar_block = HudAvatarBlockType.new()
	_skill_block = HudSkillBlockType.new()
	_boss_block = HudBossBlockType.new()
	_combo_block = HudComboBlockType.new()
	_overlay_block = HudOverlayBlockType.new()
	_widgets.initialize(self)
	_avatar_block.initialize(self)
	_skill_block.initialize(self)
	_boss_block.initialize(self)
	_combo_block.initialize(self)
	_overlay_block.initialize(self)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = ThemeType.build_theme()
	_build_avatar_card()
	_build_trait_column()
	_build_dash_block()
	_build_throw_block()
	_build_heavy_block()
	_build_charge_block()
	_build_boss_block()
	_build_banner()
	_build_pickup_toast()
	_build_low_hp_edge()
	_build_hurt_frame()
	_build_combo_block()
	_build_stamp_feed()
	_build_hint()
	_refresh_avatar_layout()
	_refresh_skill_panel_layout()
	# 战斗 HUD 全为只读信息展示：递归设 MOUSE_FILTER_IGNORE，防止边角控件吞掉鼠标左右键攻击。
	_ignore_mouse_recursive(self)


func _ignore_mouse_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse_recursive(child)


func _process(delta: float) -> void:
	for entry in _hp_cells:
		var lag: ProgressBar = entry["lag"]
		var target: float = (entry["fill"] as ProgressBar).value
		if lag.value > target:
			lag.value = maxf(target, lag.value - 62.0 * delta)
		else:
			lag.value = target
	_update_dash_blink(delta)
	_update_hurt_frame(delta)
	_update_low_hp_edge(delta)
	_update_shield_pulse(delta)


func _build_avatar_card() -> void:
	_avatar_block._build_avatar_card()


func _build_trait_column() -> void:
	_avatar_block._build_trait_column()


func _build_dash_block() -> void:
	_skill_block._build_dash_block()


func _build_throw_block() -> void:
	_skill_block._build_throw_block()


func _build_heavy_block() -> void:
	_skill_block._build_heavy_block()


func _build_charge_block() -> void:
	_skill_block._build_charge_block()


func _ensure_skill_panel() -> void:
	_skill_block._ensure_skill_panel()


func _make_skill_row(icon_name: String, node_name: String) -> Dictionary:
	return _skill_block._make_skill_row(icon_name, node_name)


func _refresh_skill_panel_layout() -> void:
	_skill_block._refresh_skill_panel_layout()


func _build_boss_block() -> void:
	_boss_block._build_boss_block()


func _build_banner() -> void:
	_overlay_block._build_banner()


func _build_pickup_toast() -> void:
	_overlay_block._build_pickup_toast()


func _build_low_hp_edge() -> void:
	_overlay_block._build_low_hp_edge()


func _build_hurt_frame() -> void:
	_overlay_block._build_hurt_frame()


func _build_hint() -> void:
	_overlay_block._build_hint()


func _build_combo_block() -> void:
	_combo_block._build_combo_block()


func _build_stamp_feed() -> void:
	_combo_block._build_stamp_feed()


func _refresh_avatar_layout() -> void:
	_avatar_block._refresh_avatar_layout()


func _make_bar(holder: Control, fill: StyleBoxTexture,
		background: StyleBoxTexture = null) -> ProgressBar:
	return _widgets._make_bar(holder, fill, background)


func _bar_style(kind: String) -> StyleBoxTexture:
	return _widgets._bar_style(kind)


func _cell_bar_style(kind: String) -> StyleBoxTexture:
	return _widgets._cell_bar_style(kind)


func _make_bar_style(kind: String, stretch_mode: int) -> StyleBoxTexture:
	return _widgets._make_bar_style(kind, stretch_mode)


func _make_icon(icon_name: String, icon_size: float) -> TextureRect:
	return _widgets._make_icon(icon_name, icon_size)


func _icon_chip(icon_name: String, chip_size: float) -> PanelContainer:
	return _widgets._icon_chip(icon_name, chip_size)


func _add_stitch(parent: Control, color: Color, inset: float, radius: float,
		dash: float, gap: float, width: float) -> void:
	_widgets._add_stitch(parent, color, inset, radius, dash, gap, width)


func _add_tape(parent: Control, position_value: Vector2, tape_size: Vector2,
		angle: float) -> void:
	_widgets._add_tape(parent, position_value, tape_size, angle)


func _fmt_time(seconds: float) -> String:
	return _widgets._fmt_time(seconds)


func set_wave(index: int, total: int) -> void:
	_avatar_block.set_wave(index, total)


func set_timer(seconds: float, target_seconds: float = 0.0) -> void:
	_avatar_block.set_timer(seconds, target_seconds)


func set_level(_level_index: int) -> void:
	_current_level = _level_index
	_avatar_block.set_level(_level_index)
	_sync_hint_visibility()


func _sync_hint_visibility() -> void:
	if _hint_wrapper != null:
		_hint_wrapper.visible = (not _dialogue_mode) and (_current_level <= 1)


func set_health(hp: int, max_hp: int) -> void:
	_avatar_block.set_health(hp, max_hp)


func set_shield(value: int, max_value: int = 60) -> void:
	_avatar_block.set_shield(value, max_value)


func set_traits(ids: Array) -> void:
	_avatar_block.set_traits(ids)


func set_throw(cooldown_left: float, cooldown_total: float) -> void:
	_skill_block.set_throw(cooldown_left, cooldown_total)


func set_heavy(cooldown_left: float, cooldown_total: float) -> void:
	_skill_block.set_heavy(cooldown_left, cooldown_total)


func set_charge_shot(unlocked: bool, charging: bool, ratio: float,
		cooldown_left: float, cooldown_total: float) -> void:
	_skill_block.set_charge_shot(unlocked, charging, ratio, cooldown_left, cooldown_total)


func set_stance(stance: String) -> void:
	_avatar_block.set_stance(stance)


func set_dash(cooldown_left: float, cooldown_total: float) -> void:
	_skill_block.set_dash(cooldown_left, cooldown_total)


func set_combo(count: int, window_ratio: float) -> void:
	_combo_block.set_combo(count, window_ratio)


func show_combo_milestone(count: int) -> void:
	_combo_block.show_combo_milestone(count)


func show_stamp(text: String) -> void:
	_combo_block.show_stamp(text)


func _pop_combo() -> void:
	_combo_block._pop_combo()


func set_boss(boss_name: String, hp: int, max_hp: int) -> void:
	_boss_block.set_boss(boss_name, hp, max_hp)


func clear_boss() -> void:
	_boss_block.clear_boss()


func flash_hurt() -> void:
	_overlay_block.flash_hurt()


func show_banner(text: String, color: Color) -> void:
	_overlay_block.show_banner(text, color)


func show_pickup_toast(text: String, color: Color = Color("#f3c220")) -> void:
	_overlay_block.show_pickup_toast(text, color)


func clear_pickup_toast() -> void:
	_overlay_block.clear_pickup_toast()


func refresh_key_hints() -> void:
	_overlay_block.refresh_key_hints()
	_avatar_block.refresh_stance_key_hint()


func hide_banner() -> void:
	_overlay_block.hide_banner()


## 局内对话模式：收起底部技能栏与按键提示条，把底部空间完整让给手帐对话卡。
func set_dialogue_mode(active: bool, hide_boss_bar: bool = false) -> void:
	_dialogue_mode = active
	_dialogue_hide_boss = active and hide_boss_bar
	if _skill_wrapper != null:
		_skill_wrapper.visible = not active
	_sync_hint_visibility()
	if _dialogue_hide_boss and _boss_root != null:
		_boss_root.visible = false


func is_boss_bar_suppressed() -> bool:
	return _dialogue_hide_boss


func _make_trait_cell(trait_id: String, stack_count: int = 1) -> Control:
	return _widgets._make_trait_cell(trait_id, stack_count)


func _update_dash_blink(delta: float) -> void:
	_skill_block._update_dash_blink(delta)


func _update_low_hp_edge(delta: float) -> void:
	_overlay_block._update_low_hp_edge(delta)


func _update_shield_pulse(delta: float) -> void:
	_avatar_block._update_shield_pulse(delta)


func _update_hurt_frame(delta: float) -> void:
	_overlay_block._update_hurt_frame(delta)
