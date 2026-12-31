extends "res://tools/verify_touch.gd"

const Catalog := preload("res://items/catalog.gd")
const Security := preload("res://factory/security.gd")
const Patrol := Security.Patrol
const Terminal := preload("res://factory/security_terminal.gd")
const Furnishing := preload("res://pixel_top/furnishing.gd")
var stage
var e
var s: Security

func bind_stage():
	stage = current_scene
	e = stage.get_node("PatrolEncounter")
	s = e.security

func _terminal(id: int, cancel := false):
	var desk = stage.scenery.filter(func(prop):return prop is Furnishing and prop.kind=="monitor-console").front()
	var p = stage.player
	var at: Vector2 = desk.to_global(Vector2(0,desk.extent.y*0.5+11))
	p.global_position = at
	p.force_update_transform()
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	await physics_frame
	check(stage.interaction_slot(desk) == 0,"security: reachable terminal")
	check(stage.interaction_target(desk.global_position) == desk,"security: pointer at console")
	check(stage.interaction_target() == desk,"security: action key targets desk")
	if not stage.try_interact(desk,&"interact"):
		check(false,"security: interaction opens menu")
		return
	await process_frame
	var panel = stage.ui.get_node("SecurityTerminal")
	check(paused and panel is Terminal,"security: modal pause")
	if cancel:
		panel._close()
		check(not paused and s.command < 0,"security: cancel preserves use")
	else:
		var button: Button = panel.find_child("Command%d" % id,true,false)
		check(button != null and not button.disabled,"security: enabled choice")
		button.pressed.emit()
		check(not paused and s.command == id and stage.interaction_slot(desk)<0,"security: one use")
	await process_frame

func _counts():
	for row in [[0,4,3,9],[19,4,3,9],[20,4,4,10],[39,4,4,10],[40,5,4,12],[69,5,4,12],[70,5,5,13],[89,5,5,13],[90,6,5,14],[99,6,5,14],[100,6,6,16]]:
		e.change_alert(row[0]-e.alert.value)
		var drones := 0
		for unit in e.units:
			if unit.kind == Patrol.Kind.DRONE: drones += 1
			elif unit.kind == Patrol.Kind.BOX and not unit.iron:
				var health_by_tier := [51,64,77,89] if unit.elite else [34,43,51,60]
				check(unit.max_health==health_by_tier[e.alert.tier] and unit.health==unit.max_health,"security: box health at %s" % row[0])
		check(drones==row[1] and s.live_count()==row[1]+row[2] and s.limit()==row[3],"security: count at %s" % row[0])
	for kind in 2:
		var unit = e.units[kind]
		for i in 6:
			e.alert.value = [0,20,40,70,90,100][i]
			s.disabled(unit)
			check(unit.repair_left == [[300,240,180,120,90,60],[360,300,240,180,150,120]][kind][i],"security: downtime")
		unit.repair_left = 0

func _patrol_recovery(elite: bool) -> void:
	for kind in [Patrol.Kind.DRONE, Patrol.Kind.BOX]:
		var u := Patrol.new()
		u.kind = kind
		u.max_health = Patrol.DRONE_HEALTH if kind == Patrol.Kind.DRONE else Patrol.BOX_HEALTH
		u.base_health = u.max_health
		u.health = u.max_health
		if elite: u.make_elite(2)
		u.take_hit(5,false)
		var hp := u.health
		u._recover(8.0)
		check(u.health == hp, "security: wait eight seconds before healing")
		for i in 60: u._recover(1.0/60.0)
		check(u.health == hp+1, "security: one point per second")
		u._recover(0.75)
		u.take_hit(1,false)
		u._recover(8.25)
		check(u.health == hp, "security: hit resets delay and fractional point")
		for mode in [Patrol.Mode.CHASE, Patrol.Mode.SEARCH, Patrol.Mode.ESCORT]:
			u.mode = mode
			u._recover(15.0)
			u.mode = Patrol.Mode.RETURN
			u._recover(8.75)
			check(u.health == hp, "security: new wait after chase, search or escort")
		u._apply_stun(1.0,true)
		u._recover(15.0)
		u.down_left = 0.0
		u.mode = Patrol.Mode.INVESTIGATE
		u._recover(8.5)
		check(u.health == hp, "security: no progress during stun")
		u._recover(0.5)
		check(u.health == hp+1, "security: investigation counts as quiet time")
		u._recover(90.0)
		check(u.health == u.max_health and u.recovery == 0.0 and u.peace == 0.0, "security: health cap clears timers")
		u._beam.free()
		u.free()

func _shutdown():
	var unit = e.units[0]
	var history = stage.get_node("Overlay/Location").event_log
	unit.stock = 0
	unit.reload_left = 8
	unit.global_position = stage.player.global_position+Vector2(26,0)
	unit.take_hit(999,false)
	var notice = history.entries.back()
	check(notice.compact() and notice.icon.get_width() == notice.icon.get_height() and "停机" in notice.words and "警戒" in notice.words, "shutdown reports exact alert and one sprite frame")
	var count: int = stage.get_node("GroundItems").get_child_count()
	check(unit.health==0 and unit.bonus_claimed and unit.repair_left==60,"security: down and bonus")
	unit._recover(90.0)
	check(unit.health == 0 and unit.repair_left == 60,"security: no healing past shutdown")
	s.advance(59.9)
	check(unit.health==0 and unit.boot_left==0,"security: no early wake")
	s.advance(0.11)
	check("重启" in history.entries.back().words and history.entries.back().icon == notice.icon, "nearby restart warning")
	check(unit.health==0 and unit.boot_left==3 and unit.repair_count==0,"security: warning does not count as restart")
	s.advance(2.99)
	check(unit.health==0,"security: delay")
	s.advance(0.02)
	check(unit.health==roundi(Patrol.DRONE_HEALTH*1.75) and unit.stock==7 and unit.mode==Patrol.Mode.RETURN and unit.collision_layer>0,"security: restored")
	unit.take_hit(999,false)
	check(stage.get_node("GroundItems").get_child_count()==count+1 and stage.get_node("GroundItems").get_child(-1).item.is_shard,"security: repeat drone drops only a shard")
	check(unit.repair_left==240 and unit.repair_count==1,"security: second repair adds three minutes")
	unit.cargo.append(Catalog.make(&"master_key"))
	s.advance(239.9)
	check(unit.health==0 and unit.boot_left==0,"security: second repair waits full time")
	s.advance(0.11)
	s.advance(3)
	unit.take_hit(999,false)
	check(unit.repair_left==420 and unit.repair_count==2,"security: third repair adds six minutes")
	check(e.units[1].repair_count==0,"security: counts are per unit")
	check(stage.get_node("GroundItems").get_child_count()==count+3 and unit.cargo.is_empty(),"security: actual cargo survives bonus gate")

func _reinforce():
	# Leave one minute on the third repair before starting the temporary alarm wave.
	s.advance(360)
	e._quiet_seconds = 89.0
	for i in 6: e.trigger_alarm(stage.player.global_position)
	check(e._quiet_seconds==0.0,"quiet: alarm resets elapsed time")
	check(s.live_count()==16 and e.units.size()==17,"security: alarm cap")
	var extra = e.units.back()
	check(extra.reinforcement and extra.mode==Patrol.Mode.INVESTIGATE,"security: alarm investigation")
	for unit in e.units: unit.disengage()
	var first = e.units[0]
	first.global_position = stage.player.global_position+Vector2.RIGHT*150
	s.advance(60)
	check(first.health==0 and first.repair_left==0 and first.repair_count==2,"security: repair waits for capacity without counting a restart")
	stage.player.invisible_left = 0.0
	extra.begin_chase()
	check(extra.mode==Patrol.Mode.CHASE,"security: chase started")
	s.advance(59.9)
	check(s.live_count()==16,"security: no early retirement")
	s.advance(0.2)
	check(s.live_count()==12 and extra.retire_left==120,"security: chase retains drone")
	s.advance(0.1)
	check(first.health>0 and first.repair_count==3,"security: slot released, one restart")
	extra.disengage()
	stage.player.invisible_left = 90
	s.advance(120)
	await process_frame
	check(s.live_count()==12,"security: alarm expires")
	for unit in e.units:
		if unit.kind==Patrol.Kind.BOX:
			unit.take_hit(999,false)
			if unit.iron: check(unit.repair_left==0,"security: no boss repair")
			else: check(unit.repair_left==120,"security: independent first box repair")
	e.call_box()
	e._advance_dispatch(4.9)
	check(e._dispatch==null,"security: summon delay")
	e._advance_dispatch(0.11)
	check(e._dispatch and e._dispatch.reinforcement,"security: summon at five seconds")
	e._dispatch = null
	var route = first.circuit
	stage.reset_after_custody()
	check(s.live_count()==12 and not first.bonus_claimed and first.circuit!=route,"security: repair, rotate, rearm")
	check(e.units.all(func(unit): return unit.repair_count==0),"security: custody resets all repair counters")
	await process_frame

func run() -> void:
	for elite in [false,true]: _patrol_recovery(elite)
	seed(31416)
	preload("res://factory/alert_rules.gd").initial = 0
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	check(stage.custody_count == 0,"custody: opening is not a capture")
	stage.player.invisible_left = 90.0
	for slot in stage.player.body._worn.keys(): stage.player.body.remove_binding(slot)
	e.change_alert(19)
	stage.player.invisible_left = 0.0
	e.units[0].begin_chase(false)
	e._quiet_seconds = 89.0
	e._advance_quiet(1.0)
	check(e._quiet_seconds==0.0,"quiet: spotted before deadline")
	e.units[0].disengage()
	stage.player.invisible_left = 90.0
	e._advance_quiet(89.9)
	check(e.alert.value==19,"quiet: too soon")
	e._advance_quiet(0.1)
	check(e.alert.value==17,"quiet: first period")
	e._advance_quiet(90.0)
	check(e.alert.value==15,"quiet: second period")
	var listener = e.units[0]
	var origin = listener.global_position
	var fronts = e._sound_zones.propagate(e._floor_plan.location_at(origin), origin, 1.0)
	e._investigate_at(origin,fronts)
	listener.advance_investigation(5.0)
	check(e.alert.value==13,"quiet: sound checked")
	e._advance_quiet(19.5)
	e._investigate_at(origin,fronts)
	listener.advance_investigation(5.0)
	check(e.alert.value==13,"quiet: shared cooldown")
	e._advance_quiet(0.5)
	e._investigate_at(origin,fronts)
	listener.advance_investigation(5.0)
	check(e.alert.value==11,"quiet: second sound after 20 seconds")
	e._advance_quiet(20.0)
	e._investigate_at(origin,fronts,false)
	listener.advance_investigation(5.0)
	check(e.alert.value==11,"quiet: radio alarm excluded")
	e.change_alert(8)
	e._check_result(true)
	e._check_result(true)
	check(e.alert.value==6,"quiet: consecutive checks")
	e._check_result(false)
	e._check_result(true)
	check(e.alert.value==3,"quiet: broken streak")
	e._passed_last_check=false
	_counts()
	_shutdown()
	await _reinforce()
	await _terminal(0,true)
	var box = e.units.filter(func(unit): return unit.kind==Patrol.Kind.BOX).front()
	box.global_position = stage.player.global_position + Vector2.RIGHT*150
	var ground := stage.get_node("GroundItems") as Node
	var start_drops := ground.get_child_count()
	box.take_hit(999,false)
	s.advance(120)
	box.take_hit(999,false)
	check(box.repair_left==300,"security: second box repair")
	s.advance(300)
	box.take_hit(999,false)
	check(box.repair_left==480,"security: third box repair")
	var shards := ground.get_children().slice(start_drops).filter(func(g): return g.item and g.item.is_shard)
	check(shards.size()==3 and shards.all(func(g): return g.item.rarity==3 and g.item.effect_fraction==0.4 and g.item.quantity==1),"security: each box death drops a rare shard")
	var bag = stage.player.inventory
	var left = bag.Slot.LEFT_HAND
	var right = bag.Slot.RIGHT_HAND
	for i in 3:
		check(bag.receive(Catalog.make(&"pointed_shard"),left,1),"security: collect shard")
	check(bag.item_at(left).quantity==3 and not bag.can_receive(left,Catalog.make(&"pointed_shard")),"security: stack capped at three")
	check(bag.receive(Catalog.make(&"pointed_shard"),right,1) and bag.item_at(right).quantity==1,"security: fourth shard uses a new slot")
	check(not bag.can_stack(bag.item_at(right),Catalog.make(&"sharp_shard")),"security: shard grades do not mix")
	bag.use_held(right)
	check(not bag.item_at(right),"security: single-use shard removed")
	await _terminal(Security.Command.MAINTENANCE)
	var drone = e.units[0]
	drone.take_hit(999,false)
	s.advance(175)
	check(drone.repair_left==60 and not s.execute(1),"security: paused repair and single use")
	e._quiet_seconds = 42.0
	e._noise_cooldown = 12.0
	e._passed_last_check = true
	var patrols: Array = e.saved_enemies().filter(func(u): return u.kind != Patrol.Kind.TURRET)
	var patients: Array[int] = []
	for elite in [false,true]:
		var patient: Patrol = patrols.filter(func(u): return u.kind == Patrol.Kind.DRONE and u.elite == elite and u.health > 0 and not e.on_assignment(u)).front()
		patient.disengage()
		patient.health = patient.max_health - 3
		patient._recover(8.5)
		patients.append(patrols.find(patient))
	var snap := State.capture(stage)
	for index in patients:
		check(snap.shift.units[index].get("recovery") == 0.5, "security: save fractional recovery")
	check(State.Slots._can_restore(snap),"security: valid save")
	check(snap.custody_count == 1,"custody: save completed returns")
	var invalid_custody := snap.duplicate()
	for invalid in [-1,1.5,"2"]:
		invalid_custody.custody_count = invalid
		check(not State.Slots._can_restore(invalid_custody),"custody: reject invalid count")
	var bad_stack := snap.duplicate(true)
	var record: Array = bad_stack.items.records[bad_stack.items.held[left]-1]
	record[1] = 4
	check(not State.Slots._can_restore(bad_stack),"security: reject invalid shard count")
	record[1] = 3
	record[10].shard = 3
	check(not State.Slots._can_restore(bad_stack),"security: reject mixed shard grades")
	var broken := snap.duplicate(true)
	broken.shift.security.command = 4
	check(not State.Slots._can_restore(broken),"security: reject invalid terminal")
	broken.shift.security.command = 0
	broken.shift.units[0].repair_left = -1.0
	check(not State.Slots._can_restore(broken),"security: reject invalid repair timer")
	broken = snap.duplicate(true)
	broken.shift.units[0].repair_count = -1
	check(not State.Slots._can_restore(broken),"security: reject invalid repair count")
	broken.shift.units[0].repair_count = 1
	broken.shift.units[0].repair_left = 481.0
	check(not State.Slots._can_restore(broken),"security: reject excess repair time")
	broken = snap.duplicate(true)
	var healing: Dictionary = broken.shift.units[patients.front()]
	healing.recovery = 1.0
	check(not State.Slots._can_restore(broken),"security: reject banked whole point")
	healing.recovery = 0.5
	healing.peace = 1.0
	check(not State.Slots._can_restore(broken),"security: reject recovery before delay")
	healing.peace = NAN
	check(not State.Slots._can_restore(broken),"security: reject invalid patrol delay")
	var legacy := snap.duplicate(true)
	legacy.erase("custody_count")
	for key in ["_quiet_seconds","_noise_cooldown","_passed_last_check","_noise_epoch"]: legacy.shift.timers.erase(key)
	for row in legacy.shift.units:
		row.erase("peace")
		row.erase("recovery")
		row.erase("noise_epoch")
		row.erase("repair_count")
		row.repair_left = minf(row.repair_left,120.0)
	check(State.Slots._can_restore(legacy),"security: accept pre-counter save")
	legacy.shift.erase("security")
	for row in legacy.shift.units:
		for field in ["repair_left","boot_left","bonus_claimed","reinforcement","retire_left"]: row.erase(field)
	check(State.Slots._can_restore(legacy),"security: accept old save")
	# Live boxes in an earlier save could have more health than their new maximum.
	for row in snap.shift.units:
		if row.kind==Patrol.Kind.BOX and not row.has("iron") and row.health>0:
			row.health = 119 if row.elite else 79
	if State.Slots.load_run(self,bytes_to_var(var_to_bytes(snap))):
		await scene_changed
		await physics_frame
		bind_stage()
		patrols = e.saved_enemies().filter(func(u): return u.kind != Patrol.Kind.TURRET)
		for index in patients:
			var patient: Patrol = patrols[index]
			check(patient.elite == snap.shift.units[index].elite and patient.recovery >= 0.5 and patient.recovery < 0.7, "security: reload patrol rank and fractional recovery")
			for i in 30: patient._physics_process(1.0/60.0)
			check(patient.health == patient.max_health-2, "security: patrol heals on physics ticks")
		check(stage.custody_count == 1,"custody: restore without another capture")
		var active_boxes = e.units.filter(func(u): return u.kind==Patrol.Kind.BOX and not u.iron and u.health>0)
		check(not active_boxes.is_empty() and active_boxes.all(func(u): return u.health==u.max_health),"security: cap legacy boxes when restoring")
		check(absf(e._quiet_seconds-42.0)<0.2 and absf(e._noise_cooldown-12.0)<0.2 and e._passed_last_check,"quiet: restore timing and streak")
		drone = e.units[0]
		bag = stage.player.inventory
		var stack = bag.item_at(left)
		check(stack and stack.is_shard and stack.effect_fraction==0.25 and stack.quantity==3,"security: restore shard stack")
		for i in [2,1,0]:
			bag.use_held(left)
			check((not bag.item_at(left)) if i==0 else (stack.quantity==i and stack.stack_members.size()==i-1 and stack.usable()),"security: consume one shard")
		check(s.command==0 and absf(s.remaining-5)<0.2 and drone.repair_left==60 and drone.bonus_claimed,"security: restore timers and loot")
		box = e.units.filter(func(unit): return unit.kind==Patrol.Kind.BOX).front()
		check(box.repair_count==2 and box.repair_left>470,"security: reload extended timer")
		s.advance(s.remaining+1)
		check(is_equal_approx(drone.repair_left,59.0),"security: resume after maintenance")
		s.advance(box.repair_left)
		s.advance(3)
		box.take_hit(999,false)
		check(box.repair_left==660,"security: fourth repair after load")
	else: check(false,"security: reload")
	stage.reset_after_custody()
	await _terminal(Security.Command.INSPECTION)
	var before: float = e._inspection_left
	e._advance_inspection(10)
	check(e._inspection_left==before,"security: paused inspection")
	stage.reset_after_custody()
	await _terminal(Security.Command.RECORDS)
	check(e.alert.value==85,"security: -15")
	stage.reset_after_custody()
	check(s.execute(2) and e.alert.value==70,"security: high floor")
	stage.reset_after_custody()
	e.change_alert(-8)
	check(e.alert.value==70 and s.reduction()==15,"security: only records bypass floor")
	await _terminal(Security.Command.RECORDS)
	check(e.alert.value==55,"security: records remove high alert")
	stage.reset_after_custody()
	e.change_alert(-55)
	check(not s.execute(2) and s.command<0,"security: no wasted charge")
	e.change_alert(70)
	await _terminal(Security.Command.TRACKING)
	await physics_frame
	await physics_frame
	stage.open_map()
	check(stage.minimap._tracking_units and stage.overview._tracking_units,"security: map feed")
	stage.overview.dismissed.emit()
	s.advance(60)
	await physics_frame
	await physics_frame
	check(not stage.minimap._tracking_units,"security: tracking expires")
	var carrier = e.units[1]
	var prior: int = stage.custody_count
	e._start_escort(carrier)
	check(stage.custody_count == prior,"custody: escort start pays nothing")
	e._stage = e.Transfer.RETURN_PLAYER
	carrier.global_position = e._return_point.move_toward(e.destination_door.global_position,17.0)
	stage.player.global_position = e._return_point
	e._trail = PackedVector2Array([stage.player.global_position,carrier.global_position])
	e._route.assign([{"at":carrier.global_position}])
	e._advance_escort(0.0)
	check(stage.custody_count == prior+1,"custody: count actual arrival beyond the reward cap")
	check(s.command==-1 and e.alert.value==78 and e._stage==e.Transfer.FITTING and carrier.mode==Patrol.Mode.ESCORT,"security: arrival resets terminal without interrupting transfer")
	if State.Slots.load_run(self,legacy):
		await scene_changed
		await physics_frame
		bind_stage()
		check(stage.custody_count == 0,"custody: pre-counter saves start at zero")
		check(e.units[0].repair_left>0 and e.units[0].bonus_claimed and s.command==-1,"security: legacy downtime initialized")
	else: check(false,"security: load legacy")
	unload_current_scene()
	await create_timer(0.5).timeout
	print("SECURITY ",checks," checks ",errors," errors")
	quit(int(errors>0))
