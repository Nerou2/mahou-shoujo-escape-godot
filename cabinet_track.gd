extends "res://factory/openable.gd"

# Sliding fronts and drawers use the same grip/drag input as room doors.
var size:Vector2
var drawer:=false
var slatted:=false
var height:int
var progress:=0.0
var start_progress:=0.0
var fill:Color

func travel()->float:
	return size.y*.78 if drawer else size.x*.52

func axis()->Vector2:
	return (Vector2.DOWN if drawer else Vector2.RIGHT).rotated(global_rotation)

func _handle_at(offset:float)->Vector2:
	var closed:=Vector2(0 if drawer else -size.x*.34,size.y*.5+1)
	return to_global(closed+(Vector2.DOWN if drawer else Vector2.RIGHT)*offset)

func interaction_point(_side:=1)->Vector2:
	return _handle_at(progress)

func map_pointer_bounds()->Rect2:
	return Rect2(_handle_at(0.0),Vector2.ZERO).expand(_handle_at(travel())).grow(HANDLE_HIT_RADIUS)

func points_at_handle(point:Vector2)->bool:
	# Closed low cabinets have a small pull. Keep the open contents selectable.
	return super(point) or (passcode.is_empty() and height==Actor.Item.Height.LOW and not opened and Rect2(-size*.5,size).has_point(to_local(point)))

func contains_pointer(point:Vector2)->bool:
	return points_at_handle(point) or (not passcode.is_empty() and get_parent().footprint.has_point(get_parent().to_local(point)))

func unlock(entered := "") -> bool:
	if not super(entered):return false
	if not passcode.is_empty():
		progress=travel()
		opened=true
		panel_moved.emit()
	return true

func keypad_slot(actor:Actor)->int:
	var point:=interaction_point()
	if (actor.global_position-point).dot(face_normal())<=0.0 or not get_parent().clear_to(actor,point):return -1
	var body:=actor.body
	if body.miracle_rank or (not body.is_worn(&"fingers") and not body.covered_for_tools(&"fingers")):
		return Actor.Inventory.Slot.LEFT_HAND
	if not body.is_worn(&"toes") and not body.covered_for_tools(&"toes") and not body.wearing_heels:
		return Actor.Inventory.Slot.FEET
	return -1

func needs_crouch(actor:Actor)->bool:
	return passcode.is_empty() and height==Actor.Item.Height.LOW and actor.posture==Actor.Posture.STANDING

func grip_slot(actor:Actor)->int:
	if not passcode.is_empty():return -1
	if needs_crouch(actor):
		var hand:=actor.inventory.selected
		if not opened and actor.free_to_open() and not Actor.Inventory.is_hand(hand):
			hand=Actor.Inventory.Slot.LEFT_HAND
		if actor.zipper_hook or not actor.can_crouch_pickup(hand,height):return -1
		return hand if actor.inventory.can_hold_handle(hand) and actor.in_operation_area(hand,interaction_point(),false) else -1
	var prefer_hand:=height==Actor.Item.Height.LOW and not opened and actor.free_to_open()
	return actor.grip_slot(interaction_point(),false,height,prefer_hand)

func interaction_label(actor:Actor,slot:int=lock_tool_slot(actor) if has_lock else grip_slot(actor))->String:
	if needs_crouch(actor) and can_quick_open(actor,slot):return "蹲下打开"
	if needs_crouch(actor) and slot>=0:return "蹲下抓把手"
	return super(actor,slot)

func grab(actor:Actor)->bool:
	return not needs_crouch(actor) and super(actor)

# A low drawer can be hooked with the feet, facing away from the handle.
func _reverse_axis() -> Vector2:
	return axis() if drawer else Vector2.ZERO

func _start_pull()->void:
	start_progress=progress

func opening_motion(fraction:float)->Vector2:
	return axis()*travel()*fraction

func drag_destination(displacement:Vector2)->Vector2:
	var goal:=clampf(start_progress+displacement.dot(axis()),0,travel())
	return _holder.global_position+axis()*(goal-progress)

func _pull(motion:Vector2)->void:
	var goal:=clampf(progress+motion.dot(axis()),0,travel())
	if is_equal_approx(goal,progress):return
	var target:=_holder.global_position+axis()*(goal-progress)
	if _assisted_pull:
		# Bend the arm while opening the drawer instead of backing out of search range.
		var local:=to_local(target)
		var front_limit:=size.y*.5+14.5
		var step:=goal-progress
		if local.y>front_limit:local.y=move_toward(local.y,front_limit,step*1.8)
		if drawer:local.x=move_toward(local.x,0.0,step)
		target=to_global(local)
	if not _move_holder(target):return
	var previous:=progress
	progress=goal
	opened=progress>=travel()*.72
	panel_moved.emit()
	queue_redraw()
	if not drawer:
		_check_hand_slip(absf(progress-previous)/travel())

func close_for_enemy(_actor:Actor)->bool:
	if is_gripped():return false
	if progress > 0.0:
		progress=0.0
		start_progress=0.0
		opened=false
		panel_moved.emit()
		queue_redraw()
	return true

func _draw()->void:
	if passcode:
		var rail := Rect2(-size.x*.44,size.y*.5-.65,size.x*.88,2.3)
		draw_rect(rail,Color("#101d28"))
		if not opened:
			draw_rect(rail.grow(-.38),Color("#738e9e"))
			draw_line(rail.position+Vector2(.4,.5),rail.position+Vector2(rail.size.x-.4,.5),Color("#bed3d6"),.3)
		var latch := to_local(interaction_point())
		draw_rect(Rect2(latch-Vector2(2.5,1.0),Vector2(5,2)),Color("#203344"))
		draw_rect(Rect2(latch-Vector2(1.85,.55),Vector2(3.7,1.1)),Color("#76f6cb") if opened else Color("#ffc273"))
		return
	if visual_panel:
		_draw_top_panel()
		return
	var width:=size.x
	var y:=size.y*.5
	var dark:=Color("#26333b")
	var light:=fill.lightened(.28)
	if drawer:
		draw_rect(Rect2(-width*.47,y-1,width*.94,progress+1),dark)
		if progress>2:
			draw_rect(Rect2(-width*.43,y,width*.86,progress-1),Color("#59626a"))
		y+=progress
		draw_rect(Rect2(-width*.49,y-1,width*.98,2.6),fill)
		draw_line(Vector2(-width*.46,y-1),Vector2(width*.46,y-1),light,.6)
	else:
		var x:=-width*.5+progress
		draw_rect(Rect2(-width*.5,y-2.7,width,4),dark)
		draw_rect(Rect2(x,y-2.3,width*.5-x,3.1),fill)
		draw_line(Vector2(x,y-2.2),Vector2(width*.5,y-2.2),light,.65)
		if slatted:
			for i in range(1,ceili((width*.5-x)/2.5)):
				draw_line(Vector2(x+i*2.5,y-2),Vector2(x+i*2.5,y+.8),dark,.5)
	var at:=to_local(interaction_point())
	draw_rect(Rect2(at-Vector2(2.5,1),Vector2(5,2)),Color("#24313b"))
	draw_line(at-Vector2(1.8,0),at+Vector2(1.8,0),Color("#e2c28a"),1)


func _draw_top_panel()->void:
	var left:=-size.x*.5
	var front:=size.y*.5
	var at:=to_local(interaction_point())
	if drawer:
		var tray:=Rect2(left+1,front-.8,size.x-2,progress+1)
		draw_rect(tray,Color("#202e32"))
		if progress>2:
			draw_rect(tray.grow(-.7),Color("#526365"))
			draw_line(Vector2(-size.x*.11,front),Vector2(-size.x*.11,front+progress),Color("#879893"),.7)
			for side:int in [-1,1]:
				var x:=side*(size.x*.5-1.5)
				draw_line(Vector2(x,front),Vector2(x,front+progress),Color("#95a39c"),.55)
		draw_texture_rect(visual_panel,Rect2(left,front+progress-1.7,size.x,2.9),false)
	else:
		# Vertical leaves travel along the front edge, below the opaque case top.
		var span:=size.x-2.0
		var reveal:=progress/travel()
		var offset:=span*(.52 if slatted else .5)*reveal
		var width:=span-offset if slatted else span*.5
		var edge:=Rect2(left+1,front-.8,span,1.8)
		draw_rect(edge,Color("#344246"))
		var moving:=Rect2(edge.position+Vector2(offset,0),Vector2(width,edge.size.y))
		if slatted:
			var uv:=Vector2(visual_panel.get_size())
			draw_texture_rect_region(visual_panel,moving,Rect2(Vector2.ZERO,Vector2(uv.x*width/span,uv.y)))
		else:
			draw_texture_rect(visual_panel,Rect2(edge.position+Vector2(span*.5,0),Vector2(width,1.4)),false)
			draw_texture_rect(visual_panel,moving,false)
	# Bridge between the panel edge and the pull, centred on the live grip.
	draw_line(at-Vector2(0,1.2),at,Color("#465556"),1.8)
	draw_texture_rect(visual_handle,Rect2(at-Vector2(3.1,1.65),Vector2(6.2,3.3)),false)

func reachable_grip_slot(actor:Actor)->int:
	var slot:=super(actor)
	return slot if slot>=0 and get_parent().clear_to(actor,interaction_point()) else -1
