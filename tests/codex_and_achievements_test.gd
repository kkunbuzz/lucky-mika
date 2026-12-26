extends SceneTree
## 小白猫统一、伏特克斯编号怪物图鉴、12 枚成就印章、木桩 5 项出招签注与 StartupIntro Logo 综合测试。

const MainType = preload("res://scripts/main_v2.gd")
const GameType = preload("res://scripts/game_model.gd")
const TraitsType = preload("res://scripts/battle_traits.gd")
const RosterType = preload("res://scripts/enemy_roster.gd")
const AchievementsType = preload("res://scripts/achievements.gd")
const AchievementsPanelType = preload("res://scripts/ui/achievements_panel.gd")
const CollectionPanelType = preload("res://scripts/ui/story_collection_panel.gd")
const TrainingType = preload("res://scripts/ui/mika_training.gd")
const IntroType = preload("res://scripts/ui/startup_intro.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_white_cat_unification_and_home_cat_preservation()
	await _test_monster_codex_dual_tab_and_old_save_backfill()
	await _test_twelve_achievements_and_ui_scales()
	await _test_training_checklist_and_intro_logo()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_white_cat_unification_and_home_cat_preservation() -> void:
	_check(String(BattleConfig.SUMMON_SPECS["cat"]["name"]) == "小白猫",
		"战斗召唤单位表名称已统一为小白猫")
	var cat_card: Dictionary = TraitsType.card_by_id("summon_cat")
	_check(String(cat_card.get("name", "")).contains("小白猫")
		and not String(cat_card.get("desc", "")).contains("黑猫"),
		"summon_cat 词条卡标题与描述全部统一为小白猫")
	var dog_card: Dictionary = TraitsType.card_by_id("summon_dog")
	_check(String(dog_card.get("desc", "")).contains("小白猫"),
		"summon_dog 协同描述已同步为小白猫护盾")
	var g := GameType.new()
	_check(g.get_alloc_label("cat_heal") == "小白猫回复", "角色属性标签统一为小白猫回复")

	_check(FileAccess.file_exists("res://assets/art/cast/cat_sheet_v3.png"),
		"战斗小白猫条带 cat_sheet_v3.png 完好")
	_check(FileAccess.file_exists("res://assets/art/ui_journal_v4/shop/trait_summon_cat.png"),
		"商店小白猫图标 trait_summon_cat.png 完好")
	_check(not FileAccess.file_exists("res://assets/art/cast/cat_sheet.png")
		and not FileAccess.file_exists("res://assets/art/cast/cat_16.png")
		and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://assets/art/cast/cat")),
		"废弃旧战斗猫贴图文件已清理干净")
	for home_strip in ["home_cat_idle.png", "home_cat_groom.png", "home_cat_sleep.png"]:
		_check(FileAccess.file_exists("res://assets/art/home/" + home_strip),
			"客厅家猫独立条带完整保留：%s" % home_strip)


func _test_monster_codex_dual_tab_and_old_save_backfill() -> void:
	_check(RosterType.codex_count() == 11, "主线编号图鉴共收录 11 种机器人（12号~99号）")
	var keys := RosterType.codex_keys()
	_check(keys[0] == "enemy_scout" and keys[-1] == "boss99", "编号图鉴严格按 12 号至 99 号升序排列")

	# 模拟老存档读档（无 codex_seen 字段，但 cleared_levels 含 1..10）：应自动回填全部 11 种型号
	var old_game := GameType.new()
	old_game.start_new_run()
	old_game.cleared_levels = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
	var snap := old_game.to_save()
	snap.erase("codex_seen")
	var restored := GameType.new()
	_check(restored.load_from_save(snap), "无 codex_seen 的旧存档可正常加载")
	_check(restored.codex_seen.size() == 11 and restored.codex_seen.has("boss99"),
		"旧存档按已通关关卡自动回填全部 11 种编号图鉴")

	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var album := CollectionPanelType.new()
	host.add_child(album)
	await process_frame
	await process_frame

	album.set_seen(["before_1", "before_2"])
	album.set_codex_seen(["enemy_scout", "enemy_guard", "boss99"])
	_check(album.active_tab() == CollectionPanelType.TAB_STORY, "收集册默认打开梦境手帐页签")
	_check(album._progress_label.text == "已收集 2 / 10 页", "梦境手帐页签保持原版进度文案")

	album.switch_tab(CollectionPanelType.TAB_CODEX)
	_check(album.active_tab() == CollectionPanelType.TAB_CODEX
		and album._codex_block.visible and not album._grid.visible,
		"切换编号图鉴页签显示 MonsterCodexBlock 并隐藏剧情网格")
	_check(album._progress_label.text == "已记录 3 / 11 种型号", "编号图鉴页签同步显示型号收集进度")

	album._codex_block.select_entry("boss99")
	_check(album._codex_block._detail_name_lbl.text.contains("陪护外壳")
		and album._codex_block._phase_toggle_btn.visible,
		"选中已解锁 99 号默认展示陪护外壳并提供形态切换按钮")
	album._codex_block._on_toggle_boss99_phase()
	_check(album._codex_block._detail_name_lbl.text.contains("裂壳核心"),
		"点击形态切换可查看 99 号 · 裂壳核心立绘与数值")

	album._codex_block.select_entry("boss_v3_surgeon")
	_check(album._codex_block._detail_lock_lbl.visible
		and album._codex_block._detail_name_lbl.text.contains("???"),
		"未遭遇型号保持加密剪影与未知提示，不提前剧透")

	host.queue_free()
	await process_frame


func _test_twelve_achievements_and_ui_scales() -> void:
	_check(AchievementsType.count() == 12, "成就总表扩充至 12 枚印章")
	var ctx := {
		"won": true,
		"difficulty": "hard",
		"damage_taken": 0,
		"duration": 38.0,
		"max_combo": 34,
		"max_luck": 85,
		"level": 10,
		"cleared_levels": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
		"all_allies_unlocked": true,
		"trait_count": 7,
		"codex_count": 11,
		"training_completed": true,
	}
	var unlocked := AchievementsType.evaluate(ctx, [])
	_check(unlocked.size() == 12, "全条件满足时一次性准确点亮全部 12 枚成就印章")

	# 校验 125% UI 缩放（1536×864）下三栏 12 枚成就面板与编号图鉴均不越出画布
	var scale_host := Control.new()
	scale_host.size = Vector2(1536.0, 864.0)
	root.add_child(scale_host)
	var ach_panel := AchievementsPanelType.new()
	scale_host.add_child(ach_panel)
	ach_panel.set_unlocked(unlocked)
	var album_panel := CollectionPanelType.new()
	scale_host.add_child(album_panel)
	album_panel.switch_tab(CollectionPanelType.TAB_CODEX)
	await process_frame
	await process_frame
	var ach_sheet := ach_panel.find_child("JournalSheet", true, false) as Control
	var alb_sheet := album_panel.find_child("JournalSheet", true, false) as Control
	var canvas_rect := scale_host.get_global_rect().grow(2.0)
	_check(ach_sheet != null and canvas_rect.encloses(ach_sheet.get_global_rect()),
		"125% UI 缩放下 12 枚三栏成就面板完整落在画布内")
	_check(alb_sheet != null and canvas_rect.encloses(alb_sheet.get_global_rect()),
		"125% UI 缩放下编号图鉴面板完整落在画布内")
	scale_host.queue_free()
	await process_frame


func _test_training_checklist_and_intro_logo() -> void:
	# 1. StartupIntro 占位标题牌已统一为无中文可爱 Logo
	var intro := IntroType.new()
	root.add_child(intro)
	await process_frame
	var logo_node := intro._plate.find_child("IntroLogo", true, false) as TextureRect
	_check(logo_node != null and logo_node.texture != null,
		"StartupIntro 占位标题牌已接入正式可爱英文 Logo")
	var has_old_cn := false
	for lbl in intro._plate.find_children("*", "Label", true, false):
		if (lbl as Label).text.contains("幸 运 米 卡"):
			has_old_cn = true
	_check(not has_old_cn, "StartupIntro 标题牌已移除旧中文大字标题，与主菜单视觉统一")
	intro.queue_free()

	# 2. MainV2 + 客厅木桩 5 项出招签注完成自动解锁 training_master 印章
	var main := MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	if main.intro != null and main.intro.visible:
		main._on_intro_finished()
	main.game.start_new_run()
	main._show_state(main.STATE_HOME)
	main.home._open_training()
	await process_frame

	var training: TrainingType = main.home._training
	var checklist_card := training.find_child("TrainingChecklist", true, false) as Control
	_check(checklist_card != null and checklist_card.visible, "客厅木桩练习场显示手帐出招签注便签")
	for item_id in ["stance_switch", "heavy_hit", "aerial_followup", "fireball_hit", "charge_blast"]:
		training.mark_checklist_item(item_id)
	_check(training.is_checklist_complete(), "5 项核心招式签注全部打勾完成")
	_check(main.game.training_completed and main.game.unlocked_achievements.has("training_master"),
		"木桩 5 项签注满额自动记录进度并解锁『热身完毕』成就印章")

	main.queue_free()
	await process_frame


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)
