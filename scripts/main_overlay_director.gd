class_name MainOverlayDirector
extends RefCounted
## 浮层编排与 Esc 层级：暂停、设置、成就、收集册、构筑总览、确认弹窗与轻提示。
#
# 各浮层节点与 _settings_return_to_pause / _pending_confirm_action 等字段仍归 host；
# host 保留同名薄委托与 _input 转发（白盒测试与信号接线不变）。
# host 不做强类型，派生局部量一律显式标类型。

const ThemeType = preload("res://scripts/ui/paper_theme.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func _sync_pause_context() -> void:
	if _host.pause_menu == null:
		return
	var battle = _host.realtime_battle
	var is_rush: bool = battle != null and bool(battle.boss_rush_mode)
	var level_num: int = int(battle.level) if battle != null and int(battle.level) > 0 else int(_host.game.level)
	var diff: String = String(battle.difficulty) if battle != null and not String(battle.difficulty).is_empty() else "simple"
	var trait_count: int = battle.owned_traits.size() if battle != null else _host.game.owned_traits.size()
	var wave_num: int = int(battle.wave_index) + 1 if battle != null else 0
	var wave_total: int = battle.WAVES.size() if battle != null else 0
	_host.pause_menu.set_context(level_num, diff, trait_count, wave_num, wave_total, is_rush)


func open_pause() -> void:
	if _host.state != _host.STATE_BATTLE or _host.battle_shop.visible:
		return
	if _host.realtime_battle != null and String(_host.realtime_battle.state) != "running":
		return
	_sync_pause_context()
	_host.pause_menu.visible = true
	# 暂停前先松开蓄力，防止暂停/失焦期间按键抬起事件丢失导致恢复后一直卡蓄力。
	if _host.realtime_battle != null and _host.realtime_battle.has_method("end_charge_shot"):
		_host.realtime_battle.end_charge_shot()
	# 冻结战斗：整个战斗子树停止处理输入和逻辑。
	_host.realtime_battle.process_mode = Node.PROCESS_MODE_DISABLED
	_host.pause_menu.focus_first()
	_host._play_music("pause_calm")


func close_pause() -> void:
	_host.pause_menu.visible = false
	if _host.state == _host.STATE_BATTLE:
		_host.realtime_battle.process_mode = Node.PROCESS_MODE_INHERIT
		_host._play_music("main")


func open_settings() -> void:
	_host._settings_return_to_pause = _host.pause_menu.visible
	if _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.set_frozen(true)
	_host.settings_panel.visible = true
	if _host.settings_panel.has_method("focus_first"):
		_host.settings_panel.focus_first()


func _should_keep_home_frozen() -> bool:
	return _host.ending_finale_panel != null and bool(_host.ending_finale_panel.visible)


func _restore_finale_focus_if_needed() -> void:
	if _should_keep_home_frozen() and _host.ending_finale_panel._skip_button != null \
			and _host.ending_finale_panel._skip_button.is_inside_tree():
		_host.ending_finale_panel._skip_button.grab_focus()


## 关闭顶层模态后把焦点还给当前底层界面，确保纯手柄/键盘导航不会丢焦点。
func _restore_underlying_focus() -> void:
	if _host.state == _host.STATE_MENU and _host.main_menu != null:
		_host.main_menu.focus_first()
	elif _host.state == _host.STATE_LEVELS and _host.level_select != null:
		_host.level_select.focus_default()
	elif _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.focus_first()


func close_settings() -> void:
	if _host.settings_panel.has_method("cancel_rebind"):
		_host.settings_panel.cancel_rebind()
	_host.settings_panel.visible = false
	# 实时同步减少闪光、震屏强度与自定义改键到战斗/训练 VFX 与 HUD。
	if _host.realtime_battle != null:
		if _host.realtime_battle.vfx != null:
			_host.realtime_battle.vfx.set_reduce_flash(SettingsType.reduce_flash())
			_host.realtime_battle.vfx.set_shake_strength(SettingsType.shake_strength())
		if _host.realtime_battle._hud != null and _host.realtime_battle._hud.has_method("refresh_key_hints"):
			_host.realtime_battle._hud.refresh_key_hints()
		if _host.realtime_battle.has_method("sync_actor_outline_settings"):
			_host.realtime_battle.sync_actor_outline_settings()
	if _host.home != null and _host.home._overlays != null and _host.home._overlays.training != null:
		var tr = _host.home._overlays.training
		if tr.get("_vfx") != null:
			tr._vfx.set_reduce_flash(SettingsType.reduce_flash())
			tr._vfx.set_shake_strength(SettingsType.shake_strength())
	if _host.state == _host.STATE_LEVELS:
		_host._refresh_levels()
	if _host._settings_return_to_pause:
		_host._settings_return_to_pause = false
		_sync_pause_context()
		_host.pause_menu.visible = true
		_host.pause_menu.focus_first()
	elif _should_keep_home_frozen():
		_restore_finale_focus_if_needed()
	elif _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.set_frozen(false)
		_restore_underlying_focus()
	else:
		_restore_underlying_focus()


func open_achievements() -> void:
	if _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.set_frozen(true)
	_host.achievements_panel.set_unlocked(_host.game.unlocked_achievements)
	_host.achievements_panel.visible = true
	if _host.achievements_panel.has_method("focus_first"):
		_host.achievements_panel.focus_first()


func close_achievements() -> void:
	_host.achievements_panel.visible = false
	if _should_keep_home_frozen():
		_restore_finale_focus_if_needed()
	elif _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.set_frozen(false)
		_restore_underlying_focus()
	else:
		_restore_underlying_focus()


## 剧情收集册：家中顶部按钮与书桌手帐（选关页）共用一个入口。
func open_collection() -> void:
	if _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.set_frozen(true)
	_host.story_collection.set_seen(_host.game.story_seen.duplicate())
	if _host.story_collection.has_method("set_codex_seen"):
		_host.story_collection.set_codex_seen(_host.game.codex_seen.duplicate())
	_host.story_collection.visible = true
	if _host.story_collection.has_method("focus_first"):
		_host.story_collection.focus_first()


func close_collection() -> void:
	_host.story_collection.visible = false
	if _should_keep_home_frozen():
		_restore_finale_focus_if_needed()
	elif _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.set_frozen(false)
		_restore_underlying_focus()
	else:
		_restore_underlying_focus()


## 从收集册重读一页剧情：藏起册子，复用关前剧情的同一套阅读纸。
func open_story_from_collection(story_id: String) -> void:
	_host._collection_return = true
	_host.story_collection.visible = false
	_host._current_story_id = ""
	_host.story_panel.open(story_id)
	_host._play_music("story_hospital" if story_id in ["before_9", "before_10"] else "home_rain")


func open_build_overview() -> void:
	if _host.state != _host.STATE_BATTLE:
		return
	refresh_build_overview()
	_host.build_overview.visible = true
	if _host.build_overview.has_method("focus_first"):
		_host.build_overview.focus_first()


func close_build_overview() -> void:
	_host.build_overview.visible = false


func refresh_build_overview() -> void:
	if _host.realtime_battle == null or _host.build_overview == null:
		return
	var hero = _host.realtime_battle.main_hero()
	var hp := 0
	var max_hp := 0
	if hero != null:
		hp = hero.hp
		max_hp = hero.max_hp
	_host.build_overview.set_build(
		_host.realtime_battle.owned_traits, hp, max_hp, String(_host.realtime_battle.difficulty))


func request_quit() -> void:
	_host._pending_confirm_action = "quit"
	if _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.set_frozen(true)
	_host.confirm_dialog.open("退出游戏", "确定要退出《幸运米卡》吗？未保存的进度会丢失。", true)


func request_new_game() -> void:
	_host._pending_confirm_action = "new_game"
	if _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.set_frozen(true)
	_host.confirm_dialog.open(
		"重新开始",
		"确定撕掉当前手帐、从第一页重新开始吗？已通关进度和构筑都会清零。",
		true
	)


func on_confirm_accepted() -> void:
	if _host.confirm_dialog != null:
		_host.confirm_dialog.visible = false
	if _host._pending_confirm_action == "new_game":
		_host._pending_confirm_action = ""
		var cancelled_finale := _should_keep_home_frozen()
		if cancelled_finale:
			_host._battle_flow.cancel_ending_finale_silently()
		_host.game.start_new_run()
		_host.game.difficulty = SettingsType.difficulty()
		_host.game.level = 1
		if _host.realtime_battle != null and _host.realtime_battle._final_encounter != null:
			_host.realtime_battle._final_encounter.reset_seen_acts()
		_host._home_has_session = true
		_host._save_progress()
		if _host.state == _host.STATE_HOME and _host.home != null:
			_host.home.set_frozen(false)
			_host._refresh_home()
			_host._play_music("home_rain")
		return
	_host._pending_confirm_action = ""
	_host.get_tree().quit()


func on_confirm_cancelled() -> void:
	if _host.confirm_dialog != null:
		_host.confirm_dialog.visible = false
	_host._pending_confirm_action = ""
	if _should_keep_home_frozen():
		_restore_finale_focus_if_needed()
	elif _host.pause_menu != null and bool(_host.pause_menu.visible):
		_host.pause_menu.focus_first()
	elif _host.state == _host.STATE_HOME and _host.home != null:
		_host.home.set_frozen(false)
		_restore_underlying_focus()
	else:
		_restore_underlying_focus()


## 是否正处于可自动暂停的实机战斗中（无任何模态遮挡）。
func _is_active_unpaused_battle() -> bool:
	if _host.state != _host.STATE_BATTLE or _host.realtime_battle == null:
		return false
	if _host.realtime_battle.state != "running":
		return false
	if _host.pause_menu.visible or _host.battle_shop.visible \
			or _host.lucky_stamp_panel.visible or _host.results_panel.visible \
			or _host.build_overview.visible \
			or _host.story_panel.visible or _host.confirm_dialog.visible \
			or _host.settings_panel.visible or _host.achievements_panel.visible:
		return false
	if (_host.ending_panel != null and _host.ending_panel.visible) \
			or (_host.ending_finale_panel != null and _host.ending_finale_panel.visible) \
			or (_host.level1_outro_panel != null and _host.level1_outro_panel.visible) \
			or (_host.boss99_memory_panel != null and _host.boss99_memory_panel.visible):
		return false
	return true


## 切屏失焦（Alt-Tab）时自动暂停战斗并清掉按住状态，避免玩家回来时米卡已经倒地。
func handle_window_focus_out() -> void:
	if _is_active_unpaused_battle():
		open_pause()
	elif _host.state == _host.STATE_HOME and _host.home != null:
		if _host.home._movement != null:
			_host.home._movement.reset_hold()
		if _host.home._overlays != null and _host.home._overlays.is_training_active():
			var tr = _host.home._overlays.training
			if tr != null and tr.has_method("end_charge_shot"):
				tr.end_charge_shot()


## 手柄热拔出/断电时自动暂停战斗并弹轻提示，避免无线手柄断连导致白挨打。
func handle_joy_connection_changed(_device: int, connected: bool) -> void:
	if connected:
		return
	if _is_active_unpaused_battle():
		open_pause()
		show_toast("手柄已断开 · 已自动暂停")


func handle_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		# 战斗进行中，手柄 B 是翻滚；这里放行给 realtime_battle 消费，
		# 否则默认 ui_cancel 会先把 B 吃掉去开暂停。暂停改用手柄 Start / Esc。
		if is_battle_pad_dash(event):
			return
		if is_home_training_pad_dash(event):
			return
		handle_cancel()
		_host.get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		if pad.pressed and pad.button_index == JOY_BUTTON_START and _host.state == _host.STATE_BATTLE \
				and (_host.ending_panel == null or not _host.ending_panel.visible) \
				and (_host.ending_finale_panel == null or not _host.ending_finale_panel.visible) \
				and (_host.results_panel == null or not _host.results_panel.visible):
			handle_cancel()
			_host.get_viewport().set_input_as_handled()
			return
		# 手柄 Select / Back 键在战斗中开关「本局构筑」，对齐键盘 Tab 键。
		if pad.pressed and pad.button_index == JOY_BUTTON_BACK and _host.state == _host.STATE_BATTLE \
				and (_host.ending_panel == null or not _host.ending_panel.visible) \
				and (_host.ending_finale_panel == null or not _host.ending_finale_panel.visible) \
				and (_host.level1_outro_panel == null or not _host.level1_outro_panel.visible) \
				and (_host.boss99_memory_panel == null or not _host.boss99_memory_panel.visible) \
				and (_host.story_panel == null or not _host.story_panel.visible) \
				and (_host.results_panel == null or not _host.results_panel.visible) \
				and not _host.settings_panel.visible and not _host.confirm_dialog.visible \
				and not _host.pause_menu.visible:
			if _is_battle_dialogue_blocking_overlay():
				_host.get_viewport().set_input_as_handled()
				return
			if _host.build_overview.visible:
				close_build_overview()
			else:
				open_build_overview()
			_host.get_viewport().set_input_as_handled()
			return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_TAB:
			if _host.ending_finale_panel != null and _host.ending_finale_panel.visible:
				_restore_finale_focus_if_needed()
				_host.get_viewport().set_input_as_handled()
				return
			if _host.state == _host.STATE_BATTLE:
				if (_host.ending_panel != null and _host.ending_panel.visible) \
						or (_host.level1_outro_panel != null and _host.level1_outro_panel.visible) \
						or (_host.boss99_memory_panel != null and _host.boss99_memory_panel.visible) \
						or (_host.story_panel != null and _host.story_panel.visible) \
						or (_host.results_panel != null and _host.results_panel.visible) \
						or _host.settings_panel.visible or _host.confirm_dialog.visible \
						or _host.pause_menu.visible:
					return
				if _is_battle_dialogue_blocking_overlay():
					_host.get_viewport().set_input_as_handled()
					return
				if _host.build_overview.visible:
					close_build_overview()
				else:
					open_build_overview()
				_host.get_viewport().set_input_as_handled()


func _is_battle_dialogue_blocking_overlay() -> bool:
	if _host.realtime_battle == null:
		return false
	if _host.realtime_battle._banter != null and bool(_host.realtime_battle._banter.is_active()):
		return true
	if _host.realtime_battle._final_encounter != null and bool(_host.realtime_battle._final_encounter.is_dialogue_active()):
		return true
	return false


## 战斗里按 B 时不要被 ui_cancel 抢走：只有真正在打、且没有浮层时才放给翻滚。
func is_battle_pad_dash(event: InputEvent) -> bool:
	if _host.state != _host.STATE_BATTLE or _host.realtime_battle == null \
			or _host.realtime_battle.state != "running":
		return false
	if _host.confirm_dialog.visible or _host.settings_panel.visible \
			or _host.achievements_panel.visible:
		return false
	if _host.build_overview.visible or _host.story_panel.visible or _host.ending_panel.visible \
			or (_host.ending_finale_panel != null and _host.ending_finale_panel.visible) \
			or _host.pause_menu.visible or _host.battle_shop.visible \
			or _host.lucky_stamp_panel.visible or _host.level1_outro_panel.visible \
			or (_host.boss99_memory_panel != null and _host.boss99_memory_panel.visible):
		return false
	if _host.results_panel.visible:
		return false
	var pad := event as InputEventJoypadButton
	return pad != null and pad.button_index == JOY_BUTTON_B


## 家中的木桩练习也把手柄 B 留给翻滚，不要让 ui_cancel 把练习关掉。
func is_home_training_pad_dash(event: InputEvent) -> bool:
	if _host.state != _host.STATE_HOME or _host.home == null \
			or not _host.home.is_training_active():
		return false
	var pad := event as InputEventJoypadButton
	return pad != null and pad.button_index == JOY_BUTTON_B


func handle_cancel() -> void:
	if _host.confirm_dialog.visible:
		_host.confirm_dialog.visible = false
		_host.confirm_dialog.cancelled.emit()
		return
	if _host.ending_panel != null and _host.ending_panel.visible:
		_host.ending_panel.handle_cancel()
		return
	if _host.ending_finale_panel != null and _host.ending_finale_panel.visible:
		_host.ending_finale_panel.handle_cancel()
		return
	if _host.level1_outro_panel != null and _host.level1_outro_panel.visible:
		_host.level1_outro_panel.handle_cancel()
		return
	if _host.boss99_memory_panel != null and _host.boss99_memory_panel.visible:
		_host.boss99_memory_panel.handle_cancel()
		return
	if _host.state == _host.STATE_HOME and _host.home != null and _host.home.handle_cancel():
		return
	if _host.settings_panel.visible:
		# 正在等待改键时按 Esc / 手柄 B 只取消改键，不把整张设置页关掉。
		if _host.settings_panel.has_method("is_rebinding") and bool(_host.settings_panel.is_rebinding()):
			_host.settings_panel.cancel_rebind()
			return
		close_settings()
		return
	if _host.story_collection != null and _host.story_collection.visible:
		close_collection()
		return
	if _host.achievements_panel.visible:
		close_achievements()
		return
	if _host.build_overview.visible:
		close_build_overview()
		return
	if _host.story_panel.visible:
		if _host.story_panel.has_method("_on_skip"):
			_host.story_panel._on_skip()
		else:
			_host.story_panel.visible = false
			_host.story_panel.finished.emit()
		return
	if _host.results_panel.visible:
		# 结算是一局的终点，Esc 不应在它背后开暂停；梦境连战结算按 Esc 回到大厅。
		if _host.realtime_battle != null and bool(_host.realtime_battle.boss_rush_mode):
			_host._return_to_menu()
		else:
			_host._on_results_levels()
		return
	if _host.pause_menu.visible:
		if _host.pause_menu.has_method("handle_cancel") and bool(_host.pause_menu.handle_cancel()):
			return
		close_pause()
		return
	if _host.battle_shop.visible:
		# 商店里 Esc 不生效：必须买完或跳过。
		return
	if _host.lucky_stamp_panel.visible:
		# 印章面板里 Esc / B 若处于指定骰面模式则先退回选骰，但不关闭整张面板。
		if _host.lucky_stamp_panel.has_method("handle_cancel"):
			_host.lucky_stamp_panel.handle_cancel()
		return
	if _host.state == _host.STATE_HOME:
		open_settings()
	elif _host.state == _host.STATE_BATTLE:
		if _host.realtime_battle != null and _host.realtime_battle.try_skip_dialogue():
			return
		open_pause()
	elif _host.state == _host.STATE_LEVELS:
		_host._show_state(_host.STATE_HOME)


## 轻提示：一条纸片小条，2 秒后自己消失。
func show_toast(message: String) -> void:
	var toast := PanelContainer.new()
	toast.add_theme_stylebox_override("panel", ThemeType.panel_style(Color.WHITE, 12.0))
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast.offset_top = -140.0
	toast.offset_bottom = -96.0
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.z_index = _host.CONFIRM_Z + 10
	toast.modulate.a = 0.0
	_host.content.add_child(toast)
	var label := ThemeType.make_label(message, ThemeType.FONT_BODY, ThemeType.COLOR_INK)
	toast.add_child(label)
	var tween: Tween = _host.create_tween()
	tween.tween_property(toast, "modulate:a", 1.0, 0.15)
	tween.tween_interval(2.0)
	tween.tween_property(toast, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func() -> void:
		if is_instance_valid(toast):
			toast.queue_free()
	)
