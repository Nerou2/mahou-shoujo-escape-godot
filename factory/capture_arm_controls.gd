extends Control

const Keys := preload("res://factory/key_bindings.gd")
const Board := preload("res://factory/struggle_board.gd")
const Round := Board.Round
const Sticks := preload("res://factory/touch_sticks.gd")
const Field := preload("res://factory/playfield.gd")
const Style := preload("res://factory/interface_finish.gd")
@onready var device = get_parent().input_device
var arm
var actor
var board := Board.new()
var sticks := Sticks.new(Sticks.Mode.SIDES)
var button := Button.new()
var game: Round
var mouse := {}
var used := false

func _ready() -> void:
	process_mode = PROCESS_MODE_PAUSABLE
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(176,86)
	hide()
	add_child(button)
	button.position = Vector2(9,34)
	button.size = Vector2(158,44)
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.clip_text = true
	button.add_theme_stylebox_override("normal",Style.box(Color("#2b4057"),Style.Mint,4,2))
	button.add_theme_stylebox_override("hover",Style.box(Color("#385775"),Style.Mint,4,2))
	button.pressed.connect(_toggle)
	add_child(board)
	board.mouse_filter = MOUSE_FILTER_STOP
	device.changed.connect(_sync_controls)
	_sync_controls()
	board.hide()
	add_child(sticks)

func _sync_controls() -> void:
	board.set_controls(device.using_touch)
	_sync_button()

func _sync_button() -> void:
	var action := tr("停止" if game else "挣扎")
	button.text = action if device.using_touch or device.using_gamepad else action + "　" + Keys.label(&"arm_struggle")
	button.add_theme_font_size_override("font_size",Keys.fit_key(button.get_theme_font("font"),button.text,142,19))

func attach(source, data := {}) -> void:
	arm = source
	actor = arm.actor
	actor.pleasure.changed.connect(_sync_lock)
	_sync_button()
	if data.has("round"):
		_start(0)
		for key in Round.SAVE_FIELDS: game.set(key,data.round[key])
		game._rng.state = data.rng
		used = data.used
		actor.muscle_active = data.muscle
		game.held.fill(false)
	_sync_lock()
	_layout()

func _sync_lock() -> void:
	# The voice check owns the field immediately, even between two arm ticks.
	if actor.pleasure.lock_left > 0.0:
		_stop()
		hide()
	elif not visible:
		button.disabled = _blocked()
		show()

func detach() -> void:
	actor.pleasure.changed.disconnect(_sync_lock)
	_stop()
	hide()
	arm=null
	actor=null

func _layout() -> void:
	var area := Field.rect(get_viewport_rect().size)
	var at: Vector2 = actor.get_global_transform_with_canvas().origin
	var prefer_left: bool = arm is CharacterBody2D and arm.global_position.x>actor.global_position.x and at.x-size.x-88>=6
	var x := at.x+88 if not prefer_left and at.x+size.x+102 < area.end.x else at.x-size.x-88
	var panel := Vector2(x,at.y-95).clamp(Vector2(6,Field.HEADER+4),area.end-size-Vector2(6,6)).round()
	# Leave a full thumb's travel before the portrait even on a narrow field.
	var margin := 12.0
	if device.using_touch:
		margin = clampf(area.size.x-392.0,12.0,Sticks.RADIUS+28.0)
	board.size = Vector2(minf(570,area.size.x-margin-12),216)
	var board_x := minf(area.get_center().x-board.size.x*.5,area.end.x-board.size.x-margin)
	var origin := Vector2(board_x,area.end.y-board.size.y-82).round()
	# Reserve the board before the first tap so the toggle stays under the finger.
	if Rect2(panel,size).intersects(Rect2(origin,board.size).grow(16)):
		panel.y = origin.y-size.y-16
	global_position = panel
	board.global_position = origin
	sticks.global_position = Vector2.ZERO

func _blocked() -> bool:
	return actor.locked or actor.escape.target != null or actor.restraint_controls or actor.stamina <= 0 or actor.qte_interrupt_left > 0 \
			or (not game and actor.recovery_stage() < actor.Recovery.ACTION)

func _toggle() -> void:
	if game: _stop()
	elif not _blocked(): _start(randi())

func _start(seed_value: int) -> void:
	used=false
	actor.muscle_active=actor.muscle_uses>0
	game=Round.new(null,actor.current_strength,seed_value,actor.current_dexterity)
	game.zone_scored.connect(_score)
	board.round_state=game
	board.show()
	_sync_button()

func _stop() -> void:
	if not game:return
	actor.muscle_active=false
	game=null
	board.round_state=null
	board.hide()
	mouse.clear()
	sticks.clear()
	_sync_button()

func _score() -> void:
	board.score_pulse(game.ends,-1 if game.phase==Round.Phase.FINISHED else 1-game.active_side)
	var damage: float = 3.0*Round.strength_factor(game.strength)*actor.body.struggle_power()
	if arm is CharacterBody2D: arm.grip_damage(damage)
	else: arm.take_hit(damage)

func advance(delta: float) -> void:
	_layout()
	queue_redraw()
	button.disabled = _blocked()
	if not game:return
	if button.disabled:
		_stop()
		return
	for side in 2:
		var key := &"move_west" if side==0 else &"move_east"
		game.press(side,actor.qte_input_left<=0 and (Input.is_action_pressed(key) or side in mouse.values() or sticks.held(-1 if side==0 else 1)))
	if actor.muscle_active and not used and true in game.held:
		actor.muscle_uses -= 1
		used=true
	if game.strength!=actor.current_strength or game.dexterity!=actor.current_dexterity:
		game.set_attributes(actor.current_strength,actor.current_dexterity)
	game.hold_factor=actor.attribute_time_factor(actor.current_strength)
	if not arm is CharacterBody2D: game.hold_factor *= 0.8
	# A scored zone can destroy the arm and detach this panel synchronously.
	var p=actor
	var spent := game.advance(delta,p.stamina_budget())
	p.escape._pay_qte(spent)
	if game and (game.phase==Round.Phase.FINISHED or p.stamina<=0):_stop()
	board.queue_redraw()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		mouse.clear()

func _input(event: InputEvent) -> void:
	if not arm or actor.capture_arm != arm or not is_visible_in_tree(): return
	if event is InputEventKey and event.pressed and not event.echo and Keys.matches(event, &"arm_struggle"):
		_toggle()
		get_viewport().set_input_as_handled()
		return
	if not game:return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event is InputEventScreenTouch and event.pressed:
			if not board.get_global_rect().has_point(event.position):return
			var side := Board.Instrument.touch_side(board,event.position)
			if side >= 0: sticks.press_side(event.index,side)
			else: sticks.touch(event)
		elif sticks.contacts.has(event.index):sticks.touch(event)
		else:return
	elif event is InputEventMouseButton and event.device!=InputEvent.DEVICE_ID_EMULATION and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		if event.pressed:
			if not board.get_global_rect().has_point(event.position):return
			var right: bool = event.button_index==MOUSE_BUTTON_RIGHT or (event.position.y>board.global_position.y+board.size.y-68 and event.position.x>board.get_global_rect().get_center().x)
			mouse[event.button_index]=int(right)
		elif mouse.has(event.button_index):mouse.erase(event.button_index)
		else:return
	else:return
	get_viewport().set_input_as_handled()

func snapshot() -> Dictionary:
	if not game:return {}
	var state:={}
	for key in Round.SAVE_FIELDS: state[key]=game.get(key)
	return {"round":state,"rng":game._rng.state,"used":used,"muscle":actor.muscle_active}

func _draw() -> void:
	if not arm:return
	if game:
		draw_style_box(Style.box(Color("#0b1629ef"),Color("#435777"),0,0),Rect2(board.position,board.size).grow(9))
	draw_style_box(Style.box(Color("#0c1729f5"),Color("#657590"),0,0),Rect2(Vector2.ZERO,size))
	if arm is CharacterBody2D:
		draw_rect(Rect2(0,-33,size.x,31),Color("#101625"))
		draw_string(Style.Display,Vector2(9,-12),tr("捕缚  %d / 100") % arm.capture,HORIZONTAL_ALIGNMENT_LEFT,-1,17,Style.Paper)
		draw_rect(Rect2(0,-6,size.x*arm.capture*.01,4),Color("#ff8070"))
	var title := tr("机械臂")
	var points := Keys.fit_key(Style.Display,title,91,17)
	var bar_x := ceilf(Style.Display.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x) + 17
	draw_string(Style.Display,Vector2(9,23),title,HORIZONTAL_ALIGNMENT_LEFT,-1,points,Style.Paper)
	draw_rect(Rect2(bar_x,14,139-bar_x,5),Color("#38475b"))
	draw_rect(Rect2(bar_x,14,(139-bar_x)*arm.hp/arm.HP[arm.tier],5),Color("#ff9f72"))
	draw_arc(Vector2(155,17),10,0,TAU,28,Color("#34445a"),3,true)
	draw_arc(Vector2(155,17),10,-PI*.5,TAU*arm.left/arm.INTERVAL[arm.tier]-PI*.5,28,Color("#ffd577"),3,true)
