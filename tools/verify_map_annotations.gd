extends SceneTree

const Item := preload("res://items/item.gd")

class BlockedSight:
	var room
	func can_see(_point: Vector2, _a: bool, _b: bool) -> bool:
		return false

var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		print("CHECK failed ",label)
		failed += 1

func mouse(at: Vector2, key: MouseButton, down: bool, touch := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = key
	event.pressed = down
	if touch: event.device = InputEvent.DEVICE_ID_EMULATION
	root.push_input(event,true)

func marker_key(down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_F11
	event.physical_keycode = KEY_F11
	event.pressed = down
	root.push_input(event,true)

func run() -> void:
	seed(721)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	await process_frame
	await process_frame
	var stage = current_scene
	var notes = stage.annotations
	var map = stage.overview
	var wheel = notes.wheel
	var actor = stage.player
	var point: Vector2 = actor.global_position
	var screen: Vector2 = stage.get_canvas_transform()*point
	var pins = notes.pins
	check(notes.candidate(Vector2(-1,-1),false).is_empty(),"reject outside view")
	mouse(screen,MOUSE_BUTTON_MIDDLE,true)
	mouse(screen,MOUSE_BUTTON_MIDDLE,false)
	check(pins.size()==1,"middle click")
	if pins.is_empty():
		quit(1)
		return
	mouse(screen,MOUSE_BUTTON_MIDDLE,true)
	mouse(screen,MOUSE_BUTTON_MIDDLE,false)
	check(pins.is_empty(),"quick remove")
	var keys = root.get_node("KeyboardBindings")
	var layout = keys.bindings.duplicate()
	layout[&"map_marker"] = -MOUSE_BUTTON_XBUTTON1
	keys._apply(layout)
	mouse(screen,MOUSE_BUTTON_MIDDLE,true)
	mouse(screen,MOUSE_BUTTON_MIDDLE,false)
	check(pins.is_empty(),"old button inactive")
	mouse(screen,MOUSE_BUTTON_XBUTTON1,true)
	mouse(screen,MOUSE_BUTTON_XBUTTON1,false)
	check(pins.size()==1,"side button marker")
	if not pins.is_empty(): notes.remove_pin(pins[0])
	layout[&"map_marker"] = KEY_F11
	keys._apply(layout)
	var motion := InputEventMouseMotion.new()
	motion.position = screen
	root.push_input(motion,true)
	marker_key(true)
	marker_key(false)
	check(pins.size()==1 and pins[0].position.distance_to(point)<1,"keyboard marker at cursor")
	if not pins.is_empty(): notes.remove_pin(pins[0])
	marker_key(true)
	mouse(screen,MOUSE_BUTTON_WHEEL_DOWN,true)
	check(wheel.expanded and wheel.choice==1,"keyboard wheel selection")
	marker_key(false)
	check(pins.size()==1 and pins[0].category==1,"keyboard wheel release")
	if not pins.is_empty(): notes.remove_pin(pins[0])
	keys._apply(keys.defaults)
	mouse(screen,MOUSE_BUTTON_LEFT,true,true)
	wheel.since -= 510
	await process_frame
	await process_frame
	check(wheel.expanded,"world long press")
	mouse(screen,MOUSE_BUTTON_LEFT,false,true)
	check(pins.size()==1 and not stage.walk_stick.contacts.has(-1),"long press stops steering")
	if not pins.is_empty(): notes.remove_pin(pins[0])
	mouse(screen,MOUSE_BUTTON_LEFT,true,true)
	var drag := InputEventMouseMotion.new()
	drag.device = InputEvent.DEVICE_ID_EMULATION
	drag.position = screen+Vector2(30,0)
	root.push_input(drag,true)
	mouse(drag.position,MOUSE_BUTTON_LEFT,false,true)
	check(not wheel.active and pins.is_empty(),"touch drag not a pin")
	mouse(screen,MOUSE_BUTTON_MIDDLE,true)
	mouse(screen,MOUSE_BUTTON_WHEEL_DOWN,true)
	check(wheel.expanded and wheel.choice==1,"wheel")
	mouse(screen,MOUSE_BUTTON_RIGHT,true)
	mouse(screen,MOUSE_BUTTON_MIDDLE,false)
	check(pins.is_empty() and not wheel.active,"cancel")
	mouse(screen,MOUSE_BUTTON_MIDDLE,true)
	wheel.since -= 300
	await process_frame
	await process_frame
	check(wheel.expanded,"hold")
	wheel._aim(wheel.center+Vector2.RIGHT*60)
	mouse(screen,MOUSE_BUTTON_MIDDLE,false)
	check(pins.size()==1 and pins[0].category==2,"direction")
	var door = stage.exit_gate
	var card = stage.Loot.access_card("test",door.access_code)
	check(notes.card_entry(card)==null,"unknown card")
	var prior_position: Vector2 = actor.global_position
	stage._relocate_player(door.to_global(Vector2(0,17)))
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	notes.scan_doors()
	check(notes.entrances.has(door),"door identified on approach")
	var entry = notes.entrances.get(door)
	check(entry.label()=="基地大门","exit gate label")
	# The minimap follows the actor on physics ticks.
	await physics_frame
	await process_frame
	await process_frame
	var mini = stage.minimap
	var expected: Vector2 = mini._geometry.transform*stage.landmarks.sites[entry]
	check(mini._spots.has(entry) and mini._spots[entry].is_equal_approx(expected),"fixed door icon")
	var occupied := int(mini._occupied.size())
	mini._entrance_labels({},Vector2.ZERO)
	check(mini._occupied.size()==occupied,"no room labels on minimap")
	stage._relocate_player(prior_position)
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	if not entry:
		quit(1)
		return
	check(notes.card_entry(card)==entry,"known card")
	notes._received(card,0)
	check(notes.highlighted==entry,"card highlight")
	var detail = stage.get_node("Overlay/Location").detail_window
	var locations: Dictionary[Item,String] = {}
	locations[card] = "test"
	detail.show_items(card,locations,stage.minimap)
	check(detail.locate_button.visible,"item info navigation")
	detail.locate_button.pressed.emit()
	await process_frame
	await process_frame
	check(map.visible and stage.landmarks.tracked==entry,"card tracking")
	map.dismissed.emit()
	stage.open_map()
	await process_frame
	await process_frame
	check(map._spots.has(pins[0]),"visible pin")
	if map._spots.has(pins[0]):
		var at: Vector2 = map._spots[pins[0]]
		mouse(at,MOUSE_BUTTON_LEFT,true)
		mouse(at,MOUSE_BUTTON_LEFT,false)
		check(stage.landmarks.tracked==pins[0],"track")
		mouse(at,MOUSE_BUTTON_LEFT,true,true)
		wheel.since -= 500
		await process_frame
		await process_frame
		check(wheel.expanded,"map long press")
		wheel._aim(wheel.center+Vector2.DOWN*60)
		mouse(at,MOUSE_BUTTON_LEFT,false,true)
		check(pins[0].category==4 and map.visible,"touch retag")
		var removed = pins[0]
		map._hover(removed)
		map._ping(false,pins[0])
		mouse(at,MOUSE_BUTTON_MIDDLE,true)
		mouse(at,MOUSE_BUTTON_MIDDLE,false)
		check(pins.is_empty() and stage.landmarks.tracked==null,"map delete clears tracking")
		check(map._hovered == null and map._ping_site == null and map._phase == 1.0,"deleted pin releases hover and pulse")
		check(map._site_at(at,13) != removed and not map._spots.has(removed),"removed pin cannot be picked before redraw")
		await process_frame
		await process_frame
		var plan_at: Vector2 = map._geometry.transform*notes.plan(point)
		mouse(plan_at,MOUSE_BUTTON_MIDDLE,true)
		mouse(plan_at,MOUSE_BUTTON_MIDDLE,false)
		check(pins.size()==1,"map annotation in explored area")
		keys._apply(layout)
		motion.position = plan_at
		root.push_input(motion,true)
		marker_key(true)
		check(wheel.active and wheel.on_map,"keyboard marker on map")
		mouse(plan_at,MOUSE_BUTTON_RIGHT,true)
		marker_key(false)
		check(not wheel.active and pins.size()==1 and map.visible,"keyboard cancel on map")
		keys._apply(keys.defaults)
		check(notes.candidate(Vector2(1,1),true).is_empty(),"no marker over toolbar")
		var moved := plan_at + Vector2(54,-38)
		mouse(plan_at,MOUSE_BUTTON_LEFT,true)
		motion.position = moved
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion,true)
		mouse(moved,MOUSE_BUTTON_LEFT,false)
		mouse(moved,MOUSE_BUTTON_WHEEL_UP,true)
		mouse(moved,MOUSE_BUTTON_WHEEL_UP,false)
		await process_frame
		await process_frame
		var pick: Dictionary = notes.candidate(moved,true)
		check(map.visible and map._zoom==1 and pick.get("point",Vector2.INF).distance_to(point)<.01,"map: mouse pan and wheel preserve annotation coordinates")
		if not pins.is_empty() and map._spots.has(pins[0]):
			var moved_pin: Vector2 = map._spots[pins[0]]
			mouse(moved_pin,MOUSE_BUTTON_LEFT,true)
			mouse(moved_pin,MOUSE_BUTTON_LEFT,false)
		check(not pins.is_empty() and stage.landmarks.tracked==pins[0],"map: click tracks the moved pin")
	map.dismissed.emit()
	var lines = stage.lines
	if lines:
		var device = lines.Device.new()
		device.strip = Rect2(point-Vector2(6,0),Vector2(12,0))
		lines.devices.push_front(device)
		var tap: Vector2 = stage.get_canvas_transform()*(point+Vector2(4,0))
		var hit: Dictionary = notes.candidate(tap,false)
		check(hit.get("type")==3 and hit.get("span",[]).size()==2,"wire recognition")
		device.kind = 1
		device.clock = 0
		check(notes.candidate(tap,false).get("type")==4,"laser recognition")
		device.spent = true
		check(not notes.candidate(tap,false).has("span"),"no spent line")
		lines.devices.erase(device)
	var span := PackedVector2Array([point-Vector2(2,0),point+Vector2(2,0)])
	notes.put(point,3,span)
	var state = load("res://factory/run_state.gd")
	var slots = load("res://factory/save_slots.gd")
	var snapshot: Dictionary = state.capture(stage)
	check(snapshot.survey.annotations.pins.size()==2,"capture")
	check(slots.load_run(self,snapshot),"load")
	if not failed:
		await scene_changed
		await process_frame
		stage = current_scene
		notes = stage.annotations
		check(notes.pins.size()==2 and notes.pins[1].span==span,"restored span")
		check(notes.card_entry(card)!=null,"restored door")
		notes._line_removed(Rect2(span[0],span[1]-span[0]))
		check(notes.pins.size()==1,"line removed")
		snapshot.survey.erase("annotations")
		check(slots.load_run(self,snapshot),"legacy load")
		await scene_changed
		await process_frame
		check(current_scene.annotations.pins.is_empty(),"old saves start without pins")
		await physics_frame
		await process_frame
		stage = current_scene
		notes = stage.annotations
		point = stage.player.global_position
		screen = stage.get_canvas_transform()*point
		var turrets = stage.get_node("PatrolEncounter").turrets
		if not turrets.is_empty():
			var unit = turrets[0]
			unit.global_position = point
			unit.visible = true
			stage.perception._fixture(unit,stage.get_node("Sight").view())
			var hit = notes.candidate(screen,false)
			check(hit.get("type")==1,"turret recognition")
			unit.visible = false
			check(notes.candidate(screen,false).get("type")==0,"hidden turret")
			var real_sight = notes.sight
			notes.sight = BlockedSight.new()
			notes.sight.room = real_sight.room
			var click: Vector2 = screen+Vector2(3,2)
			var target: Vector2 = stage.get_canvas_transform().affine_inverse()*click
			mouse(click,MOUSE_BUTTON_MIDDLE,true)
			mouse(click,MOUSE_BUTTON_MIDDLE,false)
			check(notes.pins.size()==1 and notes.pins[0].category==0,"blind ordinary marker")
			if not notes.pins.is_empty():
				check(notes.pins[0].position.is_equal_approx(target),"no snap through cover")
				check(notes._pin_visible(notes.pins[0]),"blind marker visible")
			mouse(click,MOUSE_BUTTON_MIDDLE,true)
			mouse(click,MOUSE_BUTTON_MIDDLE,false)
			check(notes.pins.is_empty(),"blind marker removal")
			notes.sight = real_sight
			unit.global_position += Vector2(500,0)
		if not stage.capture_arms.is_empty():
			var arm = stage.capture_arms[0]
			arm.global_position = point
			arm.visible = false
			check(notes.candidate(screen,false).get("type")!=2,"hidden arm")
			arm.visible = true
			check(notes.candidate(screen,false).get("type")==2,"arm recognition")
			arm.visible = false
		var ground = stage.GroundPickup.new()
		stage.get_node("GroundItems").add_child(ground)
		ground.global_position = point + Vector2.RIGHT
		ground.stock(card,stage.needle_height_at)
		stage._register_ground(ground)
		stage.perception._record(ground.item,stage.perception._pickup_bounds(ground),"","",ground)
		var data = notes.candidate(screen,false)
		check(data.get("type")==5,"card recognition")
		notes.apply_pick(data,5,false)
		notes._received(ground.item,0)
		check(notes.pins.is_empty(),"pickup clears card")
	print("RESULT annotations ",checks," checks ",failed," failures")
	quit(int(failed>0))
