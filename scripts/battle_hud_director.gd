class_name BattleHudDirector
extends RefCounted
## 战斗 HUD 呈现导演：每帧把控制器状态（关卡 / 波次 / 计时 / 血盾 / 冷却 / 连击 /
## Boss 血条）单向推给 HUD。只做推送，不改任何战斗数值；HUD 不存在时整段跳过。
#
# 控制器保留同名薄委托（白盒测试接口不变）。host 不做强类型，避免类引用环；
# host 方法/属性返回 Variant，派生局部量一律显式标类型，不用 := 推断。

var _host = null


func initialize(host) -> void:
	_host = host


## 每帧推一次（战斗 step 末尾调用）。
func refresh() -> void:
	var hud = _host._hud
	if hud == null:
		return
	hud.set_level(_host.level)
	hud.set_wave(_host.wave_index, _host.WAVES.size())
	hud.set_timer(_host.wave_clock, _host._waves.target_seconds)
	var hero = _host.main_hero()
	if hero != null:
		hud.set_health(hero.hp, hero.max_hp)
		hud.set_shield(hero.shield_total(), 60)
		hud.set_dash(hero.dash_cooldown_left(), hero.dash_cooldown_total())
		hud.set_throw(hero.throw_cooldown_left(), hero.throw_cooldown_total())
		hud.set_heavy(hero.heavy_cooldown_left(), hero.heavy_cooldown_total())
		hud.set_charge_shot(hero.has_charge_shot, hero.is_charging(),
			hero.charge_progress(), hero.charge_cooldown_left(), hero.charge_cooldown_total())
	# 连击必须看得见（T4 验收项）：看不见就没有"再打一下"的动机。
	hud.set_combo(_host.combo, _host.combo_timer / BattleConfig.COMBO_WINDOW)
	# Boss 血条：横贯屏幕顶部的一条细杠，只在 boss 在场时出现。
	# 99 号倒地复活后半段（elapsed >= 0.85s）在 HUD 展示从 0 到 max_hp 的平滑充能过渡，不改 enemy.hp 逻辑值。
	var boss_hp: int = 0
	var boss_max: int = 0
	var boss_name: String = ""
	var boss_recharging: bool = false
	var boss_fill_exact: float = -1.0
	for enemy in _host.enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		if enemy.is_boss():
			boss_hp = int(enemy.hp)
			boss_max = int(enemy.max_hp)
			boss_name = String(enemy.display_name)
			if bool(enemy._reviving):
				var total_revive: float = maxf(0.01, float(enemy.REVIVE_DOWN_TIME))
				var elapsed: float = total_revive - float(enemy._revive_timer)
				if elapsed >= 0.85:
					var charge_ratio: float = clampf((elapsed - 0.85) / 0.90, 0.0, 1.0)
					boss_recharging = true
					boss_fill_exact = charge_ratio * float(boss_max)
					boss_hp = clampi(int(round(boss_fill_exact)), 0, boss_max)
				if elapsed >= 1.10 and String(enemy.enemy_key) == "boss99":
					boss_name = "99 号 · 核心重启中…"
	if hud.has_method("is_boss_bar_suppressed") and bool(hud.is_boss_bar_suppressed()):
		hud.clear_boss()
	elif boss_max > 0:
		hud.set_boss(boss_name, boss_hp, boss_max)
		var boss_block = hud.get("_boss_block")
		if boss_block != null and boss_block.has_method("set_boss_recharge_state"):
			boss_block.set_boss_recharge_state(boss_recharging, boss_fill_exact)
	else:
		hud.clear_boss()
