extends "res://tools/k9/k9_suite.gd"

const Rules = preload("res://factory/alert_rules.gd")
const D = Rules.K9
const Gear = D.Gear
const Terms = D.Terms
const B = D.B
const A = D.A
const C = D.C
const Body = Rules.Body
const F = D.FRONT
const H = D.HIND
const Preview = preload("res://factory/opening_preview.gd")
const State = preload("res://factory/run_state.gd")
const Slots = preload("res://factory/save_slots.gd")
const Codec = preload("res://mods/k9/save_codec.gd")
var rules := Rules.new()
var rng := RandomNumberGenerator.new()

func _init():
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	rng.seed = 721
	run.call_deferred()

func signature(body: Body) -> Dictionary:
	var data := {}
	for slot in body._worn:
		var x := body.binding_at(slot)
		data[slot] = [x.kind,x.level,x.k9_spec,x.has_lock,x.dildo_gag,x.egg_site,x.durability]
		if x.motor: data[slot].append([x.motor.mode,x.motor.tier,x.motor.offset])
	return data

func opening_matrix():
	Terms.install({"weak":2},{"test":7})
	var specials := 0
	for mode in [0,1,2,3]:
		var selection := {} if not mode else {"k9_mode":mode}
		for alert in [0,10,40,49,50,69,70,99,100]:
			rules.value = alert
			for seed_value in [700,701]:
				var body := Body.new()
				body.primary_family = B.Family.ROPE if seed_value & 1 else B.Family.LEATHER
				rules.opening(body,selection,seed_value)
				assert(Terms.active == {"weak":2} and Terms.counters == {"test":7})
				if mode < 2:
					assert(not A.present(body))
					assert(body.is_worn(B.SUIT_FRONT) == (alert == 100))
				else:
					for slot in [F,H]:
						var item := body.binding_at(slot)
						assert(item.k9_spec == (C.LIGHT if alert < 70 else C.STANDARD))
						assert(not item.has_lock and item.family == B.Family.LEATHER)
					var gag := body.binding_at(&"mouth")
					assert(gag.kind == B.Kind.HARNESS_GAG and not gag.has_lock)
					assert(mode == 3 or not gag.dildo_gag)
					assert(not body.is_worn(B.SUIT_FRONT) and body.binding_at(&"egg_1").kind == B.Kind.K9_TAIL)
				body.free()
	for seed_value in 256:
		var body := Body.new()
		rules.value = seed_value % 101
		rules.opening(body,{"k9_mode":3},seed_value)
		if body.binding_at(&"mouth").dildo_gag: specials += 1
		body.free()
	assert(specials > 100 and specials < 156)
	print("K9 OPENING PASS 72")
	print("Special harness sample ",specials,"/256")

func pool():
	Terms.install({"k9_mode":2})
	var body := Body.new()
	rules.value = 10
	rules.opening(body,Terms.active,39)
	body.remove_binding(F)
	assert(rules.add_random(body,rng,false) == F and A.front(body))
	body.remove_binding(H)
	assert(rules.add_random(body,rng,true) == H and A.hind(body))
	body.remove_binding(F)
	body.remove_binding(H)
	assert(A.present(body) and not D.eligible(body,49))
	assert(D.fit(body,rules,rng) == &"" and not D.has_paw(body))
	assert(D.eligible(body,50))
	rules.value = 50
	assert(D.fit(body,rules,rng) == F and not A.hind(body))
	rules.value = 70
	assert(rules.add_random(body,rng,false) == H)
	assert(body.binding_at(F).k9_spec == C.LIGHT and body.binding_at(H).k9_spec == C.STANDARD)
	body.free()
	for alert in [10,49,50,99,100]:
		rules.value = alert
		var hits := 0
		for i in 240:
			body = Body.new()
			body.primary_family = B.Family.ROPE if i % 2 else B.Family.LEATHER
			var result := rules.add_random(body,rng,false,false,3 if i % 3 else 0)
			if D.has_paw(body):
				assert(result == F and A.hind(body))
				hits += 1
			body.free()
		assert((hits > 0) == (alert in [50,99]))
		print("Alert ",alert," hits ",hits)
	for mask in 512:
		body = Body.new()
		var sites := D.ARMS + A.LEGS
		for i in sites.size():
			if mask & (1 << i): body._worn[sites[i]] = B.new(B.Kind.BELT)
		assert(D.eligible(body,50) == ((mask & 15) == 0 or (mask & 496) == 0 or mask == 511))
		body.free()
	for alert in [49,50]:
		rules.value = alert
		var trap_hits := 0
		for i in 80:
			body = Body.new()
			rules.bind_trap(body,rng)
			if A.front(body): trap_hits += 1
			body.free()
		assert((trap_hits > 0) == (alert == 50))
	body = Body.new()
	body.primary_family = B.Family.ROPE
	assert(body.equip_upper_rope(B.Upper.Front.BOX,B.Upper.Back.PRAYER))
	body.equip_binding(F,B.Kind.PRAYER_BAG)
	assert(body.wearing_prayer_bag())
	body.equip_binding(&"neck")
	var collar := body.binding_at(&"neck")
	assert(D.fit(body,rules,rng) == F)
	assert(not body.upper_rope and A.hind(body) and body.binding_at(&"neck") == collar)
	assert(not body.is_worn(B.JACKET_UPPER) and not body.is_worn(B.Upper.SHOULDERS[0]))
	body.free()
	print("K9 POOL PASS 512")

func custody():
	for mode in [1,2,3]:
		Terms.install({"k9_mode":mode})
		for iron in [false,true]:
			for family in [B.Family.LEATHER,B.Family.ROPE]:
				var body := Body.new()
				body.primary_family = family
				assert(Gear.add_paw(body,C.FRONT,10,false,true) and Gear.add_paw(body,C.HIND,70))
				assert(Gear.add_tail(body,1) == &"egg_1")
				assert(body.equip_egg(&"vagina_inner",2) == &"egg_2")
				var keep := body.binding_at(&"egg_2")
				body.equip_binding(&"neck",B.Kind.BELL_COLLAR)
				body.binding_at(&"neck").charm = B.Charm.GUARD
				rules.value = 99
				rules.change(1)
				var queue := D.custody_slots(body,rules,rng,iron)
				for point in queue: rules.fit_uniform_piece(body,point,rng)
				assert(body.binding_at(&"egg_2") == keep)
				assert(body.binding_at(&"neck").kind == B.Kind.SHOCK_COLLAR and body.binding_at(&"neck").has_lock)
				if iron and mode == 3:
					assert(not body.is_worn(B.SUIT_FRONT))
					assert(body.binding_at(F).k9_spec == C.PLUS and body.binding_at(H).k9_spec == C.PLUS)
					assert(body.binding_at(F).has_lock)
				else:
					assert(not A.present(body))
					assert(body.binding_at(B.SUIT_FRONT).kind == (B.Kind.LATEX_SUIT_II if iron else B.Kind.LATEX_SUIT))
				body.free()
	Terms.install({"k9_mode":3})
	for alert in [49,50,99]:
		rules.value = alert
		var body := Body.new()
		for point in D.custody_slots(body,rules,rng,false): rules.fit_uniform_piece(body,point,rng)
		assert(A.front(body) == (alert >= 50) and A.hind(body) == (alert >= 50))
		if alert >= 50: assert(body.binding_at(F).k9_spec != C.PLUS)
		body.free()
	print("K9 CUSTODY PASS")

func live_iron(patrol, actor):
	var body = actor.body
	var boss = patrol._create_unit(patrol.Patrol.Kind.BOX,true)
	boss.cycle = 1
	boss.upgrade = 4
	patrol.alert.value = 49
	body.remove_binding(H)
	boss._cycle()
	assert(A.hind(body) and body.binding_at(H).k9_spec == C.LIGHT)
	assert(body.binding_at(H).durability == body.binding_at(H).initial_for(B.Method.STRUGGLE))
	body.remove_binding(F)
	boss._cycle()
	assert(A.front(body))
	print("K9 IRON PASS")

func run():
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	opening_matrix()
	pool()
	custody()
	Terms.install()
	var preview := Preview.new()
	root.add_child(preview)
	var scene := load("res://factory.tscn") as PackedScene
	for sample in [[2,10,700],[3,100,701],[3,49,1234]]:
		var selected := {"k9_mode":sample[0],"tough":1}
		if sample[1] < 70: selected.padlocks = 3
		rules.value = sample[1]
		preview.present(rules,selected,sample[2])
		var expected := signature(preview.model)
		assert(not preview.model.binding_at(F).has_lock and not preview.model.binding_at(&"mouth").has_lock)
		set_meta(Terms.PENDING,selected)
		set_meta(Terms.DRAFT_SEED,sample[2])
		Rules.initial = sample[1]
		var stage = scene.instantiate()
		root.add_child(stage)
		current_scene = stage
		await process_frame
		var body: Body = stage.player.body
		var patrol = stage.get_node("PatrolEncounter")
		assert(stage.run_seed == sample[2] and patrol.alert.value == sample[1])
		assert(signature(body) == expected)
		assert(patrol._last_loadout[F].k9_spec == body.binding_at(F).k9_spec)
		var save := State.capture(stage)
		assert(Codec.decode(save) and Slots._can_restore(save))
		if sample[1] == 49: live_iron(patrol,stage.player)
		if sample[1] == 10:
			for slot in body._worn.keys(): body.remove_binding(slot)
			assert(not D.eligible(body,patrol.alert.value))
			patrol.alert.value = 49
			assert(not D.eligible(body,patrol.alert.value))
			patrol.alert.change(1)
			assert(D.eligible(body,patrol.alert.value))
		stage.queue_free()
		await process_frame
		Terms.install()
	preview.queue_free()
	await process_frame
	print("K9 PREVIEW PASS 3")
	await finish_suite()
