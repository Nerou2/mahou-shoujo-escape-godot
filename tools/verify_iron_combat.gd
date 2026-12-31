extends "res://tools/verify_miracle.gd"

var bolts := 0

func _measure(p,b) -> void:
	p.bolt_fired.connect(func(_d,_t,_c,damage): bolts += damage)
	for stats in [Vector3i(5,5,5),Vector3i(5,10,10),Vector3i(7,7,7),Vector3i(8,8,8),Vector3i(10,5,5),Vector3i(10,10,10)]:
		p.build.points = stats
		p._sync_stamina_limit()
		var results := []
		for kind in ["melee","bolt","mixed","charged"]:
			b.health = b.max_health
			b.phase = 1
			p.stamina = p.stamina_limit
			p.mana = p.mana_limit
			p.cancel_cast()
			p.spell_cooldowns.clear()
			p.techniques.punch_left = 0
			p.techniques.swing_left = 0
			bolts = 0
			for frame in 300:
				p._advance_cooldowns(1.0/60)
				var melee: bool = kind=="melee" or (kind=="mixed" and frame<144)
				p.techniques.punch_held = melee
				p.techniques.advance(1.0/60,true)
				if melee: continue
				if not p.casting and p.cooldown_left(p.BOLT)<=0:
					p.press_bolt(&"test",b)
					if kind!="charged": p.release_bolt(&"test")
				if p.casting:
					p._advance_cast(1.0/60)
					if p.bolt_charge>=1: p.release_bolt(&"test")
			var output: int = b.max_health-b.health+bolts
			results.append([output,roundi(p.stamina),roundi(p.mana)])
			check(output>0, "balance sample "+kind+str(stats))
		print("IRON 5s ",stats," [damage, stamina, mana] melee bolt mixed charged ",results)
	p.cancel_cast()
	p.techniques.cancel_input()
	p.spell_cooldowns.clear()
	b.health = b.max_health
	b.phase = 1

func _fixed_kicks(p,b) -> void:
	var heading: float = p.marker.global_rotation
	var start: Vector2 = b.global_position
	p.body.equip_binding(&"mid_thigh")
	p.apply_fitted_posture(p.Posture.SITTING,p.global_position)
	p.marker.global_rotation = PI/2
	b.global_position = p.global_position+Vector2.RIGHT*16
	for state in [&"overheat",&"fault"]:
		b.set(state,5.0)
		b.direct_chase = false
		var hp: int = b.health
		p.techniques.kick_requested = true
		p.techniques.advance(p.techniques.kick_left,true)
		check(b.health==hp-1 and b.direct_chase,"bound seated kick deals one direct damage during "+state)
		hp = b.health
		b.take_hit(1,false)
		check(b.health==hp-2,"ordinary one damage still amplified during "+state)
		b.set(state,0.0)
	p.techniques.advance(p.techniques.kick_left,true)
	p.body.take_off(&"mid_thigh")
	p.apply_fitted_posture(p.Posture.STANDING,p.global_position)
	p.marker.global_rotation = heading
	b.global_position = start

func _combat(s,p,b) -> void:
	b.begin_chase(false)
	b.sight_cooldown = 30.0
	b.take_hit(1,true)
	check(is_equal_approx(b.down_left,.6),"first kick interrupts")
	b.down_left = 0
	b.take_hit(1,true)
	check(b.down_left==0 and b.health==b.MAX_HP-2,"second kick deals damage without stun lock")
	b.take_hit(b.health-b.MAX_HP*2/3,false)
	check(b.phase==2,"phase two threshold")
	b.take_hit(b.health-b.MAX_HP/3,false)
	check(b.phase==3,"phase three threshold")
	b.disengage()
	b._recover(150)
	check(b.phase==3 and b.health==b.MAX_HP,"repairs do not demote")
	b.begin_chase(false)
	b.heat = 90.0
	b._start_attack(b.Act.JAB,Vector2.UP*32)
	b._physics_process(.5)
	check(b.overheat==5 and b.down_left==5 and b.heat==0 and not p.capture_arm,"overheat after miss")
	b.take_hit(10,false)
	check(b.health==b.MAX_HP-15,"exposed core")
	_fixed_kicks(p,b)
	b.down_left = 0
	b.overheat = 0
	b.heat = 0
	b._start_attack(b.Act.SWEEP,Vector2.RIGHT*20)
	b._update_behavior(.74)
	check(b.rest==1.2 and b.misses==2,"whiff recovery")
	b.rest = 0
	p.mana = 80
	p.spell_cooldowns[p.BOLT.id] = .5
	p.spell_cooldowns[p.STAMINA_LOCK] = 1.0
	b._start_attack(b.Act.PULSE,Vector2.LEFT*20)
	b._update_behavior(1)
	check(p.mana==65 and p.cooldown_left(p.BOLT)==2.5 and p.stamina_lock_left==1,"pulse only delays spells")
	var home: Vector2 = p.global_position
	p.global_position -= Vector2.RIGHT*24
	b.global_position = home + Vector2.RIGHT*38
	b.attack_wait = 0
	check(b._start_attack(b.Act.ANCHOR,p.global_position-b.global_position),"anchor cast")
	b.special.advance(b,.81)
	for i in 30:
		b.special.advance(b,1.0/60)
		if p.tow_source == b: break
	check(p.tow_source==b and not p.capture_arm,"anchor connects without capture")
	var before: Vector2 = p.global_position
	b.special.advance(b,.25)
	check(p.global_position.x>before.x,"tether pulls")
	var data = bytes_to_var(var_to_bytes(s.RunState.capture(s)))
	check(Slots._can_restore(data),"snapshot mid tether")
	var bad = data.duplicate(true)
	for row in bad.shift.units:
		if row.has("iron"): row.iron.heat = INF
	check(not Slots._can_restore(bad),"reject heat infinity")
	var knife = p.make_magic_knife(3)
	p.magic_knives.append(knife)
	check(p.inventory.receive(knife,1,p.held_height(1),p.held_height(1)),"hold blade")
	check(s.lines.can_cut_anchor(),"cut enabled")
	s.lines.cut_anchor()
	s.lines.cut_anchor()
	check(not p.tow_source and knife.uses_spent==1 and b.attack_wait>0,"one cut and safe recovery")
	p.global_position = home
	b.global_position = home + Vector2.RIGHT*20
	b._start_attack(b.Act.HAMMER,Vector2.LEFT*20)
	var initial: float = p.stamina
	b._update_behavior(1.21)
	check(p.stamina==initial-25 and b.rest==1.8 and not p.body.sealed_suit and not p.being_escorted,"nonlethal hammer core")
	b.rest = 0
	b.disengage()
	b.cooldowns.clear()
	b.heat = 0

func _lanes(p,b) -> void:
	var gate = b.lanes.barrier
	check(gate.get_child_count()==4,"four lane borders")
	for shape in gate.get_children():
		var road: Vector2 = b.lanes.exits.reduce(func(a,c): return a if a.distance_to(shape.position)<c.distance_to(shape.position) else c)
		var inward: Vector2 = road.direction_to(shape.position)
		var inside: Vector2 = shape.position+inward*15
		check(b.lanes.redirect(inside)==road and b.lanes.redirect(road)==road,"redirect only within spur")
		b.global_position = road
		p.global_position = inside
		b.rotation = inward.angle()
		b.begin_chase(false)
		var hit: KinematicCollision2D = b.move_and_collide(inward*60,true)
		check(hit!=null and hit.get_collider()==gate,"physical heavy limit")
		check((p.collision_mask & gate.collision_layer)==0,"player can pass")
		b.special.cooldown = 15
		b.cooldowns[b.Act.PULSE] = 10.0
		for j in 110: b._physics_process(1.0/60)
		check(b.mode==b.Mode.RETURN and b.withdraw>0,"leave entrance")
		var start: Vector2 = b.global_position
		b.take_hit(1,false)
		for j in 60: b._physics_process(1.0/60)
		check(start.distance_to(b.global_position)>5 and b.mode!=b.Mode.CHASE,"retreat even under fire")
		b.withdraw = 0
		b.lane_wait = 0
		b.global_position = inside
		b.restore_ai()
		check(b.global_position==road,"legacy unit inside spur")

func _shoot(s,p,b,kind: String) -> void:
	var shot = s.MagicBolt.new()
	s.add_child(shot)
	shot.direction = p.marker.global_position.direction_to(b.global_position)
	shot.damage = 2
	if kind in ["wave","strong"]:
		shot.launch_wave(p,s.get_node("Sight"),kind=="strong")
	else:
		if kind=="gun": shot.gun_rank = 1
		shot.launch(p,s.get_node("Sight"),p.marker.global_position+shot.direction*6)
	for frame in 80:
		if shot._impact_left>0 or shot.is_queued_for_deletion(): break
		shot._physics_process(1.0/60)
	check(shot._impact_left>0,"shot reached the target")
	shot.free()

func _shield(s,p,b) -> void:
	var hp: int = b.health
	var e = b.encounter
	var count: int = e.iron_mounts.size()
	_shoot(s,p,b,"bolt")
	check(b.health==hp-2 and b.shield_left==5 and b.shield_cooldown==10,"opening bolt hurts and deploys shield")
	check(e.iron_mounts.size()==count and b.act==b.Act.DEPLOY,"counter starts with a windup")
	var state = bytes_to_var(var_to_bytes(s.RunState._take(b,b.FIELDS)))
	check(b.valid_state(state,0),"save active shield")
	var bad = state.duplicate(true)
	bad.shield_left = 6.0
	check(not b.valid_state(bad,0),"reject oversized shield timer")
	bad = state.duplicate(true)
	bad.left = b.DEPLOY_WINDUP + .1
	check(not b.valid_state(bad,0),"reject oversized deployment timer")
	b.shield_left = 0
	s.RunState._put(b,b.FIELDS,state)
	b.restore_ai()
	b._physics_process(.05)
	var remaining: float = b.shield_left
	var cd: float = b.shield_cooldown
	for kind in ["bolt","gun","wave","strong"]:
		var recoil: Vector2 = b.recoil
		b._art.block_time = 0
		_shoot(s,p,b,kind)
		check(b.health==hp-2 and b.recoil==recoil and b._art.block_time>0,"shield intercepts "+kind)
	check(remaining>0 and b.shield_left==remaining and b.shield_cooldown==cd,"blocked hits cannot extend shield")
	check(e.iron_mounts.size()==count,"blocked hits do not skip windup")
	b._update_behavior(b.left-.01)
	check(e.iron_mounts.size()==count and b.act==b.Act.DEPLOY,"no early deployment")
	b._update_behavior(.01)
	check(e.iron_mounts.size()==count+1 and b.act==b.Act.RETRACT,"place exactly once before recovery")
	var site: Vector2 = e.iron_mounts.back().global_position
	var offset: Vector2 = site-b.global_position
	check(offset.dot(b.shield_axis())<0 and offset.dot(b.global_transform.x)<0 and offset.length()>2*b.hull_radius,"deploy clear of the chassis behind the shield")
	check(site.is_equal_approx(b._art.deploy_site) and e.grid_for(b).clear_between(b.global_position,site),"deployment effect follows a reachable mount")
	var alternate: Vector2 = b._deployment_site()
	check(alternate.is_finite() and (alternate-b.global_position).dot(b.aim)<0 and alternate.distance_to(site)>2*b.hull_radius,"a second turret fits behind iron without stacking")
	var retract = s.RunState._take(b,b.FIELDS)
	check(b.valid_state(retract,0),"save recovery")
	b._update_behavior(b.DEPLOY_RECOVERY-.01)
	check(b.act==b.Act.RETRACT and b.shield_left==remaining,"shield remains up in recovery")
	b._update_behavior(.01)
	check(b.act==b.Act.FREE and e.iron_mounts.size()==count+1,"recovery completes without replacement")
	var origin: Vector2 = b.global_position
	var axis: Vector2 = b.shield_axis()
	for degrees in [60,61,90,180]:
		var start := origin + axis.rotated(deg_to_rad(degrees))*44
		check(b.shield_contact(start,origin).is_finite()==(degrees==60),"shield angular boundary "+str(degrees))
	var flank: Vector2 = origin + axis.rotated(deg_to_rad(61))*b.SHIELD_RADIUS
	var step := flank.direction_to(origin+axis*7)*3
	check(not b.shield_contact(flank-step,flank+step).is_finite() and not b.shield_contact(flank+step,flank+step*2).is_finite(),"oblique flank shot stays clear after entry")
	var incoming: Vector2 = origin + axis*(b.SHIELD_RADIUS+.2)
	b.global_position += axis*.4
	check(b.shield_contact(incoming,incoming-axis*3).is_finite(),"moving shield sweeps incoming shot")
	b.global_position = origin
	check(not b.shield_contact(origin+axis*20,origin+axis*40).is_finite(),"outgoing shot bypasses shield")
	s._launch_capsule(p.global_position,origin)
	const Flight := preload("res://factory/capsule_flight.gd")
	var flight = s.get_children().filter(func(node): return node is Flight).back()
	flight._advance(1.0)
	check(flight.is_queued_for_deletion() and not flight.landed and b.down_left==0,"capsule intercepted before impact")
	var wait: float = b.withdraw
	b.withdraw = .001
	b._physics_process(.01)
	check(b.shield_left>0 and b.peek_count==0,"shield lasts beyond watch")
	b.shield_left = .01
	b._physics_process(.01)
	check(b.shield_left==0 and not b.shield_contact(incoming,origin).is_finite(),"shield expiry opens arc")
	s.RunState._put(b,b.FIELDS,state)
	b.restore_ai()
	b.withdraw = wait
	b.take_hit(1,false)
	check(b.health==hp-3 and b.act==b.Act.DEPLOY,"direct damage ignores shield without interrupting deployment")
	b.release()

func _peeks(s,p,b) -> void:
	var roads: Array = b.lanes.edges.keys()
	var road: Vector2 = roads[0]
	var edge: Vector2 = b.lanes.edges[road]
	var inward := road.direction_to(edge)
	var inside := edge+inward*8
	var lip := edge-inward*8
	var main := edge-inward*29
	b.global_position = road
	b.rotation = inward.angle()
	p.global_position = inside
	b.begin_chase(false)
	b.special.cooldown = 15
	b.attack_wait = 10
	for move in b.MOVES: b.cooldowns[move] = b.MOVES[move].y
	var dt := 1.0/60
	for pos in [inside,edge-inward,inside]:
		p.global_position = pos
		b._physics_process(dt)
	check(b.peek_road==road and b.peek_count==0,"first hide and lip jitter do not count")
	check(b.shield_left==0,"first hide alone does not trigger a shield")
	await physics_frame
	var hp: int = b.health
	_shoot(s,p,b,"gun")
	check(b.health==hp-2 and b.shield_left==5 and b.shield_road==Vector2.ZERO,"first ranged hit triggers without peek history")
	check(b.encounter.iron_mounts.is_empty() and b.act==b.Act.DEPLOY,"gunshot starts deployment")
	b.take_hit(1,false)
	check(b.act==b.Act.DEPLOY,"ordinary punch does not cancel")
	b.interrupt_guard = 1
	b.take_hit(1,true)
	check(b.act==b.Act.DEPLOY,"resisted interrupt keeps deployment")
	b.interrupt_guard = 0
	b.take_hit(1,true)
	check(b.act==b.Act.FREE and b.down_left>0 and b.shield_left==5,"successful interrupt cancels deployment only")
	_shoot(s,p,b,"bolt")
	check(b.health==hp-5,"shield intercepts during interrupted deployment")
	b.down_left = 0
	b.on_ranged_hit(-inward)
	check(b.act==b.Act.FREE and b.encounter.iron_mounts.is_empty() and b.shield_cooldown==10,"interrupt does not reset recovery")
	b.shield_left = 0
	b.shield_cooldown = dt
	b._physics_process(dt)
	for i in 3:
		p.global_position = main if i==1 else lip
		for j in 3: b._physics_process(dt)
		p.global_position = inside
		for j in 3: b._physics_process(dt)
		check(b.peek_count==i+1,"one count per visible round trip")
	var lookout: Vector2 = b.watch_point
	check(b.mode==b.Mode.RETURN and b.withdraw>0 and lookout!=Vector2.ZERO,"third return starts watch")
	p.global_position = lip
	b.take_hit(1,false)
	for j in 120: b._physics_process(dt)
	check(b.mode==b.Mode.RETURN and b.global_position.distance_to(lookout)<2 and b.global_position.distance_to(edge)>road.distance_to(edge)+10,"back away despite shallow peek and hit")
	# Publish the newly spawned body to the physics space before tracing live rounds.
	await physics_frame
	_shield(s,p,b)
	p.global_position = main
	p.invisible_left = 1
	p.visibility_spell_changed.emit(true)
	hp = b.health
	_shoot(s,p,b,"bolt")
	b._physics_process(dt)
	check(b.health==hp and p.invisible_left>0 and b.mode==b.Mode.RETURN and b.withdraw>0 and b.peek_count==3,"shielded shot keeps cloak and watch")
	b.take_hit(1,false)
	check(b.health==hp-1 and p.invisible_left==0 and p.invisible_cooldown==p.spell_duration(p.Talents.INVISIBLE),"direct damage reveals the attacker")
	check(b.mode==b.Mode.CHASE and b.peek_out and b.peek_left==15,"revealing hit resumes chase with memory on main road")
	b._physics_process(dt)
	check(b.shield_left==0 and b.shield_cooldown>0,"open road drops shield but preserves cooldown")
	var state = bytes_to_var(var_to_bytes(s.RunState._take(b,b.FIELDS)))
	check(b.valid_state(state,0),"valid chase memory")
	var bad = state.duplicate(true)
	bad.peek_count = 4
	check(not b.valid_state(bad,0),"reject excess peeks")
	bad = state.duplicate(true)
	bad.peek_left = INF
	check(not b.valid_state(bad,0),"reject nonfinite memory")
	b._forget_peeks()
	s.RunState._put(b,b.FIELDS,state)
	b.restore_ai()
	p.global_position = inside
	b._physics_process(dt)
	b.on_ranged_hit(-b.shield_axis())
	check(b.shield_left==0,"quick return cannot reset cooldown")
	check(b.mode==b.Mode.RETURN and b.withdraw>0 and b.watch_point==lookout,"loaded quick return reuses lookout")
	p.global_position = main
	b._physics_process(dt)
	b.peek_left = dt
	b._physics_process(dt)
	p.global_position = inside
	b._physics_process(dt)
	check(b.peek_count==0 and b.peek_road==road and b.withdraw==0,"expired memory permits a fresh chase")
	p.global_position = lip
	b._physics_process(dt)
	var next: Vector2 = roads[1]
	var next_edge: Vector2 = b.lanes.edges[next]
	b.global_position = next
	b.rotation = next.angle_to_point(next_edge)
	p.global_position = next_edge+next.direction_to(next_edge)*8
	b._physics_process(dt)
	check(b.peek_road==next and b.peek_count==0 and not b.peek_out,"second lane starts clean")
	b.disengage()
	b._forget_peeks()
	b.lane_wait = 0

func _deploy_at_door(p,b) -> void:
	var e = b.encounter
	var d = e._doors_by_room["档案室"][0]
	var count: int = e.iron_mounts.size()
	p.global_position = d.to_global(Vector2(-3,-60))
	b.global_position = d.to_global(Vector2(-3,-16))
	b.force_update_transform()
	check(d.open_for_enemy(p),"open archive for deployment")
	b.shield_road = Vector2.ZERO
	b.shield_source = p.global_position
	b._begin_deployment()
	var expected: Vector2 = d.to_global(Vector2(-3,b.DEPLOY_RANGE-16))
	check(b._art.deploy_site.is_equal_approx(expected),"clear doorway permits a straight rear deployment")
	b._update_behavior(b.DEPLOY_WINDUP*.5)
	check(d.close_for_enemy(p) and e.grid_for(b).can_stand(expected),"door closes with floor still clear beyond it")
	b._update_behavior(b.left)
	check(e.iron_mounts.size()==count and b.act==b.Act.RETRACT and not b._art.deploy_site.is_finite(),"blocked rear skips deployment without placing through a door")
	b._update_behavior(b.left)
	check(b.act==b.Act.FREE,"blocked deployment releases iron")

func _obstacles(s,p,b) -> void:
	var e = b.encounter
	var d = e._doors_by_room["档案室"][0]
	var stool = s.stools[0]
	var home: Vector2 = stool.position
	b.shield_cooldown = 0
	b.tactics = b.Tactics.new()
	b.global_position = d.to_global(Vector2(-3,-36))
	p.global_position = d.to_global(Vector2(-3,58))
	b.rotation = b.global_position.angle_to_point(p.global_position)
	b.begin_chase(false)
	d.close_for_enemy(p)
	check(not e._open_passage(d,b) and b.act==b.Act.BREACH,"first door obstruction")
	b._update_behavior(.2)
	d.open_for_enemy(p)
	b._update_behavior(.02)
	check(not d.breached and b.act==b.Act.FREE,"first opening still lets iron through")
	var guard = b.Tactics.new()
	guard.threat = p.global_position
	guard._retreat(b,e.grid_for(b))
	check(guard.goal!=b.global_position and e.grid_for(b).clear_between(b.global_position,guard.goal) and not b.sight.room.clear_between(guard.goal,guard.threat,b.eye_height),"withdraw behind wall beside open door")
	b.tactics.gates[s.openables.find(d)].left = .01
	b.tactics.advance(b,.02)
	d.close_for_enemy(p)
	e._open_passage(d,b)
	check(not b.tactics.forcing(b,d),"expired door memory")
	d.open_for_enemy(p)
	b._update_behavior(.02)
	check(not b.tactics.obstructed(b,s.cell_gate),"another doorway starts independently")
	stool.relocate(d.to_global(Vector2(-2,0)))
	d.close_for_enemy(p)
	e._open_passage(d,b)
	check(absf(d.to_local(stool.global_position).y)>10,"iron kicks wedged stool")
	stool.relocate(home)
	check(b.act==b.Act.BREACH and b.tactics.forcing(b,d),"second obstruction commits to breach")
	for tick in 179:
		if tick==90:
			p.global_position = d.to_global(Vector2(-3,38))
			b.take_hit(1,false)
		b._physics_process(1.0/60)
	check(b.shield_left==0 and not d.breached,"no shield before three seconds")
	b._physics_process(1.0/60)
	check(b.shield_left>0 and b.act==b.Act.BREACH,"shield while breaching under fire")
	var data = bytes_to_var(var_to_bytes(s.RunState.capture(s)))
	check(Slots._can_restore(data),"forced breach snapshot")
	var row = data.shift.units.filter(func(unit): return unit.has("iron")).front().iron
	var bad = row.duplicate(true)
	bad.tactical_state.gates[s.openables.size()] = bad.tactical_state.gates[s.openables.find(d)]
	check(not b.valid_state(bad,s.openables.size()),"reject invalid door memory")
	b.tactics = b.Tactics.new()
	s.RunState._put(b,b.FIELDS,row)
	b.restore_ai()
	d.open_for_enemy(p)
	b._update_behavior(.2)
	check(b.act==b.Act.BREACH and not d.breached,"opening cannot interrupt restored commitment")
	b._update_behavior(.81)
	check(d.breached and b.act==b.Act.FREE,"breach resolves after four seconds")
	b.disengage()
	b.shield_left = 0
	b.shield_cooldown = 0
	b.tactics = b.Tactics.new()
	var t = b.tactics
	var road: Vector2 = b.lanes.edges.keys()[0]
	var along: Vector2 = road.direction_to(b.lanes.edges[road]).orthogonal()
	var inward: Vector2 = road.direction_to(b.lanes.edges[road])
	var grid = e.grid_for(b)
	for offset in range(24,42):
		p.global_position = road+along*78+inward*offset
		b.global_position = p.global_position-inward*18
		if not grid.clear_between(b.global_position,p.global_position): break
	b.rotation = b.global_position.angle_to_point(p.global_position)
	b.begin_chase(false)
	check(grid.can_stand(b.global_position) and not grid.clear_between(b.global_position,p.global_position) and b.has_line_to(p.global_position) and b.sees_actor(),"wall edge in melee reach but too narrow for iron")
	b.take_hit(1,false)
	for tick in 12: t.advance(b,.25)
	check(t.blocked==0 and t.move==t.Move.NONE and b.shield_left==0,"wall edge melee never triggers shield")
	b.global_position = road+along*78
	p.global_position = road
	b.rotation = b.global_position.angle_to_point(road)
	b.begin_chase(false)
	b.take_hit(1,false)
	for tick in 12: t.advance(b,.25)
	check(t.move==t.Move.NONE and b.shield_left==0,"clear corridor never triggers shield")
	b.attack_wait = 10
	var origin: Vector2 = b.global_position
	var seat: Vector2 = road+along*39
	stool.relocate(seat+inward*20)
	for tick in 90: b._physics_process(1.0/60)
	check(stool.position.is_equal_approx(seat+inward*20),"ignore stool outside pursuit line")
	b.global_position = origin
	stool.relocate(seat)
	var drift := 0.0
	for tick in 120:
		b._physics_process(1.0/60)
		drift = maxf(drift,absf(inward.dot(b.global_position-origin)))
		if tick==20: check(stool.position==seat,"no remote kick")
	check(drift<1 and b.global_position.distance_to(road)<36,"iron continues straight past stool")
	check(absf(inward.dot(stool.position-seat))>b.hull_radius+stool.radius and grid.clear_between(origin,road),"kick clears full pursuit line")
	b.global_position = origin
	stool.relocate(seat)
	b.act = b.Act.CHARGE
	b.aim = -along
	b.left = .5
	for tick in 14: b._update_behavior(1.0/60)
	check(b.act==b.Act.CHARGE and b.down_left==0 and b.global_position.distance_to(road)<32 and stool.position!=seat,"charge displaces stool without stopping")
	b.release()
	var second = s.stools[1]
	var other_home: Vector2 = second.position
	b.global_position = origin
	stool.relocate(seat+inward*7)
	second.relocate(seat-inward*7)
	b.act = b.Act.CHARGE
	b.aim = -along
	b.left = .5
	for tick in 14:
		b._update_behavior(1.0/60)
		if stool.position!=seat+inward*7 or second.position!=seat-inward*7:
			check(stool.position!=seat+inward*7 and second.position!=seat-inward*7,"both adjacent seats displaced on first impact")
			break
	check(b.act==b.Act.CHARGE and b.down_left==0 and grid.clear_between(origin,road),"charge clears both adjacent stools in the same sweep")
	second.relocate(other_home)
	b.release()
	b.global_position = origin
	b.attack_wait = 10
	stool.relocate(seat)
	# Isolate the fallback by holding movement until the stall timer expires.
	for tick in 12:
		if tick==2:
			b.take_hit(1,false)
			b.rest = 1.2
			t.advance(b,1.2)
			b.rest = 0
		t.advance(b,.25)
	check(t.move==t.Move.FLANK and b.shield_left>0,"detour under fire around stool")
	var start: Vector2 = b.global_position
	for tick in 180:
		if t.move==t.Move.NONE: break
		b._physics_process(1.0/60)
	check(b.global_position.distance_to(start)>12 and t.move==t.Move.NONE,"iron follows alternate approach")
	b.global_position = start
	for tick in 12: t.advance(b,.25)
	check(t.move==t.Move.COVER,"repeated obstruction changes tactics")
	var cover: Vector2 = t.goal
	check(e.grid_for(b).can_stand(cover) and e.grid_for(b).clear_between(start,cover),"retreat uses reachable space")
	for tick in 45: b._physics_process(1.0/60)
	check(b.global_position.distance_to(cover)<start.distance_to(cover),"moving to cover")
	stool.relocate(home)
	b.disengage()
	b.tactics.advance(b,.1)
	check(t.move==t.Move.NONE,"stop maneuver on disengage")
	b.shield_left = 0
	b.shield_cooldown = 0

func _legacy_transfer(s,p,b) -> void:
	var floor_map = s.get_node("Floor")
	var side := Vector2.ZERO
	for path in floor_map.active_plan.branches.values():
		var n: Vector2 = path[0].direction_to(path[1])
		var point: Vector2 = path[0]+n*15+n.orthogonal()*17.5
		side = floor_map.world(point.x,point.y)
		check(b.lanes.mouth(side).is_finite(),"wide doorway belongs to spur")
		check(not b.pickup_point(side).is_finite(),"deep spur requires a box")
	b.global_position = side
	p.apply_fitted_posture(p.Posture.STANDING,side)
	p.body.equip_binding(&"suit",p.body.Binding.Kind.LATEX_SUIT,false,true)
	check(p.body.is_worn(&"suit") and not p.body.sealed_suit,"type I before boss capture")
	b.encounter._start_escort(b)
	check(not p.body.sealed_suit and p.body.binding_at(&"suit").has_lock,"boss pickup preserves locked type I")
	var data = bytes_to_var(var_to_bytes(s.RunState.capture(s)))
	var row = data.shift.units[data.shift.escort.carrier]
	for k in b.FIELDS:
		if k not in b.REQUIRED_FIELDS: row.iron.erase(k)
	check(Slots._can_restore(data),"legacy spur escort snapshot")
	if not Slots.load_run(self,data):
		check(false,"load legacy spur escort")
		return
	await scene_changed
	await physics_frame
	var patrol = current_scene.get_node("PatrolEncounter")
	var boss = patrol.iron_unit
	var start: Vector2 = boss.global_position
	check(not current_scene.player.body.sealed_suit,"escort reload does not issue type II")
	check(not boss.lanes.mouth(start).is_finite(),"escort on main route")
	for i in 90: await physics_frame
	check(patrol.is_towing() and boss.global_position.distance_to(start)>10,"legacy escort resumed with passenger")

	# Repeat with a saved passenger already being towed along an obsolete route.
	var returning = bytes_to_var(var_to_bytes(current_scene.RunState.capture(current_scene)))
	var escort = returning.shift.escort
	returning.shift.units[escort.carrier].position = side
	returning.actor.position = side
	escort.trail = PackedVector2Array([side,side])
	escort.route.push_front({"at":side})
	if not Slots.load_run(self,returning):
		check(false,"load mid-tow spur save")
		return
	await scene_changed
	await physics_frame
	patrol = current_scene.get_node("PatrolEncounter")
	boss = patrol.iron_unit
	start = boss.global_position
	check(not boss.lanes.mouth(start).is_finite() and patrol._route.front().at!=side,"obsolete route removed")
	for i in 90: await physics_frame
	check(patrol.is_towing() and boss.global_position.distance_to(start)>10 and boss.global_position.distance_to(current_scene.player.global_position)<40,"resume towing")

	patrol._finish_escort()
	p = current_scene.player
	check(not p.body.sealed_suit and p.body.binding_at(&"suit").has_lock,"interrupted escort retains original suit")
	p.voluntary_action.emit()
	var body = p.body
	body.remove_binding(&"suit")
	body.primary_family = body.Binding.Family.ROPE
	check(body.equip_upper_rope(body.Upper.Front.BOX,body.Upper.Back.JAPANESE),"incompatible rear rope")
	var shoulder = body.binding_at(&"shoulder_left")
	body.equip_binding(&"ankle",body.Binding.Kind.ANKLE_STOCKS)
	check(body.wearing_stocks and not body.can_wear_suit(),"stocks block standard fitting")
	p.stamina = p.stamina_limit
	patrol.damage_player(p.stamina)
	check(not body.sealed_suit and body.wearing_stocks,"other damage does not issue type II")
	p.stamina = p.stamina_limit
	var road: Vector2 = boss.lanes.exits[0]
	var edge: Vector2 = boss.lanes.edges[road]
	var inward := road.direction_to(edge)
	boss.global_position = edge-inward*100
	p.apply_fitted_posture(p.Posture.STANDING,edge+inward*17)
	var mouth: Vector2 = boss.pickup_point(p.global_position)
	check(mouth.is_finite() and not boss.lanes.mouth(mouth).is_finite() and mouth.distance_to(p.global_position)<=boss.attack_radius,"plan pickup from accessible lane entrance")
	boss.global_position = edge-inward*15
	boss.begin_chase(false)
	patrol.alert.value = 92
	body.equip_binding(&"neck",body.Binding.Kind.BELL_COLLAR)
	var old_collar = body.binding_at(&"neck")
	old_collar.charm = body.Binding.Charm.GUARD
	p.stamina = 10
	var offset: Vector2 = p.global_position-boss.global_position
	check(offset.length()>boss.BOX_REACH and boss.lanes.mouth(p.global_position).is_finite() and boss.has_line_to(p.global_position),"target inside spur beyond normal pickup range")
	boss._start_attack(boss.Act.HAMMER,offset)
	boss._resolve_strike(offset)
	check(p.stamina==0 and not body.sealed_suit and body.wearing_stocks,"lethal hammer keeps stocks")
	check(body.upper_back_method==body.Upper.Back.JAPANESE,"hammer preserves incompatible rear rope")
	check(patrol._carrier==boss and p.being_escorted and patrol._pending_defeat.is_empty(),"lethal hammer directly starts boss escort")
	check(Slots._can_restore(current_scene.RunState.capture(current_scene)),"save after hammer")
	patrol._physics_process(1.0/60)
	check(not patrol._dispatch and patrol._summon_left==0 and patrol._carrier==boss,"no box dispatched after hammer")
	check(patrol.is_towing() and body.wearing_stocks and not body.sealed_suit,"pickup keeps stocks")
	check(body.binding_at(&"neck")==old_collar,"escort waits for arrival before replacing the collar")
	patrol._route.assign([{"at":boss.global_position}])
	patrol._advance_escort(0.0)
	check(patrol._stage==patrol.Transfer.FITTING and body.sealed_suit and not body.wearing_stocks,"arrival replaces stocks")
	check(body.upper_back_method==body.Upper.Back.STRAIGHT and body.binding_at(&"shoulder_left")==shoulder,"convert only incompatible rear rope")
	check(Slots._can_restore(current_scene.RunState.capture(current_scene)),"save after boss defeat")
	check(patrol.alert.value==100 and &"neck" in patrol._fitting_slots,"iron escort raises alert to 100 before fitting")
	while &"neck" in patrol._fitting_slots: patrol._advance_fitting()
	var fitted = body.binding_at(&"neck")
	check(body.sealed_suit and fitted.shock and fitted.level==4 and fitted.has_lock and fitted.shock.strength==3,"iron custody replaces enchanted collar under the suit")
	check(Slots._can_restore(current_scene.RunState.capture(current_scene)),"save fitted shock collar during escort")

# Optional controlled opening exchange. Stop on capture, fall, exhaustion or timeout.
func _spar(p,b,e) -> void:
	var start:Vector2=p.global_position
	for stat in [5,8,10]:
		for skill in [0,3]:
			var damages: Array = []
			var times: Array = []
			var hits := {}
			for trial in 8:
				e.rng.seed=998+trial
				p.build.points=Vector3i(stat,stat,stat)
				p.build.skills={&"wave":skill}
				p.techniques.empowered=skill>0
				p.apply_fitted_posture(p.Posture.STANDING,start)
				p.marker.global_rotation=PI*.5
				p.stamina=p.stamina_limit
				p.mana=p.mana_limit
				p.techniques.cancel_input()
				p.techniques.punch_left=0
				p.techniques.kick_left=0
				p.techniques.swing_left=0
				b.release()
				b.global_position=start+Vector2.RIGHT*20
				b.rotation=PI
				b.recoil = Vector2.ZERO
				b.health=b.MAX_HP
				b.phase=1
				b.cooldowns.clear()
				b.heat=0
				b.down_left=0
				b.rest=0
				b.fault=0
				b.interrupt_guard=0
				b.overheat=0
				b.recoil=Vector2.ZERO
				b.misses=0
				b.begin_chase(false)
				b.attack_wait=0
				b.sight_cooldown=30
				b.idle_heat=0
				b._track=Vector2.ZERO
				b._last_point=Vector2.INF
				for i in 600:
					p.techniques.punch_held=true
					if b.act in [b.Act.CLAW,b.Act.LEAD,b.Act.JAB,b.Act.SWEEP,b.Act.HAMMER] and b.left<.28 and b.interrupt_guard<=0:
						p.techniques.kick_requested=true
					p.techniques.advance(1.0/60,true)
					var act=b.act
					b._physics_process(1.0/60)
					if p.capture_arm or p.posture!=p.Posture.STANDING or p.exhausted or i==599:
						damages.append(b.MAX_HP-b.health)
						times.append(i+1)
						hits[act]=hits.get(act,0)+1
						break
			print("DUEL ",stat," wave ",skill," dmg ",damages," frames ",times," hit ",hits)

func run() -> void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	Progress.storage_path = "user://iron-"+str(Time.get_ticks_usec())+".cfg"
	var s = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p = s.get_node("Player")
	var spar := "--spar" in OS.get_cmdline_user_args()
	p.build.skills = {&"wave":3} if spar else {}
	seed(812)
	root.add_child(s)
	current_scene = s
	await physics_frame
	await physics_frame
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.apply_fitted_posture(p.Posture.STANDING,p.position)
	var e = s.get_node("PatrolEncounter")
	e.destroyed = 4
	e._check_iron()
	check(not e.iron_unit,"four kills")
	e.destroyed = 5
	e._check_iron()
	var b = e.iron_unit

	b.global_position = p.marker.global_position+Vector2.RIGHT*20
	if spar:
		_spar(p,b,e)
		s.queue_free()
		await process_frame
		quit()
		return
	var original: Vector3i = p.build.points
	_measure(p,b)
	p.build.points = original
	p._sync_stamina_limit()
	_combat(s,p,b)
	_lanes(p,b)
	await _peeks(s,p,b)
	_deploy_at_door(p,b)
	_obstacles(s,p,b)
	await _legacy_transfer(s,p,b)
	print("IRON COMBAT ",checks," checks ", failures," errors")
	quit(int(failures>0))
