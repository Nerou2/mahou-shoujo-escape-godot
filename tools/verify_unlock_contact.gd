extends "res://tools/verify_touch.gd"

const Spell := preload("res://player/spell.gd")
const Advanced := preload("res://player/remote_spell.tres")
var stage
var actor
var gate

func bind_stage() -> void:
	stage = current_scene
	actor = stage.player
	gate = stage.cell_gate

func place(units: float) -> void:
	actor.apply_fitted_posture(actor.Posture.STANDING, gate.interaction_point() + gate.face_normal() * units)
	actor.marker.global_rotation = gate.global_rotation
	actor.force_update_transform()
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()

func check_contact() -> void:
	place(12)
	await physics_frame
	check(stage.spell_lock_in_reach(gate), "contact: touch locked cell door")
	for spell in [actor.UNLOCK, Advanced]:
		check(actor.unlock_cost(spell, &"", gate) == 30, "contact: shared price")
		actor.mana = 100
		check(actor.cast_spell(spell, &"", gate) == Spell.Result.STARTED and actor.mana == 70, "contact: paid once")
		place(80)
		if actor.casting: actor._advance_cast(10)
		check(not actor.casting and gate.has_lock and actor.cooldown_left(spell) == 0, "contact: walking away cancels both spells")
		place(12)
	actor.body.equip_binding(&"eyes")
	check(actor.body.blindfold_level > 0 and actor.unlock_cost(Advanced, &"", gate) == 30, "contact: no sight needed")
	actor.body.equip_binding(&"fingers", State.Binding.Kind.FINGER_CUFFS)
	check(actor.unlock_cost(Advanced, &"", gate) == actor.LockBlock.BLINDFOLD, "range: blindfold at arm's length")
	actor.body._remove_binding(&"eyes")
	actor.mana = 100
	check(actor.cast_spell(actor.UNLOCK, &"", gate) == Spell.Result.NO_TARGET and actor.mana == 100, "contact: finger cuffs block door")
	check(actor.unlock_cost(Advanced, &"", gate) == 48, "range: round up at 0.3 m")
	check(actor.unlock_cost(Advanced, &"fingers") == 45, "range: self costs 1.5 times")
	check(actor.cast_spell(Advanced, &"fingers") == Spell.Result.STARTED and actor.mana == 55, "range: self without hands")
	actor.body.equip_binding(&"eyes")
	if actor.casting: actor._advance_cast(10)
	check(not actor.casting and actor.body.is_worn(&"fingers") and actor.mana == 55, "range: blindfold interrupts self cast without refund")
	actor.body._remove_binding(&"eyes")
	check(actor.cast_spell(Advanced, &"fingers") == Spell.Result.STARTED, "range: restart self unlock")
	stage.get_node("Overlay/Location/BodyInspector")._cancel_action()
	check(not actor.casting and actor.mana == 32.5 and actor.body.is_worn(&"fingers"), "range: manual equipment cancel refunds half of 45")
	actor.body._remove_binding(&"fingers")

func check_range() -> void:
	place(160)
	await physics_frame
	var old_zoom: Vector2 = stage.camera.zoom
	var old_bias: Vector2 = stage.camera.position
	stage.camera.zoom *= 3.0
	stage.camera.position /= 3.0
	stage.camera.force_update_scroll()
	check(actor.unlock_cost(Advanced, &"", gate) == actor.LockBlock.SIGHT, "range: offscreen lock rejected")
	# Widen the headless viewport so both distance samples are in sight.
	stage.camera.zoom = old_zoom * 0.30
	stage.camera.position = old_bias / 0.30
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	check(actor.unlock_cost(Advanced, &"", gate) == actor.LockBlock.SIGHT, "range: room wall occludes lock even on screen")
	# The corridor side has an unobstructed four-metre diagonal.
	actor.global_position = gate.interaction_point(-1) - gate.face_normal().rotated(0.6) * 160
	actor.force_update_transform()
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	check(actor.unlock_cost(Advanced, &"", gate) == 75, "range: 4 m costs 75")
	place(80)
	await physics_frame
	check(actor.unlock_cost(Advanced, &"", gate) == 60, "range: 2 m costs 60")
	actor.mana = 59
	check(actor.cast_spell(Advanced, &"", gate) == Spell.Result.NO_MANA and actor.mana == 59, "range: insufficient mana")
	check(actor.cast_spell(actor.UNLOCK, &"", gate) == Spell.Result.NO_TARGET and actor.mana == 59, "range: basic rejected")
	stage.aimed_spell = Advanced
	var at: Vector2 = stage.get_canvas_transform() * gate.handle_toward(actor.global_position)
	finger(0, at, true)
	drag(0, at)
	stage._update_area_preview()
	check(stage.area_aim.visible and not stage.area_aim.valid and stage.area_aim.lock_cost == 60, "range: low mana reticle")
	actor.mana = 60
	stage._update_area_preview()
	check(stage.area_aim.valid and stage.area_aim.lock_cost == 60, "range: affordable reticle")
	await process_frame
	finger(0, at, false)
	check(actor.casting == Advanced and actor.mana == 0 and not stage.aimed_spell, "range: release casts at displayed price")
	place(40)
	if actor.casting: actor._advance_cast(0.1)
	check(actor.casting == Advanced and actor._paid_mana == 60, "range: no repricing during cast")
	place(160)
	if actor.casting: actor._advance_cast(10)
	check(gate.has_lock and not actor.casting and not stage.lock_visible(gate) and actor.mana == 0, "range: lost target interrupts without refund")
	stage.camera.zoom = old_zoom
	stage.camera.position = old_bias
	place(40)

func check_saved_cast() -> void:
	actor.mana = 100
	check(actor.cast_spell(Advanced, &"", gate) == Spell.Result.STARTED, "range: begin saved cast")
	if not actor.casting: return
	var data: Dictionary = bytes_to_var(var_to_bytes(State.capture(stage)))
	check(data.has("cast") and data.cast.get("_cast_remote_unlock", false) and data.cast._paid_mana == 53, "range: save includes price and route")
	if not data.has("cast"): return
	for route in ["cancel", "finish", "legacy"]:
		var legacy: bool = route == "legacy"
		if legacy:
			data.cast.erase("_cast_remote_unlock")
			data.cast._paid_mana = 30
		if not State.Slots.load_run(self, data):
			check(false, "range: load cast")
			return
		await scene_changed
		await physics_frame
		bind_stage()
		check(actor.casting == Advanced and actor._cast_remote_unlock and actor._paid_mana == (30 if legacy else 53), "range: restore paid cast")
		var before: float = actor.mana
		if route == "cancel":
			place(12)
			stage.get_node("Overlay/Location")._interrupt_action()
			check(not actor.casting and gate.has_lock and actor.mana == before + 26.5, "range: refund uses saved price after moving closer")
			continue
		if actor.casting: actor._advance_cast(10)
		check(not gate.has_lock and actor.mana == before, "range: finish with no second deduction")

func run() -> void:
	seed(31415)
	change_scene_to_file(State.Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	bind_stage()
	for part in actor.body._worn.keys(): actor.body._remove_binding(part)
	gate.has_lock = true
	await check_contact()
	await check_range()
	await check_saved_cast()
	unload_current_scene()
	await create_timer(0.3).timeout
	print("UNLOCK CONTACT ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
