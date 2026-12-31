extends PanelContainer

const Keys := preload("res://factory/key_bindings.gd")

const Actor := preload("res://player/player.gd")
const Options := [
	[Actor.Posture.STANDING, &"posture_stand", "站立", "↑"],
	[Actor.Posture.CROUCHING, &"posture_crouch", "蹲下", "↑"],
	[Actor.Posture.SITTING, &"posture_sit", "坐下", "←"],
	[Actor.Posture.SUPINE, &"posture_lie", "仰躺", "↓"],
]
const Face := preload("res://factory/command_face.gd")
@onready var device = $"../../../InputDevice"

@onready var player: Actor = $"../../../Player"
var buttons: Dictionary[Actor.Posture, Button] = {}
var _k9_active := false
var k9_down := Button.new()
var mode_button := Button.new()
var preparation := CheckButton.new()
var reverse_button := Button.new()
var transition_bar := Face.ActionProgress.new()
var active_line := Face.SelectionLine.new()
var _movement_locked := false

func _draw() -> void:
	var cap := PackedVector2Array([Vector2(-12,-8), Vector2(size.x-4,-8),
		Vector2(size.x+8,4), Vector2(size.x+8,64), Vector2(-12,64)])
	draw_colored_polygon(cap, Face.Style.Midnight)
	draw_polyline(cap.slice(0,4), Face.Style.Rim, 1.0, true)
	draw_line(cap[0]+Vector2(12,0), cap[0]+Vector2(62,0), Face.Style.Gold, 2)

func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var row := GridContainer.new()
	row.columns = 2
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	add_child(stack)
	stack.add_child(row)
	var group := ButtonGroup.new()
	k9_down.text = "趴下"
	k9_down.accessibility_name = "趴下"
	k9_down.visible = false
	k9_down.toggle_mode = true
	k9_down.button_group = group
	Face.new().mount(k9_down, &"lie", true)
	k9_down.custom_minimum_size.y = 56
	k9_down.pressed.connect(_lie_down)
	row.add_child(k9_down)
	for option in Options:
		var button := Button.new()
		button.accessibility_name = option[2]
		button.tooltip_text = option[2]
		button.toggle_mode = true
		button.button_group = group
		Face.new().mount(button, [&"stand",&"sit",&"lie",&"crouch"][option[0]], true)
		button.custom_minimum_size.y = 56
		button.pressed.connect(_choose_posture.bind(option[0]))
		button.gui_input.connect(_blocked_input.bind(option[0]))
		row.add_child(button)
		buttons[option[0]] = button
	transition_bar.mount(buttons[Actor.Posture.SITTING])
	process_physics_priority = 1
	mode_button.name = "StandingMode"
	Face.new().mount(mode_button, &"gait", true)
	mode_button.pressed.connect(player.toggle_gait)
	var gait := HBoxContainer.new()
	gait.add_theme_constant_override("separation",4)
	stack.add_child(gait)
	gait.add_child(mode_button)
	preparation.text = "预备"
	preparation.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	preparation.toggled.connect(func(on: bool): player.jump_preparation = on)
	preparation.add_theme_font_size_override("font_size", 19)
	gait.add_child(preparation)
	reverse_button.toggle_mode = true
	Face.new().mount(reverse_button, &"reverse", true)
	reverse_button.pressed.connect(player.toggle_reverse_mode)
	gait.add_child(reverse_button)
	device.changed.connect(_labels)
	_labels()
	player.reverse_mode_changed.connect(_show_mode)
	player.gait_changed.connect(_show_mode)
	_show_mode()
	player.posture_changed.connect(_show_posture)
	_show_posture(player.posture)
	_refresh_actions()

func _pad_up_pose() -> Actor.Posture:
	if Actor.Body.K9.no_feet(player.body): return Actor.Posture.CROUCHING
	return Actor.Posture.CROUCHING if player.posture == Actor.Posture.STANDING else Actor.Posture.STANDING

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_labels()

func _labels() -> void:
	for option in Options:
		var shortcut: String = option[3] if device.using_gamepad else Keys.label(option[1])
		var inactive_up: bool = device.using_gamepad and option[3] == "↑" and option[0] != _pad_up_pose()
		var label: String = option[2]
		if option[0] == Actor.Posture.SUPINE and Actor.Body.K9.active(player.body):
			label = "趴下" if _toggle_down() else "爬行"
		buttons[option[0]].tooltip_text = label
		buttons[option[0]].accessibility_name = label
		buttons[option[0]].text = label if device.using_touch or inactive_up else "%s  %s" % [shortcut, tr(label)]
	reverse_button.text = "后退" if device.using_gamepad or device.using_touch else Keys.label(&"toggle_reverse") + "  " + tr("后退")
	preparation.tooltip_text = "跳跃预备　同向拨两次，第二次保持。" if device.using_touch or device.using_gamepad else "跳跃预备　同向按两次，第二次按住起跳。"
	_show_mode()

func _physics_process(_delta: float) -> void:
	_refresh_actions()

func _lie_down() -> void:
	player.k9_lie_down()
	_show_posture(player.posture)

# Keep the original two rows. With free feet the crawl button doubles as prone.
func _toggle_down() -> bool:
	return (Actor.Body.K9.active(player.body) and not Actor.Body.K9.no_feet(player.body)
		and player.posture == Actor.Posture.SUPINE and not player.k9_prone)

func _refresh_actions() -> void:
	var hind := Actor.Body.K9.no_feet(player.body)
	var crawling := Actor.Body.K9.active(player.body)
	if k9_down.visible != hind or crawling != _k9_active:
		_k9_active = crawling
		k9_down.visible = hind
		buttons[Actor.Posture.STANDING].visible = not hind
		_labels()
		_show_posture(player.posture)
	k9_down.disabled = not Actor.Body.K9.can_lie_down(player)
	if _movement_locked != player.movement_locked:
		_movement_locked = player.movement_locked
		_show_mode()
	for pose in buttons:
		buttons[pose].disabled = pose != player.posture and not player.can_request_posture(pose)
	if player.k9_prone:
		buttons[Actor.Posture.SUPINE].disabled = not player.can_request_posture(Actor.Posture.SUPINE)
	elif _toggle_down():
		buttons[Actor.Posture.SUPINE].disabled = k9_down.disabled
	transition_bar.track(buttons.get(player.posture_target),player.posture_progress)

func _show_mode() -> void:
	preparation.set_pressed_no_signal(player.jump_preparation)
	preparation.visible = player.uses_standing_hop()
	preparation.disabled = player.movement_locked
	reverse_button.disabled = player.movement_locked or player.uses_standing_hop()
	reverse_button.set_pressed_no_signal(player.reverse_mode and not reverse_button.disabled)
	mode_button.disabled = player.movement_locked or not player.can_switch_gait()
	mode_button.visible = player.posture == Actor.Posture.CROUCHING or player.uses_standing_hop() or not mode_button.disabled
	var mode := player.gait_label()
	mode_button.text = mode if mode_button.disabled or device.using_touch else "%s  %s" % ["Y" if device.using_gamepad else Keys.label(&"switch_gait"),tr(mode)]
	var next := "挪动" if player.posture == Actor.Posture.CROUCHING else "跳跃"
	mode_button.tooltip_text = "" if mode_button.disabled else tr("切换为%s") % tr(next if mode == "步行" else "步行")
	reverse_button.tooltip_text = "停止后退" if reverse_button.button_pressed else "保持朝向后退"

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("toggle_reverse") and not reverse_button.disabled:
		player.toggle_reverse_mode()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("switch_gait") and mode_button.is_visible_in_tree() and not mode_button.disabled:
		player.toggle_gait()
		get_viewport().set_input_as_handled()
		return
	for option in Options:
		if event.is_action_pressed(option[1]):
			var pose: Actor.Posture = option[0]
			if event is InputEventJoypadButton and pose == Actor.Posture.STANDING:
				pose = player.posture if player.posture_target >= 0 else _pad_up_pose()
			if pose == Actor.Posture.SUPINE and player.posture == pose and not player.k9_prone and Actor.Body.K9.active(player.body):
				player.k9_lie_down()
			else:
				player.set_posture(pose)
			get_viewport().set_input_as_handled()
			return

func _blocked_input(event: InputEvent, value: Actor.Posture) -> void:
	if buttons[value].disabled and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not player.can_request_posture(value):
		player.set_posture(value)

func _choose_posture(value: Actor.Posture) -> void:
	if value == Actor.Posture.SUPINE and _toggle_down():
		_lie_down()
		return
	player.set_posture(value)
	_show_posture(player.posture)

func _show_posture(value: Actor.Posture) -> void:
	if device.using_gamepad or Actor.Body.K9.active(player.body): _labels()
	var down := k9_down.visible and player.k9_prone
	k9_down.set_pressed_no_signal(down)
	for pose in buttons:
		buttons[pose].set_pressed_no_signal(pose == value and not down)
	active_line.follow(k9_down if down else buttons[value])

