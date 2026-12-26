class_name MainScreenBuilder
extends RefCounted
## 搭层与界面装配：CanvasLayer / 背景 / UI 根节点，以及全部界面节点的创建与信号接线。
#
# 节点仍挂在 host 下（层级、z_index、创建顺序与绘制层级都不变），字段写回 host；
# 信号一律接到 host 的同名薄委托。host 不做强类型，派生局部量一律显式标类型。

const ThemeType = preload("res://scripts/ui/paper_theme.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")
const BackdropType = preload("res://scripts/ui/parallax_backdrop.gd")
const IntroType = preload("res://scripts/ui/startup_intro.gd")
const HomeType = preload("res://scripts/ui/mika_home.gd")
const MainMenuType = preload("res://scripts/ui/main_menu.gd")
const LevelSelectType = preload("res://scripts/ui/level_select.gd")
const RealtimeBattleType = preload("res://scripts/realtime_battle.gd")
const BattleShopType = preload("res://scripts/battle_shop.gd")
const LuckyStampPanelType = preload("res://scripts/ui/lucky_stamp_panel.gd")
const StoryType = preload("res://scripts/ui/story_panel.gd")
const EndingType = preload("res://scripts/ui/ending_panel.gd")
const EndingFinaleType = preload("res://scripts/ui/ending_finale_panel.gd")
const OutroType = preload("res://scripts/ui/post_level_anim_panel.gd")
const ResultsType = preload("res://scripts/ui/results_panel.gd")
const PauseMenuType = preload("res://scripts/ui/pause_menu.gd")
const BuildType = preload("res://scripts/ui/build_overview.gd")
const AchievementsPanelType = preload("res://scripts/ui/achievements_panel.gd")
const StoryCollectionType = preload("res://scripts/ui/story_collection_panel.gd")
const SettingsPanelType = preload("res://scripts/ui/settings_panel.gd")
const ConfirmType = preload("res://scripts/ui/confirm_dialog.gd")
const TouchOverlayType = preload("res://scripts/ui/mobile_touch_overlay.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func build_layers() -> void:
	_host.canvas = CanvasLayer.new()
	_host.canvas.name = "UiCanvas"
	_host.add_child(_host.canvas)

	_host.backdrop = BackdropType.new()
	_host.backdrop.name = "Backdrop"
	_host.canvas.add_child(_host.backdrop)

	_host.ui_root = Control.new()
	_host.ui_root.name = "UiRoot"
	_host.ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.ui_root.theme = ThemeType.build_theme()
	_host.canvas.add_child(_host.ui_root)

	# content 承载所有界面，用它做 UI 缩放（1.0 = 原尺寸）。
	_host.content = Control.new()
	_host.content.name = "Content"
	_host.content.anchor_left = 0.0
	_host.content.anchor_top = 0.0
	_host.content.anchor_right = 0.0
	_host.content.anchor_bottom = 0.0
	_host.content.position = Vector2.ZERO
	_host.content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.ui_root.add_child(_host.content)
	_host.ui_root.resized.connect(Callable(_host, "_apply_ui_scale"))
	apply_ui_scale()


func apply_ui_scale() -> void:
	if _host.content == null or _host.ui_root == null:
		return
	var scale_factor := SettingsType.ui_scale()
	_host.content.scale = Vector2(scale_factor, scale_factor)
	_host.content.pivot_offset = Vector2.ZERO
	_host.content.size = _host.ui_root.size / maxf(scale_factor, 0.01)


func build_screens() -> void:
	# 启动动画
	_host.intro = IntroType.new()
	_host.intro.name = "StartupIntro"
	_host.intro.finished.connect(Callable(_host, "_on_intro_finished"))
	_host.content.add_child(_host.intro)

	# 大厅：启动动画结束后进入米卡的家，家本身是主界面。
	_host.home = HomeType.new()
	_host.home.name = "MikaHome"
	_host.home.visible = false
	_host.home.sfx = Callable(_host, "_play_sfx")
	_host.home.journal_pressed.connect(Callable(_host, "_on_home_journal_pressed"))
	_host.home.new_game_pressed.connect(Callable(_host, "_request_new_game"))
	_host.home.settings_pressed.connect(Callable(_host, "_open_settings"))
	_host.home.achievements_pressed.connect(Callable(_host, "_open_achievements"))
	_host.home.collection_pressed.connect(Callable(_host, "_open_collection"))
	_host.home.quit_pressed.connect(Callable(_host, "_request_quit"))
	_host.home.difficulty_changed.connect(Callable(_host, "_on_difficulty_changed"))
	_host.home.replay_ending_pressed.connect(Callable(_host, "_on_home_replay_ending"))
	_host.home.training_completed.connect(Callable(_host, "_on_home_training_completed"))
	_host.home.boss_rush_pressed.connect(Callable(_host, "_start_boss_rush"))
	_host.content.add_child(_host.home)

	# 主菜单
	_host.main_menu = MainMenuType.new()
	_host.main_menu.name = "MainMenu"
	_host.main_menu.start_pressed.connect(Callable(_host, "_on_start_pressed"))
	_host.main_menu.continue_pressed.connect(Callable(_host, "_on_continue_pressed"))
	_host.main_menu.achievements_pressed.connect(Callable(_host, "_open_achievements"))
	_host.main_menu.settings_pressed.connect(Callable(_host, "_open_settings"))
	_host.main_menu.quit_pressed.connect(Callable(_host, "_request_quit"))
	_host.main_menu.difficulty_changed.connect(Callable(_host, "_on_difficulty_changed"))
	_host.content.add_child(_host.main_menu)

	# 选关
	_host.level_select = LevelSelectType.new()
	_host.level_select.name = "LevelSelect"
	_host.level_select.level_chosen.connect(Callable(_host, "_on_level_chosen"))
	_host.level_select.preview_mode_changed.connect(Callable(_host, "_on_preview_mode_changed"))
	_host.level_select.back_pressed.connect(Callable(_host, "_on_level_back"))
	_host.level_select.collection_pressed.connect(Callable(_host, "_open_collection"))
	_host.content.add_child(_host.level_select)

	# 战斗（含波间商店）
	_host.battle_root = Control.new()
	_host.battle_root.name = "BattleRoot"
	_host.battle_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.battle_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.content.add_child(_host.battle_root)

	_host.realtime_battle = RealtimeBattleType.new()
	_host.realtime_battle.name = "RealtimeBattle"
	_host.realtime_battle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 战场自己没有音频节点，把播放能力借给它（无头测试里是空 Callable，自动静音）。
	_host.realtime_battle.sfx = Callable(_host, "_play_sfx")
	_host.realtime_battle.music = Callable(_host, "_on_battle_music_requested")
	_host.realtime_battle.wave_cleared.connect(Callable(_host, "_on_battle_wave_cleared"))
	_host.realtime_battle.battle_finished.connect(Callable(_host, "_on_battle_finished"))
	_host.battle_root.add_child(_host.realtime_battle)

	_host.battle_shop = BattleShopType.new()
	_host.battle_shop.name = "BattleShop"
	_host.battle_shop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.battle_shop.card_bought.connect(Callable(_host, "_on_card_bought"))
	_host.battle_shop.shop_closed.connect(Callable(_host, "_on_shop_closed"))
	_host.battle_root.add_child(_host.battle_shop)

	# 波末「幸运印章」：z_index 45，压在商店 40 之上；默认焦点在保留。
	_host.lucky_stamp_panel = LuckyStampPanelType.new()
	_host.lucky_stamp_panel.name = "LuckyStampPanel"
	_host.lucky_stamp_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.lucky_stamp_panel.finished.connect(Callable(_host, "_on_stamp_finished"))
	_host.battle_root.add_child(_host.lucky_stamp_panel)

	# 各种浮层
	_host.story_panel = StoryType.new()
	_host.story_panel.name = "StoryPanel"
	_host.story_panel.visible = false
	# 要能盖住家中收集册（_host.MODAL_Z）；关前剧情流程中没有其他同屏浮层。
	_host.story_panel.z_index = _host.MODAL_Z + 10
	_host.story_panel.sfx = Callable(_host, "_play_sfx")
	_host.story_panel.finished.connect(Callable(_host, "_on_story_finished"))
	_host.content.add_child(_host.story_panel)

	# 第 10 关结局：压在所有战斗/结算浮层之上，自带 Esc 与跳过确认层。
	_host.ending_panel = EndingType.new()
	_host.ending_panel.name = "EndingPanel"
	_host.ending_panel.visible = false
	_host.ending_panel.z_index = 80
	_host.ending_panel.sequence_finished.connect(Callable(_host, "_on_ending_sequence_finished"))
	_host.ending_panel.results_requested.connect(Callable(_host, "_show_results"))
	_host.ending_panel.finished.connect(Callable(_host, "_on_ending_finished"))
	_host.content.add_child(_host.ending_panel)

	# 第 10 关对话 3 后的 16 秒纯视觉情绪收尾大片（同时支持放晴大厅窗景重温）。
	_host.ending_finale_panel = EndingFinaleType.new()
	_host.ending_finale_panel.name = "EndingFinalePanel"
	_host.ending_finale_panel.visible = false
	_host.ending_finale_panel.z_index = _host.MODAL_Z + 15
	_host.ending_finale_panel.finished.connect(Callable(_host, "_on_ending_finale_finished"))
	_host.content.add_child(_host.ending_finale_panel)

	# 第 1 关通关后的 10 秒插页：胜利 → 插页 → 结算。压在结算之上，自带跳过与 Esc。
	_host.level1_outro_panel = OutroType.new()
	_host.level1_outro_panel.name = "Level1OutroPanel"
	_host.level1_outro_panel.visible = false
	_host.level1_outro_panel.z_index = 70
	_host.level1_outro_panel.finished.connect(Callable(_host, "_on_level1_outro_finished"))
	_host.content.add_child(_host.level1_outro_panel)

	# 第 9 关通关后的 19.5 秒《第 99 号病房》插页：复用参数化面板，独立信号回落结算。
	_host.boss99_memory_panel = OutroType.new()
	_host.boss99_memory_panel.name = "Boss99MemoryPanel"
	_host.boss99_memory_panel.configure_sequence(OutroType.SEQUENCE_BOSS99_MEMORY)
	_host.boss99_memory_panel.visible = false
	_host.boss99_memory_panel.z_index = 70
	_host.boss99_memory_panel.finished.connect(Callable(_host, "_on_boss99_memory_finished"))
	_host.content.add_child(_host.boss99_memory_panel)

	_host.results_panel = ResultsType.new()
	_host.results_panel.name = "ResultsPanel"
	_host.results_panel.visible = false
	_host.results_panel.z_index = 75
	_host.results_panel.next_pressed.connect(Callable(_host, "_on_next_level"))
	_host.results_panel.retry_pressed.connect(Callable(_host, "_on_retry_level"))
	_host.results_panel.menu_pressed.connect(Callable(_host, "_return_to_menu"))
	_host.results_panel.levels_pressed.connect(Callable(_host, "_on_results_levels"))
	_host.content.add_child(_host.results_panel)

	_host.pause_menu = PauseMenuType.new()
	_host.pause_menu.name = "PauseMenu"
	_host.pause_menu.visible = false
	_host.pause_menu.z_index = _host.MODAL_Z - 5
	_host.pause_menu.resume_pressed.connect(Callable(_host, "_close_pause"))
	_host.pause_menu.settings_pressed.connect(Callable(_host, "_open_settings"))
	_host.pause_menu.restart_pressed.connect(Callable(_host, "_on_restart_level"))
	_host.pause_menu.menu_pressed.connect(Callable(_host, "_return_to_menu"))
	_host.pause_menu.quit_pressed.connect(Callable(_host, "_request_quit"))
	_host.content.add_child(_host.pause_menu)

	_host.build_overview = BuildType.new()
	_host.build_overview.name = "BuildOverview"
	_host.build_overview.visible = false
	_host.build_overview.z_index = _host.MODAL_Z - 8
	_host.build_overview.closed.connect(Callable(_host, "_close_build_overview"))
	_host.content.add_child(_host.build_overview)

	_host.achievements_panel = AchievementsPanelType.new()
	_host.achievements_panel.name = "AchievementsPanel"
	_host.achievements_panel.visible = false
	_host.achievements_panel.z_index = _host.MODAL_Z
	_host.achievements_panel.closed.connect(Callable(_host, "_close_achievements"))
	_host.content.add_child(_host.achievements_panel)

	_host.story_collection = StoryCollectionType.new()
	_host.story_collection.name = "StoryCollectionPanel"
	_host.story_collection.visible = false
	_host.story_collection.z_index = _host.MODAL_Z
	_host.story_collection.story_chosen.connect(Callable(_host, "_open_story_from_collection"))
	_host.story_collection.closed.connect(Callable(_host, "_close_collection"))
	_host.content.add_child(_host.story_collection)

	_host.settings_panel = SettingsPanelType.new()
	_host.settings_panel.name = "SettingsPanel"
	_host.settings_panel.visible = false
	_host.settings_panel.z_index = _host.MODAL_Z
	_host.settings_panel.closed.connect(Callable(_host, "_close_settings"))
	_host.settings_panel.ui_scale_changed.connect(func(_value: float) -> void: apply_ui_scale())
	_host.content.add_child(_host.settings_panel)

	_host.confirm_dialog = ConfirmType.new()
	_host.confirm_dialog.name = "ConfirmDialog"
	_host.confirm_dialog.visible = false
	_host.confirm_dialog.z_index = _host.CONFIRM_Z
	_host.confirm_dialog.confirmed.connect(Callable(_host, "_on_confirm_accepted"))
	_host.confirm_dialog.cancelled.connect(Callable(_host, "_on_confirm_cancelled"))
	_host.content.add_child(_host.confirm_dialog)

	# 移动端触屏操控层：挂在独立 CanvasLayer（layer=2），不受内容缩放影响；
	# 所有弹窗/暂停/商店/剧情/对话出现时自动隐藏，避免挡住任何交互界面。
	_host.touch_overlay = TouchOverlayType.new()
	_host.touch_overlay.name = "MobileTouchOverlay"
	_host.add_child(_host.touch_overlay)
	_host.touch_overlay.bind_callbacks(
		Callable(_host, "_open_pause"),
		Callable(_host, "_toggle_build_overview_from_touch")
	)
	_host.touch_overlay.bind_host(_host)
	if _host.settings_panel != null and _host.settings_panel.has_signal("touch_controls_mode_changed"):
		_host.settings_panel.connect("touch_controls_mode_changed", Callable(_host, "_on_touch_controls_setting_changed"))
