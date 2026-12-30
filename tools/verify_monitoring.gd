extends SceneTree

const Stage := preload("res://factory.gd")
const Slots := Stage.RunState.Slots
const Room := "监控室"
var errors := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func source_for(stage, code: StringName):
	var matches := []
	for box in stage.containers:
		for item in box.loot:
			if item.key_for == code: matches.append([box,item])
	check(matches.size()==1,"unique " + str(code))
	return matches.front()

func receive(stage, source, slot: int):
	var actor = stage.player
	check(actor.inventory.receive(source[1],slot,actor.held_height(slot),actor.held_height(slot)),"equip " + str(source[1].key_for))
	stage.finish_box_pickup(source[0],source[1])

func approach(p, target: Vector2, rotation: float):
	p.marker.global_rotation = rotation
	p.global_position = target + Vector2.DOWN.rotated(rotation)*10
	p.force_update_transform()
	current_scene.camera.reset_smoothing()
	current_scene.camera.force_update_scroll()

func scan(p, gate):
	approach(p,gate.front.global_position,gate.front.global_rotation)
	for tick in 200: gate.advance(1.0/60,p)

func photo(stage):
	if OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name()=="headless": return
	var zoom = stage.camera.zoom
	var offset = stage.camera.position
	stage.get_node("Overlay").hide()
	stage.camera.zoom = zoom * .78
	stage.camera.global_position = stage.get_node("Floor").local_world(Room,715,187.8)
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	await physics_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("monitoring-%d.png" % stage.run_seed))
	stage.camera.zoom = zoom
	stage.camera.position = offset
	stage.get_node("Overlay").show()

func inspect_room(stage):
	# One safe approach crosses a pressure plate. Keep the door and loot checks independent of its random effect.
	stage.traps.set_physics_process(false)
	var p = stage.player
	for slot in p.body._worn.keys(): p.body._remove_binding(slot)
	p.invisible_left = 60.0
	var gate = stage._door_by_room[Room]
	var safe = stage.mission.vault
	var hall = stage.get_node("Floor")
	check(gate is Stage.AccessDoor and not gate.free_passage and not gate.has_handle,"card reader only")
	check(hall.location_at(gate.to_global(Vector2(0,16)))=="环廊" and hall.location_at(gate.to_global(Vector2(0,-16)))==Room,"hall threshold")
	check(stage.overview.layout.doors.has(hall.active_plan.monitoring.door),"map reader")
	check(safe.kind=="safe" and safe.room==Room and safe.tier==3 and safe.door.has_lock,"locked tier 3 safe")
	check(stage.mission.objective=="打开监控室保险柜","initial objective")
	var desk = stage.scenery.filter(func(node): return node is Stage.SceneFurnishing and node.kind=="monitor-console").front()
	var model = load(stage.describe_fixture(desk)[4]).instantiate()
	root.add_child(model)
	check(desk.picture != null and model.get_child_count()>10,"console visual and inspection")
	model.queue_free()
	var entrance = source_for(stage,gate.access_code)
	var key = source_for(stage,safe.door.lock_kind)
	var exit = source_for(stage,stage.exit_gate.access_code)
	check(not stage.card_rooms.has(entrance[0].room) and entrance[0].room!="员工休息室","card outside secured rooms")
	check(key[0].kind!="safe" and key[0].room!=Room,"key outside safe")
	check(exit[0]==safe,"exit card location")
	var mouth = p.Inventory.Slot.MOUTH
	var hand = p.Inventory.Slot.LEFT_HAND
	scan(p,gate)
	check(not gate.opened and not gate.front.granted,"no card")
	receive(stage,entrance,mouth)
	scan(p,stage.exit_gate)
	check(not stage.exit_gate.opened,"room card rejected by exit")
	scan(p,gate)
	check(gate.opened and gate.front.granted,"room scan")
	p.global_position=gate.to_global(Vector2(0,18))
	check(not p.test_move(p.global_transform,Vector2.UP*64),"unobstructed entrance")
	p.global_position = hall.local_world(Room,716,194)
	p.marker.global_rotation = 0
	for tick in 90: gate.advance(1.0/60,p)
	check(not gate.opened,"gate relocks")
	var card = p.inventory.remove_at(mouth)
	approach(p,gate.back.global_position,gate.back.global_rotation)
	for tick in 60: gate.advance(1.0/60,p)
	check(gate.opened and gate.back.granted,"leave without room card")
	check(not stage.describe_fixture(gate.back).back() is Dictionary,"inside reader needs no credential")
	p.global_position=gate.to_global(Vector2(0,20))
	for tick in 90: gate.advance(1.0/60,p)
	scan(p,gate)
	check(is_zero_approx(gate.slide),"return requires room card")
	var pin = stage.Loot.Vaults.card(Room,stage.vault_seed)
	check(p.inventory.receive(pin,mouth,p.held_height(mouth),p.held_height(mouth)),"hold PIN first")
	check(p.inventory.receive(card,mouth,p.held_height(mouth)),"recover room card")
	scan(p,gate)
	check(gate.opened,"card still grants re-entry")
	p.global_position = hall.local_world(Room,716,194)
	p.marker.global_rotation = 0
	for tick in 90: gate.advance(1.0/60,p)
	await photo(stage)
	var door = safe.door
	receive(stage,key,hand)
	p.inventory.select(hand)
	approach(p,door.interaction_point(),door.global_rotation)
	await physics_frame
	await physics_frame
	await process_frame
	check(stage.interaction_slot(door)==hand and stage._finish_interaction(door,hand,&"interact") and not door.has_lock,"safe unlock")
	p.inventory.select(p.Inventory.Slot.RIGHT_HAND)
	check(stage.try_interact(door,&"interact") and door.is_gripped(), "grab unlocked safe")
	for i in 16:
		if door.opened or not door.is_gripped(): break
		p.perform_motion(door.drag_destination(Vector2.DOWN.rotated(door.global_rotation)*32)-p.global_position)
	check(door.opened,"safe swing clearance seed %d angle %.2f" % [stage.run_seed,door.angle])
	door.release_grip()
	approach(p,safe.to_global(safe.CONTACTS.safe[0]),safe.global_rotation)
	await physics_frame
	await physics_frame
	await process_frame
	stage._take_listed_item(safe,exit[1])
	stage._advance_hold(2.0)
	check(p.inventory.item_at(mouth)==pin and pin.quantity==2 and pin.matching_key(gate.access_code)==card and p.inventory.item_at(p.Inventory.Slot.RIGHT_HAND)==exit[1] and not safe.loot.has(exit[1]),"safe: free hand takes priority over the mouth stack")
	check(p.transfer_item(p.Inventory.Slot.RIGHT_HAND,mouth),"safe: combine cards by transferring the exit card")
	check(p.inventory.item_at(mouth)==pin and pin.quantity==3 and pin.matching_key(stage.exit_gate.access_code)==exit[1] and not p.inventory.item_at(p.Inventory.Slot.RIGHT_HAND) and not safe.loot.has(exit[1]),"exit card joins PIN and room card, leaving hand free")
	check(stage.mission.cargo.held_card and stage.mission.objective=="到大门刷卡","exit objective")
	scan(p,stage.exit_gate)
	check(stage.exit_gate.opened,"exit scan")

func run():
	var play: String = ProjectSettings.get_setting_with_override("application/run/play_scene")
	var variants := {}
	for i in 120:
		seed(i)
		var chosen := randi()
		seed(chosen)
		var layout = Stage.TableLayout.roll(Stage.MapFloor.plan,chosen,Stage.FIXTURE_SCALE)[Room]
		check(layout.size()==1 and layout[0][0]=="safe","guaranteed safe %d" % i)
		variants.get_or_add(layout[0],i)
	check(variants.size()==3,"all safe positions")
	for layout in variants:
		var stage = load(play).instantiate()
		seed(variants[layout])
		var chosen := randi()
		seed(variants[layout])
		root.add_child(stage)
		current_scene = stage
		await physics_frame
		var vault = stage.mission.vault
		var options: Array = stage.get_node("Floor").active_plan.wall_layouts[Room]
		var index: int = Stage.MapFloor.plan.wall_layouts[Room].find([layout])
		var spot: Array = options[index][0]
		check(stage.run_seed==chosen and vault.position.is_equal_approx(Stage.MapFloor.world(spot[1],spot[2])), "expected placement")
		check(not stage.card_rooms.has(source_for(stage,vault.door.lock_kind)[0].room),"initial safe key outside card rooms")
		check(source_for(stage,stage.exit_gate.access_code)[0]==vault,"first placement")
		stage.reset_after_custody()
		var snapshot = Stage.RunState.capture(stage)
		check(Slots.load_run(self,bytes_to_var(var_to_bytes(snapshot))),"reload")
		await scene_changed
		await physics_frame
		check(not has_meta(&"load_error"),"restore layout")
		await inspect_room(current_scene)
		unload_current_scene()
		await process_frame
	await create_timer(0.5).timeout
	print("MONITORING ",checks," checks ",errors," errors")
	quit(int(errors>0))
