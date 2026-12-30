extends "res://factory/wall_crevice.gd"

# Height is fixed by the rail. Keep the normal installation and cutting rules.
func _ready() -> void:
	set_process(false)
	remove_from_group(&"survey_secrets")

func _draw() -> void:
	if not item: return
	draw_set_transform(Vector2(5,0),PI/2)
	draw_texture_rect(item.icon, Rect2(-8,-8,16,16),false)
	draw_set_transform(Vector2.ZERO)
	super()