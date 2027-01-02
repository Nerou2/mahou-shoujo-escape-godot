extends Control

const StandingLayer := preload("res://factory/standing_layer.gd")
const UpperRope := preload("res://factory/upper_rope.gd")
const LayerShader := preload("res://factory/standing_layer.gdshader")
const PoseField := preload("res://factory/art/standing_idle_field.png")
const GazeField := preload("res://factory/art/standing_gaze_field.png")
const ChestField := preload("res://factory/art/standing_chest_field.png")
const TurnField := preload("res://factory/art/standing_turn_field.png")
const TorsoTurn := preload("res://factory/art/standing_turn.tres")
const SuitFrontFit := preload("res://factory/suit_front_fit.gd")
const SuitFrontField := preload("res://factory/art/suit_front_field.res")
const SuitBackField := preload("res://factory/art/suit_back_field.res")
const SuitIIArt := preload("res://factory/art/hero_latex_suit_ii.png")
const SuitArt := preload("res://factory/art/hero_latex_suit.png")
const SuitBack := preload("res://factory/art/hero_latex_suit_back.png")
const BaseArt := preload("res://factory/art/hero_base.png")
const UnboundArt := preload("res://factory/art/hero_unbound.png")
const MarkLayers := preload("res://factory/art/portrait_mark.tres")
const Layers := preload("res://factory/art/portrait_layers.tres")
const ChestLayers := preload("res://factory/art/portrait_chest.tres")
const ArmbinderFront := preload("res://factory/art/portrait_armbinder_front.tres")
static var RedLegs: Texture2D:
	get: return StandingLayer.Options.fabric("res://factory/art/portrait_legs.png")
static var RopeLegs: Texture2D:
	get: return StandingLayer.Options.fabric("res://factory/art/portrait_rope_legs.png")
static var BlackLegs: Texture2D:
	get: return StandingLayer.Options.fabric("res://factory/art/portrait_legs_black.png")
const NavyLayers := preload("res://factory/art/portrait_navy.tres")
static var NavyLegs: Texture2D:
	get: return StandingLayer.Options.fabric("res://factory/art/portrait_legs_navy.png")
static var NavyAnkles: Texture2D:
	get: return StandingLayer.Options.fabric("res://factory/art/portrait_ankle_cuffs_navy.png")
static var ToeCuffs: Texture2D:
	get: return StandingLayer.Options.fabric("res://factory/art/portrait_toe_cuffs.png")
static var SpreadFeet: Texture2D:
	get: return StandingLayer.Options.fabric("res://factory/art/portrait_spread_feet.png")
static var AnkleCuffs: Texture2D:
	get: return StandingLayer.Options.fabric("res://factory/art/portrait_ankle_cuffs.png")
static var AnkleShackles: Texture2D:
	get: return StandingLayer.Options.fabric("res://factory/art/portrait_ankle_shackles.png")
const SpreadCalfField := preload("res://factory/art/standing_calf_field.png")
const CalfShift := preload("res://factory/art/standing_calf_shift.tres")
const Face := preload("res://factory/art/portrait_face.tres")
const WhiteCloth := preload("res://factory/white_cloth.gd")
const ClothGag := WhiteCloth.Fabric
var rear_cloth: WhiteCloth
const HarnessMouth := preload("res://factory/art/portrait_harness_mouth.tres")
const BitGag := preload("res://factory/art/portrait_bit.tres")
const Expressions := preload("res://factory/art/portrait_expressions.tres")
const Pleasure := preload("res://player/pleasure.gd")
const Body := preload("res://player/body_parts.gd")
const Ink := Color("#37334e")
const PortraitMotion := preload("res://factory/portrait_motion.gd")
enum Facing { AUTO, FRONT, BACK }
enum RingFrame { SINGLE, BELT, FULL_BELT }
var suit_back: StandingLayer
var upper_rope: UpperRope
var rope_back: StandingLayer
var suit_actor
var suit_frame := 0.0
var suit_weight := 0.0
static var suit_idle: PackedVector4Array = SuitFrontField.get_meta(&"idle")
var unbound_back: PortraitMotion
var prayer_back: TextureRect
var armbinder_motion: PortraitMotion
var armbinder_clip: ArrayMesh = preload("res://factory/art/qte/armbinder_idle.res")
var figure := StandingLayer.new()
var home_outfit: AtlasTexture
# Hook trials use the hidden pose mesh to compute contact positions.
var geometry_only := false
var fixed_outfit: bool:
	get: return StandingLayer.Options.healthy and not geometry_only
var leg_material := ShaderMaterial.new()
var mark := StandingLayer.new()
var arms := StandingLayer.new()
var chest := StandingLayer.new()
var armbinder_front := StandingLayer.new()
var bell_mount := StandingLayer.new()
var rings := StandingLayer.new()
var belt := StandingLayer.new()
var chastity_belt := StandingLayer.new()
var garter := StandingLayer.new()
var ankle_stocks := StandingLayer.new()
# Both reference plates are full portraits. Only the strap region shares the standing mesh.
static var garter_frames := {}

static func _garter_frame(front: bool) -> AtlasTexture:
	if not garter_frames.has(front):
		var frame := AtlasTexture.new()
		frame.atlas = load("res://factory/art/garter_front_arms.png" if front else "res://factory/art/garter_back_arms.png")
		frame.region = Rect2(487,1163,176,50) if front else Rect2(474,1175,249,90)
		frame.margin.position = Vector2(73,1166) if front else Vector2(84,1175)
		garter_frames[front] = frame
	return garter_frames[front]
var gag := StandingLayer.new()
var blindfold := StandingLayer.new()
var suit_shell := StandingLayer.new()
var suit_opacity := 1.0
var blindfold_opacity := 1.0
var collar := StandingLayer.new()
var eye_expression := StandingLayer.new()
var mouth_expression := StandingLayer.new()
var expression_tier := 0
var hypnosis_tier := 0
var _visor_worn := false
var _visor_complete := false
# Left/right iris centres, visible ear, horizontal and vertical foreshortening.
const BACK_FACES := {
	&"suit": [Vector4(317,554,436,443), Vector4(678,416,1.31,1.39)],
	&"unbound": [Vector4(593,515,743,555), Vector4(908,560,1.26,1.29)],
	&"armbinder": [Vector4(880,364,958,423), Vector4(722,343,.98,1.17)],
	&"prayer": [Vector4(445,687,596,554), Vector4(814,493,1.52,1.58)],
}
const ROPE_FITS := [Vector4(613,301,1.01,1.04),Vector4(663,348,1.04,1.04),Vector4(632,408,1.09,1.07)]

const REAR_BROWS := {
	Vector4(388,332,504,321): [Vector4(337,279,374,262), Vector4(444,259,513,279)],
	Vector4(427,305,546,323): [Vector4(388,225,419,253), Vector4(481,264,563,265)],
	Vector4(374,294,483,356): [Vector4.ZERO, Vector4(439,268,515,329)],
	Vector4(593,515,743,555): [Vector4(548,404,586,429), Vector4(659,472,743,453)],
	Vector4(445,687,596,554): [Vector4.ZERO, Vector4(436,501,543,469)],
}

func _rear_face(mat: ShaderMaterial, eyes: Vector4, fit: Vector4) -> void:
	if REAR_BROWS.has(eyes):
		mat.set_shader_parameter(&"rear_brow_l", REAR_BROWS[eyes][0])
		mat.set_shader_parameter(&"rear_brow_r", REAR_BROWS[eyes][1])
	mat.set_shader_parameter(&"rear_eyes", eyes)
	mat.set_shader_parameter(&"rear_fit", fit)
	mat.set_shader_parameter(&"rear_tier", hypnosis_tier)
	mat.set_shader_parameter(&"rear_opacity", blindfold_opacity if _visor_worn else 0.0)
	if _visor_worn:
		mat.set_shader_parameter(&"rear_screen", preload("res://mods/hypnosis/visor_complete.svg") if _visor_complete else preload("res://mods/hypnosis/visor.svg"))

func _sync_rear_face() -> void:
	if figure.visible: return
	if rope_back and rope_back.visible and upper_rope:
		_rear_face(rope_back.surface.material, UpperRope.BACKS[upper_rope.back].eyes, ROPE_FITS[upper_rope.back])
		return
	var mat: ShaderMaterial
	var key: StringName
	if suit_back and suit_back.visible:
		mat = suit_back.surface.material
		key = &"suit"
	elif unbound_back and unbound_back.visible:
		mat = unbound_back.shader_material
		key = &"unbound"
	elif armbinder_motion and armbinder_motion.visible:
		mat = armbinder_motion.shader_material
		key = &"armbinder"
	elif prayer_back and prayer_back.visible:
		mat = prayer_back.material
		key = &"prayer"
	if mat: _rear_face(mat, BACK_FACES[key][0], BACK_FACES[key][1])

var _visor_sealed := false

func _sync_visor(complete: bool) -> void:
	_visor_complete = complete
	if not _visor_worn: return
	if _visor_sealed:
		blindfold.texture = preload("res://mods/hypnosis/visor_ii_complete.svg") if complete else preload("res://mods/hypnosis/visor_ii.svg")
	else:
		blindfold.texture = preload("res://mods/hypnosis/visor_complete.svg") if complete else preload("res://mods/hypnosis/visor.svg")
	blindfold.sync_art()

const IRIS_CENTRES := [
	Vector4(260,312,378,287), Vector4(278,286,398,312),
	Vector4(272,295,400,317), Vector4(280,283,402,309),
	Vector4(276,287,400,311), Vector4(278,285,402,311), Vector4(278,285,400,309)
]
var framed := true
const EggAtlas := preload("res://factory/art/portrait_eggs.png")
static var egg_frames := {}
var egg_material := ShaderMaterial.new()
var insert_layer := StandingLayer.new()
var insert_material := ShaderMaterial.new()
var insert_frames := {}
var insert_motor: Body.Binding.Motor
var wand := StandingLayer.new()
var wand_motor: Body.Binding.Motor
var wand_material := ShaderMaterial.new()
var wand_frames := {}
var covered_waves := Node2D.new()
var wave_material := ShaderMaterial.new()
var covered_ring: Body.Binding.Motor
var covered_lower: Array[Body.Binding.Motor] = []
var egg_lead := StandingLayer.new()
var egg_layers: Array[StandingLayer] = [StandingLayer.new(), StandingLayer.new(), StandingLayer.new()]
var egg_motors: Array[Body.Binding.Motor] = [null,null,null]
const BellArt := preload("res://factory/art/portrait_bell_ring.tres")
const BellCollar := preload("res://factory/art/portrait_bell_collar.tres")
const ShockCollars := preload("res://factory/art/portrait_shock_collar.tres")
var collar_material := ShaderMaterial.new()
var shock_collar: Body.Binding.ShockCollar
var bell_angle := 0.0
var bell_speed := 0.0
var ring_material := ShaderMaterial.new()
var ring_motor: Body.Binding.Motor
var cloth_material := ShaderMaterial.new()
var trimmed_harness: ShaderMaterial
var eyes_material := ShaderMaterial.new()
var belt_material := ShaderMaterial.new()
var garter_material := ShaderMaterial.new()
var front_materials: Array[ShaderMaterial] = [leg_material, cloth_material, eyes_material, ring_material, collar_material, egg_material, belt_material, garter_material, insert_material, wand_material, wave_material]
var idle_time := 0.0
var chest_position := Vector2.ZERO
var chest_velocity := Vector2.ZERO
var look := Vector2.ZERO
var pointer_position := Vector2.ZERO
var recent_motion := Vector2.ZERO
var pointer_active := false
var direction_active := false

static var leg_motion_fields: ImageTexture

# Pack immutable vertex displacement data once, keeping the leg shader at eight samplers.
static func _leg_motion_fields() -> ImageTexture:
	if not leg_motion_fields:
		var atlas := Image.create(248, 1224, false, Image.FORMAT_RGBA8)
		var y := 0
		for field in [TurnField, SpreadCalfField, ChestField, GazeField]:
			var data: Image = field.get_image()
			data.convert(Image.FORMAT_RGBA8)
			atlas.blit_rect(data, Rect2i(Vector2i.ZERO, data.get_size()), Vector2i(0, y))
			y += data.get_height()
		leg_motion_fields = ImageTexture.create_from_image(atlas)
	return leg_motion_fields

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP if framed else Control.MOUSE_FILTER_IGNORE
	leg_material.shader = StandingLayer.shader_for(preload("res://factory/portrait_legs.gdshader"))
	if not StandingLayer.Options.portrait_compat:
		leg_material.set_shader_parameter("motion_fields", _leg_motion_fields())
	leg_material.set_shader_parameter("equipped_legs", StandingLayer.Options.fabric("res://factory/art/standing_legs.png"))
	leg_material.set_shader_parameter("ankle_cuffs", StandingLayer.Options.fabric("res://factory/art/standing_cuffs.png"))
	leg_material.set_shader_parameter("heel_plates", StandingLayer.Options.fabric("res://factory/art/standing_shoes.png"))
	leg_material.set_shader_parameter("rope_legs", RopeLegs)
	insert_material.shader = StandingLayer.shader_for(LayerShader, "INSERT_LAYER")
	wand_material.shader = StandingLayer.shader_for(LayerShader, "WAND_LAYER")
	wave_material.shader = StandingLayer.shader_for(preload("res://factory/covered_wave.gdshader"))
	egg_material.shader = StandingLayer.shader_for(preload("res://factory/egg_layer.gdshader"))
	ring_material.shader = StandingLayer.shader_for(LayerShader, "RING_LAYER")
	collar_material.shader = StandingLayer.shader_for(LayerShader, "COLLAR_LAYER")
	cloth_material.shader = StandingLayer.shader_for(LayerShader)
	eyes_material.shader = StandingLayer.shader_for(LayerShader)
	belt_material.shader = StandingLayer.shader_for(LayerShader, "WAIST_LAYER")
	garter_material.shader = StandingLayer.shader_for(LayerShader, "GARTER_LAYER")
	trimmed_harness = ShaderMaterial.new()
	trimmed_harness.shader = StandingLayer.shader_for(LayerShader, "TRIM_HARNESS")
	front_materials.append(trimmed_harness)
	for mat: ShaderMaterial in front_materials:
		mat.set_shader_parameter(&"pose_field", PoseField)
		if mat != leg_material:
			mat.set_shader_parameter(&"gaze_field", GazeField)
			mat.set_shader_parameter(&"chest_field", ChestField)
			mat.set_shader_parameter(&"turn_field", TurnField)
	figure.surface.material = leg_material
	figure.texture = BaseArt
	figure.texture_filter = figure.surface.texture_filter
	figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	figure.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(figure)
	figure.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	figure.offset_left = 4
	figure.offset_right = -4
	figure.offset_top = 12
	figure.sync_art()
	mark.hide()
	bell_mount.surface.hide()
	rings.surface.hide()
	collar.hide()
	gag.hide()
	blindfold.hide()
	for layer in [mark, ankle_stocks, garter, arms, chest, bell_mount, rings, egg_lead, egg_layers[2], egg_layers[1], egg_layers[0], belt, insert_layer, wand, chastity_belt, armbinder_front, suit_shell, eye_expression, mouth_expression, gag, blindfold, collar]:
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		layer.stretch_mode = figure.stretch_mode
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if layer == suit_shell:
			var shell := ShaderMaterial.new()
			shell.shader = StandingLayer.shader_for(LayerShader, "SUIT_SHELL")
			shell.set_shader_parameter(&"pose_field", SuitFrontField)
			shell.set_shader_parameter(&"suit_enabled", true)
			layer.surface.material = shell
		elif layer == rings: layer.surface.material = ring_material
		elif layer == eye_expression: layer.surface.material = eyes_material
		elif layer == belt: layer.surface.material = belt_material
		elif layer == insert_layer: layer.surface.material = insert_material
		elif layer == wand: layer.surface.material = wand_material
		elif layer == garter: layer.surface.material = garter_material
		elif layer == egg_lead or layer in egg_layers: layer.surface.material = egg_material
		else: layer.surface.material = cloth_material
		figure.add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	figure.add_child(covered_waves)
	covered_waves.hide()
	covered_waves.material = wave_material
	covered_waves.draw.connect(_draw_covered_waves)
	figure.resized.connect(_fit_covered_waves)
	_fit_covered_waves()
	resized.connect(queue_redraw)
	get_window().mouse_exited.connect(_clear_pointer)
	if fixed_outfit:
		for layer in figure.get_children():
			if layer != figure.surface: layer.hide()
		set_home_outfit(StandingLayer.Options.health_art())
		set_process(false)
		set_process_input(false)
	else:
		_sync_eyes()

func set_home_outfit(art: Texture2D) -> void:
	if fixed_outfit: art = StandingLayer.Options.health_art()
	if home_outfit and home_outfit.atlas == art: return
	# Center the wider sleeves on the standing canvas. Only the panel clips them.
	home_outfit = AtlasTexture.new()
	home_outfit.atlas = art
	home_outfit.region = Rect2(Vector2.ZERO, art.get_size())
	var padding := StandingLayer.CANVAS - art.get_size()
	home_outfit.margin = Rect2(padding * 0.5, padding)
	if fixed_outfit:
		figure.surface.material = null
		figure.texture = home_outfit
		figure.sync_art()

func showing_home_outfit() -> bool:
	return home_outfit != null and figure.texture == home_outfit

func active_back_slot(body: Body) -> StringName:
	return &"" if showing_home_outfit() else back_slot(body, upper_rope)

static func _uses_unbound_art(body: Body) -> bool:
	return body.get_parent().portrait_expression_tier() < 0 if body.get_parent() else not body.has_bindings()

static func back_slot(body: Body, rope: UpperRope = null) -> StringName:
	if body.sealed_suit: return &""
	if body.is_worn(&"suit"): return &"suit"
	# Only a fitting replaces the sleeve. A worn straight-arm set stays underneath it.
	if rope and not rope.from_equipment: return &"rope_upper"
	if body.wearing_jacket(): return &""
	if body.is_worn(&"armbinder"): return &"armbinder"
	if body.upper_rope: return &"rope_upper"
	if _uses_unbound_art(body): return &"unbound"
	return &""

static func is_armbinder_view(body: Body, point: StringName, rope: UpperRope = null) -> bool:
	return back_slot(body, rope) == &"armbinder" and (point == &"armbinder" or point in Body.BAND_SITES or (point in Body.SHOULDERS and body.is_worn(point)))

func show_facing(body: Body, point: StringName, facing := Facing.AUTO, back_target: StringName = &"") -> void:
	if fixed_outfit: return
	var back := active_back_slot(body) if facing == Facing.BACK else &""
	if facing == Facing.BACK and back != &"suit" and back_target != &"" and body.is_worn(back_target):
		back = back_target
	if facing == Facing.AUTO and is_armbinder_view(body, point, upper_rope):
		back = &"armbinder"
	figure.visible = back == &""
	if back == &"rope_upper":
		if not rope_back:
			rope_back = StandingLayer.new()
			rope_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rope_back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			var rope_mat := ShaderMaterial.new()
			rope_mat.shader = StandingLayer.shader_for(preload("res://factory/rope_back.gdshader"))
			rope_mat.set_shader_parameter(&"pose_field", SuitBackField)
			rope_back.surface.material = rope_mat
			add_child(rope_back)
			resized.connect(_fit_rope_back)
		upper_rope.set_rear(rope_back)
		_fit_rope_back()
	if rope_back:
		rope_back.visible = back == &"rope_upper"
	if back == &"suit" and not suit_back:
		suit_back = StandingLayer.new()
		var rear_mat := ShaderMaterial.new()
		rear_mat.shader = StandingLayer.shader_for(LayerShader)
		rear_mat.set_shader_parameter(&"pose_field", SuitBackField)
		rear_mat.set_shader_parameter(&"suit_enabled", true)
		rear_mat.set_shader_parameter(&"suit_rear", true)
		suit_back.surface.material = rear_mat
		suit_back.texture = SuitBack
		suit_back.texture_filter = suit_back.surface.texture_filter
		suit_back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		suit_back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		suit_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(suit_back)
		suit_back.sync_art()
		resized.connect(_fit_suit_back)
		_fit_suit_back()
	if suit_back:
		suit_back.visible = back == &"suit"
	if back == &"unbound" and not unbound_back:
		unbound_back = _back_motion(preload("res://factory/art/qte/unbound_idle.res"),
				StandingLayer.Options.fabric("res://factory/art/qte/unbound_atlas.png"), Rect2(386, 58, 836, 2310))
	if unbound_back:
		unbound_back.visible = back == &"unbound"
	var prayer := back == &"armbinder" and body.prayer_pose()
	if prayer and not prayer_back:
		prayer_back = TextureRect.new()
		var bands := ShaderMaterial.new()
		bands.shader = preload("res://factory/prayer_bands.gdshader")
		prayer_back.material = bands
		prayer_back.texture_filter = figure.surface.texture_filter
		prayer_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prayer_back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		prayer_back.stretch_mode = TextureRect.STRETCH_SCALE
		add_child(prayer_back)
		resized.connect(_fit_prayer_back)
	if prayer_back:
		prayer_back.visible = prayer
		if prayer:
			prayer_back.texture = StandingLayer.Options.fabric("res://factory/art/prayer_armbinder.png")
			_fit_prayer_back()
	var enabled := back == &"armbinder" and not prayer
	if enabled and not armbinder_motion:
		armbinder_motion = _back_motion(armbinder_clip,
				StandingLayer.Options.fabric("res://factory/art/qte/armbinder_atlas.webp"), Rect2(435, 30, 640, 2274))
		armbinder_motion.shader_material.set_shader_parameter(&"leather", StandingLayer.Options.fabric("res://factory/art/qte/armbinder_leather.png"))
	if armbinder_motion:
		armbinder_motion.visible = enabled
	if prayer or enabled:
		var mat: ShaderMaterial = prayer_back.material if prayer else armbinder_motion.shader_material
		mat.set_shader_parameter(&"hide_upper_band", not body.is_worn(&"armbinder_upper_band"))
		mat.set_shader_parameter(&"hide_wrist_band", not body.is_worn(&"armbinder_wrist_band"))
	_sync_rear_cloth()
	_sync_rear_face()

func _sync_rear_cloth() -> void:
	var source: MeshInstance2D
	var style: int
	if not figure.visible and gag.visible and gag.texture == ClothGag:
		if rope_back and rope_back.visible and upper_rope:
			source = rope_back.surface
			style = [WhiteCloth.JAPANESE, WhiteCloth.STRAIGHT, WhiteCloth.PRAYER][upper_rope.back]
		elif suit_back and suit_back.visible:
			source = suit_back.surface
			style = WhiteCloth.SUIT
		elif armbinder_motion and armbinder_motion.visible:
			source = armbinder_motion
			style = WhiteCloth.SLEEVE
	if source:
		if not rear_cloth: rear_cloth = WhiteCloth.new()
		rear_cloth.attach(source, style)
	elif rear_cloth:
		rear_cloth.hide()

func _fit_rope_back() -> void:
	if not upper_rope: return
	var image_size := rope_back.texture.get_size()
	var pose: Dictionary = UpperRope.BACKS[upper_rope.back]
	var margin := minf(24.0, size.y * 0.05)
	var factor := minf((size.y - margin) / (image_size.y + pose.crown), size.x / pose.span)
	rope_back.size = image_size * factor
	rope_back.position = Vector2(size.x * 0.5 - pose.center * factor, size.y - rope_back.size.y)

func _fit_prayer_back() -> void:
	var image_size := prayer_back.texture.get_size()
	# Fit the shoulder span in the sidebar. Hook targets use the full canvas.
	var span := 1040.0 if framed else image_size.x
	var extent := (size - Vector2(6, 10)).max(Vector2.ONE) if framed else size
	var factor := minf(extent.x / span, extent.y / image_size.y)
	prayer_back.size = image_size * factor
	prayer_back.position = (size - prayer_back.size) * Vector2(0.5, 1.0)

func _fit_suit_back() -> void:
	# The illustration ends at the thighs. Anchor the cut edge to the panel bottom.
	var image_size := SuitBack.get_size()
	var factor := minf(maxf(1.0, size.y - 8.0) / image_size.y, size.x / 1128.0)
	suit_back.size = image_size * factor
	suit_back.position = Vector2(size.x * 0.5 - 620.0 * factor, size.y - suit_back.size.y)

func _back_motion(clip: ArrayMesh, atlas: Texture2D, bounds: Rect2) -> PortraitMotion:
	var motion := PortraitMotion.new()
	add_child(motion)
	motion.set_clip(clip, atlas)
	# Godot compares bound methods without their arguments. Give each clip its own callback.
	resized.connect(func(): _fit_back(motion, bounds))
	_fit_back(motion, bounds)
	return motion

func _fit_back(motion: PortraitMotion, bounds: Rect2) -> void:
	# Frame the body independently of loose hair and keep the cut edge on the bottom rail.
	var extent := (size - Vector2(6, 10)).max(Vector2.ONE)
	motion.scale = Vector2.ONE * minf(extent.x / bounds.size.x, extent.y / bounds.size.y)
	motion.position = Vector2(size.x * 0.5 - bounds.get_center().x * motion.scale.x,
			size.y - bounds.end.y * motion.scale.y)

func set_suit_opacity(body: Body, amount: float) -> void:
	if fixed_outfit: return
	suit_opacity = clampf(amount, 0.0, 1.0)
	if not body.is_worn(Body.Binding.SUIT_FRONT) or body.sealed_suit: return
	# Rebuild plates only when crossing the opaque boundary, never per drag tick.
	if (suit_shell.texture != null) != (suit_opacity < 1.0):
		show_equipment(body)
	else:
		_update_shell()

func _update_shell() -> void:
	suit_shell.visible = suit_shell.texture != null and suit_opacity > 0.0
	suit_shell.modulate.a = suit_opacity
	leg_material.set_shader_parameter(&"lining_weight", suit_opacity if suit_shell.texture else 0.0)

func set_blindfold_opacity(amount: float) -> void:
	if fixed_outfit: return
	blindfold_opacity = clampf(amount, 0.0, 1.0)
	blindfold.modulate.a = blindfold_opacity
	_sync_rear_face()
	eye_expression.visible = _uses_shared_plates() and not _eyes_hidden()
	_sync_eyes()

# Only the ordinary front and type I share face and foot registration.
func _uses_shared_plates() -> bool:
	return figure.texture == BaseArt or figure.texture == SuitArt

func _eyes_hidden() -> bool:
	return blindfold.visible and blindfold_opacity >= 1.0

# The full suit alone must not create a harness in the lining.
func _inner_arm_plate(body: Body) -> int:
	var upper := body.is_worn(&"mid_upper_arm") or body.is_worn(&"above_elbow")
	var forearm := body.is_worn(&"below_elbow") or body.is_worn(&"mid_forearm")
	if forearm:
		for point in Body.ARM_COVERAGE:
			if body.hand_point(point) and body.is_worn(point): return 3
		return 2
	return int(upper)

func show_equipment(body: Body, rope: UpperRope = null) -> void:
	if fixed_outfit: return
	var has_suit := body.is_worn(Body.Binding.SUIT_FRONT)
	var reveal := has_suit and not body.sealed_suit and suit_opacity < 1.0
	var suited := has_suit and not reveal
	if reveal and collar.get_index() > suit_shell.get_index():
		figure.move_child(collar, suit_shell.get_index())
	elif not reveal and collar.get_index() < suit_shell.get_index():
		figure.move_child(collar, blindfold.get_index())
	suit_shell.texture = SuitArt if reveal else null
	suit_shell.sync_art(SuitFrontFit.mesh(SuitArt) if reveal else null)
	_update_shell()
	var previous_art := figure.texture
	upper_rope = rope if not suited else null
	# The complete pose stays until the last piece comes off. The optional
	# chest plate follows its binding even when only one front anchor is lost.
	var chest_item := body.binding_at(body.chest_belt_slot())
	if not suited and not rope and body.upper_rope:
		var worn_set := body.upper_rope
		var chest_rope := chest_item != null and chest_item.is_chest_rope
		# Each rear plate has only a two-hand patch. Never redraw a freed hand.
		var taped := body.is_worn(Body.Binding.TAPE_OUTER) or Body.Binding.TAPE_HANDS.all(body.is_worn)
		upper_rope = UpperRope.new(worn_set.front, worn_set.back, worn_set.grade, taped, chest_rope, false)
		upper_rope.from_equipment = true
	suit_actor = body.get_parent() if has_suit or upper_rope else null
	if not suit_actor:
		suit_weight = 0.0
	figure.texture = UnboundArt if not upper_rope and _uses_unbound_art(body) else BaseArt
	leg_material.set_shader_parameter(&"rope_upper", upper_rope != null)
	leg_material.set_shader_parameter(&"suit_footprint", suited)
	if suited:
		figure.texture = SuitIIArt if body.sealed_suit else SuitArt
	elif home_outfit and figure.texture == UnboundArt and not body.has_bindings():
		figure.texture = home_outfit
	figure.surface.material = null if body.sealed_suit or showing_home_outfit() else leg_material
	wave_material.set_shader_parameter(&"sealed_suit", body.sealed_suit)
	# Ordinary restraint plates are registered only to BaseArt, including the type I lining.
	var standard_front := figure.texture == BaseArt
	var shared_plates := _uses_shared_plates()
	arms.visible = standard_front
	chest.visible = standard_front
	chastity_belt.visible = standard_front
	mark.texture = MarkLayers.get_frame_texture(&"mark", int(figure.texture == UnboundArt))
	for mat: ShaderMaterial in front_materials:
		mat.set_shader_parameter(&"bound_figure", figure.texture != UnboundArt)
		mat.set_shader_parameter(&"suit_enabled", has_suit)
		mat.set_shader_parameter(&"pose_field", SuitFrontField if has_suit else PoseField)
	var mouth := body.binding_at(&"mouth")
	var eyes := body.binding_at(&"eyes")
	var neck := body.binding_at(&"neck")
	var harness := mouth != null and mouth.kind == Body.Binding.Kind.HARNESS_GAG
	var fitted_harness := mouth != null and mouth.trait_of("head_harness") > 0 and not harness
	if body.is_worn(Body.Binding.MUZZLE):
		gag.texture = preload("res://factory/art/portrait_muzzle.tres")
	elif mouth and mouth.trait_of("plug_socket"):
		var plugs := HarnessMouth if fitted_harness else preload("res://factory/art/portrait_mouth_plug.tres")
		gag.texture = plugs.get_frame_texture(&"plug", int(mouth.plug_open))
	elif mouth and mouth.kind == Body.Binding.Kind.CLOTH_WAD:
		gag.texture = preload("res://factory/art/portrait_cloth_wad.tres")
	elif mouth and mouth.kind == Body.Binding.Kind.X_GAG:
		gag.texture = preload("res://factory/art/portrait_x_gag.tres")
	elif mouth and mouth.kind == Body.Binding.Kind.HARNESS_OPENER:
		gag.texture = HarnessMouth.get_frame_texture(&"opener", 0)
	elif mouth and mouth.kind == Body.Binding.Kind.HARNESS_BIT:
		gag.texture = HarnessMouth.get_frame_texture(&"bit", 0)
	elif mouth and mouth.kind == Body.Binding.Kind.OPENER:
		gag.texture = preload("res://factory/art/portrait_opener.tres")
	elif mouth and mouth.kind == Body.Binding.Kind.CLOTH_GAG:
		gag.texture = ClothGag
	elif mouth and mouth.kind == Body.Binding.Kind.BIT_GAG:
		gag.texture = BitGag.get_frame_texture(&"bit", 0)
	else:
		gag.texture = Face.get_frame_texture(&"gag", int(harness))
	_visor_worn = eyes != null and eyes.trait_of("hypnotic") > 0
	_visor_sealed = body.sealed_suit
	if not _visor_worn:
		if body.sealed_suit:
			blindfold.texture = preload("res://factory/art/suit_ii_blindfold.png")
		elif fitted_harness:
			blindfold.texture = HarnessMouth.get_frame_texture(&"blindfold", 0)
		else:
			blindfold.texture = Face.get_frame_texture(&"blindfold", int(harness))
	# Type II uses its own canvas and has no pose deformation.
	blindfold.surface.material = null if body.sealed_suit else cloth_material
	gag.visible = shared_plates and mouth != null and mouth.trait_of("mouth_piece") > 0
	blindfold.visible = (shared_plates or figure.texture == SuitIIArt) and eyes != null
	collar.visible = standard_front and (body.shows_collar() or (reveal and neck != null and not body.wearing_jacket()))
	eye_expression.visible = shared_plates and not _eyes_hidden()
	mouth_expression.visible = shared_plates and not gag.visible
	refresh_expression(body)
	var worn := 0
	ankle_stocks.texture = preload("res://factory/art/ankle_stocks.tres") if standard_front and body.wearing_stocks else null
	var rope_slots := 0
	var advanced_slots := 0
	var navy_slots := 0
	for i in (Body.LIMBS[1].size() if shared_plates else 0):
		var point: StringName = Body.LIMBS[1][i]
		var leg := body.binding_at(point)
		if leg and not leg.trait_of("accessory") and leg.kind != Body.Binding.Kind.ANKLE_STOCKS and (reveal or not body.covered_by_suit(point)):
			worn |= 1 << i
			if leg.family == Body.Binding.Family.ROPE: rope_slots |= 1 << i
			if leg.navy: navy_slots |= 1 << i
			if leg.advanced: advanced_slots |= 1 << i
	covered_lower.clear()
	_sync_eggs(body, not standard_front, worn, rope_slots)
	var device := body.binding_at(Body.Binding.INSERT) if figure.texture != UnboundArt else null
	if device: covered_lower.append(device.motor)
	_sync_wand(body,not standard_front,worn,rope_slots)
	leg_material.set_shader_parameter("worn_slots", worn)
	leg_material.set_shader_parameter("rope_slots", rope_slots)
	leg_material.set_shader_parameter("advanced_slots", advanced_slots)
	leg_material.set_shader_parameter("navy_slots", navy_slots)
	var ankle := body.binding_at(&"ankle") if standard_front else null
	var can_spread := standard_front and not has_suit and not body.is_worn(&"mid_calf") and body.forefoot_binding_count == 0
	var pose := 0
	if ankle and ankle.kind == Body.Binding.Kind.LEATHER_ANKLE_CUFFS:
		pose = 3 if body.ankles_together else (1 if can_spread else 2)
	elif ankle and ankle.kind == Body.Binding.Kind.SHORT_ANKLE_SHACKLES:
		pose = 5 if can_spread else 6
	elif ankle and ankle.kind == Body.Binding.Kind.ANKLE_SHACKLES:
		pose = 7
	elif not ankle and can_spread and not body.wearing_heels:
		var knee := body.binding_at(&"below_knee")
		if knee and knee.family == Body.Binding.Family.ROPE:
			pose = 4
	# Both spread variants use the same unrestrained feet below the ankles.
	var toe := body.binding_at(&"toes")
	var foot_plate := SpreadFeet if pose == 4 or pose == 5 else RedLegs
	if toe:
		foot_plate = ToeCuffs if toe.kind == Body.Binding.Kind.TOE_CUFFS else (NavyLegs if toe.navy else (BlackLegs if toe.advanced else RedLegs))
	# Spread leather cuffs exclude toe gear and metal shackles. Reuse both samplers
	# for independent cuff sheets if the combined atlas fails to bind.
	leg_material.set_shader_parameter("metal_plates", AnkleCuffs if pose == 1 else AnkleShackles)
	leg_material.set_shader_parameter("foot_plate", NavyAnkles if pose == 1 else foot_plate)
	leg_material.set_shader_parameter("cuff_pose", pose)
	leg_material.set_shader_parameter("cuff_level", ankle.level if pose and ankle else 0)
	leg_material.set_shader_parameter("wearing_heels", shared_plates and body.wearing_heels)
	var has_bell := collar.visible and neck.kind == Body.Binding.Kind.BELL_COLLAR
	shock_collar = neck.shock if collar.visible else null
	if shock_collar:
		collar.texture = ShockCollars.get_frame_texture(&"collar", clampi(neck.level - 2, 0, 2))
	else:
		collar.texture = BellCollar if has_bell else _belt_frame(Face, &"collar", 0, neck)
	collar.surface.material = collar_material if has_bell or shock_collar else cloth_material
	_sync_shock_light()
	var full := body.active_effects.has(Body.Status.Id.ARMS_BOUND)
	var grade := 3 if full else body.arm_impairment
	if reveal:
		grade = _inner_arm_plate(body)
		full = grade == 3
	var sleeve_on := body.is_worn(&"armbinder") or body.jacket_upper()
	# The shoulder straps come off together. Inner rope uses its own slots while the sleeve is on.
	armbinder_front.texture = ArmbinderFront if standard_front and sleeve_on and body.is_worn(&"shoulder_left") else null
	if standard_front and body.wearing_jacket():
		if not body.jacket_upper(): armbinder_front.texture = preload("res://factory/art/jacket_light.tres")
		elif not body.jacket_wrist(): armbinder_front.texture = preload("res://factory/art/jacket_open.tres")
		else: armbinder_front.texture = preload("res://factory/art/jacket.tres")
	collar_material.set_shader_parameter(&"over_straps", has_bell and armbinder_front.texture == ArmbinderFront)
	if sleeve_on:
		# Only the upper arm belt remains visible under a sleeve.
		grade = int(body.is_worn(&"mid_upper_arm"))
		full = false
	# The arm harness has one shared illustration per impairment stage.
	var arm_belt: Body.Binding
	for point in Body.LIMBS[0]:
		if sleeve_on and point != &"mid_upper_arm":
			continue
		var arm := body.binding_at(point)
		if not arm:
			continue
		# The arm illustration includes leather straps. Never substitute them for rope.
		if arm.family == Body.Binding.Family.ROPE:
			grade = 0
			full = false
			break
		if (arm.navy or (arm.advanced and not arm_belt)) and (full or body.contact_profile(point) != &"hand"):
			arm_belt = arm
	arms.texture = _belt_frame(Layers, &"arms", grade - 1, arm_belt) if grade > 0 else null
	chest.texture = _belt_frame(ChestLayers, &"chest", int(full), chest_item) if chest_item and chest_item.kind == Body.Binding.Kind.BELT else null
	if upper_rope:
		arms.texture = upper_rope.front_frame()
		chest.texture = null
		full = false
	# The front plate owns its chest wrap. Previewing it must not change the worn motor.
	var show_rings := standard_front and body.nipple_rings and (not upper_rope or not upper_rope.chest)
	ring_motor = body.motor if show_rings else null
	covered_ring = null if show_rings or figure.texture == UnboundArt else body.motor
	_sync_covered_waves()
	ring_material.set_shader_parameter(&"rope_rings", show_rings and upper_rope != null)
	ring_material.set_shader_parameter(&"ring_light", ring_motor.light if ring_motor else -1.0)
	if not body.bell_rang.is_connected(_bell_impulse): body.bell_rang.connect(_bell_impulse)
	var ring_frame := RingFrame.SINGLE
	if chest.texture:
		ring_frame = RingFrame.FULL_BELT if full else RingFrame.BELT
	# Use the fitted ring cutouts for both belt poses. Only the pendants swing.
	var fitted_bell := show_rings and body.bell_ring() != null and chest.texture != null
	bell_mount.texture = ChestLayers.get_frame_texture(&"tension_rings", ring_frame) if fitted_bell else null
	ring_material.set_shader_parameter(&"pendant_only", fitted_bell)
	if not show_rings:
		rings.texture = null
	elif body.bell_ring():
		rings.texture = BellArt
	else:
		rings.texture = ChestLayers.get_frame_texture(&"rings" if ring_motor else &"tension_rings", ring_frame)
	if not _visible_bell():
		bell_speed = 0.0
		bell_angle = 0.0
		ring_material.set_shader_parameter(&"bell_angle", 0.0)
		collar_material.set_shader_parameter(&"bell_angle", 0.0)
	var gear := body.binding_at(&"vagina_outer")
	var worn_rope := gear != null and gear.kind == Body.Binding.Kind.CROTCH_ROPE
	var chastity := body.is_worn(Body.Binding.CHASTITY)
	# Keep the plate above the belt atlas even when the rope moves behind the leads.
	chastity_belt.texture = load("res://factory/art/portrait_chastity_belt.tres") if standard_front and chastity else null
	# The leather atlas also paints the hips and cuts through the lead beneath the plate.
	belt.visible = standard_front and not (chastity_belt.texture and gear and gear.kind == Body.Binding.Kind.CROTCH_BELT)
	leg_material.set_shader_parameter(&"fitted_waist", chastity and standard_front)
	belt_material.set_shader_parameter(&"waist_y_only", worn_rope and upper_rope == null)
	arms.surface.material = trimmed_harness if chastity and full else cloth_material
	# External motor sits above the plate. Restore the usual order when the plate comes off.
	if chastity != (wand.get_index() > chastity_belt.get_index()):
		figure.move_child(wand,chastity_belt.get_index())
	var rope_frame := worn_rope or (upper_rope != null and upper_rope.crotch)
	# Both waist atlases include backing cloth. Keep it behind the exposed lead.
	if rope_frame or egg_lead.texture:
		if belt.get_index() > rings.get_index():
			figure.move_child(belt, rings.get_index())
	elif belt.get_index() < egg_layers[0].get_index():
		figure.move_child(belt, egg_layers[0].get_index())
	if rope_frame:
		belt.texture = UpperRope.crotch_frame(gear.level if worn_rope else upper_rope.grade)
	else:
		belt.texture = _belt_frame(Layers, &"belt", int(full), gear) if gear and gear.kind == Body.Binding.Kind.CROTCH_BELT else null

	var patch := "solo"
	if rope_frame:
		patch = "rope_%d" % (gear.level if worn_rope else upper_rope.grade)
	elif belt.texture:
		patch = "belt_%d" % gear.level
	if device and device.kind == Body.Binding.Kind.CLASSIC_INSERT: patch = "classic_" + patch
	insert_material.set_shader_parameter(&"garter", body.wears_garter())
	_sync_insert(device if standard_front and not chastity else null,patch,bool(worn & 1))
	var front_hands := figure.texture == UnboundArt
	garter.texture = _garter_frame(front_hands) if body.wears_garter() and not suited and not body.is_worn(Body.Binding.WAND) else null
	garter_material.set_shader_parameter(&"garter_pose", 2 if front_hands else 1)
	figure.sync_art(SuitFrontFit.mesh(SuitArt) if figure.texture == SuitArt else null)
	for layer: StandingLayer in [mark, ankle_stocks, arms, chest, bell_mount, rings, belt, chastity_belt, armbinder_front, garter, blindfold, collar]:
		layer.sync_art()
	if previous_art != figure.texture:
		# Type II changes the fitted canvas even when the panel size stays fixed.
		_fit_covered_waves()
		covered_waves.queue_redraw()
	gag.sync_art(WhiteCloth.band(WhiteCloth.FRONT) if gag.texture == ClothGag else null)
	_sync_rear_cloth()
	_sync_rear_face()
	_sync_eyes()

static func _egg_frame(column: int, row: int) -> AtlasTexture:
	var cell := Vector2i(column,row)
	if not egg_frames.has(cell):
		var frame := AtlasTexture.new()
		frame.atlas = EggAtlas
		frame.region = Rect2(column*260, row*348, 260, 348)
		frame.margin = Rect2(94,1152,402,2062)
		egg_frames[cell] = frame
	return egg_frames[cell]

func _sync_eggs(body: Body, hidden: bool, worn: int, rope_slots: int) -> void:
	egg_material.set_shader_parameter("middle_band",bool(worn & 2))
	egg_material.set_shader_parameter("behind_wand",body.is_worn(Body.Binding.WAND))
	var row := 2 if rope_slots & 2 else (1 if worn & 2 else 0)
	var any := false
	for i in egg_layers.size():
		var slot: StringName = Body.Binding.EGG_SLOTS[i]
		var item := body.binding_at(slot) if figure.texture != UnboundArt else null
		if item and (hidden or body.egg_blocked(slot) or (upper_rope and upper_rope.crotch)):
			covered_lower.append(item.motor)
		if hidden: item = null
		egg_motors[i] = item.motor if item else null
		egg_layers[i].texture = _egg_frame(i,row) if item else null
		egg_layers[i].sync_art()
		any = any or item != null
	egg_lead.texture = _egg_frame(3 if egg_motors[0] else 4,row) if any else null
	egg_lead.sync_art()
	if not any: return
	egg_material.set_shader_parameter(&"rope",row == 2)
	var mask := Vector2(1233,1269) if rope_slots & 1 else Vector2(1229,1273)
	egg_material.set_shader_parameter(&"upper_mask",mask if worn & 1 else Vector2.ZERO)
	_sync_lights()

func _sync_insert(device: Body.Binding, patch: String, thigh_band: bool) -> void:
	# Fabric and rope are baked into the patch. A second motor covers the LED.
	insert_motor = device.motor if device and not wand_motor else null
	insert_material.set_shader_parameter(&"upper_band", thigh_band)
	if not device:
		insert_layer.texture = null
	else:
		if not insert_frames.has(patch):
			var tex := AtlasTexture.new()
			tex.atlas = load("res://factory/art/insert_%s.png" % patch)
			tex.region = Rect2(0,0,208,208)
			tex.margin = Rect2(226,1080,454,2202)
			insert_frames[patch] = tex
		insert_layer.texture = insert_frames[patch]
	insert_layer.sync_art()
	_sync_insert_light()

func _sync_insert_light() -> void:
	var power := insert_motor.light if insert_motor and insert_motor.pulse_phase() >= 0.0 else 0.0
	insert_material.set_shader_parameter(&"insert_light", power)

func _sync_wand(body: Body, hidden: bool, worn: int, ropes: int) -> void:
	var item := body.binding_at(Body.Binding.WAND) if figure.texture != UnboundArt else null
	if hidden and item: covered_lower.append(item.motor)
	if hidden or not item:
		wand_motor = null
		wand.texture = null
	else:
		wand_motor = item.motor
		var strapped := body.wears_garter()
		if not wand_frames.has(strapped):
			var tex := AtlasTexture.new()
			tex.atlas = preload("res://factory/art/wand_strapped.png") if strapped else preload("res://factory/art/wand_plain.png")
			tex.region = Rect2(0,0,344,448)
			tex.margin = Rect2(74 if strapped else 66,1112,318,1962)
			wand_frames[strapped] = tex
		wand.texture = wand_frames[strapped]
		wand_material.set_shader_parameter("thigh_bands",worn & 3)
		wand_material.set_shader_parameter("thigh_ropes",ropes & 3)
	wand.sync_art()
	_sync_wand_light()

func _fit_covered_waves() -> void:
	covered_waves.transform = figure.surface.transform

func _draw_covered_waves() -> void:
	var offsets := PackedVector2Array([Vector2(-84,-60), Vector2(84,-60), Vector2(84,60), Vector2(-84,60)])
	# Use each painting's own coordinates, including the angled waist on type II.
	var centers := [Vector2(204,787), Vector2(499,774), Vector2(332,1191)]
	if figure.texture == SuitArt:
		centers = [SuitFrontFit.point(Vector2(209,720)), SuitFrontFit.point(Vector2(523,720)), SuitFrontFit.point(Vector2(332,1191))]
	elif figure.texture == SuitIIArt:
		centers = [Vector2(376,654), Vector2(660,642), Vector2(397,1048)]
	for center: Vector2 in centers:
		var corners := Transform2D(0.0, center) * offsets
		covered_waves.draw_primitive(corners, PackedColorArray([Color.WHITE]), offsets)

func _sync_covered_waves() -> void:
	var chest_pulse := Vector2.ZERO
	var lower_pulse := Vector2.ZERO
	if covered_ring:
		var phase := covered_ring.pulse_phase()
		if phase >= 0.0: chest_pulse = Vector2(phase, covered_ring.light)
	# The visible wand already draws a pulse here. Otherwise keep one pair of arcs.
	if not wand_motor or wand_motor.pulse_phase() < 0.0:
		for motor in covered_lower:
			if motor.light <= lower_pulse.y: continue
			var phase := motor.pulse_phase()
			if phase >= 0.0: lower_pulse = Vector2(phase, motor.light)
	covered_waves.visible = chest_pulse.y > 0.0 or lower_pulse.y > 0.0
	if covered_waves.visible:
		wave_material.set_shader_parameter(&"chest_wave", chest_pulse)
		wave_material.set_shader_parameter(&"lower_wave", lower_pulse)

func _sync_wand_light() -> void:
	var power := 0.0
	var wave := Vector2.ZERO
	var phase := wand_motor.pulse_phase() if wand_motor else -1.0
	if phase >= 0.0:
		wave = Vector2(phase, wand_motor.light)
		power = (0.55 + 0.45 * wand_motor.light) * (1.0 - smoothstep(0.2,0.7,phase))
	wand_material.set_shader_parameter(&"wand_light", power)
	wand_material.set_shader_parameter(&"wand_wave", wave)

func _sync_lights() -> void:
	var lights := Vector3.ZERO
	for i in egg_motors.size():
		if egg_motors[i]: lights[i] = egg_motors[i].light
	egg_material.set_shader_parameter(&"lights",lights)

func _belt_frame(sheet: SpriteFrames, animation: StringName, frame: int, binding: Body.Binding) -> Texture2D:
	if binding and binding.navy:
		return NavyLayers.get_frame_texture(animation, frame)
	return sheet.get_frame_texture(animation + "_black" if binding and binding.advanced else animation, frame)

func refresh_expression(body: Body) -> void:
	if fixed_outfit: return
	var actor := body.get_parent()
	mark.visible = actor != null and figure.texture in [BaseArt,UnboundArt] and actor.pleasure.marked
	var next := 0
	if _uses_shared_plates():
		next = maxi(0, actor.portrait_expression_tier()) if actor else clampi(body.restraint_count / 3,0,4)
	var stage: int = actor.hypnosis.tier() if actor and "hypnosis" in actor else 0
	_sync_visor(stage == 3)
	# The original peak expression takes precedence over the resting face.
	if actor and actor.pleasure.lock_left > 0.0:
		stage = 0
	elif stage == 3:
		next = 0
	if next == expression_tier and stage == hypnosis_tier:
		_sync_rear_face()
		return
	hypnosis_tier = stage
	_sync_rear_face()
	expression_tier = next
	eye_expression.texture = Expressions.get_frame_texture(&"eyes", next - 1) if next > 0 else null
	mouth_expression.texture = Expressions.get_frame_texture(&"mouth", next - 1) if next > 0 else null

	eye_expression.sync_art()
	mouth_expression.sync_art()
	_sync_eyes()

# Keep each message's face and equipment as they appeared when it was posted.
func message_face() -> Array[Texture2D]:
	if showing_home_outfit(): return [home_outfit]
	var tier := expression_tier
	# The expression plates are registered against the bound portrait's face.
	var layers: Array[Texture2D] = [suit_shell.surface.texture if suit_shell.texture else figure.surface.texture]
	if tier > 0:
		if not blindfold.visible:
			layers.append(Expressions.get_frame_texture(&"eyes", tier - 1))
		if not gag.visible:
			layers.append(Expressions.get_frame_texture(&"mouth", tier - 1))
	for overlay in [gag, blindfold, collar]:
		if overlay == collar and suit_shell.texture: continue
		if overlay.visible:
			if overlay.texture is AtlasTexture and overlay.surface.texture != overlay.texture.atlas:
				var frame: AtlasTexture = overlay.texture.duplicate()
				frame.atlas = overlay.surface.texture
				layers.append(frame)
			else:
				layers.append(overlay.texture)
	return layers

func _sync_eyes() -> void:
	var base_profile := 0 if figure.texture == UnboundArt else 1
	leg_material.set_shader_parameter(&"iris_centres", IRIS_CENTRES[base_profile])
	eyes_material.set_shader_parameter(&"iris_centres", IRIS_CENTRES[expression_tier + 1])
	for mat in [leg_material, eyes_material]:
		mat.set_shader_parameter(&"hypnosis_tier", hypnosis_tier)
	leg_material.set_shader_parameter(&"eye_profile", base_profile if not _eyes_hidden() and expression_tier == 0 else -1)
	eyes_material.set_shader_parameter(&"eye_profile", expression_tier + 1 if not _eyes_hidden() and expression_tier > 0 else -1)

func _clear_pointer() -> void:
	pointer_active = false
	recent_motion = Vector2.ZERO

func _in_sidebar(point: Vector2) -> bool:
	return framed and point.x >= get_global_transform_with_canvas().origin.x

func _gaze_radius() -> float:
	return clampf(get_global_transform_with_canvas().x.length() * size.x * 0.08, 10.0, 27.0)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if (event is InputEventMouseMotion and not event.relative.is_zero_approx()) or (event is InputEventMouseButton and event.pressed):
		if pointer_active and event is InputEventMouseMotion and _in_sidebar(pointer_position) and _in_sidebar(event.position):
			recent_motion = (recent_motion + (event.position - pointer_position) / _gaze_radius()).limit_length(1.0)
		else:
			recent_motion = Vector2.ZERO
		pointer_position = event.position
		pointer_active = true
		direction_active = false
	elif (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.20):
		for action: StringName in [&"move_west", &"move_east", &"move_north", &"move_south", &"stick_west", &"stick_east", &"stick_north", &"stick_south", &"ui_left", &"ui_right", &"ui_up", &"ui_down"]:
			if event.is_action_pressed(action):
				_clear_pointer()
				direction_active = true
				break

func _update_gaze(delta: float, surface: MeshInstance2D, eye_center: Vector2) -> void:
	var target := Vector2.ZERO
	var follow_rate := 10.0
	if pointer_active and get_viewport_rect().has_point(pointer_position):
		var eyes_at := surface.get_global_transform_with_canvas() * eye_center
		var offset := pointer_position - eyes_at
		if _in_sidebar(pointer_position):
			var radius := _gaze_radius()
			var direct := (offset / (Vector2.ONE * radius + offset.abs())).limit_length(1.0)
			# Distant controls still leave room for a glance following a short mouse stroke.
			var motion_weight := 0.55 * smoothstep(3.0 * radius, 6.0 * radius, offset.length())
			target = direct.lerp(recent_motion, motion_weight) * Vector2(1.35, 1.5)
			follow_rate = 18.0
		else:
			var span := maxf(54.0, surface.scale.x * 280.0)
			target = offset / (span + offset.length())
	elif direction_active:
		target = Input.get_vector("move_west", "move_east", "move_north", "move_south")
		var stick := Input.get_vector("stick_west", "stick_east", "stick_north", "stick_south")
		if stick.length_squared() > target.length_squared():
			target = stick
		if target.is_zero_approx():
			target = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	look = look.lerp(target, 1.0 - exp(-delta * follow_rate))
	recent_motion *= exp(-delta * 3.0)

func _standing_pose(delta: float) -> Vector4:
	# One 30 Hz Cubism track for both views. Settle the torso without freezing gaze.
	var standing: bool = is_instance_valid(suit_actor) and suit_actor.posture == suit_actor.Posture.STANDING
	suit_weight = move_toward(suit_weight, 1.0 if standing else 0.0, delta * 3.5)
	if upper_rope and not suit_shell.texture:
		suit_frame = fmod(idle_time * 30.0, suit_idle.size() - 1)
	elif suit_weight > 0.0:
		suit_frame = fmod(suit_frame + delta * 30.0, suit_idle.size() - 1)
	var first := floori(suit_frame)
	return suit_idle[first].lerp(suit_idle[first + 1], suit_frame - first) * suit_weight

func _advance_suit(delta: float) -> void:
	var pose := _standing_pose(delta)
	var rear := suit_back != null and suit_back.visible
	if rear:
		_update_gaze(delta, suit_back.surface, Vector2(395, 478))
	else:
		_update_gaze(delta, figure.surface, Vector2(332, 302))
	var covered := blindfold.visible if rear else _eyes_hidden()
	var gaze := Vector2.ZERO if covered or hypnosis_tier == 3 else look.limit_length()
	if rear:
		var mat := suit_back.surface.material as ShaderMaterial
		mat.set_shader_parameter(&"suit_pose", pose)
		mat.set_shader_parameter(&"look", gaze)
	else:
		if suit_shell.texture:
			suit_shell.surface.material.set_shader_parameter(&"suit_pose", pose)
		var active: Array = front_materials if suit_shell.texture else [leg_material, cloth_material, eyes_material, wave_material]
		for mat: ShaderMaterial in active:
			mat.set_shader_parameter(&"suit_pose", pose)
		for mat: ShaderMaterial in [leg_material, eyes_material]:
			mat.set_shader_parameter(&"look", gaze)

func _visible_bell() -> bool:
	return rings.texture == BellArt or (collar.visible and collar.texture == BellCollar)

func _bell_impulse(power: int) -> void:
	if not _visible_bell(): return
	bell_speed = clampf(bell_speed + (-1.0 if bell_speed < 0.0 else 1.0) * (4.0 + power * 3.5), -15.0, 15.0)

func _sync_shock_light() -> void:
	var state := Vector2(-1, 0)
	if shock_collar:
		state.x = shock_collar.strength if shock_collar.ready else 0
		state.y = shock_collar.flash / shock_collar.FLASH_TIME
	collar_material.set_shader_parameter(&"shock_state", state)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if shock_collar: _sync_shock_light()
	if egg_lead.texture: _sync_lights()
	if insert_motor: _sync_insert_light()
	if wand_motor: _sync_wand_light()
	if covered_ring or not covered_lower.is_empty(): _sync_covered_waves()
	if _visible_bell() and (bell_speed != 0.0 or bell_angle != 0.0):
		var t := minf(delta, 0.1)
		var old_angle := bell_angle
		var wobble := (bell_speed + 5.0 * old_angle) / 24.0
		bell_angle = exp(-5.0 * t) * (bell_angle * cos(24.0*t) + wobble * sin(24.0*t))
		bell_speed = (bell_speed * cos(24.0*t) - (601.0 * old_angle + 5.0 * bell_speed) * sin(24.0*t) / 24.0) * exp(-5.0*t)
		if absf(bell_angle) + absf(bell_speed) < 0.001:
			bell_angle = 0.0
			bell_speed = 0.0
		ring_material.set_shader_parameter(&"bell_angle", bell_angle if rings.texture == BellArt else 0.0)
		collar_material.set_shader_parameter(&"bell_angle", bell_angle)
	if ring_motor and rings.surface.visible:
		ring_material.set_shader_parameter(&"ring_light", ring_motor.light)
	if figure.texture == SuitIIArt or showing_home_outfit(): return
	if figure.texture == SuitArt or suit_shell.texture:
		_advance_suit(delta)
		return
	# Keep both views on the same idle phase, even if only one is drawn.
	idle_time = fmod(idle_time + delta, TorsoTurn.max_domain)
	if rope_back and rope_back.visible:
		var eyes: Vector4 = UpperRope.BACKS[upper_rope.back].eyes
		var pose := _standing_pose(delta)
		var head := Vector2(9.0 * pose.x, -2.5 * pose.z)
		_update_gaze(delta, rope_back.surface, Vector2(eyes.x + eyes.z, eyes.y + eyes.w) * 0.5 + head)
		var mat := rope_back.surface.material as ShaderMaterial
		if rear_cloth and rear_cloth.visible: rear_cloth.follow_head(eyes, head, pose)
		mat.set_shader_parameter(&"head_shift", head)
		mat.set_shader_parameter(&"suit_pose", pose)
		mat.set_shader_parameter(&"look", Vector2.ZERO if blindfold.visible or hypnosis_tier == 3 else look.limit_length())
		return
	if armbinder_motion and armbinder_motion.visible:
		armbinder_motion.advance_loop(delta)
		if rear_cloth and rear_cloth.visible:
			rear_cloth.material.set_shader_parameter(&"motion_frame", armbinder_motion.shader_material.get_shader_parameter(&"motion_frame"))
		return
	if unbound_back and unbound_back.visible:
		unbound_back.advance_loop(delta)
		_update_gaze(delta, unbound_back, Vector2(671, 530))
		unbound_back.shader_material.set_shader_parameter(&"back_look", Vector2.ZERO if _visor_worn or hypnosis_tier == 3 else look.limit_length())
		return
	_update_gaze(delta, figure.surface, Vector2(332, 302))
	var phase := idle_time * TAU / 14.0
	var turn := TorsoTurn.sample(idle_time)
	leg_material.set_shader_parameter("calf_shift", CalfShift.sample(fmod(idle_time, CalfShift.max_domain)))
	var idle := Vector2(0.65 * sin(phase * 2.0) + 0.20 * sin(phase), sin(phase * 3.0))
	var follow := _chest_follow(Vector2(idle.x + 0.22 * turn, -idle.y), delta)
	for mat: ShaderMaterial in front_materials:
		mat.set_shader_parameter(&"idle_pose", idle)
		mat.set_shader_parameter(&"torso_turn", turn)
		mat.set_shader_parameter(&"chest_offset", follow)
	for mat: ShaderMaterial in [eyes_material, leg_material]:
		mat.set_shader_parameter(&"look", Vector2.ZERO if hypnosis_tier == 3 else look)

func _chest_follow(target: Vector2, delta: float) -> Vector2:
	# Closed-form damped spring around the moving rib cage, in portrait pixels.
	var lag := chest_position - target
	var decay := exp(-4.2 * delta)
	var wave := sin(5.6 * delta) / 5.6
	var hold := cos(5.6 * delta)
	chest_position = target + decay * (lag * hold + (chest_velocity + lag * 4.2) * wave)
	chest_velocity = decay * (chest_velocity * hold - (lag * 49.0 + chest_velocity * 4.2) * wave)
	return ((chest_position - target) * Vector2(46.0, 29.0)).clamp(Vector2(-8, -8), Vector2(8, 8))

func _draw() -> void:
	if not framed:
		return
	var paper := Color("#484977")
	var lilac := Color("#797ca9")
	var edge := Color("#f3ecfd60")
	# Adjacent gradient bands must not overlap when the HUD is translucent.
	var previous := paper
	for i in range(1,9):
		var t := i / 8.0
		var next := paper.lerp(lilac,t).lerp(Color("#b4a7d9"),sin(t*PI)*.50)
		preload("res://factory/night_ui.gd").wash(self,Rect2(0,size.y*(i-1)/8.0,size.x,size.y/8.0),previous,next,true)
		previous = next
	var center := Vector2(size.x * 0.5, size.y * 0.32)
	for i in 64:
		var axis := Vector2.from_angle(TAU*i/64)
		draw_line(center+axis*size.x*.64,center+axis*(size.x*.64+(8 if i%4==0 else 4)),edge,1,true)
	for point in [Vector2(.14,.18),Vector2(.83,.32),Vector2(.12,.60),Vector2(.81,.84),Vector2(.22,.88)]:
		preload("res://factory/interface_finish.gd").spark(self,size*point,7,Color("#fff9e3d9"))
	for radius: float in [size.x * 0.63, size.x * 0.69, size.x * 1.3]:
		draw_arc(center, radius, 0, TAU, 160, edge, 1, true)
	draw_line(Vector2(0, size.y * 0.75), Vector2(size.x, size.y * 0.52), edge, 1, true)
	draw_line(Vector2(0, size.y * 0.77), Vector2(size.x, size.y * 0.54), edge, 1, true)
	var rim := Rect2(Vector2(9, 9), size - Vector2(18, 18))
	draw_rect(rim, Color("#ffffff73"), false, 1)
	var gold := preload("res://factory/interface_finish.gd").Gold
	for d in [Vector2.ONE, Vector2(-1,1), Vector2(1,-1), -Vector2.ONE]:
		var corner: Vector2 = rim.get_center()-rim.size*.5*d
		draw_line(corner, corner + Vector2(d.x * 17, 0), gold, 2)
		draw_line(corner, corner + Vector2(0, d.y * 17), gold, 2)
