extends "res://factory/item_pickup.gd"

func _within_reach(actor: Actor) -> bool:
	return actor.global_position.distance_to(global_position) <= Actor.Footprint.CONTACT_REACH

func _draw() -> void:
	if not item: return
	draw_set_transform(Vector2(0,2),0,Vector2.ONE*.79)
	draw_rect(Rect2(-10,-7,20,13),Color("9b606778"))
	draw_rect(Rect2(-10,-8,20,13),Color("5d5269"))
	draw_texture_rect(item.icon,Rect2(-9,-11,18,18),false)
	draw_line(Vector2(7,-10),Vector2(7,-4),Color.WHITE)
	draw_line(Vector2(4,-7),Vector2(10,-7),Color.WHITE)