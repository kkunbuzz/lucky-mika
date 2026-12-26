extends SceneTree
## 1B 投掷火球的无头逻辑测试。
#
# 跑法：
#   godot --headless --script res://tests/throw_skill_test.gd
#
# 覆盖：6 秒冷却、软锁优先远程、穿透目标顺序、伤害衰减、远程 3 倍、Boss 减半。

const BattleType = preload("res://scripts/realtime_battle.gd")
const ProjectileType = preload("res://scripts/battle_projectile.gd")

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_cooldown()
	_test_soft_lock_and_projectile()
	_test_damage_scaling()
	print("THROW TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _make_battle():
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	return battle


func _test_cooldown() -> void:
	var battle = _make_battle()
	var hero = battle.main_hero()
	_check(hero.throw_ready(), "开局投掷可用")
	_check(hero.begin_throw(), "第一次投掷能出手")
	_check(not hero.throw_ready(), "出手后进入冷却")
	_check(is_equal_approx(hero.throw_cooldown_left(), 6.0), "冷却 6 秒")
	hero.tick(6.0)
	_check(hero.throw_ready(), "冷却走完恢复可用")
	_check(battle.throw_skill(), "场上没有敌人时也能朝面向丢出")
	_check(battle.projectiles[0].direction == Vector2.RIGHT, "空场火球沿面向直飞")
	battle.queue_free()


func _test_soft_lock_and_projectile() -> void:
	var battle = _make_battle()
	var hero = battle.main_hero()
	hero.position = Vector2(240.0, 0.0)
	var gunner = battle._spawn_enemy({"key": "enemy_gunner"})
	gunner.position = hero.position + Vector2(320.0, 0.0)
	var worker = battle._spawn_enemy({"key": "enemy_worker"})
	worker.position = hero.position + Vector2(80.0, 0.0)
	var far_worker = battle._spawn_enemy({"key": "enemy_worker"})
	far_worker.position = hero.position + Vector2(420.0, 0.0)
	_check(gunner.is_ranged(), "78 号是远程单位")
	_check(battle.throw_skill(), "有敌人时投掷出手")
	_check(battle.projectiles.size() == 1, "生成一颗火球")
	var projectile = battle.projectiles[0]
	_check(not projectile.hostile, "火球属于我方")
	_check(projectile.targets.size() == 2, "穿透带出远程身后的第二目标")
	_check(projectile.targets[0] == gunner, "软锁优先远程而不是最近的近战")
	_check(projectile.targets[1] == far_worker, "穿透顺着飞行方向，不回头打身前的近战")
	_check(projectile.pierce == 2, "基础穿透 2 个目标")
	_check(projectile.damage_scales.size() == 3, "伤害衰减表 100/70/50")
	_check(projectile.ranged_multiplier == 3.0, "远程 3 倍")
	_check(projectile.boss_multiplier == 0.5, "Boss 减半")
	_check(not battle.throw_skill(), "冷却中不能连发")
	battle.queue_free()


func _test_damage_scaling() -> void:
	var battle = _make_battle()
	var gunner = battle._spawn_enemy({"key": "enemy_gunner"})
	var boss = battle._spawn_enemy({"key": "boss_tv"})
	var projectile = ProjectileType.new()
	projectile.damage = 10
	projectile.damage_scales = [1.0, 0.7, 0.5]
	projectile.ranged_multiplier = 3.0
	projectile.boss_multiplier = 0.5
	_check(projectile._damage_for(gunner) == 30, "第一发远程 10×3=30")
	projectile._hits_done = 1
	_check(projectile._damage_for(gunner) == 21, "第二发 10×70%×3=21")
	projectile._hits_done = 2
	_check(projectile._damage_for(gunner) == 15, "第三发 10×50%×3=15")
	projectile._hits_done = 0
	_check(projectile._damage_for(boss) == 5, "Boss 10×50%=5")
	projectile.free()
	battle.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)
