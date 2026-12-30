extends ColorRect

signal closed
const Options := preload("res://factory/display_options.gd")
const Style := preload("res://factory/interface_finish.gd")
const Night := preload("res://factory/night_ui.gd")
const Portrait := preload("res://factory/art/title_character.png")
const Labels := ["黑丝连体衣","白丝连体衣","肉丝连体衣"]
const Swatches := [Color("#302c3e"),Color("#fff8fb"),Color("#efbca0")]
var choices: Array[Button] = []
var preview := Sprite2D.new()
var notice := Label.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("#090e22d9")
	theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"),22)
	var panel := Panel.new()
	preload("res://factory/modal_fit.gd").center(self,panel,Vector2(810,670))
	panel.add_theme_stylebox_override("panel",Style.box(Color("#171b35"),Night.Rim,0,0,16))
	panel.clip_contents = true
	panel.draw.connect(func():
		Night.wash(panel,Rect2(2,2,411,666),Color("#52467e"),Color("#212745"))
		Night.orbit(panel,Vector2(211,321),182,Night.Gold)
		Night.line(panel,Vector2(450,132),Vector2(765,132))
	)
	preview.texture = Portrait
	preview.scale = Vector2.ONE * (634.0 / Portrait.get_height())
	preview.position = Vector2(210,335)
	preview.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	preview.material = ShaderMaterial.new()
	preview.material.shader = preload("res://factory/title_character.gdshader")
	panel.add_child(preview)
	var title := Style.label("衣柜",36,Night.Gold,true)
	title.position = Vector2(450,60)
	panel.add_child(title)
	for i in Labels.size():
		var option := Button.new()
		option.position = Vector2(450,169+i*94)
		option.size = Vector2(312,72)
		option.text = Labels[i]
		option.toggle_mode = true
		option.draw.connect(func():
			option.draw_circle(Vector2(36,36),14,Night.Gold,true,-1,true)
			option.draw_circle(Vector2(36,36),12,Swatches[i],true,-1,true)
			if option.button_pressed: Style.spark(option,Vector2(275,36),11,Night.Gold)
		)
		option.pressed.connect(_select.bind(i))
		Night.action(option)
		panel.add_child(option)
		choices.append(option)
	notice.position = Vector2(450,461)
	panel.add_child(notice)
	var back := Button.new()
	back.position = Vector2(450,538)
	back.size = Vector2(312,66)
	back.text = "返回"
	Night.action(back,true)
	back.pressed.connect(_close)
	panel.add_child(back)
	_refresh()
	choices[Options.fabric_style].grab_focus()
	Style.reveal(panel)

func _select(index: int) -> void:
	var saved := Options.store_option("portrait","pearl",Options.FABRIC_VALUES[index])
	notice.text = "" if saved else "衣装选择尚未保存"
	_refresh()

func _refresh() -> void:
	preview.material.set_shader_parameter("outfit",Options.fabric(Portrait.resource_path))
	for i in choices.size():
		choices[i].set_pressed_no_signal(i == Options.fabric_style)
		choices[i].queue_redraw()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	closed.emit()
	queue_free()
