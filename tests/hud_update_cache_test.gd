extends SceneTree
## HUD 每帧更新缓存回归：值不变时不重排，值变化时必须照常刷新。
##
## 战斗 HUD 的 set_* 每帧都会被调用；这里逐项改变输入，确保缓存不会吞掉
## 真正需要更新的文本、颜色或进度条。

const HudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var hud = HudType.new()
	hud.name = "HudCacheTest"
	hud.size = Vector2(1280.0, 720.0)
	root.add_child(hud)
	await process_frame

	_test_level_wave_timer(hud)
	_test_health(hud)
	_test_shield(hud)
	_test_skills(hud)
	_test_combo_and_boss(hud)

	print("HUD CACHE TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_level_wave_timer(hud) -> void:
	hud.set_wave(0, 3)
	var wave_text: String = hud._wave_label.text
	hud.set_wave(0, 3)
	_check(hud._wave_label.text == wave_text, "波次不变时文本保持")
	hud.set_wave(1, 3)
	_check(hud._wave_label.text.begins_with("第 2 / 3 波"), "波次变化时刷新")

	hud.set_timer(10.0, 60.0)
	_check(hud._time_label.text == "剩余 00:50", "倒计时初始文本正确")
	hud.set_timer(10.2, 60.0)
	_check(hud._time_label.text == "剩余 00:50", "同一秒内不刷新文本")
	hud.set_timer(11.0, 60.0)
	_check(hud._time_label.text == "剩余 00:49", "跨秒后刷新文本")


func _test_health(hud) -> void:
	hud.set_health(60, 60)
	_check(not hud._hp_low, "满血不是低血量")
	hud.set_health(15, 60)
	_check(hud._hp_low and hud._low_hp_edge.visible, "25% 进入低血量")
	hud.set_health(15, 60)
	_check(hud._hp_low and hud._low_hp_edge.visible, "重复同血量保持低血量")
	hud.set_health(20, 60)
	_check(not hud._hp_low and not hud._low_hp_edge.visible, "回到 25% 以上撤掉纸边")
	var first_cell: ProgressBar = hud._hp_cells[0]["fill"]
	var second_cell: ProgressBar = hud._hp_cells[1]["fill"]
	var fourth_cell: ProgressBar = hud._hp_cells[3]["fill"]
	_check(is_equal_approx(first_cell.value, 100.0), "20/60 第一格仍满")
	_check(is_equal_approx(second_cell.value, 100.0), "20/60 第二格仍满")
	_check(fourth_cell.value > 0.0 and fourth_cell.value < 100.0, "20/60 第四格部分填充")


func _test_shield(hud) -> void:
	hud.set_shield(30, 60)
	_check(hud._shield_value.text == "30" and not hud._shield_low, "护盾 30/60 正常")
	hud.set_shield(30, 60)
	_check(hud._shield_value.text == "30", "重复护盾值保持")
	hud.set_shield(10, 60)
	_check(hud._shield_value.text == "10" and hud._shield_low, "护盾 10/60 进入临界")
	_check(hud._shield_note.visible, "护盾临界显示小签")
	hud.set_shield(90, 60)
	_check(hud._shield_value.text == "90", "超上限护盾文本显示原始值")
	hud.set_shield(80, 60)
	_check(hud._shield_value.text == "80", "超上限护盾降值仍刷新文本")


func _test_skills(hud) -> void:
	hud.set_throw(2.0, 6.0)
	_check(not hud._throw_ready, "投掷冷却中")
	_check(hud._throw_bar.get_theme_stylebox("fill") == hud._throw_cool_style,
		"投掷冷却使用蓝色条")
	hud.set_throw(0.0, 6.0)
	_check(hud._throw_ready, "投掷恢复就绪")
	_check(hud._throw_bar.get_theme_stylebox("fill") == hud._throw_ready_style,
		"投掷就绪使用金色条")
	_check(hud._throw_label.text.contains("就绪"), "投掷就绪文本刷新")

	hud.set_heavy(1.0, 4.0)
	_check(not hud._heavy_ready, "重击冷却中")
	hud.set_heavy(0.0, 4.0)
	_check(hud._heavy_ready and hud._heavy_label.text.contains("就绪"),
		"重击就绪文本刷新")

	hud.set_charge_shot(true, true, 0.5, 0.0, 6.0)
	_check(hud._charge_label.text.contains("蓄力中"), "蓄力中文本")
	_check(is_equal_approx(hud._charge_bar.value, 50.0), "蓄力条跟随比例")
	hud.set_charge_shot(true, false, 0.0, 0.0, 6.0)
	_check(hud._charge_label.text.contains("就绪"), "蓄力就绪文本")
	hud.set_charge_shot(true, false, 0.0, 2.0, 6.0)
	_check(hud._charge_label.text.contains("2.0s"), "蓄力冷却文本")
	hud.set_charge_shot(true, false, 0.0, 1.0, 6.0)
	_check(hud._charge_label.text.contains("1.0s"), "蓄力冷却跨秒刷新")
	hud.set_charge_shot(true, false, 0.0, 1.16, 6.0)
	_check(hud._charge_label.text.contains("1.2s"), "冷却 1.16 显示 1.2s")
	hud.set_charge_shot(true, false, 0.0, 1.14, 6.0)
	_check(hud._charge_label.text.contains("1.1s"), "冷却 1.14 切回 1.1s")

	hud.set_dash(1.0, 1.0)
	_check(not hud._dash_ready, "翻滚冷却中")
	_check(hud._dash_bar.get_theme_stylebox("fill") == hud._dash_cool_style,
		"翻滚冷却使用蓝色条")
	hud.set_dash(0.0, 1.0)
	_check(hud._dash_ready, "翻滚恢复就绪")
	_check(hud._dash_bar.get_theme_stylebox("fill") == hud._dash_ready_style,
		"翻滚就绪使用金色条")


func _test_combo_and_boss(hud) -> void:
	hud.set_combo(3, 0.5)
	_check(hud._combo_root.visible and hud._combo_label.text == "3 连击",
		"连击文本出现")
	_check(is_equal_approx(hud._combo_bar.value, 50.0), "连击条跟随窗口")
	hud.set_combo(3, 0.4)
	_check(hud._combo_label.text == "3 连击", "连击数不变时文本保持")
	_check(is_equal_approx(hud._combo_bar.value, 40.0), "连击窗口变化仍刷新")
	hud.set_combo(4, 0.4)
	_check(hud._combo_label.text == "4 连击", "连击数变化时刷新")
	hud.set_combo(1, 0.4)
	_check(not hud._combo_root.visible, "低连击隐藏")

	hud.set_boss("守卫机", 100, 100)
	_check(hud._boss_root.visible and hud._boss_value.text == "100 / 100",
		"Boss 血条初始文本")
	hud.set_boss("守卫机", 100, 100)
	_check(hud._boss_value.text == "100 / 100", "Boss 同血量文本保持")
	hud.set_boss("守卫机", 80, 100)
	_check(hud._boss_value.text == "80 / 100", "Boss 掉血后刷新")
	hud.clear_boss()
	_check(not hud._boss_root.visible, "Boss 离场隐藏")


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	push_error("FAIL: " + label)
