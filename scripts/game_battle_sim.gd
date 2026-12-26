class_name GameBattleSim
extends RefCounted
## 旧回合制战斗模拟：队伍编成、回合循环、Boss 回合技、攻击/治疗与倒地清理。
#
# 说明：整段只由 start_battle() 驱动，而 start_battle 只有 tests/run_tests.gd 与
# tests/balance_sim.gd 在调，实时战斗流程不经过这里——本轮只搬不删，是否清理留待用户决定。
# host（scripts/game_model.gd）保留全部字段、常量与同名薄委托，白盒测试接口不变。
# host 不做强类型：字段/常量/方法一律经 _host.XXX 访问，返回 Variant，
# 派生局部量必须显式标类型（不能写 :=）。

const EnemyRosterType = preload("res://scripts/enemy_roster.gd")

var _host_ref: WeakRef = null
var _host:
	get:
		return _host_ref.get_ref() if _host_ref != null else null


func initialize(host) -> void:
	# 用 WeakRef 打破 LuckyMikaGame(RefCounted) 与子模块之间的循环引用，避免退出时泄漏 ObjectDB。
	_host_ref = weakref(host) if host != null else null


func build_party() -> Array[Dictionary]:
	var party: Array[Dictionary] = []
	var unlocked: Dictionary = _host.unlocked
	var stats: Dictionary = _host.stats
	var permanent_shield: int = _host.permanent_shield
	var pending_shield: int = _host.pending_shield
	var pending_heal: int = _host.pending_heal
	if bool(unlocked["mika"]):
		party.append({
			"hero": "mika",
			"name": "米卡",
			"role": "atk",
			"atk": int(stats["mika_atk"]),
			"hp": 36,
			"max_hp": 36,
			"shield": 0,
		})
	if bool(unlocked["shark"]):
		var tank_shield := permanent_shield
		tank_shield += pending_shield
		if int(stats["shark_def"]) >= 3:
			tank_shield += 8
		party.append({
			"hero": "shark",
			"name": "鲨鲨",
			"role": "tank",
			"atk": int(stats["shark_atk"]),
			"def": int(stats["shark_def"]),
			"hp": 72,
			"max_hp": 72,
			"shield": tank_shield,
		})
	if bool(unlocked["dog"]):
		party.append({
			"hero": "dog",
			"name": "哈士奇",
			"role": "atk",
			"atk": int(stats["dog_atk"]),
			"hp": 44,
			"max_hp": 44,
			"shield": 0,
		})
	if bool(unlocked["cat"]):
		party.append({
			"hero": "cat",
			"name": "黑猫",
			"role": "healer",
			"heal": int(stats["cat_heal"]),
			"atk": 1,
			"hp": 34,
			"max_hp": 34,
			"shield": 0,
		})
	if pending_heal > 0:
		for unit in party:
			unit["hp"] = mini(int(unit["max_hp"]), int(unit["hp"]) + pending_heal)
	return party


func simulate_battle() -> Dictionary:
	var party: Array[Dictionary] = build_party()
	var enemies: Array[Dictionary] = _host._make_enemies()
	var log: Array[String] = []
	var round_number := 0
	var wave: int = _host.wave
	var level: int = _host.level
	var stats: Dictionary = _host.stats
	var has_boss := wave == 3 and EnemyRosterType.boss_for_level(level) != ""
	var boss: Dictionary = enemies[0] if has_boss else {}

	while round_number < 60 and not party.is_empty() and not enemies.is_empty():
		round_number += 1
		log.append("── 第 %d 回合 ──" % round_number)

		if has_boss:
			apply_boss_round_start(boss, round_number, log, enemies, party)

		for unit in party:
			if int(unit["hp"]) <= 0:
				continue
			if String(unit.get("role", "")) == "healer":
				heal_party(unit, party, log)
				continue
			var target_index := first_alive_enemy_index(enemies)
			if target_index < 0:
				break
			attack_enemy(unit, enemies[target_index], log)
			if String(unit.get("hero", "")) == "mika" and int(stats["mika_atk"]) >= 4:
				var next_index := first_alive_enemy_index(enemies)
				if next_index >= 0 and next_index != target_index:
					attack_enemy(unit, enemies[next_index], log, 0.5, "穿透")
			if String(unit.get("hero", "")) == "dog" and int(stats["dog_atk"]) >= 4 and round_number % 2 == 0:
				var combo_index := first_alive_enemy_index(enemies)
				if combo_index >= 0:
					attack_enemy(unit, enemies[combo_index], log, 0.6, "连咬")
			remove_defeated(enemies, log)

		if enemies.is_empty():
			break

		if has_boss:
			apply_boss_round_attack(boss, round_number, log, enemies, party)

		for enemy in enemies:
			if int(enemy["hp"]) <= 0:
				continue
			var attack_count := 1
			if String(enemy.get("kind", "")) == "military" and round_number % 2 == 0:
				attack_count = 2
				log.append("%s启动连射协议。" % enemy.get("name", "远程小 boss"))
			for _attack in range(attack_count):
				attack_party(enemy, party, log)
				remove_defeated(party, log)
				if party.is_empty():
					break

		remove_defeated(party, log)
		remove_defeated(enemies, log)

	var won := enemies.is_empty() and not party.is_empty()
	log.append("✅ 队伍守住了！" if won else "❌ 队伍被击溃。")
	return {
		"won": won,
		"log": log,
		"party": party,
		"enemies": enemies,
	}


func apply_boss_round_start(boss: Dictionary, round_number: int, log: Array[String], _enemies: Array, _party: Array) -> void:
	var kind := String(boss.get("kind", "elite"))
	match kind:
		"doctor":
			if int(boss["hp"]) > 0 and int(boss["hp"]) < int(boss["max_hp"]):
				var healed := mini(4, int(boss["max_hp"]) - int(boss["hp"]))
				boss["hp"] = int(boss["hp"]) + healed
				if healed > 0:
					log.append("%s修复自身 %d 点生命。" % [boss.get("name", "小 boss"), healed])
		"ninety_one":
			if round_number % 4 == 0:
				boss["shield"] = int(boss.get("shield", 0)) + 5
				log.append("99号启动稳定协议：获得 5 点护盾。")
		"ninety_two":
			if round_number % 3 == 0:
				log.append("99号把孤独转化为攻击参数。")


func apply_boss_round_attack(boss: Dictionary, round_number: int, log: Array[String], _enemies: Array, _party: Array) -> void:
	var kind := String(boss.get("kind", "elite"))
	match kind:
		"tv":
			if round_number % 3 == 0:
				boss["shield"] = int(boss.get("shield", 0)) + 4
				log.append("%s临时获得 4 点护盾。" % boss.get("name", "小 boss"))
		"police":
			if round_number == 1:
				log.append("%s扫描队伍，锁定最大生命值单位。" % boss.get("name", "小 boss"))
		"ninety_two":
			boss["atk"] = int(boss["atk"]) + 1
			if round_number % 3 == 0:
				log.append("99号核心持续升温，攻击力提升。")


func attack_enemy(unit: Dictionary, enemy: Dictionary, log: Array[String], scale: float = 1.0, prefix: String = "") -> void:
	if int(enemy["hp"]) <= 0:
		return
	var raw_damage := maxi(1, int(float(unit.get("atk", 1)) * scale))
	var damage := raw_damage
	var shield := int(enemy.get("shield", 0))
	if shield > 0:
		var absorbed := mini(shield, damage)
		enemy["shield"] = shield - absorbed
		damage -= absorbed
	enemy["hp"] = maxi(0, int(enemy["hp"]) - damage)
	var tag := "" if prefix == "" else "（%s）" % prefix
	log.append("%s → %s%s 造成 %d 点伤害" % [String(unit["name"]), String(enemy["name"]), tag, raw_damage])


func attack_party(enemy: Dictionary, party: Array, log: Array[String]) -> void:
	var target: Dictionary = {}
	for unit in party:
		if String(unit.get("role", "")) == "tank" and int(unit["hp"]) > 0:
			target = unit
			break
	if target.is_empty():
		for unit in party:
			if int(unit["hp"]) > 0:
				target = unit
				break
	if target.is_empty():
		return
	var damage := maxi(1, int(enemy["atk"]))
	if String(target.get("role", "")) == "tank":
		damage = maxi(1, damage - int(target.get("def", 0)))
	var shield := int(target.get("shield", 0))
	if shield > 0:
		var absorbed := mini(shield, damage)
		target["shield"] = shield - absorbed
		damage -= absorbed
	target["hp"] = maxi(0, int(target["hp"]) - damage)
	log.append("%s → %s 造成 %d 点伤害" % [String(enemy["name"]), String(target["name"]), mini(int(enemy["atk"]), damage + int(target.get("shield", 0)))])


func heal_party(healer: Dictionary, party: Array, log: Array[String]) -> void:
	var amount := int(healer.get("heal", 1))
	var targets: Array[Dictionary] = []
	var best: Dictionary = {}
	var missing_best := 0
	for unit in party:
		if int(unit["hp"]) <= 0:
			continue
		var missing := int(unit["max_hp"]) - int(unit["hp"])
		if missing > missing_best:
			missing_best = missing
			best = unit
	if best.is_empty():
		return
	targets.append(best)
	var stats: Dictionary = _host.stats
	if int(stats["cat_heal"]) >= 4:
		for unit in party:
			if unit != best and int(unit["hp"]) > 0 and int(unit["hp"]) < int(unit["max_hp"]):
				targets.append(unit)
				break
	for target in targets:
		var before := int(target["hp"])
		target["hp"] = mini(int(target["max_hp"]), before + amount)
		var healed := int(target["hp"]) - before
		if healed > 0:
			log.append("黑猫为 %s 恢复了 %d 点生命。" % [String(target["name"]), healed])


func first_alive_enemy_index(enemies: Array) -> int:
	for i in range(enemies.size()):
		if int(enemies[i]["hp"]) > 0:
			return i
	return -1


func remove_defeated(units: Array, log: Array[String]) -> void:
	for i in range(units.size() - 1, -1, -1):
		var unit: Dictionary = units[i]
		if int(unit["hp"]) <= 0:
			log.append("%s 失去战斗能力。" % String(unit["name"]))
			if unit.has("hero") or unit.has("kind"):
				units.remove_at(i)
