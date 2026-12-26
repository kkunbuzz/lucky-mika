extends SceneTree
## C4 冒险手账全流程整体验收：三档 UI 缩放、字体、边界、九宫格与装饰。
##
## 不读图片。覆盖主菜单、选关、启动页、战斗 HUD、商店、剧情、暂停、
## 设置四页、结算胜负、构筑、成就与确认弹窗。

const MainMenuType = preload("res://scripts/ui/main_menu.gd")
const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const IntroType = preload("res://scripts/ui/startup_intro.gd")
const HUDType = preload("res://scripts/ui/battle_hud_journal_v4.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const StoryType = preload("res://scripts/ui/story_panel.gd")
const PauseType = preload("res://scripts/ui/pause_menu.gd")
const SettingsType = preload("res://scripts/ui/settings_panel.gd")
const ResultsType = preload("res://scripts/ui/results_panel.gd")
const BuildType = preload("res://scripts/ui/build_overview.gd")
const AchievementsType = preload("res://scripts/ui/achievements_panel.gd")
const ConfirmType = preload("res://scripts/ui/confirm_dialog.gd")
const JournalThemeType = preload("res://scripts/ui/journal_theme.gd")
const StitchType = preload("res://scripts/ui/journal_stitch_overlay.gd")
const TapeType = preload("res://scripts/ui/journal_tape.gd")

const TRAITS := [
	"melee_damage", "melee_speed", "max_hp", "summon_cat",
	"dash_shield", "crit_damage", "kill_shield", "heavy_damage",
]
const SHOP_CARDS := [
	{"id": "max_hp", "name": "最大生命 +20", "price": 3, "tier": 2,
		"desc": "生命上限 +20，并立刻补上这部分血。"},
	{"id": "summon_dog", "name": "召唤哈士奇（持续本波）", "price": 5, "tier": 3,
		"desc": "即时召唤助战至本波结束（不占核心槽）：翻滚、蓄力、小白猫护盾刷新冷却 -20%。"},
	{"id": "summon_cat", "name": "召唤小白猫（持续本波）", "price": 5, "tier": 3,
		"desc": "即时召唤助战至本波结束（不占核心槽）：每 8 秒获得 20 护盾，持续 6 秒。"},
]

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for factor in [0.75, 1.0, 1.25]:
		var host := Control.new()
		host.name = "Step6Host%d" % int(round(factor * 100.0))
		host.size = Vector2(1920.0, 1080.0) / factor
		root.add_child(host)
		await process_frame
		var tag := "%d%%" % int(round(factor * 100.0))
		await _test_main_menu(host, tag)
		await _test_level_select(host, tag)
		await _test_intro(host, tag)
		await _test_hud(host, tag)
		await _test_shop(host, tag)
		await _test_story(host, tag)
		await _test_secondary(host, tag)
		host.queue_free()
		await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_main_menu(host: Control, tag: String) -> void:
	var panel = MainMenuType.new()
	panel.name = "MainMenuTest"
	await _mount(host, panel)
	panel.set_continue_enabled(false)
	panel.focus_first()
	_check(panel._continue_button.disabled, "%s 主菜单继续按钮有 disabled 状态" % tag)
	for node_name in ["TitlePlate", "MenuPlate", "BuildBadge", "AdventureNote"]:
		var block := panel.find_child(node_name, true, false) as Control
		_check(block != null and _inside(host, block),
			"%s 主菜单 %s 在画布内" % [tag, node_name])
	_audit_panel(panel, host, "%s 主菜单" % tag)
	await _unmount(panel)


func _test_level_select(host: Control, tag: String) -> void:
	var panel = LevelSelectType.new()
	panel.name = "LevelSelectTest"
	await _mount(host, panel)
	panel.set_progress(7, [1, 2, 3, 4, 5, 6])
	panel.focus_default()
	await process_frame
	var sheet := panel.find_child("ChapterIndexSheet", true, false) as Control
	_check(sheet != null and _inside(host, sheet), "%s 选关纸张在画布内" % tag)
	_check(panel._cards.size() == 10, "%s 选关保持 10 张章节卡" % tag)
	for card in panel._cards:
		_check(_inside(sheet, card), "%s 关卡卡留在纸张内" % tag)
	_audit_panel(panel, host, "%s 选关" % tag)
	await _unmount(panel)


func _test_intro(host: Control, tag: String) -> void:
	var panel = IntroType.new()
	panel.name = "IntroTest"
	await _mount(host, panel)
	_check(panel._plate != null and _inside(host, panel._plate),
		"%s 启动页纸张在画布内" % tag)
	_audit_panel(panel, host, "%s 启动页" % tag)
	await _unmount(panel)


func _test_hud(host: Control, tag: String) -> void:
	var panel = HUDType.new()
	panel.name = "HudTest"
	await _mount(host, panel)
	panel.set_wave(1, 3)
	panel.set_timer(47.0, 120.0)
	panel.set_health(14, 60)
	panel.set_shield(20, 60)
	panel.set_traits(TRAITS)
	panel.set_dash(0.35, 1.0)
	panel.set_throw(0.0, 6.0)
	panel.set_heavy(2.0, 4.0)
	panel.set_charge_shot(true, true, 0.55, 0.0, 12.0)
	panel.set_combo(12, 0.7)
	panel.set_boss("蛛卫 84 号", 1280, 2000)
	panel.show_banner("强袭！翻滚躲避", JournalThemeType.COLOR_CORAL)
	await process_frame
	await process_frame
	for block_name in ["AvatarCard", "SkillPanel", "BossBlock", "ComboBlock", "HintBlock"]:
		var block := panel.find_child(block_name, true, false) as Control
		_check(block != null and _inside(host, block),
			"%s HUD %s 在画布内" % [tag, block_name])
	_check(panel._shield_row.visible, "%s HUD 有护盾时显示蓝条" % tag)
	_check(panel._charge_root.visible, "%s HUD 蓄力解锁后显示第四行" % tag)
	var avatar_rect: Rect2 = panel._avatar_wrapper.get_global_rect()
	var boss_rect: Rect2 = panel._boss_root.get_global_rect()
	_check(boss_rect.position.x >= avatar_rect.end.x - 1.0,
		"%s HUD Boss 条不压头像卡" % tag)
	var width := host.size.x
	_check(panel._skill_wrapper.get_global_rect().position.x > width * 0.72,
		"%s HUD 技能面板留在右侧安全区" % tag)
	_check(panel._avatar_wrapper.get_global_rect().end.x < width * 0.28,
		"%s HUD 头像卡留在左侧安全区" % tag)
	var wave_info := panel.find_child("WaveInfo", true, false) as VBoxContainer
	_check(wave_info != null and wave_info.get_child_count() > 0 and
		wave_info.get_child(0) == panel._wave_label,
		"%s HUD 头像卡从波次文本开始，不再有半圆关卡徽章" % tag)
	_audit_panel(panel, host, "%s 战斗 HUD" % tag)
	await _unmount(panel)


func _test_shop(host: Control, tag: String) -> void:
	var panel = ShopType.new()
	panel.name = "ShopTest"
	await _mount(host, panel)
	panel.open(SHOP_CARDS.duplicate(true), 12, [6, 5, 3, 5, 2],
		"对子 5：奖励 +3，过载 +1", 78,
		{"combo": 32, "combo_score": 64, "speed_score": 12})
	panel._fit_shell_to_viewport()
	await process_frame
	await process_frame
	var shell: Control = panel._shell
	_check(shell != null and _inside(host, shell), "%s 商店整张手帐在画布内" % tag)
	if shell != null:
		for card in panel._card_nodes:
			_check(_inside(shell, card), "%s 商店词条卡留在纸张内" % tag)
	panel.points = 0
	panel._refresh_card_states()
	await process_frame
	var buy_button := panel._card_nodes[0].find_child("Buy", true, false) as Button
	_check(buy_button != null and buy_button.disabled,
		"%s 商店点数不足时购买按钮为 disabled" % tag)
	_audit_panel(panel, host, "%s 商店" % tag)
	await _unmount(panel)


func _test_story(host: Control, tag: String) -> void:
	var panel = StoryType.new()
	panel.name = "StoryTest"
	await _mount(host, panel)
	panel.open("before_5")
	await process_frame
	await process_frame
	var sheet := panel.find_child("StorySheet", true, false) as Control
	_check(sheet != null and _inside(host, sheet), "%s 第 5 关剧情纸在画布内" % tag)
	_check(panel._system_body.text != "", "%s 剧情双纸正文可见" % tag)
	_audit_panel(panel, host, "%s 剧情" % tag)
	await _unmount(panel)


func _test_secondary(host: Control, tag: String) -> void:
	var pause = PauseType.new()
	pause.name = "PauseTest"
	await _mount(host, pause)
	pause.set_context(7, "hard", 8, 3, 3)
	pause.focus_first()
	_check(pause._level_label.text.contains("07") and pause._level_label.text.contains("3/3"),
		"%s 暂停页显示当前关卡与波次" % tag)
	_check(pause.find_children("*", "HSeparator", true, false).is_empty(),
		"%s 暂停页不露出居中灰线" % tag)
	_audit_panel(pause, host, "%s 暂停" % tag)
	await _unmount(pause)

	var settings = SettingsType.new()
	settings.name = "SettingsTest"
	await _mount(host, settings)
	for tab_index in range(4):
		settings._tab_container.current_tab = tab_index
		await process_frame
		await process_frame
		_audit_panel(settings, host, "%s 设置第 %d 页" % [tag, tab_index + 1])
	_check(settings._scale_buttons.size() == 3, "%s 设置保留 75/100/125 三档" % tag)
	await _unmount(settings)

	var results = ResultsType.new()
	results.name = "ResultsTest"
	await _mount(host, results)
	results.show_result(true,
		{"用时": "01:24", "受到伤害": "12", "剩余生命": "48 / 60",
			"词条": "8", "难度": "困难"}, ["初战告捷", "挑战者"])
	await process_frame
	_check(results._title.text == "关卡完成", "%s 胜利结算标题正确" % tag)
	_audit_panel(results, host, "%s 胜利结算" % tag)
	results.show_result(false,
		{"用时": "00:51", "受到伤害": "60", "剩余生命": "0 / 60",
			"词条": "4", "难度": "困难"}, [])
	await process_frame
	_check(results._title.text == "挑战失败", "%s 失败结算标题正确" % tag)
	_audit_panel(results, host, "%s 失败结算" % tag)
	await _unmount(results)

	var build = BuildType.new()
	build.name = "BuildTest"
	await _mount(host, build)
	build.set_build(TRAITS, 48, 60)
	await process_frame
	_audit_panel(build, host, "%s 构筑一览" % tag)
	await _unmount(build)

	var achievements = AchievementsType.new()
	achievements.name = "AchievementsTest"
	await _mount(host, achievements)
	achievements.set_unlocked(["first_clear", "swift"])
	await process_frame
	_audit_panel(achievements, host, "%s 成就" % tag)
	await _unmount(achievements)

	var confirm = ConfirmType.new()
	confirm.name = "ConfirmTest"
	await _mount(host, confirm)
	confirm.open("重打本关？", "当前这一局的构筑与战斗进度会清空，\n但已解锁的成就与关卡记录会保留。", true)
	await process_frame
	_check(confirm._cancel_button.has_focus(), "%s 危险确认默认焦点在取消" % tag)
	_audit_panel(confirm, host, "%s 确认弹窗" % tag)
	await _unmount(confirm)


func _audit_panel(panel: Control, host: Control, label: String) -> void:
	var missing: Array[String] = []
	var overflow: Array[String] = []
	for node in panel.find_children("*", "", true, false):
		if not node is Control:
			continue
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		var text := ""
		if control is Label:
			text = (control as Label).text
		elif control is Button:
			text = (control as Button).text
		if text != "":
			var font := control.get_theme_font("font")
			if font != null:
				for index in range(text.length()):
					var code := text.unicode_at(index)
					if code >= 32 and not font.has_char(code):
						missing.append(text.left(10))
						break
			var minimum := control.get_combined_minimum_size()
			if minimum.x > control.size.x + 10.0 or minimum.y > control.size.y + 10.0:
				overflow.append(text.left(12))
	_check(missing.is_empty(), "%s 无缺字%s" % [label,
		"" if missing.is_empty() else "：" + ", ".join(missing)])
	_check(overflow.is_empty(), "%s 无文字溢出/裁切%s" % [label,
		"" if overflow.is_empty() else "：" + ", ".join(overflow)])
	_check_buttons(panel, label)
	_check_styles(panel, label)
	_check_decorations(panel, host, label)


func _check_buttons(panel: Control, label: String) -> void:
	var bad: Array[String] = []
	for node in panel.find_children("*", "Button", true, false):
		var button := node as Button
		if button == null or not button.is_visible_in_tree():
			continue
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var style := button.get_theme_stylebox(state)
			if style == null:
				bad.append("%s/%s" % [button.name, state])
	_check(bad.is_empty(), "%s hover/pressed/disabled/focus 完整%s" % [label,
		"" if bad.is_empty() else "：" + ", ".join(bad)])


func _check_styles(panel: Control, label: String) -> void:
	var bad: Array[String] = []
	var seen := {}
	for node in panel.find_children("*", "", true, false):
		if not node is Control or not (node as Control).is_visible_in_tree():
			continue
		var control := node as Control
		for state in ["panel", "normal", "hover", "pressed", "disabled",
				"background", "fill"]:
			var style := control.get_theme_stylebox(state)
			if not style is StyleBoxTexture:
				continue
			var texture_style := style as StyleBoxTexture
			if texture_style.texture == null:
				continue
			var key := "%d/%s" % [texture_style.texture.get_instance_id(), state]
			if seen.has(key):
				continue
			seen[key] = true
			if not texture_style.texture.resource_path.begins_with(
					JournalThemeType.TEX_DIR):
				bad.append(texture_style.texture.resource_path.get_file())
			var is_bar := texture_style.texture.resource_path.get_file().begins_with("bar_")
			if is_bar:
				if texture_style.axis_stretch_horizontal == StyleBoxTexture.AXIS_STRETCH_MODE_TILE \
						or texture_style.axis_stretch_vertical == StyleBoxTexture.AXIS_STRETCH_MODE_TILE:
					bad.append("%s/末格会裁断" % texture_style.texture.resource_path.get_file())
			elif texture_style.axis_stretch_horizontal != StyleBoxTexture.AXIS_STRETCH_MODE_TILE \
					or texture_style.axis_stretch_vertical != StyleBoxTexture.AXIS_STRETCH_MODE_TILE:
				bad.append("%s/非平铺" % texture_style.texture.resource_path.get_file())
			if texture_style.texture_margin_left <= 0.0 \
					or texture_style.texture_margin_top <= 0.0:
				bad.append("%s/缺九宫格边距" % texture_style.texture.resource_path.get_file())
	_check(bad.is_empty(), "%s 九宫格贴图与边界无变形风险%s" % [label,
		"" if bad.is_empty() else "：" + ", ".join(bad)])


func _check_decorations(panel: Control, host: Control, label: String) -> void:
	var bad: Array[String] = []
	for node in panel.find_children("*", "", true, false):
		if node.get_script() == StitchType:
			var stitch := node as StitchType
			var margin := _resolve_content_margin(stitch.get_parent())
			if margin < 0.0:
				bad.append("Stitch/无法确认内容边距")
			elif margin + 0.5 < stitch.inset + stitch.stitch_width:
				bad.append("Stitch@%s/进入内容区(边距%.1f<%.1f)" % [
					stitch.get_parent().name, margin,
					stitch.inset + stitch.stitch_width])
			var scale := stitch.get_global_transform().get_scale()
			if absf(scale.x - scale.y) > 0.01:
				bad.append("Stitch/非等比缩放")
		elif node.get_script() == TapeType:
			var tape := node as TapeType
			if tape.get_parent() is Container:
				bad.append("Tape/被容器拉伸")
			var scale := tape.get_global_transform().get_scale()
			if absf(scale.x - scale.y) > 0.01:
				bad.append("Tape/非等比缩放")
			if tape.size.x < 8.0 or tape.size.y < 4.0:
				bad.append("Tape/尺寸异常")
	_check(bad.is_empty(), "%s 胶带/缝线不拉伸且不进入内容区%s" % [label,
		"" if bad.is_empty() else "：" + ", ".join(bad)])
	_check(panel.get_global_rect().grow(2.0).encloses(host.get_global_rect().grow(-1.0)) or
		_inside(host, panel), "%s 面板保持画布边界" % label)


func _resolve_content_margin(node: Node) -> float:
	if node == null:
		return -1.0
	if node is Button:
		return _style_margin((node as Button).get_theme_stylebox("normal"))
	if node is PanelContainer:
		return _style_margin((node as PanelContainer).get_theme_stylebox("panel"))
	var panel := _find_panel_style(node, 3)
	if panel != null:
		return _style_margin(panel)
	var parent := node.get_parent()
	if parent != null:
		panel = _find_panel_style(parent, 3)
		if panel != null:
			return _style_margin(panel)
	return -1.0


func _find_panel_style(node: Node, depth: int) -> StyleBox:
	if depth <= 0:
		return null
	for child in node.get_children():
		if child is PanelContainer:
			return (child as PanelContainer).get_theme_stylebox("panel")
		if child is Panel:
			return (child as Panel).get_theme_stylebox("panel")
		var nested := _find_panel_style(child, depth - 1)
		if nested != null:
			return nested
	return null


func _style_margin(style: StyleBox) -> float:
	if style == null:
		return -1.0
	return minf(minf(style.content_margin_left, style.content_margin_top),
		minf(style.content_margin_right, style.content_margin_bottom))


func _mount(host: Control, panel: Control) -> void:
	host.add_child(panel)
	await process_frame
	await process_frame


func _unmount(panel: Control) -> void:
	panel.queue_free()
	await process_frame


func _inside(container: Control, subject: Control) -> bool:
	if container == null or subject == null:
		return false
	return container.get_global_rect().grow(2.0).encloses(
		subject.get_global_rect())


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
