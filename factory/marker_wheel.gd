extends Node2D

# Touch uses the project's emulated primary mouse. A drag or pinch keeps its
# original meaning until the wheel opens. The picked world point never moves.
const Face := preload("res://factory/art/fonts/body.otf")
const Terms := preload("res://factory/terms.gd")
const Keys := preload("res://factory/key_bindings.gd")
const HOLD_MS := 250
const TOUCH_MS := 440
const RADIUS := 94.0
const DEAD := 24.0
var notes
var active := false
var expanded := false
var touch := false
var on_map := false
var start := Vector2.ZERO
var center := Vector2.ZERO
var data := {}
var choice := 0
var erase := false
var since := 0
var _finger := -1
var _cursor := Vector2.INF

func setup(owner_notes) -> void:
	notes = owner_notes
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func _matches(event: InputEvent) -> bool:
	if event is InputEventKey: return Keys.matches(event,&"map_marker")
	return event is InputEventMouseButton and -event.button_index == Keys.bindings[&"map_marker"]

func begin(event: InputEvent, in_map: bool) -> bool:
	if active or not event.is_pressed() or event.is_echo() or Terms.rank("map"): return false
	if in_map and (notes.stage.overview._pressed or notes.stage.overview._contacts.size()>=2): return false
	touch = event is InputEventMouseButton and event.device==InputEvent.DEVICE_ID_EMULATION and event.button_index==MOUSE_BUTTON_LEFT
	if not touch and not _matches(event): return false
	var stage = notes.stage
	if not in_map and (stage.aimed_spell or stage.throw_button.button_pressed or stage.hold_target or stage.player.restraint_controls): return false
	on_map = in_map
	start = event.position if event is InputEventMouseButton else _cursor
	if not start.is_finite(): start = get_viewport().get_mouse_position()
	data = notes.candidate(start,on_map)
	if data.is_empty(): return false
	choice = data.type
	erase = data.has("original")
	_finger = -1
	since = Time.get_ticks_msec()
	active = true
	expanded = false
	set_process(true)
	return not touch

func cancel() -> void:
	active = false
	expanded = false
	data = {}
	set_process(false)
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_cursor = Vector2.INF
		cancel()

func _valid() -> bool:
	var stage = notes.stage
	if stage.escaped or Terms.rank("map"): return false
	if on_map: return stage.overview.visible and stage.overview._contacts.size()<2
	return not get_tree().paused and stage.is_processing_unhandled_input() and not stage.player.restraint_controls and not stage.aimed_spell and not stage.hold_target

func _expand() -> void:
	if expanded: return
	expanded = true
	var inset := Vector2(143,137)
	center = start.clamp(inset,get_viewport_rect().size-inset)
	if on_map:
		notes.stage.overview._pressed = false
	elif touch:
		notes.stage._tap_detail = -1
		if notes.stage.walk_stick.contacts.has(-1): notes.stage.walk_stick.end(-1,true)
	queue_redraw()

func _process(_delta: float) -> void:
	if not _valid():
		cancel()
	elif Time.get_ticks_msec()-since >= (TOUCH_MS if touch else HOLD_MS):
		_expand()

func _aim(at: Vector2) -> void:
	var direction := at-center
	if at.distance_to(start)<DEAD or direction.length()<DEAD:
		erase = data.has("original")
		choice = data.type
	else:
		erase = false
		choice = posmod(roundi((direction.angle()+PI*.5)/(TAU/8)),8)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		_cursor = event.position
	if not active: return
	if not _valid():
		cancel()
		return
	if event is InputEventScreenTouch and touch:
		if event.pressed:
			if _finger>=0 and event.index!=_finger: cancel()
			else: _finger = event.index
		elif event.canceled: cancel()
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed):
		cancel()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if touch and not expanded and start.distance_to(event.position)>8:
			cancel()
		elif expanded:
			_aim(event.position)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if touch: return
		if event.pressed:
			_expand()
			erase = false
			choice = posmod(choice+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),8)
			queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if event.is_pressed(): return
	if touch:
		if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT: return
	elif not _matches(event): return
	if touch and not expanded:
		cancel()
		return
	if not event.is_canceled():
		notes.apply_pick(data,choice,erase)
	cancel()
	get_viewport().set_input_as_handled()

func _draw() -> void:
	if not expanded: return
	var ink := Color("#111a32f4")
	draw_line(start,center,Color("#91b8ce"),1.5,true)
	draw_circle(center,132,ink,true,-1,true)
	draw_arc(center,130,0,TAU,96,Color("#7392ac"),1.5,true)
	for i in 8:
		var dir := Vector2.UP.rotated(TAU*i/8)
		var pos := center+dir*RADIUS
		var tint: Color = notes.COLORS[i]
		if i==choice and not erase:
			draw_arc(center,128,dir.angle()-PI/8,dir.angle()+PI/8,16,tint,4,true)
			draw_circle(pos,30,Color(tint,.19),true,-1,true)
		notes.glyph(self,pos-Vector2(0,9),i,1.32)
		draw_string(Face,pos+Vector2(-38,20),tr(notes.NAMES[i]),HORIZONTAL_ALIGNMENT_CENTER,76,15,tint)
	var text := "删除标记" if erase else String(notes.NAMES[choice])
	draw_string(Face,center+Vector2(-52,5),tr(text),HORIZONTAL_ALIGNMENT_CENTER,104,18,Color.WHITE)
	draw_string(Face,center+Vector2(-56,27),tr("松开确认"),HORIZONTAL_ALIGNMENT_CENTER,112,14,Color("#a6b7d2"))
