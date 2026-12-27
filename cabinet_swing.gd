extends "res://factory/hinged_door.gd"

var height:int

func _mod_reaches_handle(actor: Actor, handle: Vector2) -> bool:
	return SceneAccess.hand_reaches(actor,handle,height)

func grip_slot(actor:Actor)->int:
	return actor.grip_slot(interaction_point(),round_knob,height)

func reachable_grip_slot(actor:Actor)->int:
	var slot:=super(actor)
	return slot if slot>=0 and get_parent().clear_to(actor,interaction_point()) else -1


func _draw()->void:
	# The pivot sits ahead of the case so the physical leaf clears its rim.
	# A fixed hinge strap joins that pivot to the top cap at every angle.
	draw_rect(Rect2(hinge-Vector2(1.65,3.4),Vector2(3.3,3.8)),Color("#354448"))
	draw_rect(Rect2(hinge-Vector2(1.12,3.3),Vector2(2.24,3.6)),Color("#8a9992"))
	draw_line(hinge-Vector2(.8,2.6),hinge+Vector2(.8,-2.6),Color("#c4c9b6"),.55)
	super()
