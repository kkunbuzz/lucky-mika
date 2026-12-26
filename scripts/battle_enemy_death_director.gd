class_name BattleEnemyDeathDirector
extends RefCounted
## 敌人死亡结算导演：击杀停顿、击杀护盾、攻击名额回池、战报、击杀反馈与 Boss 残骸 VFX。
#
# 控制器保留同名薄委托（白盒测试与单位工厂的信号接线不变）。host 不做强类型，
# 避免类引用环；host 方法返回 Variant，派生局部量一律显式标类型。

const TraitsType = preload("res://scripts/battle_traits.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func on_enemy_died(enemy) -> void:
	var is_boss: bool = enemy.has_method("is_boss") and enemy.is_boss()
	# 击杀是最重的一档停顿（T2）：普通击杀 0.12s，Boss 击杀加码到 0.15s。
	_host._feedback.request_hit_stop(BattleConfig.HIT_STOP_BOSS_KILL if is_boss else BattleConfig.HIT_STOP_KILL)
	var hero = _host.main_hero()
	if hero != null and is_instance_valid(hero) and hero.is_alive and hero.has_kill_shield:
		var ks_star: int = hero.star_of("kill_shield") if hero.has_method("star_of") else 1
		var ks_vals: Dictionary = TraitsType.kill_shield_values(ks_star)
		hero.grant_shield(int(ks_vals["amount"]), int(ks_vals["cap"]), 0.0, "kill_shield")
	# 名额立刻回池（T3）。敌人自己 _die() 里也还了一次，这里是第二道保险。
	_host.release_attack_slot(enemy)
	var killer := String(enemy.get_last_attacker())
	if killer == "":
		_host._log_event("%s 被击溃。" % enemy.display_name, BattleConfig.COLOR_SUCCESS)
	else:
		_host._log_event("%s 击溃了 %s。" % [killer, enemy.display_name], BattleConfig.COLOR_SUCCESS)
	# 击杀是 large 档：改用终结重击闷响 kill_thud，并顺击飞方向喷射像素爆点与推镜冲击。
	var away := Vector2.UP
	if hero != null and is_instance_valid(hero):
		away = Vector2(1.0 if hero.position.x <= enemy.position.x else -1.0, -0.35)
	_host._feedback.feedback(BattleConfig.FX_LARGE, enemy.position + Vector2(0.0, -80.0), Color("#FFF9EA"), "kill_thud", away)
	_host._feedback.add_directional_kick(away, 11.5)
	# 机械残骸爆炸：Boss 用双倍碎片与烟雾大爆点，普通机器人用标准零件四散爆点。
	if _host.vfx != null:
		if is_boss:
			_host.vfx.play_boss_death(enemy)
		else:
			_host.vfx.play_cue("explosion.enemy", enemy.position + Vector2(0.0, -32.0), {"z_index": 19, "scale": 0.92})
