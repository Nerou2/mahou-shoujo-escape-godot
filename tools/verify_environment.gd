extends "res://tools/verify_touch.gd"

const MapSave = preload("res://factory/save_slots.gd")
const Prop = preload("res://pixel_top/furnishing.gd")
const Terms = preload("res://factory/terms.gd")
const B = State.Binding
const Points = [&"wrist", &"mid_thigh", &"mid_calf", &"ankle"]

func check_plug(p, sheet, seat: Vector2) -> void:
	const Core := B.PLUG_CORE
	var strip = sheet.effects
	p.body.equip_binding(&"mouth", B.Kind.MOUTH_PLUG)
	check(p.body.is_worn(Core), "plug: core installed")
	p.apply_fitted_posture(p.Posture.STANDING, seat)
	check(p.surface_bonus_at(&"mouth").y == 2 and p.surface_bonus_at(Core) == Vector2i.ZERO, "plug: only exterior touches friction pad")
	var bed = current_scene.bed
	p.apply_fitted_posture(p.Posture.STANDING, bed.to_global(bed.corners[0]) + Vector2.UP * 10)
	check(p.has_sharp_corner(&"mouth") and not p.has_sharp_corner(Core), "plug: only exterior receives bed corner support")
	check(p.equipment_stats_at(Core).z == 0 and p.environment_at(Core) == Vector2i.ZERO, "plug: no corner bonus in readout")
	check(p.escape.start(Core, Method.STRUGGLE) and p.escape.balance.strength == p.personal_strength_at(Core, true), "plug: struggle ignores corner")
	p.escape.cancel()
	current_scene.get_node("Overlay/Location/StruggleTrial")._close()
	var hatch: Prop = current_scene.scenery.filter(func(prop): return prop is Prop and prop.kind == "service").front()
	p.apply_fitted_posture(p.Posture.SUPINE, hatch.to_global(hatch.extent * 0.5 - Vector2(2,2)))
	check(p.has_protruding_screw(&"mouth") and not p.has_protruding_screw(Core), "plug: only exterior receives screw support")
	check(p.struggle_strength_at(Core) == p.personal_strength_at(Core, true), "plug: no screw bonus to struggle")
	strip._refresh()
	check(strip._contact_detail(strip.Id.SCREW) == sheet.names_by_point[&"mouth"], "plug: status only credits exterior")
	p.body.remove_binding(&"mouth")

func run() -> void:
	set_meta(Terms.DRAFT_SEED,1493757781)
	seed(9876)
	change_scene_to_file(MapSave.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var b = p.body
	var sheet = current_scene.get_node("Overlay/Location/BodyInspector")
	var strip = sheet.effects
	var id = strip.Id
	var shoe = B.new(B.Kind.HIGH_HEELS)
	shoe.has_lock = true
	check(not b.allows_active(shoe,Method.SLIP,0,false), "locked shoe cannot receive slip support")
	shoe.has_lock = false
	check(b.allows_active(shoe,Method.SLIP,0,false) and not b.allows_active(shoe,Method.SLIP), "fit still applies to the action")
	var objects := {}
	for prop in current_scene.scenery:
		if prop is Prop and prop.has_leverage(): objects[prop.kind] = prop
	check(objects.size() == Prop.Surface.FACES.size(), "all room fixtures present")
	for key in b._worn.keys(): b.remove_binding(key)
	b.primary_family = B.Family.LEATHER
	p.build.points = Vector3i(4,0,0)
	p.build.skills = {}
	for slot in Points: b.equip_binding(slot,B.Kind.BELT,false,false,false,false,.55)
	var desk: Prop = objects["sewing-bench"]
	var seat := desk.global_position + Vector2.UP * (desk.extent.y*.5 + 10.0)
	p.marker.global_rotation = 0
	var found: Array = []
	for pose in [p.Posture.STANDING,p.Posture.CROUCHING,p.Posture.SITTING,p.Posture.SUPINE]:
		p.apply_fitted_posture(pose,seat)
		var hits := 0
		for i in Points.size():
			var key: StringName = Points[i]
			var extra: int = p.surface_bonus_at(key).y
			if extra == 2: hits |= 1<<i
			check(p.slip_dexterity_at(key) == p.dexterity_at(key)+extra, "local slip only")
			check(p.escape.can_start(key, Method.SLIP) == (extra == 2), "threshold follows contact " + str([pose,key,extra]))
			sheet._select(key)
			check(sheet.slip.disabled == (extra == 0), "action follows threshold")
			check(sheet.slip.tooltip_text.contains("58%" if extra else "50%"), "threshold readout")
		found.append(hits)
		strip._refresh()
		check(strip.buttons[id.FRICTION].visible == (hits != 0), "support follows posture")
		if hits:
			strip._hover(id.FRICTION,true)
			check(strip.caption.text.contains("滑脱灵巧 +2"), "status reports the local stat")
			for i in Points.size():
				check(strip.caption.text.contains(sheet.names_by_point[Points[i]]) == bool(hits & (1<<i)), "status part list " + str([pose,Points[i],strip.caption.text]))
		else:
			check(strip.hovered != id.FRICTION and strip.contact_marks.is_empty(), "lost contact clears hover and all slot marks")
	check(found == [3,0,4,12], "rear medium, four postures " + str(found))
	var point := &"ankle"
	strip._hover(id.FRICTION,false)
	var foot: B = b.binding_at(point)
	var before := foot.slip_durability
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	sheet.slip.pressed.emit()
	check(p.escape.slip_round != null and p.escape.slip_round.dexterity == 2, "real HUD starts assisted slip")
	p.marker.global_rotation = PI
	p.escape.advance(.02)
	check(not p.escape.target and foot.slip_durability == before, "lost contact cancels unfunded attempt")
	trial._close()
	p.marker.global_rotation = 0
	foot.set_fit(.4)
	b.settle_equipment(false)
	var worn := foot.slip_durability
	check(p.escape.start(point,Method.SLIP), "loose channel")
	p.escape.advance(.1)
	var assisted := worn - foot.slip_durability
	p.escape.cancel()
	foot.set_fit(.4)
	p.marker.global_rotation = PI
	check(p.escape.start(point,Method.SLIP), "ordinary channel")
	p.escape.advance(.1)
	check(assisted > worn - foot.slip_durability and worn > foot.slip_durability, "assisted channel faster")
	p.escape.cancel()
	p.marker.global_rotation = 0
	p.apply_fitted_posture(p.Posture.STANDING,seat)
	var wrist: B = b.binding_at(&"wrist")
	wrist.assist_hook = current_scene
	check(p.slip_dexterity_at(&"wrist") == p.dexterity_at(&"wrist"), "hook supersedes friction")
	wrist.assist_hook = null
	p.global_position = seat + Vector2.UP*15
	check(p.surface_bonus_at(&"wrist") == Vector2i.ZERO, "out of reach")
	strip._refresh()
	check(not strip.buttons[id.FRICTION].visible, "no friction icon after leaving")
	for spec in [["file-rack",0,3],["robot-jig",3,0],["workbench",2,0]]:
		var face: Prop.Surface = objects[spec[0]].surface
		var site := face.to_global(face.strip.get_center())
		p.apply_fitted_posture(p.Posture.STANDING,site+Vector2.DOWN*face.normal*10)
		p.marker.global_rotation = 0 if face.normal < 0 else PI
		check(p.surface_bonus_at(&"wrist") == Vector2i(spec[1],spec[2]), "surface "+str(spec))
		strip._refresh()
		var status: int = id.LIP if spec[2] else (id.CORNER if spec[1]==2 else id.ROUGH)
		check(strip.buttons[status].visible, "support icon "+str(spec))
		strip._hover(status,true)
		check(strip.caption.text.contains(sheet.names_by_point[&"wrist"]), "credited part "+str(spec))
		strip._hover(status,false)
		check(p.struggle_strength_at(&"wrist") >= p.personal_strength_at(&"wrist",true)+spec[1], "effective strength")
		p.global_position = site-Vector2.DOWN*face.normal*10
		check(p.surface_bonus_at(&"wrist") == Vector2i.ZERO, "far face "+str(spec))
	for slot in Points: b.remove_binding(slot)
	check_plug(p, sheet, seat)
	b.primary_family = B.Family.ROPE
	b.equip_binding(&"wrist")
	b.equip_binding(point)
	var sink: Prop = objects["wash-sink"]
	p.marker.global_rotation = 0
	p.apply_fitted_posture(p.Posture.STANDING,sink.global_position + Vector2.DOWN*(sink.extent.y*.5+9))
	p.advance_condition(.01)
	check(b.binding_at(point).wet_left==60 and b.binding_at(&"wrist").wet_left==0, "water touches only the exposed ground segment")
	strip._refresh()
	check(strip.buttons[id.WET].visible, "wet icon")
	strip.buttons[id.WET].set_pressed_no_signal(true)
	strip.buttons[id.WET].pressed.emit()
	check(strip.caption.text.contains("脚踝 60 秒") and not strip.caption.text.contains("手腕"), "timer attributed to wet part")
	p.apply_fitted_posture(p.Posture.STANDING,seat)
	p.advance_condition(.5)
	check(is_equal_approx(b.binding_at(point).wet_left,59.5), "drying away from sink")
	b.update_wet_ropes(2,Callable())
	strip._refresh()
	check(strip.caption.text.contains("脚踝 58 秒"), "live wet timer")
	b.update_wet_ropes(58,Callable())
	strip._refresh()
	check(not strip.buttons[id.WET].visible and strip.selected == -1, "dry clears pinned timer")
	print("ENVIRONMENT ",checks," checks ",errors," errors")
	quit(int(errors > 0))
