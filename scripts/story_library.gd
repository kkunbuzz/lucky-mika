class_name StoryLibrary
extends RefCounted

const IMAGE_DIR := "res://assets/art/story/"

const LEVEL_TITLES := {
	1: "雨夜新京",
	2: "童话",
	3: "蘑菇",
	4: "bug还是小虫？",
	5: "边境",
	6: "钢铁·年轮",
	7: "江南",
	8: "胡杨林后",
	9: "童年",
	10: "伏特克斯城！",
}

const LEVEL_IMAGES := {
	1: IMAGE_DIR + "level_01_rain_neon.png",
	2: IMAGE_DIR + "level_02_crystal_fairytale.png",
	3: IMAGE_DIR + "level_03_paper_mushroom.png",
	4: IMAGE_DIR + "level_04_blue_spore_starry.png",
	5: IMAGE_DIR + "level_05_floating_castle.png",
	6: IMAGE_DIR + "level_06_steel_growth_rings.png",
	7: IMAGE_DIR + "level_07_ink_jiangnan.png",
	8: IMAGE_DIR + "level_08_ukiyoe_desert.png",
	9: IMAGE_DIR + "level_09_y2k_childhood_manor.png",
	10: IMAGE_DIR + "level_10_voltkes_retro_city.png",
}


static func story_id_for_level(level_index: int) -> String:
	return "before_%d" % clampi(level_index, 1, 10)


static func level_title(level_index: int) -> String:
	return String(LEVEL_TITLES.get(clampi(level_index, 1, 10), "未知关卡"))


static func image_path_for_level(level_index: int) -> String:
	return String(LEVEL_IMAGES.get(clampi(level_index, 1, 10), ""))


static func pages_for(story_id: String) -> Array[StoryPage]:
	match story_id:
		"before_1":
			return [_page(
				"米卡很幸运，但米卡不快乐",
				"第 1 关前 · 新京城",
				"2079年，处暑，新京城总在下雨，雨把霓虹泡得发软，像一场迟迟不肯醒的梦。米卡，我，很幸运成为梦境设备维修师，这是非常高薪的工作。但从此，我就很少做自己的梦了。梦境设备“伏特克斯”：能让整座城市在夜里安然入睡，把快乐打包送到枕边；我修过新京城几乎每一台梦境设备，唯独自己的那一台，一直蒙着薄薄的灰。我是整个城市里唯一不快乐的人。",
				"任性推掉所有工单。雨声把街道敲成一曲没写完的歌。米卡把那副旧电极贴在自己额头上，像一个迟到的病人终于决定试试药。床前霓虹落水洼里碎成一片，她终于闭上眼。心想：至少今晚，应该轮到我快乐一次。",
				"雨浸霓虹碎，灯昏夜未央。\n修遍城中梦，独欠我一窗。",
				"手帐 · 第二页",
				image_path_for_level(1),
			)]
		"before_2":
			return [_page(
				"童话",
				"第 2 关前 · 水晶洞穴",
				"新京城每晚 22:00 准时熄灯，伏特克斯把全城人的快乐装进统一大小的盒子里。可睡前翻开的童话《水晶洞穴》一字不差地浮在眼前，我在梦里清醒得厉害。刚打了那么多bug机器人，按理说该主动断电、申报维修。",
				"可她太累了，只想要一点快乐。反正故障机器人都打完了，设备也没有报错。米卡合上手帐，只盼着今晚能好好睡上一场。",
				"枕畔明知梦已旧，圆愿童话睡一场。",
				"手帐 · 第二页",
				image_path_for_level(2),
			)]
		"before_3":
			return [_page(
				"蘑菇",
				"第 3 关前 · 蘑菇花园",
				"坏了。我盯着那些在水晶洞钻出来的机器人，脑子里只剩一串问号——这明明是个噩梦，它们怎么会出现在童话里？按住太阳穴，先强迫自己别慌，看看维修师手帐：梦里的额外区域“系统设置界面”一直开放。那是一个蘑菇花园。",
				"她得去那儿，吃一点睡眠蘑菇。米卡拨开比人还高的菌柄，像拨开一场荒诞的雨。修了那么多设备，没想到有一天要修自己的梦。",
				"菌伞遮幽径，灯红照轻尘。\n欲修荒唐梦，先做采菇人。",
				"手帐 · 第二页",
				image_path_for_level(3),
			)]
		"before_4":
			return [_page(
				"bug还是小虫？",
				"第 4 关前 · 小人国抽屉",
				"好不容易咽下最后一口睡眠蘑菇，咕嘟。睡意没等来，整间屋子却像被按了缩小键一样陡然拔高。书桌变成悬崖，倒下的台灯像塔楼，那些打转的 bug 机器人竟成了抽屉缝里爬出来的机械小虫。“坏了，这些小虫怎么赶不完？”",
				"米卡顺着蘑菇园尽头的木梯滑进小人国，鞋尖碰响地上散落的黄铜发条与齿轮。八条腿的阴影在微缩书脊后一闪而过，整座桌面在 22:00 的滴答声里亮起微光。",
				"身落微尘境，齿轮响四邻。\n发条催夜深，谁作画中人。",
				"手帐 · 第二页",
				image_path_for_level(4),
			)]
		"before_5":
			return [_page(
				"边境",
				"第 5 关前 · 旧代码边境城",
				"都怪我平时没认真看手帐。翻到最后一页，才看见一行褪色的铅笔字：旧代码边境城，备用入口。嗯……好像是有这么一座边境城。先去碰碰运气吧，希望今晚幸运还站在我这边。",
				"米卡揉了揉薄荷猫耳帽，远处传来木头摩擦的声音。发条天空城立在梦的边缘，路灯一盏亮一盏灭，像古人写到一半就睡着的句子。她推开门，风从很远的旧系统里吹来，带着一点潮湿的运气。",
				"一木封边城，残灯照夜行。\n幸运如微雨，且向此中倾。",
				"未知手稿",
				image_path_for_level(5),
			)]
		"before_6":
			return [_page(
				"钢铁·年轮",
				"第 6 关前 · 蒸气齿轮工厂",
				"我怀疑不是代码问题，是底层硬件太老了，我得去蒸气齿轮工厂看看。昨天在医院地下检修轨的尽头，竟看见一节早已停运的老式供电车厢，灰漆铁皮擦得干干净净，车窗里还挂着褪色的旧站牌。究竟是谁还在替它擦灰呀。",
				"米卡蹲在蒸气齿轮工厂外，看铁皮墙上一圈圈锈痕，时间把年轮焊进钢铁。蒸汽从阀门里一阵阵吐出来，旧得很有耐心。她想起那节停运的检修车厢，忽然觉得这座伏特克斯城也许不是坏了，只是太老，老到还在替谁记着从前。",
				"铁锈生年轮，蒸汽绕。\n锈迹斑斑断肠老，不肯负黄昏。",
				"未知手稿",
				image_path_for_level(6),
			)]
		"before_7":
			return [_page(
				"江南",
				"第 7 关前 · 雾中水乡",
				"我怎么捡到一本和我手里长得一模一样的手帐？只是过去页码翻不开，最新一页却写着刚刚发生的事：“米卡拨开比人还高的菌柄，像拨开一场荒诞的雨。”“米卡揉了揉薄荷猫耳帽。”还写了诗？看封面，这好像是系统的报错日志吧。难道这里还有其他人？这么有诗意，我猜这个人住在江南。",
				"米卡打开手帐，导航去了江南梦境区。水巷从雾里慢慢浮出来，白墙黛瓦，乌篷船泊在桥下，米卡想到写下“月落乌啼霜满天”的诗人张继。张继来到江南，是孤独的。她沿青石板往前走，觉得这地方太安静了，安静得像一页被人反复誊抄过的发黄信纸。",
				"手帐藏新墨，水乡草木青。\n不知执笔者，何处写流年。",
				"系统报错手帐",
				image_path_for_level(7),
			)]
		"before_8":
			return [_page(
				"胡杨林后，大漠孤烟直",
				"第 8 关前 · 大漠落日",
				"我捡到的那本手帐，字又更新了：“米卡打开手帐，导航去了江南梦境区。”什么！这个旧系统到底怎么回事，连我做了什么都要记？也知道我在想什么。而且越靠近胡杨林，bug机器人越来越多。那里一定有问题。",
				"她抬头看了很久的天，光线并不刺眼。米卡一边写自己的手帐，一边试着在系统报错手帐上添字。两本手帐并排放着，一本的字迹是她自己的，另一本的字迹却像从很远的机器里飘出来。胡杨林后，大漠孤烟直，落日圆得过分，仿佛在看一张初学画的小朋友画的水彩。米卡想到了日本浮世绘中天照大神背景图，也有那样一轮滚圆的太阳。",
				"两册同翻夜，荒原火独明。\n孤烟直上处，谁在记我行。",
				"系统报错手帐",
				image_path_for_level(8),
			)]
		"before_9":
			return [_page(
				"童年",
				"第 9 关前 · 封死的过去页",
				"幸运！幸好我的手帐是维修师手帐，翻了十遍说明书，我终于能打开系统报错手帐上那些封死的过去页码了。不过我很好奇第一页写着：“童年”，下面压着一行小字地址。笔迹很轻，生怕吵醒谁。我得去看看。导航亮起来，终点是一栋好大的房子，大得不像住人的，倒像装梦的。",
				"雨落在阿卡汉姆的旧墙上，墙皮一层层剥落，露出底下更旧的墙。她站在那栋大房子前，忽然有点不敢推门——过去的时光，修得好吗？",
				"书页藏几年？门深雨打墙。\n欲修当日梦，先怯旧时光。",
				"99 号的手帐 · 第 1 页",
				image_path_for_level(9),
			)]
		"before_10":
			return [_page(
				"伏特克斯城！",
				"第 10 关前 · 099 陪护室",
				"阿卡汉姆长廊尽头那扇门虚掩着，旧手帐的墨迹就断在这里。我终于明白那些反复出现的水晶洞、唐诗和落日并不是故障——有人把全城的梦境拼成了一本童话，只为让所有人在夜里准时入眠。",
				"成百上千根暗红脉冲线从门缝涌向雨夜街心，整座伏特克斯城的灯火正同步呼吸。米卡合上手帐迎着雨走去：不管等在街角的是谁，今夜这最后一页，总得由她亲自翻开。",
				"孤影立长廊，幸福在哪厢？\n城深藏，心空茫，雨净似无伤。",
				"99 号的手帐",
				image_path_for_level(10),
			)]
	return []


static func _page(page_title: String, page_kicker: String,
		page_mika_body: String, page_system_body: String,
		page_system_poem: String, page_system_label: String,
		page_image: String) -> StoryPage:
	var page := StoryPage.new()
	page.title = page_title
	page.kicker = page_kicker
	page.mika_body = page_mika_body
	page.system_body = page_system_body
	page.system_poem = page_system_poem
	page.system_label = page_system_label
	page.system_style = _style_for_label(page_system_label)
	page.image_path = page_image
	return page


static func _style_for_label(label: String) -> String:
	if label.begins_with("99 号"):
		return "revealed"
	if label == "系统报错手帐":
		return "system"
	if label == "未知手稿":
		return "unknown"
	return "journal"
