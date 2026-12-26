class_name BattleVfxDirector
extends RefCounted
## STEP2 Phase A：统一战斗 VFX cue 调度。
## 世界特效只由战斗 step 推进；HUD cue 保留真实时间。节点寿命都由本类手动更新，
## 避免 CPUParticles/Tween 在 hit-stop 或暂停时继续跑。
#
# 2026-12-11 拆成三个模块（零行为变化）：
#   BattleVfxCueTable  —— cue 表：manifest 载入与查询、asset 条目与贴图缓存；
#   BattleVfxScheduler —— 调度：cue 派发、命中合并窗口、招式编排、护盾光环、每帧推进；
#   BattleVfxSpawner   —— 生成：世界特效节点搭建、活跃上限腾位、逐帧表现。
# 全部字段、常量与同名薄委托留在本类，白盒测试与外部调用点零改动。

const CueTableType = preload("res://scripts/battle_vfx_cue_table.gd")
const SchedulerType = preload("res://scripts/battle_vfx_scheduler.gd")
const SpawnerType = preload("res://scripts/battle_vfx_spawner.gd")

const MANIFEST_PATH := "res://resources/vfx/p0_vfx_manifest.json"
const PLAYER_COLOR := Color("#6AE1CC")
const PLAYER_DARK := Color("#294B48")
const ENEMY_COLOR := Color("#FB4F83")
const ENEMY_DARK := Color("#723D4C")
const WARNING_COLOR := Color("#CD3C63")
const HEAL_COLOR := Color("#80EB2E")
const NEUTRAL_COLOR := Color("#CCCBC8")
const MAX_T3_PARTICLES := 30
const MAX_T4_PARTICLES := 36
const SHIELD_CRITICAL_LEAD := 1.2

var field: Node2D = null
var hud: Node = null
var reduce_flash := false
var shake_strength := 0.8
var world_clock := 0.0
var hud_clock := 0.0
var active_cap := 80
var history: Array[Dictionary] = []
var hud_history: Array[Dictionary] = []

var _manifest: Dictionary = {}
var _active: Array[Node2D] = []
var _hit_windows: Dictionary = {}
var _shield_nodes: Dictionary = {}
var _sheet_entries: Dictionary = {}
var _texture_cache: Dictionary = {}

var _cue_table = null
var _scheduler = null
var _spawner = null


func _init() -> void:
	_cue_table = CueTableType.new()
	_cue_table.initialize(self)
	_scheduler = SchedulerType.new()
	_scheduler.initialize(self)
	_spawner = SpawnerType.new()
	_spawner.initialize(self)


func initialize(field_node: Node2D, hud_node: Node = null) -> void:
	field = field_node
	hud = hud_node
	_manifest = _load_manifest()
	world_clock = 0.0
	hud_clock = 0.0
	history.clear()
	hud_history.clear()
	_active.clear()
	_hit_windows.clear()
	_shield_nodes.clear()
	_sheet_entries.clear()
	_texture_cache.clear()
	reduce_flash = preload("res://scripts/ui/game_settings.gd").reduce_flash()
	shake_strength = preload("res://scripts/ui/game_settings.gd").shake_strength()


func set_reduce_flash(enabled: bool) -> void:
	reduce_flash = enabled


func set_shake_strength(value: float) -> void:
	shake_strength = clampf(value, 0.0, 1.0)


# ---- cue 表（BattleVfxCueTable）----

func manifest() -> Dictionary:
	return _cue_table.manifest()


func cue_spec(cue_id: String) -> Dictionary:
	return _cue_table.cue_spec(cue_id)


func resolve_move(move_id: String, phase: String = "hit", hit_index: int = 1) -> String:
	return _cue_table.resolve_move(move_id, phase, hit_index)


func move_entry(move_id: String) -> Dictionary:
	return _cue_table.move_entry(move_id)


func resolve_enemy(enemy_key: String, phase: String = "role") -> String:
	return _cue_table.resolve_enemy(enemy_key, phase)


func resolve_ability(ability: String) -> String:
	return _cue_table.resolve_ability(ability)


func projectile_profile(hostile: bool) -> Dictionary:
	return _cue_table.projectile_profile(hostile)


func _load_manifest() -> Dictionary:
	return _cue_table.load_manifest()


func _asset_entry(asset_id: String) -> Dictionary:
	return _cue_table.asset_entry(asset_id)


func _load_texture_cached(path: String) -> Texture2D:
	return _cue_table.load_texture_cached(path)


func _entry_vec2(entry: Dictionary, key: String, fallback: Vector2) -> Vector2:
	return _cue_table.entry_vec2(entry, key, fallback)


func _entry_vec2_indexed(entry: Dictionary, list_key: String, single_key: String, index: int, fallback: Vector2) -> Vector2:
	return _cue_table.entry_vec2_indexed(entry, list_key, single_key, index, fallback)


func _entry_float_indexed(entry: Dictionary, list_key: String, single_key: String, index: int, fallback: float) -> float:
	return _cue_table.entry_float_indexed(entry, list_key, single_key, index, fallback)


# ---- 调度（BattleVfxScheduler）----

func play_cue(cue_id: String, position: Vector2, params: Dictionary = {}) -> Dictionary:
	return _scheduler.play_cue(cue_id, position, params)


func play_projectile_fired(hostile: bool, kind: String, position: Vector2, direction: Vector2 = Vector2.RIGHT) -> Dictionary:
	return _scheduler.play_projectile_fired(hostile, kind, position, direction)


func play_hit(target, tier: int, position: Vector2, params: Dictionary = {}) -> Dictionary:
	return _scheduler.play_hit(target, tier, position, params)


func active_hit_tier(target) -> int:
	return _scheduler.active_hit_tier(target)


func play_move_startup(move_id: String, unit) -> Dictionary:
	return _scheduler.play_move_startup(move_id, unit)


func play_move_active(move_id: String, unit, hit_index: int = 1) -> Dictionary:
	return _scheduler.play_move_active(move_id, unit, hit_index)


func play_move_hit(move_id: String, target, tier: int, hit_index: int, position: Vector2, facing_right: bool = true) -> Dictionary:
	return _scheduler.play_move_hit(move_id, target, tier, hit_index, position, facing_right)


func play_perfect_dodge(unit) -> Dictionary:
	return _scheduler.play_perfect_dodge(unit)


func play_follow_lock(unit, target) -> Dictionary:
	return _scheduler.play_follow_lock(unit, target)


func play_charge_release(unit) -> Dictionary:
	return _scheduler.play_charge_release(unit)


func play_boss_phase(enemy) -> Dictionary:
	return _scheduler.play_boss_phase(enemy)


func play_boss_death(enemy) -> Dictionary:
	return _scheduler.play_boss_death(enemy)


func play_boss99_attack(enemy, is_strong: bool = false, is_second: bool = false) -> Dictionary:
	return _scheduler.play_boss99_attack(enemy, is_strong, is_second)


func play_boss99_charge(enemy, kind: String = "strong") -> Dictionary:
	return _scheduler.play_boss99_charge(enemy, kind)


func play_boss99_shell_crack(enemy) -> Dictionary:
	return _scheduler.play_boss99_shell_crack(enemy)


func play_boss99_pulse(enemy) -> Dictionary:
	return _scheduler.play_boss99_pulse(enemy)


func play_hero_knockdown_slam(hero, is_defeat: bool = false) -> Dictionary:
	return _scheduler.play_hero_knockdown_slam(hero, is_defeat)


func play_warning(kind: String, source, position: Vector2, duration: float, params: Dictionary = {}) -> Dictionary:
	return _scheduler.play_warning(kind, source, position, duration, params)


func play_shield_changed(unit, before: int, after: int, position: Vector2 = Vector2.INF) -> Dictionary:
	return _scheduler.play_shield_changed(unit, before, after, position)


func play_heal(source, target, position: Vector2 = Vector2.INF) -> Dictionary:
	return _scheduler.play_heal(source, target, position)


func play_summon_portal(position: Vector2, hostile: bool = true) -> Dictionary:
	return _scheduler.play_summon_portal(position, hostile)


func attach_projectile_visual(projectile: Node2D, hostile: bool) -> bool:
	return _scheduler.attach_projectile_visual(projectile, hostile)


func advance_projectile(projectile: Node2D, step: float) -> void:
	_scheduler.advance_projectile(projectile, step)


func play_shield_aura(unit, side: String, duration: float = -1.0) -> void:
	_scheduler.play_shield_aura(unit, side, duration)


func flash_shield_aura(unit) -> void:
	_scheduler.flash_shield_aura(unit)


func clear_shield_aura(unit) -> void:
	_scheduler.clear_shield_aura(unit)


func is_shield_critical(unit) -> bool:
	return _scheduler.is_shield_critical(unit)


func clear_transient_world() -> void:
	_scheduler.clear_transient_world()


func advance(step: float) -> void:
	_scheduler.advance(step)


func advance_hud(delta: float) -> void:
	_scheduler.advance_hud(delta)


func active_count() -> int:
	return _scheduler.active_count()


func _cleanup_hit_windows() -> void:
	_scheduler.cleanup_hit_windows()


func _target_id(target) -> int:
	return _scheduler.target_id_of(target)


func _unit_position(unit) -> Vector2:
	return _scheduler.unit_position(unit)


func _unit_facing(unit) -> bool:
	return _scheduler.unit_facing(unit)


func _unit_params(unit, offset: Vector2, scale_value: float, rotation: float, z_index: int) -> Dictionary:
	return _scheduler.unit_params(unit, offset, scale_value, rotation, z_index)


func _is_boss99(unit) -> bool:
	return _scheduler.is_boss99(unit)


func _unit_side(unit) -> String:
	return _scheduler.unit_side(unit)


func _unit_from_id(id: int) -> Node:
	return _scheduler.unit_from_id(id)


func _ensure_shield_aura(unit, side: String, duration: float = -1.0) -> void:
	_scheduler.ensure_aura(unit, side, duration)


func _flash_shield_aura(unit) -> void:
	_scheduler.flash_aura(unit)


func _remove_shield_aura(unit) -> void:
	_scheduler.remove_aura(unit)


func _update_shield_auras() -> void:
	_scheduler.update_auras()


# ---- 生成（BattleVfxSpawner）----

func _spawn_cue_node(cue_id: String, position: Vector2, spec: Dictionary, params: Dictionary) -> Node2D:
	return _spawner.spawn_cue_node(cue_id, position, spec, params)


func _make_sheet_node(cue_id: String, tier: int = 1) -> BattleVfxSheet:
	return _spawner.make_sheet_node(cue_id, tier)


func _make_room(tier: int) -> bool:
	return _spawner.make_room(tier)


func _build_ground_dust(root: Node2D, cue_id: String) -> void:
	_spawner.build_ground_dust(root, cue_id)


func _build_burst(root: Node2D, cue_id: String, spec: Dictionary, params: Dictionary) -> void:
	_spawner.build_burst(root, cue_id, spec, params)


func _build_wedge(root: Node2D, cue_id: String, params: Dictionary) -> void:
	_spawner.build_wedge(root, cue_id, params)


func _build_artillery_warning(root: Node2D, params: Dictionary) -> void:
	_spawner.build_artillery_warning(root, params)


func _build_beam(root: Node2D, params: Dictionary) -> void:
	_spawner.build_beam(root, params)


func _build_portal(root: Node2D) -> void:
	_spawner.build_portal(root)


func _update_cue_node(node: Node2D, age: float) -> void:
	_spawner.update_cue_node(node, age)


func _make_ring(radius: float, color: Color, width: float, segments: int = 28) -> Line2D:
	return _spawner.make_ring(radius, color, width, segments)


func _color_for(cue_id: String, params: Dictionary) -> Color:
	return _spawner.color_for(cue_id, params)


func _dark_for(cue_id: String) -> Color:
	return _spawner.dark_for(cue_id)
