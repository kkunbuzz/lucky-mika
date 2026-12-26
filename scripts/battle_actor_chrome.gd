class_name BattleActorChrome
extends RefCounted
## 血盾表现：脚下身份条（名字 + 血条）显隐、血量数值与配色、名牌/血条/精灵排版、2.5D 透视缩放。
#
# 不持有节点：name_label / hp_bar / sprite 与全部字段都属于宿主 battle_actor.gd，本类只经 _host 读写。
# 宿主不做强类型，经 _host 取到的值都是 Variant，派生局部量一律显式标类型（不能 :=）。

var _host = null


func initialize(host) -> void:
	_host = host


func apply_chrome() -> void:
	"""
	按格子尺寸摆名牌 / 血条 / 精灵位置。

	精灵在格子里是「脚底对齐格底上方 6px」，所以格底在场景里的 y
	= 精灵中心 y + 格高/2 - 6。名牌与血条都排在脚底之下。
	"""
	var effective_scale: float = _host._visual_scale * float(_host._render_density_scale)
	var cell: float = float(_host._cell_size) * effective_scale
	var sprite_center_y: float = _host.size.y - (cell * 0.5) - 6.0
	_host.sprite.position = Vector2(_host.size.x * 0.5, sprite_center_y)
	_layout_chrome_for_sprite(sprite_center_y, cell)


func _layout_chrome_for_sprite(sprite_center_y: float, cell: float) -> void:
	var foot_y: float = sprite_center_y + cell * 0.5 - 6.0
	if bool(_host._hp_bar_compact):
		_host.name_label.position = Vector2(0, foot_y + 2.0)
		_host.name_label.size = Vector2(_host.size.x, 24)
		# F2 加深阴影后，细血条略下移至 foot_y + 10，避开深色核心区保持清晰。
		_host.hp_bar.position = Vector2(_host.size.x * 0.16, foot_y + 10.0)
		_host.hp_bar.size = Vector2(_host.size.x * 0.68, 5.0)
	else:
		# F.2-1：2x 超采样名牌（scale=0.5）贴合头顶 6~8px，血条收窄居中并置于前景层避免被米卡长发遮挡。
		var cell_top: float = sprite_center_y - cell * 0.5
		var head_y: float = cell_top + cell * 0.368
		var paw_y: float = cell_top + cell * 0.918
		var label_scale_y: float = maxf(0.1, _host.name_label.scale.y)
		var label_scale_x: float = maxf(0.1, _host.name_label.scale.x)
		var visual_h: float = 17.0
		_host.name_label.size = Vector2(_host.size.x / label_scale_x, visual_h / label_scale_y)
		_host.name_label.position = Vector2(0.0, head_y - visual_h - 2.5)
		_host.name_label.z_as_relative = false
		_host.name_label.z_index = 4
		var bar_w: float = 32.0
		_host.hp_bar.position = Vector2((_host.size.x - bar_w) * 0.5, paw_y + 2.0)
		_host.hp_bar.size = Vector2(bar_w, 3.6)
		_host.hp_bar.z_as_relative = false
		_host.hp_bar.z_index = 4


func layout_nodes() -> void:
	if _host.sprite == null:
		return
	apply_chrome()
	_host._base_sprite_x = _host.sprite.position.x


## 名字和血条作为一个整体显隐。普通杂兵默认隐藏，避免每只敌人都挂两块 UI。
func set_identity_chrome_visible(value: bool) -> void:
	_host._identity_visible = value
	if _host.name_label != null:
		_host.name_label.visible = value
	if _host.hp_bar != null:
		_host.hp_bar.visible = value


func set_hp(current: int, maximum: int) -> void:
	# 数值更新不能顺手把血条重新显示出来；显隐只归身份条控制器管。
	if _host.hp_bar == null:
		return
	var should_show: bool = (bool(_host._identity_visible) or bool(_host._hp_bar_forced_visible)) and maximum > 0
	_host.hp_bar.visible = should_show
	_host.hp_bar.max_value = maxi(1, maximum)
	_host.hp_bar.value = clampi(current, 0, maximum)
	var fill: StyleBoxFlat = _host.hp_bar.get_theme_stylebox("fill")
	if fill != null:
		var ratio: float = clampf(float(current) / float(maxi(1, maximum)), 0.0, 1.0)
		if bool(_host._hp_bar_compact):
			if bool(_host._is_enemy):
				# 满血中性暖白/琥珀，血量越低越偏红，避免满血像残血。
				if ratio >= 0.5:
					var t: float = (ratio - 0.5) * 2.0
					fill.bg_color = Color(0.86, 0.64, 0.34, 0.94).lerp(Color(0.92, 0.86, 0.68, 0.94), t)
				else:
					var t: float = ratio * 2.0
					fill.bg_color = Color(0.80, 0.25, 0.24, 0.96).lerp(Color(0.86, 0.64, 0.34, 0.94), t)
			else:
				# 米卡受击细血条：提亮为清新薄荷绿→暖金→珊瑚红，配深色描边在路面清晰可读。
				if ratio >= 0.45:
					var t: float = (ratio - 0.45) / 0.55
					fill.bg_color = Color(0.94, 0.78, 0.34, 0.98).lerp(Color(0.36, 0.90, 0.64, 0.98), t)
				else:
					var t: float = ratio / 0.45
					fill.bg_color = Color(0.95, 0.34, 0.44, 0.98).lerp(Color(0.94, 0.78, 0.34, 0.98), t)
		else:
			fill.bg_color = Color(0.90, 0.36, 0.40).lerp(Color(0.36, 0.84, 0.58), ratio)


## 2.5D 透视缩放：越靠近镜头画得越大（docs/023 §2）。
## anchor_feet=true 时，缩放围绕脚点而不是精灵中心；家中放大米卡时脚不会往下陷。
func set_perspective_scale(factor: float, anchor_feet: bool = false) -> void:
	if _host.sprite == null:
		return
	var visual: float = _host._base_visual_scale * float(_host._render_density_scale) * factor
	_host.sprite.scale = Vector2(visual, visual)
	if anchor_feet:
		var foot_target: float = _host.size.y - 12.0
		var foot_offset: float = (_host._cell_size * 0.5 - 6.0) * visual
		_host.sprite.position.y = foot_target - foot_offset
	if not bool(_host._hp_bar_compact):
		var scaled_cell: float = float(_host._cell_size) * visual
		_layout_chrome_for_sprite(_host.sprite.position.y, scaled_cell)
