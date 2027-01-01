extends SceneTree
const Progress := preload("res://player/escape_progress.gd")
const Slots := preload("res://factory/save_slots.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Miracle: "+label)

func reload_stage(legacy := false, prior_shift := {}) -> void:
	var data = bytes_to_var(var_to_bytes(current_scene.RunState.capture(current_scene)))
	if legacy:
		data.actor.values.miracle_time = 15.0
		data.shift.iron_sites = prior_shift.iron_sites
		data.shift.turrets.append_array(prior_shift.turrets.slice(-prior_shift.iron_sites.size()))
	check(Slots._can_restore(data),"valid save")
	var bad = data.duplicate(true)
	bad.actor.values.miracle_time = INF
	check(not Slots._can_restore(bad),"reject invalid timer")
	bad.actor.values.miracle_time = 15.01
	check(not Slots._can_restore(bad),"reject timer past legacy maximum")
	bad = data.duplicate(true)
	for unit in bad.shift.units:
		if unit.has("iron"):
			unit.iron.recovery = 1.0
			check(not Slots._can_restore(bad),"reject unspent recovery point")
			unit.iron.erase("recovery")
			check(Slots._can_restore(bad),"legacy iron save")
			unit.iron.turn = 4
			check(not Slots._can_restore(bad),"reject invalid attack")
			break
	if Slots.load_run(self,data):
		await scene_changed
		await physics_frame
	else: check(false,"load run")

func _press_transform() -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_T
		event.keycode = KEY_T
		event.pressed = down
		root.push_input(event,true)

func check_iron_poses(b) -> void:
	var old_aim: Vector2 = b.aim
	b.act = b.Act.CLAW
	for dir in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN,Vector2(-1,1).normalized(),Vector2(1,-1).normalized()]:
		b.aim = dir*42
		b._art._turn_to_target(b,1.0)
		var axis: Vector2 = b._art.shoulder_axis
		check(axis.dot(dir.rotated(-PI/2))>.6,"shoulders stay on opposite sides of claw path "+str(dir))
	b.release()
	b.aim = old_aim
	b._art._turn_to_target(b,0.0)
	check(b._art.turn==0 and b._art.remaining==0,"interrupted windup has no impact")

func check_iron_priority(e,p,boss) -> void:
	var view: Rect2 = current_scene.get_node("Sight").view()
	var center := view.get_center()
	var attacker = e.units.filter(func(u): return u.kind==u.Kind.DRONE and u.health>0)[0]
	for axis in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		boss.global_position = center+axis*view.size*.41
		check(not e.try_iron_escort(),"outer margin excluded "+str(axis))
	boss.global_position = center
	boss.down_left = 1
	check(not e.try_iron_escort(),"disabled boss skipped")
	boss.down_left = 0
	for own_action in [false,true]:
		boss.disengage()
		boss.global_position = center+Vector2.RIGHT*view.size.x*.39
		attacker.begin_chase(false)
		p.stamina = p.stamina_limit
		if own_action: p.spend_stamina(p.stamina)
		else: e.damage_player(p.stamina)
		check(attacker in e._pending_defeat and boss not in e._pending_defeat,"non-boss defeat")
		e._physics_process(0.0)
		check(e._carrier==boss and not e._dispatch and e._summon_left==0,"nearby boss takes over "+str(own_action))
		if e._carrier: e.interrupt_custody(e._carrier)
	p.stamina = p.stamina_limit
	boss.global_position = center+Vector2.RIGHT*view.size.x*.6

func check_iron_custody(alert: int) -> void:
	var p = current_scene.player
	var e = current_scene.get_node("PatrolEncounter")
	var b = e.iron_unit
	p.apply_fitted_posture(p.Posture.STANDING,Vector2(1487,302))
	b.global_position = p.global_position+Vector2.RIGHT*16
	b.take_hit(25,false)
	e.alert.value = alert
	b.upgrade = 4
	p.body.equip_binding(&"suit",p.body.Binding.Kind.LATEX_SUIT,false,true)
	b.grab()
	b.capture = 90
	b.left = 0
	await physics_frame
	check(b.capture==100 and p.capture_arm==b and not p.exhausted,"full grip starts grace period")
	for i in 175: await physics_frame
	check(not e._carrier and p.capture_arm==b,"no early custody")
	for i in 10: await physics_frame
	if alert < 90:
		check(e._carrier and not e._carrier.iron and e._carrier.kind==b.Kind.BOX,"low alert hands completed grip to box")
		check(p.being_escorted and not p.capture_arm and not p.exhausted and not e.awaiting_pickup(),"handoff preserves stamina and releases grip")
		if not e._carrier: return
		await reload_stage()
		e = current_scene.get_node("PatrolEncounter")
		check(e._carrier and not e._carrier.iron and current_scene.player.being_escorted,"box handoff resumes after loading")
		for i in 3000:
			if not e._carrier or e._stage==e.Transfer.FITTING: break
			await physics_frame
		check(e._stage==e.Transfer.FITTING and e.alert.value==97 and not current_scene.player.body.sealed_suit,"box completes transfer without iron equipment")
		return
	check(e._carrier==b and e.is_towing() and not p.capture_arm and not p.exhausted,"full grip starts iron escort at full stamina")
	if not e._carrier: return
	var before = e.alert.value
	await reload_stage()
	p = current_scene.player
	e = current_scene.get_node("PatrolEncounter")
	b = e.iron_unit
	check(e._carrier==b and e.is_towing() and p.being_escorted,"resume iron escort")
	check(not p.body.sealed_suit and p.body.binding_at(&"suit").has_lock,"locked type I remains during escort")
	var fitted := false
	for i in 2100:
		await physics_frame
		if not e._carrier: break
		if e._stage==e.Transfer.FITTING and not fitted:
			check(p.body.sealed_suit and not p.body.binding_at(&"suit").has_lock,"replace type I on arrival")
			fitted = true
		elif e.is_towing() and p.body.sealed_suit:
			check(false,"early iron suit in transit")
			break
	check(fitted and e.alert.value==before+8 and p.body.sealed_suit,"reach cell and apply custody once")
	check(not p.being_escorted and not e._carrier and not e._dispatch and e._summon_left==0,"finish without backup")
	check(e.destination_door.has_lock and e.destination_door.is_closed(),"secure cell after iron escort")
	check(b.health==b.MAX_HP-25 and b.upgrade==0 and b.mode!=b.Mode.ESCORT,"keep damage and clear upgrades")

func run() -> void:
	Progress.storage_path = "user://iron-"+str(Time.get_ticks_usec())+".cfg"
	var s = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p = s.get_node("Player")
	p.build.skills = {}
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
	check(b and b.health==b.MAX_HP,"five kills")
	var info = s.describe_fixture(b)
	check(info[2] == b.unit_portrait() and info[2] != b.portrait(b.Kind.BOX),"iron portrait distinct from box")
	check(info[4].ends_with("/patrol-iron.tscn"),"iron inspection asset")
	var chassis = load(info[4]).instantiate()
	check(chassis.has_meta(&"inspection_angles") and not chassis.find_children("*","MeshInstance3D",true,false).is_empty(),"iron mesh and inspection angle")
	chassis.free()
	b.take_hit(12,false)
	b._recover(2.0)
	check(b.health==b.MAX_HP-12 and b.mode==b.Mode.CHASE,"no healing under attack")
	b.lose_actor()
	b._recover(2.0)
	check(b.health==b.MAX_HP-12 and b.mode==b.Mode.SEARCH,"no healing while searching")
	b.disengage()
	b._recover(8.0)
	check(b.health==b.MAX_HP-12,"iron waits eight seconds before healing")
	for i in 60: b._recover(1.0/60)
	check(b.health==b.MAX_HP-6,"heal six per second after disengaging")
	b.down_left = 1.0
	b._recover(1.0)
	check(b.health==b.MAX_HP-6,"no recovery when down")
	b.down_left = 0.0
	b._recover(7.75)
	check(b.health==b.MAX_HP-6,"iron restarts the wait after downtime")
	b._recover(0.75)
	check(b.health==b.MAX_HP-3,"iron only heals for time past the eight-second delay")
	b._recover(13.0)
	check(b.health==b.MAX_HP and b.recovery==0.0,"cap at full health")
	b.global_position = p.global_position+Vector2.RIGHT*16
	check_iron_poses(b)
	b.last_seen = b.global_position+Vector2.LEFT*100
	check(is_equal_approx(b.charge_duration()*b.CHARGE_SPEED,108.0),"short charge telegraph")
	b.last_seen = b.global_position+Vector2.LEFT*200
	check(is_equal_approx(b.charge_duration(),.84),"charge telegraph capped")
	b.aim=Vector2.LEFT
	b.act=b.Act.CHARGE
	b.left=.001
	var charge_start:Vector2=b.global_position
	b._update_behavior(.05)
	check(b.global_position.distance_to(charge_start)<=.211 and b.act==b.Act.FREE,"charge respects last partial step")
	b.global_position = p.global_position+Vector2.RIGHT*16
	b.grab()
	check(p.capture_arm==b,"grab")
	b.aim = Vector2(-16,6)
	b._art._turn_to_target(b,1.0)
	var held_angle: int = b._art.turn
	b.take_hit(1,false)
	check(b.health==b.MAX_HP-1 and b.hp==23,"direct hit damages iron and grip while held")
	p.invisible_left = 1.0
	p.visibility_spell_changed.emit(true)
	b.grip_damage(23.0)
	check(p.invisible_left==0 and p.invisible_cooldown==p.spell_duration(p.Talents.INVISIBLE),"grip damage alone reveals the attacker")
	check(not p.capture_arm and b.fault>0 and b.health==b.MAX_HP-1,"breaking grip does not damage iron")
	b._art._turn_to_target(b,1.0)
	check(b._art.turn==held_angle,"retraction follows the last grip position")
	b._art.advance(b._art.Duration)
	b._art._turn_to_target(b,1.0)
	check(b._art.turn==0,"return to idle after release")
	b.down_left = 0
	b.global_position = s.cell_gate.global_position
	b.breach(s.cell_gate)
	b._update_behavior(4.1)
	check(s.cell_gate.breached and s.cell_gate.opened,"breach")
	b.global_position = p.global_position+Vector2.RIGHT*16
	b.grab()
	await reload_stage()
	s = current_scene
	p = s.player
	e = s.get_node("PatrolEncounter")
	b = e.iron_unit
	check(b and p.capture_arm==b and s.cell_gate.breached,"restore grab and breach")
	var profile = p.build.progress
	var before = profile.archive.coins
	var hero = s.miracle.hud.hero_voice
	var fixed: Array = e.turrets.duplicate()
	for i in 3: e.deploy_iron_turret(b.global_position + Vector2.RIGHT * i * 20)
	b.take_hit(1,false)
	check(e.iron_mounts.size()==3,"nonlethal hit leaves deployments intact")
	var pre_kill := var_to_bytes(s.RunState.capture(s))
	var retired: Array = e.iron_mounts.duplicate()
	retired[0].warning_left = .15
	var disabled := []
	e.enemy_disabled.connect(func(unit): disabled.append(unit))
	b.take_hit(999,false)
	check(disabled==[b] and e.iron_mounts.is_empty(),"only boss grants defeat rewards")
	for mount in retired:
		check(mount.is_queued_for_deletion() and not mount.health and not mount.collision_layer and not mount.is_locked() and mount not in e.enemies and mount not in e.turrets,"retire deployment on defeat")
	for mount in fixed:
		check(mount in e.enemies and mount in e.turrets and mount.health>0,"fixed gun stays operational")
	check(not s.RunState.capture(s).shift.has("iron_sites"),"no deployments saved after defeat")
	b._recover(100.0)
	check(b.health==0,"no healing after defeat")
	check(hero.playing and hero.stream.resource_path.ends_with("/miracle/awaken.wav"),"first unlock voice")
	check(not p.capture_arm and p.body.miracle_rank==1 and p.miracle_time==10 and p.build.skill(&"miracle")==1,"instant first transformation and innate unlock")
	check(profile.skill_level(&"miracle")==1 and profile.archive.coins==before+7,"direct unlock pays the first 7 whole coins")
	check(profile.defeat_iron()==0 and profile.archive.coins==before+7,"no duplicate")
	var awarded = profile.tapes.duplicate()
	var same_run = profile.run_id
	check(Slots.load_run(self,bytes_to_var(pre_kill)),"reload pre-kill save")
	await scene_changed
	await physics_frame
	s = current_scene
	p = s.player
	profile = p.build.progress
	b = s.get_node("PatrolEncounter").iron_unit
	check(profile.run_id==same_run and b.health>0 and p.miracle_time==0,"same run before replay kill")
	check(b.encounter.iron_mounts.size()==3,"restore deployments with live boss")
	b.take_hit(999,false)
	check(not p.capture_arm and p.miracle_time==10 and p.body.miracle_rank==1,"replay restores transformation")
	check(profile.archive.coins==before+7 and profile.tapes==awarded,"replay grants no extra coins or skill progress")
	await reload_stage()
	check(current_scene.player.miracle_time>9 and current_scene.player.miracle_time<=10,"restore current transformation")
	await reload_stage(true,bytes_to_var(pre_kill).shift)
	check(current_scene.get_node("PatrolEncounter").iron_mounts.is_empty(),"discard orphan deployments from legacy save")
	s = current_scene
	p = s.player
	check(p.body.miracle_rank==1 and p.miracle_time>9 and p.miracle_time<=10,"restore first transformation")
	p.body.equip_binding(&"mouth",p.body.Binding.Kind.BALL_GAG)
	var untie = p.body.Binding.Method.UNTIE
	check(not p.escape.can_untie(&"mouth") and not p.escape.start(&"mouth",untie),"transformation blocks manual removal after load")
	p.body.equip_binding(&"wrist")
	check(not p.escape.can_choose_qte_method(&"wrist",untie),"no manual shortcut inside QTE")
	var voice = s.miracle.hud.hero_voice
	var cues := []
	voice.event_spoken.connect(func(cue,_index,_length): cues.append(cue))
	var gear = p.body.binding_at(&"wrist")
	var original = gear.durability
	p.miracle_time = .001
	s.miracle._physics_process(.01)
	check(cues.count(&"gag_on")==1 and p.body.effective_gag()!=null,"one mouth reaction on expiry")
	check(p.body.binding_at(&"wrist")==gear and gear.durability==original,"same bindings intact")
	check(not p.starlight,"no charge from restoration")
	p.body.remove_binding(&"wrist")
	check(p.escape.can_untie(&"mouth") and p.escape.start(&"mouth",untie),"normal removal resumes after expiry")
	p.escape.cancel()
	p.body.equip_binding(&"wrist")
	p.body.remove_binding(&"mouth")
	voice.stop()
	s.miracle.transform_now(true)
	s.miracle.finish()
	check(voice.playing and voice.active_priority == voice.Priority.CONDITION,"ordinary binding voice")
	p.body.remove_binding(&"wrist")
	voice.stop()
	s.miracle.transform_now(true)
	voice.stop()
	s.miracle.finish()
	check(not voice.playing,"no binding voice without gear")
	s.miracle.transform_now(true)
	s.miracle.finish(false,true)
	check(voice.playing and voice.stream.resource_path.ends_with("/miracle/fade.wav"),"ordinary fade without gear")
	check(p.build.skill(&"miracle")==1 and s.miracle.button.visible,"innate skill after first transformation")
	check(not p.build.set_skill(&"miracle",false) and p.build.Skills.cost(p.build.skills)==0,"innate skill cannot be unequipped or consume slots")
	check(Slots.load_run(self,bytes_to_var(pre_kill)),"restore boss encounter for next run")
	await scene_changed
	await physics_frame
	s = current_scene
	p = s.player
	profile = p.build.progress
	profile.run_id = "test2"
	s.get_node("PatrolEncounter").iron_unit.take_hit(999,false)
	check(profile.archive.coins==before+15,"second defeat adds 8 after replay and reload")
	check(profile.tapes[&"miracle"]==2 and p.build.skill(&"miracle")==1 and not p.miracle_time,"second tape advances progress without transforming")
	for count in range(3,7):
		profile.run_id = "test"+str(count)
		var rank := 3 if count==6 else 2
		check(profile.defeat_iron()==rank and p.build.skill(&"miracle")==rank,"learned rank at tape "+str(count))
		if count==3:
			s.miracle.gain(100)
			s.miracle.activate()
			check(p.body.miracle_rank==2 and p.miracle_time==12.5,"rank two duration")
			s.miracle.finish()
		var saved := Progress.new()
		saved.run_id = profile.run_id
		check(saved.tapes[&"miracle"]==count and saved.archive.coins==before+floori(7.5*count) and saved.defeat_iron()==0,"one tape and payout per run after reload "+str(count))
	check(not p.build.skills.has(&"miracle"),"no equipped entry after loading")
	check(p.Talents.new().skill(&"miracle")==3,"fresh build inherits transformation")
	p.body.equip_binding(&"wrist")
	check(p.starlight==5,"equip charge")
	p.body.remove_binding(&"wrist",&"escaped")
	check(p.starlight==13,"escape charge")
	p.body.equip_binding(&"mouth",p.body.Binding.Kind.BALL_GAG)
	check(p.escape.can_untie(&"mouth"),"unlocked before transformation")
	var hand = p.Inventory.Slot.LEFT_HAND
	var height = p.held_height(hand)
	p.inventory.select(hand)
	check(p.inventory.receive(s.Loot.tool(4),hand,height,height) and p.transfer_targets(hand) != 0,"hold a transferable tool")
	s.miracle.gain(100)
	_press_transform()
	check(not s.miracle.hud.console.bag.transfer.get_popup().visible and p.inventory.item_at(hand) != null,"T leaves the item in place")
	check(p.body.miracle_rank==3 and p.miracle_time==15.0,"manual activation")
	p.mana=p.mana_limit
	p.invisible_left=8.0
	var draws := [0]
	var watch := func(): draws[0]+=1
	s.spell_fx.draw.connect(watch)
	var fired := []
	p.bolt_fired.connect(func(_dir,_target,charge,_damage): fired.append(charge),CONNECT_ONE_SHOT)
	p.cast_spell(p.BOLT,&"",null,&"test")
	p._advance_cast(2.0)
	await process_frame
	await process_frame
	var during: int = draws[0]
	p.release_bolt(&"test")
	await process_frame
	await process_frame
	check(during>0 and draws[0]>during,"clear charged orb while invisible")
	s.spell_fx.draw.disconnect(watch)
	p.invisible_left=0.0
	check(fired.size()==1 and fired[0]>0.0 and not p.casting,"transformed charged shot bypasses blocked casting methods")
	var max_rank := s.RunState.capture(s) as Dictionary
	check(Slots._can_restore(max_rank),"rank three timer allowed")
	max_rank.actor.values.miracle_time = 15.01
	check(not Slots._can_restore(max_rank),"reject timer past rank three maximum")
	check(not p.escape.start(&"mouth",untie),"existing gear cannot be untied during transformation")
	p.body.equip_binding(&"wrist")
	check(not p.body.is_worn(&"wrist"),"immunity")
	_press_transform()
	check(p.finale_time>0,"finisher")
	check(s.miracle.hud.hero_voice.stream.resource_path.ends_with("/miracle/finale.wav"),"finisher voice")
	for i in 240: await physics_frame
	check(not p.body.miracle_rank and not p.finale_time and Engine.time_scale==1,"end")
	check(not p.body.is_worn(&"mouth"),"finisher still removes unlocked gear")
	s.reset_after_custody()
	check(not s.cell_gate.breached,"repair")
	profile.run_id = "test7"
	var shards: int = profile.archive.shards[2]
	check(profile.defeat_iron()==4 and profile.archive.shards[2]==shards+1 and profile.tapes[&"miracle"]==6 and profile.archive.coins==before+52,"max rank reward")
	unload_current_scene()
	await process_frame
	for trigger in ["alert","card","low_grip","low_hit"]:
		preload("res://factory/alert_rules.gd").initial = 100 if trigger=="alert" else 0
		s = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
		# Reuse the corridor layout where the failed handoff was reproduced.
		if trigger!="alert": seed(812)
		root.add_child(s)
		current_scene = s
		await physics_frame
		await physics_frame
		p = s.player
		e = s.get_node("PatrolEncounter")
		if trigger=="alert":
			check(e.alert.value==100 and not e.iron_unit,"maximum alert waits for cell exit")
			check(s.cell_gate.open_for_enemy(p),"open cell for inspection")
			e._check_iron()
			check(not e.iron_unit,"door alone does not wake iron")
			p.global_position = e.cell.to_global(Vector2(0,-48 * e._inside_side(e.cell)))
			check(e._room_door(p.global_position)!=e.cell,"player crossed cell door")
			p.being_escorted = true
			e._check_iron()
			check(not e.iron_unit,"maximum alert waits during escort outside cell")
			p.being_escorted = false
			e.alert.value=99
			e._check_iron()
			check(not e.iron_unit,"below alert threshold")
			e.alert.value=100
		else:
			for slot in p.body._worn.keys(): p.body.remove_binding(slot)
			for card in s.mission.vault.loot:
				if card.key_for==s.exit_gate.access_code:
					s.mission.vault.loot.erase(card)
					check(p.inventory.receive(card,p.inventory.Slot.LEFT_HAND,1),"receive base card")
					break
		e._check_iron()
		check(e.iron_unit!=null,"trigger "+trigger)
		var first = e.iron_unit
		e._check_iron()
		check(e.iron_unit==first,"once per run")
		if trigger=="low_hit":
			p.apply_fitted_posture(p.Posture.STANDING,Vector2(1487,302))
			first.global_position = p.global_position+Vector2.RIGHT*16
			first.begin_chase(false)
			check(e.field.consider(e.units[0]),"unprovoked iron pursuit does not turn patrols hostile")
			e.alert.value = 89
			first._hit_player(p.stamina,false)
			check(not e._carrier and first in e._pending_defeat,"low alert direct hit cannot bypass escort threshold")
			e._physics_process(0.0)
			check(e._dispatch and not e._dispatch.iron and not e._carrier,"low alert nearby iron leaves pickup to box")
		elif trigger!="alert":
			await check_iron_custody(90 if trigger=="card" else 89)
		else:
			check_iron_priority(e,p,first)
			first.begin_chase(false)
			e.damage_player(p.stamina)
			# Keep the same camera rectangle as the boundary cases above.
			e._physics_process(0.0)
			check(p.exhausted and e._dispatch and not e._dispatch.iron and not e._carrier,"distant boss leaves escort to box")
		unload_current_scene()
		await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))
	print("MIRACLE %d checks %d errors" % [checks,failures])
	quit(int(failures>0))
