extends "res://factory/hinged_door.gd"

const SWING := PI/2
const SECONDS := 0.35
var _direction := 0.0
var _actor: Actor
var _pulling := false

func _ready() -> void:
	round_knob = true
	double_sided_handle = true
	hinge = Vector2(15.3,1.6)
	handle_center = Vector2(-27.7,3.5)
	super()
	set_physics_process(false)

func within_reach(actor: Actor) -> bool:
	# The doorway remains usable from the hall when the knob swings inside.
	var here := to_local(actor.position)
	return here.distance_to(Vector2(clampf(here.x,-hinge.x,hinge.x),0)) <= HAND_REACH or handle_toward(actor.position).distance_to(actor.position) <= HAND_REACH

func toggle(actor: Actor) -> void:
	if _direction or not within_reach(actor): return
	_actor = actor
	_direction = -1.0 if opened else 1.0
	_pulling = not opened and to_local(actor.position).y > hinge.y
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	var before := angle
	var goal := SWING if _direction > 0 else 0.0
	# Step back while pulling, keeping the path clear of the hinge and dresser.
	var backed_up := false
	if _pulling and panel_distance(_actor.position,clampf((to_local(_actor.position)-hinge).angle_to(Vector2.LEFT),angle,SWING)) < Actor.RIM_RADIUS+1:
		var at := to_local(_actor.position)
		var retreat := Vector2(minf(at.x,hinge.x-10),hinge.y+leaf_size.x+Actor.RIM_RADIUS+1)
		var step := to_global(at.move_toward(retreat,delta*115.0))
		_actor.move_and_collide(step-_actor.position)
		_actor.force_update_transform()
		backed_up = not _actor.position.is_equal_approx(to_global(at))
	_turn_to(move_toward(angle,goal,SWING*delta/SECONDS))
	if is_equal_approx(angle,goal):
		_stop()
	elif is_equal_approx(angle,before) and not backed_up:
		if _direction < 0:
			_direction = 1.0
		else:
			_stop()

func _stop() -> void:
	_direction = 0.0
	set_physics_process(false)

func _draw() -> void:
	draw_rect(Rect2(-17.5,-4,35,8),Color("d99b70"))
	for side in [-1,1]:
		draw_rect(Rect2(side*17.5-1.5,-5,3,10),Color("433044"))
		draw_rect(Rect2(side*17.5-1,-4,2,8),Color("ffe1ba"))
	draw_set_transform(hinge,-angle)
	var panel := Rect2(-leaf_size.x,-leaf_size.y*.5,leaf_size.x,leaf_size.y)
	draw_rect(panel.grow(.6),Color("432e43"))
	draw_rect(panel,Color("b16e55"))
	draw_rect(Rect2(-leaf_size.x,-1.25,leaf_size.x,1.1),Color("ffd69b"))
	draw_rect(Rect2(-leaf_size.x,.5,leaf_size.x,.7),Color("ebaa72"))
	draw_circle(Vector2.ZERO,1.65,Color("433044"))
	draw_circle(Vector2.ZERO,1.1,Color("eda85c"))
	for side in [-1,1]:
		var knob := handle_center*Vector2(1,side)
		draw_circle(knob,2.65,Color("483045"))
		draw_circle(knob,2.08,Color("b96a32"))
		draw_circle(knob+Vector2(-.2,-.32),1.72,Color("ffc65a"))
		draw_circle(knob+Vector2(-.72,-.8),.73,Color("fff5cf"))
