class_name BossRushDirector
extends RefCounted
## 06:12 晴空终局解锁模式：「梦境连战（Boss Rush）」（M4.2）。
#
# 解锁条件：通关第 10 关（06:12 清晨放晴态）或在设置中打开预览入口。
# 规则：连续 6 场纯 1v1 Boss 车轮战（87 → 84 → 92 → 95 → 97 → 99 号双形态），
# 每击败 1 位 Boss 切换对应主题视差场景、回复 35% 生命并固定触发 5 颗优势骰超级波间商店！

const SettingsType = preload("res://scripts/ui/game_settings.gd")

const STAGES := [
	{"boss": "boss_v3_crystal", "scene": "crystal_magic_cave", "title": "水晶守卫机 87 号", "music": "miniboss"},
	{"boss": "boss_lilliput_spider", "scene": "lilliput", "title": "蛛卫 84 号", "music": "miniboss"},
	{"boss": "boss_v3_foreman", "scene": "gear_factory", "title": "压铸监工机 92 号", "music": "miniboss"},
	{"boss": "boss_v3_poplar", "scene": "poplar_forest", "title": "胡杨看守机 95 号", "music": "miniboss"},
	{"boss": "boss_v3_surgeon", "scene": "hospital", "title": "手术主管机 97 号", "music": "miniboss"},
	{"boss": "boss99", "scene": "city", "title": "99 号 · 终极对决", "music": "boss99_p1"},
]


static func is_unlocked(game) -> bool:
	if SettingsType.show_preview_shortcut():
		return true
	if game == null:
		return false
	if bool(game.game_cleared):
		return true
	return game.cleared_levels.has(10)


static func stage_count() -> int:
	return STAGES.size()


static func stage_info(wave_index: int) -> Dictionary:
	return (STAGES[clampi(wave_index, 0, STAGES.size() - 1)] as Dictionary).duplicate(true)


static func scene_for_wave(wave_index: int) -> String:
	return String(stage_info(wave_index).get("scene", "city"))


static func title_for_wave(wave_index: int) -> String:
	return String(stage_info(wave_index).get("title", "梦境首领"))


static func music_for_wave(wave_index: int) -> String:
	return String(stage_info(wave_index).get("music", "miniboss"))


## 生成 6 波纯 1v1 Boss 车轮战波次表（每波零杂兵）。
static func build_waves() -> Array:
	var waves: Array = []
	for stage in STAGES:
		var boss_key := String((stage as Dictionary).get("boss", "boss99"))
		waves.append([
			{"t": 0.35, "key": boss_key, "lane": 14.0, "offset": 24.0, "side": 1.0},
		])
	return waves
