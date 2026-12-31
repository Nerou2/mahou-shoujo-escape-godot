extends "res://tools/verify_miracle.gd"

func click_unit(unit: Node2D) -> void:
	for down in [true,false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		button.position = unit.get_global_transform_with_canvas().origin
		root.push_input(button,true)

func run() -> void:
	Progress.storage_path = "user://iron-dock-%d.cfg" % OS.get_process_id()
	set_meta(&"opening_seed",15)
	seed(812)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	await physics_frame
	var s = current_scene
	var e = s.get_node("PatrolEncounter")
	var dock = e.iron_dock
	var at: Vector2 = dock.global_position
	var count: int = e.units.size()
	check(s.get_node("Floor").location_at(at)==e.Rooms.HALL,"iron dock: main aisle")
	check(not dock.visible and not s.perception.known.has(dock.chassis),"iron dock: no remote discovery")
	check(not e.iron_unit and not dock.chassis.is_in_group(&"melee_targets"),"iron dock: no dormant combat target")
	for mount in e._mount_sites:
		check(at.distance_to(mount)>45,"iron dock: clear of turret reserves")
	check(s.traps.plates.keys().all(func(key): return (Vector2(key)*s.traps.GRID).distance_to(at)>=dock.CLEARANCE),"iron dock: no floor plate under hull")
	if s.lines:
		for line in s.lines.devices:
			check(line.nearest(at).distance_to(at)>40,"iron dock: clear of tripwires")
	e.destroyed = 4
	var legacy = bytes_to_var(var_to_bytes(s.RunState.capture(s)))
	check(legacy.shift.iron_dock==at,"iron dock: record the berth")
	legacy.shift.iron_dock = Vector2.INF
	check(not Slots._can_restore(legacy),"iron dock: reject invalid position")
	legacy.shift.erase("iron_dock")
	var plate := Vector2i((at/s.traps.GRID).round())
	legacy.world.traps[plate] = s.traps.UNROLLED
	for row in legacy.world.lines.get("rows",{}).values(): row[3] = true
	await reload_stage()
	s = current_scene
	e = s.get_node("PatrolEncounter")
	dock = e.iron_dock
	check(dock.global_position==at and dock.chassis and not e.iron_unit,"iron dock: stable on dormant reload")
	var parked = dock.chassis
	var p = s.player
	var approach := at+Vector2(65,21)
	p.global_position = approach
	p.force_update_transform()
	s.camera.reset_smoothing()
	s.camera.force_update_scroll()
	for i in 12: await physics_frame
	var survey = s.perception
	check(dock.visible and not survey.known.has(parked) and not survey.indices.has(parked),"iron dock: parked hull visible without a survey entry")
	check(not parked.is_in_group(&"survey_fixtures") and s.describe_fixture(parked).is_empty(),"iron dock: no dormant inspection or details")
	check(not parked.has_method(&"_draw_status") and not parked.has_method(&"take_hit"),"iron dock: dormant hull has no combat display or damage receiver")
	survey.on_spell_cast(p.PERCEPTION,p.Spell.Result.SUCCESS,p.Spell.Method.HANDS)
	check(not survey.sensed.has(parked) and not survey.indices.has(parked),"iron dock: perception spell cannot discover dormant iron")
	var hit: int = survey.scene_at(at)
	click_unit(parked)
	check(hit>=0 and hit==survey._surface_at(at) and survey.selected==hit and not survey.enemy_at(hit),"iron dock: click passes through to floor without a combat target")
	var room = survey.sight.room
	var exposed = room.exposed.duplicate()
	room.exposed.clear()
	dock._physics_process(0)
	check(survey.sight.can_see(at) and not dock.visible,"iron dock: remembered floor does not reveal hidden chassis")
	room.exposed = exposed
	dock._physics_process(0)
	check(dock.visible,"iron dock: chassis reappears in direct sight")
	check(not e.iron_unit and e.units.size()==count and parked.global_position==at,"iron dock: proximity alone leaves iron parked")
	check(p.test_move(Transform2D(0,at+Vector2.RIGHT*25),Vector2.LEFT*25),"iron dock: chassis blocks movement")
	e.destroyed = 5
	e._check_iron()
	var b = e.iron_unit
	check(b.visible and b.global_position==at and not dock.chassis,"iron dock: visible handoff at same point")
	survey._process(0)
	check(survey.selected==hit,"iron dock: awakening keeps the floor selected")
	click_unit(b)
	check(survey.enemy_at(survey.selected)==b,"iron dock: only the awakened boss can be targeted")
	check(b.is_in_group(&"melee_targets") and b.health==b.max_health and s.describe_fixture(b)[4].ends_with("patrol-iron.tscn"),"iron dock: active iron retains combat and inspection")
	check(e.units.size()==count+1 and b.mode==b.Mode.INVESTIGATE and b.sound_origin==approach,"iron dock: one active investigator")
	check(not b.lanes.mouth(at).is_finite() and e.grid_for(b).can_stand(at),"iron dock: vacated path is clear")
	# Retreat beyond melee reach while still in sight, so he has to advance.
	p.global_position = at+Vector2(119,21)
	p.force_update_transform()
	var previous := at
	var largest := 0.0
	for i in 85:
		await physics_frame
		largest = maxf(largest,previous.distance_to(b.global_position))
		previous = b.global_position
	check(largest<1.0 and previous.distance_to(p.global_position)<at.distance_to(p.global_position)-8,"iron dock: walks toward sighting without a jump")
	await reload_stage()
	s = current_scene
	e = s.get_node("PatrolEncounter")
	check(e.iron_unit and not e.iron_dock.chassis and e.iron_unit.global_position.distance_to(previous)<2,"iron dock: live reload preserves movement")
	e.iron_unit.take_hit(999,false)
	s.reset_after_custody()
	e._check_iron()
	check(not e.iron_dock.chassis and e.iron_unit.health==0,"iron dock: neither death nor custody refills dock")
	if Slots.load_run(self,legacy):
		await scene_changed
		await physics_frame
		s = current_scene
		dock = s.get_node("PatrolEncounter").iron_dock
		check(dock.chassis!=null and s.traps.plates.has(plate) and dock.global_position.distance_to(Vector2(plate)*s.traps.GRID)>=dock.CLEARANCE,"iron dock: avoid a restored plate on legacy load")
		if s.lines:
			for line in s.lines.devices:
				check(line.scanned and legacy.world.lines.rows.has(line.strip.position),"iron dock: retain scanned tripwires")
		var relocated: Vector2 = dock.global_position
		s.traps.reset_layout()
		check(s.traps.plates.keys().all(func(key): return (Vector2(key)*s.traps.GRID).distance_to(relocated)>=dock.CLEARANCE),"iron dock: next trap layout clears the berth")
		await reload_stage()
		check(current_scene.get_node("PatrolEncounter").iron_dock.global_position==relocated,"iron dock: keep migrated position across later saves")
	else: check(false,"iron dock: load legacy stage")
	print("IRON DOCK ",checks," checks ",failures," failures")
	unload_current_scene()
	for i in 14: await process_frame
	quit(int(failures>0))
