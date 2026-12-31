extends "res://tools/verify_miracle.gd"

const DT := 1.0/60
const MID := Vector2(2850,524)

func _health(b) -> void:
	check(b.health==432 and b.max_health==432 and is_equal_approx(b.speed,28.8),"iron starts at 432 health and 28.8 speed")
	b.apply_alert(3)
	check(b.health==432 and b.max_health==432,"alert scaling excludes iron")
	for pair in [[289,1],[288,2],[145,2],[144,3]]:
		b.health = pair[0]
		check(b.phase_for_health()==pair[1],"phase boundary at "+str(b.health))
	b.health = b.MAX_HP
	for stage in [1,2,3]:
		b.phase = stage
		b.release()
		check(is_equal_approx(b.attack_wait,[1.2,1.2,0.7][stage-1]),"iron: normal recovery at phase " + str(stage))
	b.phase = 1

func _pursuit(p,b) -> void:
	b.global_position = MID
	b.rotation = 0
	p.global_position = MID+Vector2.RIGHT*40
	b.begin_chase(false)
	b.attack_wait = 0
	b.tactics.threat = p.global_position
	b.tactics._start(b,b.Tactics.Move.COVER,MID,6.0)
	b._physics_process(DT)
	check(b.tactics.move==b.Tactics.Move.NONE and b.act!=b.Act.FREE,"visible target ends idle cover immediately")
	b.release()
	b.heat = 0
	b.cooldowns.clear()
	b._start_attack(b.Act.CLAW,Vector2.RIGHT*40)
	var locked: Vector2 = b.aim
	p.global_position += Vector2.DOWN*15
	b._physics_process(DT)
	check(b.last_seen==p.global_position and b.aim==locked,"visible motion updates sighting without redirecting strike")
	b.release()
	b.heat = 0
	b.cooldowns.clear()
	for angle in [0.0,PI*.5,PI,-PI*.5]:
		b.global_position = MID
		b.rotation = angle
		var axis := Vector2.from_angle(angle)
		p.global_position = MID+axis*35
		b.begin_chase(false)
		b.attack_wait = 10
		b._physics_process(DT)
		var mark: Vector2 = b.last_seen
		p.global_position = MID-axis*36
		b.follow = true
		b.distant = 1
		b._physics_process(DT)
		check(b.last_seen==mark and not b.follow and b.distant==0,"break sight clears combo and charge buildup")
		for i in 180:
			b._physics_process(DT)
			if b.last_seen==p.global_position: break
		check(b.mode==b.Mode.CHASE and b.last_seen==p.global_position and b.sees_actor(),"reacquire behind from "+str(angle))
		check(b.attack_wait>6 and b.act==b.Act.FREE,"search preserves attack delay")
	b.global_position = MID
	b.rotation = 0
	b.last_seen = MID
	b.memory_left = .6
	p.global_position = MID+Vector2.RIGHT*260
	for i in 40: b._physics_process(DT)
	check(b.mode==b.Mode.RETURN,"scanning cannot refresh an unseen target")
	p.global_position = MID+Vector2.RIGHT*38

func _sight(e,p,b) -> void:
	b.global_position = MID
	b.rotation = 0
	b.begin_chase(false)
	b.attack_wait = 60
	b.tactics.threat = p.global_position
	b.tactics._start(b,b.Tactics.Move.COVER,MID,.1)
	for i in 9: b._physics_process(DT)
	check(b.mode==b.Mode.CHASE and b.sees_actor() and b.attack_wait>59,"cover ends without cancelling chase or resetting recovery")
	e._place_decoy(MID+Vector2(42,1))
	b._physics_process(DT)
	check(not b.pursuing_decoy and b.last_seen==p.global_position,"visible closer player keeps aggro")
	var changes := 0
	for i in 30:
		e.decoy.global_position = MID+Vector2(32 if i%2==0 else -32,1)
		var before: bool = b.pursuing_decoy
		b._physics_process(DT)
		if before!=b.pursuing_decoy: changes+=1
	check(changes==1 and b.pursuing_decoy and b.last_seen.x>MID.x,"no switching or hidden tracking on alternating sight")
	var snapshot = e.get_parent().RunState.capture(e.get_parent())
	check(Slots._can_restore(snapshot),"save during flicker")
	for i in 16: b._physics_process(DT)
	check(not b.pursuing_decoy and b.last_seen==p.global_position,"sustained loss allows retarget")
	e.decoy.global_position = MID+Vector2(32,1)
	b._physics_process(DT)
	check(b.pursuing_decoy,"closer visible decoy attracts again")
	e._dismiss_decoy()
	b._physics_process(DT)
	check(not b.pursuing_decoy,"expired decoy releases immediately")
	b.attack_wait = 0
	b._start_attack(b.Act.JAB,p.global_position-b.global_position)
	p.invisible_left = 1
	e._visibility_changed(true)
	b._physics_process(DT)
	check(b.mode==b.Mode.SEARCH and b.act==b.Act.FREE and not p.capture_arm,"invisibility cancels attack immediately")
	p.invisible_left = 0
	e._visibility_changed(false)

func _rotation(p,b) -> void:
	b.begin_chase(false)
	p.global_position = b.global_position
	b.rotation = PI
	p.mana = 0
	b.cooldowns.clear()
	b.attack_wait = 0
	b._physics_process(DT)
	check(b.act!=b.Act.FREE,"overlap on reappearance can resolve")
	b.release()
	p.global_position = MID+Vector2.RIGHT*35
	b.phase = 2
	b.heat = 0
	b.last_move = b.Act.CLAW
	for i in 12:
		b.attack_wait = 0
		b.cooldowns.clear()
		var previous = b.last_move
		b.plan_attack(Vector2.RIGHT*35,DT)
		check(b.act!=b.Act.FREE and b.act!=previous and not (previous in b.GRABS and b.act in b.GRABS),"rotate eligible moves on tick "+str(i))
		b.release()
	check(b._pick_attack({b.Act.JAB:1})==b.Act.JAB,"only eligible move remains usable")
	b.last_move = b.Act.JAB
	check(b._pick_attack({b.Act.JAB:1,b.Act.CLAW:1})==b.Act.CLAW,"alternate grabs if only grabs are ready")
	b.follow = true
	check(b._pick_attack({b.Act.CLAW:1,b.Act.SWEEP:1})==b.Act.CLAW,"sweep follow-up preserved")
	b.follow = false
	var row = current_scene.RunState._take(b,b.FIELDS)
	check(b.valid_state(row,0),"attack history snapshot")
	row.last_move = b.Act.HOLD
	check(not b.valid_state(row,0),"reject non-attack history")
	row.erase("last_move")
	row.prior_move = b.Act.BREACH
	check(not b.valid_state(row,0),"reject non-attack in second history slot")
	row.erase("prior_move")
	row.decoy_lost = INF
	check(not b.valid_state(row,0),"reject invalid lost-sight time")
	row.erase("decoy_lost")
	check(b.valid_state(row,0),"legacy iron snapshot")
	b.heat = 0
	b.phase = 1

func _door(e,p,b) -> void:
	var d = e._doors_by_room["暂存间"][0]
	p.global_position = d.to_global(Vector2(-3,18))
	b.global_position = d.to_global(Vector2(-3,-18))
	b.rotation = b.global_position.angle_to_point(p.global_position)
	b.begin_chase(false)
	b._start_attack(b.Act.CLAW,p.global_position-b.global_position)
	b._update_behavior(.1)
	check(b.act==b.Act.CLAW and b.left<.9,"telegraph survives brief obstruction")
	b._update_behavior(.9)
	check(not p.capture_arm and b.act==b.Act.FREE,"closed door still blocks contact")
	b._start_attack(b.Act.CLAW,p.global_position-b.global_position)
	b._update_behavior(.1)
	d.break_panel()
	b._update_behavior(.9)
	check(p.capture_arm==b,"clear line at contact resolves grab")
	b.release()
	b.heat = 0
	var guard = e.units[0]
	guard.global_position = d.to_global(Vector2(-3,-9))
	p.global_position = d.to_global(Vector2(-3,59))
	b.global_position = d.to_global(Vector2(-3,-40))
	for body in [guard,p,b]: body.force_update_transform()
	guard.begin_chase(false)
	b.begin_chase(false)
	b.attack_wait = 60
	var retried := false
	for i in 270:
		b._physics_process(DT)
		if b.tactics.move!=b.Tactics.Move.NONE:
			retried = true
			break
	check(retried,"stationary door queue triggers recovery even on a clear grid")
	guard.global_position = MID
	guard.force_update_transform()
	for i in 300:
		b._physics_process(DT)
		if b.global_position.distance_to(p.global_position)<22: break
	check(b.mode==b.Mode.CHASE and b.global_position.distance_to(p.global_position)<22,"cross after queue clears")

func _interruptions(e,p,b) -> void:
	b.disengage()
	b.global_position = MID
	p.global_position = MID+Vector2.RIGHT*36
	for unit in [b,p]: unit.force_update_transform()
	for move in b.MOVES:
		b.begin_chase(false)
		b.special.cooldown = 0
		check(b._start_attack(move,p.global_position-MID),"start interruptible action "+str(move))
		p.invisible_left = 1
		e._visibility_changed(true)
		check(b.mode==b.Mode.SEARCH and b.act==b.Act.FREE and b.special.phase==b.special.Phase.IDLE,"cloak immediately breaks aim "+str(move))
		p.invisible_left = 0
		e._visibility_changed(false)
		b.heat = 0
		b.rest = 0
	b.begin_chase(false)
	b._start_attack(b.Act.JAB,p.global_position-MID)
	b.disengage()
	for i in 30: b._physics_process(DT)
	check(b.act==b.Act.FREE and not p.capture_arm,"a discarded attack cannot land after disengagement")
	b.begin_chase(false)
	b._start_attack(b.Act.WINDUP,p.global_position-MID)
	b._update_behavior(1)
	var axis: Vector2 = b.aim
	p.invisible_left = 1
	e._visibility_changed(true)
	b._physics_process(DT)
	check(b.act==b.Act.CHARGE and b.aim==axis,"launched charge keeps the committed heading")
	p.invisible_left = 0
	e._visibility_changed(false)
	b.disengage()
	b.heat = 0
	b.cooldowns.clear()
	b.special.cooldown = 0

func _memory(e,p,b) -> void:
	b.global_position = MID
	b.rotation = 0
	p.global_position = MID+Vector2.RIGHT*70
	b.begin_chase(false)
	b._start_attack(b.Act.ANCHOR,p.global_position-MID)
	var axis: Vector2 = b.special.axis
	p.global_position += Vector2.DOWN*15
	b._physics_process(DT)
	var mark: Vector2 = b.last_seen
	check(mark==p.global_position and b.special.axis==axis,"track sight without steering anchor")
	p.global_position = MID+Vector2.RIGHT*300
	var seconds: float = b.memory_left
	for i in 60: b._physics_process(DT)
	check(b.last_seen==mark and is_equal_approx(b.memory_left,seconds-1),"unseen anchor flight consumes memory once")
	b.disengage()
	b.heat = 0
	b.rotation = 0
	p.global_position = MID+Vector2.RIGHT*40
	b.begin_chase(false)
	b.attack_wait = 20
	b.tactics.threat = p.global_position
	b.tactics._start(b,b.Tactics.Move.COVER,MID,6)
	p.global_position = MID-Vector2.RIGHT*45
	for i in 150: b._physics_process(DT)
	check(b.last_seen==p.global_position and b.tactics.move==b.Tactics.Move.NONE,"scan from cover and react to a visible return")
	b.disengage()
	for road in b.lanes.edges:
		var inward: Vector2 = road.direction_to(b.lanes.edges[road])
		b.global_position = road
		b.rotation = inward.angle()
		p.global_position = b.lanes.edges[road]+inward*15
		b.begin_chase(false)
		p.invisible_left = 1
		e._visibility_changed(true)
		b.memory_left = .5
		for i in 31: b._physics_process(DT)
		check(b.mode==b.Mode.RETURN and b.memory_left==0,"entrance cannot freeze expired sighting")
		p.invisible_left = 0
		e._visibility_changed(false)
		# Reset the return step so the new sighting test is independent of the home circuit.
		b.global_position = road
		b.rotation = inward.angle()
		b.investigate(p.global_position)
		var visible_point: Vector2 = road+inward*9+inward.orthogonal()*24
		p.global_position = visible_point
		for i in 32: b._physics_process(DT)
		p.global_position = road-inward*120
		check(not b.sees_actor(),"entrance: move behind the current field of view")
		for i in 12: b._physics_process(DT)
		check(b.spotted_for==0,"broken sight clears identification at entrance")
		p.global_position = visible_point
		for i in 40: b._physics_process(DT)
		check(b.mode==b.Mode.INVESTIGATE and b.spotted_for>0,"normal spotting time at entrance")
		for i in 10: b._physics_process(DT)
		check(b.mode==b.Mode.CHASE,"live sight supersedes old investigation")
		b.disengage()
		b.heat = 0

func _projection(s,e,p,b) -> void:
	p.global_position = MID+Vector2.RIGHT*300
	b.global_position = MID
	b.rotation = 0
	b.begin_chase(false)
	var point := MID+Vector2.RIGHT*30
	p.decoy_cast.emit(point)
	for i in 90: b._physics_process(DT)
	check(b.recognized_decoy and not b.pursuing_decoy,"identify the projection")
	b.disengage()
	b.rotation = 0
	b._physics_process(DT)
	check(not b.pursuing_decoy,"ignore the same projection on patrol")
	var row: Dictionary = s.RunState._take(b,b.FIELDS)
	check(b.valid_state(row,0) and row.recognized_decoy,"remember recognition in snapshot")
	row.recognized_decoy = 1
	check(not b.valid_state(row,0),"reject invalid recognition")
	row.erase("recognized_decoy")
	check(b.valid_state(row,0),"accept snapshot predating recognition")
	b.rotation = 0
	p.decoy_cast.emit(point)
	b._physics_process(DT)
	check(b.pursuing_decoy and not b.recognized_decoy,"a fresh cast at the same spot works")
	for i in 20: b._physics_process(DT)
	e._dismiss_decoy()
	p.global_position = point
	b.rotation = 0
	b._physics_process(DT)
	check(not b.pursuing_decoy and is_equal_approx(b.spotted_for,DT),"projection spotting cannot transfer to the player")
	b.disengage()

func _blocked_goals(e,p,b) -> void:
	# Synchronize the actual collision bodies before checking occupied destinations.
	for u in e.units: u.set_physics_process(false)
	e.set_physics_process(false)
	p.set_physics_process(false)
	var box = e.units[1]
	e.units[0].global_position = MID+Vector2.RIGHT*200
	b.global_position = MID
	p.global_position = MID+Vector2.RIGHT*75
	b.rotation = 0
	b.phase = 1
	b.heat = 0
	b.rest = 0
	p.mana = 0
	b.cooldowns.clear()
	b.begin_chase(false)
	var t = b.tactics
	t.threat = p.global_position
	var goal := MID-Vector2.RIGHT*35
	box.global_position = MID-Vector2.RIGHT*18
	await physics_frame
	await physics_frame
	t._start(b,t.Move.COVER,goal,6)
	b.attack_wait = 5
	for i in 16: b._physics_process(DT)
	check(t.move==t.Move.COVER,"an intermediate hull does not invalidate an open goal")
	box.global_position = goal
	await physics_frame
	await physics_frame
	for i in 16: b._physics_process(DT)
	check(t.move==t.Move.NONE and b.mode==b.Mode.CHASE,"occupied retreat destination yields to pursuit")
	b.global_position = MID
	t._start(b,t.Move.FLANK,goal,3)
	for i in 16: b._physics_process(DT)
	check(t.move==t.Move.NONE,"occupied flank does not loop around the other hull")
	b.global_position = MID
	b.attack_wait = 0
	b.cooldowns.clear()
	b.last_move = b.Act.CLAW
	b.prior_move = b.Act.SWEEP
	check(b._pick_attack({b.Act.CLAW:1,b.Act.SWEEP:10,b.Act.HAMMER:1})==b.Act.HAMMER,"third legal move breaks alternating pair")
	check(b._pick_attack({b.Act.CLAW:1,b.Act.SWEEP:1})==b.Act.SWEEP,"two legal moves can still alternate")
	var offset: Vector2 = p.global_position-MID
	for i in 2:
		b.attack_wait = 0
		b.plan_attack(offset,DT)
		check(b.act in b.GRABS,"midrange opening still uses a grab")
		b._finish(false)
	check(b.prior_move in b.GRABS and b.last_move in b.GRABS and b.misses==2,"two missed grabs recorded")
	box.global_position = MID+Vector2.RIGHT*34
	await physics_frame
	await physics_frame
	b.cooldowns.clear()
	b.attack_wait = 0
	b.plan_attack(offset,DT)
	check(b.act in b.GRABS,"never charge through an ally to interrupt a loop")
	b._finish(false)
	box.global_position = goal
	await physics_frame
	await physics_frame
	b.cooldowns.clear()
	b.attack_wait = 0
	b.plan_attack(offset,DT)
	check(b.act==b.Act.WINDUP,"clear gap after failed grabs enables charge")
	b.release()
	b.prior_move = b.Act.CLAW
	b.last_move = b.Act.JAB
	b.attack_wait = 0
	b.plan_attack(offset,DT)
	check(b.act in b.GRABS,"pressure respects charge cooldown")
	b.disengage()
	b.begin_chase(false)
	check(b.misses==0,"new chase cannot inherit a failed combination")

func run() -> void:
	Progress.storage_path = "user://iron-behavior-%d.cfg" % OS.get_process_id()
	var s = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	seed(812)
	root.add_child(s)
	current_scene = s
	await physics_frame
	await physics_frame
	var p = s.player
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.apply_fitted_posture(p.Posture.STANDING,MID+Vector2.RIGHT*38)
	var e = s.get_node("PatrolEncounter")
	e.destroyed = 5
	e._check_iron()
	var b = e.iron_unit
	_health(b)
	_pursuit(p,b)
	_sight(e,p,b)
	_rotation(p,b)
	_door(e,p,b)
	_interruptions(e,p,b)
	_memory(e,p,b)
	_projection(s,e,p,b)
	await _blocked_goals(e,p,b)
	print("IRON BEHAVIOR ",checks," checks ",failures," failures")
	unload_current_scene()
	await create_timer(.5).timeout
	quit(int(failures>0))
