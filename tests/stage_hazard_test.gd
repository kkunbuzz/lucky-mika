extends SceneTree
## 关卡轻量 2.5D 地面微机制专项测试：
## 1. 默认白盒隔离（未开启时 0 物件，不干扰既有纯数值测试）
## 2. 雨水滑步水洼（米卡翻滚增距减冷却、敌人滑退距离放大 ×1.35）
## 3. 共鸣晶簇（2 击碎裂造成棱镜溅射 + 给米卡套 8 点折射短盾；击退敌人撞击即碎）
## 4. 弹性孢子伞垫（踩垫出招弹起周围杂兵并打开米卡 1.25s 空连追击窗口）
## 5. 间歇蒸汽格栅（idle -> warn -> erupt：对敌人破盾顶飞，对米卡 0 扣血轻托）
## 6. 第 9 关医院与第 10 关决战严格保持纯净 0 机关

const BattleType = preload("res://scripts/realtime_battle.gd")
const PropType = preload("res://scripts/battle_stage_prop.gd")

const FRAME := 1.0 / 60.0

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var battle := BattleType.new()
	root.add_child(battle)
	battle.size = Vector2(1280.0, 720.0)
	battle.set_process(false)
	await process_frame

	# 1. 默认关闭保护
	_check(battle.stage_props().is_empty(), "默认未开启时场上 0 个地面微物件，零干扰旧单测")

	battle.set_stage_hazards_enabled(true)
	battle.block_wave_clear = true

	# 2. 雨夜街水洼：米卡翻滚增距减冷却 + 敌人滑退放大
	battle.set_scene("rain_street")
	battle.set_level(1)
	_clear_enemies(battle)
	_check(battle.stage_props().size() == 2 and battle.stage_props()[0].kind == PropType.KIND_PUDDLE,
		"雨夜街生成 2 处贴地雨水滑步水洼")
	var puddle: PropType = battle.stage_props()[0]
	var hero = battle.main_hero()
	hero.position = puddle.position + Vector2(-12.0, 0.0)
	hero._dash_cooldown = 0.0
	_check(hero.dash(Vector2.RIGHT), "米卡在水洼旁起手翻滚")
	var cd_before: float = hero._dash_cooldown
	var time_before: float = hero._dash_time
	battle._stage_hazards.tick(FRAME)
	_check(hero._dash_time > time_before + 0.04, "翻滚滑过水洼延长滑行时间")
	_check(hero._dash_cooldown < cd_before - 0.20, "翻滚滑过水洼返还 0.25s 翻滚冷却")

	var worker = battle._unit_factory.spawn_extra_enemy({"key": "enemy_worker"}, puddle.position)
	worker.knockback_vel = Vector2(120.0, 0.0)
	battle._stage_hazards.tick(FRAME)
	_check(worker.knockback_vel.x > 155.0, "敌人被击退滑过水洼时滑退速度放大 ×1.35")

	# 3. 水晶魔法洞穴：2 击碎裂溅射 + 给米卡套 8 点折射护盾
	battle.set_scene("crystal_magic_cave")
	battle.set_level(2)
	_clear_enemies(battle)
	_check(battle.stage_props().size() == 2 and battle.stage_props()[0].kind == PropType.KIND_CRYSTAL,
		"水晶洞穴生成 2 簇可碎共鸣晶簇")
	var crystal: PropType = battle.stage_props()[0]
	hero = battle.main_hero()
	hero.shield = 0
	var nearby = battle._unit_factory.spawn_extra_enemy({"key": "enemy_worker"}, crystal.position + Vector2(64.0, 0.0))
	var hp_before: int = nearby.hp
	# 让被击退的敌人撞向第二簇水晶验证一键撞碎，第一簇验证 2 击近战打碎
	hero.position = crystal.position + Vector2(-42.0, 0.0)
	hero._set_facing(true)
	hero.attack_state = "active"
	battle._stage_hazards.tick(FRAME)
	_check(crystal.hp == 1 and not crystal.is_broken, "第 1 击打裂共鸣晶簇但未碎")
	crystal.hit_cooldown = 0.0
	battle._stage_hazards.tick(FRAME)
	hero.attack_state = ""
	_check(crystal.is_broken, "第 2 击彻底打碎共鸣晶簇")
	_check(nearby.hp <= hp_before - 14, "晶簇碎裂对邻近敌人造成 14 点棱镜溅射伤害")
	_check(hero.shield >= 8, "晶簇碎裂为米卡套上 8 点折射短护盾")

	var crystal2: PropType = battle.stage_props()[1]
	nearby.position = crystal2.position
	nearby.knockback_vel = Vector2(140.0, 0.0)
	battle._stage_hazards.tick(FRAME)
	_check(crystal2.is_broken, "把敌人击退撞上共鸣晶簇可直接撞碎")
	_check(crystal2._current_visual_state() == "erupt", "晶簇碎裂瞬间先切入 4 帧 erupt 炸裂动画")
	crystal2.tick_prop(0.50)
	_check(crystal2._current_visual_state() == "broken", "炸裂动画结束后晶簇落定为 broken 残晶态")

	# 3b. 同带火球（胸口高度 y-88）、重击与蓄力冲击均可一击引爆共鸣晶簇
	battle.set_level(2)
	_clear_enemies(battle)
	hero = battle.main_hero()
	var fb_crystal: PropType = battle.stage_props()[0]
	var charge_crystal: PropType = battle.stage_props()[1]
	hero.position = fb_crystal.position + Vector2(-140.0, 0.0)
	hero._set_facing(true)
	battle._projectiles.spawn_player_throw(hero.position + Vector2(56.0, -88.0), [], Vector2.RIGHT, hero)
	for _step in range(30):
		battle._projectiles.tick(FRAME)
		battle._stage_hazards.tick(FRAME)
		if fb_crystal.is_broken:
			break
	_check(fb_crystal.is_broken, "同带胸口高度（y-88）发射的米卡火球可精准引爆共鸣晶簇")
	_check(not charge_crystal.is_broken, "未命中的另一带晶簇不受跨带火球误伤")
	battle._hero_events.on_hero_charge_fired(hero)
	_check(charge_crystal.is_broken, "米卡释放蓄力冲击（R）可与场上晶簇共鸣并引爆")

	# 3c. 重击（mika_heavy）可一击直接打爆晶簇，且入关轻提示可见
	battle.set_level(2)
	_clear_enemies(battle)
	hero = battle.main_hero()
	var heavy_crystal: PropType = battle.stage_props()[0]
	hero.position = heavy_crystal.position + Vector2(-95.0, 0.0)
	hero._set_facing(true)
	hero._attack_move = hero._heavy_move
	hero.attack_state = "active"
	battle._stage_hazards.tick(FRAME)
	hero.attack_state = ""
	hero._attack_move = null
	_check(heavy_crystal.is_broken, "重击挥击凭借真实 attack_rect 射程可直接一击打碎晶簇")
	_check(battle._hud._pickup_toast_wrapper.visible, "进入晶簇关卡及触发机关时弹出右上轻提示")

	# 4. 蘑菇花园：弹性孢子伞垫挑空杂兵并打开米卡空连窗口（含带怪走上与跳落弹起）
	battle.set_scene("mushroom_garden")
	battle.set_level(3)
	_clear_enemies(battle)
	_check(battle.stage_props().size() == 2 and battle.stage_props()[0].kind == PropType.KIND_SPORE_PAD,
		"蘑菇花园生成 2 处弹性孢子伞垫")
	var pad: PropType = battle.stage_props()[0]
	hero = battle.main_hero()
	hero.position = pad.position
	hero._launch_air_followup_timer = 0.0
	var shroom_foe = battle._unit_factory.spawn_extra_enemy({"key": "enemy_scout"}, pad.position + Vector2(52.0, 0.0))
	hero.attack_state = "active"
	battle._stage_hazards.tick(FRAME)
	hero.attack_state = ""
	_check(shroom_foe._air_velocity >= 450.0, "踩上弹性孢子垫出招将周围杂兵弹起挑空")
	_check(hero._launch_air_followup_timer >= 1.2, "孢子垫挑空同步打开米卡按 J 自动空连 A5 窗口")

	var pad2: PropType = battle.stage_props()[1]
	_clear_enemies(battle)
	hero.position = pad2.position
	hero.jump_height = 24.0
	hero._jump_velocity = 0.0
	battle._stage_hazards.tick(FRAME)
	hero.jump_height = 0.0
	battle._stage_hazards.tick(FRAME)
	_check(hero._jump_velocity >= 500.0, "米卡从空中落上空蘑菇伞垫直接触发弹性起跳")

	# 4b. 第 4 关小人国发条弹簧板：敌人主动踏上即被高速横飞弹射
	battle.set_scene("lilliput")
	battle.set_level(4)
	_clear_enemies(battle)
	var spring_pad: PropType = battle.stage_props()[0]
	hero = battle.main_hero()
	hero.position = spring_pad.position + Vector2(-180.0, 0.0)
	var walker = battle._unit_factory.spawn_extra_enemy({"key": "enemy_worker"}, spring_pad.position)
	walker.knockback_vel = Vector2.ZERO
	battle._stage_hazards.tick(FRAME)
	_check(walker.knockback_vel.x >= 400.0, "敌人直接踏上发条弹簧板即被高速弹飞形成多米诺")

	# 5. 齿轮工厂：间歇蒸汽格栅对敌人破盾顶飞、对米卡 0 伤害
	battle.set_scene("gear_factory")
	battle.set_level(6)
	_clear_enemies(battle)
	_check(battle.stage_props().size() == 2 and battle.stage_props()[0].kind == PropType.KIND_STEAM_GRATE,
		"齿轮工厂生成 2 处间歇蒸汽格栅")
	var grate: PropType = battle.stage_props()[0]
	hero = battle.main_hero()
	hero.position = grate.position
	var hero_hp_before: int = hero.hp
	var guard = battle._unit_factory.spawn_extra_enemy({"key": "enemy_guard"}, grate.position + Vector2(24.0, 0.0))
	var guard_hp_before: int = guard.hp
	# 推进格栅状态机从 idle -> warn -> erupt
	grate.steam_state = PropType.STEAM_WARN
	grate.steam_timer = 0.02
	battle._stage_hazards.tick(0.05)
	_check(grate.steam_state == PropType.STEAM_ERUPT, "蒸汽格栅预警结束后切入喷发态")
	_check(hero.hp == hero_hp_before, "蒸汽格栅对米卡严格 0 扣血")
	_check(hero._jump_velocity > 0.0, "蒸汽格栅轻柔托起贴地米卡提示走位")
	_check(guard.hp < guard_hp_before and guard.guard_broken_timer > 0.0 and guard._air_velocity > 0.0,
		"蒸汽格栅对守卫 41 号造成伤害、高挑空并直接冲破正面减伤护甲")

	# 6. 第 9 关医院与第 10 关决战保持纯净零机关
	battle.set_scene("hospital")
	battle.set_level(9)
	_check(battle.stage_props().is_empty(), "第 9 关阿卡汉姆医院保持纯净零地面机关")
	battle.set_scene("city")
	battle.set_level(10)
	_check(battle.stage_props().is_empty(), "第 10 关 99 号决战保持纯净零地面机关")

	battle.queue_free()
	await process_frame
	print("TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _clear_enemies(battle) -> void:
	for e in battle.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	battle.enemies.clear()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: %s" % label)
