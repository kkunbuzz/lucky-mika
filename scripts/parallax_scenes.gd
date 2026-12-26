class_name LuckyParallaxScenes
extends RefCounted
## 视差场景表（docs/024 §4）。
#
# 每套场景 = 三层（远 / 中 / 近）+ 各自的滚动速度 + 前景层里"路面上沿"的
## 高度比例（用来把路面和角色脚线对齐）。
## road_top 是量出来的：前景图里第一个不透明像素的高度比例。

## 前景统一基准：医院关卡的路面层次看起来最稳定。
## 运行时只裁取每张前景图的实际路面部分，再统一铺到同一个屏幕区域，
## 不再让各张图自己的透明留白决定道路长度。
## 2026-12-08：三带后路面收窄；背景层默认不动，中景按屏幕高度比例上移（lift），
## 医院/洞穴背景缩到 97%（zoom）以保留顶部细节。lift/zoom 均按层生效。
const FOREGROUND_REFERENCE_SCENE := "hospital"

const SCENES := {
	"rain_street": {
		"label": "雨夜街",
		"dir": "res://assets/art/backgrounds/parallax_rain_street/",
		"road_top": 0.658,
		"layers": [
			{"file": "background.png", "rate": 0.06},
			{"file": "midground.png", "rate": 0.26, "lift": 0.045},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
	"city": {
		"label": "城市",
		"dir": "res://assets/art/backgrounds/parallax_city/",
		"road_top": 0.750,
		"layers": [
			{"file": "background.png", "rate": 0.06},
			{"file": "midground.png", "rate": 0.26, "lift": 0.030},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
	"hospital": {
		"label": "医院",
		"dir": "res://assets/art/backgrounds/parallax_hospital/",
		"road_top": 0.706,
		"layers": [
			{"file": "background.png", "rate": 0.05, "zoom": 0.97},
			{"file": "midground.png", "rate": 0.22, "lift": 0.050},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
	"clockwork_sky_city": {
		"label": "发条天空城",
		"dir": "res://assets/art/backgrounds/parallax_clockwork_sky_city/",
		"road_top": 0.324,
		"layers": [
			{"file": "background.png", "rate": 0.06},
			{"file": "midground.png", "rate": 0.26, "lift": 0.030},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
	"lilliput": {
		"label": "小人国",
		"dir": "res://assets/art/backgrounds/parallax_lilliput/",
		"road_top": 0.699,
		"layers": [
			{"file": "background.png", "rate": 0.07},
			{"file": "midground.png", "rate": 0.30, "lift": 0.050},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
	"crystal_magic_cave": {
		"label": "水晶魔法洞穴",
		"dir": "res://assets/art/backgrounds/parallax_crystal_magic_cave/",
		"road_top": 0.702,
		"layers": [
			{"file": "background.png", "rate": 0.04, "zoom": 0.97},
			{"file": "midground.png", "rate": 0.20, "lift": 0.040},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
	"mushroom_garden": {
		"label": "蘑菇花园",
		"dir": "res://assets/art/backgrounds/parallax_mushroom_garden/",
		"road_top": 0.641,
		"layers": [
			{"file": "background.png", "rate": 0.06},
			{"file": "midground.png", "rate": 0.27, "lift": 0.050},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
	"gear_factory": {
		"label": "齿轮工厂",
		"dir": "res://assets/art/backgrounds/parallax_gear_factory/",
		"road_top": 0.565,
		"layers": [
			{"file": "background.png", "rate": 0.05},
			{"file": "midground.png", "rate": 0.23, "lift": 0.020},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
	"jiangnan_water_town": {
		"label": "江南水乡",
		"dir": "res://assets/art/backgrounds/parallax_jiangnan_water_town/",
		"road_top": 0.592,
		"layers": [
			{"file": "background.png", "rate": 0.06},
			{"file": "midground.png", "rate": 0.24, "lift": 0.050},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
	"poplar_forest": {
		"label": "胡杨林",
		"dir": "res://assets/art/backgrounds/parallax_poplar_forest/",
		"road_top": 0.677,
		"layers": [
			{"file": "background.png", "rate": 0.07},
			{"file": "midground.png", "rate": 0.28, "lift": 0.050},
			{"file": "foreground.png", "rate": 1.0},
		],
	},
}


static func has(scene_id: String) -> bool:
	return SCENES.has(scene_id)


static func get_scene(scene_id: String) -> Dictionary:
	return SCENES.get(scene_id, SCENES["rain_street"])


static func label_of(scene_id: String) -> String:
	return String(get_scene(scene_id).get("label", scene_id))


static func ids() -> Array:
	return SCENES.keys()
