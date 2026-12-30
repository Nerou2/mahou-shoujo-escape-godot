extends "res://tools/verify_box_interaction.gd"

const Pose = preload("res://player/player.gd").Posture
const Slots = preload("res://player/inventory.gd").Slot

func setup_stage() -> void:
	# The starting room has a clear lane in front of the low drawer.
	seed(31415)
	change_scene_to_file(State.Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	stage = current_scene
	actor = stage.player
	panel = stage.contents_panel
	hud = stage.get_node("Overlay/Location")
	for part in actor.body._worn.keys(): actor.body._remove_binding(part)
	actor.inventory.select(Slots.LEFT_HAND)
	check(not actor.body.has_bindings(), "quick open: free actor")

func approach(door, posture := Pose.STANDING) -> void:
	actor.marker.global_rotation = door.global_rotation
	actor.apply_fitted_posture(posture, door.interaction_point() + door.face_normal() * 9)
	actor.force_update_transform()
	await physics_frame
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	await refresh()
	check(stage.interaction_target() == door and hud.prompt_target == door, "quick open: handle in reach")

func prepare_box(table: bool, posture := Pose.STANDING) -> void:
	await setup_stage()
	box = stage.containers.filter(func(b): return b.table != null if table else b.room == stage.Rooms.START and b.kind == "toolbox" and not b.table).front()
	box.loot.assign([stage.Loot.tool(1), stage.Loot.tool(4)])
	await approach(box.door, posture)

func tap_interact() -> void:
	press(KEY_E)
	press(KEY_E, false)

func wait_open(door, label: String) -> bool:
	var before: Vector2 = door.interaction_point()
	var intermediate := false
	var held := false
	for tick in 180:
		await physics_frame
		held = held or door.is_gripped()
		if not before.is_equal_approx(door.interaction_point()) and not door.opened: intermediate = true
		if door.opened and not door.is_gripped(): break
	await refresh()
	check(held and intermediate, label + ": grip and move the panel over multiple frames")
	check(door.opened and not door.is_gripped() and actor.inventory.handle_slot < 0, label + ": finish open and release")
	return door.opened and not door.is_gripped()

func take_row(item, keyboard := false) -> void:
	if keyboard: tap_interact()
	else: tap(panel.buttons[item])
	check(stage._hold_item == item and box.loot.has(item), "quick open: row tap starts a timed pickup")
	check(is_equal_approx(stage._hold_duration(box,stage._hold_slot),.42*actor.action_time_factor()), "quick open: free search keeps a short action bar")
	for tick in 90:
		await physics_frame
		if not stage.hold_target: break
	await refresh()
	check(not box.loot.has(item) and not stage.hold_target, "quick open: pickup completes after release")

func check_drawer(start: int, leave: bool) -> void:
	await prepare_box(false, start)
	var first = box.loot.front()
	var last = box.loot.back()
	tap_interact()
	if start == Pose.STANDING:
		check(actor.posture_target == Pose.CROUCHING, "quick open: tap starts crouching")
	if not await wait_open(box.door, "quick drawer"): return
	check(actor.posture == Pose.CROUCHING and actor.posture_target < 0, "quick open: stay low for contents")
	check(box.opened_once and stage.total == 1 and box.loot == [first, last], "quick open: credit once without taking")
	check(panel.source == box and panel.selected == first and stage.interaction_target() == box, "quick open: selectable contents")
	if panel.source != box: return
	if leave:
		press(KEY_S)
		for tick in 120:
			await physics_frame
			if panel.source != box: break
		press(KEY_S, false)
		check(panel.source != box and box.loot == [first, last], "quick open: walking away keeps stock")
	else:
		await take_row(last)
		check(actor.inventory.item_at(Slots.LEFT_HAND) == last and box.loot == [first], "quick open: take only selected row")
		check(actor.posture == Pose.CROUCHING and actor.posture_target < 0, "quick open: no rise between rows")
		if not panel.buttons.has(first): return
		await take_row(first, true)
		check(actor.inventory.item_at(Slots.RIGHT_HAND) == first and box.searched and not panel.visible, "quick open: final row clears list")
	for tick in 120:
		await physics_frame
		if actor.posture == start and actor.posture_target < 0: break
	check(actor.posture == start and actor.posture_target < 0, "quick open: restore original posture after emptying or leaving")

func check_manual(bound: bool) -> void:
	await prepare_box(false)
	if bound: actor.body.equip_binding(&"neck", actor.Body.Binding.Kind.COLLAR)
	press(KEY_E)
	if not bound:
		for tick in 24: await physics_frame
	press(KEY_E, false)
	for tick in 90: await physics_frame
	check(box.door.is_gripped() and not box.door.opened and is_zero_approx(box.door.progress),
		"quick open: restrained tap keeps manual grip" if bound else "quick open: long press keeps manual grip")
	tap_interact()
	check(not box.door.is_gripped(), "quick open: release manual grip")

func check_mouse_box() -> void:
	await prepare_box(true)
	click_world(box.door.interaction_point())
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(24,10)
	root.push_input(motion,true)
	if not await wait_open(box.door, "quick table"): return
	check(actor.posture == Pose.STANDING and actor.posture_target < 0 and panel.source == box and panel.selected != null, "quick table: click opens into a usable list while standing")

func check_touch_door() -> void:
	await setup_stage()
	var door = stage.cell_gate
	door.unlock()
	await approach(door)
	tap(hud.door_prompt)
	await wait_open(door, "quick touch door")

func check_input_edges() -> void:
	await prepare_box(false)
	var handle: Vector2 = box.door.interaction_point()
	world_button(handle,true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = stage.get_canvas_transform()*handle
	release.canceled = true
	root.push_input(release,true)
	check(actor.crouch_pickup.is_empty() and actor.posture_target < 0 and not stage.quick_open.door, "quick open: canceled mouse press drops pending crouch")
	actor.inventory.select(Slots.MOUTH)
	await refresh()
	tap_interact()
	if not await wait_open(box.door, "quick drawer with mouth selected"): return
	check(actor.inventory.selected == Slots.MOUTH, "quick open: automatic hand use preserves selection")
	box.loot.append(stage.Loot.tool(3))
	box.restocked.emit()
	await refresh()
	var middle = box.loot[1]
	var next = box.loot[2]
	press(KEY_Z)
	press(KEY_Z,false)
	await take_row(middle,true)
	check(panel.selected == next, "quick open: taking a middle row retains position")
	await prepare_box(true)
	check(stage.try_interact(box.door,&"interact",false,2), "quick open: secondary touch grips")
	finger(2,stage.get_canvas_transform()*box.door.interaction_point(),false,true)
	check(not box.door.is_gripped() and not stage.quick_open.door, "quick open: canceled touch releases handle")
	tap_interact()
	for tick in 4: await physics_frame
	actor.cancel_current_action(true)
	for tick in 30: await physics_frame
	check(not box.door.is_gripped() and not box.door.opened and not box.opened_once, "quick open: interruption stops partial pull")
	check(actor.body.wear_garter() and actor.free_to_open(), "quick open: storage garter alone is unrestricted")
	actor.body.equip_binding(&"nipples",actor.Body.Binding.Kind.VIBRATION_RING)
	check(not actor.free_to_open() and actor.body.is_worn(&"nipples"), "quick open: active gear blocks shortcuts")
	stage.miracle.transform_now(true)
	check(actor.free_to_open(), "quick open: suspended gear does not block shortcuts")
	stage.miracle.finish()
	check(not actor.free_to_open(), "quick open: restored gear blocks shortcuts")

func check_cabinets() -> void:
	await setup_stage()
	var seen := {}
	for b in stage.containers:
		if b.table or b.passcode or seen.has(b.kind): continue
		seen[b.kind] = true
		box = b
		box.loot.assign([stage.Loot.tool(1)])
		var door = b.door
		actor.marker.global_rotation = door.global_rotation
		actor.apply_fitted_posture(Pose.STANDING,door.interaction_point()+door.face_normal()*17)
		actor.force_update_transform()
		actor.stamina = actor.stamina_limit
		await physics_frame
		stage.camera.reset_smoothing()
		stage.camera.force_update_scroll()
		await refresh()
		if door.has_lock:
			check(not door.can_quick_open(actor,Slots.LEFT_HAND) and not door.grab(actor), "quick cabinet: lock still blocks the handle")
			door.unlock()
		check(stage.try_interact(door,&"interact"), "quick cabinet: reach " + b.kind)
		await wait_open(door, "quick cabinet " + b.kind)
		check(panel.source == box and stage.interaction_target() == box and stage._listed_slot(box,box.loot.front()) >= 0, "quick cabinet: stay within hand reach of " + b.kind)
		stage.quick_open.cancel()
		actor.cancel_current_action(true)
	check(seen.size() >= 5, "quick cabinet: test every panel type")

func reload_box() -> bool:
	var index: int = stage.containers.find(box)
	var data := State.capture(stage)
	var ok := State.Slots.load_run(self,data)
	check(ok, "quick open: mid-action save loads")
	if not ok: return false
	await scene_changed
	await physics_frame
	stage = current_scene
	actor = stage.player
	panel = stage.contents_panel
	box = stage.containers[index]
	return true

func check_resume() -> void:
	await setup_stage()
	box = stage.containers.filter(func(b): return b.room == stage.Rooms.START and b.kind == "toolbox" and not b.table and not b.loot.is_empty()).front()
	actor.inventory.select(Slots.MOUTH)
	await approach(box.door)
	tap_interact()
	if not await reload_box(): return
	check(actor.posture_target == Pose.CROUCHING and stage.quick_open.door == box.door, "quick open: resume lowering from a non-hand slot")
	for tick in 90:
		await physics_frame
		if box.door.progress > 0: break
	check(box.door.is_gripped() and box.door.progress > 0, "quick open: partial pull before save")
	if not box.door.is_gripped() or not await reload_box(): return
	if not await wait_open(box.door,"quick open: resume partial pull"): return
	tap_interact()
	var count: int = box.loot.size()
	check(stage.hold_target == box,"quick open: start keyboard search before save")
	if not await reload_box(): return
	check(stage.hold_target == box and stage.quick_open.browsing == box,"quick open: restore timed search and crouch")
	for tick in 65: await physics_frame
	check(box.loot.size() == count-1, "quick open: resumed search takes exactly one")
	press(KEY_S)
	for tick in 6: await physics_frame
	press(KEY_S,false)
	check(actor._quick_rise and actor.posture_progress > 0, "quick open: leaving starts an assisted rise")
	if not await reload_box(): return
	check(actor._quick_rise and actor.posture_progress > 0, "quick open: restore partial rise")
	for tick in 40: await physics_frame
	check(actor.posture == Pose.STANDING, "quick open: accelerated rise after loading")

func check_rise_cost() -> void:
	await prepare_box(false,Pose.CROUCHING)
	var at: Vector2 = actor.global_position
	var costs := []
	var times := []
	for quick in [false,true]:
		actor.apply_fitted_posture(Pose.CROUCHING,at)
		actor.stamina = actor.stamina_limit
		actor.set_posture(Pose.STANDING,quick,quick)
		actor._advance_posture(.05)
		times.append(.05 / actor.posture_progress)
		actor._advance_posture(2.0)
		costs.append(actor.stamina_limit - actor.stamina)
		check(actor.posture == Pose.STANDING and not actor._quick_rise, "quick open: return ends acceleration")
	check(is_equal_approx(times[1],times[0]*.45), "quick open: automatic rise takes 45 percent of normal time")
	check(costs[0] > 0 and is_equal_approx(costs[1],costs[0]), "quick open: same stamina for either rise")

func run() -> void:
	await check_rise_cost()
	await check_resume()
	await check_input_edges()
	await check_cabinets()
	await check_drawer(Pose.STANDING, false)
	await check_drawer(Pose.STANDING, true)
	await check_drawer(Pose.CROUCHING, false)
	await check_manual(false)
	await check_manual(true)
	await check_mouse_box()
	await check_touch_door()
	unload_current_scene()
	await create_timer(0.5).timeout
	print("QUICK OPEN ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
