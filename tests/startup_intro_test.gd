extends SceneTree
## 启动动画：OP 视频优先，其次正式帧序列，均无时回退标题卡；所有模式都能结束或按键跳过。

const IntroType = preload("res://scripts/ui/startup_intro.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_video_op_playback_and_skip()
	await _test_frame_sequence()
	_test_placeholder_skip()
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_video_op_playback_and_skip() -> void:
	var intro = IntroType.new()
	root.add_child(intro)
	_check(intro.has_video_stream(), "默认清单加载新 OP 视频流")
	var finished_count := {"count": 0}
	intro.finished.connect(func() -> void: finished_count["count"] += 1)
	intro.play()
	_check(intro._video_holder.visible and not intro._plate.visible and not intro._art.visible,
		"播放 OP 视频时隐藏标题纸牌并显示 16:9 视频层")
	_check(intro._video_player.is_playing(), "VideoStreamPlayer 正常进入播放态")
	await create_timer(0.15).timeout
	intro._finish()
	_check(int(finished_count["count"]) == 1, "OP 视频可被跳过并触发一次 finished")
	_check(not intro._video_player.is_playing() and not intro.visible, "跳过 OP 后视频停止且启动层隐藏")
	intro.queue_free()


func _test_frame_sequence() -> void:
	var intro = IntroType.new()
	root.add_child(intro)
	intro._video_stream = null
	_check(intro.loaded_frame_count() == 0, "未配置帧数组时帧计数为 0")
	var first := ImageTexture.create_from_image(_make_image(Color(0.9, 0.25, 0.35)))
	var second := ImageTexture.create_from_image(_make_image(Color(0.25, 0.65, 0.9)))
	var frames: Array[Texture2D] = [first, second]
	intro._intro_frames = frames
	intro._intro_fps = 60.0
	var finished_count := {"count": 0}
	intro.finished.connect(func() -> void: finished_count["count"] += 1)
	intro.play()
	_check(intro._art.visible and not intro._plate.visible and not intro._video_holder.visible,
		"无视频但有正式帧时隐藏标题卡并显示帧画面")
	await create_timer(0.75).timeout
	_check(int(finished_count["count"]) == 1, "帧序列播放完只发一次 finished")
	_check(not intro.visible, "帧序列结束后启动层隐藏")
	intro.queue_free()


func _test_placeholder_skip() -> void:
	var intro = IntroType.new()
	root.add_child(intro)
	intro._video_stream = null
	intro._intro_frames.clear()
	var finished_count := {"count": 0}
	intro.finished.connect(func() -> void: finished_count["count"] += 1)
	intro.play()
	_check(intro._plate.visible and not intro._art.visible and not intro._video_holder.visible,
		"无视频且无正式帧时显示内置标题卡")
	intro._finish()
	_check(int(finished_count["count"]) == 1, "占位动画可被跳过并立刻完成")
	_check(not intro.visible, "跳过后启动层隐藏")
	intro.queue_free()


func _make_image(color: Color) -> Image:
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
