extends SceneTree
## Batch H (H1/H2/H3) 专项回归测试：
## - H1: 重击/暴击全屏短白闪（reduce_flash=true 零闪光、WCAG 2.3.1 每秒 <= 3 次节流、
##       mouse_filter=IGNORE、alpha <= 0.22、夹在 field 之上 HUD 之下、离场清理）
## - H2: 连击徽章弹跳（仅递增触发、同值不触发、9→10/19→20/29→30 换档色与 1.18 大弹跳、归零瞬时复位）
## - H3: 右上角关卡机关提示 6 类小图标（全部解析为互异有效纹理、NEAREST 滤镜、125% 零裁切）

const BattleType = preload("res://scripts/realtime_battle.gd")
const HudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")
const ComboBlockType = preload("res://scripts/ui/journal_hud_combo_block.gd")
const OverlayBlockType = preload("res://scripts/ui/journal_hud_overlay_block.gd")
const HazardDirectorType = preload("res://scripts/battle_stage_hazard_director.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const ThemeType = preload("res://scripts/ui/journal_theme.gd")

const ALLOWED_TIERS := [17, 21, 28, 48]

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_h1_hit_flash()
	await _test_h2_combo_bounce_and_tiers()
	await _test_h3_hazard_hint_icons()

	print("BATCH H TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_h1_hit_flash() -> void:
	SettingsType._ensure_loaded()
	var saved_reduce_flash: bool = bool(SettingsType._data.get("reduce_flash", false))

	var battle := BattleType.new()
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	root.add_child(battle)
	await process_frame

	var overlay: ColorRect = battle.hit_flash_overlay()
	_check(overlay != null and is_instance_valid(overlay), "H1: 白闪遮罩节点存在")
	_check(overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE, "H1: 白闪遮罩 mouse_filter == MOUSE_FILTER_IGNORE")
	_check(overlay.get_index() > battle.field.get_index() and overlay.get_index() < battle._hud.get_index(),
		"H1: 白闪遮罩位于战场之上、HUD 之下")

	# 1. reduce_flash = true + 20 triggers -> 0 flashes
	SettingsType._data["reduce_flash"] = true
	battle._feedback.reset_hit_flash_state()
	for _i in range(20):
		battle.trigger_hit_flash(true)
		battle._feedback.tick_hit_flash(0.40)
	_check(battle.hit_flash_count() == 0, "H1: reduce_flash=true 触发 20 次仍为 0 次闪光")
	_check(not overlay.visible and is_equal_approx(overlay.color.a, 0.0), "H1: reduce_flash=true 遮罩保持隐藏透明")

	# 2. reduce_flash = false + 10 triggers within 1s (advancing 0.08s each) -> <= 3 flashes
	SettingsType._data["reduce_flash"] = false
	battle._feedback.reset_hit_flash_state()
	var peak_seen := 0.0
	for _i in range(10):
		if battle.trigger_hit_flash(true):
			peak_seen = maxf(peak_seen, overlay.color.a)
		battle._feedback.tick_hit_flash(0.08)
	_check(battle.hit_flash_count() >= 1 and battle.hit_flash_count() <= 3,
		"H1: 1 秒内连发 10 次触发（步进 0.08s）节流至 <= 3 次（实测 %d）" % battle.hit_flash_count())
	_check(peak_seen > 0.0 and peak_seen <= 0.22,
		"H1: 白闪峰值透明度 <= 0.22（实测 %.3f）" % peak_seen)

	# 3. 1~2 帧后自动淡出，不滞留；hitstop 期间不重复触发
	battle._feedback.reset_hit_flash_state()
	battle._feedback.request_hit_stop(0.08)
	var first_ok: bool = battle.trigger_hit_flash(false)
	var second_ok: bool = battle.trigger_hit_flash(true)
	_check(first_ok and not second_ok, "H1: hitstop 期间不重复触发白闪")
	battle._feedback.tick_hit_flash(0.05)
	_check(not overlay.visible and is_equal_approx(overlay.color.a, 0.0), "H1: 1~2 帧后白闪干净消散")

	# 4. 离场清理
	var fb = battle._feedback
	battle.trigger_hit_flash(true)
	battle.queue_free()
	await process_frame
	_check(fb._hit_flash_overlay == null and not is_instance_valid(overlay),
		"H1: 场景退出时白闪遮罩已清理且不残留")

	SettingsType._data["reduce_flash"] = saved_reduce_flash


func _test_h2_combo_bounce_and_tiers() -> void:
	var hud := HudType.new()
	hud.size = Vector2(1536.0, 864.0)
	root.add_child(hud)
	await process_frame

	var block = hud._combo_block
	var lbl: Label = hud._combo_label

	# 初始递增触发弹跳
	hud.set_combo(3, 0.8)
	var bounces_after_3: int = block._bounce_count
	_check(bounces_after_3 == 1, "H2: 连击首次递增触发弹跳")
	_check(is_equal_approx(block._last_bounce_peak_scale, ComboBlockType.BOUNCE_SCALE_NORMAL),
		"H2: 普通递增使用 1.12 弹跳")
	_check(lbl.get_theme_color("font_color").is_equal_approx(ComboBlockType.COLOR_TIER_DEFAULT),
		"H2: < 10 保持默认色")

	# 同值刷新不触发弹跳
	hud.set_combo(3, 0.7)
	hud.set_combo(3, 0.6)
	_check(block._bounce_count == bounces_after_3, "H2: 相同连击数刷新不触发弹跳")

	# 再次递增：触发弹跳且交替旋转方向
	var dir_before: float = block._bounce_dir
	hud.set_combo(4, 0.9)
	_check(block._bounce_count == bounces_after_3 + 1, "H2: 递增到 4 触发弹跳")
	_check(is_equal_approx(block._bounce_dir, -dir_before), "H2: 连续弹跳交替 ±2° 方向")
	_check(lbl.pivot_offset.x > 0.0 and lbl.pivot_offset.y > 0.0, "H2: pivot 位于中心区域")

	# 9 -> 10 换档：COLOR_MINT + 1.18 大弹跳
	hud.set_combo(9, 0.9)
	_check(is_equal_approx(block._last_bounce_peak_scale, ComboBlockType.BOUNCE_SCALE_NORMAL),
		"H2: 9 连击仍为常规 1.12 弹跳")
	hud.set_combo(10, 0.9)
	_check(lbl.get_theme_color("font_color").is_equal_approx(ThemeType.COLOR_MINT),
		"H2: 9→10 切换薄荷绿 COLOR_MINT")
	_check(is_equal_approx(block._last_bounce_peak_scale, ComboBlockType.BOUNCE_SCALE_TIER_UP),
		"H2: 9→10 换档边界使用 1.18 大弹跳")

	# 19 -> 20 换档：COLOR_GOLD + 1.18 大弹跳
	hud.set_combo(19, 0.9)
	_check(is_equal_approx(block._last_bounce_peak_scale, ComboBlockType.BOUNCE_SCALE_NORMAL),
		"H2: 19 连击为常规 1.12 弹跳")
	hud.set_combo(20, 0.9)
	_check(lbl.get_theme_color("font_color").is_equal_approx(ThemeType.COLOR_GOLD),
		"H2: 19→20 切换金色 COLOR_GOLD")
	_check(is_equal_approx(block._last_bounce_peak_scale, ComboBlockType.BOUNCE_SCALE_TIER_UP),
		"H2: 19→20 换档边界使用 1.18 大弹跳")

	# 29 -> 30 换档：#FB4F83 + 1.18 大弹跳
	hud.set_combo(29, 0.9)
	_check(is_equal_approx(block._last_bounce_peak_scale, ComboBlockType.BOUNCE_SCALE_NORMAL),
		"H2: 29 连击为常规 1.12 弹跳")
	hud.set_combo(30, 0.9)
	_check(lbl.get_theme_color("font_color").is_equal_approx(Color("#FB4F83")),
		"H2: 29→30 切换高亮粉红 #FB4F83")
	_check(is_equal_approx(block._last_bounce_peak_scale, ComboBlockType.BOUNCE_SCALE_TIER_UP),
		"H2: 29→30 换档边界使用 1.18 大弹跳")

	# 归零瞬时复位 scale / rotation / color
	hud.set_combo(0, 0.0)
	_check(not hud._combo_root.visible, "H2: 归零隐藏连击块")
	_check(lbl.scale.is_equal_approx(Vector2.ONE), "H2: 归零立即复位 scale == Vector2.ONE")
	_check(is_equal_approx(lbl.rotation_degrees, 0.0), "H2: 归零立即复位 rotation_degrees == 0.0")
	_check(lbl.get_theme_color("font_color").is_equal_approx(ComboBlockType.COLOR_TIER_DEFAULT),
		"H2: 归零立即复位默认颜色")

	hud.queue_free()
	await process_frame


func _test_h3_hazard_hint_icons() -> void:
	var kinds := ["puddle", "crystal", "spore_pad", "spring_pad", "steam_grate", "sand_vortex"]
	var seen_paths: Dictionary = {}
	var seen_tex_ids: Dictionary = {}
	for kind in kinds:
		var path: String = OverlayBlockType.hazard_icon_path(kind)
		var tex: Texture2D = OverlayBlockType.hazard_icon_texture(kind)
		_check(path != "" and tex != null and tex.get_width() > 0 and tex.get_height() > 0,
			"H3: 机关 %s 解析到有效图标（%s）" % [kind, path])
		seen_paths[path] = true
		if tex != null:
			seen_tex_ids[tex.get_instance_id()] = true
	_check(seen_paths.size() == 6 and seen_tex_ids.size() == 6,
		"H3: 6 类机关全部映射到互异图标纹理（%d/6）" % seen_tex_ids.size())

	# 125% (1536x864) 渲染与零裁切检查
	var host := Control.new()
	host.size = Vector2(1536.0, 864.0)
	root.add_child(host)
	var hud := HudType.new()
	host.add_child(hud)
	await process_frame

	var icon_node: TextureRect = hud._overlay_block._pickup_toast_icon
	var label_node: Label = hud._pickup_toast_label
	_check(icon_node != null, "H3: 右上机关提示槽存在图标节点")
	_check(icon_node.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"H3: 机关小图标使用 TEXTURE_FILTER_NEAREST")
	_check(is_equal_approx(icon_node.custom_minimum_size.x, 28.0) and is_equal_approx(icon_node.custom_minimum_size.y, 28.0),
		"H3: 机关小图标尺寸 28x28")
	_check(icon_node.size_flags_vertical == Control.SIZE_SHRINK_CENTER,
		"H3: 机关小图标与文字垂直居中对齐")

	var fs: int = label_node.get_theme_font_size("font_size")
	_check(ALLOWED_TIERS.has(fs), "H3: 机关提示字号落入 G2 四档（实测 %d）" % fs)

	var scene_cases := [
		["rain_street", "puddle"],
		["crystal_magic_cave", "crystal"],
		["mushroom_garden", "spore_pad"],
		["lilliput", "spring_pad"],
		["gear_factory", "steam_grate"],
		["poplar_forest", "sand_vortex"],
	]
	var font: Font = label_node.get_theme_font("font")
	for pair in scene_cases:
		var scene_key: String = pair[0]
		var expected_kind: String = pair[1]
		var hint: Dictionary = HazardDirectorType.SCENE_INTRO_HINTS[scene_key]
		var text: String = String(hint["text"])
		var color: Color = hint["color"]
		hud.show_pickup_toast(text, color)
		await process_frame
		_check(icon_node.visible and icon_node.texture == OverlayBlockType.hazard_icon_texture(expected_kind),
			"H3: 125%% 场景 %s 显示对应 %s 图标" % [scene_key, expected_kind])
		var text_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var text_h: float = font.get_height(fs)
		_check(text_w <= label_node.size.x + 2.0 and text_h <= label_node.size.y + 2.0,
			"H3: 125%% 场景 %s 零文字裁切（文本 %.0fx%.0f <= 框 %.0fx%.0f）" % [
				scene_key, text_w, text_h, label_node.size.x, label_node.size.y
			])

	host.queue_free()
	await process_frame


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: %s" % label)
