class_name MainAudioDirector
extends RefCounted
## 应用外壳音频：三路 BGM 播放器、6 路 SFX 播放器与两个播放入口。
#
# 节点仍挂在 host 下（层级与总线不变）；host 保留 _build_audio / _play_music /
# _play_sfx 薄委托，家/战场/剧情拿到的仍是 host 的 Callable。
# host 不做强类型，派生局部量一律显式标类型。

const SFX_CHANNEL_COUNT := 16
## 同一音效在极短窗口（群殴一拳命中多怪）内合并，只微抬响度，避免多路同相叠爆炸麦。
const COALESCE_MS := 28
const BASE_BGM_MAIN_DB := -10.0
const BASE_BGM_STORY_DB := -13.0

const SFX_CATALOG := [
	"click", "roll", "stop", "combo", "bad", "hit", "heal", "jackpot",
	"whiff", "whiff_1", "whiff_2", "whiff_3",
	"swing_heavy", "swing_heavy_1", "swing_heavy_2",
	"hit_light", "hit_light_1", "hit_light_2", "hit_light_3",
	"hit_heavy", "hit_heavy_1", "hit_heavy_2", "hit_heavy_3",
	"crit_snap", "kill_thud", "dash", "dash_1", "dash_2", "dash_3", "jump", "land",
	"fireball_cast", "charge_start", "charge_release",
	"shield_break", "summon", "phase_shift", "combo_milestone", "stamp",
	"voice_mika", "voice_mika_1", "voice_mika_2", "voice_mika_3", "voice_mika_4",
	"voice_99a", "voice_99a_1", "voice_99a_2", "voice_99a_3", "voice_99a_4",
	"voice_99_alert", "voice_99_alert_1", "voice_99_alert_2", "voice_99_alert_3",
	"voice_99b", "voice_99b_1", "voice_99b_2", "voice_99b_3", "voice_99b_4",
	"voice_99_warm", "voice_99_warm_1", "voice_99_warm_2", "voice_99_warm_3",
	"dialogue_next", "page_turn",
	"cat_meow", "cat_purr",
]

const VARIANT_POOLS := {
	"whiff": ["whiff_1", "whiff_2", "whiff_3"],
	"swing_heavy": ["swing_heavy_1", "swing_heavy_2"],
	"hit_light": ["hit_light_1", "hit_light_2", "hit_light_3"],
	"hit_heavy": ["hit_heavy_1", "hit_heavy_2", "hit_heavy_3"],
	"dash": ["dash_1", "dash_2", "dash_3"],
	"voice_mika": ["voice_mika_1", "voice_mika_2", "voice_mika_3", "voice_mika_4"],
	"voice_99a": ["voice_99a_1", "voice_99a_2", "voice_99a_3", "voice_99a_4"],
	"voice_99_alert": ["voice_99_alert_1", "voice_99_alert_2", "voice_99_alert_3"],
	"voice_99b": ["voice_99b_1", "voice_99b_2", "voice_99b_3", "voice_99b_4"],
	"voice_99_warm": ["voice_99_warm_1", "voice_99_warm_2", "voice_99_warm_3"],
	"cat_pet": ["cat_meow", "cat_purr"],
}

## 语调后缀别名：问句尾音微扬（_q）、叹息/省略号微沉（_low），复用原角色音色池无需重复建资源。
const PROSODY_ALIASES := {
	"voice_mika_q": {"base": "voice_mika", "pitch_min": 1.05, "pitch_max": 1.10},
	"voice_mika_low": {"base": "voice_mika", "pitch_min": 0.92, "pitch_max": 0.96},
	"voice_99a_q": {"base": "voice_99a", "pitch_min": 1.04, "pitch_max": 1.08},
	"voice_99a_low": {"base": "voice_99a", "pitch_min": 0.93, "pitch_max": 0.96},
	"voice_99_alert_q": {"base": "voice_99_alert", "pitch_min": 1.05, "pitch_max": 1.10},
	"voice_99b_q": {"base": "voice_99b", "pitch_min": 1.04, "pitch_max": 1.09},
	"voice_99b_low": {"base": "voice_99b", "pitch_min": 0.91, "pitch_max": 0.95},
	"voice_99_warm_q": {"base": "voice_99_warm", "pitch_min": 1.04, "pitch_max": 1.08},
	"voice_99_warm_low": {"base": "voice_99_warm", "pitch_min": 0.94, "pitch_max": 0.98},
	"voice_crystal": {"base": "voice_99_warm", "pitch_min": 1.16, "pitch_max": 1.24},
	"voice_crystal_q": {"base": "voice_99_warm", "pitch_min": 1.22, "pitch_max": 1.30},
	"voice_crystal_low": {"base": "voice_99_warm", "pitch_min": 1.10, "pitch_max": 1.16},
	"voice_spider": {"base": "voice_99_alert", "pitch_min": 1.20, "pitch_max": 1.30},
	"voice_spider_q": {"base": "voice_99_alert", "pitch_min": 1.26, "pitch_max": 1.35},
	"voice_spider_low": {"base": "voice_99_alert", "pitch_min": 1.14, "pitch_max": 1.22},
	"voice_foreman": {"base": "voice_99b", "pitch_min": 0.74, "pitch_max": 0.82},
	"voice_foreman_q": {"base": "voice_99b", "pitch_min": 0.80, "pitch_max": 0.88},
	"voice_foreman_low": {"base": "voice_99b", "pitch_min": 0.70, "pitch_max": 0.76},
	"voice_poplar": {"base": "voice_99_warm", "pitch_min": 0.86, "pitch_max": 0.92},
	"voice_poplar_q": {"base": "voice_99_warm", "pitch_min": 0.92, "pitch_max": 0.98},
	"voice_poplar_low": {"base": "voice_99_warm", "pitch_min": 0.80, "pitch_max": 0.86},
	"voice_surgeon": {"base": "voice_99_alert", "pitch_min": 0.88, "pitch_max": 0.95},
	"voice_surgeon_q": {"base": "voice_99_alert", "pitch_min": 0.94, "pitch_max": 1.00},
	"voice_surgeon_low": {"base": "voice_99_alert", "pitch_min": 0.82, "pitch_max": 0.88},
}

## 分层响度：空挥刻意收轻，命中清晰突出；对话发声粒子温润贴耳、不盖过阅读心流。
const SFX_BASE_DB := {
	"whiff": -10.0,
	"swing_heavy": -6.5,
	"dash": -2.0,
	"jump": -4.5,
	"land": -4.0,
	"hit_light": 0.5,
	"hit_heavy": 1.5,
	"crit_snap": 1.2,
	"kill_thud": 1.8,
	"voice_mika": -5.8,
	"voice_99a": -6.2,
	"voice_99_alert": -4.8,
	"voice_99b": -5.2,
	"voice_99_warm": -5.6,
	"dialogue_next": -4.8,
	"page_turn": -3.8,
	"cat_meow": -4.2,
	"cat_purr": -3.5,
	"cat_pet": -4.0,
}

const DUCK_TRIGGERS := {
	"hit_heavy": true,
	"kill_thud": true,
	"charge_release": true,
	"crit_snap": true,
	"shield_break": true,
}

## 全套 Lyria-4 主题原声路由表：
##   slot: "story" -> _music_story, "main" -> _music_main, "boss" -> _music_boss
##   fade: 跨曲平滑交叉淡化时长（突袭/破壳取 0.14s 瞬时爆发，叙事过渡取 0.55~0.85s）
const BGM_TRACK_SPECS := {
	"home_rain": {"asset": "bgm_home_rain", "slot": "story", "db": -12.5, "fade": 0.55},
	"home_sunny": {"asset": "bgm_home_sunny", "slot": "story", "db": -12.0, "fade": 0.65},
	"pause_calm": {"asset": "bgm_home_rain", "slot": "story", "db": -15.0, "fade": 0.32},
	"story_hospital": {"asset": "bgm_dream_hospital", "slot": "story", "db": -14.2, "fade": 0.55},
	"dream_urban": {"asset": "bgm_dream_urban", "slot": "main", "db": -10.2, "fade": 0.45},
	"dream_whimsy": {"asset": "bgm_dream_whimsy", "slot": "main", "db": -10.2, "fade": 0.45},
	"dream_lyrical": {"asset": "bgm_dream_lyrical", "slot": "main", "db": -10.2, "fade": 0.45},
	"dream_hospital": {"asset": "bgm_dream_hospital", "slot": "main", "db": -10.8, "fade": 0.48},
	"miniboss": {"asset": "bgm_miniboss", "slot": "boss", "db": -9.6, "fade": 0.22},
	"boss99_p1": {"asset": "bgm_boss99_p1", "slot": "boss", "db": -9.4, "fade": 0.14},
	"boss99_interlude": {"asset": "bgm_dream_hospital", "slot": "story", "db": -15.2, "fade": 0.65},
	"boss99_p2": {"asset": "bgm_boss99_p2", "slot": "boss", "db": -9.2, "fade": 0.14},
	"boss99_dawn": {"asset": "bgm_home_sunny", "slot": "story", "db": -15.0, "fade": 0.85},
}

var _host = null
var _music_main: AudioStreamPlayer = null
var _music_boss: AudioStreamPlayer = null
var _music_story: AudioStreamPlayer = null
## 切曲交叉淡化退场副轨：承接上一首的播放位置淡出，避免硬切爆音或双轨抢同一个播放器。
var _music_fade_out: AudioStreamPlayer = null
var _active_bgm_player: AudioStreamPlayer = null
var _active_bgm_base_db := BASE_BGM_MAIN_DB
var _active_bgm_asset := ""
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_streams := {}
var _bgm_cache := {}
var _current_music := ""
var _variant_cursor := {}
var _last_play_ms := {}
var _last_play_channel := {}
var _channel_cursor := 0
var _combo_cadence_step := 0
var _last_light_hit_ms := -9999
var _duck_tween: Tween = null
var _crossfade_tween: Tween = null


func initialize(host) -> void:
	_host = host


func build() -> void:
	_music_main = _new_music_player("BgmMainPlayer")
	_music_boss = _new_music_player("BgmBossPlayer")
	_music_story = _new_music_player("BgmStoryPlayer")
	_music_fade_out = _new_music_player("BgmCrossfadeOutPlayer", false)
	for index in range(SFX_CHANNEL_COUNT):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer%d" % index
		# 走 SFX 总线，设置里的"音效"音量才管得到（之前挂在 Master 上，滑条无效）。
		if AudioServer.get_bus_index("SFX") >= 0:
			player.bus = "SFX"
		_host.add_child(player)
		_sfx_players.append(player)
	for sfx_name in SFX_CATALOG:
		var path := "res://assets/audio/sfx/sfx_%s.wav" % sfx_name
		var stream: AudioStream = null
		if ResourceLoader.exists(path):
			stream = ResourceLoader.load(path) as AudioStream
		if stream == null and FileAccess.file_exists(path):
			# Web 导出包内音频位于 .pck 虚拟文件系统，优先走字节流解码而非依赖宿主机 globalize_path。
			var bytes := FileAccess.get_file_as_bytes(path)
			if not bytes.is_empty():
				stream = AudioStreamWAV.load_from_buffer(bytes)
			if stream == null and not OS.has_feature("web"):
				stream = AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(path))
		if stream != null:
			_sfx_streams[sfx_name] = stream


## 退出场景树时立刻停掉全部活跃音轨并清空流引用，防止 Ogg/WAV 播放句柄残留到引擎退出。
func stop_all() -> void:
	_kill_bgm_tweens()
	for player in [_music_main, _music_boss, _music_story, _music_fade_out]:
		if player != null and is_instance_valid(player):
			player.stop()
			player.stream = null
	for player in _sfx_players:
		if player != null and is_instance_valid(player):
			player.stop()
			player.stream = null
			player.set_meta("active_cue", "")
	_active_bgm_player = null
	_active_bgm_asset = ""
	_current_music = ""
	_last_play_channel.clear()
	_last_play_ms.clear()


func _new_music_player(node_name: String = "BgmPlayer", auto_loop_on_finish: bool = true) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.volume_db = BASE_BGM_MAIN_DB
	var bgm_bus := AudioServer.get_bus_index("BGM")
	if bgm_bus >= 0:
		player.bus = "BGM"
	if auto_loop_on_finish:
		# 双重循环兜底：即使外部 .import 未勾选 loop=true，播到尾帧也会无缝重起不落入死寂。
		player.finished.connect(_on_bgm_player_finished.bind(player))
	_host.add_child(player)
	return player


func _on_bgm_player_finished(player: AudioStreamPlayer) -> void:
	if player == null or not is_instance_valid(player):
		return
	if player != _active_bgm_player:
		return
	if _current_music in ["", "none", "silence"]:
		return
	if player.stream != null and not player.playing:
		player.play()


func current_music_kind() -> String:
	return _current_music


func active_bgm_asset() -> String:
	return _active_bgm_asset


## 将旧版泛指请求（"story" / "main" / "boss"）按当前大厅晴雨、剧情章节与关卡波次解析为精准主题曲。
func resolve_music_kind(kind: String) -> String:
	match kind:
		"none", "silence", "":
			return "silence"
		"story":
			if _host != null:
				var story_id := String(_host.get("_current_story_id") if _host.get("_current_story_id") != null else "")
				if _host.story_panel != null and bool(_host.story_panel.visible):
					var panel_sid := String(_host.story_panel.get("_story_id") if _host.story_panel.get("_story_id") != null else story_id)
					if panel_sid in ["before_9", "before_10"]:
						return "story_hospital"
					return "home_rain"
				if _host.game != null:
					var max_lv: int = int(_host.LEVEL_MAX) if _host.get("LEVEL_MAX") != null else 10
					if _host.game.cleared_levels.has(max_lv):
						return "home_sunny"
			return "home_rain"
		"main":
			if _host != null and _host.realtime_battle != null and _host.realtime_battle.has_method("resolve_current_music_kind"):
				return String(_host.realtime_battle.resolve_current_music_kind())
			return "dream_urban"
		"boss":
			if _host != null and _host.realtime_battle != null and int(_host.realtime_battle.level) >= 10:
				return "boss99_p1"
			return "miniboss"
		_:
			if BGM_TRACK_SPECS.has(kind):
				return kind
			return "dream_urban"


func play_music(kind: String) -> void:
	if _music_main == null or _music_boss == null or _music_story == null:
		return
	var resolved := resolve_music_kind(kind)
	if resolved == "silence":
		_kill_bgm_tweens()
		_current_music = kind if kind in ["none", "silence", ""] else "silence"
		_active_bgm_player = null
		_active_bgm_asset = ""
		_music_main.stop()
		_music_boss.stop()
		_music_story.stop()
		if _music_fade_out != null:
			_music_fade_out.stop()
		return

	var spec: Dictionary = BGM_TRACK_SPECS.get(resolved, BGM_TRACK_SPECS["dream_urban"])
	var asset_name := String(spec.get("asset", "bgm_dream_urban"))
	var target_db := float(spec.get("db", BASE_BGM_MAIN_DB))
	var fade_sec := float(spec.get("fade", 0.45))
	var target_player := _player_for_slot(String(spec.get("slot", "main")))

	# 同一逻辑曲目已在播放时绝不重头掐断。
	if resolved == _current_music and _active_bgm_player != null and _active_bgm_player.playing:
		return

	# 同源底曲（例如 boss99_dawn 预热 bgm_home_sunny -> 通关结算与放晴客厅正式 bgm_home_sunny）：
	# 保持当前乐句相位不断流，只平滑推高/压低音量！
	if asset_name == _active_bgm_asset and _active_bgm_player != null and _active_bgm_player.playing:
		_current_music = resolved
		_active_bgm_base_db = target_db
		_kill_bgm_tweens()
		if fade_sec > 0.0 and _can_tween():
			_crossfade_tween = _host.create_tween()
			_crossfade_tween.tween_property(_active_bgm_player, "volume_db", target_db, fade_sec) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		else:
			_active_bgm_player.volume_db = target_db
		return

	var next_stream := _load_audio(asset_name)
	if next_stream == null:
		# 极端兜底：若目标资源缺失则回退至旧编号曲库，保证绝不崩溃。
		next_stream = _load_audio("bgm_story" if String(spec.get("slot", "")) == "story" else "bgm_main_1")
	if next_stream == null:
		return

	_kill_bgm_tweens()
	var had_prev := _hand_off_to_fade_out()
	for p in [_music_main, _music_boss, _music_story]:
		if p != null and p != target_player:
			p.stop()

	_current_music = resolved
	_active_bgm_player = target_player
	_active_bgm_base_db = target_db
	_active_bgm_asset = asset_name
	target_player.stream = next_stream

	if fade_sec > 0.0 and _can_tween() and had_prev:
		target_player.volume_db = target_db - 9.5
		target_player.play()
		_crossfade_tween = _host.create_tween()
		_crossfade_tween.set_parallel(true)
		_crossfade_tween.tween_property(target_player, "volume_db", target_db, fade_sec) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if _music_fade_out != null and _music_fade_out.playing:
			_crossfade_tween.tween_property(_music_fade_out, "volume_db", -42.0, fade_sec) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_crossfade_tween.chain().tween_callback(_music_fade_out.stop)
	else:
		if _music_fade_out != null:
			_music_fade_out.stop()
		target_player.volume_db = target_db
		target_player.play()


func _player_for_slot(slot_name: String) -> AudioStreamPlayer:
	match slot_name:
		"boss":
			return _music_boss
		"story":
			return _music_story
		_:
			return _music_main


func _can_tween() -> bool:
	return _host != null and is_instance_valid(_host) and _host.is_inside_tree()


func _kill_bgm_tweens() -> void:
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	_duck_tween = null
	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	_crossfade_tween = null


func _hand_off_to_fade_out() -> bool:
	if _music_fade_out == null or _active_bgm_player == null:
		return false
	if not _active_bgm_player.playing or _active_bgm_player.stream == null:
		return false
	var pos := _active_bgm_player.get_playback_position()
	var prev_db := _active_bgm_player.volume_db
	var prev_stream := _active_bgm_player.stream
	_active_bgm_player.stop()
	_music_fade_out.stream = prev_stream
	_music_fade_out.volume_db = prev_db
	_music_fade_out.play(pos)
	return true


func _load_audio(base: String) -> AudioStream:
	if _bgm_cache.has(base):
		return _bgm_cache[base] as AudioStream
	var stream: AudioStream = null
	for extension in [".ogg", ".mp3", ".wav"]:
		var path := "res://assets/audio/bgm/%s%s" % [base, extension]
		if ResourceLoader.exists(path):
			stream = ResourceLoader.load(path) as AudioStream
			if stream != null:
				break
		if FileAccess.file_exists(path):
			# Web 导出包内 .pck 路径不映射到宿主机真实路径，优先从内存字节流解码 OGG/MP3/WAV。
			var bytes := FileAccess.get_file_as_bytes(path)
			if not bytes.is_empty():
				if extension == ".ogg":
					stream = AudioStreamOggVorbis.load_from_buffer(bytes)
				elif extension == ".mp3":
					stream = AudioStreamMP3.load_from_buffer(bytes)
				elif extension == ".wav":
					stream = AudioStreamWAV.load_from_buffer(bytes)
			if stream == null and not OS.has_feature("web"):
				var abs_path := ProjectSettings.globalize_path(path)
				if extension == ".ogg":
					stream = AudioStreamOggVorbis.load_from_file(abs_path)
				elif extension == ".mp3":
					stream = AudioStreamMP3.load_from_file(abs_path)
				elif extension == ".wav":
					stream = AudioStreamWAV.load_from_file(abs_path)
			if stream != null:
				break
	if stream != null:
		_ensure_looping_stream(stream)
		_bgm_cache[base] = stream
	return stream


func _ensure_looping_stream(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var channels := 2 if wav.stereo else 1
			var frame_bytes := maxi(1, bytes_per_sample * channels)
			var total_frames := wav.data.size() / frame_bytes
			if total_frames > 0:
				wav.loop_begin = 0
				wav.loop_end = total_frames
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD


func play_sfx(sfx_name: String) -> void:
	if _sfx_players.is_empty():
		return
	var base_cue := sfx_name
	var pitch_override := Vector2.ZERO
	if PROSODY_ALIASES.has(sfx_name):
		var alias_spec: Dictionary = PROSODY_ALIASES[sfx_name]
		base_cue = String(alias_spec.get("base", sfx_name))
		pitch_override = Vector2(float(alias_spec.get("pitch_min", 1.0)), float(alias_spec.get("pitch_max", 1.0)))

	var now_ms := Time.get_ticks_msec()
	var base_db := float(SFX_BASE_DB.get(base_cue, 0.0))
	# 命中瞬间收掉仍在拖尾的空挥风声，让“挥空轻风 vs 打中实感”对比更利落。
	if base_cue == "hit_light" or base_cue == "hit_heavy":
		_stop_active_cue("whiff")
	# 一拳扫中多个敌人时只给刚播出的那一路微提响度，防止多路相同波形同相炸音。
	var prev_ms := int(_last_play_ms.get(base_cue, -9999))
	if now_ms - prev_ms <= COALESCE_MS and _last_play_channel.has(base_cue):
		var active_player := _last_play_channel[base_cue] as AudioStreamPlayer
		if active_player != null and is_instance_valid(active_player) and active_player.playing \
				and String(active_player.get_meta("active_cue", "")) == base_cue:
			active_player.volume_db = minf(base_db + 2.8, active_player.volume_db + 1.4)
			return
	var stream_key := _pick_variant_key(base_cue)
	if not _sfx_streams.has(stream_key):
		if not _sfx_streams.has(base_cue):
			return
		stream_key = base_cue
	var player := _acquire_sfx_player()
	if player == null:
		return
	player.stream = _sfx_streams[stream_key]
	player.volume_db = base_db
	player.set_meta("active_cue", base_cue)
	if pitch_override.x > 0.0:
		player.pitch_scale = randf_range(pitch_override.x, pitch_override.y)
	else:
		player.pitch_scale = _compute_pitch(base_cue, now_ms)
	player.play()
	_last_play_ms[base_cue] = now_ms
	_last_play_channel[base_cue] = player
	if DUCK_TRIGGERS.has(base_cue):
		_duck_bgm()


func _stop_active_cue(cue_name: String) -> void:
	if not _last_play_channel.has(cue_name):
		return
	var active_player := _last_play_channel[cue_name] as AudioStreamPlayer
	if active_player != null and is_instance_valid(active_player) and active_player.playing \
			and String(active_player.get_meta("active_cue", "")) == cue_name:
		active_player.stop()
		active_player.set_meta("active_cue", "")


func _pick_variant_key(sfx_name: String) -> String:
	if not VARIANT_POOLS.has(sfx_name):
		return sfx_name
	var pool: Array = VARIANT_POOLS[sfx_name]
	if pool.is_empty():
		return sfx_name
	var cursor := int(_variant_cursor.get(sfx_name, 0))
	var chosen := String(pool[cursor % pool.size()])
	_variant_cursor[sfx_name] = (cursor + 1) % pool.size()
	return chosen


func _acquire_sfx_player() -> AudioStreamPlayer:
	for player in _sfx_players:
		if not player.playing:
			return player
	# 16 路全满时按环形游标抢最老的一路，绝不吞掉当前出拳的瞬态反馈。
	var stolen := _sfx_players[_channel_cursor % _sfx_players.size()]
	_channel_cursor = (_channel_cursor + 1) % _sfx_players.size()
	return stolen


func _compute_pitch(sfx_name: String, now_ms: int) -> float:
	if sfx_name == "hit_light":
		# 连续快拳音高逐段微抬（A1→A2→A3），停手 0.65s 自动归位，打出连招推进感。
		if now_ms - _last_light_hit_ms <= 650:
			_combo_cadence_step = mini(3, _combo_cadence_step + 1)
		else:
			_combo_cadence_step = 0
		_last_light_hit_ms = now_ms
		return 0.97 + float(_combo_cadence_step) * 0.036 + randf_range(-0.02, 0.02)
	if sfx_name == "hit_heavy" or sfx_name == "kill_thud" or sfx_name == "charge_release":
		_combo_cadence_step = 0
		return randf_range(0.95, 1.03)
	if sfx_name.begins_with("voice_"):
		return randf_range(0.975, 1.028)
	if sfx_name == "dialogue_next" or sfx_name == "page_turn":
		return randf_range(0.96, 1.04)
	return randf_range(0.95, 1.05)


func _duck_bgm() -> void:
	if not _can_tween():
		return
	var active_bgm := _active_bgm_player
	var base_db := _active_bgm_base_db
	if active_bgm == null or not active_bgm.playing:
		if _music_boss != null and _music_boss.playing:
			active_bgm = _music_boss
			base_db = BASE_BGM_MAIN_DB
		elif _music_main != null and _music_main.playing:
			active_bgm = _music_main
			base_db = BASE_BGM_MAIN_DB
		elif _music_story != null and _music_story.playing:
			active_bgm = _music_story
			base_db = BASE_BGM_STORY_DB
	if active_bgm == null:
		return
	if _crossfade_tween != null and _crossfade_tween.is_valid():
		return
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	# 重拳/击杀瞬间把背景乐压下 3.2dB 再快速回弹，腾出低频动态空间。
	active_bgm.volume_db = base_db - 3.2
	_duck_tween = _host.create_tween()
	_duck_tween.tween_property(active_bgm, "volume_db", base_db, 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
