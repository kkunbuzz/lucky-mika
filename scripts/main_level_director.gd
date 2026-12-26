class_name MainLevelDirector
extends RefCounted
## 关卡流程：启动收尾、新开/继续、选关、关前剧情与开战。
#
# game、_preview_run、_pending_level、_current_story_id 等字段仍归 host；
# host 保留同名薄委托（白盒测试与信号接线不变）。
# host 不做强类型，派生局部量一律显式标类型。

const SettingsType = preload("res://scripts/ui/game_settings.gd")
const StoryLibraryType = preload("res://scripts/story_library.gd")

var _host = null
## 进入全关预览前保存真实主线关卡号，退出预览时还原，避免污染存档。
var _saved_campaign_level := 0


func initialize(host) -> void:
	_host = host


func on_intro_finished() -> void:
	_host._load_latest_home_session()
	_host._show_state(_host.STATE_HOME)


func on_home_journal_pressed() -> void:
	if not _host._home_has_session:
		_host.game.start_new_run()
		_host.game.difficulty = SettingsType.difficulty()
		_host.game.level = 1
		_host._home_has_session = true
	_host.home.close_overlays()
	_host._show_state(_host.STATE_LEVELS)


func on_start_pressed() -> void:
	# 新游戏：难度用主菜单里选的全局难度。
	_host.game.start_new_run()
	_host.game.difficulty = SettingsType.difficulty()
	_host.game.level = 1
	_host._home_has_session = true
	_host._show_state(_host.STATE_HOME)


func on_continue_pressed() -> void:
	if not _host._progress.continue_from_save():
		_host._show_toast("存档无效，已开始新游戏。")
		on_start_pressed()
		return
	_host._show_state(_host.STATE_HOME)


func on_level_chosen(level_index: int) -> void:
	var preview_on: bool = _host.level_select.is_preview_mode()
	if preview_on and not _host._preview_run and _host.game != null:
		_saved_campaign_level = int(_host.game.level)
	_host._preview_run = preview_on
	request_level(level_index)


func on_preview_mode_changed(enabled: bool) -> void:
	if enabled and not _host._preview_run and _host.game != null:
		_saved_campaign_level = int(_host.game.level)
	elif not enabled:
		restore_campaign_level_if_preview()
	_host._preview_run = enabled


func restore_campaign_level_if_preview() -> void:
	if _saved_campaign_level > 0 and _host != null and _host.game != null:
		_host.game.level = clampi(_saved_campaign_level, 1, _host.LEVEL_MAX)
	_saved_campaign_level = 0


## 先过一次该关的“关前剧情”，看完后再真正开战。
func request_level(level_index: int) -> void:
	var target: int = clampi(level_index, 1, _host.LEVEL_MAX)
	_host.game.level = target
	if _host._preview_run:
		start_level(target)
		return
	var story_id: String = StoryLibraryType.story_id_for_level(target)
	if not _host.game.is_story_seen(story_id):
		_host._pending_level = target
		_host._current_story_id = story_id
		_host.story_panel.open(story_id)
		_host._play_music("story_hospital" if story_id in ["before_9", "before_10"] else "home_rain")
		return
	start_level(target)


func on_level_back() -> void:
	_host._show_state(_host.STATE_HOME)


## 开始一场战斗。
func start_level(level_index: int) -> void:
	_host.game.level = level_index
	_host.game.difficulty = SettingsType.difficulty()
	if not _host._preview_run:
		_host._home_has_session = true
		if bool(_host.game.level_checkpoint_pending) and not (_host.game.level_checkpoint as Dictionary).is_empty():
			# 若上一场未结算即切关或重进，先回滚未通关的关内购卡与印章，避免强退换关绕过战败回滚。
			_host.game.retry_level()
			# retry_level() 会将 game.level 还原为旧关卡号，此处必须立刻恢复为当前真正要进的 level_index。
			_host.game.level = level_index
		var checkpoint: Dictionary = _host.game.level_checkpoint
		# 首次进入本关时冻结进关前快照（用于战败/强退回滚，防止关内买了词条故意送死刷构筑）。
		if checkpoint.is_empty() or int(checkpoint.get("level", 0)) != level_index:
			_host.game._capture_level_checkpoint()
		_host.game.level_checkpoint_pending = true
	_host._show_state(_host.STATE_BATTLE)
	_host.realtime_battle.difficulty = SettingsType.difficulty()
	_host.realtime_battle.set_final_encounter_enabled(level_index >= _host.LEVEL_MAX)
	if level_index >= _host.LEVEL_MAX and _host.game != null \
			and (_host.game.has_seen_ending() or _host.game.cleared_levels.has(_host.LEVEL_MAX)):
		var enc = _host.realtime_battle._final_encounter
		if enc != null:
			enc.mark_act_seen(enc.DIALOGUE_1_ID)
			enc.mark_act_seen(enc.DIALOGUE_2_ID)
			enc.mark_act_seen(enc.DIALOGUE_3_ID)
	_host.realtime_battle.set_stage_hazards_enabled(true)
	_host.realtime_battle.set_stage_advance_enabled(level_index < _host.LEVEL_MAX)
	_host.realtime_battle.set_banter_enabled(level_index in [2, 4, 6, 8, 9])
	var first_time_l1: bool = level_index == 1 and not _host._preview_run and not _host.game.cleared_levels.has(1)
	_host.realtime_battle.set_onboarding_enabled(first_time_l1)
	_host.realtime_battle.set_scene(_host.game.scene_for_level(level_index))
	_host.realtime_battle.set_level(level_index)
	_host.realtime_battle.sync_battle_music()
	# 换关、重打、回早期关卡刷分都恢复同一套已购构筑与跨关印章（最多 3 枚）。
	_host.realtime_battle.restore_persistent_traits(_host.game.owned_traits)
	if not _host._preview_run:
		_host.realtime_battle.restore_stamps(int(_host.game.stamps))
		_host._save_progress()


## 启动「梦境连战（Boss Rush）」：连续 6 场纯 1v1 Boss 车轮战（从头构筑，每战 5 骰超级商店）。
func start_boss_rush() -> void:
	_host._preview_run = false
	_host.game.difficulty = SettingsType.difficulty()
	_host.home.close_overlays()
	_host._show_state(_host.STATE_BATTLE)
	_host.realtime_battle.difficulty = SettingsType.difficulty()
	_host.realtime_battle.start_boss_rush()
	_host.realtime_battle.sync_battle_music()


func on_difficulty_changed(value: String) -> void:
	SettingsType.set_difficulty(value)
	_host.game.set_difficulty(value)


func on_story_finished() -> void:
	if _host._current_story_id != "":
		_host.game.mark_story_seen(_host._current_story_id)
		_host._current_story_id = ""
	if _host._collection_return:
		_host._collection_return = false
		_host.story_panel.visible = false
		_host._play_music("story")
		_host._open_collection()
		return
	if _host._pending_level > 0:
		var level_index: int = _host._pending_level
		_host._pending_level = 0
		start_level(level_index)
