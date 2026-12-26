extends SceneTree
## PC 实时战斗的无头逻辑测试（docs/022 §5）。
#
# 跑法：
#   godot --headless --script res://tests/realtime_battle_test.gd
#
# 覆盖：波次推进、波间商店的接续、词条生效、召唤、跳跃与翻滚无敌帧。

const BattleType = preload("res://scripts/realtime_battle.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const SceneType = preload("res://scripts/parallax_scenes.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")

const FRAME := 1.0 / 60.0
const MAX_SECONDS := 180.0

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_trait_pool()
	_test_finite_wave_integration()
	_test_melee_distance_guard()
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	# 手动驱动 _process，避免引擎帧率再叠一层。
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()

	_check(battle.heroes.size() == 1, "场上只有米卡一人")
	_check(battle.WAVES.size() == 3, "时间轴是三波")

	# 闭包按值捕获，所以计数器要放在字典里（引用类型）。
	var stats := {"waves": 0}
	battle.wave_cleared.connect(func(_index: int, _is_last: bool) -> void: stats["waves"] += 1)

	var hero = battle.main_hero()
	_check(hero != null, "米卡已就位")
	_check(hero.role == "melee", "米卡是纯近战角色")
	_check(is_equal_approx(hero.attack_range, 150.0), "米卡近战索敌距离为 150")
	_test_projection_and_enemy_scale(battle)
	_test_32pct_framing()
	_test_follow_input()
	_test_follow_cancellation()
	_test_discrete_lanes()
	_test_spawn_and_wall()
	_test_lane_separation()
	_test_lane_holding()
	_test_space_budget_and_identity()
	_test_level_10_pure_boss()

	var hp_before := int(hero.hp)
	var max_hp_before := int(hero.max_hp)
	var speed_before := float(hero.move_speed)
	var melee_atk_before := int(hero.atk_melee)

	# 跳跃与翻滚（位移 + 无敌帧）。
	_check(hero.jump(), "米卡能起跳")
	battle._process(FRAME)
	_check(hero.jump_height > 0.0, "跳跃高度由代码驱动")
	_check(hero.dash(Vector2.RIGHT), "米卡能翻滚")
	_check(hero.is_invulnerable, "翻滚期间有无敌帧")
	hero.take_damage(50)
	_check(int(hero.hp) == hp_before, "无敌帧期间不掉血")

	# 四方向移动：左右沿路，前后换带。
	battle.use_input_override = true
	var move_from: Vector2 = hero.position
	battle.input_override = Vector2(1.0, 0.0)
	battle._process(FRAME)
	_check(hero.position.x > move_from.x, "左右移动生效")
	var lane_from: float = hero.position.y
	battle.input_override = Vector2(0.0, 1.0)
	battle._process(FRAME)
	_check(hero.position.y > lane_from, "前后换带生效")
	battle.input_override = Vector2.ZERO

	# 2.5D：影子、深度排序、伪 3D 缩放。
	_check(hero.get_node_or_null("Shadow") != null, "米卡脚下有影子")
	_check(battle.field != null and battle.field.y_sort_enabled, "战场开了深度排序")
	_check(battle._perspective_scale(70.0) > battle._perspective_scale(-100.0), "越靠近镜头画得越大")
	_test_foreground_alignment(battle)

	# 词条生效：指定买一张，确定性验证。
	battle.apply_trait("melee_damage")
	_check(int(hero.atk_melee) == melee_atk_before + 1, "近战伤害 +1")
	battle.apply_trait("summon_shark")
	_check(battle.heroes.size() == 2, "召唤词条把助战拉进战场")

	var frames := int(MAX_SECONDS / FRAME)
	var shop_visits := 0
	var throw_timer := 0.0
	for frame in range(frames):
		if battle.state == "intermission":
			# 模拟一次商店结算：买得起就买最便宜的一张，然后继续下一波。
			shop_visits += 1
			var cards := TraitsType.pick_cards(battle.owned_traits, 3, 0.5)
			for card in cards:
				var price := int(card.get("price", 99))
				if price <= 12:
					battle.apply_trait(String(card.get("id", "")))
					break
			battle.resume_next_wave()
			continue
		if battle.state != "running":
			break
		# 纯近战改版后不能再站桩：朝最近的敌人推进，并定期投火球。
		var sim_hero = battle.main_hero()
		if sim_hero != null and sim_hero.is_alive:
			var chase = battle._nearest_enemy(sim_hero.position)
			if chase == null:
				battle.input_override = Vector2.RIGHT
			else:
				# 2.5D：纯近战必须同时追 x 和换带；离散带下按带索引对齐，不再连续推 y。
				var delta: Vector2 = chase.position - sim_hero.position
				var target_lane: int = battle.lane_index_of_y(chase.position.y)
				var lane_dir: float = float(clampi(target_lane - battle._input.hero_lane_index, -1, 1))
				battle.input_override = Vector2(signf(delta.x), lane_dir)
				# 米卡是纯手动近战：同带且进入索敌距离就按 J，连招缓冲交给 attack_input。
				if target_lane == battle._input.hero_lane_index 						and chase.position.x >= sim_hero.position.x - 20.0 						and absf(delta.x) <= sim_hero.attack_range:
					sim_hero.attack_input()
			throw_timer -= FRAME
			if throw_timer <= 0.0 and battle.throw_skill():
				throw_timer = 6.0
		battle._process(FRAME)

	var waves_cleared := int(stats["waves"])
	_check(waves_cleared >= 2, "至少打完两波（收到 %d 次 wave_cleared）" % waves_cleared)
	_check(shop_visits == waves_cleared, "每一波结束都进一次商店（商店 %d 次 / 波 %d 次）" % [shop_visits, waves_cleared])
	var hero_after = battle.main_hero()
	_check(battle.owned_traits.size() > 0, "买到了词条：%s" % str(battle.owned_traits))
	_check(battle.state != "running", "战斗分出胜负（state=%s）" % battle.state)
	_check(battle.owned_traits.size() > 0, "买到了词条：%s" % str(battle.owned_traits))

	print("BATTLE: state=%s 用时 %.1fs 波数=%d 词条=%d 血量 %d/%d" % [
		battle.state,
		battle.battle_clock,
		waves_cleared,
		battle.owned_traits.size(),
		int(battle.main_hero().hp),
		int(battle.main_hero().max_hp),
	])
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


## 离散 4 带：点按一下只换一条带，长按有节奏连换，到边夹住，落点精确。
func _test_discrete_lanes() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	battle.wave_spawn_index = battle._current_wave.size()  # 冻结时间轴，只测手动刷的敌人
	battle.block_wave_clear = true  # 空场也不许自动判清波，单测自己控制节奏
	var hero = battle.main_hero()
	_check(BattleConfig.BATTLE_LANE_COUNT == 3, "战场固定 3 条带")
	_check(BattleConfig.BATTLE_LANE_Y == [-35.0, 14.0, 62.0], "32% 路面下三条带按 48.5px 等距分布")
	_check(is_equal_approx(hero.position.x, BattleConfig.HERO_START_X), "关卡开始米卡在战场中段")
	_check(is_equal_approx(hero.position.y, battle.lane_y(BattleConfig.HERO_START_LANE)), "米卡出生在起始带")
	for lane_y_value in BattleConfig.BATTLE_LANE_Y:
		_check(lane_y_value >= BattleConfig.ROAD_FAR_Y and lane_y_value <= BattleConfig.ROAD_NEAR_Y,
			"带 y 落在路面纵深内")
	battle.use_input_override = true
	var start_index: int = battle._input.hero_lane_index
	battle.input_override = Vector2(0.0, 1.0)
	battle._process(FRAME)
	battle.input_override = Vector2.ZERO
	_check(battle._input.hero_lane_index == start_index + 1, "点按向下只换一条带")
	var sliding_seen := false
	for _frame in range(20):
		battle._process(FRAME)
		if hero.lane_sliding:
			sliding_seen = true
	_check(sliding_seen, "换带滑步期间标记为滑步状态（播走路动画）")
	_check(battle._input.hero_lane_index == start_index + 1, "松手后不会连换到下一条带")
	_check(is_equal_approx(hero.position.y, battle.lane_y(start_index + 1)), "滑步精确落在带 y 上")
	_check(not hero.lane_sliding, "落到带中心后滑步标记清除，回待机")
	battle.input_override = Vector2(0.0, 1.0)
	for _frame in range(90):
		battle._process(FRAME)
	battle.input_override = Vector2.ZERO
	_check(battle._input.hero_lane_index == BattleConfig.BATTLE_LANE_COUNT - 1, "长按一路换到最近带并夹住")
	battle.input_override = Vector2(0.0, 1.0)
	for _frame in range(30):
		battle._process(FRAME)
	battle.input_override = Vector2.ZERO
	_check(battle._input.hero_lane_index == BattleConfig.BATTLE_LANE_COUNT - 1, "最近带上继续按后不越界")
	battle.input_override = Vector2(0.0, -1.0)
	for _frame in range(120):
		battle._process(FRAME)
	battle.input_override = Vector2.ZERO
	_check(battle._input.hero_lane_index == 0, "长按向上回到最远带")
	battle.queue_free()


## 刷新点随镜头在左右两侧移动；玩家在中间区域应战，不再有“前排敌人墙”。
func _test_spawn_and_wall() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	battle.wave_spawn_index = battle._current_wave.size()  # 冻结时间轴，只测手动刷的敌人
	battle.block_wave_clear = true  # 空场也不许自动判清波，单测自己控制节奏
	var hero = battle.main_hero()
	battle._process(FRAME)  # 先跑一帧，让战场把边界下发给米卡
	var half_visible: float = (battle.size.x * 0.5) / battle.battle_zoom()
	var right_edge_world: float = hero.position.x + half_visible + BattleConfig.ENEMY_SPAWN_GAP
	var left_edge_world: float = hero.position.x - half_visible - BattleConfig.ENEMY_SPAWN_GAP
	var first = battle._spawn_enemy({"key": "enemy_worker", "lane": 0.0, "side": 1.0})
	_check(BattleConfig.BATTLE_LANE_Y.has(first.position.y), "敌人出生 y 吸附在离散带上")
	_check(first.position.x >= right_edge_world - 0.01, "右侧敌人从画面右沿外进场")
	var left_enemy = battle._spawn_enemy({"key": "enemy_scout", "lane": 0.0, "side": -1.0})
	_check(left_enemy.position.x <= left_edge_world + 0.01, "左侧敌人从画面左沿外进场")
	_check(hero.max_x >= BattleConfig.FIELD_WORLD_RIGHT - 41.0, "米卡不再被前排敌人卡成硬墙")
	var spawn_before: float = battle._spawn_director.edge_spawn_x(1.0)
	hero.position.x += 300.0
	battle._process(FRAME)
	var spawn_after: float = battle._spawn_director.edge_spawn_x(1.0)
	_check(spawn_after > spawn_before + 250.0, "米卡推进后两侧刷新点随镜头右移")
	var second = battle._spawn_enemy({"key": "enemy_guard", "lane": first.position.y, "side": 1.0})
	_check(second.position.x >= first.position.x + BattleConfig.SAME_LANE_GAP - 0.01, "同带右侧新怪在旧怪右侧排队")
	battle.queue_free()


## 同带敌人横向挤开到带队间距，隔带不参与挤位（直接调分离函数，避开 AI 走位干扰）。
func _test_lane_separation() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.restart()
	battle.wave_spawn_index = battle._current_wave.size()  # 冻结时间轴，只测手动刷的敌人
	battle.block_wave_clear = true  # 空场也不许自动判清波，单测自己控制节奏
	var hero = battle.main_hero()
	var near_lane_y: float = battle.lane_y(2)
	var first = battle._spawn_enemy({"key": "enemy_worker", "lane": near_lane_y})
	var second = battle._spawn_enemy({"key": "enemy_worker", "lane": near_lane_y})
	first.position = Vector2(hero.position.x + 400.0, near_lane_y)
	second.position = Vector2(hero.position.x + 400.0, near_lane_y)
	for _frame in range(60):
		battle._separate_enemies(FRAME)
	_check(absf(first.position.x - second.position.x) >= BattleConfig.SAME_LANE_GAP - 2.0, "同带敌人被挤开到带队间距")
	var far_lane_y: float = battle.lane_y(0)
	var cross = battle._spawn_enemy({"key": "enemy_scout", "lane": far_lane_y})
	cross.position = Vector2(hero.position.x + 400.0, far_lane_y)
	var cross_x: float = cross.position.x
	battle._separate_enemies(FRAME)
	_check(is_equal_approx(cross.position.x, cross_x), "隔带敌人不参与横向挤位")
	battle.queue_free()



## 敌人守住自己的出生带推进：守带目标与米卡当前带无关；只有贴脸的名额持有者才换带。
func _test_lane_holding() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	battle.wave_spawn_index = battle._current_wave.size()
	battle.block_wave_clear = true
	battle.use_input_override = true
	battle.input_override = Vector2.ZERO
	var hero = battle.main_hero()
	var squad := []
	for lane_index in range(battle.lane_count()):
		var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": battle.lane_y(lane_index)})
		enemy.hp = 99999
		enemy.max_hp = 99999
		squad.append(enemy)
	# 契约一：守带目标 = 出生带 + 围攻偏移，米卡换带不影响它。
	var expected := {}
	for enemy in squad:
		var held: int = clampi(enemy.home_lane_index + int(round(enemy.lane_offset)),
			0, battle.lane_count() - 1)
		expected[enemy.get_instance_id()] = held
		_check(battle.lane_index_of_y(enemy._target_lane_y(hero)) == held,
			"敌人守带目标锁定在出生带 %d + 偏移 %d" % [enemy.home_lane_index, int(round(enemy.lane_offset))])
	hero.position.y = battle.lane_y(battle.lane_count() - 1)
	for enemy in squad:
		_check(battle.lane_index_of_y(enemy._target_lane_y(hero)) == expected[enemy.get_instance_id()],
			"米卡换到别的带后，敌人守带目标不变")
	# 契约二：交战距离外不换带；贴脸且拿到名额的近战才换到米卡当前带。
	var probe = squad[0]
	var probe_hold: int = expected[probe.get_instance_id()]
	probe.position.x = hero.position.x + 400.0
	battle._tick_enemy_space(0.0)
	_check(battle.request_attack_slot(probe), "探针敌人拿到近战攻击名额")
	_check(battle.lane_index_of_y(probe._engagement_lane_y(hero, true)) == probe_hold,
		"交战距离外即使有名额也不换带")
	probe.position.x = hero.position.x + 80.0
	_check(battle.lane_index_of_y(probe._engagement_lane_y(hero, true)) == battle.lane_count() - 1,
		"贴脸的名额持有者换到米卡当前带出手")
	# 短时模拟：米卡站着不动，全军保持多带分布，没有集体叠到米卡带上。
	hero.position.y = battle.lane_y(BattleConfig.HERO_START_LANE)
	for _frame in range(60 * 2):
		battle._process(FRAME)
	var occupied := {}
	for enemy in squad:
		occupied[battle.lane_index_of_y(enemy.position.y)] = true
	_check(occupied.size() >= 3, "敌人始终分散在 %d 条带上，没有叠成一团" % occupied.size())
	battle.queue_free()


func _test_space_budget_and_identity() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	battle.set_level(7)
	battle.restart()
	battle.block_wave_clear = true
	battle._current_wave = []
	var hero = battle.main_hero()
	var squad := []
	for index in range(6):
		var lane_y: float = battle.lane_y(index % battle.lane_count())
		var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": lane_y})
		enemy.position = Vector2(hero.position.x + 220.0 + index * 30.0, lane_y)
		enemy.hp = 99999
		enemy.max_hp = 99999
		squad.append(enemy)
	battle._tick_enemy_space(0.0)
	var allowed := 0
	var waiting := 0
	for enemy in squad:
		if battle.enemy_has_space(enemy):
			allowed += 1
		else:
			waiting += 1
			_check(battle._space_budget.queue_rank(enemy) >= 0, "候场敌人有稳定排队序号")
	_check(allowed == 3, "3 条带允许 3 个同侧普通杂兵贴身")
	_check(waiting == 3, "其余普通杂兵退到边缘候场")
	_check(battle._space_budget.point_used() == 3, "三带贴身预算先用 3 点")
	_check(is_equal_approx(squad[0].actor._base_visual_scale, BattleConfig.MINION_VISUAL_SCALE),
		"普通杂兵视觉比例已缩到 1.48")
	var edge_goal: Vector2 = battle.enemy_queue_goal(squad[0] if not battle.enemy_has_space(squad[0]) else squad[4])
	_check(edge_goal.y >= BattleConfig.ROAD_FAR_Y and edge_goal.y <= BattleConfig.ROAD_NEAR_Y,
		"候场目标仍在路面带内")

	var probe = squad[0]
	_check(not probe.actor.name_label.visible and not probe.actor.hp_bar.visible,
		"普通杂兵默认隐藏名字和血条")
	probe.take_damage(1, hero)
	_check(probe.actor.name_label.visible and probe.actor.hp_bar.visible,
		"受击后名字和血条短暂出现")
	probe.tick(1.01)
	_check(not probe.actor.name_label.visible and not probe.actor.hp_bar.visible,
		"受击揭示计时结束后重新隐藏")
	probe.set_identity_locked(true)
	_check(probe.actor.name_label.visible and probe.actor.hp_bar.visible,
		"显式锁定目标时常亮身份条")
	probe.set_identity_locked(false)

	var mini = battle._spawn_enemy({"key": "boss_v3_crystal", "lane": battle.lane_y(1)})
	mini.position = Vector2(hero.position.x + 260.0, battle.lane_y(1))
	_check(mini.actor.name_label.visible and mini.actor.hp_bar.visible,
		"小 Boss 始终显示身份条")
	battle._tick_enemy_space(0.13)
	_check(battle.enemy_has_space(mini), "小 Boss 按 2 点预算优先进贴身圈")
	_check(battle._space_budget.point_used() == 4, "小 Boss 进场后总预算仍不超过 4")

	var boss = battle._spawn_enemy({"key": "boss99", "lane": battle.lane_y(1)})
	boss.position = Vector2(hero.position.x + 280.0, battle.lane_y(1))
	battle._tick_enemy_space(0.13)
	_check(battle.enemy_has_space(boss), "大 Boss 按 3 点预算优先占位")
	_check(battle._space_budget.point_used() == 4, "大 Boss + 1 杂兵正好用满 4 点")
	_check(battle._space_budget._holders.size() == 2, "大 Boss 贴身时最多再容 1 个普通敌人")

	var forced = null
	for enemy in squad:
		if not battle.enemy_has_space(enemy) and enemy.is_alive:
			forced = enemy
			break
	if forced != null:
		forced._attack_phase = 0.3
		battle._tick_enemy_space(0.13)
		_check(battle.enemy_has_space(forced), "正在起手的敌人不会被预算踢出贴身圈")
	battle.queue_free()


func _test_level_10_pure_boss() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	battle.set_level(10)
	battle.restart()
	battle.block_wave_clear = true
	_check(battle.WAVES.size() == 1, "第 10 关只有一波")
	_check(battle._current_wave.size() == 1, "第 10 关波次名单里只有 Boss")
	if battle._current_wave.size() == 1:
		_check(String(battle._current_wave[0].get("key", "")) == "boss99",
			"第 10 关唯一敌人是 99 号")
	battle.difficulty = "hard"
	battle._start_wave(0)
	_check(battle._current_wave.size() == 1, "困难难度也不会给第 10 关加杂兵")
	var before: int = battle.enemies.size()
	var boss = battle._spawn_enemy({"key": "boss99", "lane": battle.lane_y(1)})
	battle._on_ability_used(boss, "summon")
	_check(battle._pending_summons.is_empty(), "第 10 关关闭 Boss 召唤")
	_check(battle.enemies.size() == before + 1, "第 10 关不会凭空多出召唤杂兵")
	battle.queue_free()


func _test_foreground_alignment(battle) -> void:
	var road_top: float = battle.size.y * BattleConfig.GROUND_RATIO + BattleConfig.ROAD_FAR_Y * battle.battle_zoom()
	var road_bottom: float = battle.size.y
	for scene_id in [
		"rain_street", "crystal_magic_cave", "mushroom_garden", "lilliput",
		"clockwork_sky_city", "gear_factory", "jiangnan_water_town",
		"poplar_forest", "hospital", "city",
	]:
		battle.set_scene(scene_id)
		var foreground: Dictionary = {}
		var background: Dictionary = {}
		var midground: Dictionary = {}
		for layer in battle._field_view.parallax_layers:
			var layer_file := String(layer.get("file", ""))
			if bool(layer.get("is_foreground", false)):
				foreground = layer
			elif layer_file.begins_with("background"):
				background = layer
			elif layer_file.begins_with("midground"):
				midground = layer
		_check(not foreground.is_empty(), "%s 能识别前景层" % scene_id)
		_check(not background.is_empty() and not midground.is_empty(),
			"%s 能识别背景/中景层" % scene_id)
		if foreground.is_empty() or background.is_empty() or midground.is_empty():
			continue
		var copies: Array = foreground["copies"]
		var copy := copies[0] as TextureRect
		var surface_rel := float(foreground.get("surface_rel", 0.0))
		# 对齐的是「整行铺满」的路面行，不是图片上沿（上沿上面有草丛/碎石装饰）。
		_check(is_equal_approx(copy.position.y + surface_rel * copy.size.y, road_top),
			"%s 真实路面行对齐角色最远脚线" % scene_id)
		_check(copy.position.y <= road_top + 0.01,
			"%s 前景装饰留在路面行之上" % scene_id)
		_check(copy.position.y + copy.size.y >= road_bottom - 0.01,
			"%s 前景等比放大后盖满到屏幕底部（多余部分裁在屏外）" % scene_id)
		var fg_atlas := copy.texture as AtlasTexture
		if fg_atlas != null:
			var tex_aspect := float(fg_atlas.atlas.get_width()) / maxf(1.0, float(fg_atlas.atlas.get_height()))
			var copy_aspect := copy.size.x / maxf(1.0, copy.size.y)
			_check(is_equal_approx(tex_aspect, copy_aspect),
				"%s 前景保持原始纵横比，没有被纵向压扁" % scene_id)
		_check(copy.texture is AtlasTexture,
			"%s 前景已裁掉透明留白" % scene_id)
		var atlas := copy.texture as AtlasTexture
		var scene := SceneType.get_scene(scene_id)
		var expected_crop_y := roundi(
			float(scene.get("road_top", 0.0)) * float(atlas.atlas.get_height()))
		_check(is_equal_approx(atlas.region.position.y, float(expected_crop_y)),
			"%s 从该场景真实路面上沿开始裁切" % scene_id)
		_check(copy.size.x >= battle.size.x,
			"%s 前景横向铺满屏幕" % scene_id)
		var bg_copy := (background["copies"][0] as TextureRect)
		var mid_copy := (midground["copies"][0] as TextureRect)
		_check(bg_copy.position.y <= 0.01, "%s 背景顶部不露空" % scene_id)
		_check(bg_copy.position.y + bg_copy.size.y >= road_top + 0.01,
			"%s 背景铺到路面上沿以下" % scene_id)
		_check(mid_copy.position.y <= 0.01, "%s 中景顶部不露空" % scene_id)
		_check(mid_copy.position.y + mid_copy.size.y >= road_top + 0.01,
			"%s 中景铺到路面上沿以下" % scene_id)
		_check(float(midground.get("lift", 0.0)) > 0.0, "%s 中景有上移" % scene_id)
		var expected_bg_zoom := 0.97 if scene_id in ["hospital", "crystal_magic_cave"] else 1.0
		_check(is_equal_approx(float(background.get("zoom", 1.0)), expected_bg_zoom),
			"%s 背景缩放符合 A/C 方案" % scene_id)
		var hero = battle.main_hero()
		var field_y := float(battle._field_base.y)
		_check(surface_rel <= 0.6 and surface_rel >= 0.0,
			"%s 路面临界值在合法区间（%.3f）" % [scene_id, surface_rel])
		_check(hero != null
			and field_y + hero.min_y * battle.battle_zoom() >= copy.position.y + surface_rel * copy.size.y - 0.01
			and field_y + hero.max_y * battle.battle_zoom() <= copy.position.y + copy.size.y + 0.01,
			"%s 米卡前后移动范围完全落在实心路面内" % scene_id)
	_check(battle.field.get_index() > battle._field_view.bg_layer.get_index(),
		"角色绘制在道路前景之上")

	# 非 16:9 窗口（stretch/aspect=expand）会把 size 拉高，路面必须跟着重排。
	battle.size = Vector2(1280.0, 800.0)
	battle.set_scene("crystal_magic_cave")
	var resized_fg: Dictionary = {}
	for layer in battle._field_view.parallax_layers:
		if bool(layer.get("is_foreground", false)):
			resized_fg = layer
			break
	_check(not resized_fg.is_empty(), "改窗口尺寸后仍能识别前景层")
	if not resized_fg.is_empty():
		var r_copy := (resized_fg["copies"][0] as TextureRect)
		var r_rel := float(resized_fg.get("surface_rel", 0.0))
		var r_top: float = float(battle.size.y) * BattleConfig.GROUND_RATIO + BattleConfig.ROAD_FAR_Y * battle.battle_zoom()
		_check(is_equal_approx(r_copy.position.y + r_rel * r_copy.size.y, r_top),
			"改窗口尺寸后路面行仍对齐角色最远脚线")
		var r_bg: Dictionary = {}
		for layer in battle._field_view.parallax_layers:
			if String(layer.get("file", "")).begins_with("background"):
				r_bg = layer
				break
		if not r_bg.is_empty():
			var r_bg_copy := (r_bg["copies"][0] as TextureRect)
			_check(r_bg_copy.position.y <= 0.01, "改窗口尺寸后背景顶部不露空")
			_check(r_bg_copy.position.y + r_bg_copy.size.y >= r_top,
				"改窗口尺寸后背景仍铺到路面上沿以下")
		var r_hero = battle.main_hero()
		_check(r_hero != null
			and float(battle._field_base.y) + r_hero.min_y * battle.battle_zoom() >= r_top - 0.01
			and float(battle._field_base.y) + r_hero.max_y * battle.battle_zoom() <= r_copy.position.y + r_copy.size.y + 0.01,
			"改窗口尺寸后米卡纵深仍落在道路内")


func _test_trait_pool() -> void:
	var pool := TraitsType.pool()
	# 卡表：30 张（含 M2.2 幸运六点 / 赌运翻滚 / 顺子切姿）。
	_check(pool.size() == 38, "卡池三十八张")
	_check(TraitsType.get_pool().size() == 38, "纯近战池包含全部三十八张")
	var ids := {}
	for card in pool:
		_check(card.has("pool"), "每张卡都有 pool 字段：%s" % String(card.get("id", "")))
		ids[String(card.get("id", ""))] = true
	_check(ids.size() == 38, "卡 id 不重复")
	_check(ids.has("charge_shot"), "蓄力冲击重新进入近战卡池")
	var removed_ids := ["bullet_damage", "fire_rate", "crit", "bullet_pierce",
		"bullet_count", "bullet_speed", "longshot", "launch_round", "execute",
		"split_shot"]
	for removed_id in removed_ids:
		_check(not ids.has(removed_id), "远程卡已移除：%s" % removed_id)
		_check(not TraitsType.is_repeatable(removed_id), "可重复池不含远程卡：%s" % removed_id)
	_check(not TraitsType.card_by_id("dash_guard").has("id"), "旧 dash_guard 已退场")
	_check(String(TraitsType.card_by_id("dash_shield").get("id", "")) == "dash_shield",
		"v1.1 使用 dash_shield")
	var cheap := TraitsType.pick_cards([], 3, 0.0)
	_check(cheap.size() == 3, "抽出三张卡")
	var rich := TraitsType.pick_cards([], 3, 1.0)
	_check(rich.size() == 3, "手气好也抽三张卡")
	var owned := ["heal"]
	var filtered := TraitsType.pick_cards(owned, 6, 0.5)
	for card in filtered:
		_check(String(card.get("id", "")) != "heal", "未买空时买过的卡不再出现")
	_test_exhausted_pool_fill()


## 后期卡池被买空（跨关构筑累积）时，商店必须用可叠加卡补满，不能出空卡槽。
func _test_exhausted_pool_fill() -> void:
	var all_owned: Array = []
	for card in TraitsType.pool():
		all_owned.append(String(card.get("id", "")))
	var short_batches := 0
	var bad_fill := 0
	for round_index in range(20):
		var cards := TraitsType.pick_cards(all_owned, 3, 0.4)
		if cards.size() < 3:
			short_batches += 1
			continue
		var unique := {}
		for card in cards:
			var card_id := String(card.get("id", ""))
			unique[card_id] = true
			if not TraitsType.is_repeatable(card_id):
				bad_fill += 1
		if unique.size() < 3:
			short_batches += 1
	_check(short_batches == 0, "买空后每批仍出满三张且不重号")
	_check(bad_fill == 0, "买空后只补可叠加卡")
	# 只剩一张没买时：新卡先上，其余两格用可叠加卡补位。
	var nearly: Array = all_owned.duplicate()
	nearly.erase("combo_finisher")
	var near_cards := TraitsType.pick_cards(nearly, 3, 0.0)
	_check(near_cards.size() == 3, "只剩一张新卡时仍出满三张")
	var near_ids: Array = []
	for card in near_cards:
		near_ids.append(String(card.get("id", "")))
	_check(near_ids.has("combo_finisher"), "最后一张新卡优先进入本批")
	_check(near_ids.count("combo_finisher") == 1, "补位不会重复同一张卡")
	var repeatable_count := 0
	for card in near_cards:
		var cid := String(card.get("id", ""))
		if cid != "combo_finisher" and TraitsType.is_repeatable(cid):
			repeatable_count += 1
	_check(repeatable_count == 2, "另外两格都是可叠加卡")


## 1A 隔空命中回归：目标在 300px 外时自动/近战路径都不能排队或结算伤害。
func _test_melee_distance_guard() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	var hero = battle.main_hero()
	var enemy = battle._spawn_enemy({"key": "enemy_worker"})
	enemy.position = hero.position + Vector2(300.0, 0.0)
	var hp_before := int(enemy.hp)
	hero._auto_attack(enemy)
	hero._attack(enemy)
	hero._tick_pending_hit(1.0)
	_check(int(enemy.hp) == hp_before, "300px 外自动/近战攻击不结算伤害")
	_check(hero._pending_target == null, "300px 外没有写入延迟命中目标")
	_check(battle.projectiles.is_empty(), "300px 外没有生成米卡子弹")
	enemy.position = hero.position + Vector2(100.0, 0.0)
	_check(hero._in_melee_reach(enemy), "走近到 100px 后进入近战距离")
	hero._attack(enemy)
	hero._tick_pending_hit(1.0)
	_check(int(enemy.hp) < hp_before, "走近后近战攻击正常结算")
	battle.queue_free()


## 所有关卡都改成有限波次：刷完并清场立即过关，没有倒计时与补怪。
func _test_finite_wave_integration() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(6)
	battle.restart()
	battle.wave_clock = 30.0
	battle._spawn_due()
	for enemy in battle.enemies:
		enemy.is_alive = false
	_check(battle.is_wave_cleared(), "6 关首批清空后立即结束本波")
	_check(battle._waves.current.size() == RosterType.minion_count_for_level(6),
		"第 6 关本波只有 9 个敌人，不会补怪")
	battle.queue_free()


func _test_projection_and_enemy_scale(battle) -> void:
	battle._layout()
	var hero = battle.main_hero()
	_check(is_equal_approx(battle.field.scale.x, battle.battle_zoom()), "战斗世界使用当前窗口镜头缩放")
	_check(is_equal_approx(battle.field.scale.y, battle.battle_zoom()), "战斗纵深也同步缩放")
	var hero_screen_x: float = battle.field.position.x + hero.position.x * battle.battle_zoom()
	_check(absf(hero_screen_x - battle.size.x * BattleConfig.CAMERA_ANCHOR_RATIO) < 1.0,
		"米卡固定在镜头中央锚点")
	var minion_spec: Dictionary = battle._with_combat_visual_scale({
		"key": "enemy_worker", "tier": "minion", "scale": 1.0,
	})
	_check(is_equal_approx(float(minion_spec.get("scale", 0.0)), BattleConfig.MINION_VISUAL_SCALE),
		"小兵立绘比例高于米卡")
	var boss_spec: Dictionary = battle._with_combat_visual_scale({
		"key": "boss_v3_crystal", "tier": "mini_boss", "scale": 1.0,
	})
	_check(float(boss_spec.get("scale", 0.0)) >= BattleConfig.BOSS_VISUAL_SCALE,
		"Boss 立绘再高一档")


func _test_follow_input() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	var hero = battle.main_hero()
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	enemy.position = hero.position + Vector2(350.0, 30.0)
	enemy.hp = 5000
	enemy.max_hp = 5000
	var start_x: float = hero.position.x
	_check(hero.follow_input(), "F 追猎能锁定附近敌人")
	for _frame in range(120):
		hero.tick(FRAME)
		if hero.attack_state != "":
			break
	_check(hero.position.x > start_x + 160.0, "追猎快速缩短横向距离")
	_check(absf(hero.position.y - enemy.position.y) <= hero.attack_depth(), "追猎同时换到目标所在纵深")
	_check(hero.attack_state != "", "追到攻击距离后自动出第一击")
	for _frame in range(30):
		hero.tick(FRAME)
	_check(int(enemy.hp) < 5000, "追猎自动第一击实际命中")
	battle.queue_free()



func _test_follow_cancellation() -> void:
	var battle = BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1600.0, 720.0)
	battle.set_process(false)
	battle.set_level(1)
	battle.restart()
	var hero = battle.main_hero()
	var enemy = battle._spawn_enemy({"key": "enemy_worker", "lane": hero.position.y})
	enemy.position = hero.position + Vector2(300.0, 20.0)
	enemy.hp = 5000
	enemy.max_hp = 5000

	_check(hero.follow_input(), "追猎可再次锁定目标")
	hero.move_input = Vector2.LEFT
	hero.tick(FRAME)
	_check(not hero.is_following(), "推方向键立即取消追猎")
	hero.move_input = Vector2.ZERO

	_check(hero.follow_input(), "追猎可再次锁定目标")
	hero.tick(FRAME)
	hero.attack_input()
	_check(not hero.is_following(), "手动普攻立即取消追猎")
	hero._cancel_attack()

	_check(hero.follow_input(), "追猎可再次锁定目标")
	hero.tick(FRAME)
	hero.take_damage(1)
	_check(not hero.is_following(), "受击硬直立即取消追猎")

	hero.hitstun = 0.0
	_check(hero.follow_input(), "追猎可再次锁定目标")
	enemy.is_alive = false
	hero.tick(FRAME)
	_check(not hero.is_following(), "目标死亡立即取消追猎")
	battle.queue_free()


## 32% 战斗取景：720p/1080p 下路面比例、三带脚线与 HUD 安全区一致。
func _test_32pct_framing() -> void:
	for target in [Vector2(1280.0, 720.0), Vector2(1920.0, 1080.0)]:
		var battle = BattleType.new()
		root.add_child(battle)
		battle.size = target
		battle.set_process(false)
		battle.set_level(7)
		battle.set_scene("jiangnan_water_town")
		battle.restart()
		battle._layout()
		var zoom: float = battle.battle_zoom()
		var ground: float = target.y * BattleConfig.GROUND_RATIO
		var road_top: float = ground + BattleConfig.ROAD_FAR_Y * zoom
		var coverage: float = (target.y - road_top) / target.y
		_check(absf(coverage - 0.32) <= 0.002,
			"%dx%d 路面覆盖约 32%%（实际 %.2f%%）" % [int(target.x), int(target.y), coverage * 100.0])
		_check(absf(zoom - BattleConfig.BATTLE_ZOOM * target.y / BattleConfig.FRAMING_BASE_HEIGHT) < 0.0001,
			"%dx%d 镜头按高度等比缩放（%.3f）" % [int(target.x), int(target.y), zoom])
		var lane_ratios := [521.0 / 720.0, 594.0 / 720.0, 666.0 / 720.0]
		for index in range(BattleConfig.BATTLE_LANE_Y.size()):
			var screen_y: float = ground + float(BattleConfig.BATTLE_LANE_Y[index]) * zoom
			_check(absf(screen_y / target.y - lane_ratios[index]) <= 0.004,
				"%dx%d 第 %d 条脚线在 %.1f%% 高度" % [int(target.x), int(target.y), index + 1, screen_y / target.y * 100.0])
		# 720p 中带角色比例：新 1.5 倍镜头 × 新透视，约为旧 2.0 镜头中带的 70%。
		if int(target.y) == 720:
			var old_persp: float = lerpf(0.82, 1.18, (7.0 + 100.0) / 170.0)
			var new_persp: float = battle._perspective_scale(battle.lane_y(1))
			var ratio: float = (BattleConfig.BATTLE_ZOOM * new_persp) / (2.0 * old_persp)
			_check(ratio >= 0.68 and ratio <= 0.72,
				"720p 中带角色显示比例约 70%%（实际 %.1f%%）" % (ratio * 100.0))
		# HUD 技能底边停在 90% 高度，给近带脚线（约 92.6%）让出安全区。
		var wrapper = battle._hud._skill_wrapper
		_check(wrapper != null and is_equal_approx(wrapper.anchor_bottom, 0.90),
			"%dx%d 技能面板底边使用 90%% 安全区" % [int(target.x), int(target.y)])
		var hud_bottom: float = target.y * 0.90
		var near_lane_y: float = ground + float(BattleConfig.BATTLE_LANE_Y[BattleConfig.BATTLE_LANE_COUNT - 1]) * zoom
		_check(hud_bottom <= near_lane_y - 1.0,
			"%dx%d 技能面板不压近带脚线" % [int(target.x), int(target.y)])
		battle.queue_free()

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
