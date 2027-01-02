extends "res://tools/verify_miracle.gd"

const MID := Vector2(2850,524)
const Move := preload("res://factory/patrol_move.gd")

func run() -> void:
	Progress.storage_path = "user://iron-support-"+str(Time.get_ticks_usec())+".cfg"
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	seed(812)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	await physics_frame
	var p = stage.get_node("Player")
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.apply_fitted_posture(p.Posture.STANDING,MID+Vector2(38,0))
	var e = stage.get_node("PatrolEncounter")
	e.destroyed = 5
	e._check_iron()
	var b = e.iron_unit
	var a = e.units[0]
	var box = e.units[1]
	var spare = e.units[2]
	b.global_position = MID
	a.global_position = MID+Vector2(-34,0)
	box.global_position = MID+Vector2(-14,23)
	spare.global_position = MID+Vector2(20,-24)
	box.begin_chase(false)
	b.begin_chase(false)
	a.begin_chase(false)
	check(a.mode!=a.Mode.CHASE,"iron immediately reserves incumbent before later sightings")
	var support = e.support
	check(support.fighters==[box] and support.waiting(a),"incumbent has priority")
	b._target_decoy(true)
	check(support.fighters.is_empty(),"iron tracking decoy does not limit patrols")
	b.take_hit(1,false)
	a.begin_chase(false)
	check(support.fighters==[box] and a.mode!=a.Mode.CHASE,"hit redirects iron and reserves existing patrol in same tick")
	a.rotation = a.global_position.angle_to_point(p.global_position)
	var before: float = a.global_position.distance_to(p.global_position)
	for tick in 65: a._physics_process(1.0/60)
	check(a.mode!=a.Mode.CHASE and a.global_position.distance_to(p.global_position)>before,"extra drone keeps back")
	var held: Vector2 = a.global_position
	p.invisible_left = 1
	a._physics_process(1.0/60)
	check((a.mode==a.Mode.RETURN or (a.mode==a.Mode.PATROL and a.hunt_route>=0)) and held.distance_to(a.global_position)<=a.speed/60+.1,"waiting patrol returns without snapping to route")
	p.invisible_left = 0
	a.global_position = MID+Vector2(200,0)
	check(support.waiting(a),"five metres inclusive")
	a.global_position.x += .1
	check(not support.waiting(a),"outside five metres")
	a.global_position = MID+Vector2(-34,0)
	box.pursuing_decoy = true
	a.pursuing_decoy = true
	a.begin_chase(false)
	support.advance(.01)
	box._update_behavior(.01)
	a._update_behavior(.01)
	check(support.fighters.is_empty() and box.mode!=box.Mode.CHASE and a.mode!=a.Mode.CHASE,"decoy expiry cannot silently retarget the player")
	box.rotation = box.global_position.angle_to_point(p.global_position)
	a.rotation = a.global_position.angle_to_point(p.global_position)
	for tick in 49:
		box._update_behavior(1.0/60)
		a._update_behavior(1.0/60)
	check(support.fighters==[box] and a.mode!=a.Mode.CHASE,"reacquisition after decoy expiry claims only one place")
	a.global_position = MID+Vector2(-34,0)
	e.change_alert(69-e.alert.value)
	var elite = e._reserve[0]
	elite.global_position = MID+Vector2(0,-28)
	elite.begin_chase(false)
	check(elite.elite and elite.mode!=elite.Mode.CHASE,"elite shares cap below 70")
	e.change_alert(70-e.alert.value)
	elite.begin_chase(false)
	check(support.fighters==[box,elite] and support.waiting(a),"second place at 70")
	_area(stage,p,b,a,spare)
	spare.take_hit(1,false)
	check(spare.provoked_chase and spare.mode==spare.Mode.CHASE and not support.waiting(spare) and support.fighters.size()==2,"provoked extra may fight back")
	spare.disengage()
	spare.global_position = MID+Vector2(65,0)
	elite.take_hit(elite.health,false)
	check(support.fighters==[box] and support.delays==[8.0],"one vacancy")
	support.advance(3.0)
	box.take_hit(box.health,false)
	check(support.delays==[5.0,8.0],"independent refills")
	support.advance(4.99)
	check(support.waiting(a),"blocked until eight seconds")
	support.advance(.01)
	a.begin_chase(false)
	check(support.fighters==[a] and support.waiting(spare),"first place reopens")
	support.advance(3)
	check(not support.waiting(spare),"second place reopens")
	_controls(p,b,a)
	await _collisions(p,b,a,spare)
	await _cuff_tighten(stage,p,b)
	await _save(stage,e,b,a)
	print("IRON SUPPORT ",checks," checks ",failures," errors")
	quit(int(failures>0))

func _area(stage,p,b,a,spare) -> void:
	var support = b.encounter.support
	var spell = p.Talents.DAZZLE
	p.build.loadout.clear()
	p.build.points.z = 2
	p.build.equip(spell,true)
	p.mana = 100
	b.global_position = MID-Vector2(24,0)
	a.global_position = p.global_position+Vector2(12,26)
	spare.global_position = p.global_position+Vector2(32,0)
	for unit in [a,spare]:
		unit.rotation = unit.global_position.angle_to_point(p.global_position)
	check(p.cast_spell(spell)==p.Spell.Result.STARTED,"cast dazzle with both support slots occupied")
	for unit in [a,spare]:
		check(unit.down_left==3 and unit.dazzle_rank==1 and support.waiting(unit),"dazzle stuns without extra retaliation")
		unit._physics_process(3.0)
		for tick in 55: unit._physics_process(1.0/60)
		check(unit.down_left==0 and unit.mode!=unit.Mode.CHASE and not unit.provoked_chase,"outer patrol stays back after stun")
	a.global_position = p.global_position+Vector2(10,26)
	spare.global_position = p.global_position+Vector2(32,0)
	stage._resolve_capsule(spare.global_position)
	check(a.down_left>0 and spare.down_left>0 and support.waiting(a) and support.waiting(spare),"capsule respects cap")
	for unit in [a,spare]: unit._physics_process(unit.down_left)
	var health: int = spare.health
	stage._burst(spare.global_position)
	check(spare.health==health-12 and support.waiting(spare) and support.waiting(a),"burst damages without bypass")
	p.finale_time = 1.9
	p.finale_axis = Vector2.RIGHT
	stage.miracle._beam(.2)
	p.finale_time = 0
	check(spare.health==health-32 and support.waiting(spare),"beam damage respects cap")
	spare.take_hit(1,false)
	check(spare.direct_chase and not support.waiting(spare),"direct damage after area provokes")
	b.encounter._place_decoy(p.global_position+Vector2(0,8))
	a._target_decoy(true)
	a.begin_chase(false)
	p._advance_cooldowns(3)
	check(p.cast_spell(spell)==p.Spell.Result.STARTED and spare.down_left==1.5 and spare.direct_chase and not support.waiting(spare),"dazzle keeps prior direct retaliation and resistance")
	check(a.down_left==1.5 and a.pursuing_decoy and not a.provoked_chase and not b.encounter._chasing_actor(a),"area hit while full keeps existing decoy target")
	b.encounter._dismiss_decoy()
	a.disengage()
	for unit in [a,spare]: unit._physics_process(unit.down_left)
	spare.lose_actor()
	check(not spare.direct_chase and support.waiting(spare),"losing player clears direct retaliation")
	a.global_position = MID+Vector2(-34,0)
	b.global_position = MID

func _controls(p,b,a) -> void:
	var e = b.encounter
	a.attack_wait = 0
	a.special.cooldown = 0
	e.special_wait = 0
	var offset: Vector2 = p.global_position-a.global_position
	check(a.plan_attack(offset,0),"dive normally starts")
	b.act = b.Act.CLAW
	a.special.advance(a,.01)
	check(a.special.phase==Move.Phase.IDLE and a.special.cooldown==0,"claw suspends telegraph")
	b.act = b.Act.HAMMER
	e.special_wait = 0
	check(not a.plan_attack(offset,0),"slam blocks launch")
	b.act = b.Act.PULSE
	check(a.plan_attack(offset,0),"pulse allows dive")
	a.special.cancel(a)
	b.grab()
	check(p.capture_arm==b,"iron holds player")
	b.grip_damage(b.hp+1)
	check(p.capture_arm==null and e.support.grace==1.5,"release grace starts")
	a.special.cooldown = 0
	e.special_wait = 0
	e.support.advance(1.49)
	check(not a.plan_attack(offset,0),"grace blocks dive")
	p.stamina = 40
	var stock: int = a.stock
	preload("res://tools/verify_touch.gd").normal_drone_hit(p)
	a._drone_action()
	check(a.stock==stock and p.stamina<40,"ordinary damage remains during protection")
	e.support.advance(.01)
	check(a.plan_attack(offset,0),"special resumes after grace")
	a.special.cancel(a)
	p.stamina = p.stamina_limit
	b.down_left = 0

func _collisions(p,b,a,spare) -> void:
	p.global_position = MID+Vector2(63,0)
	a.global_position = MID+Vector2(28,0)
	spare.global_position = MID+Vector2(-30,0)
	a.disengage()
	b.act = b.Act.SWEEP
	b.aim = Vector2.RIGHT
	b._resolve_strike(p.global_position-MID)
	check(a.down_left==1 and spare.down_left==0 and not a.provoked_chase,"sweep arc excludes rear and does not provoke")
	a._physics_process(.05)
	check(a.global_position.x>MID.x+28 and a.down_left>0,"sweep knockback during stun")
	b.act = b.Act.HAMMER
	b._resolve_strike(p.global_position-MID)
	check(spare.down_left==1.5 and a.down_left==1.5,"slam hits both sides")
	a.down_left = 0
	b.act = b.Act.PULSE
	b._resolve_strike(p.global_position-MID)
	check(a.down_left==0,"pulse ignores allies")
	# Let the physics server register the patrol at its new position.
	await physics_frame
	b.act = b.Act.CHARGE
	b.aim = Vector2.LEFT
	b.left = .5
	for tick in 10:
		if b.act!=b.Act.CHARGE: break
		b._update_behavior(1.0/60)
	check(spare.down_left==2 and spare.recoil.x<0 and not spare.provoked_chase,"charge stuns and shoves without aggro")

# Iron's own tighten must settle the joined ankles at once, not at the next equipment change.
func _cuff_tighten(stage,p,b) -> void:
	var body = p.body
	var Binding = body.Binding
	var alert = b.encounter.alert
	var strip = stage.get_node("Overlay/Location/BodyInspector").effects
	var before := [alert.value,body.primary_family,b.upgrade]
	body.primary_family = Binding.Family.LEATHER
	b.upgrade = 1
	# Alert 40 fits at 100% and tightens past it; alert 0 goes from 60% to 80%.
	for row in [[40,1.2,true,3],[0,0.8,false,2]]:
		alert.value = row[0]
		var cuffs = null
		for roll in 2000:
			for slot in body._worn.keys(): body.remove_binding(slot)
			b.encounter.rng.seed = roll
			b._fit(false)
			var item = body.binding_at(&"ankle")
			if item and item.kind == Binding.Kind.LEATHER_ANKLE_CUFFS:
				cuffs = item
				break
		await process_frame
		var label := "iron tightens cuffs at alert %d" % row[0]
		check(cuffs and is_equal_approx(cuffs.durability,cuffs.initial_for(Binding.Method.STRUGGLE)*row[1]),label+": fit")
		check(body.ankles_together == row[2],label+": ankles together")
		check(body.movement_penalty(true) == row[3],label+": walking penalty "+str(body.movement_penalty(true)))
		check((strip.Id.ANKLE in body.active_effects) == row[2] and strip.buttons[strip.Id.ANKLE].visible == row[2],label+": status effect")
	for slot in body._worn.keys(): body.remove_binding(slot)
	alert.value = before[0]
	body.primary_family = before[1]
	b.upgrade = before[2]

func _save(stage,e,b,a) -> void:
	b.begin_chase(false)
	e.support.advance(.01)
	a.begin_chase(false)
	e.support.grace = 1.25
	e.support.delays.append(6.0)
	e.units[2].take_hit(1,false)
	var data = bytes_to_var(var_to_bytes(stage.RunState.capture(stage)))
	check(Slots._can_restore(data),"support save")
	var old = data.duplicate(true)
	old.shift.erase("iron_support")
	for row in old.shift.units: row.erase("direct_chase")
	var invalid = data.duplicate(true)
	invalid.shift.units[2].direct_chase = "yes"
	check(not Slots._can_restore(invalid),"reject invalid direct flag")
	invalid.shift.units[2].direct_chase = true
	invalid.shift.units[2].provoked_chase = false
	check(not Slots._can_restore(invalid),"reject retaliation without provocation")
	check(Slots._can_restore(old),"legacy without support fields")
	for key in ["fighters","delays","grace"]:
		var bad = data.duplicate(true)
		bad.shift.iron_support[key] = {"fighters":[data.shift.units.size()],"delays":[8.01],"grace":INF}[key]
		check(not Slots._can_restore(bad),"reject invalid support "+key)
	if Slots.load_run(self,data):
		await scene_changed
		await physics_frame
		var restored = current_scene.get_node("PatrolEncounter")
		check(restored.units[2].direct_chase and not restored.support.waiting(restored.units[2]),"direct retaliation survives load")
		check(restored.support.fighters==[restored.units[0]] and restored.support.grace>1 and restored.support.delays.size()==1 and restored.support.delays[0]>5,"restore fighters and timers")
	else: check(false,"load support save")
