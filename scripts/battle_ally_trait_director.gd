class_name BattleAllyTraitDirector
extends RefCounted

## 米卡词条导演：词条卡对本人数值/解锁标记的改写整体搬迁（召唤类词条仍交回战场）。
## host 保持弱类型，避免和 LuckyBattleAlly 形成循环类型依赖。

const TraitsType = preload("res://scripts/battle_traits.gd")

var _host


func _init(host) -> void:
	_host = host


## 应用词条。返回 false 表示这条词条不由本人处理（召唤交给战场）。
func apply_trait(trait_id: String) -> bool:
	match trait_id:
		"melee_damage":
			_host.atk_melee += 1
			return true
		"max_hp":
			_host.max_hp += 12
			_host.hp = mini(_host.max_hp, _host.hp + 12)
			if _host.actor != null:
				_host.actor.set_hp(_host.hp, _host.max_hp)
			return true
		"heal":
			_host.apply_heal(40)
			return true
		"wave_shield_tonic":
			# 满血时也能立刻把余点换成带入下波的护盾，不占核心槽。
			var cur_shield: int = int(_host.shield)
			_host.grant_shield(25, maxi(cur_shield + 25, 65), 0.0, "wave_shield_tonic")
			return true
		"move_speed":
			_host.move_speed *= 1.08
			return true
		"dash_cooldown":
			# 下限抬高到 0.32s（含狗光环仍留真实空档），防止叠满后无限无敌帧翻滚。
			_host._dash_cooldown_base = maxf(0.32, _host._dash_cooldown_base * 0.88)
			return true
		"dash_shield":
			_host.has_dash_shield = true
			_bump_star(trait_id)
			return true
		"kill_shield":
			_host.has_kill_shield = true
			_bump_star(trait_id)
			return true
		# ── T5 招式卡：解锁的是"动作"，不是数值 ─────────────────────
		"aerial_followup":
			_host.has_aerial_followup = true
			_bump_star(trait_id)
			return true
		"dash_attack":
			_host.has_dash_attack = true
			_bump_star(trait_id)
			return true
		"charge_shot":
			_host.has_charge_shot = true
			_host.has_charge_shot_upgrade = true
			_bump_star(trait_id)
			return true
		"melee_reach":
			_host.melee_reach_bonus += 9.0
			return true
		"melee_knockback":
			_host.melee_knockback_scale *= 1.22
			return true
		"melee_speed":
			_host.melee_attack_speed_scale *= 1.07
			return true
		"lifesteal":
			_host.has_lifesteal = true
			_bump_star(trait_id)
			return true
		"dash_slash_power":
			_host.dash_slash_damage_scale *= 1.35
			return true
		"heavy_damage":
			_host.heavy_damage_scale *= 1.20
			return true
		"melee_crit":
			_host.crit_chance_melee = clampf(_host.crit_chance_melee + 0.12, 0.0, 1.0)
			return true
		"crit_damage":
			# 暴击伤害改加法叠加，避免高星后呈指数爆炸秒杀 Boss。
			_host.melee_crit_multiplier += 0.30
			return true
		"cleave":
			_host.has_cleave = true
			_bump_star(trait_id)
			return true
		"combo_finisher":
			_host.has_combo_finisher = true
			_bump_star(trait_id)
			return true
		"domino_blast":
			_host.has_domino_blast = true
			_bump_star(trait_id)
			return true
		"fireball_ricochet":
			_host.has_fireball_ricochet = true
			_bump_star(trait_id)
			return true
		"dodge_reset_heavy":
			_host.has_dodge_reset_heavy = true
			_bump_star(trait_id)
			return true
		"air_slam_wave":
			_host.has_air_slam_wave = true
			_bump_star(trait_id)
			return true
		"lucky_six":
			_host.has_lucky_six = true
			_bump_star(trait_id)
			return true
		"dodge_luck_drop":
			_host.has_dodge_luck_drop = true
			_bump_star(trait_id)
			return true
		"stance_flush":
			_host.has_stance_flush = true
			_bump_star(trait_id)
			return true
		# ── 扩充流派新卡（自由购卡长线成长）────────────────────────
		"fireball_power":
			_host.fireball_damage_scale *= 1.25
			_host.fireball_cooldown_scale = maxf(0.45, float(_host.fireball_cooldown_scale) * 0.90)
			return true
		"charge_power":
			_host.charge_damage_scale *= 1.25
			_host.charge_speed_scale *= 1.12
			return true
		"armor_plating":
			_host.flat_damage_reduction += 1
			return true
		"pet_bond":
			_host.pet_damage_scale *= 1.30
			_host.pet_speed_scale *= 1.15
			return true
		"air_mastery":
			_host.air_damage_scale *= 1.18
			return true
		"combo_surge":
			_host.combo_surge_stacks += 1
			return true
		"lucky_hand":
			_host.luck_bonus_flat += 8
			return true
		_:
			return false


## 满槽核心替换或整套恢复时，先清回白板再按序重放非消耗词条，并按比例保留当前生命值。
func rebuild_traits(trait_ids: Array) -> void:
	var prev_max_hp: int = maxi(1, int(_host.max_hp))
	var hp_ratio: float = clampf(float(_host.hp) / float(prev_max_hp), 0.0, 1.0)
	var base_spec: Dictionary = BattleConfig.HERO_SPEC
	_host.max_hp = maxi(1, int(base_spec.get("hp", 180)))
	_host.atk_melee = maxi(0, int(base_spec.get("atk", 14)))
	_host.crit_chance_melee = clampf(float(base_spec.get("crit_chance_melee", 0.0)), 0.0, 1.0)
	_host.move_speed = float(base_spec.get("speed", 190.0))
	_host.attack_cooldown = float(base_spec.get("cooldown", 0.8))
	_host._dash_cooldown_base = float(_host.DASH_COOLDOWN)
	_host.melee_reach_bonus = 0.0
	_host.melee_knockback_scale = 1.0
	_host.melee_attack_speed_scale = 1.0
	_host.dash_slash_damage_scale = 1.0
	_host.heavy_damage_scale = 1.0
	_host.melee_crit_multiplier = 2.0
	_host.fireball_damage_scale = 1.0
	_host.fireball_cooldown_scale = 1.0
	_host.charge_damage_scale = 1.0
	_host.charge_speed_scale = 1.0
	_host.flat_damage_reduction = 0
	_host.pet_damage_scale = 1.0
	_host.pet_speed_scale = 1.0
	_host.air_damage_scale = 1.0
	_host.combo_surge_stacks = 0
	_host.luck_bonus_flat = 0
	_host.has_aerial_followup = false
	_host.has_dash_attack = false
	_host.has_dash_shield = false
	_host.has_kill_shield = false
	_host.has_lifesteal = false
	_host.has_cleave = false
	_host.has_combo_finisher = false
	_host.has_domino_blast = false
	_host.has_fireball_ricochet = false
	_host.has_dodge_reset_heavy = false
	_host.has_air_slam_wave = false
	_host.has_lucky_six = false
	_host.has_dodge_luck_drop = false
	_host.has_stance_flush = false
	_host.has_charge_shot = true
	_host.has_charge_shot_upgrade = false
	_host.trait_stars = {}
	_host.dodge_heavy_buff_timer = 0.0

	var clean_ids: Array = []
	for value in trait_ids:
		var tid := String(value)
		if tid == "" or TraitsType.is_consumable(tid):
			continue
		if apply_trait(tid):
			clean_ids.append(tid)
	_host.synergy_levels = TraitsType.active_synergies(clean_ids)
	# 保持受伤比例与 damage_taken 不被白板重置抹掉，只按新 max_hp 等比换算当前 HP。
	var next_max: int = maxi(1, int(_host.max_hp))
	var next_hp: int = clampi(int(round(float(next_max) * hp_ratio)), 0, next_max)
	if bool(_host.is_alive) and _host.hp > 0:
		next_hp = maxi(1, next_hp)
	_host.hp = next_hp
	if _host.actor != null:
		_host.actor.set_hp(_host.hp, _host.max_hp)


func _bump_star(trait_id: String) -> void:
	_host.trait_stars[trait_id] = int(_host.trait_stars.get(trait_id, 0)) + 1
