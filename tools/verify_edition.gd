extends SceneTree

var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("Edition check failed: " + message)

func _initialize() -> void:
	verify.call_deferred()

func _next_world_rolls(stage) -> Array:
	var keys := []
	for i in 6:
		keys.append(stage.Loot.enemy_key(stage.drop_rng).key_for)
	stage.traps.reset_layout()
	return [keys, stage.traps.plates]

func _check_initial_doors(stage) -> void:
	for door in stage.get_node("Doors").get_children():
		var offset: float = stage.RunState._door_offset(door)
		check(not door.opened and is_zero_approx(offset), "closed at start: seed=%d door=%s opened=%s offset=%s" % [stage.run_seed, stage.door_names.get(door,door.name), door.opened, offset])
		if is_instance_of(door, stage.AccessDoor):
			var free: bool = stage.debug_factory and door != stage.exit_gate
			check(not door.enemy_access and door.free_passage == free, "reader permissions: " + door.name)
			check(stage.describe_fixture(door).back().state == (&"closed" if free else &"card"), "reader status: " + door.name)
		else:
			check(door.has_lock == (not stage.debug_factory), "door lock: " + door.name)

func _check_room_access(stage) -> void:
	var actor = stage.player
	var start: Transform2D = actor.global_transform
	var floor_plan = stage.get_node("Floor")
	for gate in stage.readers:
		for side in [-1, 1]:
			actor.global_position = gate.to_global(Vector2(0, 16 * side))
			actor.force_update_transform()
			var inside: bool = gate != stage.exit_gate and floor_plan.location_at(actor.global_position) == gate.get_meta(&"room")
			var info = stage.describe_fixture(gate).back()
			check(info.state == (&"closed" if inside else &"card"), "reader side hint: " + gate.name)
			for tick in 75: gate.advance(1.0/60, actor)
			check(gate.opened == inside, "cardless access side: " + gate.name)
			if not inside: continue
			actor.global_position = gate.to_global(Vector2(0, 45 * side))
			for tick in 90: gate.advance(1.0/60, actor)
			check(is_zero_approx(gate.slide), "room sensor closes after retreat: " + gate.name)
	actor.global_transform = start
	actor.force_update_transform()

func _check_debug_access(stage) -> void:
	var actor = stage.player
	var start: Transform2D = actor.global_transform
	var heading: float = actor.marker.rotation
	for gate in stage.readers:
		actor.global_position = gate.to_global(Vector2(0,15))
		for tick in 60: gate.advance(1.0/60, actor)
		if gate != stage.exit_gate:
			check(gate.opened, "interior gate opens without a card")
			actor.global_position = gate.to_global(Vector2(0,-34))
			for tick in 60: gate.advance(1.0/60, actor)
			check(is_zero_approx(gate.slide), "interior gate closes after crossing")
			continue
		check(is_zero_approx(gate.slide), "exit stays closed without a scan")
		actor.global_position = gate.front.to_global(Vector2(0,12))
		actor.marker.global_rotation = gate.front.global_rotation
		var mouth = actor.Inventory.Slot.MOUTH
		var card = actor.inventory.remove_at(mouth)
		for tick in 200: gate.advance(1.0/60, actor)
		check(is_zero_approx(gate.slide) and not gate.front.granted, "exit reader rejects empty inventory")
		check(actor.inventory.receive(card, mouth, actor.held_height(mouth)), "return exit card")
		for tick in 200: gate.advance(1.0/60, actor)
		check(gate.front.granted and gate.opened, "debug card opens exit")
	actor.global_transform = start
	actor.marker.rotation = heading

func _collect_mixed_documents(stage) -> void:
	var actor = stage.player
	var bag = actor.inventory
	var left = actor.Inventory.Slot.LEFT_HAND
	var height: int = actor.held_height(left)
	var sources := {}
	for box in stage.containers:
		for item in box.loot:
			if item.document_id:
				sources[item.tier] = [box, item]
	for tier in [3, 1, 2]:
		# A valid run may lack any given tier. Inject only missing samples into this test.
		if not sources.has(tier):
			var box = stage.containers.front()
			var file = stage.Loot.document((tier-1)*2)
			box.loot.append(file)
			sources[tier] = [box,file]
		var source: Array = sources[tier]
		if not bag.receive(source[1],left,height,height):
			check(false, "collect different document tiers in one hand")
			return
		stage.finish_box_pickup(source[0],source[1])
	var stack = bag.item_at(left)
	check(stack.quantity == 3 and stack.stack_summary().split("\n").size() == 3, "mixed document breakdown")
	check(not bag.can_receive(left, stage.Loot.restraint_key()), "non-documents cannot join a stack")
	check(stage.mission.cargo.tiers == [1,1,1] and stage.mission.cargo.score == 6, "individual document credit")

func _check_drop_rebound(stage) -> void:
	var actor = stage.player
	var start: Vector2 = actor.global_position
	var heading: float = actor.marker.global_rotation
	var edge: Vector2 = stage.get_node("Equipment/WallCrevice").global_position
	actor.marker.global_rotation = -PI / 2.0
	for distance in [15.0, 6.7]:
		actor.global_position = edge - Vector2(distance, 0)
		actor.force_update_transform()
		var key = stage.Loot.restraint_key()
		actor.item_to_ground.emit(key, false, Vector2.ZERO)
		var drop = stage.get_node("GroundItems").get_child(-1)
		var closest := INF
		for tick in 40:
			if drop.settled: break
			drop._physics_process(1.0 / 60.0)
			closest = minf(closest,edge.x - drop.global_position.x)
		check(closest >= 6.8 and closest < 8.0, "drop reaches wall with icon clearance")
		check(drop.settled and edge.x - drop.global_position.x > closest + 2.0, "drop rebounds into room")
		check(absf(drop.global_position.y - edge.y) < 0.1 and drop._within_reach(actor), "rebound keeps pickup on near side")
		drop.free()
	actor.global_position = start
	actor.marker.global_rotation = heading
	actor.force_update_transform()

func _check_loaded_grip(stage) -> void:
	var actor = stage.player
	var bag = actor.inventory
	var left = actor.Inventory.Slot.LEFT_HAND
	var right = actor.Inventory.Slot.RIGHT_HAND
	var door = stage.cell_gate
	var start: Vector2 = actor.global_position
	var heading: float = actor.marker.global_rotation
	var key = stage.Loot.restraint_key()
	# A second access card would stack with the debug card in the mouth.
	var knife = stage.Loot.Knife.duplicate()
	check(bag.receive(key,left,actor.held_height(left),actor.held_height(left)), "fill left hand")
	check(bag.receive(knife,right,actor.held_height(right),actor.held_height(right)), "fill right hand")
	check(bag.item_at(left) == key and bag.item_at(right) == knife, "both hands loaded before gripping")
	bag.select(right)
	actor.global_position = door.interaction_point() + door.face_normal()*12
	actor.marker.global_rotation = door.global_rotation
	actor.force_update_transform()
	var along := Vector2.RIGHT.rotated(door.global_rotation)
	check(stage.try_interact(door,&"interact") and bag.handle_slot == right, "use selected loaded hand")
	check(not bag.has_room(right) and not actor.can_start_transfer(right), "grip reserves loaded slot")
	check(is_equal_approx(actor.door_motion_factor(along),1.0), "loaded hand keeps normal speed")
	check(is_finite(door._travel_until_slip), "loaded hand risks slipping")
	door._travel_until_slip = 1.5
	actor.perform_motion(-along)
	check(door._travel_until_slip == 1.5, "closed stop consumes no slip travel")
	for i in 35: actor.perform_motion(along)
	check(door.opened, "open door with both hands full")
	check(is_equal_approx(door._travel_until_slip,1.5 - door.slide / door.TRAVEL), "charge actual travel only")
	door._travel_until_slip = 0.5 / door.TRAVEL
	var before: float = door.slide
	actor.perform_motion(-along)
	check(door.slide < before and door.slide > 0 and not door.is_gripped() and bag.handle_slot < 0, "slip on partial close")
	check(bag.item_at(left) == key and bag.item_at(right) == knife, "slip preserves both items")
	check(stage.try_interact(door,&"interact") and bag.handle_slot == right, "regrip after slip")
	check(stage.try_interact(door,&"interact") and bag.handle_slot < 0, "release loaded hand")
	check(is_equal_approx(actor.door_motion_factor(along),1.0), "release restores walking speed")
	check(bag.remove_at(left) == key and bag.remove_at(right) == knife, "grip preserves both items")
	check(stage.try_interact(door,&"interact") and is_inf(door._travel_until_slip), "empty hand cannot slip")
	door.release_grip()
	actor.global_position = start
	actor.marker.global_rotation = heading
	actor.force_update_transform()

func _check_reverse_drawer(stage) -> void:
	# Put a test drawer in clear floor space, independent of the random container roll.
	var box = stage.Fixture.new()
	box.prepare("toolbox",true)
	box.scale = Vector2.ONE * stage.FIXTURE_SCALE
	# The corridor junction can spawn a patrol on the drawer's travel path.
	box.position = stage.get_node("Floor").local_world("旧工具间",122,359)
	stage.add_child(box)
	box.install_door()
	stage.openables.append(box.door)
	await physics_frame
	var actor = stage.player
	actor.marker.rotation = PI
	actor.apply_fitted_posture(actor.Posture.SUPINE,box.door.interaction_point() + Vector2.DOWN * 12)
	check(box.door.grab(actor) and actor.inventory.handle_slot == actor.Inventory.Slot.FEET, "hook low drawer")
	actor.toggle_reverse_mode()
	Input.action_press("move_south")
	for tick in 90:
		actor._update_motion(1.0/60)
		if box.door.opened: break
	Input.action_release("move_south")
	check(box.door.opened, "reverse pulls drawer outward")
	box.door.release_grip()

func _check_rope_tools(whitebox: bool, menu) -> void:
	check(menu.sample_grades.size() == (3 if whitebox else 0), "grade buttons follow edition")
	check((menu.rope_page != null) == whitebox, "upper rope controls follow edition")
	# Use a legal production set so a rejected edit cannot pass just because no set exists.
	var body = load("res://player/body_parts.gd").new()
	root.add_child(body)
	body.primary_family = body.Binding.Family.ROPE
	var point := &"shoulder_left"
	check(body.equip_upper_rope(0, 0, 3), "upper rope fixture")
	var options = body.sample_kinds(&"vagina_outer", true)
	var sample = body.Binding.Kind.CHASTITY_BELT
	check(sample not in options and sample in body.sample_kinds(body.Binding.CHASTITY),
			"chastity: independent layer in both editions")
	body.set_sample_worn(body.Binding.CHASTITY, true, sample)
	check(body.is_worn(body.Binding.CHASTITY_BACK) == whitebox, "chastity: manual fitting follows edition")
	if whitebox: body.set_sample_worn(body.Binding.CHASTITY,false,sample)
	body.primary_family = body.Binding.Family.LEATHER
	body.equip_binding(&"vagina_outer", sample)
	check(not body.is_worn(&"vagina_outer") and body.allows_kind(sample) and
			body.default_kind(&"vagina_outer") == body.Binding.Kind.CROTCH_BELT, "chastity: never automatic gear")
	body.primary_family = body.Binding.Family.ROPE
	check(body.Binding.Kind.CROTCH_ROPE in options and (body.Binding.Kind.CROTCH_BELT in options) == whitebox,
			"rope runs offer the rope in both editions and cross-material samples only in whitebox")
	check((body.Binding.Kind.ROPE in body.sample_kinds(&"wrist", true)) == whitebox, "full sample list follows edition")
	check(body.set_sample_upper_piece(point, false) == whitebox and body.is_worn(point) != whitebox,
			"single removal follows edition")
	if not whitebox: check(body.take_off(point), "normal removal still works")
	check(body.set_sample_upper_piece(point, true) == whitebox and body.is_worn(point) == whitebox,
			"single refill follows edition")
	if whitebox: check(body.take_off(point), "create another missing piece")
	check(body.refit_upper_rope(1.0, true) == whitebox and body.is_worn(point) == whitebox,
			"set refill follows edition")
	check(body.remove_upper_rope() == whitebox and (body.upper_rope == null) == whitebox, "remove set follows edition")
	check(body.equip_upper_rope(1, 2, 4, 1.0, true) == whitebox, "sample fitting follows edition")
	body.equip_binding(&"neck",body.Binding.Kind.SHOCK_COLLAR,false,true,false,true,1.0,3)
	var collar = body.binding_at(&"neck").shock
	var hits := []
	collar.add_activity(3.0,func(strength): hits.append(strength))
	check(hits == [3] and collar.charge == 675.0, "collar triggers in both editions")
	body.free()

func verify() -> void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	var edition := OS.get_cmdline_user_args()[0]
	var whitebox := edition == "whitebox"
	var mode = load("res://factory/build_mode.gd")
	var slots = load("res://factory/save_slots.gd")
	# Opening a real profile can migrate its currency ledger. Keep edition probes isolated.
	var prefix := "user://edition_%d_%d_" % [OS.get_process_id(),Time.get_ticks_usec()]
	slots.Progress.profile_prefix = prefix
	slots.Progress.storage_path = prefix+"progress.cfg"
	load("res://player/talent_build.gd").storage_path = prefix+"talents.cfg"
	check(OS.has_feature(edition) and mode.allows_tools() == whitebox, "feature flags")
	var hook_trial = load("res://factory/hook_trial.gd")
	check(hook_trial.hook_in_front(false) and not hook_trial.hook_in_front(true), "only rear view hides hook")
	hook_trial.reveal_hook = true
	check(hook_trial.hook_in_front(true) == whitebox, "hook reveal follows edition")
	hook_trial.reveal_hook = false
	var expected := "机械生产基地" if whitebox else "逃出地下工厂"
	check(OS.get_user_data_dir().ends_with(" · " + expected), "save directory")
	check(ResourceLoader.exists("res://mods/modforge/moonlight/entry.gd") == whitebox, "workshop script inclusion")
	check(ResourceLoader.exists(slots.DEBUG_MAP) == whitebox, "debug scene inclusion")
	check(ResourceLoader.exists("res://pixel_top/debug_post.gd") == whitebox, "practice post script inclusion")
	var language = load("res://factory/game_language.gd")
	language.apply("en")
	check(tr("开始白给") == "Start" and tr("读档") == "Load" and tr("魔力") == "Mana", "packaged English tables")
	language.apply("ja")
	check(tr("读档") == "ロード" and tr("魔力") == "マナ", "packaged Japanese tables")
	language.apply("zh_CN")
	check(tr("读档") == "读档", "packaged Chinese fallback")
	var title = load("res://factory/title_screen.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await process_frame
	check(title.get_node("Menu/Location").text == "逃出地下工厂", "home subtitle")
	check(title.has_node("Menu/Actions/Debug") == whitebox, "home actions")
	title.get_node("Menu/Community").pressed.emit()
	var community = title.get_node("CommunityMenu")
	check(community.choices.has("moonlight") == whitebox and community.choices.has_all(["imbalance_fx","k9"]) and community.visible, "community options")
	community.find_child("Back", true, false).pressed.emit()
	await process_frame
	check(title.get_node("Menu/Community").is_visible_in_tree(), "return from community menu")
	check(title.start_button.is_visible_in_tree() and title.start_button.text == "新游戏" and title.get_node("Menu/Load").text == "读取存档" and not title.has_node("Menu/Actions/Abilities") and title.has_node("Menu/Load"), "normal menu")
	if not whitebox:
		title._launch(slots.DEBUG_MAP)
		check(current_scene == title and title.get_node("Menu").visible, "debug launch blocked")
	var play: String = ProjectSettings.get_setting_with_override("application/run/play_scene")
	check(change_scene_to_file(play) == OK, "start")
	await scene_changed
	var stage = current_scene
	# Check the initial snapshot before a patrol can legitimately open a door.
	_check_initial_doors(stage)
	_check_room_access(stage)
	await process_frame
	var hud = stage.get_node("Overlay/Location")
	var menu = hud.get_node("PauseMenu")
	var sheet = hud.get_node("BodyInspector")
	check(not stage.debug_factory and not stage.player.debug_all_spells, "normal gameplay")
	var vault = stage.mission.vault
	check(vault != null and vault.kind == "safe" and vault.door.has_lock and vault.loot.any(func(item):return item.key_for == stage.exit_gate.access_code), "exit card in locked monitoring safe")
	check(ResourceLoader.exists("res://pixel_top/furniture/monitor-console.svg") and ResourceLoader.exists("res://pixel_top/models/monitor-console.tscn"), "monitor console exports")
	_check_drop_rebound(stage)
	check(not stage.mission.cargo.held_card and not stage.mission.cargo.stored_card, "no debug card in normal game")
	# Sweep the real footprint along every generated spur up to the closed door.
	for path: Array in stage.get_node("Floor").active_plan.branches.values():
		for i in range(1,path.size()):
			var a: Vector2 = stage.MapFloor.world(path[i-1].x,path[i-1].y)
			var b: Vector2 = stage.MapFloor.world(path[i].x,path[i].y)
			if i==1: a = a.move_toward(b,26)
			check(not stage.player.test_move(Transform2D(0,a),b-a),"branch clearance")
	check(menu.open_menu() and menu.save_button.is_visible_in_tree() and menu.load_button.is_visible_in_tree(), "pause")
	check(menu.panel.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) < 1.0, "pause centered on viewport")
	var clock: Rect2 = hud.console.run_clock.get_global_rect()
	check(clock.end.x <= hud.event_log.toggle.get_global_rect().position.x and clock.position.x > hud.console.meters.get_global_rect().end.x, "clock between meters and history")
	check((menu.fit_list != null) == whitebox, "fit editor follows edition")
	if not whitebox:
		var old_fit: float = stage.player.body.binding_at(&"wrist").durability if stage.player.body.is_worn(&"wrist") else -1.0
		stage.player.body.set_sample_fit(&"wrist", 27)
		if old_fit >= 0: check(stage.player.body.binding_at(&"wrist").durability == old_fit, "release rejects fit edits")
	check((menu.open_console != null) == whitebox and (menu.console != null) == whitebox, "pause tools")
	check(ResourceLoader.exists("res://factory/mouth_plug_preview.gd") == whitebox, "mouth plug preview follows edition")
	for asset in ["factory/art/portrait_mouth_plug.tres", "factory/art/portrait_mouth_plug.png"]:
		check(ResourceLoader.exists("res://" + asset), "mouth plug runtime art: " + asset)
	_check_rope_tools(whitebox, menu)
	for suffix in ["png", "tres"]:
		check(ResourceLoader.exists("res://factory/art/portrait_chastity_belt." + suffix),
				"chastity: runtime art in both editions")
	check(menu.egg_buttons.size() == (5 if whitebox else 0) and (menu.egg_count != null) == whitebox, "egg console controls follow edition")
	if whitebox:
		menu.open_console.pressed.emit()
		check(menu.console.is_visible_in_tree() and menu.practice.is_visible_in_tree(), "equipment console")
		check(menu.console.find_child("MouthPlugZoom", true, false) != null, "whitebox mouth plug comparison")
		menu.back.pressed.emit()
	menu.resume.pressed.emit()
	sheet._open()
	check(sheet.backdrop.visible, "body details")
	check((sheet.trial != null) == whitebox and (sheet.add_lock != null) == whitebox and (sheet.equip != null) == whitebox, "equipment tools")
	check((sheet.nipple_rings != null) == whitebox and (sheet.motor_mode != null) == whitebox, "ring controls follow edition")
	check((sheet.shock_mode != null) == whitebox, "collar intensity control follows edition")
	for asset in ["items/models/gear/shock_collar.glb", "factory/art/commands/shock_collar.svg"]:
		check(ResourceLoader.exists("res://" + asset), "collar runtime art in both editions: " + asset)
	check(sheet.add_egg_buttons.size() == (2 if whitebox else 0), "egg tools follow edition")
	sheet._select(&"wrist")
	sheet._close()
	if not whitebox:
		stage.debug_factory = true
		stage.player.debug_all_spells = true
		check(not stage.debug_factory and not stage.player.debug_all_spells, "debug overrides")
		check(not hud.get_node("StruggleTrial").start_practice(), "practice blocked")
		check(not slots.load_run(self, {"debug":true}) and not has_meta(slots.PENDING), "debug save blocked")
	_collect_mixed_documents(stage)
	# Advance both sequences before saving, so a restart from the seed fails.
	_next_world_rolls(stage)
	var encounter = stage.get_node("PatrolEncounter")
	encounter._place_decoy()
	var drone = encounter.patrols.get_child(0)
	drone.pursuing_decoy = true
	drone.begin_chase()
	stage.player.bolt_fired.emit(Vector2.RIGHT,drone,0.5,5)
	var state = load("res://factory/run_state.gd")
	var actor_id: String = stage.player.build.progress.run_id
	stage.player.step.begin(Vector2.RIGHT, 2.0, 0.35, 0.5, 1.0, false)
	stage.player._advance_step(0.05)
	var phase: float = stage.player.step.phase
	check(phase > 0 and menu.open_menu() and state.blocked(stage).is_empty(), "pause mid-step")
	var data: Dictionary = state.capture(stage)
	check(not actor_id.is_empty() and actor_id == data.id, "saving preserves identity")
	await process_frame
	check(data.run_seconds > 0.0 and stage.run_seconds == data.run_seconds, "run clock stops on pause")
	var legacy: Dictionary = data.duplicate()
	legacy.erase("run_seconds")
	check(slots._can_restore(legacy), "save without run clock")
	for bad_time in [-1.0, NAN, INF, "invalid"]:
		legacy.run_seconds = bad_time
		check(not slots._can_restore(legacy), "invalid run clock rejected")
	check(stage.player.step.phase == phase and stage.player.stamina == data.actor.values.stamina, "simulation frozen")
	var incomplete: Dictionary = data.duplicate()
	incomplete.items = {}
	check(not slots._can_restore(incomplete), "incomplete inventory rejected")
	check(data.shift.bolts.size() == 1, "in-flight bolt captured")
	# Exercise the on-disk format without touching any of the player's slots.
	var probe := "user://verify_%d_%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()]
	var written: bool = slots._write_temp(probe, data)
	var record: Dictionary = slots._read(probe)
	if FileAccess.file_exists(probe):
		check(DirAccess.remove_absolute(probe) == OK, "probe cleanup")
	if not written or not record.has("data"):
		check(false, "save round trip")
		quit(1)
		return
	check(record.data.survey.rows == data.survey.rows, "exploration encoding")
	var rolls := _next_world_rolls(stage)
	check(slots.load_run(self, record.data), "normal load")
	await scene_changed
	var field: Rect2 = current_scene.Playfield.rect(root.get_visible_rect().size)
	var on_screen: Vector2 = current_scene.get_canvas_transform() * current_scene.player.global_position
	check(on_screen.distance_to(field.get_center()) < 1.0, "load centers the player in the playfield")
	var resumed: Dictionary = state.capture(current_scene)
	check(resumed.run_seconds == data.run_seconds, "run clock restored with fractional seconds")
	check(current_scene.player.step.active and current_scene.player.step.phase == phase, "resume mid-step")
	check(current_scene.mission.cargo.tiers == [1,1,1] and current_scene.mission.cargo.score == 6, "mixed document credit after load")
	check(resumed.shift.bolts == data.shift.bolts, "bolt flight after load")
	check(current_scene.get_node("Patrols").get_child(0).pursuing_decoy, "decoy pursuit after load")
	check(_next_world_rolls(current_scene) == rolls, "key drops and trap layout after load")
	await process_frame
	check(not has_meta(&"load_error") and current_scene.run_seed == data.seed and not current_scene.debug_factory, "normal restore")
	# Use a fresh stationary actor. Keep the player's save slots untouched.
	check(change_scene_to_file(play) == OK, "trial start")
	await scene_changed
	hud = current_scene.get_node("Overlay/Location")
	sheet = hud.get_node("BodyInspector")
	menu = hud.get_node("PauseMenu")
	var trial = hud.get_node("StruggleTrial")
	var way = state.Binding.Method.STRUGGLE
	for point in current_scene.player.body._worn:
		if current_scene.player.escape.can_choose_qte_method(point,way):
			sheet._select(point)
			sheet._act(way)
			break
	if not trial.live:
		check(false, "live trial fixture")
		quit(1)
		return
	var side: int = trial.round_state.active_side
	trial._set_input(side,&"key",true)
	trial._advance_round(0.08)
	trial.pause_button.pressed.emit()
	check(paused and menu.visible and not trial.can_process(), "trial paused")
	check(menu.panel.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) < 1.0, "trial pause centered on viewport")
	var snap: Dictionary = state.capture(current_scene)
	await process_frame
	check(snap.trial == state.capture(current_scene).trial, "frozen trial")
	incomplete = snap.duplicate(true)
	incomplete.trial.state.erase("held")
	check(not slots._can_restore(incomplete), "incomplete trial rejected")
	if not slots._can_restore(snap) or not slots.load_run(self, snap):
		check(false, "trial load")
		quit(1)
		return
	await scene_changed
	trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	check(not paused and trial.live and trial.round_state == current_scene.player.escape.balance, "trial reconnected")
	check(state.capture(current_scene).trial == snap.trial, "trial progress")
	trial._close()
	if whitebox:
		check(change_scene_to_file(slots.DEBUG_MAP) == OK, "debug start")
		await scene_changed
		var actor = current_scene.player
		check(current_scene.debug_factory and actor.debug_all_spells and actor.build.loadout.size() == actor.Talents.OPTIONS.size(), "whitebox spells")
		var card = actor.inventory.item_at(actor.Inventory.Slot.MOUTH)
		check(card != null and card.key_for == current_scene.exit_gate.access_code and current_scene.mission.cargo.held_card, "debug exit card")
		_check_initial_doors(current_scene)
		var post = current_scene.get_node_or_null("PracticePost")
		check(post != null and post.is_in_group(&"melee_targets"), "debug practice post")
		_check_debug_access(current_scene)
		_check_loaded_grip(current_scene)
		await _check_reverse_drawer(current_scene)
	# Let playback and the outgoing scene release resources before shutdown.
	current_scene.get_node("Overlay/Location/PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.2).timeout
	if not failed: print("EDITION_OK ", edition)
	quit(1 if failed else 0)
