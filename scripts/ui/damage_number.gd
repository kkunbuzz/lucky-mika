class_name LuckyDamageNumber
extends Node2D
## 从命中点飘起来的伤害数字（docs/025 §3.4）。
#
# 普通命中白色小字，暴击金色大字带描边，玩家挨打红色，
# 回血绿色。飘 0.6 秒后消失。
#
# 它挂在战场坐标系里（field），所以数字跟着角色走，不会飘到天上。

const ThemeType = preload("res://scripts/ui/paper_theme.gd")

const LIFETIME := 0.62
const RISE := 60.0

const KIND_NORMAL := "normal"
const KIND_CRIT := "crit"
const KIND_PLAYER := "player"
const KIND_HEAL := "heal"

const COLOR_WHITE := Color("#FFF9EA")
const COLOR_GOLD := Color("#F6C85A")
const COLOR_GOLD_DK := Color("#B07A1E")
const COLOR_PINK_HOT := Color("#FB4F83")
const COLOR_INK := Color("#0D0C0E")

## 按目标记录近期弹出的伤害槽位，保证连续多段命中不叠成一团。
static var _recent_slots: Dictionary = {}
const _SLOT_WINDOW_MS := 440
const _SLOT_OFFSETS_X := [0.0, -22.0, 22.0, -34.0, 34.0]


## 数字的内容和动画。调用方负责 new + add_child + 设置 position。
func setup(amount: int, kind: String, target_id: int = 0) -> void:
	# 数字永远压在角色、特效和子弹上面。
	z_index = 30
	var color := COLOR_WHITE
	var font_size := 26
	var outline := 5
	if kind == KIND_CRIT:
		color = COLOR_GOLD
		font_size = 40
		outline = 6
	elif kind == KIND_PLAYER:
		color = COLOR_PINK_HOT
		font_size = 28
		outline = 5
	elif kind == KIND_HEAL:
		color = ThemeType.COLOR_HEAL
		font_size = 24
		outline = 5

	var slot := _next_slot(target_id)
	var spread_x := randf_range(-18.0, 18.0) if slot == 0 else float(_SLOT_OFFSETS_X[slot % _SLOT_OFFSETS_X.size()]) + randf_range(-6.0, 6.0)
	var stack_y := -24.0 * float(slot % 4)
	position += Vector2(spread_x, stack_y)

	var label := ThemeType.make_label_dark(str(amount), font_size, color)
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_color_override("font_outline_color", COLOR_INK)
	if kind == KIND_CRIT:
		label.add_theme_color_override("font_shadow_color", COLOR_GOLD_DK)
		label.add_theme_constant_override("shadow_offset_x", 2)
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.add_theme_constant_override("shadow_outline_size", 4)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(180.0, 58.0)
	label.position = Vector2(-90.0, -29.0)
	add_child(label)

	var tween := create_tween()
	var drift_x := randf_range(-10.0, 10.0)
	var target := position + Vector2(drift_x, -RISE)
	tween.tween_property(self, "position", target, LIFETIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.24).set_delay(0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)

	# 暴击先撑开到 1.4 倍再 0.12s 收回，普通字保持利落清晰。
	if kind == KIND_CRIT:
		scale = Vector2(1.4, 1.4)
		var pop := create_tween()
		pop.tween_property(self, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func _next_slot(target_id: int) -> int:
	if target_id == 0:
		return 0
	var now := Time.get_ticks_msec()
	if _recent_slots.size() > 64:
		var stale: Array = []
		for key in _recent_slots.keys():
			if now - int(_recent_slots[key].get("t", 0)) > _SLOT_WINDOW_MS * 2:
				stale.append(key)
		for key in stale:
			_recent_slots.erase(key)
	var entry: Dictionary = _recent_slots.get(target_id, {})
	var slot := 0
	if not entry.is_empty() and now - int(entry.get("t", 0)) <= _SLOT_WINDOW_MS:
		slot = (int(entry.get("slot", 0)) + 1) % _SLOT_OFFSETS_X.size()
	_recent_slots[target_id] = {"t": now, "slot": slot}
	return slot
