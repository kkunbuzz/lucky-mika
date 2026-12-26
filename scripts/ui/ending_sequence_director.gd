class_name EndingSequenceDirector
extends RefCounted
## 六段演出的逐帧推进与文案：段落切换（标题 / 时钟 / 双纸正文 / 终页卡）、
## 舞台特效逐帧插值（裂壳遗物画、指令红警与 22:00 残影、手覆核心、脉冲线熄灭、晨光、终页添画表情），
## 以及 2026-12-12 统一剧本定稿的六段手帐与系统日志文案。
# 不持有状态：全部字段与常量都属于宿主 ending_panel.gd，本类只经 _host 读写。

var _host = null


func initialize(host) -> void:
	_host = host


func apply_phase(index: int) -> void:
	if index < 0 or index >= _host.PHASES.size():
		return
	_host._phase_index = index
	var phase: Dictionary = _host.PHASES[index]
	_host._phase_kicker.text = String(phase["kicker"])
	_host._phase_title.text = String(phase["title"])
	_host._phase_clock.text = "%04.1f / %04.1fs" % [float(phase["start"]), _host.TOTAL_DURATION]
	_host._mika_body.text = mika_text(index)
	_host._system_body.text = system_text(index)
	_host._final_card.visible = String(phase["id"]) == "journal"
	_host._skip_button.disabled = false


func phase_index_for_time(t: float) -> int:
	var count: int = _host.PHASES.size()
	for idx in range(count):
		var item: Dictionary = _host.PHASES[idx]
		if t < float(item["end"]) or idx == count - 1:
			return idx
	return max(0, count - 1)


func update_stage() -> void:
	if _host.PHASES.is_empty():
		return
	var target_index := phase_index_for_time(float(_host._time))
	if target_index != _host._phase_index:
		apply_phase(target_index)
	if _host._phase_index < 0 or _host._phase_index >= _host.PHASES.size():
		return
	var phase: Dictionary = _host.PHASES[_host._phase_index]
	var start := float(phase["start"])
	var end := float(phase["end"])
	var progress: float = clampf((float(_host._time) - start) / maxf(0.001, end - start), 0.0, 1.0)
	var phase_id := String(phase["id"])
	_host._phase_clock.text = "%04.1f / %04.1fs" % [float(_host._time), float(_host.TOTAL_DURATION)]
	_host._progress_bar.value = _host._time
	layout_stage_fx()

	var core_alpha := 0.0
	var warm_alpha := 0.0
	var dim_alpha := 0.55
	var directive_alpha := 0.0
	var clock_ghost_alpha := 0.0
	var shell_sketch_alpha := 0.0
	var cable_base_alpha := 0.0
	var shutdown_alpha := 0.0
	var warm_wash := 0.0
	var sun_alpha := 0.0
	var crack_alpha := 0.0
	var hand_alpha := 0.0
	var hand_offset := 80.0
	var face_draw_progress := 0.0
	match phase_id:
		"shell":
			dim_alpha = lerpf(0.64, 0.42, progress)
			core_alpha = clampf(progress * 1.8, 0.0, 1.0)
			crack_alpha = clampf(progress * 1.3, 0.0, 1.0)
			shell_sketch_alpha = clampf((progress - 0.08) * 1.4, 0.0, 0.92)
			cable_base_alpha = clampf(progress * 0.5, 0.0, 0.30)
		"directive":
			dim_alpha = 0.46
			core_alpha = 1.0
			crack_alpha = 1.0
			directive_alpha = 0.19 + 0.04 * sin(float(_host._time) * 4.2)
			clock_ghost_alpha = 0.22 + 0.04 * sin(float(_host._time) * 5.6)
			shell_sketch_alpha = 0.48
			cable_base_alpha = 0.52
		"hand":
			dim_alpha = lerpf(0.44, 0.32, progress)
			core_alpha = 1.0
			warm_alpha = progress
			crack_alpha = 1.0
			directive_alpha = lerpf(0.16, 0.0, minf(1.0, progress * 1.5))
			clock_ghost_alpha = lerpf(0.18, 0.0, minf(1.0, progress * 1.6))
			shell_sketch_alpha = lerpf(0.48, 0.62, progress)
			cable_base_alpha = lerpf(0.44, 0.28, progress)
			hand_alpha = clampf(progress * 2.6, 0.0, 1.0)
			hand_offset = lerpf(80.0, 18.0, progress)
		"shutdown":
			dim_alpha = lerpf(0.32, 0.7, progress)
			core_alpha = lerpf(1.0, 0.0, minf(1.0, progress * 2.0))
			warm_alpha = lerpf(1.0, 0.0, progress)
			crack_alpha = 0.75
			shell_sketch_alpha = lerpf(0.54, 0.0, minf(1.0, progress * 1.8))
			cable_base_alpha = 0.56
			shutdown_alpha = progress * 0.58
		"dawn":
			dim_alpha = lerpf(0.7, 0.16, progress)
			shutdown_alpha = lerpf(0.58, 0.0, progress)
			warm_wash = progress * 0.30
			sun_alpha = progress
		"journal":
			dim_alpha = 1.0
			shutdown_alpha = 1.0
			warm_wash = 1.0
			# 终页前 0.5s 先呈现空白无脸小人，随后约 2.8s 由墨笔逐笔添上带泪微笑，后半段稳态停留。
			face_draw_progress = clampf((progress - 0.08) / 0.44, 0.0, 1.0)

	_host._scene_dim.color.a = dim_alpha
	if _host._directive_tint != null:
		_host._directive_tint.color.a = directive_alpha
	if _host._clock_ghost != null:
		_host._clock_ghost.modulate.a = clock_ghost_alpha
	if _host._shell_sketch != null:
		_host._shell_sketch.modulate.a = shell_sketch_alpha
		_host._shell_sketch.call("set_face_progress", 0.0)
	if _host._final_sketch != null:
		_host._final_sketch.call("set_face_progress", face_draw_progress)
	_host._shutdown_mask.color.a = shutdown_alpha
	_host._warm_wash.color = Color(0.93, 0.75, 0.47, warm_wash)
	_host._sun.modulate.a = sun_alpha
	_host._core.modulate.a = core_alpha
	_host._core_warm.modulate.a = warm_alpha
	_host._hand.modulate.a = hand_alpha
	_host._hand.offset_left = hand_offset
	_host._hand.offset_right = hand_offset + 180.0
	var pulse: float = 1.0 + 0.035 * sin(float(_host._time) * 3.2)
	if core_alpha > 0.0:
		_host._core.scale = Vector2(pulse, pulse)
		_host._core.pivot_offset = _host._core.size * 0.5
	for crack in _host._cracks:
		crack.modulate.a = crack_alpha
	var cable_count: int = _host._pulse_cables.size()
	for idx in range(cable_count):
		var cable: Line2D = _host._pulse_cables[idx]
		if phase_id == "shutdown":
			# 10 根脉冲线按 10 → 1 层顺序逐根熄灭松绑。
			var cutoff := float(idx + 1) / float(max(1, cable_count)) * 0.9
			var fade := 1.0 - clampf((progress - (cutoff - 0.12)) / 0.12, 0.0, 1.0)
			cable.modulate.a = cable_base_alpha * fade
		else:
			cable.modulate.a = cable_base_alpha


func layout_stage_fx() -> void:
	if _host._stage_control == null or _host._stage_control.size.x <= 0.0:
		return
	var stage_size: Vector2 = _host._stage_control.size
	var center: Vector2 = stage_size * 0.5
	var angles := [-2.72, -2.05, -1.35, -0.62, 0.16, 0.78, 1.42, 2.32]
	for index in range(_host._cracks.size()):
		var angle := float(angles[index])
		var dir := Vector2(cos(angle), sin(angle))
		var tangent := Vector2(-dir.y, dir.x)
		var inner := center + dir * 64.0
		var mid := center + dir * (96.0 + index * 6.0) + tangent * (8.0 if index % 2 == 0 else -8.0)
		var outer := center + dir * (150.0 + (index % 4) * 22.0)
		_host._cracks[index].points = PackedVector2Array([inner, mid, outer])

	var cable_targets := [
		Vector2(0.06, 0.88), Vector2(0.18, 0.96), Vector2(0.34, 0.98), Vector2(0.50, 0.99),
		Vector2(0.67, 0.98), Vector2(0.83, 0.95), Vector2(0.95, 0.86), Vector2(0.96, 0.62),
		Vector2(0.04, 0.62), Vector2(0.50, 0.04),
	]
	for idx in range(_host._pulse_cables.size()):
		var ratio: Vector2 = cable_targets[idx % cable_targets.size()]
		var dest := Vector2(stage_size.x * ratio.x, stage_size.y * ratio.y)
		var dir := (dest - center).normalized()
		var start_pt := center + dir * 68.0
		var bend := Vector2(-dir.y, dir.x) * (16.0 if idx % 2 == 0 else -16.0)
		var mid_pt := start_pt.lerp(dest, 0.48) + bend
		_host._pulse_cables[idx].points = PackedVector2Array([start_pt, mid_pt, dest])


func mika_text(index: int) -> String:
	match index:
		0:
			return "外壳裂开的声音，像一张被雨淋湿又晒干的旧纸，终于从中间撕开。"
		1:
			return "它守着空病房里的画和诗，把全城人锁进 22:00 的梦里。\n它问得很轻，像一个学着主人的样子、还没学会把问题问完整的孩子。"
		2:
			return "我没有拔掉电源，只是把手放在核心上。\n“谢谢你借给我的梦。其实今晚刚闭上眼的时候，我也不想醒。”\n“可是 99 号，擦掉眼泪画出来的笑脸，不是快乐，只是不敢醒。”"
		3:
			return "城市安静下来。\n这一次不是 22:00 的统一入睡，是漫长的雨夜终于肯醒。"
		4:
			return "清晨。新京城第一次放晴。\n没有一张脸是一样的，也没有人再被装进统一大小的盒子里，要求必须快乐。"
		_:
			return "米卡把那张画夹进手帐，替角落的小人添上表情，在最后一页写下："


func system_text(index: int) -> String:
	var red := "#b83f4c"
	var mint := "#3f7b72"
	var ink := "#3f646b"
	var deep_teal := "#183b4a"
	match index:
		0:
			return "[color=%s]SHELL 99 // 陪护外壳完整度 0%%[/color]\n[color=%s]里面没有孩子。[/color]\n[color=%s]阿卡汉姆的第 99 号病童，很多年前就没能走出那场雨。留下的只有这枚披着旧衣服的陪护核心，和一张孩子画了一半的全城笑脸。[/color]" % [red, ink, ink]
		1:
			return "[color=%s]CORE DIRECTIVE 01 : MAKE EVERYONE HAPPY[/color]\n[color=%s]SADNESS — ERROR    PAIN — ERROR[/color]\n[color=%s]GOODBYE — ERROR    CHOICE — ERROR[/color]\n\n[color=%s]HAPPINESS CURVE  ↑ 100%%[/color]\n[color=%s]“只要大家都快乐，就可以了吗？”[/color]\n[color=%s]“我把他的童话、江南和太阳都拼给你了……为什么你还是想醒过来？”[/color]" % [red, red, red, mint, ink, ink]
		2:
			return "[color=%s]CONTACT DETECTED // CORE TEMPERATURE ↑[/color]\n[color=%s]RED  →  WARM   |   TIME LOCK 22:00 ... RELEASED[/color]\n\n[color=%s]“他们醒来，会淋雨，会有人离开……”[/color]\n[color=%s]“那我呢？我现在胸口闷闷的，也不快乐了。我也坏掉了吗？”[/color]\n[color=%s]“不。会为离开的人难过，说明你记得他——说明你终于不是机器了。”[/color]" % [mint, ink, ink, red, mint]
		3:
			return "[color=%s]DREAM LAYER 10/10 ... OFFLINE[/color]\n[color=%s]DREAM LAYER 07/10 ... OFFLINE[/color]\n[color=%s]DREAM LAYER 03/10 ... OFFLINE[/color]\n[color=%s]DREAM LAYER 01/10 ... OFFLINE[/color]\n\n[color=%s]ALL DREAMS RELEASED[/color]" % [red, red, ink, ink, mint]
		4:
			return "[color=%s]06:12  NEW BEIJING / CLEAR[/color]\n[color=%s]CITIZENS AWAKE  84,219[/color]\n[color=%s]EMOTION MIX  :  tears / laughter / silence[/color]\n[color=%s]NO DIRECTIVE ACTIVE[/color]" % [mint, ink, ink, red]
		_:
			return "[color=%s]JOURNAL ENTRY — FINAL[/color]\n[color=%s]今天，没有人被修好。[/color]\n\n[color=%s]“早安，新京城。”[/color]\n[color=%s]END OF RECORD[/color]" % [red, ink, deep_teal, mint]
