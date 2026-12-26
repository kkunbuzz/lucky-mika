class_name MainStateDirector
extends RefCounted
## 外壳状态切换：五个顶层状态之间的显隐、冻结与音乐，以及三页刷新。
#
# 状态字段与各界面节点仍归 host；这里只管"切到哪个状态、谁可见、谁冻结、
# 播什么音乐"。host 保留 _show_state / _refresh_* 薄委托（白盒测试与信号接线不变）。
# host 不做强类型，派生局部量一律显式标类型。

const SettingsType = preload("res://scripts/ui/game_settings.gd")
const SaveType = preload("res://scripts/save_manager.gd")
const BossRushType = preload("res://scripts/boss_rush_director.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func show_state(next_state: String) -> void:
	if _host.ending_finale_panel != null and bool(_host.ending_finale_panel.visible):
		_host._battle_flow.cancel_ending_finale_silently()
	_host.state = next_state
	_host.home.visible = next_state == _host.STATE_HOME
	_host.home.set_frozen(next_state != _host.STATE_HOME)
	if next_state != _host.STATE_BATTLE and _host.lucky_stamp_panel != null:
		_host.lucky_stamp_panel.visible = false
		_host._stamp_flow_active = false
	if next_state != _host.STATE_HOME:
		_host.home.close_overlays()
	_host.main_menu.visible = next_state == _host.STATE_MENU
	_host.level_select.visible = next_state == _host.STATE_LEVELS
	_host.battle_root.visible = next_state == _host.STATE_BATTLE
	# 不在战斗里就把战斗整个冻住，别在菜单背后偷偷打怪。
	if _host.realtime_battle != null:
		var mode := Node.PROCESS_MODE_INHERIT
		if next_state != _host.STATE_BATTLE:
			mode = Node.PROCESS_MODE_DISABLED
		_host.realtime_battle.process_mode = mode
	if next_state == _host.STATE_HOME:
		refresh_home()
		var max_lv: int = int(_host.LEVEL_MAX)
		var is_sunny_home: bool = _host.game != null and _host.game.cleared_levels.has(max_lv)
		_host._play_music("home_sunny" if is_sunny_home else "home_rain")
	elif next_state == _host.STATE_MENU:
		refresh_menu()
		_host.main_menu.focus_first()
		_host._play_music("story")
	elif next_state == _host.STATE_LEVELS:
		refresh_levels()
		_host.level_select.focus_default()
		_host._play_music("story")
	elif next_state == _host.STATE_BATTLE:
		_host._play_music("main")


func refresh_home() -> void:
	if _host.home == null:
		return
	var max_lv: int = int(_host.LEVEL_MAX)
	# 仅当当前周目已真正通关第 10 关时进入 06:12 放晴态；避免二周目打到第 10 关前或全关预览第 10 关时提前剧透放晴。
	var is_sunny: bool = _host.game.cleared_levels.has(max_lv)
	_host.home.set_morning_clear(is_sunny)
	_host.home.set_session_summary(
		_host.game.cleared_levels.size(),
		_host.game.highest_unlocked(),
		_host._home_has_session,
		SettingsType.difficulty()
	)
	_host.home.set_boss_rush_state(
		BossRushType.is_unlocked(_host.game),
		String(_host.game.boss_rush_best_rank)
	)
	if _host.home.has_method("set_unlocked_companions"):
		_host.home.set_unlocked_companions(_host.game.summoned_allies)


func refresh_menu() -> void:
	_host.main_menu.set_continue_enabled(SaveType.has_save())
	_host.main_menu.set_difficulty(SettingsType.difficulty())


func refresh_levels() -> void:
	_host.level_select.set_progress(
		_host.game.highest_unlocked(),
		_host.game.cleared_levels.duplicate(),
		_host.game.level_ranks.duplicate(true)
	)
