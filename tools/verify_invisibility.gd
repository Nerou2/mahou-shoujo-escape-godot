extends SceneTree

const Slots := preload("res://factory/save_slots.gd")
const Spell := preload("res://player/spell.gd")
const Cloak := preload("res://player/invisible_spell.tres")

var checks := 0
var errors := 0
var p
var hud

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		push_error("Invisibility: " + reason)
		errors += 1

func bind_stage() -> void:
	p = current_scene.player
	p.set_physics_process(false)
	hud = current_scene.perception.magic_hud
	for unit in current_scene.get_node("PatrolEncounter").units:
		unit.set_physics_process(false)

func reload_run(snapshot: Dictionary) -> void:
	check(Slots.load_run(self, bytes_to_var(var_to_bytes(snapshot))), "restore snapshot")
	await scene_changed
	bind_stage()

func blocked(phase: String) -> void:
	hud._process(0)
	check(hud.buttons[Cloak].disabled, phase + " slot disabled")
	var mana: float = p.mana
	check(p.cast_spell(Cloak) == Spell.Result.INTERRUPTED and not p.casting and p.mana == mana, phase + " prevents payment")

func crossing(pair: Array, center: Vector2) -> void:
	# Collinear destinations reproduce the zero-slide deadlock on a straight aisle.
	for i in pair.size():
		var unit = pair[i]
		var side := 1 if i == 0 else -1
		var start := center + Vector2(55*side,16 if i == 2 else -5)
		var far := start + Vector2(36*side,0)
		unit.assign_circuit(PackedVector2Array([start,far,far+Vector2.DOWN*10,start+Vector2.DOWN*10]),0)
		unit.global_position = center - Vector2((45 if i == 2 else 26)*side,0)
		unit.rotation = 0.0 if i == 0 else PI
	p.global_position = center
	await physics_frame
	for unit in pair:
		check(unit.sees_actor(),"target initially visible")
		unit.begin_chase()
	p.mana = 100
	check(p.cast_spell(Cloak)==Spell.Result.STARTED,"cast while surrounded")
	p._advance_cast(10)
	for unit in pair:
		check(unit.mode==unit.Mode.SEARCH and not unit.sees_actor(),"cloak breaks targeting")
		check(unit in p.get_collision_exceptions(),"cloak allows passage")
	p.global_position += Vector2(10,0)
	var stamina: float = p.stamina
	var heading: float
	for tick in 360:
		await physics_frame
		for unit in pair: unit._update_behavior(1.0/60)
		if tick == 30: heading = pair[0].rotation
		if tick == 90:
			check(absf(angle_difference(heading,pair[0].rotation))>0.4,"look around after reaching last sighting")
			for unit in pair:
				check(unit.last_seen==center and unit.mode==unit.Mode.SEARCH,"hidden movement never updates destination")
		if tick == 120:
			for unit in pair: check(unit.mode==unit.Mode.RETURN,"search limited to sight memory")
	check(is_equal_approx(p.stamina,stamina),"no attacks against invisible player")
	for unit in pair:
		check(unit.mode==unit.Mode.PATROL,"returned to separate circuits on seed "+str(current_scene.run_seed))
	check(pair[0].position.x>center.x+50 and pair[1].position.x<center.x-50,"patrols pass each other")
	p.advance_condition(15.0)
	for unit in pair:
		check(unit not in p.get_collision_exceptions(),"collision restored after cloak")
		unit.position -= Vector2(4000,4000)
	p.global_position = center
	var field = current_scene.get_node("PatrolEncounter").field
	field.advance(1.0/60)
	var lead = pair[0]
	lead.global_position = center - Vector2(50,0)
	lead.rotation = 0
	lead.mode = lead.Mode.INVESTIGATE
	lead.sound_origin = center
	lead._look_time = 0.0
	for tick in 47: lead._update_behavior(1.0/60)
	check(lead.mode!=lead.Mode.CHASE and not field.pending,"reacquisition still requires spotting time")
	lead._update_behavior(1.0/60)
	field.advance(0.0)
	check(field.unit==lead and lead.mode!=lead.Mode.CHASE,"visibility restored: inspection first")
	field.resist(true)
	check(lead.mode==lead.Mode.CHASE,"visible player can be targeted after resistance")
	field.reset()
	lead.disengage()
	lead.position -= Vector2(4000,4000)
	p.advance_condition(30.0)

func damage_reveal() -> void:
	var e = current_scene.get_node("PatrolEncounter")
	var target = e.units[0]
	var other = e.units[1]
	# Isolate the shot from scenery and the map's other targets before reloading.
	p.apply_fitted_posture(p.Posture.STANDING, Vector2(-4000,-4000))
	var origin: Vector2 = p.marker.global_position
	target.global_position = origin + Vector2.RIGHT * 48
	other.global_position = origin + Vector2.RIGHT * 72
	await physics_frame
	p.mana = p.mana_limit
	check(p.cast_spell(Cloak) == Spell.Result.STARTED, "cloak before attacking")
	p._advance_cast(10)
	var before: int = target.health
	var moves = p.techniques
	moves.punch_held = true
	moves.advance(0.1, true)
	moves.punch_held = false
	check(moves.swing_left > 0 and not moves.contact_point.is_finite() and p.invisible_left > 0, "missed punch keeps cloak")
	current_scene._resolve_capsule(target.global_position)
	check(target.down_left > 0 and target.health == before and p.invisible_left > 0, "stun without damage keeps cloak")
	var shot = current_scene.MagicBolt.new()
	current_scene.add_child(shot)
	shot.direction = Vector2.RIGHT
	shot.launch(p, current_scene.get_node("Sight"), origin + Vector2.RIGHT * 12)
	check(target in p.get_collision_exceptions() and p.invisible_left > 0 and p.invisible_cooldown == 0, "in-flight bolt keeps cloak")
	shot._physics_process(0.4)
	check(target.health == before - shot.damage and p.invisible_left == 0 and p.invisible_cooldown == p.spell_duration(Cloak), "impact starts full cooldown")
	check(target.direct_chase and target.mode == target.Mode.CHASE, "target can retaliate on the revealing hit")
	check(p.modulate.a == 1 and target not in p.get_collision_exceptions() and p not in target.get_collision_exceptions() and other not in p.get_collision_exceptions(), "damage restores visibility and collisions")
	shot.free()
	blocked("damage reveal")
	p.advance_condition(1)
	target.take_hit(1,false)
	check(p.invisible_cooldown == p.spell_duration(Cloak)-1, "further damage does not restart cooldown")
	p.advance_condition(p.invisible_cooldown)
	p.mana = p.mana_limit
	check(p.cast_spell(Cloak) == Spell.Result.STARTED, "cloak before burst")
	if p.casting: p._advance_cast(10)
	var revealed := []
	p.visibility_spell_changed.connect(func(active): revealed.append(active))
	before = target.health
	var second: int = other.health
	current_scene._burst(target.global_position)
	check(target.health < before and other.health < second and revealed == [false] and p.invisible_left == 0, "multi-target burst reveals once")

func delayed_backup(e) -> void:
	var report: Vector2 = p.global_position
	for unit in e.units:
		if unit.kind==unit.Kind.BOX:
			unit.down_left = 1.
	e.call_box()
	check(e._summon_left>0. and not e._dispatch,"all boxes down defers backup")
	p.global_position += Vector2.RIGHT*8
	var snap = current_scene.RunState.capture(current_scene)
	var timers: Dictionary = snap.shift.timers
	check(timers.get("_dispatch_origin")==report,"save the call site")
	check(timers.get("_summon_for_custody")==false,"save ordinary backup separately from mandatory pickup")
	timers._summon_for_custody = "false"
	check(not Slots._can_restore(snap),"reject invalid pickup flag")
	timers.erase("_summon_for_custody")
	timers.erase("_dispatch_origin")
	check(Slots._can_restore(snap),"legacy save without a report")
	timers._dispatch_origin = Vector2.INF
	check(not Slots._can_restore(snap),"reject non-finite report")
	timers._dispatch_origin = report
	await reload_run(snap)
	e = current_scene.get_node("PatrolEncounter")
	e.set_physics_process(false)
	# A random map can put every ordinary box outside the report zone.
	# Bring one online at the report after the player has moved away.
	var local_box = e.units.filter(func(u): return u.kind==u.Kind.BOX).front()
	local_box.global_position = report
	for unit in e.units: unit.down_left = 0.
	e._advance_dispatch(5.)
	var backup = e._dispatch
	check(backup==local_box,"delayed backup selects the box in the report zone")
	e._advance_dispatch(.01)
	check(backup and not e._dispatch and backup.mode==backup.Mode.INVESTIGATE and backup.sound_origin==report,"delayed backup checks saved location, never follows a mobile target")

func voluntary_exhaustion(e, center: Vector2) -> void:
	p.global_position = center
	for kind in [e.Patrol.Kind.DRONE,e.Patrol.Kind.BOX]:
		var unit = e.units.filter(func(u): return u.kind==kind).front()
		unit.global_position = center - Vector2.RIGHT*50
		unit.rotation = 0.
		unit.disengage()
		p.stamina = p.stamina_limit
		unit._update_behavior(.3)
		check(is_equal_approx(unit.spotted_for,.3),"visible before voluntary expenditure")
		p.spend_stamina(p.stamina_limit*2.)
		check(p.exhausted and not e._recovering and e._pending_defeat.is_empty(),"no defeat before being spotted")
		unit._update_behavior(.49)
		check(is_equal_approx(unit.spotted_for,.79) and unit.mode!=unit.Mode.CHASE,"exhaustion preserves partial sighting")
		unit._update_behavior(.01)
		e.field.advance(0.0)
		check(e.field.unit==unit and unit.mode!=unit.Mode.CHASE and not p.being_escorted,"inspection at 0.8 seconds")
		e.field.reset()
		unit.disengage()
		p.recover_stamina(.1)
		unit.rotation = PI
		unit._update_behavior(.1)
		check(unit.spotted_for==0.,"exhausted target behind patrol stays unseen")
		unit.rotation = 0.
		unit._update_behavior(.8)
		e.field.advance(0.0)
		check(p.exhausted and e.field.unit==unit and not e.field.fighting and not e.awaiting_pickup(),"inspection during passive recovery")
		e.field.reset()
		unit.disengage()
		unit.position -= Vector2(4000,4000)
	p.stamina = p.stamina_limit

func dispatch_after_hit(e, center: Vector2) -> void:
	e.set_physics_process(false)
	e.decoy_left = 0.0
	var drone = e.units.filter(func(u): return u.kind==u.Kind.DRONE).front()
	var box = e.units.filter(func(u): return u.kind==u.Kind.BOX).front()
	p.global_position = center
	drone.global_position = center + Vector2.RIGHT*23
	box.global_position = center - Vector2.RIGHT*62
	drone.begin_chase(false)
	p.stamina = 5
	e.damage_player(drone.DRONE_HIT_DAMAGE)
	check(not e.can_engage(),"pending combat defeat still blocks engagement")
	e._physics_process(0.0)
	check(not e.can_engage(),"defeat recovery still blocks engagement")
	check(e._dispatch==box and p.exhausted and e._recovering,"drone defeat calls nearby box")
	p.stamina = 10.
	e._advance_dispatch(.01)
	check(p.can_request_posture(p.Posture.SITTING) and e._dispatch==box and e.awaiting_pickup(), "recovering a posture keeps the dispatch")
	p.stamina = p.stamina_limit*.5
	e._advance_dispatch(.01)
	check(e._dispatch==box and p.exhausted,"exact half still exhausted")
	p.recover_stamina(.1)
	p.voluntary_action.emit()
	p.global_position += Vector2.RIGHT*10
	e._advance_dispatch(.01)
	check(not p.exhausted and not e._dispatch and not e._carrier and box.mode==box.Mode.INVESTIGATE and box.sound_origin==center,"recovered target leaves only original report")
	box.global_position = p.global_position + Vector2.RIGHT*5
	e._advance_dispatch(.01)
	check(not p.being_escorted,"no automatic pickup after movement")
	if p.being_escorted: return
	box.disengage()
	drone.begin_chase(false)
	box.global_position = center - Vector2.RIGHT*62
	e.damage_player(p.stamina+1.)
	e._physics_process(0.)
	p.mana = 100
	check(p.cast_spell(Cloak)==Spell.Result.INTERRUPTED and p.mana==100 and e._dispatch==box,"exhaustion blocks immediate cloak without spending mana")
	p.stamina = p.stamina_limit * 0.35
	check(p.cast_spell(Cloak)==Spell.Result.STARTED,"cast while awaiting collection")
	p._advance_cast(10)
	check(p.invisible_left>0. and not e._dispatch,"cloak clears the order immediately")
	box.global_position = p.global_position + Vector2.RIGHT*5
	e._advance_dispatch(.01)
	check(not e._dispatch and not e._carrier and not p.being_escorted,"cloak releases dispatch")
	p.advance_condition(15.)
	e._advance_dispatch(.01)
	check(not p.being_escorted,"expiry never revives the order")
	if p.being_escorted: return
	p.stamina = p.stamina_limit
	p.voluntary_action.emit()
	drone.begin_chase(false)
	e.damage_player(p.stamina+1.)
	e._physics_process(0.)
	e._advance_escort(0.)
	check(e.is_towing() and p.being_escorted,"fresh visible defeat still leads to pickup")
	p.recover_stamina(60.)
	e._physics_process(.01)
	check(e.is_towing(),"recovery after pickup keeps active tow")

func run() -> void:
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	p = stage.get_node("Player")
	p.build.points = Vector3i(4, 4, 4)
	p.build.sensitivity.clear()
	p.build.sensitivity[&"sole"] = 6
	p.build.loadout.clear()
	p.build.equip(Cloak, true)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	bind_stage()
	for slot in p.body._worn.keys():
		p.body._remove_binding(slot)
	p.pleasure.value = 0
	p.mana = 100
	check(Cloak.best_method(p.body) == Spell.Method.BOTH, "both parts required")
	check(p.cast_spell(Cloak) == Spell.Result.STARTED, "begin chant")
	p.body.equip_binding(&"palm")
	p._advance_cast(0.1)
	check(not p.casting and p.invisible_left == 0 and p.invisible_cooldown == 0, "losing hand cancels with no cooldown")
	check(Cloak.best_method(p.body) == Spell.Method.NONE and p.PERCEPTION.best_method(p.body) == Spell.Method.MOUTH, "mouth alone only works for flexible spells")
	p.body.take_off(&"palm")
	p.body.equip_binding(&"mouth", p.body.Binding.Kind.BALL_GAG, true)
	check(p.cast_spell(Cloak) == Spell.Result.NO_METHOD and p.mana == 100 - Cloak.mana_cost, "hands alone insufficient")
	check(hud.spell_readout(Cloak).mouth.blocked and not hud.spell_readout(Cloak).hands.blocked, "only mouth unavailable")
	var badge = hud.spell_readout(Cloak)
	check(badge.require_both and badge.mouth.required and badge.hands.required and badge.parts_box.has_area(), "cloak requires both icons")
	p.body.take_off(&"mouth")
	var encounter = current_scene.get_node("PatrolEncounter")
	encounter._place_decoy()
	var pursuer = encounter.units[0]
	pursuer.begin_chase()
	pursuer.memory_left = 0.75
	var distracted = encounter.units[1]
	distracted.pursuing_decoy = true
	distracted.begin_chase()
	check(p.cast_spell(Cloak) == Spell.Result.STARTED, "retry interrupted cast")
	p._advance_cast(10)
	check(p.invisible_left == 15 and p.invisible_cooldown == 0 and p.modulate.a < 1, "15s active before cooldown")
	check(pursuer.mode==pursuer.Mode.SEARCH and pursuer.memory_left==0.75,"no renewed memory on cloak")
	check(distracted.mode==distracted.Mode.CHASE and distracted.pursuing_decoy,"decoy unaffected")
	p.advance_condition(14.75)
	blocked("active")
	check(p.invisible_left == 0.25 and p.invisible_cooldown == 0, "cooldown not ticking during effect")
	var active = current_scene.RunState.capture(current_scene)
	await reload_run(active)
	check(p.invisible_left == 0.25 and p.invisible_cooldown == 0, "active save")
	pursuer = current_scene.get_node("PatrolEncounter").units[0]
	check(pursuer.mode==pursuer.Mode.SEARCH and pursuer.memory_left==0.75,"restore search timer")
	var fx = current_scene.spell_fx
	check(fx.is_processing() and fx.flashes.is_empty(), "restored cloak resumes warning without replaying cast")
	p.advance_condition(0.25)
	check(fx.flashes.size() == 1 and fx.flashes[0].effect == fx.Cue.REVEALED, "visible transition plays once")
	fx._process(0.5)
	check(not fx.is_processing() and fx.flashes.is_empty(), "cooldown has no active effect")
	blocked("cooldown")
	check(p.invisible_left == 0 and p.invisible_cooldown == 30 and p.modulate.a == 1, "cooldown starts upon becoming visible")
	var timer = hud.spell_readout(Cloak)
	check(timer.last_clock.y == timer.Phase.COOLDOWN and timer.clock.visible and timer.clock.text == "30s", "cooldown shown")
	p.advance_condition(11)
	var cooldown = current_scene.RunState.capture(current_scene)
	await reload_run(cooldown)
	check(p.invisible_cooldown == 19 and p.invisible_left == 0, "cooldown save")
	paused = true
	p.set_physics_process(true)
	await physics_frame
	await physics_frame
	p.set_physics_process(false)
	check(p.invisible_cooldown == 19, "paused clock")
	paused = false
	p.advance_condition(18.99)
	blocked("last tick")
	p.advance_condition(0.01)
	hud._process(0)
	check(not hud.buttons[Cloak].disabled and p.cast_spell(Cloak) == Spell.Result.STARTED, "ready after full cooldown")
	p._advance_cast(10)
	p.advance_condition(15.25)
	check(p.invisible_cooldown == 29.75, "split a tick across expiration")
	p.advance_condition(p.invisible_cooldown)
	await damage_reveal()
	active.actor.values.erase("invisible_cooldown")
	active.actor.values.invisible_left = 39.0
	await reload_run(active)
	check(p.invisible_left == 15 and p.invisible_cooldown == 0, "old effect capped")
	for frame in 900:
		p.advance_condition(1.0 / 60)
	check(p.invisible_left == 0 and is_equal_approx(p.invisible_cooldown, 30), "60 Hz expiration")
	for frame in 1800:
		p.advance_condition(1.0 / 60)
	check(p.invisible_cooldown == 0, "60 Hz ready")
	await delayed_backup(current_scene.get_node("PatrolEncounter"))
	encounter = current_scene.get_node("PatrolEncounter")
	encounter._scheduled_patrols = false
	encounter.decoy_left = 0.0
	for unit in encounter.units:
		unit.disengage()
		unit.position -= Vector2(4000,4000)
	await physics_frame
	var junction: Vector2 = current_scene.get_node("Floor").active_plan.junction
	var center: Vector2 = current_scene.MapFloor.world(junction.x-94,junction.y)
	# Reserve a straight aisle for the three synthetic circuits, including hulls
	# and passing space. A random cover prop can otherwise occupy the whole loop.
	var area := RectangleShape2D.new()
	area.size = Vector2(204,62)
	var probe := PhysicsShapeQueryParameters2D.new()
	probe.shape = area
	probe.collision_mask = encounter.units[1].collision_mask
	probe.exclude = encounter.grid_for(encounter.units[1]).query.exclude
	var space = p.get_world_2d().direct_space_state
	var found := false
	for shift in range(0,320,16):
		for side in [-1,1]:
			var at := center + Vector2(shift*side,0)
			probe.transform = Transform2D(0,at+Vector2(0,6))
			if not space.intersect_shape(probe,1).is_empty(): continue
			center = at
			found = true
			break
		if found: break
	check(found,"open aisle for three separate circuits on seed "+str(current_scene.run_seed))
	# The crossing fixture supplies its own opposing circuits instead of cross-room tours.
	encounter.hunt_routes = encounter.Routes.new()
	await crossing([encounter.units[0],encounter.units[1]],center)
	await crossing([encounter.units[1],encounter.units[2]],center)
	await crossing([encounter.units[0],encounter.units[1],encounter.units[3]],center)
	voluntary_exhaustion(encounter,center)
	dispatch_after_hit(encounter,center)
	unload_current_scene()
	await create_timer(0.4).timeout
	print("INVISIBILITY ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
