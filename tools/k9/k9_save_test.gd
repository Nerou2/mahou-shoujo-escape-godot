extends "res://tools/k9/k9_suite.gd"
const B = preload("res://player/restraint.gd")
const Gear = preload("res://mods/k9/equipment.gd")
const C = Gear.C
const Codec = preload("res://mods/k9/save_codec.gd")
const Terms = Gear.Terms
const State = preload("res://factory/run_state.gd")
const Slots = preload("res://factory/save_slots.gd")
const Body = preload("res://player/body_parts.gd")
const Alert = preload("res://factory/alert_rules.gd")

func _init():
	print("SAVE ROOT ", OS.get_user_data_dir())
	assert(OS.get_user_data_dir().contains("test-k9-gear"))
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	run.call_deferred()

func run():
	assert(B.Kind.CLOTH_GAG == 30 and B.Kind.CHASTITY_BELT == 31 and B.Kind.WAND == 32 and B.Kind.PRAYER_BAG == 49)
	assert(B.Kind.values().all(func(kind): return not B.Traits.row(kind).is_empty()))
	var probe := Body.new()
	probe._refresh_equipment()
	probe.primary_family = B.Family.ROPE
	assert(not Gear.add_paw(probe,C.FRONT,99,true))
	assert(Gear.add_tail(probe,3) == &"")
	for mode in [1,2,3]:
		Terms.install({Gear.K.KEY: mode})
		for iron in [true,false]:
			for alert in [50,69,70,100]:
				var plus: bool = iron and mode == 3
				var weak: bool = not plus and alert < 70
				for id in [C.FRONT,C.HIND]:
					var slot := &"armbinder" if id == C.FRONT else &"thigh_root"
					assert(Gear.add_paw(probe,id,alert,iron,true))
					var paw := probe.binding_at(slot)
					var base := (450 if id == C.FRONT else 400) if plus else ((300 if id == C.FRONT else 250) if weak else 350)
					assert(paw.level == (5 if plus else (3 if weak else 4)))
					assert(paw.has_lock and paw.family == B.Family.LEATHER)
					assert(paw.durability == base*2 and paw.slip_durability == base)
					assert(not Gear.add_paw(probe,id,alert))
					probe._remove_binding(slot)
	Terms.install({"k9_mode":3,"tough":1})
	assert(Gear.add_paw(probe,C.FRONT,70))
	assert(probe.binding_at(&"armbinder").durability == 840)
	Terms.install({})
	probe.free()
	print("K9 GEAR PASS")
	var packed := load("res://factory.tscn") as PackedScene
	Alert.initial = 50
	if "--reload" in OS.get_cmdline_user_args():
		var saved := Slots.read(22)
		assert(saved.has("data"))
		set_meta(Slots.PENDING,saved.data)
		var stage = packed.instantiate()
		root.add_child(stage)
		current_scene = stage
		await process_frame
		var actor = stage.player
		assert(actor.body.binding_at(&"armbinder").k9_spec == C.PLUS)
		assert(actor.body.binding_at(&"thigh_root").k9_spec == C.LIGHT)
		assert(actor.body.binding_at(&"armbinder").durability == 843)
		assert(actor.body.binding_at(&"armbinder").has_lock)
		assert(actor.body.binding_at(&"egg_3").kind == B.Kind.K9_TAIL)
		assert(actor.body.binding_at(&"egg_3").motor.charge == 7)
		# A stale acknowledgment is read intact, then retired without the three locks.
		assert(saved.data.k9.ack and not actor.get_meta(&"k9_ack") and actor.get_meta(&"k9_prone"))
		assert(actor.posture == actor.Posture.SUPINE and actor.movement_speed(false,12.0) == 0.0)
		assert(actor.body.is_worn(&"toes") and not actor.body.can_cast_with_toes)
		actor.set_posture(actor.Posture.SUPINE)
		assert(not actor.k9_prone and is_equal_approx(actor.movement_speed(false,12.0),2.0))
		assert(stage.get_node("PatrolEncounter")._last_loadout[&"armbinder"].k9_spec == C.PLUS)
		assert(Terms.rank("k9_mode")==3)
		var patrol = stage.get_node("PatrolEncounter")
		actor.body._remove_binding(&"armbinder")
		actor.body._remove_binding(&"thigh_root")
		var before = patrol.alert.value
		patrol._inspection_result()
		assert(patrol.alert.value < before)
		assert(not actor.body.is_worn(&"armbinder") and not actor.body.is_worn(&"thigh_root"))
		assert(actor.body.binding_at(&"egg_3").kind == B.Kind.K9_TAIL)
		print("K9 RELOAD PASS")
		stage.queue_free()
		await process_frame
		await finish_suite()
		return
	set_meta(Terms.PENDING, {"k9_mode":3})
	set_meta(Terms.DRAFT_SEED, 701)
	var stage = packed.instantiate()
	root.add_child(stage)
	current_scene = stage
	await process_frame
	var actor = stage.player
	var body = actor.body
	var patrol = stage.get_node("PatrolEncounter")
	assert(Terms.rank("k9_mode")==3)
	for slot in body._worn.keys(): body._remove_binding(slot)
	body.equip_binding(&"toes")
	assert(body.is_worn(&"toes"))
	assert(Gear.add_paw(body,C.FRONT,99,true,true))
	assert(Gear.add_paw(body,C.HIND,50,false,false))
	body.binding_at(&"armbinder").receive_escape_damage(57.0,B.Method.STRUGGLE,true)
	assert(body.equip_egg(&"vagina_inner",2) != &"")
	assert(body.equip_egg(&"vagina_inner",2) != &"")
	assert(Gear.add_tail(body,3)==&"egg_3")
	assert(Gear.add_tail(body,3)==&"")
	body.binding_at(&"egg_3").motor.charge=7
	actor.set_meta(&"k9_ack",true)
	actor.k9_lie_down()
	assert(actor.k9_prone)
	patrol._remember_loadout()
	var data := State.capture(stage)
	print("captured ",data.actor.wear.keys())
	var simulated := data.duplicate(true)
	simulated.trial = {"slot": &"thigh_root", "removed":data.actor.wear[&"thigh_root"].duplicate(true)}
	simulated.trial.removed.kind = 31
	simulated.shift.loadout[&"egg_3"].kind = 32
	simulated.actor.wear[&"armbinder"].kind = 30
	simulated.actor.wear[&"mouth"] = {"kind":30, "foreign":"untouched"}
	assert(Codec.decode(simulated))
	assert(simulated.trial.removed.kind == B.Kind.K9_HIND)
	assert(simulated.shift.loadout[&"egg_3"].kind == B.Kind.K9_TAIL)
	assert(simulated.actor.wear[&"armbinder"].kind == B.Kind.K9_FRONT)
	assert(simulated.actor.wear[&"mouth"].kind == 30 and simulated.actor.wear[&"mouth"].foreign=="untouched")
	for point in [&"wrist", &"armbinder_wrist_band", &"mid_thigh"]:
		var conflict := data.duplicate(true)
		conflict.actor.wear[point] = {"kind": B.Kind.BELT}
		assert(not Codec.decode(conflict))
	for key in ["k9_id","k9_spec"]:
		var bad := data.duplicate(true)
		bad.actor.wear[&"armbinder"][key] = "unknown"
		assert(not Codec.decode(bad))
	var future := data.duplicate(true)
	future.k9.version = 2
	assert(not Codec.decode(future))
	assert(Codec.decode(data))
	assert(Slots.write(22,data))
	var remapped := data.duplicate(true)
	remapped.actor.wear[&"armbinder"].kind = 30
	remapped.shift.loadout[&"armbinder"].kind = 900
	assert(Slots.write(22,remapped))
	var plain := data.duplicate(true)
	plain.terms = {}
	plain.erase("k9")
	plain.actor.wear = {}
	plain.shift.loadout = {}
	assert(Slots.write(21,plain))
	assert(not Slots.read(21).data.has("k9"))
	var corrupt := data.duplicate(true)
	corrupt.actor.wear[&"armbinder"].k9_spec = "missing"
	var before := FileAccess.get_sha256(Slots.path(22))
	assert(not Slots.write(22,corrupt))
	corrupt = data.duplicate(true)
	corrupt.actor.wear[&"mid_calf"] = {"kind": B.Kind.BELT}
	assert(not Slots.write(22,corrupt))
	assert(FileAccess.get_sha256(Slots.path(22)) == before)
	print("K9 DISK PASS")
	stage.queue_free()
	await process_frame
	await finish_suite()
