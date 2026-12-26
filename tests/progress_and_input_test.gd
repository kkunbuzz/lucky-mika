extends SceneTree
## 关卡进度语义 + 选关焦点测试。
#
# 跑法：
#   godot --headless --script res://tests/progress_and_input_test.gd
#
# 覆盖：通关只由胜利写入、失败不推进、v1 旧档迁移、选关卡片可聚焦/锁定。

const GameType = preload("res://scripts/game_model.gd")
const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const SceneType = preload("res://scripts/parallax_scenes.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_progress_semantics()
	_test_legacy_migration()
	_test_scene_mapping()
	_test_level_select_focus()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_progress_semantics() -> void:
	var game = GameType.new()
	game.start_new_run()
	_check(game.cleared_levels.is_empty(), "新游戏没有已通关关卡")
	_check(game.highest_unlocked() == 1, "新游戏只解锁第 1 关")

	# 进入第 4 关不等于通关前 3 关；只有 mark_level_cleared 会写进度。
	game.level = 4
	_check(game.cleared_levels.is_empty(), "选到第 4 关不会自动标记前 3 关通关")
	_check(game.highest_unlocked() == 1, "没通关时仍只解锁第 1 关")

	game.mark_level_cleared(2)
	game.mark_level_cleared(1)
	_check(game.cleared_levels.size() == 2, "通关记录去重后有两关")
	_check(int(game.cleared_levels[0]) == 1 and int(game.cleared_levels[1]) == 2,
		"通关记录按关卡号排序")
	_check(game.highest_unlocked() == 3, "通关第 2 关后解锁第 3 关")

	var snapshot: Dictionary = game.to_save()
	var restored = GameType.new()
	_check(restored.load_from_save(snapshot), "v2 存档可读取")
	_check(restored.cleared_levels.size() == 2, "v2 存档保留通关记录")
	_check(restored.highest_unlocked() == 3, "读档后解锁进度一致")


func _test_legacy_migration() -> void:
	var game = GameType.new()
	game.start_new_run()
	game.level = 4
	var snapshot: Dictionary = game.to_save()
	snapshot["version"] = 1
	snapshot.erase("cleared_levels")

	var migrated = GameType.new()
	_check(migrated.load_from_save(snapshot), "v1 旧档可迁移")
	_check(migrated.cleared_levels.size() == 3, "v1 旧档按当前关卡迁移出前 3 关")
	_check(migrated.highest_unlocked() == 4, "v1 旧档迁移后仍可继续第 4 关")

	snapshot["version"] = 99
	var future = GameType.new()
	_check(not future.load_from_save(snapshot), "未来版本存档被安全拒绝")


func _test_scene_mapping() -> void:
	var game = GameType.new()
	_check(GameType.MAX_LEVEL == 10, "主流程固定为十关")
	var expected := {
		1: "rain_street",
		2: "crystal_magic_cave",
		3: "mushroom_garden",
		4: "lilliput",
		5: "clockwork_sky_city",
		6: "gear_factory",
		7: "jiangnan_water_town",
		8: "poplar_forest",
		9: "hospital",
		10: "city",
	}
	for level_index in range(1, 11):
		_check(game.scene_for_level(level_index) == expected[level_index],
			"第 %d 关场景映射正确" % level_index)
	_check(not SceneType.has("dock"), "码头场景已移除")
	_check(SceneType.ids().size() == 10, "十套场景已注册")


func _test_level_select_focus() -> void:
	var select = LevelSelectType.new()
	root.add_child(select)
	select.set_progress(3, [1, 2])

	var cards: Array = select.get("_cards")
	_check(cards.size() == 10, "选关有 10 张卡")

	var level1 := _button_of(cards[0])
	var level3 := _button_of(cards[2])
	var level4 := _button_of(cards[3])
	_check(level1 != null and level1.focus_mode == Control.FOCUS_ALL,
		"已解锁卡片可键盘/手柄聚焦")
	_check(level3 != null and not level3.disabled, "最新解锁关卡可挑战")
	_check(level4 != null and level4.disabled, "未解锁关卡按钮禁用")
	_check(level4 != null and level4.focus_mode == Control.FOCUS_NONE,
		"未解锁关卡不参与焦点导航")

	var status1 := cards[0].find_child("Status", true, false) as Label
	var status3 := cards[2].find_child("Status", true, false) as Label
	var status4 := cards[3].find_child("Status", true, false) as Label
	_check(status1 != null and status1.text == "已通关", "通关关卡显示已通关")
	_check(status3 != null and status3.text == "可挑战", "解锁关卡显示可挑战")
	_check(status4 != null and status4.text == "未解锁", "锁定关卡显示未解锁")

	select.queue_free()


func _button_of(card: PanelContainer) -> Button:
	return card.find_child("CardButton", true, false) as Button


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
