extends SceneTree
## Phase 3 (P2) 专项测试：
## 1. 第 4 关小 Boss 蛛卫 84 号（boss_lilliput_spider）突进扑击（lunge）预警→冲刺→破绽全链路
## 2. 4 张新增机制词条卡（domino_blast / fireball_ricochet / dodge_reset_heavy / air_slam_wave）抽取与实战触发

const BattleType = preload("res://scripts/realtime_battle.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const FRAME := 1.0 / 60.0

var failures := 0
var checks := 0
var battle = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	_test_spider_lunge_ability()
	_test_new_trait_cards_in_pool()
	_test_dodge_reset_heavy_and_domino_blast()
	_test_fireball_ricochet_and_air_slam_wave()
	battle.queue_free()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)


func _reset_arena():
	battle.restart()
	battle.block_wave_clear = true
	var hero = battle.main_hero()
	hero.position = Vector2(900.0, battle.lane_y(1))
	battle._input.hero_lane_index = 1
	battle._input.use_input_override = true
	battle._input.input_override = Vector2.ZERO
	return hero


func _test_spider_lunge_ability() -> void:
	var spec: Dictionary = RosterType.unit("boss_lilliput_spider")
	_check(String(spec.get("ability", "")) == "lunge", "蛛卫 84 号已配置 lunge 专属能力")
	var hero = _reset_arena()
	var spider = battle._spawn_enemy({"key": "boss_lilliput_spider", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	spider.position = Vector2(1180.0, battle.lane_y(1))
	spider.current_target = hero
	var start_x: float = spider.position.x
	battle._abilities.on_ability_used(spider, "lunge")
	_check(float(spider._lunge_windup) > 0.5, "蛛卫触发 lunge 进入 0.65s 预警蓄力")
	# 推过 0.65s 预警并进入冲刺。
	for _i in range(42):
		spider.tick(FRAME)
	_check(float(spider._lunge_time) > 0.0, "预警结束进入高速直线冲刺")
	# 推完 0.34s 冲刺进入 0.45s 破绽。
	for _i in range(25):
		spider.tick(FRAME)
	_check(spider.position.x < start_x - 200.0, "蛛卫直线高速突进超过 200px")
	_check(float(spider._lunge_recovery) > 0.1, "突进结束后进入破绽窗口供反打")


func _test_new_trait_cards_in_pool() -> void:
	for id in ["domino_blast", "fireball_ricochet", "dodge_reset_heavy", "air_slam_wave"]:
		var card: Dictionary = TraitsType.card_by_id(id)
		_check(not card.is_empty(), "词条卡池包含 %s" % id)


func _test_dodge_reset_heavy_and_domino_blast() -> void:
	var hero = _reset_arena()
	_check(hero.apply_trait("dodge_reset_heavy"), "应用 dodge_reset_heavy 词条")
	_check(hero.apply_trait("domino_blast"), "应用 domino_blast 词条")
	hero._heavy_cooldown = 4.0
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	battle._on_strong_attack_resolved(enemy, true)
	_check(float(hero._heavy_cooldown) <= 0.0, "dodge_reset_heavy 在完美闪避后清零重击冷却")
	# 撞击爆裂炸伤附近第三名敌人。
	var front = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	var mid = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	var near = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(2), "offset": 0.0, "side": 1.0})
	front.position = Vector2(960.0, battle.lane_y(1))
	mid.position = Vector2(1010.0, battle.lane_y(1))
	near.position = Vector2(1040.0, battle.lane_y(2))
	for e in [front, mid, near]:
		e.hp = 200
		e.max_hp = 200
	front.take_damage(10, hero, {"hitstun": 0.35, "knockback": 240.0})
	for _i in range(12):
		front.tick(FRAME)
		mid.tick(FRAME)
		near.tick(FRAME)
	_check(int(near.hp) < 200, "domino_blast 多米诺撞击触发范围薄荷冲击波炸伤邻带敌人")


func _test_fireball_ricochet_and_air_slam_wave() -> void:
	var hero = _reset_arena()
	_check(hero.apply_trait("fireball_ricochet"), "应用 fireball_ricochet 词条")
	_check(hero.apply_trait("air_slam_wave"), "应用 air_slam_wave 词条")
	var e1 = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	var e2 = battle._spawn_enemy({"key": "enemy_gunner", "lane": battle.lane_y(2), "offset": 0.0, "side": 1.0})
	e1.position = Vector2(1050.0, battle.lane_y(1))
	# e2 在 e1 后下方（不在窄前向锥内），但距 e1 < 340px，应被折跃命中。
	e2.position = Vector2(1000.0, battle.lane_y(2) + 80.0)
	var targets: Array = battle._projectiles.throw_targets(hero, Vector2.RIGHT)
	_check(targets.has(e1) and targets.has(e2), "fireball_ricochet 自动折跃锁定附近额外敌人")
	# air_slam_wave 落地震波伤及并轻挑空附近敌人。
	var victim = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(1), "offset": 0.0, "side": 1.0})
	victim.position = Vector2(990.0, battle.lane_y(1))
	victim.hp = 200
	victim.max_hp = 200
	battle._on_hero_air_dive_landed(hero)
	victim.tick(FRAME)
	_check(int(victim.hp) < 200 and victim.is_airborne(), "air_slam_wave 空中下劈落地触发震波伤害并轻挑空敌人")
