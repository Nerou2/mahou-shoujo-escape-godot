extends "res://tools/verify_skills.gd"

const Bolt := preload("res://factory/magic_bolt.gd")

func stage_with(rank: int):
	var stage = load(Slots.DEBUG_MAP).instantiate()
	var build = stage.get_node("Player").build
	build.skills.clear()
	build.extra_slots = 10
	for id in Skills.UNCOMMON: build.skills[id] = rank
	seed(34651)
	root.add_child(stage)
	current_scene = stage
	return stage

func verify_stats(p, rank: int) -> void:
	var base: float = [0.0,0.75,0.5,0.5][rank]
	check(is_equal_approx(p._hop_cost(true),3.0+1.5*base) and p._hop_cost(false)==3.0,"sprint jump surcharge")
	check(is_equal_approx(p.sprint_cost_factor(),base),"running cost")
	p.balance.clear()
	p._add_fall_gain()
	var delta: float = p.balance.added
	p.balance.clear()
	p.build.skills.erase(&"balance")
	p._add_fall_gain()
	check(is_equal_approx(delta,p.balance.added*(1-0.2*rank)),"fall accumulation")
	p.build.skills[&"balance"]=rank
	p.balance.clear()
	p.vibration_pause_left=0
	check(not p.has_back_support() and not p.movement_locked,"free jump fixture")
	p._hop_supported=false
	p._hop_sprinting=true
	p._settle_step(true,p._hop_cost(true))
	check((p.balance.added==0)==(rank==3),"only rank three prevents sprint falls")
	p._hop_sprinting=false
	p._settle_step(true,p._hop_cost(false))
	check(p.balance.added>0,"ordinary jump remains vulnerable")
	p.balance.clear()
	var force: int = p.current_strength
	var dex: int = p.current_dexterity
	p.sync_focus(true)
	check(p.current_strength==force and p.current_dexterity==dex,"focus no longer changes attributes")
	check(p.dodge_ready==(rank==3),"focus dodge tier")
	p.sync_focus(false)
	check(p.current_strength==force and p.current_dexterity==dex,"end focus")
	var meter = p.pleasure
	check(meter.maximum==100+rank*20,"maximum by rank")
	meter.gain(meter.maximum-1)
	check(meter.lock_left==0.0,"below raised limit")
	p._hop_sprinting=true
	meter.gain(1)
	check(meter.lock_left>0 and p.posture!=p.Posture.STANDING,"climax overrides stride")

func verify_energy(stage,rank: int) -> void:
	var p = stage.player
	var spring = stage.mana_springs[0]
	p.mana=0
	var start: float = spring.remaining
	spring.absorb(p,0.25)
	var scale := 1.2 if rank==3 else 1.0
	check(is_equal_approx(start-spring.remaining,5.0) and is_equal_approx(p.mana,5.0*scale),"spring intake and bonus")
	p.mana=p.mana_limit
	p.mana_stored=p.mana_storage_capacity
	spring.absorb(p,1.0)
	check(is_equal_approx(start-spring.remaining,5.0),"no drain while full")
	p.mana_stored=0.0
	p.mana=0
	p.body.equip_binding(&"nipples",State.Binding.Kind.VIBRATION_RING)
	var ring = p.body.motor
	ring.raise_in_combat()
	start = ring.charge
	p._advance_vibration(0.5)
	var loss: float = start-ring.charge
	check(loss>0 and is_equal_approx(p.mana,loss*[0.0,0.25,0.5,1.0][rank]*scale),"convert actual discharge")
	p.start_overdrive()
	var before: float = p.mana
	p._advance_vibration(0.1)
	check(p.mana==before,"free power gives no mana")
	p.pleasure.value=0

func verify_combat(stage) -> void:
	var p = stage.player
	var e = stage.get_node("PatrolEncounter")
	var drone = e._spawn(e.Patrol.Kind.DRONE)
	var box = e._spawn(e.Patrol.Kind.BOX)
	drone.pursuing_decoy=true
	drone.begin_chase()
	check(not p.focus_active,"decoy excluded")
	drone.take_hit(0,true,0.1)
	check(p.dodge_ready and drone.mode==drone.Mode.CHASE and not drone.pursuing_decoy,"stun provokes")
	var stamina: float = p.stamina
	box.begin_chase()
	box._box_action(0.01)
	box._box_action(0.01)
	check(p.stamina==stamina and not p.dodge_ready,"dodge whole contact")
	drone.begin_chase()
	normal_drone_hit(p)
	drone._drone_action()
	check(p.stamina<stamina and not p.dodge_ready,"shared dodge")
	drone.disengage()
	e._physics_process(0.01)
	check(p.focus_active,"still pursued")
	box.disengage()
	e._physics_process(0.01)
	check(not p.focus_active,"pursuit ends")
	drone.begin_chase()
	p.stamina=30
	var stock: int = drone.stock
	drone._drone_action()
	check(p.stamina==30 and drone.stock==stock and not p.dodge_ready,"dodge binding")
	drone.disengage()
	e._physics_process(0.01)
	p.stamina=p.stamina_limit
	var t = p.techniques
	var post = stage.get_node("PracticePost")
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size=Vector2(1,14)
	shape.shape=rect
	wall.add_child(shape)
	wall.position=p.position+Vector2.RIGHT*9.0
	stage.add_child(wall)
	var wave := Bolt.new()
	stage.add_child(wave)
	wave.direction=Vector2.RIGHT
	wave.launch_wave(p,stage.get_node("Sight"),false)
	wave._physics_process(0.13)
	check(wave._impact_left>0 and not wave._hit_patrol and wave.position.x<wall.position.x,"muzzle blocked by thin wall")
	wall.free()
	wave.free()
	drone._physics_process(0.11)
	drone.global_position=p.position+p.position.direction_to(post.position).rotated(PI)*16
	drone.flight_height=drone.Item.Height.MEDIUM
	var at: Vector2 = drone.position
	t.punch_left=0
	t.ranged=false
	t.empowered=false
	t.punch_held=true
	t.advance(0.01,true)
	t.cancel_input()
	check(drone.recoil.length()>11 and drone.health<drone.max_health,"melee knockback")
	drone._physics_process(0.02)
	check(drone.position.distance_to(at)>0.01,"collision aware displacement")
	drone.set_physics_process(false)
	drone.position=p.position+Vector2.RIGHT*24
	await physics_frame
	var wave_hit := Bolt.new()
	stage.add_child(wave_hit)
	wave_hit.direction=p.position.direction_to(drone.position)
	wave_hit.launch_wave(p,stage.get_node("Sight"),true)
	var hp: int = drone.health
	wave_hit._physics_process(0.13)
	wave_hit._physics_process(0.1)
	check(drone.health<hp and drone.recoil.length()>11.0 and drone.provoked_chase,"strong wave damages and pushes")
	drone.recoil=Vector2.ZERO
	drone.rotation=drone.position.direction_to(p.position).angle()+PI
	drone.memory_left=0.01
	drone._update_behavior(0.02)
	check(not drone.provoked_chase and drone.mode!=drone.Mode.CHASE,"lost target ends pursuit")

func verify_intercepts(stage) -> void:
	var p = stage.player
	var e = stage.get_node("PatrolEncounter")
	var sight = stage.get_node("Sight")
	e._mount_turret(p.global_position + Vector2.RIGHT * 48)
	var gun = e.turrets.back()
	gun.set_physics_process(false)
	await physics_frame
	for hits in [1,2,3]:
		var strong: bool = hits != 1
		var wave := Bolt.new()
		stage.add_child(wave)
		wave.direction = Vector2.RIGHT
		wave.damage = 9 if strong else 6
		wave.launch_wave(p,sight,strong)
		var shot := {"dir":Vector2.LEFT,"travel":17.0,"reach":100.0,"grade":4}
		check(not gun._advance_round(shot.duplicate(),.04),"windup cannot block")
		wave._physics_process(.13)
		check(gun._advance_round(shot.duplicate(),.04) and wave.interceptions == 1,"moving wave blocks incoming round")
		if hits == 3:
			var before: int = gun.health
			wave._physics_process(.25)
			check(before-gun.health == 5,"strong wave continues at half damage after first block")
			wave.free()
			continue
		if strong:
			var data = State._take(wave,State.FLIGHT)
			wave.free()
			wave = Bolt.new()
			stage.add_child(wave)
			State._put(wave,State.FLIGHT,data)
			wave.resume_flight(p,sight)
			check(gun._advance_round(shot.duplicate(),.04) and wave.interceptions == 2,"restored strong wave blocks second round")
		check(not gun._advance_round(shot.duplicate(),.04),"interception limit")
		var hp: int = gun.health
		wave._physics_process(.25)
		check(gun.health == hp and wave.is_queued_for_deletion(),"final block consumes wave before it hits turret")
		wave.free()

func unload_fixture() -> void:
	# The dummy audio driver runs on real time even with fixed physics frames.
	for channel in current_scene.find_children("*","AudioStreamPlayer",true,false):
		channel.stop()
	unload_current_scene()
	await process_frame
	OS.delay_msec(100)
	await process_frame

func run() -> void:
	var prefix := "user://uncommon_%d_" % OS.get_process_id()
	Progress.storage_path=prefix+"progress.cfg"
	Build.storage_path=prefix+"talents.cfg"
	var count := 0
	for rank in [1,2,3]:
		var stage = stage_with(rank)
		await physics_frame
		var p = stage.player
		var early_bar = stage.find_child("TechniqueBar",true,false)
		check(early_bar.boost.visible==(rank==3) and early_bar.mode.visible,"boost gated by rank")
		if rank==1: count=stage.mana_springs.size()
		check(stage.mana_springs.size()==count+(5 if rank>=2 else 0),"extra springs")
		verify_energy(stage,rank)
		verify_stats(p,rank)
		await unload_fixture()
	var s = stage_with(3)
	await physics_frame
	await process_frame
	var bar = s.find_child("TechniqueBar",true,false)
	var p = s.player
	var t = p.techniques
	var post = s.get_node("PracticePost")
	check(bar.mode.visible and bar.boost.visible and bar.punch.text.contains("波动拳"),"wave controls")
	click(bar.mode)
	click(bar.boost)
	check(t.ranged_wave and t.strong_wave,"mode and boost switches")
	p.marker.global_rotation=Vector2.UP.angle_to(p.global_position.direction_to(post.global_position))
	p.mana=9
	t.punch_held=true
	t.advance(0.01,true)
	check(t.wave_left==0.0 and p.mana==9,"insufficient mana")
	p.mana=20
	t.advance(0.01,true)
	t.cancel_input()
	check(t.wave_left==1.5 and p.mana==10 and not t.ready_for(t.Move.PUNCH),"paid once plus cooldown")
	var data = State.capture(s)
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"save in flight")
	await scene_changed
	await physics_frame
	s=current_scene
	p=s.player
	t=p.techniques
	check(not has_meta(&"load_error") and t.strong_wave and t.ranged and t.wave_left>1.3 and t.wave_left<=1.5 and p.pleasure.maximum==160,"restored wave and stats")
	post=s.get_node("PracticePost")
	for i in 24: await physics_frame
	check(post.hits==1 and post.total_damage>=9,"restored projectile hits once")
	t.ranged=false
	check(t.ready_for(t.Move.PUNCH),"melee independent of ranged cooldown")
	await verify_combat(s)
	await unload_fixture()
	s = stage_with(3)
	await physics_frame
	await verify_intercepts(s)
	await unload_fixture()
	print("UNCOMMON ",checks," checks ",errors," errors")
	quit(int(errors>0))
