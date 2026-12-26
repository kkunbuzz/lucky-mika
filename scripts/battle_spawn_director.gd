class_name BattleSpawnDirector
extends RefCounted
## 敌人进场位置簿记。
#
# 刷新点只由镜头位置决定：地图（镜头）移动，刷新点一起移动，
# 世界里不再存在一个可以被米卡蹲住的固定坐标。
# 本类只算“下一个敌人站哪个世界 x”，不创建任何节点。

var _size_getter: Callable
var _zoom_getter: Callable
var _hero_x_getter: Callable
## key = Vector2i(带索引, 侧别 ±1)，value = 该队列上一次刷怪 x。
var _last_x_by_lane: Dictionary = {}


func initialize(size_getter: Callable, zoom_getter: Callable, hero_x_getter: Callable) -> void:
	_size_getter = size_getter
	_zoom_getter = zoom_getter
	_hero_x_getter = hero_x_getter


func reset() -> void:
	_last_x_by_lane.clear()


## 敌人从当前画面的左/右外沿进入（side < 0 左，否则右）。
## 贴到世界边界时自动换到另一侧，保证两边都能出怪且不刷到场外。
func edge_spawn_x(side: float = 1.0) -> float:
	var view_size: Vector2 = _size_getter.call()
	var zoom: float = _zoom_getter.call()
	var half_visible := (view_size.x * 0.5) / zoom
	var hero_x_pos: float = _hero_x_getter.call()
	var left_x := hero_x_pos - half_visible - BattleConfig.ENEMY_SPAWN_GAP
	var right_x := hero_x_pos + half_visible + BattleConfig.ENEMY_SPAWN_GAP
	var spawn_x := left_x if side < 0.0 else right_x
	if spawn_x < 60.0:
		spawn_x = right_x
	if spawn_x > BattleConfig.FIELD_WORLD_RIGHT - 60.0:
		spawn_x = left_x
	return spawn_x


## 同一条带、同一侧的刷怪点依次排开一个身位，避免同帧/同带叠在同一个 x。
## 左右两侧各自维护队列：右侧往右排，左侧往左排。
func next_spawn_x(lane_index: int, side: float = 1.0) -> float:
	var base := edge_spawn_x(side)
	var key := Vector2i(lane_index, -1 if side < 0.0 else 1)
	var spawn_x: float
	if side < 0.0:
		var last_left: float = float(_last_x_by_lane.get(key, INF))
		spawn_x = minf(base, last_left - BattleConfig.SAME_LANE_GAP) if last_left < INF else base
	else:
		var last_right: float = float(_last_x_by_lane.get(key, -INF))
		spawn_x = maxf(base, last_right + BattleConfig.SAME_LANE_GAP) if last_right > -INF else base
	_last_x_by_lane[key] = spawn_x
	return spawn_x
