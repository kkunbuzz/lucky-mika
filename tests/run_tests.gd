extends SceneTree

const DiceType = preload("res://scripts/dice_v2.gd")
const GameType = preload("res://scripts/game_model.gd")
const StoryType = preload("res://scripts/story_library.gd")
const TouchInputType = preload("res://scripts/ui/touch_input_state.gd")
const InputReaderType = preload("res://scripts/battle_input_reader.gd")

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_dice_rules()
	_test_game_state_and_save()
	_test_persistent_traits()
	_test_story_cards()
	_test_full_level_progression()
	_test_touch_input_state()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_dice_rules() -> void:
	var dice = DiceType.new()
	var snake: Dictionary = dice.evaluate([1, 1])
	_check(bool(snake["wasted"]), "snake eyes are wasted")
	_check(int(snake["chips"]) == 2, "snake eyes award 2 chips")
	_check(int(snake["points"]) == 0, "snake eyes award no points")
	_check(int(snake["overload_gain"]) == 1, "snake eyes charge overload")

	var pair: Dictionary = dice.evaluate([3, 4, 3])
	_check(bool(pair["pair"]), "pair detected")
	_check(int(pair["points"]) == 13, "pair adds 3 to base sum")

	var triple: Dictionary = dice.evaluate([4, 4, 4])
	_check(bool(triple["triple"]), "triple detected")
	_check(int(triple["points"]) == 18, "triple adds 6 to base sum")
	_check(int(triple["overload_gain"]) == 2, "triple charges extra overload")

	var double_six: Dictionary = dice.evaluate([6, 6])
	_check(bool(double_six["double_six"]), "double six detected")
	_check(int(double_six["points"]) == 15, "double six keeps pair bonus")
	_check(int(double_six["overload_gain"]) == 2, "double six grants extra overload")

	var doubled: Dictionary = dice.evaluate([2, 3], 2)
	_check(int(doubled["points"]) == 10, "overload multiplier applies")


func _test_game_state_and_save() -> void:
	var game = GameType.new()
	game.start_new_run()
	_check(game.phase == "roll", "new run enters roll phase")
	_check(bool(game.unlocked["mika"]), "Mika starts unlocked")
	_check(not bool(game.unlocked["shark"]), "Shark starts locked")

	game.roll_dice()
	_check(game.phase == "roll_preview", "roll enters preview")
	_check(game.dice_values.size() >= 2, "roll has base dice")
	game.accept_roll()
	_check(game.phase == "alloc", "accept enters allocation")
	_check(game.points >= 0, "allocation points are non-negative")

	var points_before: int = game.points
	if points_before > 0:
		game.allocate("mika_atk")
		_check(game.points == points_before - 1, "allocation spends one point")
		_check(int(game.stats["mika_atk"]) == 2, "allocation raises stat")

	game.pending_locks = 0
	if game.points < 1:
		game.points = 1
	game.exchange("shield")
	_check(game.pending_shield == 4, "shield exchange works")

	var snapshot: Dictionary = game.to_save()
	var restored = GameType.new()
	_check(restored.load_from_save(snapshot), "save snapshot loads")
	_check(restored.level == game.level, "save preserves level")
	_check(restored.wave == game.wave, "save preserves wave")
	_check(int(restored.stats["mika_atk"]) == int(game.stats["mika_atk"]), "save preserves stats")

	restored.level = 2
	restored._apply_story_unlocks()
	_check(bool(restored.unlocked["shark"]), "level 2 unlocks Shark")



func _test_persistent_traits() -> void:
	var game = GameType.new()
	game.start_new_run()
	game.remember_trait("melee_damage")
	game.remember_trait("dash_attack")
	_check(game.owned_traits.size() == 2, "已购卡会进入持久构筑")
	_check(game.level_checkpoint.get("owned_traits", []).is_empty(),
		"关内购卡不提前写进当前关卡检查点（防死后刷卡）")

	var snapshot: Dictionary = game.to_save()
	var restored = GameType.new()
	_check(restored.load_from_save(snapshot), "v3 存档可读取持久卡")
	_check(restored.owned_traits == game.owned_traits, "读档保留已购卡")
	_check(restored.level_checkpoint.get("owned_traits", []).is_empty(),
		"读档保留进关前检查点快照")
	restored.retry_level()
	_check(restored.owned_traits.is_empty(), "失败重打本关回滚关内购卡到进关前快照")

	# P2-2: 关内未过关强退(Alt+F4)存档读档自动回滚
	game._capture_level_checkpoint()
	game.level_checkpoint_pending = true
	game.remember_trait("move_speed")
	var pending_save: Dictionary = game.to_save()
	var pending_restored = GameType.new()
	_check(pending_restored.load_from_save(pending_save), "待结算检查点存档可读")
	_check(pending_restored.owned_traits == ["melee_damage", "dash_attack"],
		"关内强退读档不保留未过关时新买的 move_speed")
	_check(not pending_restored.level_checkpoint_pending, "强退读档后清除待结算标记")


func _test_story_cards() -> void:
	for level_index in range(1, 11):
		var story_id := StoryType.story_id_for_level(level_index)
		var pages: Array[StoryPage] = StoryType.pages_for(story_id)
		_check(not pages.is_empty(), "story exists: %s" % story_id)
		if not pages.is_empty():
			_check(pages[0].title != "", "story has title: %s" % story_id)
			_check(pages[0].mika_body != "", "story has Mika page: %s" % story_id)
			_check(pages[0].system_body != "", "story has system page: %s" % story_id)
			_check(pages[0].image_path != "", "story has illustration: %s" % story_id)


func _test_full_level_progression() -> void:
	var game = GameType.new()
	game.start_new_run()
	game.unlocked = {"mika": true, "shark": true, "dog": true, "cat": true}
	game.stats = {
		"mika_atk": 100,
		"shark_atk": 100,
		"shark_def": 100,
		"dog_atk": 100,
		"cat_heal": 100,
	}
	for level_index in range(1, GameType.MAX_LEVEL + 1):
		for wave_index in range(1, 4):
			game.phase = "roll"
			game.roll_dice()
			game.accept_roll()
			game.start_battle()
			_check(game.phase == "battle_done", "level %d wave %d clears battle" % [level_index, wave_index])
			game.advance_wave()
		_check(game.phase == "level_story", "level %d reaches story gate" % level_index)
		game.complete_level_after_story()
		if level_index < GameType.MAX_LEVEL:
			_check(game.phase == "level_clear", "level %d offers reward" % level_index)
			_check(game.reward_options.size() == 3, "level %d has three rewards" % level_index)
			game.apply_reward(0)
		else:
			_check(game.phase == "win", "level %d reaches perfect ending" % GameType.MAX_LEVEL)


func _test_touch_input_state() -> void:
	TouchInputType.reset()
	var reader := InputReaderType.new()
	TouchInputType.set_move(Vector2(0.95, 0.20))
	_check(TouchInputType.active and reader.read_move_input().x > 0.7,
		"touch virtual stick merges into BattleInputReader")
	_check(reader.read_lane_intent() == 0,
		"touch horizontal walk does not trigger accidental lane switch")
	TouchInputType.set_move(Vector2(0.0, -0.80))
	_check(reader.read_lane_intent() == -1, "touch upward stick triggers lane up")
	reader.use_input_override = true
	reader.input_override = Vector2.ZERO
	_check(reader.read_move_input() == Vector2.ZERO and reader.read_lane_intent() == 0,
		"use_input_override remains isolated from TouchInputState")
	TouchInputType.reset()
	_check(TouchInputType.move_vector == Vector2.ZERO and not TouchInputType.active,
		"TouchInputState resets cleanly")


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
