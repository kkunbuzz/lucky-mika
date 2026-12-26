extends SceneTree
## 回归测试：商店全卡图标完整性 + 敌人击飞/衍生动作绝不回显旧美术 + 图鉴新立绘一致性。
#
# 跑法：
#   godot --headless --script res://tests/art_consistency_and_shop_icons_test.gd

const TraitsType = preload("res://scripts/battle_traits.gd")
const ShopType = preload("res://scripts/battle_shop.gd")
const BuildOverviewType = preload("res://scripts/ui/build_overview.gd")
const HudType = preload("res://scripts/ui/battle_hud_journal_v4.gd")
const CodexType = preload("res://scripts/ui/monster_codex_block.gd")
const ActorType = preload("res://scripts/battle_actor.gd")
const EnemyType = preload("res://scripts/battle_enemy.gd")
const RigType = preload("res://scripts/battle_enemy_rig.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")

const NEW_CARD_IDS := [
	"domino_blast",
	"fireball_ricochet",
	"dodge_reset_heavy",
	"air_slam_wave",
]

const UPGRADED_SHEET_UNITS := {
	"enemy_worker": ["knockback", "attack_2"],
	"enemy_guard": ["knockback", "attack_2"],
	"enemy_gunner": ["knockback"],
	"boss_v3_foreman": ["attack_2", "heavy", "push"],
	"boss_v3_poplar": ["attack_2", "heavy", "push"],
	"boss_v3_surgeon": ["attack_2", "heavy", "push"],
}

const RIG_UNITS := [
	"enemy_scout",
	"enemy_mortar",
	"boss_v3_crystal",
	"boss_lilliput_spider",
]

var checks := 0
var failures := 0
var _tmp_paths: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_all_shop_trait_icons_and_ui()
	_test_upgraded_256_enemy_strips_no_legacy_art()
	_test_mismatched_height_strip_rejected()
	_test_rig_units_launch_and_hidden_base_sheet()
	await _test_codex_uses_new_rig_portraits()
	_cleanup()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_all_shop_trait_icons_and_ui() -> void:
	var pool: Array = TraitsType.pool()
	_check(pool.size() >= 27, "词条卡池包含全部 27 张卡（含 4 张新卡）")
	for card in pool:
		var cid := String((card as Dictionary).get("id", ""))
		var path := "res://assets/art/ui_journal_v4/shop/trait_%s.png" % cid
		_check(FileAccess.file_exists(path), "词条卡图标存在：%s" % cid)
		var sz := _image_size(path)
		_check(sz == Vector2i(128, 128), "词条卡图标尺寸 128×128：%s" % cid)

	# 商店实机渲染 4 张新卡（分 2 批测试）+ 1 张未知假卡兜底字标。
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var shop := ShopType.new()
	host.add_child(shop)
	await process_frame

	var batch1: Array = [
		TraitsType.card_by_id("domino_blast"),
		TraitsType.card_by_id("fireball_ricochet"),
		TraitsType.card_by_id("dodge_reset_heavy"),
	]
	shop.open(batch1, 15, [5, 5, 5], "测试", 60, {})
	for i in range(3):
		var frame: Control = shop._card_nodes[i]
		var icon := frame.find_child("Icon", true, false) as TextureRect
		var fallback := frame.find_child("IconFallback", true, false) as Label
		_check(icon != null and icon.texture != null and icon.visible,
			"商店新卡[%d]正确渲染图标纹理" % i)
		_check(fallback != null and not fallback.visible,
			"商店新卡[%d]有图标时隐藏兜底字标" % i)

	var shop2 := ShopType.new()
	host.add_child(shop2)
	await process_frame
	var batch2: Array = [
		TraitsType.card_by_id("air_slam_wave"),
		{"id": "__future_missing_icon_card__", "name": "未来测试卡", "price": 3, "tier": 2, "desc": "兜底验证"},
		TraitsType.card_by_id("domino_blast"),
	]
	shop2.open(batch2, 15, [5, 5, 5], "测试2", 60, {})
	var air_icon := (shop2._card_nodes[0] as Control).find_child("Icon", true, false) as TextureRect
	_check(air_icon != null and air_icon.texture != null, "商店新卡 air_slam_wave 正确渲染图标纹理")
	var miss_icon := (shop2._card_nodes[1] as Control).find_child("Icon", true, false) as TextureRect
	var miss_fb := (shop2._card_nodes[1] as Control).find_child("IconFallback", true, false) as Label
	_check(miss_icon != null and miss_icon.texture == null and not miss_icon.visible,
		"缺图假卡隐藏空 TextureRect")
	_check(miss_fb != null and miss_fb.visible and miss_fb.text == "未",
		"缺图假卡显示首字兜底而非空白方框")

	# 构筑一览与战斗 HUD 左列对 4 张新卡均渲染真实 TextureRect 图标。
	var overview := BuildOverviewType.new()
	host.add_child(overview)
	await process_frame
	overview.set_build(NEW_CARD_IDS, 80, 100)
	var overview_tex_count := 0
	for node in overview.find_children("*", "TextureRect", true, false):
		if (node as TextureRect).texture != null:
			overview_tex_count += 1
	_check(overview_tex_count >= NEW_CARD_IDS.size(),
		"构筑一览为全部 4 张新卡加载图标贴图（实际 %d）" % overview_tex_count)

	var hud := HudType.new()
	host.add_child(hud)
	await process_frame
	hud.set_traits(NEW_CARD_IDS)
	var hud_trait_icons := 0
	for child in hud._trait_column.get_children():
		for tr in child.find_children("*", "TextureRect", true, false):
			if (tr as TextureRect).texture != null:
				hud_trait_icons += 1
	_check(hud_trait_icons == NEW_CARD_IDS.size(),
		"战斗 HUD 左列为全部 4 张新卡渲染真实图标（实际 %d）" % hud_trait_icons)

	host.queue_free()
	await process_frame


func _test_upgraded_256_enemy_strips_no_legacy_art() -> void:
	for unit_key in UPGRADED_SHEET_UNITS.keys():
		var sheet_path := String(ActorType.SHEET_PATHS[unit_key])
		var sheet_size := _image_size(sheet_path)
		_check(sheet_size.y == 256 and sheet_size.x >= 256 * 40,
			"%s 主图集为新版 256px 40 帧（%dx%d）" % [unit_key, sheet_size.x, sheet_size.y])

		var actor := ActorType.new()
		root.add_child(actor)
		actor.configure(unit_key, unit_key, true, 1.0, false)
		_check(actor.unit_cell_size == 256, "%s 角色单帧格 256" % unit_key)

		var suffixes: Array = UPGRADED_SHEET_UNITS[unit_key]
		for suffix in suffixes:
			var action_key := "%s_%s" % [unit_key, suffix]
			var strip_path := String(ActorType.ACTION_STRIP_PATHS.get(action_key, ""))
			var strip_size := _image_size(strip_path)
			_check(strip_size.y == 256 and strip_size.x >= 256 and strip_size.x % 256 == 0,
				"%s 独立条带为原生 256px 高（%dx%d）" % [action_key, strip_size.x, strip_size.y])
			_check(actor.has_independent_action(StringName(action_key)),
				"%s 独立条带已成功注册到帧表" % action_key)
			var frames := actor.sprite.sprite_frames
			if frames != null and frames.has_animation(StringName(action_key)):
				var tex := frames.get_frame_texture(StringName(action_key), 0)
				_check(tex is AtlasTexture and (tex as AtlasTexture).region.size == Vector2(256.0, 256.0),
					"%s 切帧尺寸为 256×256（无旧 160px 错切）" % action_key)
		actor.queue_free()

	# 实机击飞 3 名已升级 256px 杂兵：必须播放新版 256px 击飞条带且不报错。
	for minion_key in ["enemy_worker", "enemy_guard", "enemy_gunner"]:
		var enemy := EnemyType.new()
		root.add_child(enemy)
		enemy.setup(RosterType.resolve({"key": minion_key}))
		enemy.take_damage(1, null, {"hitstun": 0.35, "launch": 460.0})
		_check(String(enemy.actor.sprite.animation) == minion_key + "_knockback",
			"%s 击飞时播放新版 256px 击飞条带" % minion_key)
		_check(enemy.actor.sprite.flip_h,
			"%s 东向新版击飞条带在朝左时正确水平翻转" % minion_key)
		enemy.queue_free()


func _test_mismatched_height_strip_rejected() -> void:
	# 构造一张 160px 高的伪造旧条带注入给 256px 敌人，验证框架层强行拦截拒绝加载。
	var stamp := "%d" % Time.get_ticks_usec()
	var bad_path := OS.get_temp_dir().path_join("mika_bad_legacy_160_%s.png" % stamp)
	_tmp_paths.append(bad_path)
	var img := Image.create(640, 160, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, 0.0, 1.0, 1.0))
	_check(img.save_png(bad_path) == OK, "写入 160px 错配测试条带成功")

	var actor := ActorType.new()
	root.add_child(actor)
	actor.configure("enemy_worker", "巡逻机 27 号", true, 1.0, false)
	actor.set_action_strip_paths({"enemy_worker_knockback": bad_path})
	_check(not actor.has_independent_action(&"enemy_worker_knockback"),
		"256px 角色自动拒绝加载 160px 格高不匹配的旧独立条带")
	actor.queue_free()


func _test_rig_units_launch_and_hidden_base_sheet() -> void:
	for rig_key in RIG_UNITS:
		var enemy := EnemyType.new()
		root.add_child(enemy)
		enemy.setup(RosterType.resolve({"key": rig_key}))
		if RigType.supports_unit(rig_key):
			_check(enemy.actor.has_enemy_rig(), "%s 已挂载 256px BattleEnemyRig2D" % rig_key)
			_check(is_zero_approx(enemy.actor.sprite.self_modulate.a),
				"%s 底层旧条带初始完全隐藏（alpha=0）" % rig_key)

			# set_sheet 后底层旧条带仍保持隐藏。
			enemy.actor.set_sheet(rig_key)
			_check(enemy.actor.has_enemy_rig() and is_zero_approx(enemy.actor.sprite.self_modulate.a),
				"%s set_sheet 后仍保持 Rig 接管且旧条带隐藏" % rig_key)

			# 击飞测试：底层旧条带绝不露出，且 Rig 正确响应击飞/受击姿态。
			enemy.take_damage(1, null, {"hitstun": 0.35, "launch": 460.0})
			enemy.tick(1.0 / 60.0)
			var rig := enemy.actor._enemy_rig as RigType
			_check(rig != null, "%s 击飞后 Rig 节点有效" % rig_key)
			if rig != null:
				# 故意尝试把底层 self_modulate 改可见，验证 Rig._process 兜底锁死回透明。
				enemy.actor.sprite.self_modulate = Color.WHITE
				rig._process(0.016)
				rig._process(0.18)
				_check(is_zero_approx(enemy.actor.sprite.self_modulate.a),
					"%s Rig._process 持续锁死底层旧条带透明" % rig_key)
				if rig_key == "enemy_scout" or rig_key == "enemy_mortar":
					_check(rig._normalize_anim_name(enemy.actor.sprite.animation) == "knockback",
						"%s 击飞动画名正确归一化为 knockback" % rig_key)
					_check(rig._body_pivot.rotation < -0.25 and rig._body_pivot.position.y <= 0.0,
						"%s 击飞时 Rig 呈现后仰浮空姿态且不下沉穿地" % rig_key)
		else:
			# M5b 晋升后四名单位切换为原生 256px 真帧动画，不再挂载静态切割 Rig。
			_check(not enemy.actor.has_enemy_rig(),
				"%s 晋升 M5b 真帧动画后关闭静态 Rig" % rig_key)
			_check(is_equal_approx(enemy.actor.sprite.self_modulate.a, 1.0),
				"%s 原生 256px 真帧条带初始完全可见（alpha=1）" % rig_key)
			_check(enemy.actor.unit_cell_size == 256,
				"%s 晋升后单帧格升级为 256px" % rig_key)

			# set_sheet 后继续保持原生 256px 真帧渲染且不误挂静态 Rig。
			enemy.actor.set_sheet(rig_key)
			_check(not enemy.actor.has_enemy_rig() and is_equal_approx(enemy.actor.sprite.self_modulate.a, 1.0),
				"%s set_sheet 后保持原生 256px 真帧可见" % rig_key)

			# 击飞与独立条带校验：无 160px 旧图错切。
			enemy.take_damage(1, null, {"hitstun": 0.35, "launch": 460.0})
			enemy.tick(1.0 / 60.0)
			if rig_key == "enemy_scout" or rig_key == "enemy_mortar":
				_check(String(enemy.actor.sprite.animation) == rig_key + "_knockback",
					"%s 击飞时播放新版 256px 击飞条带" % rig_key)
				_check(enemy.actor.sprite.flip_h,
					"%s 东向 256px 击飞条带朝左时正确水平翻转" % rig_key)
				_check(enemy.actor.has_independent_action(StringName(rig_key + "_attack_2")),
					"%s 新版 256px attack_2 独立条带已注册" % rig_key)
			else:
				_check(is_equal_approx(enemy.actor.sprite.self_modulate.a, 1.0),
					"%s 受击击飞时 256px 真帧动画保持可见" % rig_key)
				for suffix in ["attack_2", "heavy", "push"]:
					_check(enemy.actor.has_independent_action(StringName("%s_%s" % [rig_key, suffix])),
						"%s 新版 256px %s 独立条带已注册" % [rig_key, suffix])
		enemy.queue_free()


func _test_codex_uses_new_rig_portraits() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var codex := CodexType.new()
	host.add_child(codex)
	await process_frame

	for key in RosterType.codex_keys():
		var tex: Texture2D = codex._portrait_texture(key, false)
		_check(tex != null, "图鉴型号 %s 立绘非空" % key)
		if RIG_UNITS.has(key):
			# G4 起图鉴立绘按非透明外接矩形紧裁切（四周留 ~7% 边距），仍须源自 256px 独立 Rig 本体而非旧 AtlasTexture 切帧。
			var sz := tex.get_size()
			_check(not (tex is AtlasTexture) and sz.x >= 64.0 and sz.y >= 64.0 and sz.x <= 280.0 and sz.y <= 280.0,
				"图鉴型号 %s 使用新 256px Rig 本体紧裁切立绘（非旧条带）" % key)
	host.queue_free()
	await process_frame


func _image_size(path: String) -> Vector2i:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return Vector2i.ZERO
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK:
		return Vector2i.ZERO
	return image.get_size()


func _cleanup() -> void:
	for p in _tmp_paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
