extends "res://factory/item_pickup.gd"

# While still on the desk, the tool can be used like a mounted tool.
func tool_at(actor: Actor, part: StringName) -> Item:
	if not item or not _within_reach(actor): return null
	# The blade projects over the edge. Straight and folded arms reach different heights.
	var tip := global_position + Vector2.UP * 9
	var reach := Item.Height.LOW | Item.Height.MEDIUM
	if actor.body.suit_hand(part): return item if actor.suit_hand_contact(part,tip,reach) else null
	if item.use_method == Item.Binding.Method.PICK: reach |= Item.Height.HIGH
	return item if actor.environment_contact(part,tip,reach) else null

func tool_used() -> void:
	queue_redraw()

func _within_reach(actor: Actor) -> bool:
	return actor.global_position.distance_to(global_position) <= Actor.Footprint.CONTACT_REACH

func _draw() -> void:
	if not item: return
	if item.use_method == Item.Binding.Method.PICK:
		draw_pick_case(self,Vector2(0,1),.08)
		return
	# The desk only extends four units past the interaction point.
	draw_set_transform(Vector2(0,1),0,Vector2.ONE*.56)
	draw_texture_rect(item.icon,Rect2(-9,-9,18,18),false)
	if item.enchanted:
		draw_line(Vector2(4,-7),Vector2(4,-2),Color.WHITE)
		draw_line(Vector2(2,-4.5),Vector2(6,-4.5),Color.WHITE)

# Open case seen from above, shared between the tabletop and the wall mount.
static func draw_pick_case(canvas: Node2D, at: Vector2, angle: float) -> void:
	canvas.draw_set_transform(at,angle,Vector2.ONE*.5)
	var brass := Color("f8c779")
	canvas.draw_rect(Rect2(-12,-8,24,18),Color("461f425e"))
	canvas.draw_rect(Rect2(-12,-9,24,17),Color("37273f"))
	canvas.draw_rect(Rect2(-11,-8,22,15),brass)
	canvas.draw_rect(Rect2(-10,-7,20,13),Color("383753"))
	for i in 5:
		var x := -8+i*4
		canvas.draw_rect(Rect2(x,-5,1,7),Color("c2e3f2"))
		canvas.draw_rect(Rect2(x,-5,2,1),Color.WHITE)
		canvas.draw_rect(Rect2(x-1,0,3,5),brass if i%2 else Color("ef9a7f"))
		canvas.draw_rect(Rect2(x,1,1,3),Color("fff4cc"))
	canvas.draw_rect(Rect2(-2,6,4,3),Color("fff3bc"))
	canvas.draw_set_transform(Vector2.ZERO)
