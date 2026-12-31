extends "res://tools/verify_touch.gd"

const Slots = preload("res://factory/save_slots.gd")
const Thigh := &"mid_thigh"

func run() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var gate = current_scene.cell_gate
	for slot in p.body._worn.keys():
		p.body.remove_binding(slot)
	p.body.equip_binding(Thigh, State.Binding.Kind.BELT)
	var outward: Vector2 = gate.face_normal()
	var along := Vector2.RIGHT.rotated(gate.global_rotation)
	var handle: Vector2 = gate.interaction_point()
	var start: Vector2 = handle + outward * 11
	gate.has_lock = true
	for side in [-1, 1]:
		var at: Vector2 = gate.interaction_point(side) + outward * (side * 11)
		p.apply_fitted_posture(p.Posture.STANDING, at)
		check(gate.supports_part(p, Thigh) and p.has_sharp_corner(Thigh), "locked pull on the selected side")
		check(p.struggle_strength_at(Thigh) >= p.personal_strength_at(Thigh, true) + p.CORNER_STRENGTH, "corner reaches struggle calculation")
		p.apply_fitted_posture(p.Posture.CROUCHING, at)
		check(not gate.supports_part(p, Thigh), "crouching lowers the thigh below the pull")
	p.apply_fitted_posture(p.Posture.STANDING, handle - outward * 13)
	gate.double_sided_handle = false
	check(not gate.supports_part(p, Thigh), "cannot reach across a single-sided door")
	gate.double_sided_handle = true
	p.apply_fitted_posture(p.Posture.STANDING, handle + outward * 20)
	check(not gate.supports_part(p, Thigh), "handle beyond reach")
	p.apply_fitted_posture(p.Posture.STANDING, start)
	gate.round_knob = true
	check(not gate.supports_part(p, Thigh), "round knob has no edge")
	gate.round_knob = false
	check(gate.unlock() and not gate.supports_part(p, Thigh), "unlocked unbraced pull loses support")
	p.global_position = start + along * 4
	check(gate.supports_part(p, Thigh), "pushing into closed stop")
	p.marker.global_rotation = gate.global_rotation
	check(gate.grab(p) and not gate.supports_part(p, Thigh), "operating the pull excludes leverage")
	gate.release_grip()
	p.global_position = start - along * 4
	check(not gate.supports_part(p, Thigh), "pushing away from closed stop")
	gate._slide_by(gate.TRAVEL * 0.5, p)
	p.global_position = gate.interaction_point() + outward * 11 + along * 4
	check(not gate.is_closed() and not gate.supports_part(p, Thigh), "partial travel does not brace")
	gate.has_lock = true
	check(not gate.supports_part(p, Thigh), "enemy bypass with lock flag still set")
	gate.has_lock = false
	check(gate.open_for_enemy(p), "open to second stop")
	p.global_position = gate.interaction_point() + outward * 11 + along * 4
	check(not gate.supports_part(p, Thigh), "pushing away from open stop")
	p.global_position -= along * 8
	check(gate.supports_part(p, Thigh), "pushing into open stop")
	gate.break_panel()
	check(not gate.supports_part(p, Thigh), "breach removes the support")
	for door in [current_scene.get_node("Doors/Storage"), current_scene.exit_gate]:
		p.global_position = door.interaction_point() + door.face_normal() * 11
		door.has_lock = true
		check(not door.supports_part(p, Thigh), "no sharp pull on swing or card door")
	print("DOOR LEVERAGE ", checks, " checks ", errors, " failures")
	unload_current_scene()
	await process_frame
	quit(int(errors > 0))
