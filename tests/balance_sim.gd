extends SceneTree

const GameType = preload("res://scripts/game_model.gd")
const RUNS := 40


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var wins := 0
	var reached_levels: Array[int] = []
	for run_seed in range(1, RUNS + 1):
		seed(run_seed)
		var game = GameType.new()
		game.start_new_run()
		var result := _play_run(game)
		if bool(result["won"]):
			wins += 1
		reached_levels.append(int(result["level"]))
		print("SEED %02d: level=%d phase=%s won=%s" % [run_seed, int(result["level"]), game.phase, str(result["won"])])
	print("BALANCE: %d/%d wins (%.1f%%)" % [wins, RUNS, 100.0 * wins / RUNS])
	print("MAX LEVEL: ", reached_levels.max())
	quit(0)


func _play_run(game) -> Dictionary:
	for level_index in range(1, GameType.MAX_LEVEL + 1):
		for _wave_index in range(1, 4):
			game.phase = "roll"
			game.roll_dice()
			game.accept_roll()
			_spend_points(game)
			var won: bool = game.start_battle()
			if not won:
				return {"won": false, "level": game.level}
			game.advance_wave()
		game.complete_level_after_story()
		if game.phase == "win":
			return {"won": true, "level": GameType.MAX_LEVEL}
		game.apply_reward(0)
	return {"won": game.phase == "win", "level": game.level}


func _spend_points(game) -> void:
	while game.points > 0:
		if bool(game.unlocked["mika"]) and int(game.stats["mika_atk"]) < 18:
			game.allocate("mika_atk")
		elif bool(game.unlocked["shark"]) and int(game.stats["shark_def"]) < 12:
			game.allocate("shark_def")
		elif bool(game.unlocked["cat"]) and int(game.stats["cat_heal"]) < 10:
			game.allocate("cat_heal")
		elif bool(game.unlocked["dog"]):
			game.allocate("dog_atk")
		elif bool(game.unlocked["shark"]):
			game.allocate("shark_atk")
		else:
			game.allocate("mika_atk")
