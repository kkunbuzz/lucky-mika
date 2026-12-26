class_name TouchInputState
extends RefCounted
## 移动端触屏虚拟摇杆的轻量共享输入态。
#
# 只保存归一化摇杆方向与激活标记，不创建节点也不引入 Autoload，
# 保证三套输入读取器（战斗 / 家 / 木桩练习）零耦合共用，且退出时零 ObjectDB 泄漏。
# 单元测试开启 use_input_override 时会提前返回，本状态绝不干扰任何离线白盒单测。

## 虚拟摇杆归一化方向（长度不超过 1.0）；隐藏或松手时必须归零。
static var move_vector: Vector2 = Vector2.ZERO
## 当前是否处于虚拟摇杆拖拽/模拟激活中。
static var active: bool = false


## 写入虚拟摇杆方向；自动裁剪长度到 1.0，避免斜向叠加超速。
static func set_move(vector: Vector2) -> void:
	move_vector = vector.limit_length(1.0)
	active = move_vector.length_squared() > 0.0001


## 清空虚拟摇杆状态（抬指、浮层隐藏、暂停、窗口失焦或退出时调用）。
static func reset() -> void:
	move_vector = Vector2.ZERO
	active = false
