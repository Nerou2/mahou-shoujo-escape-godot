extends SceneTree

const Gate := preload("res://factory/alarm_gate.gd")
const Rule := Gate.Rules.Rule
const Status := Gate.Rules.Status
const Slots := preload("res://factory/save_slots.gd")
const Patrol := preload("res://factory/patrol.gd")
const Alert := preload("res://factory/alert_rules.gd")
var checks := 0
var failures := 0
var stage
var p: Gate.Actor
var e
var gate: Gate

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Alarm gate: " + label)

func bind_stage() -> void:
	stage = current_scene
	p = stage.player
	e = stage.get_node("PatrolEncounter")
	gate = stage.alarm_gates[stage._door_by_room["监控室"]]
	for enemy in e.enemies: enemy.set_physics_process(false)

func approach(side: float) -> void:
	var door := gate.door
	p.global_position = door.to_global(Vector2(2,side*24))
	p.force_update_transform()
	gate._physics_process(0.02)
	door.open_for_enemy(p)
	check(door.opened, "open physical access door")

func walk(direction: float, ticks: int) -> void:
	for i in ticks:
		p.move_and_collide(Vector2(0,direction).rotated(gate.global_rotation))
		gate._physics_process(1.0/60)

func test_rules() -> void:
	var r := gate.rules
	for id in Gate.Rules.LABELS.size():
		check(not gate.label(id).is_empty(), "label %d" % id)
		check(r.status(id,p,e,gate.door.access_code,true) in [Status.PASS,Status.FAIL], "settled %d" % id)
	var initial := r.conditions.duplicate()
	for i in 100:
		var old := r.conditions.duplicate()
		r.roll(i)
		check(not r.conditions.any(func(id): return id in old), "reroll replaces choices")
		var groups := {}
		for id in r.conditions:
			for j in Gate.Rules.GROUPS.size():
				if id in Gate.Rules.GROUPS[j]: groups[j] = true
		check(groups.size() == 3, "no conflicting groups")
	r.conditions.assign(initial)
	for row in [[0,1],[39,1],[40,2],[69,2],[70,2],[89,2],[90,3],[100,3]]:
		e.change_alert(row[0]-e.alert.value)
		check(gate.count == row[1] and gate.penalty == [3,6,10][row[1]-1] and initial == r.conditions, "live threshold %d" % row[0])
	r.sample(1.99,false)
	check(r.status(Rule.WAIT,p,e,&"",true) == Status.FAIL, "before dwell")
	r.sample(0.02,false)
	r.sample(0.2,true)
	check(r.status(Rule.WAIT,p,e,&"",true) == Status.PASS, "keep completed dwell while moving")
	check(r.status(Rule.CONTINUOUS,p,e,&"",true) == Status.FAIL, "stop in zone")
	check(r.status(Rule.FAST,p,e,&"",true) == Status.FAIL, "late crossing")
	r.reset_zone()
	check(r.status(Rule.QUIET,p,e,&"",true) == Status.PASS, "silent")
	var knife = preload("res://items/sharp_knife.tres").duplicate()
	p.inventory.pockets[0] = knife
	check(r.status(Rule.EMPTY,p,e,&"",true) == Status.PASS, "pockets excluded")
	p.inventory.pockets[0] = null
	p.inventory.thighs[0] = knife
	check(r.status(Rule.NO_BLADE,p,e,&"",true) == Status.FAIL, "thigh slot checked")
	p.inventory.thighs[0] = null
	p.inventory.thighs[1] = stage.Loot.Vaults.card("监控室",23)
	p.inventory._merge_stack(p.inventory.thighs[1],stage.Loot.access_card("监控室",gate.door.access_code))
	check(r.status(Rule.CARD,p,e,gate.door.access_code,true) == Status.PASS and r.status(Rule.CARD,p,e,&"other",true) == Status.FAIL, "room card identity")
	p.inventory.thighs[1] = null

func test_full_suits() -> void:
	const Binding := Gate.Actor.Body.Binding
	const Parts := [Rule.WRISTS,Rule.LEGS,Rule.ANKLES,Rule.UPPER_LOWER,Rule.MOUTH,Rule.HEELS]
	var outfits := {
		"bare": [func(): pass, 0],
		"blindfold": [func(): p.body.equip_binding(&"eyes"), 0],
		"type I": [func(): p.body.equip_binding(Binding.SUIT_FRONT,Binding.Kind.LATEX_SUIT), 4],
		"type II": [func(): p.body.fit_iron_suit(), 6],
	}
	for outfit in outfits:
		for slot in p.body._worn.keys():
			if p.body.is_worn(slot): p.body._remove_binding(slot)
		outfits[outfit][0].call()
		check(p.body._worn.is_empty() == (outfit == "bare"), "wear " + outfit)
		for i in Parts.size():
			check((gate.rules.status(Parts[i],p,e,gate.door.access_code,true) == Status.PASS) == (i < outfits[outfit][1]), "%s: %s" % [outfit,gate.label(Parts[i])])

func test_crossing() -> void:
	var r := gate.rules
	r.conditions.assign([Rule.JUMP,Rule.HANDS,Rule.NO_CUFFS])
	p.apply_fitted_posture(p.Posture.STANDING,p.global_position)
	approach(1)
	walk(-1,22)
	check(gate.cooldown == 0 and gate._side == 1, "approach is not a crossing")
	p.step.begin(Vector2.UP,20,0.25,0.6,1.0,false)
	for i in 30:
		if not p.step.active: break
		p._advance_step(1.0/60)
		gate._physics_process(1.0/60)
	check(not p.step.active, "land before walking back")
	check(gate._side == -1 and gate._success > 0 and gate.cooldown == 0, "real airborne crossing")
	walk(1,25)
	check(gate._side == 1 and gate.cooldown > 29.0 and e.alert.value == 3, "return on foot alarms once")
	walk(-1,24)
	check(e.alert.value == 3, "cooldown allows passage")
	gate._physics_process(30.0)
	r.conditions.assign([Rule.HANDS,Rule.QUIET,Rule.NO_CUFFS])
	var boxes: Array = e.units.filter(func(u): return u.kind == Patrol.Kind.BOX)
	var close: Patrol = boxes[0]
	var far: Patrol = boxes[1]
	var engaged: Patrol = boxes[2]
	approach(1)
	close.global_position = gate.to_global(Vector2(0,95))
	far.global_position = gate.to_global(Vector2(0,420))
	engaged.global_position = gate.to_global(Vector2(22,97))
	close.mode = Patrol.Mode.PATROL
	far.mode = Patrol.Mode.PATROL
	engaged.mode = Patrol.Mode.CHASE
	p.invisible_left = 10
	walk(-1,26)
	check(e.alert.value == 6 and gate.cooldown > 29 and gate.failed_check == "禁止隐身", "invisible always alarms")
	check(close.mode == Patrol.Mode.INVESTIGATE and close.sound_origin == gate.global_position, "radio across doorway")
	check(far.mode == Patrol.Mode.PATROL and engaged.mode == Patrol.Mode.CHASE, "far patrol and chase unchanged")
	p.invisible_left = 0
	gate._physics_process(31.0)
	approach(-1)
	walk(1,14)
	p.noise_made.emit(p.NoiseCue.HEELS,p.global_position)
	check(r.noisy and r.status(Rule.QUIET,p,e,&"",true) == Status.FAIL, "noise inside gate")
	r.conditions.assign([Rule.BACK,Rule.HANDS,Rule.LOW_MANA])
	p.marker.global_rotation = gate.global_rotation
	walk(1,22)
	check(gate._side == 1 and gate.cooldown == 0.0 and gate._success > 0.0, "backwards passage")
	e.change_alert(39-e.alert.value)
	approach(1)
	walk(-1,29)
	check(e.alert.value == 42 and gate.count == 2, "penalty sampled before crossing threshold")
	check(gate.screen.visible and gate.screen._cooling, "cooldown UI")

func test_details() -> void:
	var hud = stage.get_node("Overlay/Location")
	var detail = hud.detail_window
	gate.screen.pressed.emit()
	check(detail.visible and detail.description.visible and paused, "open checklist details")
	check(detail.description.text=="通行要求\n· 倒退通过\n· 双手空置", "instructions during cooldown")
	check(detail.exhibit.model.name == &"AlarmGate","inspection model")
	detail.close()
	check(not paused, "close details")
	for subject in [gate.door.front,gate.door.back,gate.door]:
		hud.detail_window.show_facility(stage.describe_fixture(subject,false),false,hud.findings_lens,null)
		check(detail.visible and detail.description.text.ends_with(gate.summary()) and not "隐身" in detail.description.text and not "警戒" in detail.description.text,"door and both reader details")
		detail.close()
	check(not stage.describe_fixture(stage.exit_gate)[1].contains("安检"),"exit unchanged")

func test_redraw() -> void:
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	p.global_position = gate.to_global(Vector2(2,24))
	gate.rules.conditions.assign([Rule.WAIT,Rule.HIGH_MANA,Rule.HANDS])
	gate._physics_process(0.01)
	await process_frame
	var draws := [0,0]
	gate.screen.draw.connect(func(): draws[0] += 1)
	gate.draw.connect(func(): draws[1] += 1)
	gate._physics_process(0.01)
	await process_frame
	check(gate.screen.visible and draws == [0,1], "idle checklist retains drawing while scanner pulses")
	p.invisible_left = 1.0
	gate._physics_process(0.01)
	await process_frame
	check(draws[0] == 0, "cloak does not add unrelated requirements")
	p.global_position = gate.to_global(Vector2(2,10))
	gate._physics_process(0.01)
	gate._physics_process(0.1)
	await process_frame
	check(draws[0] == 1, "wait progress refreshes the checklist")
	gate.cooldown = 24.1
	gate._physics_process(0.01)
	await process_frame
	var previous: Array = draws.duplicate()
	gate._physics_process(0.01)
	await process_frame
	check(draws == [previous[0]+1,previous[1]], "only countdown changes between lamps")
	gate._physics_process(0.2)
	await process_frame
	check(draws[1] == previous[1]+1, "next cooldown lamp redraws the posts")
	gate._physics_process(25.0)
	await process_frame
	check(draws[0] == previous[0]+3 and draws[1] == previous[1]+2, "cooldown ends with checklist and scanner restored")

func run() -> void:
	Alert.initial = 0
	var scene = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	seed(31416)
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	bind_stage()
	check(stage.alarm_gates.size() == 2 and not stage.alarm_gates.has(stage.exit_gate), "only vault rooms")
	for door in stage.alarm_gates:
		check(door.get_meta(&"room") in stage.Vaults.ROOMS and door == stage.alarm_gates[door].door, "fixed room anchor")
	test_crossing()
	test_details()
	var at := gate.global_position
	var before := gate.rules.conditions.duplicate()
	var saved = stage.RunState.capture(stage)
	if Slots.load_run(self,bytes_to_var(var_to_bytes(saved))):
		await scene_changed
		await physics_frame
		bind_stage()
		check(gate.rules.conditions == before and gate.cooldown > 28 and gate.global_position == at, "resume after alarm")
	else: check(false, "reload")
	stage.reset_after_custody()
	check(gate.global_position == at and gate.cooldown == 0 and gate.rules.conditions[0] not in before, "new requirements, same door")
	e.change_alert(-100)
	test_rules()
	test_full_suits()
	saved.world.erase("gates")
	if Slots.load_run(self,saved):
		await scene_changed
		await physics_frame
		bind_stage()
		check(gate.rules.conditions.size() == 3 and gate.cooldown == 0, "legacy gates initialized")
		await test_redraw()
	else: check(false, "legacy load")
	unload_current_scene()
	# Fixed FPS advances game time faster than the audio mixer releases voices.
	await process_frame
	OS.delay_msec(150)
	await process_frame
	print("GATES ",checks," checks ",failures," failures")
	quit(int(failures>0))
