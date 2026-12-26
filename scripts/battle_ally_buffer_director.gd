class_name BattleAllyBufferDirector
extends RefCounted
## 米卡动作预输入缓冲导演：覆盖重击 / 火球 / 跳跃 / 翻滚 0.15s 输入缓冲。
#
# 目的：消除连招收招或冷却尾声按键被吞的发涩感；不持有节点，host 保持弱类型。

const BUFFER_WINDOW := 0.15

var _host
var _action: String = ""
var _timer: float = 0.0
var _payload: Dictionary = {}


func _init(host) -> void:
	_host = host


## 写入待消费的预输入动作（覆盖旧缓冲，始终响应玩家最新一次按键意图）。
func queue_action(action: String, payload: Dictionary = {}) -> void:
	if _host == null or not bool(_host.is_alive) or bool(_host.is_knocked_down):
		return
	_action = action
	_timer = BUFFER_WINDOW
	_payload = payload.duplicate()


func clear() -> void:
	_action = ""
	_timer = 0.0
	_payload.clear()


func has_buffered() -> bool:
	return _action != "" and _timer > 0.0


func buffered_action() -> String:
	return _action if has_buffered() else ""


## 每帧尝试在合法时机（收招取消窗口、空闲或冷却归零瞬间）消费缓冲动作。
func tick(delta: float) -> void:
	if _action == "":
		return
	if _host == null or not bool(_host.is_alive) or bool(_host.is_knocked_down) or bool(_host._charge_holding):
		clear()
		return
	_timer -= delta
	if _timer <= 0.0:
		clear()
		return
	if _try_consume():
		clear()


func _try_consume() -> bool:
	var battle = _host.battle if _host.battle != null and is_instance_valid(_host.battle) else null
	match _action:
		"heavy":
			if battle != null and battle.has_method("heavy_attack"):
				return bool(battle.heavy_attack())
			return bool(_host.heavy_input())
		"throw":
			if battle != null and battle.has_method("throw_skill"):
				return bool(battle.throw_skill())
			return bool(_host.begin_throw())
		"jump":
			var jumped: bool = bool(_host.jump())
			if jumped and battle != null and battle.has_method("_sfx"):
				battle._sfx("jump")
			return jumped
		"dash":
			var dir: Vector2 = _payload.get("direction", _host.move_input)
			return bool(_host.dash(dir))
		_:
			return false
