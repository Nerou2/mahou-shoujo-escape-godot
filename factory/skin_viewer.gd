extends ColorRect

const Night := preload("res://factory/night_ui.gd")
var art := TextureRect.new()
var zoom := 1.0
var pan := Vector2.ZERO
var dragging := false
var previous: Control
var reset: Button

func present(host: Control, tex: Texture2D) -> void:
	if host.has_node("SkinViewer"):
		free()
		return
	name = "SkinViewer"
	art.texture = tex
	host.add_child(self)

func _ready() -> void:
	color = Color("#090d20fa")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	previous = get_viewport().gui_get_focus_owner()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture_filter = TEXTURE_FILTER_NEAREST if art.texture is AtlasTexture else TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(art)
	var bar := VBoxContainer.new()
	add_child(bar)
	bar.set_anchors_preset(PRESET_TOP_RIGHT)
	bar.grow_horizontal = GROW_DIRECTION_BEGIN
	bar.offset_left = -112
	bar.offset_right = -24
	bar.offset_top = 25
	bar.add_theme_constant_override("separation",10)
	for label in ["关闭","＋","100%","－"]:
		var b := Button.new()
		b.text = label
		b.custom_minimum_size = Vector2(84,52)
		b.add_theme_font_size_override("font_size",18)
		Night.action(b,false,4)
		bar.add_child(b)
		match label:
			"关闭":
				b.pressed.connect(_close)
				b.grab_focus()
			"100%":
				reset = b
				b.pressed.connect(_scale.bind(1.0))
			_: b.pressed.connect(func(): _scale(zoom*(1.35 if label=="＋" else 1.0/1.35)))
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	var ratio := (size-Vector2(24,24))/art.texture.get_size()
	art.size = art.texture.get_size()*minf(ratio.x,ratio.y)*zoom
	var limit := ((art.size-size)*.5).max(Vector2.ZERO)
	pan = pan.clamp(-limit,limit)
	art.position = (size-art.size)*.5 + pan
	reset.text = "%d%%" % roundi(100*zoom)

func _scale(target: float, focus := Vector2.ZERO) -> void:
	var value := clampf(target,1,4)
	pan = focus+(pan-focus)*(value/zoom)
	zoom = value
	_layout()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			if event.double_click and event.pressed: _scale(2 if zoom==1 else 1,event.position-size*.5)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_scale(zoom*(1.2 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.2),event.position-size*.5)
	elif event is InputEventMouseMotion and dragging:
		pan += event.relative
		_layout()
	elif event is InputEventScreenDrag:
		pan += event.relative
		_layout()
	elif event is InputEventMagnifyGesture:
		_scale(zoom*event.factor,event.position-size*.5)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	if is_instance_valid(previous) and previous.is_visible_in_tree(): previous.grab_focus()
	queue_free()
