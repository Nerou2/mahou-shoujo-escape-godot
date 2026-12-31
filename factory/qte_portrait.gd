extends Control

const ArmPath := "res://factory/art/qte/arm_atlas.webp"
var ArmAtlas: Texture2D:
	get: return Portrait.StandingLayer.Options.fabric(ArmPath)
var LegAtlas: Texture2D:
	get: return Portrait.StandingLayer.Options.fabric("res://factory/art/qte/leg_atlas.webp")
const Portrait := preload("res://factory/portrait_panel.gd")
const HALF_BODY_SCALE := 2.15
var still: Portrait
var figure := preload("res://factory/portrait_motion.gd").new()
var frame := 0.0
var playing := false
var paid_this_tick := false

func _init() -> void:
	custom_minimum_size = Vector2(260, 254)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(_fit)
	add_child(figure)
	hide()

func present(body: Portrait.Body, point: StringName, target: Portrait.Body.Binding = null) -> void:
	reset()
	var mesh_path: String
	var atlas: Texture2D
	show()
	# Use the action site, independent of any suit, sleeve or underlying layers.
	var profile := body.contact_profile(point)
	if not target:
		target = body.binding_at(point)
	if target and target.upper_rope:
		# The sleeve's inner shoulder slots have no separate contact profile.
		profile = &"upper_arm"
	if Portrait.StandingLayer.Options.healthy: profile = &""
	match profile:
		&"shoulder_left", &"shoulder_right", &"upper_arm", &"forearm", &"hand", &"nipples":
			mesh_path = "res://factory/art/qte/arm_motion.res"
			atlas = ArmAtlas
		&"thigh", &"calf", &"foot", &"vagina", &"anus":
			mesh_path = "res://factory/art/qte/leg_motion.res"
			atlas = LegAtlas
		_:
			figure.hide()
			if not still:
				still = Portrait.new()
				still.framed = false
				add_child(still)
				move_child(still, 0)
				_fit()
				body.get_parent().pleasure.value_changed.connect(still.refresh_expression.bind(body).unbind(1))
				body.get_parent().pleasure.changed.connect(still.refresh_expression.bind(body))
				body.equipment_changed.connect(func():
					if still.is_visible_in_tree():
						still.show_equipment(body))
			still.show_equipment(body)
			still.show()
			return
	if still:
		still.hide()
	figure.show()
	if figure.texture != atlas:
		figure.set_clip(load(mesh_path), atlas)
		_fit()

func _fit() -> void:
	if still:
		# Frame the live front from crown to waist. This control clips the lower half.
		still.size = Vector2(size.x, size.y * HALF_BODY_SCALE)
	figure.fit(Rect2(Vector2(4, 4), size - Vector2(8, 8)))
	if figure.texture and figure.texture.resource_path == Portrait.StandingLayer.Options.fabric_path(ArmPath):
		figure.position.y = size.y - figure.canvas_size.y * figure.scale.y

func on_stamina_spent(amount: float) -> void:
	if amount > 0.0 and figure.is_visible_in_tree():
		paid_this_tick = true
		playing = true

func advance(delta: float) -> void:
	if not playing:
		return
	frame += delta * figure.fps
	if frame >= figure.last_frame:
		if not paid_this_tick:
			reset()
			return
		frame = fmod(frame, figure.last_frame)
	paid_this_tick = false
	figure.seek(frame)

func reset() -> void:
	playing = false
	paid_this_tick = false
	frame = 0.0
	if figure.mesh:
		figure.seek(0.0)
