extends "res://tools/verify_touch.gd"

const Alert := preload("res://factory/alert_rules.gd")
const Body := Alert.Body
const Binding := Body.Binding
const Kind := Binding.Kind
const Family := Binding.Family
const Upper := Body.Upper
const Slots := preload("res://factory/save_slots.gd")
const Chest := &"nipples"
const Outer := &"nipples_outer"
# 轻口塞：1 级口部件。捕获时的轻口塞抽取池就是这三种；普通口球与布团另算。
const LIGHT_GAGS := [Kind.BIT_GAG, Kind.CLOTH_GAG, Kind.X_GAG]

func _body(family: Binding.Family) -> Body:
	var body := Body.new()
	body.primary_family = family
	root.add_child(body)
	return body

func _check_worn(body: Body) -> void:
	var rope := body.binding_at(Upper.WRIST_SLOT)
	check(rope == null or (rope.kind == Kind.UPPER_ROPE and rope.upper_rope != null and rope.upper_rope == body.upper_rope), "no standalone wrist rope")
	if rope and body.is_worn(&"wrist"):
		check(body.binding_at(&"wrist").kind == Kind.HANDCUFFS, "only handcuffs share the wrist")
	for slot in body._worn:
		var item := body.binding_at(slot)
		check(item.kind != Kind.CHASTITY_BELT, "generation: whitebox belt is never randomly assigned")
		if item.kind in [Kind.BELT, Kind.FINE_BELT, Kind.ROPE, Kind.FINE_ROPE]:
			check(item.family == body.primary_family, "ordinary material at " + slot)
		if item.family == Family.ROPE:
			check(not item.has_lock and not item.trait_of("lockable") and item.lock_kind == &"", "no rope lock at " + slot)
		if body.primary_family == Family.ROPE:
			check(item.family != Family.LEATHER or item.trait_of("sleeve") or item.kind in [Kind.BLINDFOLD, Kind.SHOULDER_STRAP, Kind.REINFORCEMENT_BELT], "no leather special at " + slot)

func _check_uniform(body: Body, rules: Alert, start: bool) -> void:
	var sleeve := body.binding_at(&"armbinder")
	check((sleeve != null) == (rules.value >= 70), "uniform: sleeve threshold")
	if sleeve and sleeve.kind == Kind.JACKET:
		check(body.primary_family == Family.LEATHER and rules.value < 90 and body.jacket_upper(), "uniform: two-piece jacket")
	elif sleeve:
		check((sleeve.trait_of("sleeve") >= 2 if rules.value >= 90 else sleeve.kind == Kind.ARMBINDER), "uniform: sleeve grade")
		check(sleeve.reinforcements.size() == (2 if rules.value >= 90 else 0), "uniform: bands")
		for shoulder in Upper.SHOULDERS:
			check(body.binding_at(shoulder).kind == Kind.SHOULDER_STRAP, "uniform: outer strap")
	check(body.is_worn(Binding.SUIT_FRONT) == (rules.value == 100), "uniform: suit threshold")
	var crotch := body.binding_at(&"vagina_outer")
	var rope := body.primary_family == Family.ROPE
	check(crotch and crotch == body.binding_at(&"anus") and crotch.kind == (Kind.CROTCH_ROPE if rope else Kind.CROTCH_BELT), "uniform: shared piece follows material")
	check(crotch and crotch.level == [2,2,3,4][rules.tier] and crotch.has_lock == (not rope and rules.tier == 3), "uniform: grade and lock")
	var taped := Binding.TAPE_SLOTS.any(body.is_worn)
	check(not taped or rules.tier == 3, "uniform: no extra hand bindings below 70")
	for part in Binding.PALM_AND_FINGERS:
		check(body.is_worn(part) == (not taped and rules.tier == 3 and not body.wearing_jacket() and not body.wearing_prayer_sleeve()), "uniform: tape and individual pieces are alternatives")
	for part in Binding.PALM_AND_FINGERS + Binding.TAPE_SLOTS + [&"toes", &"wrist", &"ankle"]:
		var piece := body.binding_at(part)
		if not piece: continue
		if piece.family == Family.CUFF:
			check(piece.has_lock and piece.durability == 999.0, "uniform: metal uses original durability")
			if part == &"ankle": check(piece.kind == (Kind.SHORT_ANKLE_SHACKLES if rules.value < 70 else Kind.ANKLE_SHACKLES) or (rules.value < 100 and piece.kind == Kind.ANKLE_STOCKS), "uniform: ankle variant by alert")
		else:
			var ratio := rules.fit
			check(is_equal_approx(piece.remaining_ratio(Method.STRUGGLE), ratio) and piece.state() == (Binding.State.FITTED if rules.value < 40 else Binding.State.TIGHT), "uniform: alternative fit " + part)
	var low_start := start and rules.tier == 1
	if rules.tier < 2:
		check(body.is_worn(&"below_knee"), "uniform: early knee binding")
		check(body.is_worn(&"thigh_root") == low_start, "uniform: thigh added only on low start")
	var needs_set := body.primary_family == Family.ROPE and (low_start or rules.tier >= 2)
	var wrist := body.binding_at(&"wrist")
	var needs_chest := rules.tier >= 2 or (rules.tier == 1 and (start or body.primary_family == Family.LEATHER))
	check(body.is_worn(Outer) == needs_chest, "chest: low recapture requires a supporting front tie")
	if needs_set:
		check(not wrist or wrist.kind == Kind.HANDCUFFS, "uniform: only cuffs coexist with a wrist rope")
	else:
		if body.wearing_jacket() or body.wearing_prayer_sleeve():
			check(not wrist, "uniform: outer restraint replaces wrist piece")
		else:
			check(wrist and wrist.kind in [body.default_kind(&"wrist"),Kind.HANDCUFFS], "uniform: standalone wrist alternatives")
	check((body.upper_rope != null) == needs_set, "upper set by material, alert and custody")
	if needs_set and body.upper_rope:
		check(body.upper_rope.grade == rules.tier + 1, "upper set alert grade")
		if rules.value >= 70:
			var expected := Upper.Back.PRAYER if sleeve and sleeve.kind == Kind.PRAYER_BAG else Upper.Back.STRAIGHT
			check(body.upper_rope.back == expected, "uniform: rear matches sleeve")
		for point in Upper.slots_for(body.upper_rope.back, body.is_worn(&"armbinder")):
			var item := body.binding_at(point)
			check(item != null and item.upper_rope == body.upper_rope and is_equal_approx(item.durability, 108.0 * rules.fit), "uniform set piece " + point)

func _custody_variants(family: Binding.Family) -> void:
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	var legs := Body.THIGH_SITES + Alert.CALF_SITES
	var arms := [&"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm"]
	for band in 3:
		var variants := {}
		var mouths := {}
		var rings := {}
		var light := 0
		for sample in 192:
			rules.value = [[0,19],[20,39],[40,69]][band][sample % 2]
			var body := _body(family)
			rng.seed = sample
			var plan := rules.uniform_slots(body,rng,true)
			rng.seed = sample
			check(plan == rules.uniform_slots(body,rng,true),"custody: seeded fitting plan")
			if sample % 2:
				for point in plan: rules.fit_uniform_piece(body,point,rng,true)
			else:
				rng.seed = sample
				rules.apply_uniform(body,rng,true)
			var mouth := body.binding_at(&"mouth")
			mouths[mouth.kind] = true
			if mouth.kind in LIGHT_GAGS: light += 1
			check(body.is_worn(Binding.PLUG_CORE) == (mouth.trait_of("plug_socket") > 0),"custody: plug core belongs to plug only")
			if body.nipple_rings: rings[body.binding_at(Chest).kind] = true
			var fitted := legs.filter(body.is_worn)
			check(fitted.size() == (3 if band == 2 else 1),"custody: stable leg count")
			if band == 0: check(Alert.CALF_SITES.any(body.is_worn),"custody: calf only")
			if band == 2:
				check(body.is_worn(&"thigh_root") and not body.wears_garter() and Alert.CALF_SITES.any(body.is_worn),"custody: thigh anchor and calf")
				if family == Family.LEATHER:
					check(arms.slice(0,2).filter(body.is_worn).size() == 1 and arms.slice(2).filter(body.is_worn).size() == 1,"custody: one site per arm group")
					fitted.append_array(arms.filter(body.is_worn))
				else:
					check(body.upper_rope != null and plan.count(Upper.WRIST_SLOT) == 1 and body.is_worn(Outer),"custody: one supported upper set")
			variants[str(fitted)] = true
			var next := rules.uniform_slots(body,rng,true)
			check(fitted.all(next.has),"custody: refit existing sites before filling vacancies")
			body.free()
		var expected: int = [2,5,20 if family == Family.LEATHER else 5][band]
		check(variants.size() == expected,"custody: all limb layouts at tier %d" % band)
		var pool := [Kind.HARNESS_GAG,Kind.OPENER,Kind.MOUTH_PLUG] if band == 2 else LIGHT_GAGS + [Kind.BALL_GAG,Kind.CLOTH_WAD,Kind.HARNESS_BIT]
		check(mouths.size() == pool.size() and pool.all(mouths.keys().has),"custody: mouthpiece pool by alert")
		if band < 2: check((light > 96) == (band == 0),"custody: light items favored only below 20")
		var ring_pool: Array = [[],[Kind.TENSION_RING],[Kind.BELL_RING,Kind.VIBRATION_RING]][band]
		check(rings.size() == ring_pool.size() and ring_pool.all(rings.keys().has),"custody: ring pool by alert")
		print("CUSTODY ",family," tier ",band," layouts ",variants.size()," mouths ",mouths.size()," light ",light," rings ",rings.size())
	for points in [0,20,40,69,70,100]:
		rules.value = points
		var body := _body(family)
		for origin in [Kind.BALL_GAG, Kind.BIT_GAG]:
			for sample in (8 if points < 40 else 1):
				rng.seed = sample
				body.equip_binding(&"mouth",origin,false,true)
				rules.fit_uniform_piece(body,&"mouth",rng,true)
				var gag := body.binding_at(&"mouth")
				check(gag.has_lock,"custody: retain mouth lock for %d at %d seed %d" % [origin,points,sample])
				if origin == Kind.BALL_GAG:
					check(gag.kind not in LIGHT_GAGS,"custody: no downgrade of locked ball gag")
				if points >= 70:
					check(gag.kind == Kind.HARNESS_GAG and gag.dildo_gag,"custody: high alert preset")
		body.free()
		body = _body(family)
		if points >= 70:
			var top := {}
			for sample in 48:
				rules.fit_uniform_piece(body,&"mouth",rng,true)
				var drawn := body.binding_at(&"mouth")
				check(drawn != null and drawn.has_lock and drawn.dildo_gag == (drawn.kind == Kind.HARNESS_GAG), "custody: only the ball takes the deep variant")
				if not drawn: break
				top[drawn.kind] = drawn.level
				body.remove_binding(&"mouth")
			check(top == {Kind.HARNESS_GAG:3,Kind.HARNESS_PLUG:4,Kind.HARNESS_OPENER:4}, "custody: vacant mouth top pool")
		rules.order = {"repeat":1,"harness":1}
		rules.fit_uniform_piece(body,&"mouth",rng,true)
		check(body.binding_at(&"mouth").kind == Kind.HARNESS_GAG,"custody: mandatory harness precedes random mouthpieces")
		rules.order = {}
		body.free()

func _generation(family: Binding.Family) -> void:
	var rope := family == Family.ROPE
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 105
	for points in [0, 19, 20, 39, 40, 69, 70, 89, 90, 99, 100]:
		var body := _body(family)
		rules.value = points
		rules.apply_uniform(body, rng)
		_check_uniform(body, rules, true)
		check(body.binding_at(&"mouth").kind == (Kind.BALL_GAG if points < 40 else Kind.HARNESS_GAG),"opening: fixed mouthpiece")
		if points >= 40: check(body.binding_at(Chest).kind == Kind.VIBRATION_RING,"opening: fixed ring")
		_check_worn(body)
		var level := [2, 2, 3, 4][rules.tier] as int
		var ankle := body.binding_at(&"ankle")
		if ankle.family != Family.CUFF:
			check(ankle.family == family and ankle.level == level, "uniform: ankle material and grade")
		if points >= 70:
			check(body.is_worn(&"eyes") and body.is_worn(&"neck") and body.is_worn(&"mouth"), "head and neck unaffected")
			check(body.binding_at(&"nipples_outer").family == family and body.nipple_rings, "outer chest material")
		body.free()
		body = _body(family)
		var sites := rules.uniform_slots(body, rng)
		check(sites.count(Upper.WRIST_SLOT) == int(rope and points >= 40), "one set per custody")
		for point in sites:
			rules.fit_uniform_piece(body, point, rng)
		_check_uniform(body, rules, false)
		_check_worn(body)
		body.free()
		for drone in [false, true]:
			body = _body(family)
			# A late sleeve can use the 30th draw before the outer suit becomes eligible.
			var exhausted := false
			for i in 64:
				var supported := body.can_equip_chest_rope()
				var point := rules.add_random(body, rng, drone, true)
				if not point:
					exhausted = true
					break
				if rope and point in Binding.CHEST_SLOTS and not body.binding_at(point).trait_of("nipple_ring"):
					check(supported and body.binding_at(point).is_chest_rope, "chest: random rope follows the front tie")
			check(exhausted, "random: inspection exhausts its available fittings")
			check(body.is_worn(&"mouth") and body.is_worn(&"eyes") == (points >= 20), "random: head gear by alert in both families")
			check(body.is_worn(&"neck") == (not drone), "random: only inspection adds collar")
			check(body.is_worn(&"vagina_outer") == (points >= 20), "random: shared gear threshold")
			if Binding.has_separate_tape(body._worn):
				check(not Binding.PALM_AND_FINGERS.any(body.is_worn), "random: no hand pieces under separate tape")
			check(body.is_worn(&"armbinder") == (not drone and points >= 70), "inspection: sleeve threshold")
			check(body.is_worn(Binding.SUIT_FRONT) == (not drone and points == 100 and not body.wearing_stocks), "inspection: outer suit threshold")
			if rope: check(body.is_worn(body.chest_belt_slot()) == (points >= 40), "chest: random rope pool threshold")
			check(body.is_worn(&"ankle") and body.is_worn(&"toes"), "random candidates fill legs")
			check((body.upper_rope != null) == rope, "patrol or drone fills complete upper set")
			_check_worn(body)
			body.free()
	if rope:
		rules.value = 0
		for i in 32:
			var test := _body(family)
			test.equip_upper_rope(Upper.Front.JAPANESE, Upper.Back.STRAIGHT)
			var before := test._worn.size()
			rules.bind_trap(test,rng)
			check(test._worn.size() >= before + 2, "trap: missing an optional cuff still fits two vacant sites")
			test.free()
	var body := _body(family)
	rules.value = 39
	for i in 12: rules.bind_trap(body, rng)
	var arms := Body.LIMBS[0]
	if rope:
		check(body.upper_rope != null, "trap fits upper set")
		arms = Upper.slots_for(body.upper_back_method)
		arms = arms + (Binding.TAPE_HANDS if Binding.has_separate_tape(body._worn) else Binding.PALM_AND_FINGERS)
		if body.is_worn(&"wrist"): arms.append(&"wrist")
	var expected := arms + Body.LIMBS[1]
	var total := expected.size() + (2 if Binding.has_separate_tape(body._worn) else 0)
	check(body.restraint_total() == total and body._worn.size() == expected.size() and body._worn.has_all(expected), "binding traps fill and refit limbs")
	rules.value = 90
	var hand: StringName = Binding.TAPE_HANDS[0] if Binding.has_separate_tape(body._worn) else &"palm"
	var inner := body.binding_at(hand)
	rules.bind_trap(body, rng)
	check(body.is_worn(Binding.TAPE_OUTER) and body.binding_at(hand) == inner, "high-alert trap wraps occupied hands without replacing inner gear")
	rules.fit_trap_gear(body, &"nipples")
	rules.fit_trap_gear(body, &"vagina_outer")
	check(body.binding_at(&"vagina_outer").family == family and body.binding_at(&"nipples").family == family, "stimulus trap")
	rules.fit_trap_gear(body, &"footwear")
	var shoes := body.binding_at(&"footwear")
	check(shoes.family == Family.OTHER and shoes.has_lock and not body.is_worn(&"toes") and not body.is_worn(&"sole"), "heel trap unaffected")
	rules.fit_trap_gear(body, &"sole")
	check(body.binding_at(&"sole").family == family, "sole over heels")
	body.reinforce_all()
	_check_worn(body)
	var snapshot := body.inspection_snapshot()
	body.remove_binding(&"ankle")
	body.restore_missing(snapshot)
	check(body.binding_at(&"ankle").kind == snapshot[&"ankle"].kind, "inspection restores the same ankle roll")
	body.free()

func _tools() -> void:
	for pair in [[Kind.ROPE,Kind.BELT], [Kind.FINE_ROPE,Kind.FINE_BELT]]:
		for level in [2,3,4]:
			var rope := Binding.new(pair[0],level)
			var belt := Binding.new(pair[1],level)
			rope.has_lock = true
			check(not rope.has_lock and not rope.allows(Method.PICK) and not rope.allows(Method.KEY), "rope cannot be locked or picked")
			var initial := rope.max_durability
			var slip_initial := rope.slip_max_durability
			for item in [rope,belt]:
				item.apply_tool(Method.CUT, 0.1)
			check(is_equal_approx(initial - rope.max_durability, 2.0 * (initial - belt.max_durability)), "double cutting")
			check(rope.slip_max_durability == slip_initial and rope.slip_durability == slip_initial, "cut only affects struggle")
			for item in [rope,belt]:
				item.apply_tool(Method.OIL, 0.1)
			check(rope.slip_max_durability == belt.slip_max_durability and rope.oiled_slips == 3, "normal oil")
	var body := _body(Family.ROPE)
	body.equip_binding(&"ankle",Kind.LEATHER_ANKLE_CUFFS)
	check(not body.has_bindings(), "rope: leather ankle cuffs rejected")
	body.equip_binding(&"armbinder",Kind.REINFORCED_ARMBINDER)
	check(body.is_worn(&"armbinder") and body.is_worn(&"armbinder_upper_band"), "rope: shared sleeve")
	body.set_sample_worn(&"ankle",true,Kind.LEATHER_ANKLE_CUFFS)
	check(body.is_worn(&"ankle"), "whitebox manual sample")
	var snapshot := body.inspection_snapshot()
	body.set_sample_worn(&"armbinder",false)
	body.set_sample_worn(&"ankle",false)
	body.restore_missing(snapshot)
	check(body.is_worn(&"armbinder") and not body.is_worn(&"ankle"), "inspection reissues only shared gear")
	body.free()

func _cut_in_game(actor) -> void:
	var body: Body = actor.body
	for point in body._worn.keys():
		body.remove_binding(point)
	body.equip_binding(&"mid_thigh",Kind.ROPE,false,true)
	var item := body.binding_at(&"mid_thigh")
	check(not body.add_lock(&"mid_thigh") and not body.unlock(&"mid_thigh"), "lock actions blocked")
	var knife = preload("res://items/sharp_knife.tres").duplicate()
	var hand = actor.Inventory.Slot.LEFT_HAND
	check(actor.inventory.receive(knife, hand, actor.held_height(hand), actor.held_height(hand)), "hold knife")
	check(actor.escape.start(&"mid_thigh", Method.CUT, hand), "start held cut")
	actor.escape.advance(0.1)
	actor.escape.cancel()
	check(knife.uses_spent == 0 and item.durability == 108, "cancelled cut")
	for use in 2:
		check(actor.escape.start(&"mid_thigh", Method.CUT, hand), "restart cut")
		actor.escape.advance(20.0)
		check(knife.uses_spent == use+1, "spend one use")
		if use == 0: check(is_equal_approx(item.durability,21.6) and item.slip_durability == 54, "live rope cut")
	check(not body.has_bindings(), "second cut removes rope")

func _chest_queue() -> void:
	var rules := Alert.new()
	rules.value = 70
	var rng := RandomNumberGenerator.new()
	rng.seed = 219
	var body := _body(Family.ROPE)
	rules.fit_trap_gear(body,Chest,rng)
	check(not body.is_worn(Chest), "chest: trap cannot create an unsupported rope")
	var queue := rules.uniform_slots(body,rng)
	check(queue.find(Upper.WRIST_SLOT) >= 0 and queue.find(Upper.WRIST_SLOT) < queue.find(Outer), "chest: custody orders the set first")
	var pending := [Chest,Outer,Upper.WRIST_SLOT]
	rules.order_chest_rope(body,pending)
	check(pending == [Chest,Upper.WRIST_SLOT,Outer], "chest: correct pending order")
	body.equip_binding(Upper.CHEST_ANCHORS[0])
	for point in queue: rules.fit_uniform_piece(body,point,rng)
	check(body.nipple_rings and not body.is_worn(Outer), "chest: late front conflict preserves the inner ring")
	body.free()

func _chest_saves() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var body: Body = p.body
	body.primary_family = Family.ROPE
	body.equip_upper_rope(Upper.Front.BOX,Upper.Back.JAPANESE)
	for point in Upper.JAPANESE_BACK: body.take_off(point)
	body.equip_binding(Chest,Kind.TENSION_RING)
	body.equip_binding(Outer,Kind.ROPE)
	body.binding_at(Outer).set_fit(0.65)
	current_scene.get_node("PatrolEncounter")._remember_loadout()
	check(p.escape.start(Outer,Method.UNTIE), "chest: begin hand removal")
	p.escape.advance(0.2)
	var saved := State.capture(current_scene)
	check(Slots._can_restore(saved) and saved.has("action"), "chest: valid in-progress hand removal")
	var unsupported := saved.duplicate(true)
	unsupported.binding_revision += 1
	check(not Slots._can_restore(unsupported), "chest: unknown binding revision")
	unsupported.erase("binding_revision")
	check(not Slots._can_restore(unsupported), "chest: missing binding revision")
	var orphan := saved.duplicate(true)
	orphan.actor.wear.erase(Chest)
	orphan.actor.wear[Chest] = orphan.actor.wear[Outer]
	orphan.actor.wear.erase(Outer)
	orphan.action.slot = Chest
	check(Slots._can_restore(orphan), "chest: inner slot without ring")
	orphan.actor.wear.erase(Upper.CHEST_ANCHORS[1])
	check(not Slots._can_restore(orphan), "chest: missing inner-slot anchor")
	for change in [{"slip_durability":1.0},{"has_lock":true},{"oiled_slips":1},{"durability":0.0}]:
		var invalid := saved.duplicate(true)
		invalid.actor.wear[Outer].merge(change,true)
		check(not Slots._can_restore(invalid), "chest: reject impossible wear " + str(change))
	for point in Upper.CHEST_ANCHORS:
		var invalid := saved.duplicate(true)
		invalid.actor.wear.erase(point)
		check(not Slots._can_restore(invalid), "chest: missing live support " + point)
		invalid = saved.duplicate(true)
		invalid.shift.loadout.erase(point)
		check(not Slots._can_restore(invalid), "chest: missing inspection support " + point)
	for way in [Method.STRUGGLE,Method.SLIP,Method.OIL,Method.CUT]:
		var invalid := saved.duplicate(true)
		invalid.action.method = way
		check(not Slots._can_restore(invalid), "chest: reject retired action or missing tool")
	# Load the wrap before its anchors. A single refresh resolves the whole set.
	for point in Upper.CHEST_ANCHORS:
		var row = saved.actor.wear[point]
		saved.actor.wear.erase(point)
		saved.actor.wear[point] = row
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(saved))), "chest: reload reversed order")
	await scene_changed
	p = current_scene.player
	body = p.body
	check(p.escape.target == body.binding_at(Outer) and p.escape.progress == saved.action.progress and p.escape.target.is_chest_rope, "chest: hand removal resumed")
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	trial.inspector._physics_process(20.0)
	check(body.nipple_rings and not body.is_worn(Outer), "chest: finish restored action without removing ring")
	var bare := State.capture(current_scene)
	# Chest ropes have neither a struggle board nor slip tracks. Borrow a thigh rope's board.
	var source := &"mid_thigh"
	body.equip_binding(source,Kind.ROPE)
	trial.inspector._select(source)
	trial.inspector._act(Method.STRUGGLE)
	var board := State.capture(current_scene)
	if not board.has_all(["action","trial"]):
		check(false, "chest: board fixture")
		return
	var summary := board.duplicate(true)
	summary.erase("action")
	summary.trial.removed = summary.actor.wear[source]
	summary.actor.wear.erase(source)
	summary.trial.slot = Chest
	summary.trial.state.phase = State.Round.Phase.FINISHED
	check(not Slots._can_restore(summary), "chest: reject detached chest rope summary")
	board.actor.wear[Outer] = board.actor.wear[source]
	board.actor.wear.erase(source)
	board.action.slot = Outer
	board.trial.slot = Outer
	board.shift.loadout[Outer].slip_durability = 60.0
	board.shift.loadout[Outer].slip_max_durability = 60.0
	check(not Slots._can_restore(board), "chest: reject struggle board and slip tracks")
	# The guard remembers the full set, while the actor has lost the wrap and one support.
	bare.actor.wear.erase(Upper.CHEST_ANCHORS[1])
	bare.shift.loadout = saved.shift.loadout
	check(Slots._can_restore(bare) and Slots.load_run(self,bytes_to_var(var_to_bytes(bare))), "chest: load missing support")
	await scene_changed
	body = current_scene.player.body
	var patrol = current_scene.get_node("PatrolEncounter")
	check(not body.is_worn(Outer) and patrol._last_loadout[Outer].is_chest_rope, "chest: inspection snapshot is independent of worn gear")
	body.restore_missing(patrol._last_loadout)
	check(body.can_equip_chest_rope() and body.binding_at(Outer).is_chest_rope and Slots._can_restore(State.capture(current_scene)), "chest: inspection restores supports before wrap and resaves")
	unload_current_scene()
	await create_timer(0.3).timeout

func _inspection_saves() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var body: Body = current_scene.player.body
	var patrol = current_scene.get_node("PatrolEncounter")
	patrol.alert.value = 30
	body.primary_family = Family.LEATHER
	body.equip_binding(&"vagina_outer",Kind.CROTCH_BELT)
	body.equip_binding(Binding.TAPE_HANDS[0],Kind.TAPE_SEPARATE)
	patrol._remember_loadout()
	# The inspector saw three items. The decoy has only two, but covers more sites.
	for point in Binding.TAPE_HANDS:
		body.remove_binding(point)
	body.equip_binding(&"footwear",Kind.HIGH_HEELS)
	body.equip_binding(Binding.SUIT_FRONT,Kind.LATEX_SUIT)
	patrol._place_decoy()
	body.remove_binding(Binding.SUIT_FRONT)
	body.equip_binding(&"above_knee")
	body.equip_binding(&"below_knee")
	var data := State.capture(current_scene)
	check(data.shift.loadout.size() == 3 and data.shift.timers._last_count == 6, "inspection: belt and separate wraps cover six sites")
	check(data.shift.decoy.count == 15 and data.shift.decoy.locks.has_all([Binding.SUIT_FRONT,Binding.SUIT_BACK,&"footwear"]), "inspection: decoy retains zippers and shoes without extra coverage")
	for counts in [Vector2i(3,2),Vector2i(0,999)]:
		data.shift.timers._last_count = counts.x
		data.shift.decoy.count = counts.y
		if not Slots.load_run(self,bytes_to_var(var_to_bytes(data))):
			check(false, "inspection: reload independent snapshots")
			return
		await scene_changed
		body = current_scene.player.body
		patrol = current_scene.get_node("PatrolEncounter")
		check(patrol._last_count == 6 and patrol._decoy_count == 15 and body.restraint_total() == 4, "inspection: recompute legacy and stale counts from their own slots")
		data = State.capture(current_scene)
		check(data.shift.timers._last_count == 6 and data.shift.decoy.count == 15, "inspection: resave corrected totals")
	patrol._inspection_result(true)
	check(patrol.alert.value == 25 and body.restraint_total() == 4, "inspection: decoy passes by coverage without changing the actor")
	patrol._inspection_result()
	check(patrol.alert.value == 27 and body._worn.has_all(Binding.TAPE_HANDS) and patrol._last_count == body.restraint_total(), "inspection: equal item count with less coverage restores both wraps and updates baseline")
	unload_current_scene()
	await create_timer(0.3).timeout

func _ring_upgrade() -> void:
	var body := _body(Family.LEATHER)
	body.equip_binding(Chest, Kind.TENSION_RING)
	body.equip_binding(Outer, Kind.BELT, false, true)
	var passive := body.binding_at(Chest)
	var wrap := body.binding_at(Outer)
	var old := body.inspection_snapshot()
	body.nipple_rings = true
	var motor := body.motor
	check(motor != null and not body.active_gear.has(passive) and body.active_gear.has(wrap), "rings: upgrade removes passive effect")
	check(body.binding_at(Outer) == wrap and wrap.has_lock, "rings: preserve locked outer belt")
	body.equip_binding(Chest, Kind.TENSION_RING, false, false, false, false, 1.5)
	body.restore_missing(old)
	check(body.motor == motor and body._worn.size() == 2, "rings: neither custody nor inspection can downgrade")
	var upgraded := body.inspection_snapshot()
	body.nipple_rings = false
	body.equip_binding(Chest, Kind.TENSION_RING)
	body.restore_missing(upgraded)
	check(body.motor != null and body.binding_at(Outer) == wrap, "rings: inspection can upgrade")
	body.free()

func _bag_fittings() -> void:
	var rules := Alert.new()
	var bags := 0
	for i in 256:
		var body := _body(Family.ROPE)
		rules.opening(body,{"sleeve":2},i)
		if body.wearing_prayer_bag():
			bags += 1
			check(body.upper_back_method == Upper.Back.PRAYER and body.is_worn(Upper.WRIST_SLOT), "terms: bag replaces standalone wrist wrap")
		else:
			check(body.binding_at(&"armbinder").kind == Kind.REINFORCED_ARMBINDER, "terms: reinforced alternative")
		body.free()
	check(bags >= 96 and bags <= 160, "terms: actual bag rate at zero alert " + str(bags))
	var partial := _body(Family.ROPE)
	partial.equip_upper_rope(Upper.Front.BOX,Upper.Back.STRAIGHT,3)
	for point in Upper.BACK_SLOTS: partial.remove_binding(point)
	var front := partial.binding_at(&"mid_upper_arm")
	front.durability = 17
	var rng := RandomNumberGenerator.new()
	rng.seed = 103
	rules.value = 95
	for i in 32:
		rules.fit_uniform_piece(partial,&"armbinder",rng)
		if partial.wearing_prayer_bag(): break
		partial.remove_binding(&"armbinder")
	check(partial.wearing_prayer_bag() and partial.upper_back_method == Upper.Back.PRAYER and Upper.BACK_SLOTS.all(partial.is_worn), "bag: missing rear refitted")
	check(partial.binding_at(&"mid_upper_arm") == front and front.durability == 17, "bag: front wear retained")
	partial.free()

func _inspection_suit_only() -> void:
	var body := _body(Family.ROPE)
	body.equip_binding(Binding.SUIT_FRONT,Kind.LATEX_SUIT)
	var snapshot := body.inspection_snapshot()
	body.open_zipper(Binding.SUIT_FRONT)
	body.equip_upper_rope(Upper.Front.JAPANESE,Upper.Back.PRAYER)
	body.miracle_rank = 2
	body.restore_missing(snapshot)
	check(not body.is_worn(Binding.SUIT_FRONT) and body.upper_rope.back == Upper.Back.PRAYER, "inspection: blocked fitting preserves rear")
	body.miracle_rank = 0
	body.restore_missing(snapshot)
	check(body.is_worn(Binding.SUIT_FRONT) and not body.is_worn(&"armbinder") and body.upper_back_method == Upper.Back.STRAIGHT, "inspection: suit alone adjusts rear without adding a sleeve")
	body.free()

func _inspection_rear(rear: int, sleeve_kind: int) -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var body: Body = current_scene.player.body
	var patrol = current_scene.get_node("PatrolEncounter")
	patrol.rng.seed = 5
	body.primary_family = Family.ROPE
	var expected := Binding.sleeve_back(sleeve_kind)
	var context := "inspection %s -> %s: " % [Upper.BACK_LABELS[rear], Binding.Kind.keys()[sleeve_kind]]
	check(body.equip_upper_rope(Upper.Front.BOX,expected,3), context+"initial rope")
	body.equip_binding(&"armbinder",sleeve_kind)
	body.equip_binding(Binding.SUIT_FRONT,Kind.LATEX_SUIT)
	patrol._remember_loadout()
	check(body.is_worn(&"armbinder") and body.open_zipper(Binding.SUIT_FRONT), context+"open suit")
	check(body.remove_binding(&"armbinder") and body.remove_upper_rope(), context+"remove sleeve and ropes")
	check(body.equip_upper_rope(Upper.Front.BOX,rear,3), context+"change rear between visits")
	var front := body.binding_at(&"mid_upper_arm")
	var wrist := body.binding_at(Upper.WRIST_SLOT)
	patrol._inspection_result()
	var sleeve := body.binding_at(&"armbinder")
	check(sleeve != null and sleeve.kind == sleeve_kind and body.is_worn(Binding.SUIT_FRONT), context+"restore sleeve under suit")
	check(body.upper_back_method == expected and Upper.BACK_SLOTS.all(body.is_worn), context+"compatible rear")
	check(body.binding_at(&"mid_upper_arm") == front and body.binding_at(Upper.WRIST_SLOT) == wrist, context+"retain existing pieces")
	check(body._worn.has_all(Upper.INNER_SHOULDERS.values()) and body.binding_at(&"shoulder_left").kind == Kind.SHOULDER_STRAP, context+"separate inner ropes and outer straps")
	check(patrol._last_loadout.has(&"armbinder") and Slots._can_restore(State.capture(current_scene)), context+"save new inspection baseline")
	unload_current_scene()
	await process_frame

func _layered_custody(bag: bool) -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var body: Body = current_scene.player.body
	var patrol = current_scene.get_node("PatrolEncounter")
	body.primary_family = Family.ROPE
	body.equip_upper_rope(Upper.Front.JAPANESE, Upper.Back.PRAYER, 3)
	body.equip_binding(Chest, Kind.ROPE)
	body.equip_binding(&"armbinder")
	check(not body.is_worn(&"armbinder") and body.upper_rope.back == Upper.Back.PRAYER, "layers: incompatible rear blocks direct fitting")
	patrol.rng.seed = 5
	# Keep the outer suit fixture independent of the random ankle stocks, which block it.
	body.equip_binding(&"ankle", Kind.ANKLE_SHACKLES)
	patrol.alert.value = 70
	patrol.apply_custody()
	check(body.upper_rope.front == Upper.Front.JAPANESE and body.upper_rope.back == Upper.Back.STRAIGHT, "layers: custody retains front and changes rear")
	var inner: StringName = Upper.INNER_SHOULDERS[&"shoulder_left"]
	var rope := body.binding_at(inner)
	if not rope:
		check(false, "layers: shoulder rope missing")
		return
	rope.durability = 33.0
	if bag:
		body.equip_binding(&"armbinder", Kind.PRAYER_BAG)
		check(body.wearing_prayer_bag() and body.upper_rope.back == Upper.Back.PRAYER, "layers: bag replaces sleeve and changes rear")
	else:
		# Select both fixtures explicitly. Retained enchantments no longer consume a random draw.
		body.equip_binding(&"armbinder", Kind.REINFORCED_ARMBINDER)
		check(body.binding_at(&"armbinder").kind == Kind.REINFORCED_ARMBINDER, "layers: zippered sleeve fixture")
	for points in [90,100]:
		patrol.alert.value = points
		patrol.apply_custody()
		check(body.binding_at(inner) == rope and body.is_worn(Outer), "layers: sleeve upgrade keeps inner pieces")
		check(body.binding_at(&"armbinder").reinforcements.size() == 2, "layers: no duplicate reinforcement")
	var had_tape := body.is_worn(Binding.TAPE_OUTER)
	var data := State.capture(current_scene)
	var invalid := data.duplicate(true)
	check(body.wearing_prayer_bag() == bag, "layers: retain the issued reinforced variant")
	invalid.actor.upper_rope.y = Upper.Back.STRAIGHT if bag else Upper.Back.PRAYER
	check(not Slots._can_restore(invalid), "layers: reject incompatible rear under sleeve")
	invalid = data.duplicate(true)
	invalid.actor.wear.erase(&"armbinder")
	check(not Slots._can_restore(invalid), "layers: reject orphaned inner shoulder")
	if not Slots._can_restore(data) or not Slots.load_run(self,bytes_to_var(var_to_bytes(data))):
		check(false, "layers: load both worn and inspection sets")
		return
	await scene_changed
	body = current_scene.player.body
	var panel = current_scene.get_node("Overlay/Location").console.portrait
	var snapshot = current_scene.get_node("PatrolEncounter")._last_loadout
	check(body.is_worn(Binding.TAPE_OUTER) == had_tape and body.binding_at(&"vagina_outer").kind == Kind.CROTCH_ROPE and body.binding_at(&"vagina_outer") == body.binding_at(&"anus"), "layers: reload tape and single shared rope")
	check(body.binding_at(inner).durability == 33.0 and snapshot[inner].durability == 33.0, "layers: retained shoulder wear")
	check(panel.back_slot(body) == Binding.SUIT_FRONT and not body.unlock(&"armbinder"), "layers: suit covers sleeve")
	check(body.unlock(Binding.SUIT_FRONT) and body.open_zipper(Binding.SUIT_FRONT), "layers: open outer suit")
	check(panel.back_slot(body) == &"armbinder" and body.covered_by_armbinder(Upper.WRIST_SLOT), "layers: sleeve covers wrist rope")
	body.unlock(&"shoulder_left")
	body.take_off(&"shoulder_left")
	check(not body.is_worn(&"shoulder_right") and body.upper_slip_factor(body.binding_at(&"mid_upper_arm")) == 0.0, "layers: shoulder straps independent of cords")
	check(body.unlock(&"armbinder") and body.open_zipper(&"armbinder") != bag and body.is_worn(&"armbinder"), "layers: only standard sleeve has a zipper")
	body.unlock(&"armbinder_upper_band")
	body.take_off(&"armbinder_upper_band")
	if bag:
		check(body.can_unhook_bag() and body.take_off(&"armbinder"), "layers: bag still removable after save")
		check(body.upper_rope.back == Upper.Back.PRAYER, "layers: prayer retained after bag removal")
	check(panel.back_slot(body) == &"rope_upper" and body.is_worn(Outer) and not body.is_worn(inner), "layers: sleeve removal exposes set")
	check(body.binding_at(&"shoulder_left").durability == 33.0 and body.take_off(&"shoulder_left"), "layers: exposed cord remains usable")
	body.take_off(Outer)
	body.nipple_rings = false
	body.restore_missing(snapshot)
	check(body.motor and body.is_worn(Outer), "layers: inspection fits ring and chest rope before suit")
	check(body.is_worn(inner) and body.is_worn(Binding.SUIT_FRONT) and body.binding_at(&"armbinder").reinforcements.size() == 2, "layers: restore inspection snapshot")
	check(body.wearing_prayer_bag() == bag and body.binding_at(inner).durability == 33.0, "layers: inspection restores matching cover and shoulder wear")
	check(Slots._can_restore(State.capture(current_scene)), "layers: inspection result can be saved")
	unload_current_scene()
	await create_timer(0.3).timeout

func _custody_layers() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var patrol = current_scene.get_node("PatrolEncounter")
	var body: Body = current_scene.player.body
	body.primary_family = Family.ROPE
	body.equip_binding(&"sole")
	patrol._remember_loadout()
	body.remove_binding(&"sole")
	body.equip_binding(&"eyes")
	patrol._decoy_count = body.restraint_total()
	patrol._decoy_locks = body.inspection_locks()
	patrol.alert.value = 40
	check(patrol._last_count == patrol._decoy_count and not patrol._last_locks[&"sole"],"custody: equal counts with an unlocked sole rope")
	patrol._inspection_result(true)
	check(patrol.alert.value == 42 and not body.is_worn(&"sole"),"custody: missing layer on decoy detected without changing actor")
	body.remove_binding(&"eyes")
	body.equip_binding(&"mouth",Kind.HARNESS_GAG)
	body.equip_binding(Binding.MUZZLE)
	body.equip_binding(&"neck",Kind.BELL_COLLAR,false,true,true)
	var bell := body.binding_at(&"neck")
	var muzzle := body.binding_at(Binding.MUZZLE)
	var harness := body.binding_at(&"mouth")
	bell.charm_elapsed = 6.0
	patrol.rng.seed = 31
	patrol.alert.value = 76
	Body.Terms.install({"heels":1,"repeat":1})
	var rules: Alert = patrol._custody_rules()
	var slots := rules.uniform_slots(body,patrol.rng,true)
	check(slots.has(&"footwear") and slots.find(&"footwear") < slots.find(&"sole") and &"toes" not in slots,"custody: shoes before sole and no incompatible toes")
	for point in slots: rules.fit_uniform_piece(body,point,patrol.rng)
	patrol._record_custody()
	check(body.is_worn(&"footwear") and body.binding_at(&"footwear").has_lock and body.is_worn(&"sole") and not body.is_worn(&"toes"),"custody: outer sole rope survives standard reissue")
	check(patrol._last_loadout.has(&"sole") and patrol._last_loadout.has(Binding.MUZZLE),"custody: record completed layers")
	check(body.binding_at(&"mouth")==harness and body.binding_at(Binding.MUZZLE)==muzzle and harness.has_lock,"custody: preserve muzzle and its harness")
	check(body.binding_at(&"neck")==bell and bell.charm_elapsed==6.0,"custody: preserve bell collar and timer")
	current_scene._seize(false)
	patrol._inspection_result()
	check(patrol._passed_last_check,"custody: untouched equipment passes inspection")
	body.remove_binding(&"sole")
	patrol._inspection_result()
	check(not patrol._passed_last_check and body.is_worn(&"sole"),"custody: missing outer sole rope gets restored")
	Body.Terms.install()
	unload_current_scene()
	await process_frame

func run() -> void:
	await _custody_layers()
	_ring_upgrade()
	_bag_fittings()
	_inspection_suit_only()
	await _inspection_rear(Upper.Back.PRAYER, Kind.REINFORCED_ARMBINDER)
	await _inspection_rear(Upper.Back.JAPANESE, Kind.ARMBINDER)
	await _inspection_rear(Upper.Back.JAPANESE, Kind.PRAYER_BAG)
	await _layered_custody(false)
	await _layered_custody(true)
	_tools()
	_chest_queue()
	await _chest_saves()
	await _inspection_saves()
	for family in [Family.LEATHER,Family.ROPE]:
		_custody_variants(family)
		_generation(family)
		var stage = load(ProjectSettings.get_setting("application/run/play_scene")).instantiate()
		# Choose a seed before _enter_tree so the real new-run path selects the material.
		for candidate in 100:
			seed(candidate)
			if (randi() & 1) == int(family == Family.ROPE):
				seed(candidate)
				break
		root.add_child(stage)
		current_scene = stage
		var body: Body = stage.player.body
		check(body.primary_family == family, "new run material")
		var label := "绳索" if family == Family.ROPE else "皮革"
		await create_timer(0.5).timeout
		var history = stage.get_node("Overlay/Location").event_log
		check(history.list.is_visible_in_tree() and history.list.modulate.a > 0.9 and history._page().any(
			func(entry): return entry.words == "本局主要拘束具 · " + label), "visible run announcement")
		var traps = stage.traps
		var heel_site = next_plate(traps,traps.Kind.HEELS)
		check(heel_site != null, "heel outcome available on contact")
		if heel_site != null:
			var start: Vector2 = stage.player.global_position
			stage.player.global_position = Vector2(heel_site) * traps.GRID
			traps._physics_process(0.0)
			stage.player.global_position = start
			check(traps.spent.has(heel_site) and body.wearing_heels, "step on heel plate")
		_check_worn(body)
		var data := State.capture(stage)
		check(data.primary_family == family and Slots._can_restore(data), "save family")
		var bad := data.duplicate()
		bad.primary_family = Family.CUFF
		check(not Slots._can_restore(bad), "reject invalid family")
		if family == Family.LEATHER:
			data.erase("primary_family")
		if not Slots._can_restore(data) or not Slots.load_run(self, bytes_to_var(var_to_bytes(data))):
			check(false, "load run")
			quit(1)
			return
		await scene_changed
		body = current_scene.player.body
		check(body.primary_family == family and body.wearing_heels, "restore material and heels including legacy")
		_check_worn(body)
		if family == Family.ROPE:
			_cut_in_game(current_scene.player)
		current_scene.get_node("Overlay/Location/PauseMenu")._return_to_title()
		await scene_changed
		await create_timer(0.3).timeout
		unload_current_scene()
	print("ROPE RULES ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
