class_name BattleWaveFlow
extends RefCounted
## 波次推进与收束：开波、商店后进下一波、清波判定、存活计数、失败判定与胜负结算。
#
# 控制器保留同名薄委托（main_battle_flow、白盒测试接口不变）。host 不做强类型，避免类引用环；
# host 方法/属性返回 Variant，派生局部量一律显式标类型，不用 := 推断。

const BossRushType = preload("res://scripts/boss_rush_director.gd")
const FinalEncounterType = preload("res://scripts/battle_final_encounter_director.gd")

var _host = null


func initialize(host) -> void:
	_host = host


func start_wave(index: int) -> void:
	if bool(_host.boss_rush_mode):
		var target_scene: String = BossRushType.scene_for_wave(index)
		if String(_host.scene_id) != target_scene:
			_host.set_scene(target_scene)
	# 每波开场重置刷怪纵深坐标记录，并清空上一波残留弹道/延迟召唤/陷阱，防止跨波漂移或偷袭。
	if _host._spawn_director != null:
		_host._spawn_director.reset()
	if _host._projectiles != null:
		_host._projectiles.clear_field()
	if _host._abilities != null:
		_host._abilities.clear_field()
	_host._waves.start(index, _host.difficulty)
	# 新一波的单位全是新实例；旧波血量快照留着只会让字典跨波增长。
	_host._feedback.clear_hp_snapshot()
	# 连击和波内统计每波重算（T4）：幸运只看这一波打得好不好，不是全局累计。
	_host._luck_facade.reset_wave()
	_host.state = "running"
	if _host._stage_hazards != null:
		_host._stage_hazards.spawn_for_wave(index)
	if _host._onboarding != null:
		_host._onboarding.on_wave_started(index)
	if _host._banter != null:
		# 小 Boss 微对白启用时，Wave 1~3 先刷出首帧单位再开对白，保证小 Boss 已可见站在场上。
		if bool(_host._banter.enabled) and index <= 2:
			_host._spawn_due()
		_host._banter.on_wave_started(index)
	if bool(_host.boss_rush_mode) and _host._hud != null:
		_host._hud.show_banner("梦境连战 %d/%d · %s" % [
			index + 1, BossRushType.stage_count(), BossRushType.title_for_wave(index)],
			Color("#f3c220"))
	if _host.has_method("sync_battle_music"):
		_host.sync_battle_music()


## 商店结算完成后调用：若开启了三区推进则先进入「前进 GO ▸」走廊，否则直接开下一波。
func resume_next_wave() -> void:
	if not _host._waves.has_next():
		_host._finish(true)
		return
	var next_wave: int = int(_host.wave_index) + 1
	if _host._stage_advance != null and bool(_host._stage_advance.begin_advance(next_wave)):
		return
	_host._start_wave(next_wave)


## 当前波是否打完（全部刷完 + 场上没有活着的敌人；区域推进途中不触发清波）。
func is_wave_cleared() -> bool:
	if _host._stage_advance != null and bool(_host._stage_advance.advancing):
		return false
	var living: int = living_enemy_count()
	# 6 关起：一批打空但 2 分钟还没到，就继续补怪，不让玩家提前收工。
	_host._waves.refill_endless(living, _host.difficulty)
	if not _host._waves.can_clear(living):
		return false
	return true


func living_enemy_count() -> int:
	var living := 0
	for enemy in _host.enemies:
		if is_instance_valid(enemy) and enemy.is_alive:
			living += 1
	return living


## 主角倒下即失败：召唤物是本波助战，不能替米卡把这一局无限续下去。
func all_heroes_dead() -> bool:
	var mika = _host.main_hero()
	if mika == null:
		return true
	return not bool(mika.is_alive)


func finish(won: bool) -> void:
	_host.end_charge_shot()
	if _host._onboarding != null:
		_host._onboarding.hide_immediately()
	if _host._stage_advance != null:
		_host._stage_advance.hide_go_badge()
	if _host._banter != null:
		_host._banter.close_immediately()
	_host.state = "won" if won else "lost"
	if _host._hud != null:
		_host._hud.show_banner("战场清空" if won else "米卡倒下了",
			BattleConfig.COLOR_SUCCESS if won else BattleConfig.COLOR_DANGER)
	_host._log_event("战斗胜利。" if won else "战斗失败。",
		BattleConfig.COLOR_SUCCESS if won else BattleConfig.COLOR_DANGER)
	_host.battle_finished.emit(won)


## 按当前关卡、波次与第 10 关三幕决战阶段计算应播放的主题配乐 key。
func resolve_current_music_kind() -> String:
	if bool(_host.boss_rush_mode):
		if int(_host.wave_index) >= BossRushType.stage_count() - 1:
			for enemy in _host.enemies:
				if enemy != null and is_instance_valid(enemy) and String(enemy.enemy_key) == "boss99":
					if int(enemy.phase_index) >= 1:
						return "boss99_p2"
			return "boss99_p1"
		return BossRushType.music_for_wave(int(_host.wave_index))
	if int(_host.level) >= 10:
		if _host._final_encounter != null and bool(_host._final_encounter.enabled):
			match String(_host._final_encounter.stage):
				FinalEncounterType.STAGE_DIALOGUE_1:
					return "dream_hospital"
				FinalEncounterType.STAGE_AMBUSH_RUSH, FinalEncounterType.STAGE_PHASE_A_FIGHT:
					return "boss99_p1"
				FinalEncounterType.STAGE_DIALOGUE_2_SETTLE, FinalEncounterType.STAGE_DIALOGUE_2:
					return "boss99_interlude"
				FinalEncounterType.STAGE_PHASE_B_AWAKEN, FinalEncounterType.STAGE_PHASE_B_FIGHT:
					return "boss99_p2"
				FinalEncounterType.STAGE_DIALOGUE_3_SETTLE, FinalEncounterType.STAGE_DIALOGUE_3, FinalEncounterType.STAGE_COMPLETED:
					return "boss99_dawn"
		for enemy in _host.enemies:
			if enemy != null and is_instance_valid(enemy) and String(enemy.enemy_key) == "boss99":
				if int(enemy.phase_index) >= 1:
					return "boss99_p2"
		return "boss99_p1"
	var total_waves: int = _host.WAVES.size()
	if total_waves > 0 and int(_host.wave_index) >= total_waves - 1 \
			and LuckyEnemyRoster.boss_for_level(int(_host.level)) != "":
		return "miniboss"
	return music_kind_for_level(int(_host.level))


static func music_kind_for_level(level_index: int) -> String:
	match clampi(level_index, 1, 10):
		2, 3, 4:
			return "dream_whimsy"
		7, 8:
			return "dream_lyrical"
		9:
			return "dream_hospital"
		10:
			return "boss99_p1"
		_:
			return "dream_urban"


static func music_kind_for_scene(target_scene_id: String) -> String:
	match target_scene_id:
		"crystal_magic_cave", "mushroom_garden", "lilliput":
			return "dream_whimsy"
		"jiangnan_water_town", "poplar_forest":
			return "dream_lyrical"
		"hospital":
			return "dream_hospital"
		_:
			return "dream_urban"
