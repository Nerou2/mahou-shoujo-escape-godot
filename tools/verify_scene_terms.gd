extends SceneTree

const Stage := preload("res://factory.gd")
const State := Stage.RunState
const Terms := Stage.Terms
const Turret := preload("res://factory/restraint_turret.gd")
const Selected := {"gate_recheck":1,"gate_verify":1,"vent_noise":1,"line_shift":1,"barrage":2}
var stage: Stage
var p: Stage.Actor
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		push_error("Scene terms: "+label)

func traverse_vents() -> void:
	var vent := stage._tool_duct.front() as Stage.WallVent
	vent.remove_grille()
	p.apply_fitted_posture(p.Posture.SUPINE,vent.landing(p))
	var sounds := []
	var record := func(cue,at):
		if cue==p.NoiseCue.VENT: sounds.append(at)
	p.noise_made.connect(record)
	for i in 3:
		stage._duct_motion=-vent.normal
		stage._advance_duct()
		check(stage._duct_arrival==vent.other, "duct traversal")
		if i==0:
			check(sounds==[vent.other.global_position],"sound originates at far outlet")
			stage.run_seconds+=14.9
		elif i==1:
			check(sounds.size()==1,"opposite end shares quiet period")
			stage.run_seconds+=0.11
		else:
			check(sounds.size()==2,"sound resumes after fifteen seconds")
		vent=vent.other
	p.noise_made.disconnect(record)
	p.apply_fitted_posture(p.Posture.STANDING,p.position)

func recheck() -> void:
	var gate := stage.alarm_gates.values().front() as Stage.AlarmGate
	var inside := gate.door.room_side
	p.global_position=gate.to_global(Vector2(0,-inside*4))
	gate.reroll(982)
	var base := gate.condition(0)
	var alert: int=gate.encounter.alert.value
	p.invisible_left=2.0
	p.global_position=gate.to_global(Vector2(0,inside*4))
	gate._physics_process(.01)
	check(gate.condition(0)!=base and gate.cooldown==0 and gate.encounter.alert.value==alert+3,"entry alarm does not disable exit")
	var saved := gate.capture()
	gate.reroll(10)
	gate.restore(saved)
	check(gate.condition(0)!=base and gate.cooldown==0 and gate.summary().contains(gate.label(gate.condition(0))),"exit rule survives loading")
	p.global_position=gate.to_global(Vector2(0,-inside*4))
	gate._physics_process(.01)
	check(gate.condition(0)==base and gate.cooldown>29.0 and gate.encounter.alert.value==alert+6,"return alarm and original cooldown")
	p.invisible_left=0

func beams() -> void:
	var lines := stage.lines
	var beam := lines.devices.filter(func(d):return d.kind>0).front() as Stage.LineTraps.Device
	var kind := beam.kind
	beam.clock=6.95
	lines._physics_process(.01)
	check(not lines.active(beam) and beam.indicated_kind==kind%3+1,"preview next height when dark")
	var data:=lines.snapshot()
	check(lines.valid_snapshot(data,stage.openables.size()),"valid saved beam")
	lines._physics_process(.05)
	check(lines.active(beam) and beam.kind==kind%3+1,"height changes on power")
	lines.restore(data)
	check(beam.kind==kind and not beam.powered,"restore beam off phase")
	beam.cooldown=.2
	lines._physics_process(.1)
	check(beam.kind==kind,"no shift during cooldown")
	lines._physics_process(.1)
	check(beam.kind==kind%3+1,"resume from cooldown")
	data.rows[beam.strip.position][5]=4
	check(not lines.valid_snapshot(data,stage.openables.size()),"invalid beam rejected")

func barrage() -> void:
	var patrol=stage.get_node("PatrolEncounter")
	patrol.change_alert(100-patrol.alert.value)
	var gun:Turret
	for rank in [1,2]:
		Terms.install(Selected.merged({"barrage":rank},true))
		gun=patrol.turrets[rank-1]
		p.global_position=gun.global_position+Vector2(0,6)
		gun._physics_process(.7)
		check(gun.warning_left>0,"acquire target")
		p.invisible_left=1.0
		gun._physics_process(.01)
		check(not gun.barrage_used and not gun.rounds,"loss before first shot")
		p.invisible_left=0.0
		gun._physics_process(.7)
		gun._physics_process(.6)
		check(gun.rounds.size()==1 and gun.firing,"normal first shot")
		var direction:Vector2=gun.rounds.front().dir
		var stock:=gun.stock
		p.global_position=gun.global_position+Vector2(6,0)
		p.invisible_left=4.0
		gun._physics_process(.01)
		check(gun.barrage_left==rank*3 and not gun.firing,"lost target after first shot")
		for i in rank*3:
			gun._physics_process(.45)
			check(gun.rounds.back().dir.is_equal_approx(direction) and gun.rounds.back().travel==0.0 and gun.barrage_left==rank*3-i-1,"extra shot holds original aim")
		check(gun.stock==stock and gun.barrage_used,"separate ammunition")
		gun._finish_volley()
		check(gun.barrage_left==0,"one volley per reload")
		gun._physics_process(1.0)
		p.invisible_left=0.0
	gun.stock=1
	gun._fire()
	gun._physics_process(10.0)
	check(not gun.barrage_used and gun.stock==gun.stock_limit,"reload resets allowance")
	gun.disengage()
	gun.stock=1
	gun._fire()
	check(gun.barrage_left==6 and gun.reload_left>0,"last shot starts bonus before reload completes")
	gun.dazzle()
	check(gun.barrage_left==0,"stun cancels barrage")
	patrol.deploy_iron_turret(patrol._mount_sites[9])
	var mobile: Turret=patrol.iron_mounts.back()
	mobile._finish_volley()
	check(not mobile.barrage_used,"no bonus for deployed mounts")
	patrol.clear_iron_turrets()

func swipe() -> void:
	var gate:=stage.exit_gate
	p.marker.global_rotation=gate.front.global_rotation
	p.global_position=gate.front.global_position+Vector2.DOWN.rotated(gate.front.global_rotation)*10
	p.force_update_transform()
	gate.advance(3.0,p)

func verification() -> void:
	var gate:=stage.exit_gate
	var vault:=stage.mission.vault
	var bag:=p.inventory
	var card:=vault.loot.filter(func(item):return item.has_key(gate.access_code)).front() as Stage.Actor.Item
	check(bag.receive(card,bag.Slot.MOUTH,p.held_height(bag.Slot.MOUTH),p.held_height(bag.Slot.MOUTH)),"take gate card")
	stage.finish_box_pickup(vault,card)
	swipe()
	check(gate.verification_left==8.0 and not gate.opened,"eight seconds without archive paper")
	check(not gate.exit_cleared(),"card scan alone does not clear verification")
	gate.reset_verification()
	check(not gate.exit_cleared(),"cancelled verification cannot grant passage")
	var paper:Stage.Actor.Item=stage.archive_papers.front()
	for box in stage.containers:
		if paper in box.loot:
			box.loot.erase(paper)
			break
	bag.pockets[0]=paper
	check(stage._gate_check_time()==8.0,"pocket is not on person")
	bag.pockets[0]=null
	var other:=Stage.Catalog.make(paper.document_id)
	check(bag.receive(other,bag.Slot.LEFT_HAND,p.held_height(bag.Slot.LEFT_HAND),p.held_height(bag.Slot.LEFT_HAND)),"take identical paper")
	check(stage._gate_check_time()==8.0,"matching title from elsewhere does not count")
	bag._merge_stack(other,paper)
	swipe()
	check(gate.verification_left==2.0,"stacked archive paper shortens verification")
	gate.advance(.5,p)
	p.global_position=gate.to_global(Vector2(0,68))
	gate.advance(7.0,p)
	check(gate.verification_paused and gate.verification_left==1.5,"leaving pauses check")

func exit_after_inspection() -> void:
	const Actions := preload("res://factory/field_actions.gd")
	var gate:=stage.exit_gate
	var patrol:=stage.get_node("PatrolEncounter")
	var drone=patrol.units[0]
	var result:=Actions.perform(patrol,drone,40,2,{},"travel")
	check(result.get("consumes_stock",false) and not p.body._worn.is_empty(),"drone adds a restraint")
	gate.advance(1.0,p)
	check(gate.phase==gate.Phase.WAITING,"door opens fully")
	var outward:=gate.global_transform.y.normalized()*-1.0
	p.perform_motion(outward*12.75)
	stage._physics_process(0.016)
	check(not stage.escaped,"verified actor still on the hall side")
	p.perform_motion(outward*6.0)
	stage._physics_process(0.016)
	check(not stage.escaped,"verified actor partly through the gate")
	# Simulate an older save on the landing, where the panel has already closed.
	p.perform_motion(outward*12.25)
	p.force_update_transform()
	for tick in 90: gate.advance(1.0/60,p)
	stage.mission._process(0.016)
	check(gate.phase==gate.Phase.SECURED,"closed gate on the landing")
	check(stage.mission.objective=="从大门撤离","keep the exit objective after closing")
	var landing:=p.global_position
	var reader:=gate.reader_state(p)
	p.global_position=gate.to_global(Vector2(0,40))
	gate.advance(0.016,p)
	check(not gate.exit_cleared(),"returning to the hall clears the trip")
	p.global_position=landing
	gate.restore_reader(reader,p)
	gate.reset_verification()
	check(not gate.exit_cleared(),"custody clears a completed check")
	gate.restore_reader(reader,p)
	stage._physics_process(0.016)
	check(stage.escaped and stage.report.visible and stage.report.saved,"settle after the door closes")
	paused=false

func run() -> void:
	Stage.Progress.profile_prefix = "user://scene_terms_%d_" % Time.get_ticks_usec()
	Stage.Progress.storage_path = Stage.Progress.profile_prefix+"progress.cfg"
	Stage.InterfaceOptions.foundry=true
	State.Alert.initial=0
	set_meta(Terms.PENDING,Selected)
	set_meta(Terms.DRAFT_SEED,31416)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	stage=current_scene
	p=stage.player
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	check(Terms.active==Selected,"real terms selected")
	traverse_vents()
	recheck()
	beams()
	barrage()
	verification()
	var saved:=State.capture(stage)
	check(State.Slots._can_restore(saved),"save during verification")
	var bad:=saved.duplicate(true)
	bad.world.vent_ready[-1]=1.0
	check(not State.Slots._can_restore(bad),"invalid vent index rejected")
	if State.Slots.load_run(self,bytes_to_var(var_to_bytes(saved))):
		await scene_changed
		stage=current_scene
		p=stage.player
		check(not has_meta(&"load_error"),"matching loaded stage")
		var gate:=stage.exit_gate
		check(gate.verification_left==1.5 and stage._gate_check_time()==2.0,"paper origin and check time survive save")
		check(stage.vent_ready==saved.world.vent_ready,"duct cooldown restored")
		p.global_position=gate.to_global(Vector2(0,13))
		gate.advance(1.6,p)
		check(gate.phase==gate.Phase.OPENING and not gate.verification_left,"resume and open after remaining time")
		exit_after_inspection()
	else:
		check(false,"load scene terms")
	unload_current_scene()
	await process_frame
	print("SCENE TERMS ",checks," checks ",errors," errors")
	quit(int(errors>0))
