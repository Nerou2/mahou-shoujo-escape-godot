extends "res://factory/portrait_motion.gd"

const Clip := preload("res://factory/art/qte/raised_feet.res")
const Targets := preload("res://player/restraint.gd").FOOT_HOOKS
static var toe_grip: Vector2 = Targets[&"toes"].anchor
static var center: Vector2 = toe_grip.lerp(Targets[&"sole"].anchor,0.5)

func _init() -> void:
	super()
	shader_material.shader = preload("res://factory/raised_feet.gdshader")
	set_clip(Clip, preload("res://factory/display_options.gd").fabric("res://factory/art/qte/raised_feet.png"))

func show_equipment(body) -> void:
	shader_material.set_shader_parameter(&"bound_sole", body.effective_binding_at(&"sole") != null)
	shader_material.set_shader_parameter(&"bound_toes", body.effective_binding_at(&"toes") != null)
