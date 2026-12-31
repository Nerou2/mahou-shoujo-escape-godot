extends SceneTree

const Build := preload("res://player/talent_build.gd")
const Gun := Build.Skills.Firearm
const Slots := preload("res://factory/save_slots.gd")
const Projectile := preload("res://factory/magic_bolt.gd")
const Patrol := preload("res://factory/patrol.gd")
const Loot := preload("res://factory_loot.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Magic firearms: " + label)

func allocation() -> void:
	var b := Build.new()
	b.progress.credit = 4 * Build.Progress.PER_LEVEL
	b.skills = {}
	b.loadout.clear()
	b.extra_spell_slots = 0
	b.points = Vector3i(0,0,7)
	b.progress.tapes[&"firearms"] = 6
	b.equip(Build.INVISIBLE,true)
	b.equip(Build.MUSCLE,true)
	b.equip(Build.CALM,true)
	check(b.magazine_capacity(2)==8,"preview trims tail")
	check(b.used_slots()==5 and b.set_skill(&"firearms",true),"equip in three skill slots")
	check(b.used_slots()==3 and not b.loadout.has(Build.CALM) and b.spell_capacity()==3,"trim tail")
	b.equip(Build.BURST,true)
	check(not b.loadout.has(Build.BURST),"four reserved slots")
	b.loadout.clear()
	for rank in [1,2,3]:
		b.choose_rank(&"firearms",rank)
		for total in 14:
			b.points.z = mini(10,total)
			b.extra_spell_slots = maxi(0,total-10)
			var active := total>=4
			var expected: int = [0,total,total*2,total>>1][rank] if active else 0
			check(b.magazine_capacity()==expected and b.spell_capacity()==(total-4 if active else total),"capacity %d tier %d" % [total,rank])
			check(b.skill(&"firearms")== (rank if active else 0) and b.skills.has(&"firearms"),"slot threshold")
		b.equip(Build.DECOY,true)
		b.equip(Build.INVISIBLE,true)
		check(b.used_slots()==5 and b.magazine_capacity()==[0,8,16,4][rank],"subtract actual slot costs")
		b.equip(Build.INVISIBLE,false)
		check(b.magazine_capacity()==[0,10,20,5][rank],"unequip increases ammunition")
		b.loadout.clear()
	check(b.adjust_spell_slots(-1) and b.spell_capacity()==8 and b.magazine_capacity()==6,"refund converted slot")
	check(b.set_skill(&"firearms",false) and b.spell_capacity()==12 and b.magazine_capacity()==0,"remove cap")
	b.extra_spell_slots = 0
	b.points.z = 3
	b.equip(Build.DECOY,true)
	check(b.set_skill(&"firearms",true) and b.skill(&"firearms")==0 and b.used_slots()==3,"inactive under four")
	check(b.adjust_spell_slots(1) and b.magazine_capacity()==2 and b.loadout.is_empty(),"bonus spell slot activates firearm")
	check(b.adjust_spell_slots(-1) and b.magazine_capacity()==0 and b.spell_capacity()==3,"refund disables without unequipping")
	b.points.z = 6
	b.set_skill(&"firearms",false)
	b.equip(Build.DECOY,true)
	b.equip(Build.MUSCLE,true)
	check(b.magazine_capacity(1)==6 and b.used_slots()==4,"preview preserves loadout when last spell is cheap")
	b.set_skill(&"firearms",true)
	check(b.loadout.is_empty() and b.magazine_capacity()==3,"multi-slot trim overshoot adds ammunition")
	var tape = Loot.recording(&"firearms",3)
	check(tape.inspect_model != null and tape.rarity == tape.Rarity.RARE,"rare recording")

func press(down: bool) -> void:
	var key := InputEventAction.new()
	key.action = &"punch"
	key.pressed = down
	root.push_input(key)

func last_shot(stage):
	for i in range(stage.get_child_count()-1,-1,-1):
		var node = stage.get_child(i)
		if node is Projectile and not node.is_queued_for_deletion(): return node
	return null

func tap(moves) -> void:
	moves.punch_held = true
	moves.punch_held = false
	moves.advance(.01,true)

func recoil() -> void:
	for rank in [Gun.PISTOL,Gun.RIFLE,Gun.SNIPER]:
		var base := Gun.deviation(rank,0,0,1,50)
		check(base>0 and is_equal_approx(base,Gun.deviation(rank,0,0,1,0)),"no extra spread through 50")
		check(is_equal_approx(-base,Gun.deviation(rank,0,0,-1,50)),"symmetric rested spread")
		var factors := {51:1.05,75:2.25,90:3.0,100:3.5,130:5.0}
		for level in factors:
			check(is_equal_approx(Gun.deviation(rank,0,0,1,level),base*factors[level]),"linear spread at "+str(level))
		var after_shot := Gun.deviation(rank,1,Gun.SETTLE[rank],0,0)
		check(after_shot>0 and Gun.deviation(rank,1,0,0,0)==0,"kick settles")
		var next := Gun.deviation(rank,1,maxf(0,Gun.SETTLE[rank]-Gun.INTERVAL[rank]),0,0)
		check((next>0)==(rank!=Gun.SNIPER),"sniper settles before next shot")
	var cadence: float = Gun.SETTLE[2]-Gun.INTERVAL[2]
	var left := Gun.deviation(Gun.RIFLE,7,cadence,-1,50)
	check(left<0 and is_equal_approx(Gun.deviation(Gun.RIFLE,7,cadence,-1,75),left*2.25),"sustained rifle deviation scales in both directions")
	check(Gun.deviation(Gun.RIFLE,7,cadence,1,50)-left>deg_to_rad(2*Gun.SPREAD[Gun.RIFLE]),"sustained fire widens spread")

func ballistics(stage, p, rank: int) -> void:
	var unit := Patrol.new()
	unit.max_health = 100
	unit.position = p.global_position + Vector2(-25,-15)
	stage.get_node("PatrolEncounter").units.front().get_parent().add_child(unit)
	unit.set_physics_process(false)
	var survey = stage.perception
	survey._fixture(unit,stage.get_node("Sight").view())
	survey.selected = survey.scene_at(unit.global_position)
	var from: Vector2 = p.marker.global_position
	var aim := from.direction_to(unit.global_position)
	var moves = p.techniques
	moves.advance(2,true)
	moves.spread_state = 812
	p.pleasure.value = 80.0
	var expected := aim.rotated(moves.firearm_deviation())
	check(not expected.is_equal_approx(aim) and stage.firearm_direction(from,Vector2.RIGHT).is_equal_approx(expected),"lock-on applies deviation after targeting")
	survey.selected = -1
	unit.position = Vector2(-2500,-2500)
	var wall := StaticBody2D.new()
	var box := CollisionShape2D.new()
	box.shape = RectangleShape2D.new()
	box.shape.size = Vector2(4,32)
	wall.add_child(box)
	wall.position = unit.position + Vector2(-24,64)
	stage.add_child(wall)
	await physics_frame
	var m = p.techniques
	var guide = stage.get_node_or_null("SniperSight")
	check((guide != null) == (rank == Gun.SNIPER),"sight exclusive to sniper")
	var start := unit.position - Vector2(48,0)
	for lane in [0,64,128]:
		m.advance(2,true)
		m.rounds = 1
		p.marker.global_position = start + Vector2(0,lane)
		p.marker.global_rotation = PI*.5
		var origin: Vector2 = p.marker.global_position
		var state: int = m.spread_state
		p.pleasure.value = 50.0
		var normal: float = m.firearm_deviation()
		p.pleasure.value = 75.0
		var direction: Vector2 = stage.firearm_direction(origin,Vector2.RIGHT)
		check(is_equal_approx(direction.angle(),normal*2.25),"live aim applies current pleasure")
		if guide:
			unit.visible = true
			var hp := unit.health
			guide._physics_process(0)
			check(guide.visible and guide.ready_to_fire and guide.marked == (lane == 0),"sight identifies first target")
			check(unit.health == hp and m.rounds == 1,"preview has no side effects")
		check(m.spread_state==state,"aim preview leaves spread untouched")
		tap(m)
		var bullet = last_shot(stage)
		check(bullet.direction.is_equal_approx(direction) and m.spread_state!=state,"one spread sample per shot")
		bullet._physics_process(1)
		if guide:
			check((guide.global_position + guide.tip).is_equal_approx(bullet.global_position),"sight endpoint matches bullet")
			guide._physics_process(0)
			check(not guide.ready_to_fire,"dim when empty")
		if lane == 0:
			check(unit.health == 100-Gun.DAMAGE[rank] and bullet._hit_patrol,"hits patrol")
		elif lane == 64:
			check(not bullet._hit_patrol and bullet._impact_left>0 and is_equal_approx(bullet.global_position.x,start.x+22),"wall blocks")
		else:
			check(bullet.is_queued_for_deletion() and bullet.global_position.is_equal_approx(origin+direction*Gun.RANGE[rank]),"expires at range")

func test_rank(rank: int) -> void:
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p = stage.get_node("Player")
	p.build.skills = {&"firearms":rank,&"wave":3}
	p.build.extra_slots = 1
	p.build.points = Vector3i(0,0,8)
	p.build.loadout.clear()
	p.build.equip(Build.INVISIBLE,true)
	seed(812)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	await physics_frame
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.apply_fitted_posture(p.Posture.STANDING,p.position)
	var m = p.techniques
	var bar = stage.get_node("Overlay/Location/TechniqueBar")
	var effects = stage.get_node("Overlay/Location/BodyInspector").effects
	effects._refresh()
	var icon = effects.first_skill+effects.skill_ids.find(&"firearms")
	check(effects.buttons[icon].visible and not effects.buttons[effects.Id.GAG].visible,"skill bit independent of gag")
	check(Gun.DAMAGE[rank] == [0,12,6,45][rank],"weapon balance")
	check(Gun.MANA[rank] == [0,8,4,16][rank],"mana per round")
	check(m.rounds==[0,6,12,3][rank] and not m.wave_rank and p.build.used_slots()==2,"initial ammunition and skill priority")
	check(bar.punch.accessibility_name==Gun.NAMES[rank] and bar.punch_face.weapon_icon!=null,"button")
	p.apply_fitted_posture(p.Posture.SITTING,p.position)
	check(not m.ready_for(m.Move.PUNCH) and m.ready_for(m.Move.KICK),"posture")
	p.apply_fitted_posture(p.Posture.STANDING,p.position)
	p.body.equip_binding(&"wrist")
	check(not m.allowed(m.Move.PUNCH),"bound hands block shot")
	if rank == Gun.SNIPER:
		var guide = stage.get_node("SniperSight")
		guide._physics_process(0)
		check(not guide.visible,"bound hands hide sight")
	p.body.remove_binding(&"wrist")
	check(m.ready_for(m.Move.PUNCH),"free hands")
	var count: int = m.rounds
	p.mana = 0.0
	var stamina: float = p.stamina
	press(true)
	m.advance(.01,true)
	var shot = last_shot(stage)
	check(m.rounds==count-1 and shot!=null and is_equal_approx(p.stamina,stamina) and p.mana==0,"fire with no mana")
	if shot:
		check(shot.gun_rank==rank and shot.damage==Gun.DAMAGE[rank] and not shot.wave and not shot.target,"projectile")
		check(is_equal_approx(shot._remaining+12.0,Gun.RANGE[rank]),"range from muzzle")
		var heading: Vector2 = shot.direction
		if rank == Gun.SNIPER:
			check(stage.camera.offset.dot(heading) < -5.0,"sniper kicks opposite the shot")
			stage._shot_kick.custom_step(.15)
			check(stage.camera.offset.dot(heading) > 0 and stage.camera.offset.length() < 1,"small recoil rebound")
			stage._shot_kick.custom_step(.21)
			check(stage.camera.offset.is_zero_approx() and shot.direction == heading,"camera settles without altering aim")
		m.advance(Gun.INTERVAL[rank]+.01,true)
		check(m.rounds==count-(2 if rank==2 else 1),"hold behavior")
		if rank==2:
			check(not last_shot(stage).direction.is_equal_approx(heading),"sustained fire has kick")
	press(false)
	m.advance(.5,true)
	check(m.burst_index==0,"recover aim")
	p.mana = 100.0
	for i in 15:
		if not m.rounds: break
		m.advance(2,true)
		tap(m)
	bar._refresh()
	check(m.rounds==0 and p.mana==100 and bar.punch_face.ammunition=="装填","empty, no automatic refill")
	tap(m)
	check(m.pending(m.Move.PUNCH) and not m.reloading,"queued empty tap during last shot")
	m.advance(Gun.INTERVAL[rank],true)
	check(m.rounds==count and is_equal_approx(p.mana,100.0-count*Gun.MANA[rank]) and m.reloading,"full reload")
	m.advance(Gun.RELOAD[rank]+.01,true)
	check(m.rounds==count and not m.reloading,"released tap reloads exactly once")
	m.rounds = 1
	m.punch_held = true
	m.advance(.01,true)
	m.advance(2,true)
	check(m.rounds==0 and not m.reloading,"holding last shot never reloads")
	m.punch_held = false
	m.punch_held = true
	m.advance(.01,true)
	m.advance(2,true)
	check(m.rounds==count and not m.reloading,"held reload never fires")
	m.punch_held = false
	m.rounds = 0
	p.mana = Gun.MANA[rank] - .25
	tap(m)
	check(not m.rounds and not m.reloading,"insufficient mana")
	p.mana = Gun.MANA[rank] + 1.25
	p.body.equip_binding(&"wrist")
	tap(m)
	check(not m.rounds and p.mana>1.25,"bound hands block reload")
	p.body.remove_binding(&"wrist")
	var pending: int = m.spread_state
	bar.punch.button_down.emit()
	bar.punch.button_up.emit()
	m.advance(.01,true)
	check(m.spread_state==pending,"reloading does not reroll spread")
	check(m.rounds==1 and p.mana==1.25 and m.reloading,"partial reload by button")
	if rank == 2:
		var data = bytes_to_var(var_to_bytes(stage.RunState.capture(stage)))
		check(Slots._can_restore(data),"valid snapshot")
		var spread_state: int = m.spread_state
		var spread: float = m.firearm_deviation()
		var legacy: Dictionary = data.duplicate(true)
		legacy.actor.cooldowns.erase("spread_state")
		check(Slots._can_restore(legacy),"accept previous firearm save")
		legacy.actor.cooldowns.spread_state = "bad"
		check(not Slots._can_restore(legacy),"reject invalid spread state")
		var loaded: Dictionary = data.duplicate(true)
		loaded.actor.cooldowns.rounds = count
		check(Slots._can_restore(loaded),"full new magazine above old cap")
		loaded.build.spells.append(Build.MUSCLE.resource_path)
		check(not Slots._can_restore(loaded),"reject ammunition beyond free slots")
		loaded.actor.cooldowns.rounds = 0
		loaded.build.spells.append(Build.CALM.resource_path)
		check(not Slots._can_restore(loaded),"reject loadout using reserved slots")
		var bad: Dictionary = data.duplicate(true)
		bad.actor.cooldowns.rounds = count + 1
		check(not Slots._can_restore(bad),"invalid ammo")
		bad = data.duplicate(true)
		bad.actor.cooldowns.burst_index = Gun.SPRAY.size()
		check(not Slots._can_restore(bad),"invalid recoil")
		if not data.shift.bolts.is_empty():
			bad = data.duplicate(true)
			bad.shift.bolts[0].gun_rank = 4
			check(not Slots._can_restore(bad),"invalid projectile")
		if Slots.load_run(self,data):
			await scene_changed
			await physics_frame
			p = current_scene.player
			m = p.techniques
			check(m.spread_state==spread_state and is_equal_approx(m.firearm_deviation(),spread),"restore pending spread without reroll")
			check(not has_meta(&"load_error") and m.rounds==1 and m.reloading and m.punch_left>0.5,"restore reload")
			m.advance(2,true)
			check(m.rounds==1 and p.mana<2,"no duplicate reload")
		else: check(false,"load run")
	await ballistics(current_scene,p,rank)
	unload_current_scene()
	await process_frame

func inactive_run() -> void:
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p = stage.get_node("Player")
	p.build.skills = {&"firearms":2,&"wave":1}
	p.build.extra_slots = 1
	p.build.points = Vector3i(0,0,3)
	p.build.extra_spell_slots = 0
	p.build.loadout.clear()
	p.build.equip(Build.DECOY,true)
	seed(812)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	await physics_frame
	var m = p.techniques
	check(not m.gun_rank and not m.rounds and m.wave_rank==1,"inactive firearm leaves wave available")
	var effects = stage.get_node("Overlay/Location/BodyInspector").effects
	effects._refresh()
	check(not effects.buttons[effects.first_skill+effects.skill_ids.find(&"firearms")].visible,"inactive firearm hides ammunition")
	var data: Dictionary = stage.RunState.capture(stage)
	check(Slots._can_restore(data),"inactive firearm snapshot")
	data.actor.cooldowns.rounds = 1
	check(not Slots._can_restore(data),"inactive firearm cannot load ammunition")
	data.build.skill_revision = 1
	data.actor.cooldowns.reloading = true
	check(Slots._can_restore(data),"legacy one-round magazine")
	if Slots.load_run(self,bytes_to_var(var_to_bytes(data))):
		await scene_changed
		await physics_frame
		p = current_scene.player
		check(p.build.skills.has(&"firearms") and p.build.loadout==[Build.DECOY],"preserve legacy skill and spells")
		check(not p.techniques.gun_rank and not p.techniques.rounds and not p.techniques.reloading,"legacy firearm becomes inactive")
		check(Slots._can_restore(current_scene.RunState.capture(current_scene)),"migrated save is valid")
	else: check(false,"restore older one-round save")
	unload_current_scene()
	await process_frame

func run() -> void:
	recoil()
	allocation()
	await inactive_run()
	for rank in [1,2,3]: await test_rank(rank)
	await create_timer(.3).timeout
	print("FIREARMS ",checks," checks ",failures," errors")
	quit(int(failures>0))
