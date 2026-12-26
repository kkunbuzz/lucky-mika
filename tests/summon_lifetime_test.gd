extends SceneTree
## 召唤物持续一轮（本波）生命周期回归：
##   1. 召唤物默认 lifetime == 0.0，持续整波作战（超过 15 秒也不会提前消失）；
##   2. 本波清空时统一退场回收，不污染下一波；
##   3. 波间商店（intermission）里新召唤的宠物保留到下一波完整参战，直到下一波清场再退场；
##   4. 显式写入 lifetime > 0.0 的定时回收与词条文案、PixelLab 战斗道具贴图均完整生效。

const BattleType = preload("res://scripts/realtime_battle.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const PickupType = preload("res://scripts/battle_pickup_director.gd")

const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_wave_duration_and_dismissal()
	await _test_explicit_lifetime_compat()
	_test_copy_and_prop_textures()
	print("SUMMON LIFETIME TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_wave_duration_and_dismissal() -> void:
	var battle = BattleType.new()
	battle.size = Vector2(1600.0, 720.0)
	root.add_child(battle)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	battle.wave_spawn_index = battle._current_wave.size()
	battle.block_wave_clear = true

	_check(battle.heroes.size() == 1, "开局只有米卡")
	battle.summon("shark")
	_check(battle.heroes.size() == 2, "鲨鲨已召唤")
	var shark = battle.heroes[1]
	_check(is_equal_approx(float(shark.lifetime), 0.0), "召唤物默认按本波持续（lifetime == 0.0）")
	_check(battle._active_summons().size() == 1, "活跃召唤物列表正常识别本波宠物")

	# 连续推进 20 秒（超过旧 15 秒上限）：只要本波没结束且没阵亡，宠物应一直在场。
	for _i in range(40):
		battle._process(0.5)
	_check(is_instance_valid(shark) and shark.is_alive and battle.heroes.size() == 2,
		"推进 20 秒后宠物仍留在场内，不再 15 秒消失")

	# 清空本波触发 wave_cleared：本波宠物统一退场。
	battle.block_wave_clear = false
	battle._process(FRAME)
	_check(battle.state == "intermission", "无敌人时本波正常清空进入波间商店")
	_check(battle.heroes.size() == 1 and battle._active_summons().is_empty(),
		"本波清空后在场宠物统一退场清理")
	await process_frame
	_check(not is_instance_valid(shark), "退场宠物节点已释放")

	# 在波间商店（intermission）购买宠物，关店进入下一波后应保留完整参战。
	battle.summon("cat")
	_check(battle._active_summons().size() == 1, "波间商店召唤小白猫成功入场")
	battle.resume_next_wave()
	_check(battle.state == "running" and battle._active_summons().size() == 1,
		"进入下一波后波间新买的宠物留场参战")
	battle.queue_free()


func _test_explicit_lifetime_compat() -> void:
	var battle = BattleType.new()
	battle.size = Vector2(1600.0, 720.0)
	root.add_child(battle)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	battle.wave_spawn_index = battle._current_wave.size()
	battle.block_wave_clear = true

	var dog = battle.summon("dog")
	dog.lifetime = 0.2
	for _frame in range(int(ceil(0.25 / FRAME))):
		if battle.state != "running":
			break
		battle._process(FRAME)
		if not is_instance_valid(dog):
			break
	_check(not is_instance_valid(dog) or not dog.is_alive, "显式设置 lifetime > 0 时仍兼容定时回收")
	await process_frame
	battle._feedback.prune_invalid_units()
	_check(battle.heroes.size() == 1, "失效召唤物从队伍清理")
	battle.queue_free()


func _test_copy_and_prop_textures() -> void:
	for card_id in ["summon_dog", "summon_shark", "summon_cat"]:
		var card: Dictionary = TraitsType.card_by_id(card_id)
		var card_name := String(card.get("name", ""))
		var card_desc := String(card.get("desc", ""))
		_check(card_name.contains("持续本波") and not card_name.contains("秒"),
			"词条 %s 标题已对齐持续本波：%s" % [card_id, card_name])
		_check(card_desc.contains("本波结束"),
			"词条 %s 描述已对齐本波持续" % card_id)

	# 校验 PixelLab 成品战斗道具与 1~6 面近战骰全部入库且可加载。
	_check(PickupType.load_prop_texture(PickupType.CRATE_TEX_PATH) != null, "补给箱 PixelLab 贴图可加载")
	_check(PickupType.load_prop_texture(PickupType.MEDKIT_TEX_PATH) != null, "箱内医药 PixelLab 贴图可加载")
	_check(PickupType.load_prop_texture(PickupType.LUCKY_DIE_TEX_PATH) != null, "地面幸运骰 PixelLab 贴图可加载")
	for face in range(1, 7):
		_check(LuckyBattleFx._load_melee_die_texture(face) != null,
			"近战幸运骰第 %d 面 PixelLab 贴图可加载" % face)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	push_error("FAIL: " + label)
