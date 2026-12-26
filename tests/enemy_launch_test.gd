extends SceneTree
## 敌人击飞（挑空）无头测试：懒人版 —— 小 boss 不画专属条带，只把图抬起来。
#
## 跑法：
##   godot --headless --script res://tests/enemy_launch_test.gd
#
## 覆盖：杂兵挑空（走专属条带）、小 boss 挑空（抬图 + 锁姿态）、
##       99 号不吃挑空、落地解除姿态锁并进入起身锁。

const EnemyType = preload("res://scripts/battle_enemy.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")

const FRAME := 1.0 / 60.0

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_minion_launch()
	_test_mini_boss_launch()
	_test_mini_boss_pose_lock()
	_test_boss99_not_launched()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _spawn(key: String):
	var enemy := EnemyType.new()
	root.add_child(enemy)
	enemy.setup(RosterType.resolve({"key": key}))
	enemy.position = Vector2(600.0, 0.0)
	return enemy


# ── 杂兵：本来就有专属击飞条带，行为不变 ──────────────────────────


func _test_minion_launch() -> void:
	var enemy = _spawn("enemy_scout")
	_check(enemy.actor.has_independent_action(&"enemy_scout_knockback"),
		"杂兵有专属击飞条带")
	enemy.take_damage(1, null, {"hitstun": 0.3, "launch": 460.0})
	enemy.tick(FRAME)
	_check(enemy.air_height > 0.0, "杂兵被挑空")
	_check(not enemy.actor.is_pose_locked(),
		"杂兵走专属条带，不锁姿态（原有行为不变）")
	enemy.queue_free()


# ── 小 boss：懒人版击飞 ────────────────────────────────────────────


func _test_mini_boss_launch() -> void:
	var enemy = _spawn("boss_v3_foreman")
	_check(enemy.tier == "mini_boss", "工头是小 boss")
	_check(not enemy.actor.has_independent_action(&"boss_v3_foreman_knockback"),
		"小 boss 没有专属击飞条带")
	var ground_y: float = enemy.actor.position.y
	enemy.take_damage(1, null, {"hitstun": 0.3, "launch": 460.0})
	enemy.tick(FRAME)
	_check(enemy.air_height > 0.0, "小 boss 也被挑空")
	_check(enemy.actor.position.y < ground_y - 1.0, "精灵被抬起来了（图往上提）")


func _test_mini_boss_pose_lock() -> void:
	var enemy = _spawn("boss_v3_foreman")
	enemy.take_damage(1, null, {"hitstun": 0.3, "launch": 460.0})
	enemy.tick(FRAME)
	_check(enemy.actor.is_pose_locked(), "浮空时锁住姿态")
	# hurt 只有 3 帧（约 0.3s），浮空约 0.6s：动作早就播完了。
	for _i in range(30):
		enemy.tick(FRAME)
	_check(String(enemy.actor.sprite.animation) != "walk",
		"空中不回走位（不会空中走路）")
	_check(String(enemy.actor.sprite.animation) != "idle",
		"空中不回待机")
	# 落地（落地那一帧就要检查起身锁，再多跑就过期了）
	var landed := false
	for _i in range(300):
		enemy.tick(FRAME)
		if enemy.air_height <= 0.0:
			landed = true
			break
	_check(landed, "落回地面")
	_check(not enemy.actor.is_pose_locked(), "落地解除姿态锁")
	_check(enemy._getup_lock > 0.0, "落地进入起身锁")
	enemy.queue_free()


# ── 99 号：重装单位，不吃挑空 ──────────────────────────────────────


func _test_boss99_not_launched() -> void:
	var enemy = _spawn("boss99")
	enemy.take_damage(1, null, {"hitstun": 0.3, "launch": 460.0})
	enemy.tick(FRAME)
	_check(enemy.air_height <= 0.0, "99 号不吃挑空")
	_check(not enemy.actor.is_pose_locked(), "99 号没有姿态锁")
	enemy.queue_free()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
