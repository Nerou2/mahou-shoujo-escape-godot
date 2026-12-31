extends PanelContainer

const Style := preload("res://factory/interface_finish.gd")
const Device := preload("res://factory/input_device.gd")
const HoverDelay := .2
const Width := 352.0

var device: Device
var source: Button
var action_strip: Control
var icon := TextureRect.new()
var heading := Style.label("", 21, Style.Gold, true)
var tag := Style.label("", 15, Style.Highlight)
var effect := Style.label("", 16)
var facts := Style.label("", 15, Style.Mint)
var reason := Style.label("", 15, Color("#ffab92"))
var _describe: Callable
var _delay := 0.0

func _ready() -> void:
	top_level = true
	z_index = 100
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := Style.box(Color("#10192afa"), Color("#65769c"), 14, 11, 7)
	skin.shadow_size = 7
	skin.shadow_color = Color("#07091588")
	add_theme_stylebox_override("panel", skin)
	custom_minimum_size.x = Width
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 9)
	column.add_child(header)
	icon.custom_minimum_size = Vector2(32,32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.custom_minimum_size.x = 112
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for node: Control in [icon, heading, tag]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(node)
	for line: Label in [effect, facts, reason]:
		line.size.x = Width - 28
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(line)
	minimum_size_changed.connect(_reposition)
	device.changed.connect(dismiss)
	dismiss()

func watch(button: Button, describe: Callable) -> void:
	# Godot sends mouse_entered before the input device has switched from touch.
	button.mouse_entered.connect(_request.bind(button, describe, HoverDelay), CONNECT_DEFERRED)
	button.focus_entered.connect(_request.bind(button, describe, 0.0))
	button.mouse_exited.connect(_leave.bind(button))
	button.focus_exited.connect(_leave.bind(button))
	button.hidden.connect(_leave.bind(button))

func _request(button: Button, describe: Callable, delay: float) -> void:
	if device.show_action_names or get_viewport().gui_is_dragging(): return
	if delay > 0 and get_viewport().gui_get_hovered_control() != button: return
	source = button
	_describe = describe
	_delay = delay
	hide()
	set_process(true)

func _leave(button: Button) -> void:
	if button == source: dismiss()

func dismiss() -> void:
	hide()
	source = null
	_describe = Callable()
	set_process(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		dismiss()

func _process(delta: float) -> void:
	if not source.is_visible_in_tree() or not source.can_process():
		dismiss()
		return
	_delay -= delta
	if _delay > 0: return
	_delay = .1
	_describe.call(self)
	show()
	_reposition()

func present(texture: Texture2D, title: String, badge: String, description: String, stats: String, warning: String) -> void:
	icon.texture = texture
	heading.text = title
	tag.text = badge
	effect.text = description
	facts.text = stats
	reason.text = warning
	for line: Label in [effect, facts, reason]:
		line.visible = not line.text.is_empty()

func _reposition() -> void:
	if not visible: return
	var screen := get_viewport_rect().grow(-10)
	var row := source.get_parent() as Control
	var console := get_parent()
	var docked: bool = row == console.spells.actions or row == console.moves
	var grid: Rect2 = console.spells.actions.get_global_rect()
	var width := clampf(roundf(grid.size.x), Width, 520.0) if docked else Width
	if custom_minimum_size.x != width:
		custom_minimum_size.x = width
	reset_size()
	var anchor := source.get_global_rect()
	var x := grid.position.x if docked else anchor.get_center().x - size.x * .5
	x = clampf(x,screen.position.x,screen.end.x - size.x)
	var y: float = (console.shortcut_top if docked else row.global_position.y) - size.y - 8
	if action_strip and action_strip.is_visible_in_tree():
		var strip := action_strip.get_global_rect()
		if strip.intersects(Rect2(x,y,size.x,size.y)):
			y = strip.position.y - size.y - 8
	if y < screen.position.y and not docked: y = row.get_global_rect().end.y + 8
	global_position = Vector2(x,clampf(y,screen.position.y,screen.end.y-size.y)).round()
