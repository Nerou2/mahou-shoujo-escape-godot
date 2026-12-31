extends "res://player/marker.gd"

# Match the seat width without scaling the collision shape or contact distance.
const HOME_PIXEL := PIXEL_SIZE * 1.38

func _draw() -> void:
	if not pixel_mode:
		super()
		return
	var actor := get_parent() as Actor
	var jumping := actor.step.active
	var up := Vector2.UP.rotated(-global_rotation)
	var rise := 3.5 if actor.on_stool else 0.0
	if jumping: rise += 4.6 * sin(PI * actor.step.phase)
	if actor.posture != Actor.Posture.SUPINE:
		var top_down := uses_overhead(actor.posture)
		var feet := 7.0 if actor.posture == Actor.Posture.STANDING else 4.5
		draw_set_transform(-up * (1.0 if top_down else feet), -global_rotation, Vector2(1,.78 if top_down else .32))
		draw_circle(Vector2.ZERO,8,Color("47244155"))
	actor.techniques.draw_swing(self)
	draw_actor(self,actor.posture,global_rotation,up*rise,HOME_PIXEL,_frame_offset,actor.body,jumping,_sprite_motion(actor,jumping),_standing_art)
	actor.techniques.draw_contact(self)
