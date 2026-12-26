extends SceneTree
## Batch F 回归测试（F0 召唤伙伴贴合、F2 双层脚底阴影与跳跃缩放、F1 角色描边与轮廓光开关）。

const BattleType = preload("res://scripts/realtime_battle.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const SettingsPanelType = preload("res://scripts/ui/settings_panel.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_f0_f2_f1_battle()
	await _test_f1_settings_toggle()
	print("BATCH F VISUAL TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_f0_f2_f1_battle() -> void:
	var prev_outline: bool = SettingsType.actor_outline()
	SettingsType.set_value("actor_outline", true)

	var battle = BattleType.new()
	battle.size = Vector2(1920.0, 1080.0)
	battle.set_onboarding_enabled(false)
	root.add_child(battle)
	await process_frame

	battle.set_level(8)
	battle._process(0.05)
	await process_frame

	var hero = battle.main_hero()
	_check(hero != null and hero.actor != null, "F 战斗主角米卡存在")
	if hero != null and hero.actor != null:
		# F2: 双层脚底阴影 + 跳跃缩放变淡
		_check(hero._shadow != null and hero._shadow.find_child("ShadowCore", false, false) != null,
			"F2 米卡具备双层贴地阴影（外柔影 + ShadowCore）")
		var ground_scale_x: float = hero._shadow.scale.x
		var ground_alpha: float = hero._shadow.modulate.a
		hero.jump()
		for _i in range(6):
			hero.tick(0.05)
		_check(hero.jump_height > 40.0, "F2 米卡成功起跳离地")
		_check(hero._shadow.scale.x < ground_scale_x * 0.85,
			"F2 跳跃时脚底阴影随离地高度缩小（实测 %.2f vs %.2f）" % [hero._shadow.scale.x, ground_scale_x])
		_check(hero._shadow.modulate.a < ground_alpha * 0.75,
			"F2 跳跃时脚底阴影随离地高度变淡（实测 %.2f vs %.2f）" % [hero._shadow.modulate.a, ground_alpha])

		# F1: 描边 + 轮廓光只作用于 sprite，绝不作用于 hp_bar / name_label
		_check(hero.actor.sprite.material is ShaderMaterial, "F1 开启时米卡精灵挂载 ShaderMaterial")
		_check(hero.actor.hp_bar.material == null and hero.actor.name_label.material == null,
			"F1 描边 Shader 不作用到血条与名牌")
		var mat: ShaderMaterial = hero.actor.sprite.material as ShaderMaterial
		var l8_rim: Color = mat.get_shader_parameter("rim_color")
		_check(l8_rim.is_equal_approx(LuckyBattleActor.rim_color_for_level(8)),
			"F1 第 8 关自动切换灰蓝轮廓光")

		# 关掉开关后即时移除材质
		SettingsType.set_value("actor_outline", false)
		battle.sync_actor_outline_settings()
		_check(hero.actor.sprite.material == null, "F1 关闭开关后米卡精灵移除描边材质")
		SettingsType.set_value("actor_outline", true)
		battle.sync_actor_outline_settings()
		_check(hero.actor.sprite.material is ShaderMaterial, "F1 重新开启后恢复描边材质")

	# F0: 三种召唤伙伴（鲨鲨/哈士奇/黑猫）名牌贴合头顶、血条贴合脚底且宽度收窄
	for pair in [["summon_shark", "shark"], ["summon_dog", "dog"], ["summon_cat", "cat"]]:
		battle.apply_trait(pair[0])
	battle._process(0.05)
	await process_frame

	var checked_summons := 0
	var field_scale_y: float = battle.field.scale.y if battle.field != null else 1.0
	for ally in battle.heroes:
		if is_instance_valid(ally) and ally.hero_key != "mika" and ally.actor != null:
			checked_summons += 1
			var sp_y: float = ally.actor.sprite.position.y
			var cell: float = float(ally.actor._cell_size) * ally.actor.sprite.scale.y
			var head_y: float = (sp_y - cell * 0.5) + cell * 0.368
			var paw_y: float = (sp_y - cell * 0.5) + cell * 0.918
			var label_bottom: float = ally.actor.name_label.position.y + ally.actor.name_label.size.y * ally.actor.name_label.scale.y
			var screen_head_gap: float = (head_y - label_bottom) * field_scale_y
			var screen_paw_gap: float = (ally.actor.hp_bar.position.y - paw_y) * field_scale_y
			var screen_bar_h: float = ally.actor.hp_bar.size.y * field_scale_y
			_check(screen_head_gap >= 3.0 and screen_head_gap <= 12.0,
				"F.1-1 伙伴 %s 名牌屏幕间距紧贴头顶（实测 %.1fpx）" % [ally.hero_key, screen_head_gap])
			_check(screen_paw_gap >= 2.0 and screen_paw_gap <= 10.0,
				"F.1-1 伙伴 %s 血条屏幕间距紧贴脚底（实测 %.1fpx）" % [ally.hero_key, screen_paw_gap])
			_check(screen_bar_h >= 5.0 and screen_bar_h <= 10.0,
				"F.1-1 伙伴 %s 血条屏幕高度收窄（实测 %.1fpx）" % [ally.hero_key, screen_bar_h])
			_check(ally._shadow != null and ally._shadow.find_child("ShadowCore", false, false) != null,
				"F2 伙伴 %s 具备双层贴地阴影" % ally.hero_key)
	_check(checked_summons == 3, "F0 实测覆盖全部 3 只召唤伙伴（实测 %d）" % checked_summons)

	# F.1-2: Boss 与 rig 敌人开启描边时本体轮廓光克制（<=0.25）且不污染血条
	for e_key in ["boss_lilliput_spider", "boss_v3_crystal", "enemy_mortar", "boss99", "boss_police"]:
		var boss = battle._spawn_enemy({"key": e_key, "lane": battle.lane_y(1)})
		_check(boss != null and boss.actor != null, "F.1-2 敌方单位 %s 生成成功" % e_key)
		if boss != null and boss.actor != null:
			var sm: ShaderMaterial = boss.actor.sprite.material as ShaderMaterial
			_check(sm != null and float(sm.get_shader_parameter("rim_strength")) <= 0.25,
				"F.1-2 %s 轮廓光强度克制（<=0.25），不致本体变色" % e_key)
			_check(boss.actor.hp_bar.material == null and boss.actor.name_label.material == null,
				"F.1-2 %s 描边材质不污染血条与名牌" % e_key)

	# F.1-3 / F.4: 晴天客厅像素窗景与柔光束资源存在，且窗景不含斜向细线青色雨丝
	_check(ResourceLoader.exists("res://assets/art/home/home_window_morning.png"),
		"F.1-3 06:12 像素晨空图已入库")
	_check(ResourceLoader.exists("res://assets/art/home/home_morning_beam.png"),
		"F.1-3 06:12 柔光束贴图已入库")
	var win_tex: Texture2D = load("res://assets/art/home/home_window_morning.png") as Texture2D
	if win_tex != null:
		var win_img: Image = win_tex.get_image()
		var diag_rain_px: int = _count_diagonal_thin_cyan(win_img)
		_check(diag_rain_px == 0,
			"F.4 晴天窗景不得残留斜向细线青色雨丝（实测 %d）" % diag_rain_px)

	SettingsType.set_value("actor_outline", prev_outline)
	battle.queue_free()
	await process_frame


func _test_f1_settings_toggle() -> void:
	var prev_outline: bool = SettingsType.actor_outline()
	var panel = SettingsPanelType.new()
	panel.size = Vector2(1920.0, 1080.0)
	root.add_child(panel)
	await process_frame

	var toggle: BaseButton = panel.find_child("ActorOutlineToggle", true, false) as BaseButton
	_check(toggle != null, "F1 设置页「画面」存在角色描边开关 ActorOutlineToggle")
	if toggle != null:
		toggle.button_pressed = false
		toggle.toggled.emit(false)
		_check(not SettingsType.actor_outline(), "F1 开关关闭写入 GameSettings")
		toggle.button_pressed = true
		toggle.toggled.emit(true)
		_check(SettingsType.actor_outline(), "F1 开关开启写入 GameSettings")

	SettingsType.set_value("actor_outline", prev_outline)
	panel.queue_free()
	await process_frame


func _count_diagonal_thin_cyan(img: Image) -> int:
	if img == null:
		return -1
	var w: int = img.get_width() / 2
	var h: int = img.get_height() / 2
	var cyan_grid: Array = []
	cyan_grid.resize(h)
	for y in range(h):
		var row := PackedByteArray()
		row.resize(w)
		for x in range(w):
			var c: Color = img.get_pixel(x * 2, y * 2)
			# Rain shades: teal_lt (#6AE1CC), mint (#50C4B0), teal_d (#36A592)
			var is_rain_col: bool = (c.g > 0.60 and c.b > 0.54 and c.r < 0.45)
			row[x] = 1 if is_rain_col else 0
		cyan_grid[y] = row
	var thin_grid: Array = []
	thin_grid.resize(h)
	for y in range(h):
		var row := PackedByteArray()
		row.resize(w)
		var x := 0
		while x < w:
			if cyan_grid[y][x] == 0:
				x += 1
				continue
			var x0 := x
			while x < w and cyan_grid[y][x] == 1:
				x += 1
			if x - x0 <= 3:
				for k in range(x0, x):
					row[k] = 1
		thin_grid[y] = row
	var hits := 0
	for y in range(h):
		for x in range(w):
			if thin_grid[y][x] == 0:
				continue
			var up := 0
			var down := 0
			var top_x := x
			var bot_x := x
			for k in range(1, 10):
				var ny := y - k
				if ny < 0:
					break
				var nx := int(round(float(x) + float(k) * 0.40))
				var found := false
				for ox in [-1, 0, 1]:
					if nx + ox >= 0 and nx + ox < w and thin_grid[ny][nx + ox] == 1:
						found = true
						top_x = nx + ox
						break
				if found:
					up += 1
				else:
					break
			for k in range(1, 10):
				var ny := y + k
				if ny >= h:
					break
				var nx := int(round(float(x) - float(k) * 0.40))
				var found := false
				for ox in [-1, 0, 1]:
					if nx + ox >= 0 and nx + ox < w and thin_grid[ny][nx + ox] == 1:
						found = true
						bot_x = nx + ox
						break
				if found:
					down += 1
				else:
					break
			if 1 + up + down >= 5 and (top_x - bot_x) >= 2:
				hits += 1
	return hits


func _check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("[FAIL] " + label)
		print("[FAIL] " + label)
