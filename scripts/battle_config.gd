class_name BattleConfig
extends RefCounted
## 实时战斗的全部调参常量与单位规格（从 realtime_battle.gd 抽出的纯数据）。
#
# 这里只放“数值与字典”，不放节点逻辑；改手感/取景/刷怪口径时只动本文件。
# 战斗控制器、测试与预览工具统一用 BattleConfig.XXX 读取。

# ── HUD 与路面用色 ────────────────────────────────────────────────
const COLOR_GROUND := Color(0.10, 0.17, 0.22, 1.0)
const COLOR_TEXT := Color(0.92, 0.96, 1.0, 1.0)
const COLOR_MUTED := Color(0.60, 0.74, 0.80, 1.0)
const COLOR_CYAN := Color(0.18, 0.92, 1.0, 1.0)
const COLOR_YELLOW := Color(1.0, 0.78, 0.24, 1.0)
const COLOR_DANGER := Color(1.0, 0.32, 0.38, 1.0)
const COLOR_SUCCESS := Color(0.35, 1.0, 0.63, 1.0)

# ── 路面 / 镜头取景（32% 路面方案，docs/SPEC 2026-12-08）──────────
## 路面纵深：上沿（远）到下沿（近）。32% 取景再放宽纵深，
## 让 720p 下路面从 y≈490 铺到屏幕底部，三条脚线约 521/595/667。
const ROAD_FAR_Y := -56.0
const ROAD_NEAR_Y := 97.6
## 战斗镜头基准：1280×720 下按 1.5 倍显示；中带角色/敌人约为旧 2.0 倍镜头的 70%，
## 透视后远/近带约 68%–72%，不会缩超过 30%。实际缩放按窗口高度等比换算，
## 保证 32% 路面比例在 720p/1080p 一致。
const BATTLE_ZOOM := 1.5
const FRAMING_BASE_HEIGHT := 720.0
## 米卡固定在屏幕中央。敌人从左右两侧进场，玩家在中间区域应战。
const CAMERA_ANCHOR_RATIO := 0.50
## 小兵美术略高于米卡；Boss 再高一档。数值是美术自身比例，镜头倍率会叠在上面。
## 1.65 → 1.48 只缩视觉和影子，碰撞盒/攻击距离不动。
const MINION_VISUAL_SCALE := 1.48
const BOSS_VISUAL_SCALE := 1.25
const ENEMY_SPAWN_GAP := 90.0
## 战场基准线（角色脚线 y=0 在屏幕上的高度比例）。
## 0.7967 + 97.6×1.5/720 = 1.0：路面近沿正好落在屏幕底部；
## 远沿 = 0.7967 - 56×1.5/720 ≈ 0.680，路面占屏幕高度约 32.0%。
const GROUND_RATIO := 0.7967
## 前景图「整行不透明」的判定：48 列里至少 82% 有像素。
## 太严会把路面上沿的碎石挖掉一块，太松又会把草丛当成路面。
const SURFACE_COLUMNS := 48
const SURFACE_COVERAGE := 0.82
## 背景滚动速度是路面滚动速度的几分之一（视差）。
const BACKGROUND_SCROLL_RATE := 0.22
const DASH_SPACING := 150.0
const DASH_COUNT := 26

# ── 离散纵深带（Castle Crashers 式 3 带）─────────────────────────
## 全场只有 3 条带，上下按一下换一条。
const BATTLE_LANE_COUNT := 3
## 路面 y ∈ [-56, 97.6]，3 条带等距 48.5px（中心 14），远侧留 21px、近侧留 35.6px。
const BATTLE_LANE_Y := [-35.0, 14.0, 62.0]
## 关卡开始时米卡落在战场中段，左右都留出刷怪空间。
const HERO_START_X := 900.0
const HERO_START_LANE := 1
## 换带滑步速度：44px 约 0.1 秒到位，脆但不瞬跳。
const LANE_SWITCH_SPEED := 460.0
## 长按上下的重复节奏：首次立即换，按住 0.20 秒后每 0.14 秒再换一条。
const LANE_REPEAT_DELAY := 0.20
const LANE_REPEAT_INTERVAL := 0.14

# ── 战场宽度与敌人站位 ────────────────────────────────────────────
## 战场世界向右延伸的走廊宽度；窗口看到的宽度仍由镜头决定。
const FIELD_WORLD_RIGHT := 4200.0
## 同带 / 邻带敌人的最小横向间距（世界像素，近景倍率之前的口径）。
const SAME_LANE_GAP := 112.0
const NEAR_LANE_GAP := 68.0
## 同屏贴身预算 4 点（杂兵 1 / 小 Boss 2 / 大 Boss 3）。
## 没有贴身名额的近战退到画面左右边缘排队，一次只露一个完整候场身位。
const ENEMY_EDGE_INSET := 46.0
const ENEMY_QUEUE_GAP := 132.0
## 同屏最多两个真正的起手/施法阶段；强普攻也占同一个池。
const MAX_SIMULTANEOUS_ATTACKS := 2
## 围攻站位的带偏移表（单位 = 带索引）：相对米卡当前带上下错开，夹住再轮替。
## 名额池细节在 scripts/battle_attack_slots.gd（同屏固定 2 个起手）。
const FLANK_LANE_OFFSETS := [0, 1, -1, 1, -1, 0]

# ── 分级命中停顿（任务书 T2）──────────────────────────────────────
## 轻击加长到 0.05s 以保证打击咬合，重击更有分量，击杀保持 0.12s。
const HIT_STOP_LIGHT := 0.05
const HIT_STOP_HEAVY := 0.09
const HIT_STOP_KILL := 0.12
const HIT_STOP_BOSS_KILL := 0.15
## 弹道命中沿用改动前的 0.04，别因为加了分级就变了手感。
const HIT_STOP_DEFAULT := 0.04

# ── 手柄（Xbox / PS 通用布局）─────────────────────────────────────
## 左摇杆 + 十字键移动；A 跳、X 攻击、B 翻滚。
## 不复用手柄的 ui_* 动作，避免菜单焦点和战斗动作抢同一个按钮。
const PAD_DEADZONE := 0.28
const PAD_JUMP := JOY_BUTTON_A
const PAD_ATTACK := JOY_BUTTON_X
const PAD_DASH := JOY_BUTTON_B
const PAD_THROW := JOY_BUTTON_Y
const PAD_HEAVY := JOY_BUTTON_RIGHT_SHOULDER
const PAD_CHARGE := JOY_BUTTON_LEFT_SHOULDER
const PAD_FOLLOW := JOY_BUTTON_RIGHT_STICK

# ── 1B 投掷火球 / 蓄力冲击 ────────────────────────────────────────
## 软锁 30°/500px，穿透 2 个，伤害 100% / 70% / 50%。
const THROW_RANGE := 500.0
const THROW_CONE_DEGREES := 30.0
const THROW_PIERCE := 2
const THROW_SPEED := 520.0
const THROW_DAMAGE_FALLOFF := [1.0, 0.7, 0.5]
const THROW_RANGED_MULTIPLIER := 3.0
const THROW_BOSS_MULTIPLIER := 0.5
## docs/027 §8：玩家火球改为薄荷/青绿，与品红敌弹拉开辨识度。
const THROW_COLOR := Color("#6AE1CC")
const VFX_ENEMY_COLOR := Color("#FB4F83")
const VFX_WARNING_COLOR := Color("#CD3C63")
const MOVE_AERIAL := "mika_aerial"
const MOVE_DASH_SLASH := "mika_dash_slash"
## 蓄力冲击沿用旧数值：普通敌人 30，Boss 减半。
const CHARGE_SHOT_DAMAGE := 30
const CHARGE_SHOT_BOSS_DAMAGE := 15

# ── 震屏与反馈分档（game-feel：只抄思路不引代码）──────────────────
## 震屏参数：起手区间 max_offset 8~16px / decay 1.0~1.5。
const SHAKE_DECAY := 1.2
const SHAKE_MAX_OFFSET := Vector2(14.0, 9.0)
## 一个事件一次调用，震动 + 粒子 + 音效整包发出，全游戏强度成比例。
## 命中停顿不在这里 —— 它由招式的 hitstop_tier 决定（T1/T2）。
const FX_SMALL := {"trauma": 0.14, "particles": 4}
const FX_MEDIUM := {"trauma": 0.40, "particles": 10}
const FX_LARGE := {"trauma": 0.80, "particles": 26}

# ── 连击 → 幸运 → 骰子（任务书 T4，核心机制 / 决策 D6）───────────
## 公式在 scripts/battle_luck.gd；这里只留 HUD 要用的窗口别名。
const COMBO_WINDOW := 2.5

# ── 单位规格 ──────────────────────────────────────────────────────
## 主角：米卡。血量不自动回复，词条可以加上限（docs/022 §2）。
const HERO_SPEC := {
	"key": "mika",
	"name": "米卡",
	"role": "melee",
	"hp": 180,
	"atk": 14,
	"range": 150.0,
	"x": 240.0,
	"y": -16.0,
	"speed": 190.0,
	"cooldown": 0.8,
	"leash": 420.0,
}

## 召唤物：本波助战，弱于主角，只做主角做不到的事（持续至当前波清空，不按固定秒数提前退场）。
const SUMMON_SPECS := {
	"shark": {
		"key": "shark",
		"name": "鲨鲨",
		"role": "melee",
		"hp": 90,
		"atk": 12,
		"range": 140.0,
		"speed": 74.0,
		"cooldown": 1.1,
		"leash": 280.0,
		"scale": 0.55,
		"lifetime": 0.0,
		"is_summon": true,
	},
	"dog": {
		"key": "dog",
		"name": "哈士奇",
		"role": "melee",
		"hp": 70,
		"atk": 10,
		"range": 130.0,
		"speed": 96.0,
		"cooldown": 0.95,
		"leash": 280.0,
		"scale": 0.55,
		"lifetime": 0.0,
		"is_summon": true,
	},
	"cat": {
		"key": "cat",
		"name": "小白猫",
		"role": "healer",
		"hp": 56,
		"atk": 0,
		"heal": 0,
		"range": 0.0,
		"speed": 58.0,
		"cooldown": 2.4,
		"leash": 280.0,
		"scale": 0.55,
		"lifetime": 0.0,
		"is_summon": true,
	},
}

## 召唤物跟班槽位（相对米卡）：左后远带 / 右前近带 / 右后远带。
## 最多三只，靠横向偏移 + 纵深带错开，缩小到 0.55 后不挡米卡视线。
const SUMMON_SLOTS := [
	{"dx": -64.0, "lane_delta": -1},
	{"dx": 64.0, "lane_delta": 1},
	{"dx": 24.0, "lane_delta": -1},
]
## 召唤物牵绳半径：只打米卡周围这个距离内的敌人，打完回到跟班槽位。
const SUMMON_LEASH := 280.0
