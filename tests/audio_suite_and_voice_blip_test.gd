extends SceneTree
## 全套 Lyria-4 主题配乐（无缝循环 / 梦境分关 / 小Boss切曲 / 99号五拍决战组曲 / 06:12 放晴客厅）
## 与五态角色发声粒子（Voice Blip）+ 手帐翻页拟音端到端回归测试。
#
# 跑法：
#   Godot --headless --path . --script res://tests/audio_suite_and_voice_blip_test.gd

const MainType = preload("res://scripts/main_v2.gd")
const AudioDirectorType = preload("res://scripts/main_audio_director.gd")
const BattleType = preload("res://scripts/realtime_battle.gd")
const EncounterType = preload("res://scripts/battle_final_encounter_director.gd")
const DialogueBarType = preload("res://scripts/ui/battle_dialogue_bar.gd")
const StoryPanelType = preload("res://scripts/ui/story_panel.gd")
const SettingsType = preload("res://scripts/ui/game_settings.gd")

const FRAME := 1.0 / 60.0

const REQUIRED_BGM_FILES := [
	"bgm_home_rain",
	"bgm_home_sunny",
	"bgm_dream_urban",
	"bgm_dream_whimsy",
	"bgm_dream_lyrical",
	"bgm_dream_hospital",
	"bgm_miniboss",
	"bgm_boss99_p1",
	"bgm_boss99_p2",
]

const REQUIRED_VOICE_SFX := [
	"voice_mika", "voice_mika_1", "voice_mika_2", "voice_mika_3", "voice_mika_4",
	"voice_99a", "voice_99a_1", "voice_99a_2", "voice_99a_3", "voice_99a_4",
	"voice_99_alert", "voice_99_alert_1", "voice_99_alert_2", "voice_99_alert_3",
	"voice_99b", "voice_99b_1", "voice_99b_2", "voice_99b_3", "voice_99b_4",
	"voice_99_warm", "voice_99_warm_1", "voice_99_warm_2", "voice_99_warm_3",
	"dialogue_next", "page_turn",
]

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_bgm_loop_enforcement_and_sfx_loading()
	await _test_level_wave_and_miniboss_routing()
	await _test_level10_five_beat_music_and_voice_blips()
	await _test_sunny_home_pause_resume_and_story_foley()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_bgm_loop_enforcement_and_sfx_loading() -> void:
	var host := Node.new()
	root.add_child(host)
	var audio := AudioDirectorType.new()
	audio.initialize(host)
	audio.build()
	await process_frame

	for bgm_id in REQUIRED_BGM_FILES:
		var ogg_path := "res://assets/audio/bgm/%s.ogg" % bgm_id
		_check(FileAccess.file_exists(ogg_path), "Lyria-4 Ogg 文件落盘存在：%s" % bgm_id)
		var stream := audio._load_audio(bgm_id)
		_check(stream != null, "BGM 可被 MainAudioDirector 加载：%s" % bgm_id)
		if stream is AudioStreamOggVorbis:
			_check((stream as AudioStreamOggVorbis).loop,
				"运行时强制开启 AudioStreamOggVorbis.loop = true：%s" % bgm_id)

	for sfx_id in REQUIRED_VOICE_SFX:
		var wav_path := "res://assets/audio/sfx/sfx_%s.wav" % sfx_id
		_check(FileAccess.file_exists(wav_path), "对话粒子/手帐拟音 WAV 存在：%s" % sfx_id)
		_check(audio._sfx_streams.has(sfx_id), "音效已装入 MainAudioDirector 缓存池：%s" % sfx_id)

	# 校验语调别名（_q / _low）与正常播放及 silence 即停不叠音
	audio.play_music("home_rain")
	_check(audio.current_music_kind() == "home_rain" and audio.active_bgm_asset() == "bgm_home_rain",
		"play_music('home_rain') 激活雨夜客厅曲")
	_check(audio._music_story.playing, "雨夜客厅曲在 story 槽播放中")

	audio.play_music("boss99_dawn")
	_check(audio.active_bgm_asset() == "bgm_home_sunny", "boss99_dawn 预热破晓底曲 bgm_home_sunny")
	# 同源底曲切入正式 home_sunny：不掐断重播，只平滑推高音量
	audio.play_music("home_sunny")
	_check(audio.current_music_kind() == "home_sunny" and audio._music_story.playing,
		"boss99_dawn 过渡至 home_sunny 同源不断流")

	audio.play_music("silence")
	_check(not audio._music_main.playing and not audio._music_boss.playing
		and not audio._music_story.playing and not audio._music_fade_out.playing,
		"play_music('silence') 零延迟静默全部主轨与淡出副轨")

	audio.play_sfx("voice_mika_q")
	audio.play_sfx("voice_99b_low")
	audio.play_sfx("dialogue_next")
	audio.play_sfx("page_turn")
	var any_sfx_playing := false
	for p in audio._sfx_players:
		if p.playing:
			any_sfx_playing = true
			break
	_check(any_sfx_playing, "角色语调别名与手帐翻页拟音可正常发声")

	host.queue_free()
	await process_frame


func _test_level_wave_and_miniboss_routing() -> void:
	var battle := BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	await process_frame

	var requested: Array[String] = []
	battle.music = func(kind: String) -> void:
		requested.append(kind)

	# 1. 四类梦境普通波精准分流
	var expected_wave1 := {
		1: "dream_urban",
		2: "dream_whimsy",
		3: "dream_whimsy",
		4: "dream_whimsy",
		5: "dream_urban",
		6: "dream_urban",
		7: "dream_lyrical",
		8: "dream_lyrical",
		9: "dream_hospital",
	}
	for lv in expected_wave1.keys():
		requested.clear()
		battle.set_final_encounter_enabled(false)
		battle.set_level(int(lv))
		_check(battle.resolve_current_music_kind() == expected_wave1[lv],
			"第 %d 关第 1 波解析为主题配乐 %s" % [lv, expected_wave1[lv]])
		_check(not requested.is_empty() and requested[-1] == expected_wave1[lv],
			"第 %d 关开波自动请求对应主题配乐" % lv)

	# 2. 有小 Boss 的关卡（2/4/6/8/9）进第 3 波自动切入 miniboss；无 Boss 关（1/3/5/7）保持梦境主题曲
	for boss_lv in [2, 4, 6, 8, 9]:
		battle.set_level(boss_lv)
		requested.clear()
		battle._start_wave(2)
		_check(battle.resolve_current_music_kind() == "miniboss" and requested.has("miniboss"),
			"第 %d 关第 3 波小 Boss 登场自动切入 miniboss 压迫曲" % boss_lv)

	for normal_lv in [1, 3, 5, 7]:
		battle.set_level(normal_lv)
		battle._start_wave(2)
		_check(battle.resolve_current_music_kind() == expected_wave1[normal_lv],
			"第 %d 关无小 Boss 第 3 波保持本关梦境曲不断流" % normal_lv)

	battle.queue_free()
	await process_frame


func _test_level10_five_beat_music_and_voice_blips() -> void:
	var battle := BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1920.0, 1080.0)
	battle.set_process(false)

	var music_history: Array[String] = []
	var sfx_history: Array[String] = []
	battle.music = func(kind: String) -> void:
		music_history.append(kind)
	battle.sfx = func(cue: String) -> void:
		sfx_history.append(cue)

	battle.set_final_encounter_enabled(true)
	battle.set_level(10)
	await process_frame

	var encounter = battle._final_encounter
	var bar: DialogueBarType = encounter.dialogue_bar
	var hero = battle.main_hero()
	var boss = battle.enemies[0]

	# Beat 1: 对话 1 隔街对峙 -> dream_hospital + 99A / 米卡 / 99警报 发声粒子
	_check(battle.resolve_current_music_kind() == "dream_hospital" and music_history[-1] == "dream_hospital",
		"第 10 关开场对峙（对话 1）播放 099 病房悬疑脉冲 dream_hospital")
	for _i in range(40):
		battle._process(FRAME)
	_check(sfx_history.any(func(c: String) -> bool: return c.begins_with("voice_99a")),
		"对话 1 第 1 句 99 号逐字打字触发 voice_99a 粒子")

	# 按 J 补全并翻到第 2 句（米卡疑问句：“……你一个人待在那儿多久了？”）
	sfx_history.clear()
	var j_key := InputEventKey.new()
	j_key.pressed = true
	j_key.keycode = SettingsType.key_code("attack")
	if bar.is_typing():
		battle._unhandled_input(j_key)
	battle._unhandled_input(j_key)
	_check(sfx_history.has("dialogue_next") and not sfx_history.has("whiff"),
		"按 J 翻句播放手帐卡片轻叩音 dialogue_next，不再误播挥拳 whiff")
	for _i in range(95):
		battle._process(FRAME)
	_check(sfx_history.any(func(c: String) -> bool: return c.begins_with("voice_mika")),
		"米卡发言触发薄荷木琴音粒 voice_mika")
	_check(sfx_history.has("voice_mika_q"), "米卡疑问句句尾自动触发微扬语调 voice_mika_q")

	# 翻至对话 1 末句（mood=alert：“……别过来！！”）
	while bar.current_line_index() < EncounterType.DIALOGUE_1_LINES.size() - 1:
		battle._unhandled_input(j_key)
	sfx_history.clear()
	for _i in range(30):
		battle._process(FRAME)
	_check(sfx_history.any(func(c: String) -> bool: return c.begins_with("voice_99_alert")),
		"99 号情绪失控警告句自动切换为双音警报粒子 voice_99_alert")

	# Beat 2: 末句突袭开打 -> 立即切入 boss99_p1（ambush_after=2.70s）
	for _i in range(185):
		battle._process(FRAME)
		if encounter.stage != EncounterType.STAGE_DIALOGUE_1:
			break
	_check(battle.resolve_current_music_kind() == "boss99_p1" and music_history[-1] == "boss99_p1",
		"99 号突袭开打瞬间切入一阶段专属决战曲 boss99_p1")

	# Beat 3: A 形态 100 击倒地进对话 2 -> 柔化切入 boss99_interlude
	while not boss._reviving:
		boss.take_damage(1, hero)
	_check(battle.resolve_current_music_kind() == "boss99_interlude" and music_history[-1] == "boss99_interlude",
		"A 形态 100 击跌坐揭底切入低沉病房插曲 boss99_interlude")
	for _i in range(45):
		battle._process(FRAME)
	_check(encounter.stage == EncounterType.STAGE_DIALOGUE_2 and bar.is_active(), "进入对话 2")

	# Beat 4: 读完对话 2 破壳迸发 -> 立即切入 boss99_p2
	while bar.is_active():
		bar.advance_request()
	_check(battle.resolve_current_music_kind() == "boss99_p2" and music_history[-1] == "boss99_p2",
		"对话 2 读完破壳冲天瞬间引爆二阶段宿命决战曲 boss99_p2")
	for _i in range(90):
		battle._process(FRAME)
		if encounter.stage == EncounterType.STAGE_PHASE_B_FIGHT:
			break

	# Beat 5: B 形态 100 击倒地进对话 3 -> 切入 boss99_dawn，且 99B 从裂壳音色化为破晓钢片琴音色
	boss.invulnerable_timer = 0.0
	while boss.is_alive:
		boss.take_damage(1, hero)
	_check(battle.resolve_current_music_kind() == "boss99_dawn" and music_history[-1] == "boss99_dawn",
		"B 形态停转和解切入温柔晨光序曲 boss99_dawn")
	for _i in range(50):
		battle._process(FRAME)
	_check(encounter.stage == EncounterType.STAGE_DIALOGUE_3 and bar.is_active(), "进入对话 3")

	sfx_history.clear()
	for _i in range(40):
		battle._process(FRAME)
	_check(sfx_history.has("voice_99b_low") or sfx_history.has("voice_99b"),
		"对话 3 首句 99 号裂壳核心发出低八度玻璃腔共鸣音粒 voice_99b")

	# 翻到对话 3 第 6 句（index=5, mood=warm：“……天快亮了。如果不用再擦掉眼泪，夹在壳里那个没有脸的小人，能帮我画完吗？”）
	while bar.current_line_index() < 5:
		bar.advance_request()
	sfx_history.clear()
	for _i in range(110):
		battle._process(FRAME)
	_check(sfx_history.any(func(c: String) -> bool: return c.begins_with("voice_99_warm")),
		"对话 3 破晓释然句（mood=warm）99 号音色化为纯净钢片琴 voice_99_warm")
	_check(sfx_history.has("voice_99_warm_q"),
		"对话 3『能帮我画完吗？』句尾触发温柔上扬问句泛音 voice_99_warm_q")

	# 纯标点静默校验：全标点行在 tick_bar 推进中不应连发噪声
	var pure_punct_bar := DialogueBarType.new()
	root.add_child(pure_punct_bar)
	var punct_blips: Array[String] = []
	pure_punct_bar.sfx = func(c: String) -> void: punct_blips.append(c)
	pure_punct_bar.open_sequence("punct_test", [{"speaker": "mika", "text": "“……——，。！？”"}])
	punct_blips.clear()
	for _i in range(30):
		pure_punct_bar.tick_bar(FRAME)
	_check(punct_blips.is_empty(), "纯标点与省略号在逐字推进期间严格零发声粒子，不制造机械噪音")
	pure_punct_bar.sfx = Callable()
	pure_punct_bar.queue_free()

	battle.music = Callable()
	battle.sfx = Callable()
	battle.queue_free()
	await process_frame
	await process_frame


func _test_sunny_home_pause_resume_and_story_foley() -> void:
	# 1. StoryPanel 翻页拟音与第 9/10 关低语提示（且不影响第 5 关故障音）
	var story_host := Control.new()
	story_host.size = Vector2(1920.0, 1080.0)
	root.add_child(story_host)
	var sp := StoryPanelType.new()
	story_host.add_child(sp)
	await process_frame
	var sp_sfx: Array[String] = []
	sp.sfx = func(c: String) -> void: sp_sfx.append(c)
	sp.open("before_1")
	_check(sp_sfx.has("page_turn") and not sp_sfx.has("voice_99a_low"),
		"打开普通章节关前手帐播放纸张翻动拟音 page_turn")
	sp._on_skip()
	sp_sfx.clear()
	sp.open("before_9")
	_check(sp_sfx.has("page_turn") and sp_sfx.has("voice_99a_low"),
		"打开第 9 关揭晓 99 号手帐时叠入轻柔病房回响音粒")
	sp._on_skip()
	story_host.queue_free()
	await process_frame

	# 2. MainV2 全链路：雨夜客厅 -> Boss 战暂停恢复不丢曲 -> 通关放晴客厅 -> 新开周目切回雨夜曲
	var main := MainType.new()
	main.save_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	if main.intro != null and main.intro.visible:
		main._on_intro_finished()

	main.game.start_new_run()
	main._show_state(main.STATE_HOME)
	_check(main._audio.current_music_kind() == "home_rain",
		"未通关第 10 关时『米卡的家』播放 22:00 雨夜客厅曲 home_rain")

	# 进入第 6 关第 3 波小 Boss，打开暂停菜单再关闭：必须恢复 miniboss 而非重置为普通曲！
	main._preview_run = true
	main._start_level(6)
	main.realtime_battle._start_wave(2)
	_check(main._audio.current_music_kind() == "miniboss", "实机第 6 关第 3 波播放 miniboss")
	main._overlays.open_pause()
	_check(main._audio.current_music_kind() == "pause_calm", "战斗暂停切入静思雨夜曲 pause_calm")
	main._overlays.close_pause()
	_check(main._audio.current_music_kind() == "miniboss",
		"关闭暂停菜单精准恢复暂停前的小 Boss 战曲 miniboss")

	# 第 10 关真正通关 -> 16s 大片静默 -> 结算/留档/06:12 放晴客厅全程流淌 home_sunny
	main._preview_run = false
	main.game.level = 10
	main._route_battle_completion(true)
	if main.ending_finale_panel != null and main.ending_finale_panel.has_video_stream():
		_check(main._audio.current_music_kind() == "silence",
			"播放 16 秒终幕视频期间循环 BGM 严格处于 silence")
	main._battle_flow.on_ending_finale_finished()
	_check(main._audio.current_music_kind() == "home_sunny",
		"16 秒终幕大片结束直通制作人员表与通关留档时切入初晴晨光曲 home_sunny")
	main.ending_panel._on_view_results()
	_check(main._audio.current_music_kind() == "home_sunny",
		"从制作人员表切至『全篇通关』战绩页保持 home_sunny 不断流")
	main._battle_flow.on_next_level()
	_check(main._audio.current_music_kind() == "home_sunny",
		"返回通关留档与制作人员表继续保持 home_sunny 不断流")
	main._battle_flow.on_ending_finished()
	_check(main.state == main.STATE_HOME and main.home.is_morning_clear()
		and main._audio.current_music_kind() == "home_sunny",
		"回到 06:12 放晴『米卡的家』继续流淌初晴晨光曲 home_sunny")

	# 在放晴客厅确认『重新开始』新周目：不仅画面恢复雨夜，配乐也立即切回 home_rain！
	main._overlays.request_new_game()
	main._overlays.on_confirm_accepted()
	_check(not main.home.is_morning_clear() and main._audio.current_music_kind() == "home_rain",
		"放晴客厅开启新周目后立即从 home_sunny 切回 22:00 雨夜曲 home_rain")

	main.queue_free()
	await process_frame


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)
