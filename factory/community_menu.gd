extends ColorRect

signal closed

const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Options := preload("res://factory/display_options.gd")
const Device := preload("res://factory/input_device.gd")
const Water := Color("#86dcff")
const Paw := Color("#e5b6f6")
var notice := Style.label("",18,Night.Gold)
var choices := {}

func _ready() -> void:
	name = "CommunityMenu"
	color = Color("#060a1cde")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"),21)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	Night.frame(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Style.label("社区模组",34,Night.Gold,true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(notice)
	var back := Button.new()
	back.text = "返回"
	back.name = "Back"
	back.custom_minimum_size = Vector2(120,52)
	Night.action(back)
	Device.bind_menu_accept(back)
	header.add_child(back)
	back.pressed.connect(_close)
	_section(column,"imbalance_fx","屏幕水痕","@JunnyHUI",Water,
		"快感达到上限时，水花随语音溅起，沿屏幕滑落。\n简化模式保留水痕，减少水珠和画面晃动。",
		["关闭","简化","完整"],Options.imbalance_fx)
	_section(column,"k9","K9 收押","@xinghuozhong",Paw,
		"新增前后爪套、尾巴和爬行动作。警戒越高，配发的装备越强。\n启用后，在「特别收押条例」的「收押规格」里选择 K9 档位。",
		["关闭","启用"],int(Options.k9_enabled))
	_section(column,"shock_collar","电击项圈","@Mitki-code",Color("#ffd27d"),
		"警戒达到 40 后可能配发，90 起收押时必配。可选条例「挣扎检测」。\n关闭后停止配发，存档中已有的项圈仍会生效。",
		["关闭","启用"],int(Options.shock_collar_enabled))
	if preload("res://factory/build_mode.gd").allows_tools():
		_section(column,"moonlight","月光工坊","@cjw28166 · @Annywer",Night.Gold,
			"重启后按 F10 管理本地模组，或连接模组市场。\n模组会在电脑上运行代码，请只安装你信任的模组。",
			["关闭","启用"],int(Options.moonlight_enabled))
	choices.imbalance_fx.get_pressed_button().grab_focus()
	Style.reveal(panel)

func _section(column: Control, key: String, title: String, author: String, tint: Color, description: String, levels: Array, current: int) -> void:
	var card := Panel.new()
	card.custom_minimum_size = Vector2(958,176)
	card.add_theme_stylebox_override("panel",Style.box(Color("#19223c"),Night.Rim,0,0,9))
	column.add_child(card)
	card.draw.connect(func():
		Night.wash(card,Rect2(2,2,300,172),Color(tint,.09),Color(tint,0))
		_emblem(card,Vector2(70,84),tint,key)
	)
	var heading := Style.label(title,27,tint,true)
	heading.position = Vector2(140,21)
	card.add_child(heading)
	var credit := Style.label(author,20,Style.Quiet)
	credit.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	credit.position = Vector2(155+heading.get_minimum_size().x,29)
	card.add_child(credit)
	var detail := Style.label(description,21,Style.Paper)
	detail.position = Vector2(140,82)
	detail.add_theme_constant_override("line_spacing",9)
	card.add_child(detail)
	var group := ButtonGroup.new()
	choices[key] = group
	for i in levels.size():
		var button := Button.new()
		button.name = key + str(i)
		button.text = levels[i]
		button.accessibility_name = tr(title) + " · " + tr(levels[i])
		button.position = Vector2(941-109*(levels.size()-i),17)
		button.size = Vector2(101,55)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = i == current
		Night.action(button)
		Device.bind_menu_accept(button)
		button.add_theme_stylebox_override("pressed",Style.box(tint,tint,8,5,6))
		button.add_theme_stylebox_override("hover_pressed",Style.box(tint.lightened(.12),tint,8,5,6))
		button.add_theme_color_override("font_pressed_color",Night.Ink)
		button.add_theme_color_override("font_hover_pressed_color",Night.Ink)
		button.pressed.connect(func():
			if Options.store_option("community",key,i):
				notice.text = "重启后生效" if key == "moonlight" else ""
			else:
				notice.text = "设置未保存" if key == "moonlight" else "设置仅本次生效　"
		)
		card.add_child(button)

func _emblem(c: Control, p: Vector2, tint: Color, key: String) -> void:
	Night.orbit(c,p,43,tint)
	if key == "shock_collar":
		c.draw_texture_rect(preload("res://factory/art/commands/shock_collar.svg"),Rect2(p-Vector2(31,31),Vector2(62,62)),false)
	elif key == "moonlight":
		c.draw_circle(p,25,tint,true,-1,true)
		c.draw_circle(p+Vector2(10,-8),22,Color("#222a40"),true,-1,true)
		Style.spark(c,p+Vector2(14,-9),10,tint)
	elif key == "k9":
		for v in [Vector2(-19,-5),Vector2(-7,-15),Vector2(7,-15),Vector2(19,-5)]:
			c.draw_circle(p+v,5.8,tint,true,-1,true)
		for v in [Vector2(-8,12),Vector2(8,12),Vector2(0,5)]:
			c.draw_circle(p+v,10,tint,true,-1,true)
	else:
		var edge := PackedVector2Array()
		for i in 64:
			var a := i*TAU/64.0
			edge.append(p+Vector2(sin(a)*(15-9*cos(a)),-24*cos(a)))
		c.draw_colored_polygon(edge,tint)
		c.draw_arc(p+Vector2(0,7),11,.8,2.96,20,Night.Ink,3,true)
		Style.spark(c,p+Vector2(18,-16),7,tint)

func _input(event: InputEvent) -> void:
	var right: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	var cancel: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and event.pressed
	if right or cancel or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	hide()
	closed.emit()
	queue_free()
