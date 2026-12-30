extends "res://tools/verify_rope_qte.gd"

const Alert := preload("res://factory/alert_rules.gd")
const Loot := preload("res://factory_loot.gd")
const Kind := Binding.Kind
const Left := Binding.TAPE_HANDS[0]
const Right := Binding.TAPE_HANDS[1]
const Outer := Binding.TAPE_OUTER
const Hand := Slots.Inventory.Slot.LEFT_HAND
const Other := Slots.Inventory.Slot.RIGHT_HAND
const Pull := Method.STRUGGLE

func _pool() -> void:
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1215
	var body := Alert.Body.new()
	root.add_child(body)
	for point in Alert.Body.LIMBS[0] + Alert.Body.LIMBS[1] + [&"mouth", &"neck", &"eyes", &"vagina_outer", &"nipples"]:
		if point not in Binding.PALM_AND_FINGERS: body.equip_binding(point)
	# Isolate the target site from equipment draws.
	body.equip_binding(&"nipples",Kind.VIBRATION_RING)
	for i in Alert.Binding.EGG_SLOTS.size(): body.equip_egg(&"anus_inner")
	for points in [39, 40, 69, 70, 90]:
		rules.value = points
		var expected := []
		if points >= 40: expected.append(Left)
		if points >= 70: expected.append(Outer)
		for drone in [false, true]:
			var seen := {}
			var valid := true
			for i in 512:
				var site := rules.add_random(body, rng, drone, true)
				if site in Binding.TAPE_SLOTS:
					seen[site] = true
					var slots := Binding.TAPE_HANDS if site == Left else [Outer]
					if not body._worn.has_all(slots):
						valid = false
						break
					for slot in slots:
						var item := body.binding_at(slot)
						if item.level != 2 or item.has_lock or item.initial_for(Pull) != 58.0 or not is_equal_approx(item.remaining_ratio(Pull),rules.fit): valid = false
						body._remove_binding(slot)
				elif site != &"":
					body._remove_binding(site)
					if site == Binding.JACKET_WRIST and body.jacket_upper():
						body._remove_binding(Binding.JACKET_UPPER)
			check(valid and seen.has_all(expected) and seen.size() == expected.size(),
					"tape: one draw per form at alert %d, drone %s" % [points, drone])
	body.free()

func _ground_count(item) -> int:
	return current_scene.get_node("GroundItems").get_children().filter(func(drop): return drop.item == item).size()

func _tape_methods(slot: StringName) -> void:
	var p = current_scene.player
	var item: Binding = p.body.binding_at(slot)
	check(item.level == 2 and item.durability == 58.0 and item.max_durability == 58.0 and not item.trait_of("slip_track"),
			"tape: one level-two struggle track " + slot)
	check(not p.body.add_lock(slot) and not p.body.take_off(slot), "tape: no lock or manual removal " + slot)
	for method in Method.values():
		if method in [Pull, Method.CUT]: continue
		check(not item.allows(method, 10) and not p.escape.start(slot, method, Hand) and
				not p.escape.start(slot, method, p.EscapeActions.WALL_SOURCE), "tape: reject %s method %d" % [slot, method])
	for tool in [Loot.master_key(), Loot.tool(2), Loot.tool(3)]:
		check(not tool.can_use_on(item), "tape: reject tool %d on %s" % [tool.use_method, slot])
	for cutter in [Loot.tool(0),Loot.tool(1),Loot.tool(4),Loot.tool(6),p.make_magic_knife()]:
		check(cutter.can_use_on(item,slot), "tape: accept cutting tool on " + slot)
	p.body.apply_tool(slot, Method.OIL, 1.0, true)
	check(not p.escape.target and p.body.binding_at(slot) == item and item.durability == 58.0 and item.oiled_slips == 0,
			"tape: no side effects from blocked action " + slot)

func _finish_loose(slot: StringName) -> void:
	var p = current_scene.player
	var item: Binding = p.body.binding_at(slot)
	item.receive_escape_damage(item.durability - 4.0, Pull, true)
	check(p.escape.start(slot, Pull), "tape: start loose struggle " + slot)
	p.escape.advance(3.0)
	check(not p.escape.target and not p.body.is_worn(slot), "tape: released " + slot)

func _paused_channel() -> void:
	var hud = current_scene.get_node("Overlay/Location")
	var sheet = hud.get_node("BodyInspector")
	var menu = hud.get_node("PauseMenu")
	var p = current_scene.player
	for suit in [false, true]:
		p.body.set_sample_worn(Left, true)
		p.body.set_sample_fit(Left, 20)
		sheet._select(Left)
		sheet._act(Pull)
		check(p.escape.target == p.body.binding_at(Left) and Slots._can_restore(State.capture(current_scene)), "tape: valid loose channel")
		check(menu.open_menu(), "tape: pause while struggling")
		menu._console()
		for button in menu.switches:
			if button.get_meta(&"slot") == (Binding.SUIT_FRONT if suit else Left):
				button.button_pressed = suit
		var saved := State.capture(current_scene)
		check(not p.escape.target and not saved.has("action") and Slots._can_restore(saved),
				"tape: pause change cancels before saving, suit %s" % suit)
		menu._resume()
		await physics_frame
	p.body.set_sample_worn(Binding.SUIT_FRONT, false)
	p.body.remove_sample_tape_pair()

func _pair() -> void:
	var p = current_scene.player
	var body = p.body
	var inv = p.inventory
	var first := Loot.restraint_key()
	var second := Loot.master_key()
	inv.confiscate()
	check(inv.receive(first, Hand, p.held_height(Hand), p.held_height(Hand)), "tape: hold left")
	check(inv.receive(second, Other, p.held_height(Other), p.held_height(Other)), "tape: hold right")
	inv.select(Other)
	var changes := []
	var observe := func(): changes.append([body.is_worn(Left), body.is_worn(Right)])
	body.equipment_changed.connect(observe)
	body.equip_binding(Right, Kind.TAPE_SEPARATE, false, true, true, true)
	body.equipment_changed.disconnect(observe)
	check(changes == [[true, true]], "tape: publish both wraps together exactly once")
	check(body.restraint_total() == 4 and body.restraint_count == 4 and body.binding_at(Left) != body.binding_at(Right) and
			body.covered_by_tape(&"palm") and body.covered_by_tape(&"fingers"), "tape: independent pair covers both sites")
	check(inv.hand_capacity == 1 and inv.selected == Hand and inv.item_at(Hand) == second and inv.slot_label(Hand) == "双手",
			"tape: selected item moves to shared slot")
	check(_ground_count(first) == 1 and _ground_count(second) == 0 and not inv.item_at(Other), "tape: exactly one displaced item")
	check(not inv.slot_enabled(Other) and not inv.can_hold_handle(Other) and not p.transfer_item(Hand, Other) and
			not inv.receive(Loot.tool(4), Other, p.held_height(Other), p.held_height(Other)), "tape: disabled hand rejects items")
	_tape_methods(Left)
	_tape_methods(Right)
	current_scene.get_node("PatrolEncounter")._remember_loadout()
	_finish_loose(Left)
	check(inv.hand_capacity == 1 and inv.item_at(Hand) == second and body.binding_at(Right).durability == 58.0,
			"tape: left release preserves shared inventory and right durability")
	body.binding_at(Right).receive_escape_damage(23.0, Pull, true)
	body.equip_binding(Left)
	body.equip_binding(&"palm")
	body.equip_binding(&"fingers", Kind.FINGER_CUFFS)
	check(body.restraint_total() == 2 and body.restraint_count == 2 and is_equal_approx(body.binding_at(Right).durability,35.0), "tape: no rewrap or insertion under survivor")

func _reload(data: Dictionary, label: String) -> bool:
	var path := "user://verify_tape_%d_%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()]
	var written := Slots._write_temp(path, data)
	var record := Slots._read(path)
	if FileAccess.file_exists(path):
		check(DirAccess.remove_absolute(path) == OK, "tape: temporary file cleanup")
	var loaded := written and record.has("data") and Slots.load_run(self, record.data)
	check(loaded, "tape: reload " + label)
	if loaded: await scene_changed
	return loaded

func _reject_invalid(saved: Dictionary) -> void:
	for patch in [{"kind":Kind.TAPE_SEPARATE}, {"level":3}, {"has_lock":true}, {"advanced":true}, {"navy":true},
			{"slip_durability":1.0}, {"slip_max_durability":1.0}, {"oiled_slips":1}, {"durability":0.0},
			{"durability":INF}, {"max_durability":-1.0}, {"dildo_gag":true}]:
		var invalid := saved.duplicate(true)
		invalid.actor.wear[Outer].merge(patch, true)
		check(not Slots._can_restore(invalid), "tape: invalid outer row " + str(patch))
	var bad := saved.duplicate(true)
	bad.items.held[Hand] = 1
	check(not Slots._can_restore(bad), "tape: blocked shared slot")
	bad = saved.duplicate(true)
	bad.action.method = Method.SLIP
	check(not Slots._can_restore(bad), "tape: invalid slip action")
	bad.action.method = Method.CUT
	bad.action.tool = 1
	check(not Slots._can_restore(bad), "tape: cutting cannot resume as a struggle trial")
	bad = saved.duplicate(true)
	bad.action.slot = Right
	bad.trial.slot = Right
	check(not Slots._can_restore(bad), "tape: covered struggle target")
	bad = saved.duplicate(true)
	bad.shift.loadout[Left].kind = Kind.BELT
	check(not Slots._can_restore(bad), "tape: wrong inspection kind")
	bad = saved.duplicate(true)
	bad.shift.loadout[&"palm"] = bad.shift.loadout[Left].duplicate()
	bad.shift.loadout[&"palm"].kind = Kind.FINE_BELT
	check(not Slots._can_restore(bad), "tape: separate pair conflicts with palm equipment")

func _interrupt() -> void:
	var p = current_scene.player
	var patrol = current_scene.get_node("PatrolEncounter")
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	var inv = p.inventory
	var kept = inv.item_at(Hand)
	check(inv.hand_capacity == 1 and kept and kept.key_for == &"" and not inv.item_at(Other), "tape: restore selected master key")
	check(patrol._last_loadout.has_all(Binding.TAPE_HANDS) and not p.body.is_worn(Left), "tape: distinct live and inspection loadouts")
	p.body.restore_missing(patrol._last_loadout)
	check(not p.body.is_worn(Left) and is_equal_approx(p.body.binding_at(Right).durability,35.0), "tape: inspection cannot replace just one side")
	trial.inspector._select(Right)
	trial.inspector._act(Pull)
	check(trial.live and p.escape.target == p.body.binding_at(Right), "tape: start inner QTE")
	p.body.equip_binding(Outer)
	# Capture before the old board gets its next frame.
	var interrupted := State.capture(current_scene)
	check(not p.escape.target and not interrupted.has("action") and not interrupted.has("trial") and Slots._can_restore(interrupted),
			"tape: covering an inner QTE cancels it immediately")
	trial._advance_round(0.1)
	check(inv.hand_capacity == 0 and not inv.slot_enabled(Hand) and not inv.slot_enabled(Other) and
			not inv.item_at(Hand) and _ground_count(kept) == 1, "tape: outer drops last item once")
	check(not p.escape.start(Right, Pull), "tape: no struggle through outer")
	_tape_methods(Outer)
	# Start a fitted round that can finish the wrap without changing its durability mid-QTE.
	p.body.binding_at(Outer).receive_escape_damage(26.0, Pull, true)
	trial.inspector._select(Outer)
	trial.inspector._act(Pull)
	check(trial.live and p.escape.target == p.body.binding_at(Outer), "tape: start outer QTE")
	_score(trial)

func _layers() -> void:
	var p = current_scene.player
	var body = p.body
	body.primary_family = Binding.Family.LEATHER
	body.equip_binding(&"fingers", Kind.FINGER_CUFFS)
	body.equip_binding(&"palm")
	var cuffs: Binding = body.binding_at(&"fingers")
	var palm: Binding = body.binding_at(&"palm")
	var remaining := palm.durability
	var control = p.escape.telekinesis
	var knife := Loot.tool(4)
	const Mouth := Slots.Inventory.Slot.MOUTH
	check(p.inventory.receive(knife, Mouth, p.held_height(Mouth), p.held_height(Mouth)) and
			control.offer(Mouth, knife, &"palm").reason.is_empty(), "tape: remote cut available on exposed palm")
	check(not p._valid_cast_lock(p.UNLOCK, &"fingers", cuffs) and p._valid_cast_lock(p.Talents.REMOTE, &"fingers", cuffs), "tape: exposed finger cuffs require ranged magic")
	body.equip_binding(Left)
	check(not body.is_worn(Left) and not body.is_worn(Right), "tape: cannot wrap separately over occupied sites")
	body.equip_binding(Outer)
	var mana: float = p.mana
	check(not control.use(Mouth, knife, &"palm") and p.mana == mana and knife.uses_spent == 0,
			"tape: remote cut cannot target covered item or spend resources")
	var wrap: Binding = body.binding_at(Outer)
	check(control.use(Mouth, knife, Outer), "tape: remote knife targets exposed outer layer")
	p.escape.advance(12.0)
	check(is_equal_approx(wrap.max_durability,34.8) and wrap.durability==wrap.max_durability and
			knife.uses_spent==1 and p.mana<mana, "tape: remote knife cuts the outer cap and spends once")
	body.apply_tool(&"palm", Method.CUT, 1.0, true)
	check(not p._valid_cast_lock(p.UNLOCK, &"fingers", cuffs) and not p._valid_cast_lock(p.Talents.REMOTE, &"fingers", cuffs) and not body.unlock(&"fingers") and
			not body.take_off(&"palm") and not p.escape.start(&"palm", Pull), "tape: covered gear rejects magic, tools and manual actions")
	body.equip_binding(&"armbinder")
	var choices: Dictionary = body.arm_struggle_choices(p.struggle_strength_at)
	check(body.covered_by_armbinder(Outer) and body.occupied_neighbors(&"armbinder") == [Outer] and
			choices.has(Outer) and not choices.has(&"palm"), "tape: sleeve sees one outer hand target")
	body.apply_tool(Outer, Method.CUT, 1.0)
	check(body.binding_at(Outer)==wrap, "tape: sleeve protects outer wrap")
	check(body.take_off(&"armbinder"), "tape: remove sleeve before exposing hands")
	body.apply_tool(Outer, Method.CUT, 1.0)
	check(not body.is_worn(Outer) and wrap.released_by(Method.CUT), "tape: sever only the exposed outer wrap")
	check(body.binding_at(&"palm") == palm and palm.durability == remaining and body.binding_at(&"fingers") == cuffs and
			p.inventory.hand_capacity == 0, "tape: expose original gear and preserve its restrictions")
	check(body.unlock(&"fingers") and p.inventory.hand_capacity == 1 and body.take_off(&"palm") and p.inventory.hand_capacity == 2,
			"tape: uncover normal hand capacity rules")

func _outer_alone() -> void:
	var p = current_scene.player
	var body = p.body
	body.primary_family = Binding.Family.ROPE
	check(body.equip_upper_rope(Binding.Upper.Front.BOX, Binding.Upper.Back.JAPANESE), "tape: Japanese rear")
	body.equip_binding(Outer)
	check(body.is_worn(Outer) and not body.is_worn(Left) and not body.is_worn(Right) and
			body.binding_at(Outer).durability == 58.0 and p.inventory.hand_capacity == 0, "tape: outer alone on Japanese rear")
	_finish_loose(Outer)
	check(body.upper_back_method == Binding.Upper.Back.JAPANESE and p.inventory.hand_capacity == 2,
			"tape: both hands return while Japanese rear remains")
	body.remove_upper_rope()

func _cut_pair() -> void:
	var p = current_scene.player
	p.inventory.confiscate()
	p.body.equip_binding(Left)
	p.conjure_knife()
	var knife = p.magic_knife
	check(p.inventory.receive(knife,Hand,p.held_height(Hand),p.held_height(Hand)), "tape: hold magic knife in shared slot")
	for drop in current_scene.get_node("GroundItems").get_children():
		if drop.item == knife: drop.finish_remote_pickup()
	var other: Binding = p.body.binding_at(Right)
	check(p.escape.start(Left,Method.CUT,Hand), "tape: cut left wrap from shared slot")
	p.escape.advance(.1)
	var saved := State.capture(current_scene)
	check(Slots._can_restore(saved), "tape: valid pending cut")
	var bad := saved.duplicate(true)
	bad.action.erase("tool")
	check(not Slots._can_restore(bad), "tape: cut requires a tool")
	bad = saved.duplicate(true)
	bad.action.method = Pull
	check(not Slots._can_restore(bad), "tape: struggle cannot use a blade")
	check(knife.uses_spent==0 and other.durability==58.0,"tape: pending cut spends nothing")
	if not await _reload(saved,"pending cut"): return
	p = current_scene.player
	p.escape.advance(12.0)
	var cut: Binding = p.body.binding_at(Left)
	check(is_equal_approx(cut.max_durability,46.4) and cut.durability==cut.max_durability and
			p.inventory.item_at(Hand).uses_spent==1 and p.body.binding_at(Right).durability==58.0,
			"tape: shared hand cuts at half power exactly once after loading")
	p.body.apply_tool(Left,Method.CUT,1.0)
	check(not p.body.is_worn(Left) and p.body.is_worn(Right) and p.inventory.hand_capacity==1,"tape: right wrap retains shared slot")
	p.body.apply_tool(Right,Method.CUT,1.0)
	check(not p.body.is_worn(Right) and p.inventory.hand_capacity==2,"tape: last cut restores both hands")

func run() -> void:
	_pool()
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	p.strength = 10
	p.build.points.x = p.strength
	p.stamina = 100.0
	await _paused_channel()
	_pair()
	var saved := State.capture(current_scene)
	var bad := saved.duplicate(true)
	bad.items.held[Other] = bad.items.held[Hand]
	bad.items.held[Hand] = 0
	check(not Slots._can_restore(bad), "tape: disabled right slot in save")
	if not await _reload(saved, "right survivor"):
		quit(1)
		return
	_interrupt()
	saved = State.capture(current_scene)
	_reject_invalid(saved)
	if not await _reload(saved, "partial outer QTE"):
		quit(1)
		return
	p = current_scene.player
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	check(trial.live and trial.round_state.scored_steps() == 1 and p.escape.target == p.body.binding_at(Outer) and
			p.inventory.hand_capacity == 0, "tape: restore progress and target")
	_score(trial)
	_score(trial)
	saved = State.capture(current_scene)
	check(saved.trial.has("removed") and not p.body.is_worn(Outer), "tape: finish outer QTE")
	if not await _reload(saved, "released outer summary"):
		quit(1)
		return
	p = current_scene.player
	trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	check(not p.body.is_worn(Outer) and not p.body.is_worn(Left) and is_equal_approx(p.body.binding_at(Right).durability,35.0) and
			trial.binding.kind == Kind.TAPE_TOGETHER and not p.escape.target, "tape: detached summary preserves survivor")
	trial._close()
	check(trial.inspector.selected == Right and p.inventory.hand_capacity == 1 and not p.inventory.item_at(Hand),
			"tape: restore one empty slot and focus survivor")
	_finish_loose(Right)
	check(p.inventory.hand_capacity == 2 and p.inventory.slot_enabled(Other) and not p.inventory.item_at(Hand) and
			not p.inventory.item_at(Other), "tape: both hands free without duplicating dropped items")
	_layers()
	_outer_alone()
	var patrol = current_scene.get_node("PatrolEncounter")
	patrol._inspection_result()
	check(p.body.is_worn(Left) and p.body.is_worn(Right), "tape: inspection replaces an entirely missing pair")
	p.body.remove_sample_tape_pair()
	await _cut_pair()
	unload_current_scene()
	await create_timer(0.5).timeout
	print("HAND TAPE ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
