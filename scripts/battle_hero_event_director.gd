class_name BattleHeroEventDirector
extends RefCounted
## 米卡（及召唤助战）信号回调编排：击倒/起身/死亡/治疗/姿态/翻滚/蓄力释放/
## 落地/普攻命中/起手/主弧/追猎/暴击的 VFX 与反馈，以及战斗 step 驱动的
## 翻滚残影、冲刺斩残影节拍器、蓄力 gather 脉冲与挥空音效监视。
#
# 不持有节点：VFX/弹道节点仍挂战斗控制器的 field，本类只持有节拍计时与
# 挥空监视状态。host 不做强类型，避免类引用环（同 EnemyAbilityDirector /
# BattleProjectileDirector）；因此 host 方法返回 Variant，派生局部量一律
# 显式标类型，不用 := 推断。

const SettingsType = preload("res://scripts/ui/game_settings.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")

const HEAVY_SWING_MOVES := {
	"mika_heavy": true,
	"mika_attack_3": true,
	"mika_roundhouse_kick": true,
	"mika_cross_punch_b": true,
	"mika_surprise_uppercut": true,
	"mika_dash_slash": true,
}

var _host = null
## Phase B：翻滚残影 / 冲刺斩残影的节拍器（走战斗 step；蓄力 gather 脉冲在 _projectiles）。
var _dash_vfx_timer := 0.0
var _dash_slash_vfx_timer := 0.0
## Phase C：挥空只看表现，不影响判定；每段起手重置，收招时若无命中补一声音效。
var _hero_attack_watch_move := ""
var _hero_attack_watch_hit := false
## 击飞抛物线首次砸地反弹去重标签：同一次击倒或战败只补一圈扬尘与闷响。
var _last_bounce_tag: String = ""
## 守护协战 3 件共鸣免费召唤冷却与轮换计数。
var _guardian_summon_cd: float = 0.0
var _guardian_summon_cycle: int = 0
const GUARDIAN_SUMMON_ORDER := ["shark", "dog", "cat"]


func initialize(host) -> void:
	_host = host


func reset_run() -> void:
	_guardian_summon_cd = 0.0
	_guardian_summon_cycle = 0


## 守护协战 3 件共鸣：20 连击或完美闪避时免费呼唤 1 名助战伙伴（14 秒冷却）。
func try_guardian_synergy_summon(reason: String) -> bool:
	var hero = _host.main_hero()
	if hero == null or not is_instance_valid(hero) or not bool(hero.is_alive):
		return false
	if not hero.has_method("synergy_level") or int(hero.synergy_level("guardian")) < 3:
		return false
	if _guardian_summon_cd > 0.0:
		return false
	var key: String = GUARDIAN_SUMMON_ORDER[_guardian_summon_cycle % GUARDIAN_SUMMON_ORDER.size()]
	_guardian_summon_cycle += 1
	_guardian_summon_cd = 14.0
	_host.summon(key)
	if _host._hud != null:
		_host._hud.show_banner("守护共鸣 · 伙伴支援（%s）" % reason, Color("#81b29a"))
	return true


func on_hero_knocked_down(hero) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	_ensure_bounce_hook(hero)
	var hit_dir_x: float = float(hero.last_hit_dir_x)
	var kick_dir := Vector2(hit_dir_x, 0.12)
	_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_HEAVY, -9101)
	_host._feedback.flash_white(hero, 0.09)
	_host._feedback.squash(hero, 3)
	_host._feedback.feedback(BattleConfig.FX_LARGE, hero.position + Vector2(0.0, -36.0), BattleConfig.COLOR_DANGER, "bad", kick_dir)
	_host._sfx("kill_thud")
	_host._feedback.add_directional_kick(kick_dir, 13.5)
	_host.add_trauma(0.78)
	if _host._hud != null:
		if not SettingsType.reduce_flash():
			_host._hud.flash_hurt()
		_host._hud.show_banner("米卡被击倒", BattleConfig.COLOR_DANGER)
	if _host.vfx != null and _host.vfx.has_method("play_hero_knockdown_slam"):
		_host.vfx.play_hero_knockdown_slam(hero, false)
	_host._log_event("米卡被 Boss 强普攻击倒。", BattleConfig.COLOR_DANGER)


## 击飞抛物线第一次砸地小反弹：“砰（飞出）→ 咚（砸地扬尘弹一下）”两段节奏。
func on_hero_knockdown_bounced(hero, bounce_index: int) -> void:
	if bounce_index != 1 or hero == null or not is_instance_valid(hero):
		return
	var bounce_tag: String = "%d_%d_%s" % [hero.get_instance_id(), int(hero.knockdown_count), str(bool(hero.is_alive))]
	if _last_bounce_tag == bounce_tag:
		return
	_last_bounce_tag = bounce_tag
	if _host.vfx != null:
		_host.vfx.play_cue("jump.land", hero.position + Vector2(0.0, -6.0), {"z_index": 9, "scale": 1.05})
	_host._sfx("land")
	_host.add_trauma(0.28)


func _ensure_bounce_hook(hero) -> void:
	if hero != null and is_instance_valid(hero) and hero.has_signal("knockdown_bounced"):
		if not hero.knockdown_bounced.is_connected(on_hero_knockdown_bounced):
			hero.knockdown_bounced.connect(on_hero_knockdown_bounced)


func on_hero_got_up(hero) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if _host.vfx != null:
		_host.vfx.play_cue("jump.land", hero.position, {"z_index": 9, "scale": 0.78})
	_host._sfx("dash")
	if _host._hud != null:
		_host._hud.show_banner("米卡起身", BattleConfig.COLOR_CYAN)


func on_hero_died(hero) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	_host._log_event("%s 倒下了。" % hero.display_name, BattleConfig.COLOR_DANGER)
	var is_main_mika: bool = hero == _host.main_hero() or (String(hero.hero_key) == "mika" and not bool(hero.auto_free_on_death))
	if not is_main_mika:
		return
	_ensure_bounce_hook(hero)
	var hit_dir_x: float = float(hero.last_hit_dir_x)
	var kick_dir := Vector2(hit_dir_x, 0.15)
	var defeat_color := Color(1.0, 0.36, 0.52, 1.0)
	_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_KILL, -9199)
	_host._feedback.flash_white(hero, 0.12)
	_host._feedback.squash(hero, 3)
	_host._feedback.feedback(BattleConfig.FX_LARGE, hero.position + Vector2(0.0, -42.0), defeat_color, "bad", kick_dir)
	_host._sfx("kill_thud")
	_host._feedback.add_directional_kick(kick_dir, 16.0)
	_host.add_trauma(0.88)
	if _host._hud != null:
		if not SettingsType.reduce_flash():
			_host._hud.flash_hurt()
		_host._hud.show_banner("米卡倒下了……", defeat_color)
	if _host.vfx != null and _host.vfx.has_method("play_hero_knockdown_slam"):
		_host.vfx.play_hero_knockdown_slam(hero, true)


func on_hero_healed(hero, target_node) -> void:
	if target_node == null or not is_instance_valid(target_node):
		return
	_host.feedback(BattleConfig.FX_SMALL, target_node.position + Vector2(0.0, -80.0), Color(0.35, 1.0, 0.72), "heal")


func on_hero_stance_changed(hero, stance: String) -> void:
	if _host._hud != null:
		_host._hud.set_stance(stance)
	if hero != null and is_instance_valid(hero) and _host.field != null:
		var ring_color := Color("#6ae1cc") if stance == "A" else Color("#f3c220")
		LuckyBattleFx.shockwave(_host.field, hero.position + Vector2(0.0, -14.0),
			ring_color, 58.0, 3.0, 0.18, "stance_switch")
		_host._sfx("dash")


## 切姿冲能首击命中（基础 ×1.20；持有「顺子切姿」时必暴 + 85px 薄荷余波 + 1 连击）。
func on_hero_stance_surge_landed(target_node, _damage: int, flush: bool) -> void:
	if target_node == null or not is_instance_valid(target_node):
		return
	var hero = _host.main_hero()
	var flush_radius: float = 85.0
	if flush and hero != null and is_instance_valid(hero) and hero.has_method("star_of"):
		var sf_vals: Dictionary = TraitsType.stance_flush_values(hero.star_of("stance_flush"))
		flush_radius = float(sf_vals["radius"])
	LuckyBattleFx.shockwave(_host.field, target_node.position + Vector2(0.0, -48.0),
		Color("#6ae1cc"), flush_radius if flush else 54.0, 4.0 if flush else 2.5, 0.22, "stance_surge")
	if not flush or hero == null or not is_instance_valid(hero):
		return
	_host._sfx("crit_snap")
	_host._add_combo(1)
	var splash: int = maxi(5, int(round(float(hero.atk_melee) * 0.65)))
	for enemy in _host.enemies:
		if enemy == target_node or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		if enemy.position.distance_to(target_node.position) <= flush_radius:
			enemy.take_damage(splash, hero, {"hitstun": 0.22, "knockback": 40.0})


## 词条「幸运六点」：每第 6 击掷出 1~6 点幸运骰（1~6 点均对主目标造成骰点追伤；4~5 点追加周围溅射；6 点触发金荷大震爆）。
func on_hero_lucky_six_triggered(target_node, die_face: int, bonus_damage: int) -> void:
	if target_node == null or not is_instance_valid(target_node):
		return
	var hero = _host.main_hero()
	var center: Vector2 = target_node.position + Vector2(0.0, -54.0)
	var badge_color := Color("#f3c220") if die_face >= 6 else (Color("#6ae1cc") if die_face >= 4 else Color("#fff8e8"))
	LuckyBattleFx.die_popup(_host.field, center + Vector2(0.0, -28.0), die_face, badge_color)
	LuckyBattleFx.burst(_host.field, center, badge_color, 10 + die_face * 2, Vector2(0.0, -0.4))
	if die_face >= 6:
		LuckyBattleFx.shockwave(_host.field, target_node.position + Vector2(0.0, -26.0),
			Color("#f3c220"), 165.0, 6.5, 0.30, "lucky_six_jackpot")
		_host._sfx("combo_milestone")
		_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_HEAVY)
		_host.add_trauma(0.24)
		_host._add_combo(2)
		if _host._hud != null:
			_host._hud.show_banner("幸运六点 · 大爆发！", Color("#f3c220"))
		if hero != null and is_instance_valid(hero):
			var aoe_dmg: int = maxi(8, bonus_damage)
			var hit_primary := false
			for enemy in _host.enemies:
				if enemy == null or not is_instance_valid(enemy) or not bool(enemy.is_alive):
					continue
				if enemy.position.distance_to(target_node.position) <= 165.0:
					if enemy == target_node:
						hit_primary = true
					enemy.take_damage(aoe_dmg, hero, {"hitstun": 0.32, "knockback": 90.0})
			if not hit_primary and bool(target_node.get("is_alive")) and target_node.has_method("take_damage"):
				target_node.take_damage(aoe_dmg, hero, {"hitstun": 0.32, "knockback": 90.0})
	elif die_face >= 4:
		LuckyBattleFx.shockwave(_host.field, target_node.position + Vector2(0.0, -32.0),
			Color("#6ae1cc"), 115.0, 4.0, 0.22, "lucky_six_arc")
		_host._sfx("crit_snap")
		if hero != null and is_instance_valid(hero):
			var direct_dmg: int = maxi(4, bonus_damage)
			if bool(target_node.get("is_alive")) and target_node.has_method("take_damage"):
				target_node.take_damage(direct_dmg, hero, {"hitstun": 0.22})
			var arc_dmg: int = maxi(5, int(round(float(bonus_damage) * 0.6)))
			for enemy in _host.enemies:
				if enemy == null or enemy == target_node or not is_instance_valid(enemy) or not bool(enemy.is_alive):
					continue
				if enemy.position.distance_to(target_node.position) <= 115.0:
					enemy.take_damage(arc_dmg, hero, {"hitstun": 0.20})
	else:
		_host._sfx("stamp")
		if hero != null and is_instance_valid(hero) and bool(target_node.get("is_alive")) and target_node.has_method("take_damage"):
			var poke_dmg: int = maxi(4, bonus_damage)
			target_node.take_damage(poke_dmg, hero, {"hitstun": 0.16})


func on_hero_dashed(hero) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var dir := Vector2(-1.0 if hero.facing_right() else 1.0, -0.3)
	_host._feedback.feedback(BattleConfig.FX_SMALL, hero.position + Vector2(0.0, -18.0), Color("#9DD8C9"), "dash", dir)
	if _host.vfx != null:
		_host.vfx.play_cue("dash.afterimage", hero.position + Vector2(0.0, -60.0),
			{"facing": hero.facing_right(), "scale": 0.72, "z_index": 16})
		_dash_vfx_timer = 0.055
	if hero == _host.main_hero() and _host._onboarding != null:
		_host._onboarding.on_hero_dashed()


## 蓄力冲击结算：基础伤害随近战攻击力 ×2.5（升级卡后 ×3.5），Boss 按 0.6× 比例结算。
func on_hero_charge_fired(hero) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	# Phase B：释放造型先播，打空也要有完整收尾；伤害与停顿仍只在实际命中时结算。
	if _host.vfx != null:
		_host.vfx.play_charge_release(hero)
	var charge_scale: float = float(hero.get("charge_damage_scale")) if hero.get("charge_damage_scale") != null else 1.0
	var brawler_mult: float = 1.15 if (hero.has_method("synergy_level") and int(hero.synergy_level("brawler")) >= 2) else 1.0
	var base_charge_mult: float = 2.5
	if bool(hero.get("has_charge_shot_upgrade")):
		var cs_star: int = hero.star_of("charge_shot") if hero.has_method("star_of") else 1
		var cs_vals: Dictionary = TraitsType.charge_shot_values(cs_star)
		base_charge_mult = float(cs_vals["mult"])
	var mult: float = base_charge_mult * maxf(1.0, charge_scale) * brawler_mult
	var normal_dmg: int = maxi(BattleConfig.CHARGE_SHOT_DAMAGE, roundi(float(hero.atk_melee) * mult))
	var boss_dmg: int = maxi(BattleConfig.CHARGE_SHOT_BOSS_DAMAGE, roundi(float(normal_dmg) * 0.6))
	var hits := 0
	for enemy in _host.enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		var amount: int = boss_dmg if enemy.is_boss() else normal_dmg
		var hp_before := int(enemy.hp)
		enemy.take_damage(amount, hero, {"guard_break": true, "hitstun": 0.35})
		if int(enemy.hp) < hp_before:
			hits += 1
			_host._feedback.melee_hits[enemy.get_instance_id()] = true
			_host._feedback.flash_white(enemy)
			_host._feedback.squash(enemy, 2)
	var shattered_props := 0
	if _host._stage_hazards != null and _host._stage_hazards.has_method("on_hero_charge_fired"):
		shattered_props = int(_host._stage_hazards.on_hero_charge_fired(hero))
	if hits <= 0:
		_host._sfx("charge_release")
		if shattered_props <= 0:
			_host._sfx("whiff")
			_host._log_event("蓄力冲击落空。", BattleConfig.COLOR_MUTED)
		else:
			_host._log_event("蓄力冲击引爆 %d 处晶簇。" % shattered_props, BattleConfig.COLOR_CYAN)
		return
	_host._feedback.feedback(BattleConfig.FX_LARGE, hero.position + Vector2(0.0, -60.0), Color("#FFF9EA"), "charge_release")
	_host._feedback.add_directional_kick(Vector2(0.0, -1.0), 11.0)
	_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_HEAVY)
	_host._feedback.trigger_hit_flash(false)
	_host._add_combo(1)
	_host._log_event("蓄力冲击命中 %d 个敌人。" % hits, BattleConfig.COLOR_SUCCESS)


## 落地：small 档，脚下一撮灰 + 靴底踏地声。
func on_hero_landed(hero) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	_host._feedback.feedback(BattleConfig.FX_SMALL, hero.position + Vector2(0.0, -6.0), Color("#CCCBC8"), "land")
	if _host.vfx != null:
		_host.vfx.play_cue("jump.land", hero.position + Vector2(0.0, -6.0))


## 手动普攻打中人（T1）：按招式的 hitstop_tier 排分级停顿，并在真实接触点同帧触发声光与挤压。
func on_hero_hit_landed(target_node, _damage: int, hero) -> void:
	var move = hero.current_move() if hero != null and hero.has_method("current_move") else null
	var tier := int(move.hitstop_tier) if move != null else 1
	var hit_index := int(hero.attack_hit_index()) if hero != null and hero.has_method("attack_hit_index") else 1
	var total_hits := int(move.hits) if move != null else 1
	# A5 的前两段仍是 T1，最后一击升 T3：这是 docs/027 允许的唯一表现层升档，不改 .tres。
	var finisher := move != null and String(move.id) == BattleConfig.MOVE_AERIAL and total_hits > 1 and hit_index >= total_hits
	if finisher:
		tier = 3
	if hero == _host.main_hero():
		_hero_attack_watch_hit = true
	var facing_right: bool = bool(hero.facing_right()) if hero != null and hero.has_method("facing_right") else true
	var strike_dir := Vector2(1.0 if facing_right else -1.0, -0.22 if tier >= 2 else -0.08)
	if finisher:
		strike_dir = Vector2(0.45 if facing_right else -0.45, 0.85)
	if target_node != null and is_instance_valid(target_node):
		# 记一笔：这一帧反馈层 scan_damage 走到 on_enemy_hurt 时不要重复发反馈；
		# 白闪与挤压直接在此帧触发，保证和音效 0ms 瞬态、顿帧起点严格同帧咬合。
		_host._feedback.melee_hits[target_node.get_instance_id()] = true
		_host._feedback.flash_white(target_node)
		_host._feedback.squash(target_node, tier)
		var hit_pos := LuckyBattleFx.contact_point(hero, target_node, -90.0)
		_host._feedback.feedback(
			BattleConfig.FX_LARGE if tier >= 3 else (BattleConfig.FX_MEDIUM if tier >= 2 else BattleConfig.FX_SMALL),
			hit_pos,
			Color("#FFF9EA") if tier >= 2 else Color("#6AE1CC"),
			"hit_heavy" if tier >= 2 else "hit_light",
			strike_dir)
		_host._feedback.add_directional_kick(strike_dir, 10.5 if tier >= 3 else (7.2 if tier >= 2 else 3.6))
		if move != null and String(move.id) == "mika_heavy":
			# 保留旧测试依赖的独立 shockwave 节点类型；改到脚下贴地位置并使用重击力量金。
			LuckyBattleFx.shockwave(_host.field, target_node.position + Vector2(0.0, -8.0),
				Color("#F6C85A"), 108.0, 7.0, 0.28)
		if _host.vfx != null and move != null:
			_host.vfx.play_move_hit(String(move.id), target_node, tier, hit_index, hit_pos, facing_right)
		if finisher and hero != null and hero.get("has_air_slam_wave") == true:
			_trigger_air_slam_wave(target_node.position, hero, target_node)
	_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_HEAVY if tier >= 2 else BattleConfig.HIT_STOP_LIGHT)
	if tier >= 2:
		_host._feedback.trigger_hit_flash(false)
	# 连击 +1（T4）。招式的 luck_bonus 是给 T5 招式卡留的加成位，普攻全是 0。
	var bonus := int(move.luck_bonus) if move != null else 0
	_host._add_combo(1 + bonus)
	if hero == _host.main_hero() and _host._onboarding != null:
		var move_id: String = String(move.id) if move != null else ""
		_host._onboarding.on_hero_hit(move_id, int(_host.combo))


## Phase B：起手 cue（脚边 gather / 尘土 / 冲刺残影）+ 0ms 出拳破风音。
func on_hero_attack_started(hero, move_id: String) -> void:
	if hero == _host.main_hero():
		_hero_attack_watch_move = move_id
		_hero_attack_watch_hit = false
		# 出招首帧立刻播破空拳风/腿风，彻底消除按键到发声的滞后感。
		_host._sfx("swing_heavy" if HEAVY_SWING_MOVES.has(move_id) else "whiff")
	if _host.vfx == null or hero == null or not is_instance_valid(hero):
		return
	_host.vfx.play_move_startup(move_id, hero)
	if move_id == BattleConfig.MOVE_DASH_SLASH:
		_dash_slash_vfx_timer = 0.05


## Phase B：每一段判定的主弧。A5 三段按 hit_index 使用三种角度/形状。
func on_hero_attack_sub_hit_started(hero, move_id: String, hit_index: int) -> void:
	if _host.vfx == null or hero == null or not is_instance_valid(hero):
		return
	_host.vfx.play_move_active(move_id, hero, hit_index)


## Phase B：追猎锁定环。
func on_hero_follow_started(hero, target) -> void:
	if _host.vfx == null or hero == null or not is_instance_valid(hero):
		return
	_host.vfx.play_follow_lock(hero, target)


## Phase B：蓄力 gather 脉冲、翻滚残影、冲刺斩残影；全部由战斗 step 驱动。
func tick_vfx_trails(step: float) -> void:
	if _guardian_summon_cd > 0.0:
		_guardian_summon_cd = maxf(0.0, _guardian_summon_cd - step)
	var hero = _host.main_hero()
	if _host.vfx == null or hero == null or not is_instance_valid(hero) or not hero.is_alive:
		_host._projectiles.charge_vfx_timer = 0.0
		_dash_vfx_timer = 0.0
		_dash_slash_vfx_timer = 0.0
		_hero_attack_watch_move = ""
		return
	if _hero_attack_watch_move != "" and hero.attack_state == "":
		_hero_attack_watch_move = ""
		_hero_attack_watch_hit = false
	if hero.is_knocked_down and int(hero._kd_bounces) == 1:
		on_hero_knockdown_bounced(hero, 1)
	_host._projectiles.tick_charge_pulse(step, hero)
	if hero.is_dashing():
		_dash_vfx_timer -= step
		if _dash_vfx_timer <= 0.0:
			_dash_vfx_timer = 0.055
			_host.vfx.play_cue("dash.afterimage", hero.position + Vector2(0.0, -60.0),
				{"facing": hero.facing_right(), "scale": 0.72, "z_index": 16})
	else:
		_dash_vfx_timer = 0.0
	if hero.attack_state != "" and hero.current_move_id() == BattleConfig.MOVE_DASH_SLASH:
		_dash_slash_vfx_timer -= step
		if _dash_slash_vfx_timer <= 0.0:
			_dash_slash_vfx_timer = 0.05
			_host.vfx.play_cue("dash.afterimage", hero.position + Vector2(0.0, -58.0),
				{"facing": hero.facing_right(), "scale": 0.56, "z_index": 16})
	else:
		_dash_slash_vfx_timer = 0.0


## 二期 2B：暴击命中先记到本帧，并叠加硬派破甲鞭响（crit_snap）与接触点高对比碎星。
func on_hero_critical_hit(target_node, _damage: int) -> void:
	if target_node != null and is_instance_valid(target_node):
		_host._feedback.crit_hits[target_node.get_instance_id()] = true
		var hero = _host.main_hero()
		var hit_pos := LuckyBattleFx.contact_point(hero, target_node, -88.0)
		var facing_right: bool = bool(hero.facing_right()) if hero != null and hero.has_method("facing_right") else true
		LuckyBattleFx.burst(_host.field, hit_pos, Color("#FFF9EA"), 14, Vector2(1.0 if facing_right else -1.0, -0.25))
		if _host.vfx != null:
			_host.vfx.play_hit(target_node, 2, hit_pos, {"variant": "player", "facing": facing_right})
		LuckyBattleFx.shockwave(_host.field, target_node.position + Vector2(0.0, -8.0),
			Color("#F6C85A"), 72.0, 5.0, 0.22, "critical_shockwave")
		_host._sfx("crit_snap")
		_host.add_trauma(0.10)
		_host._feedback.trigger_hit_flash(true)
		if hero != null and is_instance_valid(hero) and hero.has_method("synergy_level") \
				and int(hero.synergy_level("lucky")) >= 2:
			_host._add_combo(1)


## 轻量极限闪避（翻滚无敌帧擦过普通敌弹或近战挥击）：薄荷微光 + 轻音 + 1 连击续命。
func on_hero_graze_dodged(hero) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	LuckyBattleFx.burst(_host.field, hero.position + Vector2(0.0, -56.0), Color("#6AE1CC"), 6, Vector2(0.0, -0.5))
	_host._sfx("dash")
	_host._add_combo(1)
	if hero.get("has_dodge_luck_drop") == true and _host._pickups != null:
		var drop_offset := Vector2(-42.0 if bool(hero.facing_right()) else 42.0, 0.0)
		_host._pickups.spawn_pickup(hero.position + drop_offset, "lucky_die")


## 完美闪避后的反击强化一击：叠加青金震波与更脆的暴击反馈。
func on_hero_counter_strike_landed(target_node, _damage: int) -> void:
	if target_node == null or not is_instance_valid(target_node):
		return
	LuckyBattleFx.shockwave(_host.field, target_node.position + Vector2(0.0, -52.0),
		Color("#6AE1CC"), 96.0, 4.5, 0.22, "counter_shockwave")
	_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_HEAVY)
	_host._feedback.trigger_hit_flash(true)
	_host.add_trauma(0.22)


## 滞空主动下劈落地：释放小型薄荷冲击环；持有「坠击震波」词条时扩大范围并群体轻挑空。
func on_hero_air_dive_landed(hero) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	LuckyBattleFx.shockwave(_host.field, hero.position + Vector2(0.0, -10.0),
		Color("#6AE1CC"), 82.0, 4.0, 0.20, "air_dive_shockwave")
	_host._sfx("land")
	if hero.get("has_air_slam_wave") == true:
		_trigger_air_slam_wave(hero.position, hero, null)


func _trigger_air_slam_wave(center: Vector2, hero, exclude_enemy) -> void:
	var slam_star: int = hero.star_of("air_slam_wave") if (hero != null and hero.has_method("star_of")) else 1
	var slam_vals: Dictionary = TraitsType.air_slam_wave_values(slam_star)
	var slam_radius: float = float(slam_vals["radius"])
	var slam_dmg_mult: float = float(slam_vals["dmg_mult"])
	LuckyBattleFx.shockwave(_host.field, center + Vector2(0.0, -14.0),
		Color("#6AE1CC"), slam_radius, 6.0, 0.28, "air_slam_wave")
	_host._sfx("hit_heavy")
	_host.add_trauma(0.26)
	var wave_dmg: int = maxi(6, int(round(float(hero.atk_melee) * 0.85 * slam_dmg_mult)))
	for enemy in _host.enemies:
		if enemy == exclude_enemy or not is_instance_valid(enemy) or not bool(enemy.is_alive):
			continue
		if enemy.position.distance_to(center) <= slam_radius:
			enemy.take_damage(wave_dmg, hero, {"hitstun": 0.28, "knockback": 45.0, "launch": 360.0})
