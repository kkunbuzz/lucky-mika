extends Node2D
## 幸运米卡 —— 应用外壳（docs/026）
#
## 流程：
##   启动动画 → 主菜单 → 选关 → 关前剧情 → 战斗（波间商店）→ 结算 → 下一关
##
## Esc 层级（docs/025 §8 的返回规则）：
##   弹窗 → 暂停菜单 → 上一层。任何一级 Esc 都不会直接退出游戏。
##   波间商店里 Esc 无效 —— 必须买完或点"跳过"。

const SettingsType = preload("res://scripts/ui/game_settings.gd")
const TouchInputType = preload("res://scripts/ui/touch_input_state.gd")
const GameType = preload("res://scripts/game_model.gd")
const AudioDirectorType = preload("res://scripts/main_audio_director.gd")
const StateDirectorType = preload("res://scripts/main_state_director.gd")
const ProgressDirectorType = preload("res://scripts/main_progress_director.gd")
const LevelDirectorType = preload("res://scripts/main_level_director.gd")
const BattleFlowType = preload("res://scripts/main_battle_flow.gd")
const OverlayDirectorType = preload("res://scripts/main_overlay_director.gd")
const ScreenBuilderType = preload("res://scripts/main_screen_builder.gd")

const STATE_INTRO := "intro"
const STATE_HOME := "home"
const STATE_MENU := "menu"
const STATE_LEVELS := "levels"
const STATE_BATTLE := "battle"
const LEVEL_MAX := 10
# 大厅世界层最高到 100（窗景/纸箱浮层），全局模态必须压在家具和米卡之上。
const MODAL_Z := 120
const CONFIRM_Z := 200

var game = null
var state := STATE_MENU

var canvas = null
var backdrop = null
var ui_root = null
var content = null

var intro = null
var home = null
var main_menu = null
var level_select = null
var battle_root = null
var realtime_battle = null
var battle_shop = null
var lucky_stamp_panel = null
## 波末印章 → 商店的临时快照，保证只结算一次。
var _wave_luck := 0
var _wave_breakdown: Dictionary = {}
var _stamp_flow_active := false

var settings_panel = null
var pause_menu = null
var results_panel = null
var achievements_panel = null
var story_collection = null
var confirm_dialog = null
var story_panel = null
var ending_panel = null
var ending_finale_panel = null
var level1_outro_panel = null
var boss99_memory_panel = null
var build_overview = null
var touch_overlay = null

## 从暂停菜单打开设置时，关掉设置要回到暂停菜单而不是主菜单。
var _settings_return_to_pause := false

## 关前剧情结束后要继续进入的关卡。
var _pending_level := 0
## 选关页“全关预览”发起的战斗：跳过剧情、商店和存档，退出后恢复真实进度。
var _preview_run := false
var _current_story_id := ""
## 剧情面板是从家中收集册打开的：合纸后回到收集册，而不是进关卡。
var _collection_return := false
var _ending_first_view := true
var _ending_completion_recorded := false
var _last_achievements: Array = []
var _last_won := false
var _last_rank_info: Dictionary = {}
## 确认弹窗当前要执行的动作：quit / new_game。
var _pending_confirm_action := ""
## 家当前是否已经有一局可继续的冒险。不能只看 game.phase：结算/选关会把 phase 写成 title。
var _home_has_session := false
## 无头测试/截图可关闭落盘，避免写入真实 user:// 存档。
var save_enabled := true

## 音频收在 scripts/main_audio_director.gd；宿主只留 _build_audio/_play_music/_play_sfx 薄委托。
var _audio = AudioDirectorType.new()
## 状态切换收在 scripts/main_state_director.gd；宿主只留 _show_state / _refresh_* 薄委托。
var _state = StateDirectorType.new()
## 存档读写与成就结算收在 scripts/main_progress_director.gd；宿主只留薄委托。
var _progress = ProgressDirectorType.new()
## 关卡流程收在 scripts/main_level_director.gd；宿主只留同名薄委托。
var _level = LevelDirectorType.new()
## 战斗流程收在 scripts/main_battle_flow.gd；宿主只留同名薄委托。
var _battle_flow = BattleFlowType.new()
## 浮层与 Esc 层级收在 scripts/main_overlay_director.gd；宿主只留同名薄委托与 _input 转发。
var _overlays = OverlayDirectorType.new()
## 搭层与界面装配收在 scripts/main_screen_builder.gd；宿主只留三个薄委托。
var _screens = ScreenBuilderType.new()


func _init() -> void:
	_audio.initialize(self)
	_state.initialize(self)
	_progress.initialize(self)
	_level.initialize(self)
	_battle_flow.initialize(self)
	_overlays.initialize(self)
	_screens.initialize(self)


func _ready() -> void:
	randomize()
	game = GameType.new()
	SettingsType.apply_audio()
	SettingsType.apply_display()
	_build_audio()
	_build_layers()
	_build_screens()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_show_state(STATE_INTRO)
	intro.play()


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	# 退出主场景时清理触屏状态，保证离线单测与正常退出零残留、零 ObjectDB 泄漏。
	if touch_overlay != null and is_instance_valid(touch_overlay):
		touch_overlay.release_all()
	TouchInputType.reset()
	if _audio != null:
		_audio.stop_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		# 失焦先松开虚拟摇杆与蓄力，防止切回后持续跑动或卡在蓄力状态。
		if touch_overlay != null and is_instance_valid(touch_overlay):
			touch_overlay.release_all()
		TouchInputType.reset()
		if _overlays != null:
			_overlays.handle_window_focus_out()
		_sync_touch_overlay()


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if _overlays != null:
		_overlays.handle_joy_connection_changed(device, connected)


## ── 搭层 ────────────────────────────────────────────────────────────

func _build_layers() -> void:
	_screens.build_layers()


func _apply_ui_scale() -> void:
	_screens.apply_ui_scale()


func _build_screens() -> void:
	_screens.build_screens()


## ── 状态切换 ────────────────────────────────────────────────────────

func _show_state(next_state: String) -> void:
	_state.show_state(next_state)
	_sync_touch_overlay()


func _refresh_home() -> void:
	_state.refresh_home()


func _refresh_menu() -> void:
	_state.refresh_menu()


func _refresh_levels() -> void:
	_state.refresh_levels()


## ── 流程回调 ────────────────────────────────────────────────────────

func _on_intro_finished() -> void:
	_level.on_intro_finished()


func _load_latest_home_session() -> void:
	_progress.load_latest_session()


func _on_home_journal_pressed() -> void:
	_level.on_home_journal_pressed()


func _on_home_training_completed() -> void:
	if game != null:
		game.record_training_completed()
		var fresh: Array = _progress.settle_meta_achievements()
		if fresh.has("training_master"):
			_show_toast("手帐印章解锁：热身完毕 ★")


func _on_start_pressed() -> void:
	_level.on_start_pressed()


func _on_continue_pressed() -> void:
	_level.on_continue_pressed()


func _on_level_chosen(level_index: int) -> void:
	_level.on_level_chosen(level_index)


func _on_preview_mode_changed(enabled: bool) -> void:
	_level.on_preview_mode_changed(enabled)


func _request_level(level_index: int) -> void:
	_level.request_level(level_index)
	_sync_touch_overlay()


func _on_level_back() -> void:
	_level.on_level_back()


func _start_level(level_index: int) -> void:
	_level.start_level(level_index)
	_sync_touch_overlay()


func _start_boss_rush() -> void:
	_level.start_boss_rush()
	_sync_touch_overlay()


func _on_difficulty_changed(value: String) -> void:
	_level.on_difficulty_changed(value)


func _on_battle_wave_cleared(wave_index: int, _is_last: bool) -> void:
	_battle_flow.on_battle_wave_cleared(wave_index, _is_last)
	_sync_touch_overlay()


func _should_skip_final_wave_shop(is_last: bool) -> bool:
	return _battle_flow.should_skip_final_wave_shop(is_last)


func _on_stamp_finished(faces: Array, _stamps_left: int) -> void:
	_battle_flow.on_stamp_finished(faces, _stamps_left)
	_sync_touch_overlay()


func _points_for_faces(faces: Array) -> int:
	return _battle_flow.points_for_faces(faces)


func _open_wave_shop(faces: Array) -> void:
	_battle_flow.open_wave_shop(faces)
	_sync_touch_overlay()


func _on_card_bought(card_id: String, _price: int) -> void:
	_battle_flow.on_card_bought(card_id, _price)


func _on_shop_closed() -> void:
	_battle_flow.on_shop_closed()
	_sync_touch_overlay()


func _on_battle_finished(won: bool) -> void:
	_battle_flow.on_battle_finished(won)
	_sync_touch_overlay()


func _route_battle_completion(won: bool) -> void:
	_battle_flow.route_battle_completion(won)


func _should_play_final_ending(won: bool) -> bool:
	return _battle_flow.should_play_final_ending(won)


func _should_play_ending_finale(won: bool) -> bool:
	return _battle_flow.should_play_ending_finale(won)


func _should_play_level1_outro(won: bool) -> bool:
	return _battle_flow.should_play_level1_outro(won)


func _should_play_boss99_memory(won: bool) -> bool:
	return _battle_flow.should_play_boss99_memory(won)


func _start_ending() -> void:
	_battle_flow.start_ending()


func _start_ending_finale() -> void:
	_battle_flow.start_ending_finale(false)


func _on_ending_finale_finished() -> void:
	_battle_flow.on_ending_finale_finished()


func _on_home_replay_ending() -> void:
	_battle_flow.replay_ending_from_home()


func _battle_hp_text() -> String:
	return _battle_flow.battle_hp_text()


## 第 1 关插页播完（或跳过）后回到结算面板。
func _on_level1_outro_finished() -> void:
	_battle_flow.on_level1_outro_finished()


## 第 9 关《第 99 号病房》插页播完（或跳过）后回到结算面板。
func _on_boss99_memory_finished() -> void:
	_battle_flow.on_boss99_memory_finished()


func _on_ending_sequence_finished() -> void:
	_battle_flow.on_ending_sequence_finished()


func _on_ending_finished() -> void:
	_battle_flow.on_ending_finished()


func _show_results() -> void:
	_battle_flow.show_results()
	_sync_touch_overlay()


func _on_next_level() -> void:
	_battle_flow.on_next_level()


func _on_retry_level() -> void:
	_battle_flow.on_retry_level()


func _on_results_levels() -> void:
	_battle_flow.on_results_levels()


func _on_restart_level() -> void:
	_battle_flow.on_restart_level()


func _return_to_menu() -> void:
	_battle_flow.return_to_menu()


## ── 暂停 / 设置 / 浮层 ──────────────────────────────────────────────

func _open_pause() -> void:
	_overlays.open_pause()
	_sync_touch_overlay()


func _close_pause() -> void:
	_overlays.close_pause()
	_sync_touch_overlay()


func _open_settings() -> void:
	_overlays.open_settings()
	_sync_touch_overlay()


func _close_settings() -> void:
	_overlays.close_settings()
	_sync_touch_overlay()


func _open_achievements() -> void:
	_overlays.open_achievements()
	_sync_touch_overlay()


func _close_achievements() -> void:
	_overlays.close_achievements()
	_sync_touch_overlay()


func _open_collection() -> void:
	_overlays.open_collection()
	_sync_touch_overlay()


func _close_collection() -> void:
	_overlays.close_collection()
	_sync_touch_overlay()


func _open_story_from_collection(story_id: String) -> void:
	_overlays.open_story_from_collection(story_id)
	_sync_touch_overlay()


func _open_build_overview() -> void:
	_overlays.open_build_overview()
	_sync_touch_overlay()


func _close_build_overview() -> void:
	_overlays.close_build_overview()
	_sync_touch_overlay()


func _refresh_build_overview() -> void:
	_overlays.refresh_build_overview()


func _request_quit() -> void:
	_overlays.request_quit()
	_sync_touch_overlay()


func _request_new_game() -> void:
	_overlays.request_new_game()
	_sync_touch_overlay()


func _on_confirm_accepted() -> void:
	_overlays.on_confirm_accepted()
	_sync_touch_overlay()


func _on_confirm_cancelled() -> void:
	_overlays.on_confirm_cancelled()
	_sync_touch_overlay()


## ── 存档 ────────────────────────────────────────────────────────────

func _save_progress() -> void:
	_progress.save_progress()


## ── 音频 ────────────────────────────────────────────────────────────

func _build_audio() -> void:
	_audio.build()


func _play_music(kind: String) -> void:
	_audio.play_music(kind)


func _on_battle_music_requested(kind: String) -> void:
	if state != STATE_BATTLE:
		return
	if pause_menu != null and bool(pause_menu.visible):
		return
	if ending_finale_panel != null and bool(ending_finale_panel.visible):
		return
	if ending_panel != null and bool(ending_panel.visible):
		return
	_play_music(kind)


func _play_sfx(sfx_name: String) -> void:
	_audio.play_sfx(sfx_name)


## ── 输入（Esc 层级）────────────────────────────────────────────────

func _input(event: InputEvent) -> void:
	_overlays.handle_input(event)


func _is_battle_pad_dash(event: InputEvent) -> bool:
	return _overlays.is_battle_pad_dash(event)


func _is_home_training_pad_dash(event: InputEvent) -> bool:
	return _overlays.is_home_training_pad_dash(event)


func _handle_cancel() -> void:
	_overlays.handle_cancel()
	_sync_touch_overlay()


func _on_story_finished() -> void:
	_level.on_story_finished()
	_sync_touch_overlay()


## 同步触屏操控层模式（任何切态、开闭浮层或切设置时立刻刷新，零帧延迟）。
func _sync_touch_overlay() -> void:
	if touch_overlay != null and is_instance_valid(touch_overlay):
		touch_overlay.sync_from_host()


func _on_touch_controls_setting_changed(_mode: String = "") -> void:
	_sync_touch_overlay()


func _toggle_build_overview_from_touch() -> void:
	if state != STATE_BATTLE:
		return
	if realtime_battle != null and realtime_battle.is_dialogue_active():
		return
	if build_overview != null and bool(build_overview.visible):
		_close_build_overview()
	else:
		_open_build_overview()


## 轻提示：一条纸片小条，2 秒后自己消失。
func _show_toast(message: String) -> void:
	_overlays.show_toast(message)
