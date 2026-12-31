extends "res://tools/verify_touch.gd"

const Portrait := preload("res://factory/portrait_panel.gd")
const Binding := State.Binding
const Suit := Binding.SUIT_FRONT
const Eyes := &"eyes"

func _slide(slider: VSlider, fraction: float) -> void:
	var box := slider.get_global_rect()
	var start := Vector2(box.get_center().x, box.position.y + 9.0)
	var target := Vector2(start.x, box.end.y - 9.0 - (box.size.y - 18.0) * fraction)
	finger(0,start,true)
	drag(0,target)
	finger(0,target,false)
	await process_frame

func _face_layers(panel: Portrait) -> Array:
	# Recolored atlas frames can be fresh objects with identical registered art.
	return panel.message_face().map(func(layer: Texture2D):
		return [layer.atlas, layer.region, layer.margin] if layer is AtlasTexture else [layer])

func run() -> void:
	change_scene_to_file(preload("res://factory/save_slots.gd").DEBUG_MAP)
	await scene_changed
	await physics_frame
	var body: Portrait.Body = current_scene.player.body
	var console = current_scene.get_node("Overlay/Location").console
	var panel: Portrait = console.portrait
	var suit: VSlider = console.suit_slider
	var mask: VSlider = console.blindfold_slider
	check(not console.opacity_rail.visible, "no empty slider rows")
	body.equip_binding(Suit,Binding.Kind.LATEX_SUIT)
	check(suit.is_visible_in_tree() and not mask.is_visible_in_tree(), "suit only")
	suit.value = 0
	check(panel.figure.texture == Portrait.BaseArt and not panel.suit_shell.visible and not panel.arms.texture, "no fictitious arm harness when the suit alone fades")
	suit.value = 100
	body.remove_binding(Suit)
	body.equip_binding(Eyes,Binding.Kind.BLINDFOLD)
	check(mask.is_visible_in_tree() and not suit.is_visible_in_tree(), "blindfold only")
	body.equip_binding(&"mid_thigh")
	body.equip_binding(&"ankle",Binding.Kind.ANKLE_SHACKLES)
	body.equip_binding(&"armbinder")
	body.equip_binding(&"neck")
	body.equip_binding(Suit,Binding.Kind.LATEX_SUIT,false,true)
	await process_frame
	await process_frame
	var outer := body.binding_at(Suit)
	var legs := body.binding_at(&"mid_thigh")
	var level := body.trait_of("blinded")
	var message := _face_layers(panel)
	check(panel.figure.texture == Portrait.SuitArt and not panel.eye_expression.visible, "opaque default")
	check(suit.is_visible_in_tree() and mask.is_visible_in_tree(), "independent controls")
	var bounds := panel.get_global_rect()
	for slider: VSlider in [mask,suit]:
		var box := slider.get_global_rect()
		check(bounds.encloses(box) and box.size.y > box.size.x and box.size.x >= 34 and bounds.end.x - box.end.x <= 4, "vertical opacity control at right edge")
	check(mask.get_global_rect().end.y < suit.get_global_rect().position.y, "eye and suit have distinct touch zones")
	check(panel.size.is_equal_approx(console.Playfield.portrait_size(console.size, console.portrait_flip.size.y)), "sliders preserve full portrait height")
	var fitted := panel.figure.surface.mesh
	var original := panel.StandingLayer._build(Portrait.SuitArt)
	check(fitted != original, "type I uses fitted mesh")
	var fit := Portrait.SuitFrontFit
	check(fit.point(Vector2(332,302)).is_equal_approx(Vector2(332,302)), "fitting preserves eyes")
	check(fit.point(Vector2(550,760)).x < 533 and fit.point(Vector2(540,1350)).x < 520, "chest and thighs align with lining")
	for x in [110,550]:
		var last := fit.point(Vector2(x,900))
		var smooth := true
		for row in range(924,1360,24):
			var pt := fit.point(Vector2(x,row))
			if pt.y <= last.y or absf(pt.x-last.x)>4.0: smooth = false
			last = pt
		check(smooth, "continuous waist to thigh contour")
	await _slide(suit,0.5)
	check(absf(panel.suit_shell.modulate.a - 0.5) < 0.03 and panel.suit_shell.visible and mask.value == 100, "touch drag changes only outer fabric")
	check(panel.suit_shell.surface.mesh == fitted and panel.figure.surface.mesh == original, "same fitted shell with unshifted lining")
	check(not console.sheet.backdrop.visible and not paused, "drag does not inspect portrait")
	check(panel.collar.visible and panel.collar.get_index() < panel.suit_shell.get_index(), "collar beneath shell")
	check(_face_layers(panel) == message, "message portraits stay opaque")
	check(panel.armbinder_front.texture != null and panel.leg_material.get_shader_parameter("cuff_pose") == 7, "inner shoulder and ankle plates")
	check(panel.leg_material.get_shader_parameter("worn_slots") & 2 != 0, "thigh restraint underneath")
	check(not panel.leg_material.get_shader_parameter("suit_footprint"), "inner plates keep native UVs")
	await _slide(mask,0.25)
	check(absf(panel.blindfold.modulate.a - 0.25) < 0.03 and panel.eye_expression.visible and suit.value > 45, "separate blindfold and expression")
	var prior := suit.value
	tap(console.portrait_flip)
	await process_frame
	check(panel.suit_back.visible and not console.opacity_rail.visible and panel.suit_back.modulate.a == 1, "rear remains opaque")
	tap(console.portrait_flip)
	await process_frame
	check(panel.figure.visible and suit.is_visible_in_tree() and suit.value == prior and panel.suit_shell.visible, "front keeps opacity")
	mask.value = 0
	suit.value = 0
	check(_face_layers(panel) == message, "transparent blindfold stays on the message portrait")
	check(panel.eye_expression.visible and not panel.suit_shell.visible and panel.blindfold.modulate.a == 0, "fully transparent")
	check(body.binding_at(Suit) == outer and outer.locked_at(Suit) and body.trait_of("blinded") == level and level > 0, "locks and vision unchanged")
	check(body.binding_at(&"mid_thigh") == legs and body.covered_by_suit(&"mid_thigh") and not body.take_off(&"mid_thigh"), "visual reveal cannot remove equipment")
	mask.value = 100
	suit.value = 100
	check(not panel.eye_expression.visible and panel.figure.texture == Portrait.SuitArt and not panel.suit_shell.texture, "return to opaque rendering")
	suit.value = 30
	body.remove_binding(Suit)
	check(not suit.is_visible_in_tree() and not panel.suit_shell.visible and not panel.leg_material.get_shader_parameter("suit_enabled"), "removing suit clears shell and rig")
	body.equip_binding(Suit,Binding.Kind.LATEX_SUIT_II)
	check(panel.figure.texture == Portrait.SuitIIArt and not suit.is_visible_in_tree() and not panel.suit_shell.visible, "type II unchanged")
	body.remove_binding(Eyes)
	check(not console.opacity_rail.visible, "cleanup after removing blindfold")
	unload_current_scene()
	await process_frame
	print("PORTRAIT OPACITY ",checks," checks ",errors," errors")
	quit(int(errors > 0))
