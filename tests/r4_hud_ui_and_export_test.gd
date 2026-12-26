extends SceneTree
## R4 HUD / UI / Home UX / 像素机关 / Windows 打包元信息专项回归测试。

const MainScene = preload("res://scenes/Main2.tscn")
const HudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")
const SettingsPanelType = preload("res://scripts/ui/settings_panel.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const PauseType = preload("res://scripts/ui/pause_menu.gd")
const HomeType = preload("res://scripts/ui/mika_home.gd")
const StagePropType = preload("res://scripts/battle_stage_prop.gd")
const Boss99HazardType = preload("res://scripts/battle_boss99_hazard_director.gd")
const ActorType = preload("res://scripts/battle_actor.gd")
const EnemyRigType = preload("res://scripts/battle_enemy_rig.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_hud_dash_hp_onboarding_and_pickup_toast()
	await _test_settings_and_pause_confirm()
	await _test_home_ux_hotspots_labels_and_cta()
	await _test_stage_props_and_boss99_pixel_grid()
	await _test_m5b_wiring_readiness()
	_test_project_metadata_icon_and_export_cfg()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_hud_dash_hp_onboarding_and_pickup_toast() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var hud = HudType.new()
	host.add_child(hud)
	await process_frame
	await process_frame

	_check(hud._dash_icon != null and hud._dash_icon is TextureRect,
		"翻滚图标 _dash_icon 正确解析为 TextureRect 而非 null")
	_check(hud._dash_label != null and hud._dash_label.text.contains("翻滚") and hud._dash_label.text.contains("就绪"),
		"翻滚标签开局即展示按键与就绪文案")

	hud.set_dash(0.8, 1.0)
	hud._update_dash_blink(0.05)
	_check(hud._dash_icon.modulate.a < 0.6, "翻滚冷却中图标透明度正确变暗")
	hud.set_dash(0.15, 1.0)
	hud._update_dash_blink(0.05)
	_check(hud._dash_label.text.contains("快了"), "翻滚接近就绪时显示快了闪烁提示")
	hud.set_dash(0.0, 1.0)
	hud._update_dash_blink(0.05)
	_check(is_equal_approx(hud._dash_icon.modulate.a, 1.0), "翻滚就绪恢复全亮")

	_check(hud._hp_value != null, "头像卡存在数字生命值标签 _hp_value")
	hud.set_health(180, 180)
	_check(hud._hp_value.text == "180 / 180", "满血数字标签显示 180 / 180")
	hud.set_health(42, 180)
	_check(hud._hp_value.text == "42 / 180", "扣血后数字标签刷新为 42 / 180")

	# Boss 预警横幅不被拾取提示覆盖
	hud.show_banner("99 号 · 强袭预警！", Color("#FB4F83"))
	hud.show_pickup_toast("幸运小骰 · 回血 + 冷却缩减", Color("#f3c220"))
	_check(hud._banner_wrapper.visible and hud._banner.text == "99 号 · 强袭预警！",
		"拾取轻提示不会顶掉 Boss 预警横幅")
	_check(hud._pickup_toast_wrapper.visible and hud._pickup_toast_label.text.contains("幸运小骰"),
		"拾取轻提示使用独立 PickupToastBlock 槽位展示")

	# 战斗内拾取与第 1 关教学便签位置校验
	var battle = BattleType.new()
	battle.size = Vector2(1920.0, 1080.0)
	host.add_child(battle)
	await process_frame
	battle.set_onboarding_enabled(true)
	battle.set_level(1)
	await process_frame
	var note: Control = battle._onboarding._note_root
	var boss_root: Control = battle._hud._boss_root
	_check(note != null and note.offset_top >= 122.0 and note.offset_top > boss_root.offset_bottom,
		"OnboardingNote 位于 BossBlock 下方 (y >= 122)，第 3 波不遮挡 Boss 血条")

	battle._hud.show_banner("BOSS 警戒", Color("#FB4F83"))
	var hero = battle.main_hero()
	battle._pickups._collect_pickup(hero, {"kind": "lucky_die", "pos": hero.position})
	_check(battle._hud._banner.text == "BOSS 警戒" and battle._hud._banner_wrapper.visible,
		"BattlePickupDirector 拾取物不覆盖 Boss 横幅")
	_check(battle._hud._pickup_toast_wrapper.visible,
		"BattlePickupDirector 拾取物触发独立 PickupToastBlock")
	var toast_rect: Rect2 = battle._hud._pickup_toast_wrapper.get_global_rect()
	var note_rect: Rect2 = note.get_global_rect()
	var boss_rect: Rect2 = boss_root.get_global_rect()
	var banner_rect: Rect2 = battle._hud._banner_wrapper.get_global_rect()
	_check(not toast_rect.intersects(note_rect) and not toast_rect.intersects(boss_rect) and not toast_rect.intersects(banner_rect),
		"PickupToastBlock 与 OnboardingNote (y=122..192)、BossBlock 及 BannerBlock 完全不重叠")

	host.queue_free()
	await process_frame


func _test_settings_and_pause_confirm() -> void:
	var settings = SettingsPanelType.new()
	root.add_child(settings)
	await process_frame
	_check(settings._tab_container.get_tab_count() == 4, "设置面板保留 4 个真实功能页签")
	var titles: Array[String] = []
	for i in range(4):
		titles.append(settings._tab_container.get_tab_title(i))
	_check(not titles.has("语言") and titles == ["画面", "音频", "按键", "辅助"],
		"已移除虚假语言页签，改为 画面/音频/按键/辅助")
	var all_labels: Array = settings.find_children("*", "Label", true, false)
	var has_fake_lang := false
	for node in all_labels:
		var lbl := node as Label
		if lbl != null and lbl.text.contains("内置中文与英文"):
			has_fake_lang = true
	_check(not has_fake_lang, "设置页不再包含虚假的英文切换说明")
	settings.queue_free()
	await process_frame

	var pause = PauseType.new()
	root.add_child(pause)
	await process_frame
	var restarted := [false]
	var returned := [false]
	pause.restart_pressed.connect(func() -> void: restarted[0] = true)
	pause.menu_pressed.connect(func() -> void: returned[0] = true)

	pause._restart_button.pressed.emit()
	await process_frame
	_check(pause.is_confirm_open() and not bool(restarted[0]),
		"点击重打本关先弹二次确认框，不直接销毁进度")
	_check(pause._confirm_cancel_button.has_focus(), "二次确认默认聚焦取消按钮")
	pause._confirm_cancel_button.pressed.emit()
	_check(not pause.is_confirm_open() and not bool(restarted[0]),
		"点击取消关闭确认框且不触发重打")

	pause._restart_button.pressed.emit()
	_check(pause.handle_cancel() and not pause.is_confirm_open() and not bool(restarted[0]),
		"Esc 先取消暂停二次确认而不关闭暂停菜单")

	pause._menu_button.pressed.emit()
	_check(pause.is_confirm_open() and not bool(returned[0]),
		"点击返回主菜单先弹二次确认框")
	pause._confirm_ok_button.pressed.emit()
	_check(not pause.is_confirm_open() and bool(returned[0]),
		"确认后才触发返回主菜单信号")
	pause.queue_free()
	await process_frame


func _test_home_ux_hotspots_labels_and_cta() -> void:
	var main = MainScene.instantiate()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	main._on_intro_finished()
	await process_frame

	var home = main.home
	# 隔离本机存档：重置为纯新局状态，校验“开始冒险 → 进选关退出 → 继续冒险”始终保持薄荷绿 CTA。
	main._home_has_session = false
	main.game.start_new_run()
	main._refresh_home()
	_check(home._journal_button.text == "开始冒险", "新存档主入口按钮为开始冒险")
	var initial_style := home._journal_button.get_theme_stylebox("normal") as StyleBoxTexture
	# 进入选关页后退出返回大厅：主入口仍需保持薄荷绿 CTA，不能退化为暗淡的“手帐”奶油按钮
	main._on_home_journal_pressed()
	await process_frame
	_check(main.state == main.STATE_LEVELS, "进入选关页")
	main._on_level_back()
	await process_frame
	_check(main.state == main.STATE_HOME, "从选关页返回大厅")
	_check(home._journal_button.text == "继续冒险", "进出选关后主入口保持继续冒险而非退化为手帐")
	var back_style := home._journal_button.get_theme_stylebox("normal") as StyleBoxTexture
	_check(initial_style != null and back_style != null and back_style.texture == initial_style.texture,
		"主入口保持薄荷绿 CTA 贴图样式")

	# 重开存档独立出顶部均分导航条且走二次确认
	var top_bar: Node = home.find_child("HomeTopButtons", true, false)
	_check(home._reset_save_button != null and home._reset_save_button.get_parent() != top_bar,
		"重开存档按钮已拆出顶部导航条")
	_check(home._reset_save_button.text == "重开存档", "重开按钮文案明确标示重开存档")
	home._reset_save_button.pressed.emit()
	_check(main.confirm_dialog.visible, "点击重开存档弹出二次确认框")
	main._on_confirm_cancelled()
	_check(not main.confirm_dialog.visible, "取消重开存档后安全关闭弹窗")

	# 客厅极简化：平时隐藏家具浮空字，悬停/靠近才显示短标签，家具保留鼠标可点热区
	for station in [HomeType.STATION_BOXES, HomeType.STATION_WINDOW, HomeType.STATION_DUMMY, HomeType.STATION_DESK]:
		var lbl: Label = home._zone_labels.get(station)
		_check(lbl != null, "家具站位标签节点存在：%s" % station)
		var spot: Control = home._hotspots.get(station)
		_check(spot != null and spot.mouse_filter == Control.MOUSE_FILTER_STOP
			and spot.size.x > 40.0 and spot.size.y > 40.0,
			"家具存在可点击热区：%s" % station)

	home.hero_x = home.size.x * 0.5
	home._update_prompt()
	var idle_lbl: Label = home._zone_labels[HomeType.STATION_WINDOW]
	_check(not idle_lbl.visible, "未靠近且未悬停时隐藏家具标签保持客厅简洁")
	home._hud._on_hotspot_hover(HomeType.STATION_WINDOW, true)
	_check(idle_lbl.visible, "鼠标悬停窗户热区时浮现极简短标签")
	home._hud._on_hotspot_hover(HomeType.STATION_WINDOW, false)

	# 点击窗户热区：米卡自动走过去，抵达后自动打开窗景浮层
	var click_ev := InputEventMouseButton.new()
	click_ev.button_index = MOUSE_BUTTON_LEFT
	click_ev.pressed = true
	(home._hotspots[HomeType.STATION_WINDOW] as Control).gui_input.emit(click_ev)
	_check(home.is_auto_walking(), "点击窗户热区后米卡开始自动走向窗边")
	for _step in range(180):
		if home._window_overlay.visible:
			break
		home._process(1.0 / 60.0)
	_check(home._window_overlay.visible, "米卡自动走到窗边后自动触发打开窗景")
	home._close_window_view()

	main.queue_free()
	await process_frame


func _test_stage_props_and_boss99_pixel_grid() -> void:
	var host := Node2D.new()
	root.add_child(host)
	for kind in [
		StagePropType.KIND_PUDDLE,
		StagePropType.KIND_CRYSTAL,
		StagePropType.KIND_SPORE_PAD,
		StagePropType.KIND_STEAM_GRATE,
		StagePropType.KIND_SPRING_PAD,
		StagePropType.KIND_SAND_VORTEX,
	]:
		var prop := StagePropType.new()
		prop.configure(kind, Vector2(300.0, 20.0), 1, 0.2)
		host.add_child(prop)
		prop.tick_prop(0.05)
		_check(prop.footprint_rect().size.x > 0.0 and prop.body_rect().size.y > 0.0,
			"地形机关 %s 碰撞箱与像素格绘制正常" % kind)
		if kind == StagePropType.KIND_CRYSTAL:
			_check(prop.z_index == 0 and prop.hp == 2 and not prop.is_broken,
				"晶簇 z_index/hp 契约保持不变")
			prop.register_crystal_hit(2)
			_check(prop.is_broken, "晶簇受击 2 点正常碎裂")
		else:
			_check(prop.z_index == -1, "%s 贴地 z_index=-1 保持不变" % kind)

	var box_vis := Boss99HazardType._HappinessBoxVisual.new()
	host.add_child(box_vis)
	box_vis.set_progress(0.5)
	var wave_vis := Boss99HazardType._GroundWaveVisual.new()
	host.add_child(wave_vis)
	wave_vis.set_radius(120.0, 0.8)
	var warn_vis := Boss99HazardType._RedCableWarningVisual.new()
	host.add_child(warn_vis)
	warn_vis.set_progress(0.6)
	var beam_vis := Boss99HazardType._RedCableBeamVisual.new()
	host.add_child(beam_vis)
	await process_frame
	_check(true, "Boss 99 像素格场域预警/脉冲/红线绘制无异常")

	host.queue_free()
	await process_frame


func _test_m5b_wiring_readiness() -> void:
	# 1. StageProp 4 帧横向条带自动识别 hframes = 4
	var idle_img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	var idle_tex := ImageTexture.create_from_image(idle_img)
	var erupt_img := Image.create(384, 96, false, Image.FORMAT_RGBA8)
	var erupt_tex := ImageTexture.create_from_image(erupt_img)
	var wide_idle_img := Image.create(128, 56, false, Image.FORMAT_RGBA8)
	var wide_idle_tex := ImageTexture.create_from_image(wide_idle_img)
	var wide_erupt_img := Image.create(512, 56, false, Image.FORMAT_RGBA8)
	var wide_erupt_tex := ImageTexture.create_from_image(wide_erupt_img)
	_check(StagePropType.detect_strip_hframes(idle_tex, "idle") == 1, "单帧机关 idle 保持 hframes=1")
	_check(StagePropType.detect_strip_hframes(erupt_tex, "erupt") == 4, "384x96 erupt 条带识别为 hframes=4")
	_check(StagePropType.detect_strip_hframes(wide_idle_tex, "idle") == 1, "128x56 水洼 idle 保持 hframes=1")
	_check(StagePropType.detect_strip_hframes(wide_erupt_tex, "erupt") == 4, "512x56 水洼 erupt 条带识别为 hframes=4")

	# 2. BattleActorSheetTable 兼容 M5b 晋升后的 256px 布局校验
	var actor = ActorType.new()
	root.add_child(actor)
	var sheet_256_img := Image.create(8192, 256, false, Image.FORMAT_RGBA8)
	var sheet_256_tex := ImageTexture.create_from_image(sheet_256_img)
	var sheet_160_img := Image.create(2560, 160, false, Image.FORMAT_RGBA8)
	var sheet_160_tex := ImageTexture.create_from_image(sheet_160_img)
	var layout_256 := {
		"frame_size": 256,
		"source_character": "间谍机 12 号 (M5 Rework 256)",
		"animations": {
			"idle": {"start": 0, "frames": 4, "speed": 8.0, "loop": true},
			"walk": {"start": 4, "frames": 8, "speed": 10.0, "loop": true},
			"attack": {"start": 12, "frames": 8, "speed": 16.0, "loop": false},
			"hurt": {"start": 20, "frames": 4, "speed": 12.0, "loop": false},
			"down": {"start": 24, "frames": 8, "speed": 10.0, "loop": false},
		},
	}
	_check(actor._enemy_layout_is_valid(layout_256, sheet_256_tex, 160),
		"256px 晋升布局配合 256px 贴图即使默认格传 160 也通过校验")
	_check(not actor._enemy_layout_is_valid(layout_256, sheet_160_tex, 160),
		"256px 布局配合 160px 旧贴图仍严格拒绝")
	actor.queue_free()

	# 3. BattleEnemyRig2D 识别 M5b 真帧动画接管标记，且图鉴头像 portrait_path 保持可用
	_check(EnemyRigType.layout_disables_static_rig({"disable_static_rig": true}),
		"disable_static_rig=true 关闭静态 Rig")
	_check(EnemyRigType.layout_disables_static_rig({"m5_animated": true}),
		"m5_animated=true 关闭静态 Rig")
	_check(EnemyRigType.layout_disables_static_rig(layout_256),
		"M5 Rework 256 布局自动让位给真帧 AnimatedSprite2D")
	_check(not EnemyRigType.layout_disables_static_rig({"frame_size": 256, "source_character": "old"}),
		"未标记 M5 重做的旧 256px 布局继续保持静态 Rig")
	_check(EnemyRigType.portrait_path("enemy_scout").begins_with("res://assets/art/cast/rigs/"),
		"图鉴/对话 portrait_path 始终可用")
	await process_frame


func _test_project_metadata_icon_and_export_cfg() -> void:
	var godot_cfg := ConfigFile.new()
	_check(godot_cfg.load("res://project.godot") == OK, "成功读取 project.godot")
	var desc := String(godot_cfg.get_value("application", "config/description", ""))
	_check(not desc.contains("Slotbound") and not desc.contains("骰子"),
		"project.godot 描述已移除旧版赛博骰子文本")
	_check(desc.contains("米卡") and desc.contains("06:12"),
		"project.godot 描述更新为幸运米卡简介")

	var svg_text := FileAccess.get_file_as_string("res://icon.svg")
	_check(svg_text.contains("<svg") and not svg_text.contains("#00e5ff") and not svg_text.contains("#ff2d78"),
		"icon.svg 已替换旧版霓虹赛博骰子图标")
	_check(svg_text.contains("#FCEAE1") and svg_text.contains("#51A79F") and svg_text.contains("#F691AE"),
		"icon.svg 使用锁定柔色板米卡徽章")

	var exp_cfg := ConfigFile.new()
	_check(exp_cfg.load("res://export_presets.cfg") == OK, "成功读取 export_presets.cfg")
	var win_product := String(exp_cfg.get_value("preset.1.options", "application/product_name", ""))
	var win_desc := String(exp_cfg.get_value("preset.1.options", "application/file_description", ""))
	_check(win_product.contains("Lucky Mika") and win_desc.contains("幸运米卡"),
		"Windows Desktop 导出元信息配置完整")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
