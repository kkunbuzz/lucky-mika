extends SceneTree
## 第 5 关旧代码故障闪屏：触发范围、减少闪光、翻页阻断与跳过恢复。
#
# 跑法：
#   godot --headless --script res://tests/story_glitch_test.gd

const PanelType = preload("res://scripts/ui/story_panel.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var host := Control.new()
	host.size = Vector2(1920.0, 1080.0)
	root.add_child(host)
	var panel = PanelType.new()
	host.add_child(panel)
	await process_frame
	await process_frame

	# 其它关卡不触发。
	panel.reduce_flash_override = false
	panel.open("before_4")
	_check(not panel.is_glitching(), "第 4 关不会触发旧代码故障")
	_check(panel._glitch != null and not panel._glitch.visible, "非第 5 关故障层保持隐藏")
	panel._on_skip()

	# 第 5 关正常模式：黑白错位、代码报错、阻断翻页。
	var played: Array[String] = []
	panel.sfx = func(name: String) -> void: played.append(name)
	panel.open("before_5")
	_check(panel.is_glitching(), "第 5 关打开时进入故障状态")
	_check(panel._glitch.visible, "第 5 关故障层可见")
	_check(panel._mika_body.text.contains("旧代码"), "故障期间剧情正文已经渲染")
	_check(panel._glitch.flash_count() >= 2, "正常模式包含至少两次白闪")
	_check(panel._glitch.max_white_alpha() >= 0.4, "正常模式白闪足够可见")
	_check(played.has("phase_shift"), "故障开始播放版本切换音效")
	var index_before: int = panel._index
	_check(panel._next_button.disabled, "故障期间继续按钮被禁用")
	panel._on_next()
	_check(panel._index == index_before, "故障期间按继续不会翻页")
	panel._glitch.advance(5.0)
	_check(not panel.is_glitching(), "故障播放结束后恢复输入")
	_check(not panel._next_button.disabled, "故障结束后继续按钮恢复")
	_check(not panel._glitch.visible, "故障播放结束后隐藏覆盖层")
	panel._on_skip()

	# 减少闪光模式：低对比暗场，不出现白闪。
	panel.reduce_flash_override = true
	panel.open("before_5")
	_check(panel.is_glitching(), "减少闪光模式仍然保留故障叙事")
	_check(panel._glitch.flash_count() == 0, "减少闪光模式没有白闪帧")
	_check(panel._glitch.max_white_alpha() <= 0.01, "减少闪光模式白光透明度为零")
	_check(panel._glitch.max_black_alpha() <= 0.62, "减少闪光模式暗场不压成全黑")
	panel._glitch.advance(5.0)
	_check(not panel.is_glitching(), "减少闪光模式也会正常结束")
	panel._on_skip()

	# 跳过可以在故障中立即退出。
	panel.reduce_flash_override = false
	panel.open("before_5")
	_check(panel.is_glitching(), "再次打开第 5 关会重新触发故障")
	panel._on_skip()
	_check(not panel.is_glitching(), "跳过会立即取消故障")
	_check(not panel.visible, "跳过会关闭剧情卡")

	host.queue_free()
	await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: " + message)
