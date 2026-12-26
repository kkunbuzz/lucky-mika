extends SceneTree
## STEP2 Phase B：招式 VFX 贴图、manifest、硬 alpha 与锁色板测试。

const MANIFEST_PATH := "res://resources/vfx/p0_vfx_manifest.json"
const PALETTE_PATH := "res://assets/art/palette/palette.soft.lock.json"

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var manifest := _read_json(MANIFEST_PATH)
	var palette_data := _read_json(PALETTE_PATH)
	var allowed: Dictionary = {}
	for entry in palette_data.get("colors", []):
		allowed[_normalized_hex(String(entry.get("hex", "")))] = true
	var asset_sheets: Dictionary = manifest.get("asset_sheets", {})
	_test_sheet_player(asset_sheets)
	_check(asset_sheets.size() == 33, "Phase A+B+Boss99 共 33 个 VFX 母版/变体（实际 %d）" % asset_sheets.size())

	var expected_z_bands := {
		"fx_orb_player": "projectile", "fx_orb_enemy": "projectile",
		"fx_muzzle_player": "muzzle", "fx_muzzle_enemy": "muzzle",
		"fx_impact_light_player": "impact_light", "fx_impact_light_enemy": "impact_light",
		"fx_impact_heavy_player": "impact_heavy", "fx_impact_heavy_enemy": "impact_heavy",
		"fx_explosion_enemy": "explosion",
		"fx_ring_ground_player": "ground_ring", "fx_ring_ground_enemy": "ground_ring",
		"fx_aura_shield_player": "shield_aura", "fx_aura_shield_enemy": "shield_aura",
		"fx_portal_enemy": "summon_portal", "fx_beam_heal": "heal_beam",
		"fx_arc_light_player": "move_arc", "fx_arc_heavy_player": "move_arc",
		"fx_arc_spin_player": "move_arc", "fx_arc_upper_player": "move_arc",
		"fx_charge_gather_player": "move_arc", "fx_charge_release_player": "move_arc",
		"fx_dash_streak_player": "move_afterimage", "fx_perfect_dodge_player": "perfect_dodge",
		"fx_lock_reticle_player": "follow_lock",
		"fx_phase_burst_enemy": "boss_phase", "fx_boss_death_enemy": "boss_death",
		"fx_boss99_a_arc": "fx_front", "fx_boss99_a_heavy": "fx_front",
		"fx_boss99_b_claw": "fx_front", "fx_boss99_b_slam": "fx_front",
		"fx_boss99_b_orb": "fx_front", "fx_boss99_core_charge": "fx_front",
		"fx_boss99_shell_shatter": "fx_front",
	}
	for asset_name in expected_z_bands.keys():
		_check(asset_sheets.has(asset_name), "%s 已登记到 manifest" % asset_name)

	for asset_name in expected_z_bands.keys():
		var entry: Dictionary = asset_sheets.get(asset_name, {})
		var texture_path := String(entry.get("texture", ""))
		var metadata_path := String(entry.get("metadata", ""))
		_check(texture_path.begins_with("res://assets/art/vfx/"), "%s 贴图路径合规" % asset_name)
		_check(metadata_path.begins_with("res://assets/art/vfx/"), "%s JSON 路径合规" % asset_name)
		_check(ResourceLoader.exists(texture_path) or FileAccess.file_exists(ProjectSettings.globalize_path(texture_path)), "%s PNG 存在" % asset_name)
		_check(FileAccess.file_exists(metadata_path), "%s JSON 存在" % asset_name)
		var meta := _read_json(metadata_path)
		for field_name in ["texture", "cell_w", "cell_h", "frames", "fps", "loop", "anchor", "columns", "z_band", "variant", "source_license", "alpha_binary", "palette_locked"]:
			_check(meta.has(field_name), "%s JSON 包含 %s" % [asset_name, field_name])
		# 来源字段：离线 pixelfx 批次写 source_pixelfx_id，PixelLab 重做批次写 source。
		_check(meta.has("source_pixelfx_id") or meta.has("source"), "%s JSON 包含来源字段" % asset_name)
		_check(int(meta.get("cell_w", 0)) > 0 and int(meta.get("cell_h", 0)) > 0, "%s 单元格尺寸有效" % asset_name)
		_check(int(meta.get("frames", 0)) > 0, "%s 帧数有效" % asset_name)
		_check(int(meta.get("fps", 0)) == 30, "%s 使用 30fps" % asset_name)
		_check(str(meta.get("z_band", "")) == expected_z_bands[asset_name], "%s z_band 正确" % asset_name)
		var license := str(meta.get("source_license", ""))
		_check(license == "MIT" or license == "project", "%s 保留来源声明（%s）" % [asset_name, license])
		_check(bool(meta.get("alpha_binary")) == true, "%s 声明硬 alpha" % asset_name)
		_validate_image(asset_name, texture_path, meta, allowed)

	print("VFX ASSET TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _validate_image(asset_name: String, texture_path: String, meta: Dictionary, allowed: Dictionary) -> void:
	var image := Image.new()
	var error := image.load(ProjectSettings.globalize_path(texture_path))
	_check(error == OK, "%s PNG 可解码" % asset_name)
	if error != OK:
		return
	var cell_w := int(meta.cell_w)
	var cell_h := int(meta.cell_h)
	var columns := int(meta.columns)
	var frames := int(meta.frames)
	var rows := int(ceil(float(frames) / float(columns)))
	_check(image.get_width() == cell_w * columns, "%s 条带宽度 = cell_w × columns" % asset_name)
	_check(image.get_height() == cell_h * rows, "%s 条带高度覆盖全部帧" % asset_name)
	var bad_alpha := 0
	var bad_color := 0
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var color: Color = image.get_pixel(x, y)
			var alpha8 := int(round(color.a * 255.0))
			if alpha8 != 0 and alpha8 != 255:
				bad_alpha += 1
				continue
			if alpha8 == 255:
				var hex_value := "#%02x%02x%02x" % [int(round(color.r * 255.0)), int(round(color.g * 255.0)), int(round(color.b * 255.0))]
				if not allowed.has(_normalized_hex(hex_value)):
					bad_color += 1
	_check(bad_alpha == 0, "%s alpha 仅为 0/255（异常 %d）" % [asset_name, bad_alpha])
	_check(bad_color == 0, "%s 不透明像素全部命中 32 色锁（异常 %d）" % [asset_name, bad_color])


func _test_sheet_player(asset_sheets: Dictionary) -> void:
	# 回归：VFX 条带必须真正挂到 Sprite2D.texture 上；此前局部变量遮蔽了
	# 继承属性，导致所有贴图型特效在游戏里完全不显示。
	var light := BattleVfxSheet.new()
	var light_ok := light.setup(asset_sheets.get("fx_arc_light_player", {}), 0.18, false, 0.72, 1)
	_check(light_ok, "轻弧条带 setup 成功")
	_check(light.texture != null, "轻弧条带已绑定 Sprite2D.texture")
	_check(light.texture is AtlasTexture, "轻弧条带使用 AtlasTexture")
	_check(light.play_duration >= 0.5, "轻弧按 authored 30fps 播放，而非压成 0.18s 闪帧")
	light.free()

	var heavy := BattleVfxSheet.new()
	var heavy_ok := heavy.setup(asset_sheets.get("fx_impact_heavy_player", {}), 0.34, false, 0.52, 2)
	_check(heavy_ok, "重击条带 setup 成功")
	_check(heavy.texture != null, "重击条带已绑定 Sprite2D.texture")
	_check(heavy.play_duration >= 0.6 and heavy.play_duration <= 0.8,
		"重击条带截取约 0.6-0.8s 的可读主段（实际 %.3f）" % heavy.play_duration)
	heavy.free()

	var aura := BattleVfxSheet.new()
	var aura_ok := aura.setup(asset_sheets.get("fx_aura_shield_player", {}), 0.0, false, 0.38, 2)
	_check(aura_ok and aura.loop, "护盾光环条带 setup 并保持循环")
	_check(aura.play_duration >= 2.0, "护盾光环按 authored 30fps 循环（实际 %.3f）" % aura.play_duration)
	aura.free()


func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_check(false, "无法打开 %s" % path)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	_check(parsed is Dictionary, "JSON 是对象：%s" % path)
	return parsed if parsed is Dictionary else {}


func _normalized_hex(value: String) -> String:
	return value.to_lower().strip_edges()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)
