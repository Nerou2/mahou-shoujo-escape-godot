extends "res://tools/verify_rope_qte.gd"

const Alert := preload("res://factory/alert_rules.gd")
const Loot := preload("res://factory_loot.gd")
const Body := Alert.Body
const Upper := Body.Upper
const Contact := Body.Contact
const Kind := Binding.Kind
const Hand := preload("res://player/inventory.gd").Slot.LEFT_HAND
const Wrist := Upper.WRIST_SLOT
const Arm := &"mid_upper_arm"
const Elbow := &"above_elbow"
const Forearm := &"mid_forearm"
const Left := &"shoulder_left"
const Right := &"shoulder_right"
const Slip := Method.SLIP
const Pull := Method.STRUGGLE

func _pair(body: Body, front: int, back: int, grade: int) -> void:
	var japanese := back == Upper.Back.JAPANESE
	var sites := [Left, Right, Arm, Elbow, Forearm, Wrist]
	if not japanese: sites.append(&"below_elbow")
	var secured := [Arm]
	if front == Upper.Front.JAPANESE: secured.append(Elbow)
	if japanese: secured.append_array([Forearm, Wrist])
	var context := "upper %d/%d grade %d " % [front, back, grade]
	check(body.equip_upper_rope(front, back, grade, 0.6), context + "fit")
	check(body._worn.has_all(sites) and body.restraint_total() == sites.size() and body.restraint_count == sites.size(), context + "distinct pieces")
	if not body._worn.has_all(sites): return
	var prefix: String = ["普通","高级","强化"][grade - 2]
	var name: String = prefix + Upper.FRONT_LABELS[front] + "＋" + Upper.BACK_LABELS[back]
	check(body.binding_at(Wrist).display_name == name, context + "belt grade and pairing")
	check(not body.is_worn(&"wrist") and body.upper_back_method == back and body.upper_rope.front == front, context + "methods")
	for point in sites:
		var piece := body.binding_at(point)
		check(piece.upper_rope == body.upper_rope and piece.level == grade and is_equal_approx(piece.durability,64.8) and is_equal_approx(piece.slip_durability,32.4), context + point)
		check(not body.add_lock(point) and not piece.trait_of("lockable") and not piece.has_lock and body.allows_active(piece, Pull), context + "struggle " + point)
		check(body.allows_active(piece, Slip, 3) == (point not in secured), context + "both shoulders " + point)
	for point in [&"palm", &"fingers"]:
		body.equip_binding(point)
		check(body.is_worn(point) and body.binding_at(point).kind == Kind.FINE_ROPE, context + "additional hand rope " + point)
		check(body.take_off(point), context + "remove hand rope " + point)
	var strap := body.binding_at(Right)
	var belt := Binding.new(Kind.BELT, grade)
	belt.apply_tool(Method.CUT, 0.05)
	body.apply_tool(Right, Method.CUT, 0.05)
	check(is_equal_approx(108 - strap.max_durability, 2 * (108 - belt.max_durability)) and is_equal_approx(strap.slip_durability,32.4), context + "double cut")
	check(body.binding_at(Left).max_durability == 108 and body.take_off(Left) and body.binding_at(Right) == strap, context + "separate shoulders")
	for point in sites:
		if point == Left: continue
		var item := body.binding_at(point)
		var factor := 0.5 if point in secured else 1.0
		check(body.allows_active(item, Slip, 3) and body.upper_slip_factor(item) == factor, context + "one shoulder " + point)
		if point != Right: check(not body.allows_active(item, Slip, 2), context + "threshold " + point)
	check(body.take_off(Right), context + "second shoulder")
	check(body.restraint_total() == sites.size() - 2 and body.restraint_count == sites.size() - 2, context + "both shoulders gone")
	for point in secured:
		var item := body.binding_at(point)
		check(body.allows_active(item, Slip, 3) and body.upper_slip_factor(item) == 1.0, context + "no shoulders " + point)
	for point in [Forearm, &"below_elbow", Wrist]: body.take_off(point)
	check(body.upper_back_method == -1 and body.upper_rope != null, context + "only front survives")
	body.take_off(Arm)
	body.take_off(Elbow)
	check(body.upper_rope == null and not body.has_bindings(), context + "last piece")

func _hand_layers(body: Body) -> void:
	for back in Upper.Back.values():
		for tape_first in [false, true]:
			if not tape_first:
				check(body.equip_upper_rope(Upper.Front.BOX, back), "upper: rope before tape")
			body.equip_binding(Binding.TAPE_HANDS[0])
			var left := body.binding_at(Binding.TAPE_HANDS[0])
			check(left != null and body.hand_capacity == 1, "upper: separate wrap on every back method")
			body.equip_binding(Binding.TAPE_OUTER)
			if tape_first:
				check(body.equip_upper_rope(Upper.Front.BOX, back), "upper: rope over existing tape")
			check(body.upper_back_method == back and body._worn.has_all(Binding.TAPE_SLOTS) and body.hand_capacity == 0, "upper: unchanged back and tape layers")
			var adjacent := body.occupied_neighbors(Wrist)
			check(adjacent.count(Binding.TAPE_OUTER) == 1 and not adjacent.has(Binding.TAPE_HANDS[0]) and not adjacent.has(Binding.TAPE_HANDS[1]), "upper: wrist counts only the exposed wrap")
			body.set_sample_worn(Binding.TAPE_OUTER, false)
			check(body.binding_at(Binding.TAPE_HANDS[0]) == left and body.hand_capacity == 1, "upper: uncover original separate wrap")
			body.remove_sample_tape_pair()
			check(body.hand_capacity == 2 and body.is_worn(Wrist), "upper: wrist rope leaves both hands available")
			body.remove_upper_rope()

func _linked(body: Body) -> void:
	var dex := func(_point): return 6
	check(body.equip_upper_rope(Upper.Front.BOX, Upper.Back.STRAIGHT, 2, 0.5), "upper: loose set")
	var arm := body.binding_at(Arm)
	var above := body.binding_at(Elbow)
	body.advance_loose_escape(Elbow, Slip, dex, dex, 0.05, false, false)
	check(arm.slip_durability == 27 and above.slip_durability < 27, "upper: both shoulders block linked wear")
	body.take_off(Right)
	var initial := above.slip_durability
	body.advance_loose_escape(Elbow, Slip, dex, dex, 0.05, false, false)
	check(is_equal_approx(27 - arm.slip_durability, (initial - above.slip_durability) * 0.5), "upper: one shoulder halves linked slip")
	var before := arm.slip_durability
	var used := body.advance_loose_escape(Arm, Slip, dex, dex, 0.1, false, false)
	var reduced := arm.slip_durability
	arm.slip_durability = before
	body.take_off(Left)
	body.advance_loose_escape(Arm, Slip, dex, dex, 0.05, false, false)
	check(used == 0.1 and is_equal_approx(reduced, arm.slip_durability), "upper: loose direct slip halves rate, not time")
	for point in body._worn.keys(): body.take_off(point)

func _distribution() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 518
	var rules := Alert.new()
	rules.value = 40
	var pairs := {}
	for i in 48:
		var body := Body.new()
		root.add_child(body)
		check(not body.equip_upper_rope(0, 0), "upper: no leather set")
		body.primary_family = Binding.Family.ROPE
		body.equip_binding(Wrist)
		check(not body.is_worn(Wrist) and body.sample_kinds(Wrist).is_empty(), "upper: no standalone wrist rope")
		rules.bind_trap(body, rng)
		var combo := body.upper_rope
		if not combo:
			check(false, "upper: first trap prioritizes one set")
			body.free()
			return
		pairs[Vector2i(combo.front, combo.back)] = true
		var wraps := body._worn.has_all(Binding.TAPE_HANDS)
		var pieces := Upper.slots_for(combo.back).size()
		check(body._worn.size() == pieces + (3 if wraps else 2) and not body.is_worn(&"wrist"), "upper: trap spends one of three placements")
		check(body.restraint_total() == pieces + (5 if wraps else 2), "upper: one tape draw covers four sites")
		var kept := body.binding_at(Arm)
		body.apply_tool(Arm, Method.CUT, 0.05)
		var wear := kept.durability
		body.take_off(Left)
		rules.value = 90
		rules.bind_trap(body, rng)
		check(body.binding_at(Left).upper_rope == combo and body.binding_at(Left).level == 3 and body.binding_at(Arm) == kept and kept.durability == wear, "upper: high trap refills only missing piece")
		rules.value = 40
		body.free()
	check(pairs.size() == 6, "upper: all six pairings reachable")
	for drone in [false, true]:
		var body := Body.new()
		body.primary_family = Binding.Family.ROPE
		root.add_child(body)
		body.equip_binding(Arm)
		check(not body.equip_upper_rope(0, 0) and not body.upper_rope, "upper: ordinary arm piece blocks overlapping set")
		body.take_off(Arm)
		body.equip_binding(&"below_elbow")
		body.equip_binding(&"wrist", Kind.HANDCUFFS)
		body.equip_binding(&"fingers", Kind.FINGER_CUFFS)
		var original := body.binding_at(&"below_elbow")
		for i in 32:
			var count := body.restraint_total()
			var site := rules.add_random(body, rng, drone)
			if site == Wrist:
				check(body.restraint_total() == count + 6, "upper: patrol or drone places exactly one full compatible set")
				break
		check(body.upper_back_method == Upper.Back.JAPANESE and body.binding_at(&"below_elbow") == original, "upper: avoids occupied elbow")
		check(body.binding_at(&"fingers").trait_of("key_only") and body.binding_at(&"wrist").trait_of("key_only"), "upper: preserves existing cuffs")
		body.free()

func _recapture() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1215
	var rules := Alert.new()
	for points in [20,40,70]:
		rules.value = points
		var body := Body.new()
		root.add_child(body)
		body.primary_family = Binding.Family.ROPE
		body.equip_binding(&"wrist", Kind.ROPE)
		var queue := rules.uniform_slots(body,rng)
		check(queue.count(Wrist) == int(points >= 40), "upper: queue anticipates replacement of ordinary wrist rope")
		for point in queue: rules.fit_uniform_piece(body,point,rng)
		var cuff := body.binding_at(&"wrist")
		check(body.is_worn(Wrist) == (points >= 40), "upper: recapture preserves wrist rope threshold")
		if points >= 40:
			check(cuff.kind == Kind.HANDCUFFS, "upper: replace conflicting ordinary wrist before fitting the set")
		if cuff.kind == Kind.HANDCUFFS:
			body.set_sample_worn(&"wrist",false,Kind.ROPE)
			check(body.binding_at(&"wrist") == cuff, "upper: stale sample checkbox cannot remove handcuffs")
		if points == 40:
			var retained := body.binding_at(Forearm)
			body.take_off(Wrist)
			body.unlock(&"wrist")
			body.equip_binding(&"wrist",Kind.ROPE)
			check(not body.can_refit_upper_rope(), "upper: no early refit over ordinary wrist")
			for point in rules.uniform_slots(body,rng): rules.fit_uniform_piece(body,point,rng)
			check(body.binding_at(Forearm) == retained and body.is_worn(Wrist), "upper: recapture fills missing wrist only")
		body.free()
	var blocked := Body.new()
	root.add_child(blocked)
	blocked.primary_family = Binding.Family.ROPE
	blocked.equip_binding(&"wrist", Kind.ROPE)
	var queued := rules.uniform_slots(blocked,rng)
	blocked.equip_binding(Arm)
	var original := blocked.binding_at(Arm)
	check(Wrist not in rules.uniform_slots(blocked,rng), "upper: occupied arm still blocks queued set")
	for point in queued: rules.fit_uniform_piece(blocked,point,rng)
	check(blocked.binding_at(Arm) == original and not blocked.upper_rope, "upper: fitting rechecks late conflicts")
	blocked.free()

func _postures(p) -> void:
	var body: Body = p.body
	var at: Vector2 = p.global_position
	p.marker.global_rotation = 0.0
	for back in Upper.Back.values():
		check(body.equip_upper_rope(0, back), "upper: posture fitting")
		for pose in p.Posture.values():
			p.apply_fitted_posture(pose, at)
			for part in [&"below_elbow", Forearm, &"wrist", Wrist, &"palm", &"fingers"]:
				var profile := body.contact_profile(part)
				var expected := Contact.heights(profile, pose, body.trait_of("arm_bound"))
				if back == Upper.Back.JAPANESE:
					expected = Contact.MID if pose in [p.Posture.STANDING, p.Posture.CROUCHING] else Contact.LOW
				elif back == Upper.Back.PRAYER:
					expected = p.part_heights(Elbow if profile == &"forearm" else Arm)
				if profile == &"hand" and pose != p.Posture.CROUCHING and back in [Upper.Back.JAPANESE, Upper.Back.PRAYER]:
					var a := Arm if back == Upper.Back.JAPANESE else Left
					var b := Forearm if back == Upper.Back.JAPANESE else Right
					expected = p.part_heights(a) | p.part_heights(b)
					for offset in [Vector2.UP*12, Vector2.DOWN*12, Vector2(11,3), Vector2(-11,3), Vector2.ZERO]:
						var pos: Vector2 = at + offset
						for h in [Contact.LOW, Contact.MID, Contact.HIGH]:
							for ground in [false, true] if h == Contact.LOW else [false]:
								var reaches: bool = p.environment_contact(a,pos,h,ground) or p.environment_contact(b,pos,h,ground)
								check(p.environment_contact(part,pos,h,ground) == reaches and p.reaches_height(Hand,h,pos,ground) == reaches, "upper: contact %d/%d %s %s %d %s" % [back,pose,part,offset,h,ground])
				check(p.part_heights(part) == expected, "upper: back %d pose %d part %s" % [back, pose, part])
				if part == Wrist: check(p.held_height(Hand) == expected, "upper: held item height")
		if back in [Upper.Back.JAPANESE, Upper.Back.PRAYER]:
			body.equip_binding(Site)
			p.dexterity = 10
			for pose in [p.Posture.SITTING, p.Posture.SUPINE]:
				p.apply_fitted_posture(pose,at)
				check(not p.escape.hand_reaches(Site) and p.escape.hand_assists(Wrist), "upper: rear method excludes foot reach but keeps wrist")
			p.dexterity = 8
			body.take_off(Site)
		if back == Upper.Back.JAPANESE:
			var drop = current_scene.GroundPickup.new()
			current_scene.get_node("GroundItems").add_child(drop)
			drop.global_position = at
			drop.stock(Loot.restraint_key(), p.support_height_at)
			current_scene._register_ground(drop)
			p.inventory.select(Hand)
			p.apply_fitted_posture(p.Posture.SITTING, at)
			for point in [Forearm, Wrist]:
				check(not p.environment_contact(point, at + Vector2.DOWN, Contact.LOW, true), "upper: sitting excludes floor " + point)
				check(p.environment_contact(point, at + Vector2.DOWN, Contact.LOW, false), "upper: sitting reaches low fixture " + point)
			check(not p.reaches_item(Hand, drop.item, at, true) and drop.pickup_slot(p) != Hand, "upper: sitting cannot pick up with hands")
			p.apply_fitted_posture(p.Posture.SUPINE, at)
			check(p.environment_contact(Wrist, at, Contact.LOW, true), "upper: lying hands reach floor")
			var key = drop.item
			check(drop.pickup_slot(p) == Hand and drop.take(p) and p.inventory.remove_at(Hand) == key, "upper: lying pickup goes to hands")
			body.take_off(Forearm)
			check(body.upper_back_method == back, "upper: wrist alone maintains back")
			body.take_off(Wrist)
			p.apply_fitted_posture(p.Posture.SITTING, at)
			check(p.environment_contact(&"wrist", at, Contact.LOW, true), "upper: floor reach restored after final back piece")
		for part in body._worn.keys(): body.take_off(part)
	p.apply_fitted_posture(p.Posture.STANDING, at)

func _hand_reach(p) -> void:
	var body: Body = p.body
	var sheet = current_scene.get_node("Overlay/Location/StruggleTrial").inspector
	body.primary_family = Binding.Family.LEATHER
	body.equip_binding(Arm)
	body.equip_binding(Site)
	var console = current_scene.get_node("Overlay/Location").console
	console._peek(true)
	sheet._select(Site)
	check(not sheet.backdrop.visible and console.reach_hint.is_visible_in_tree() and console.reach_tint == console.Style.Gold and sheet.untie.visible, "reach HUD: direct removal without opening inspector")
	for pose in p.Posture.values():
		p.apply_fitted_posture(pose,p.global_position)
		check(body.trait_of("arm_bound") == 1 and p.escape.can_untie(Site) and not p.escape.hand_assists(Site), "reach: low grade removes without bonus %d" % pose)
	check(p.escape.start(Site,Method.UNTIE), "reach: start removal")
	p.escape.advance(20.0)
	check(not body.is_worn(Site) and body.is_worn(Arm), "reach: release only selected item")
	for point in Body.FOOT_POINTS: body.equip_binding(point)
	body.equip_binding(Forearm)
	p.apply_fitted_posture(p.Posture.SITTING,p.global_position)
	check(body.trait_of("arm_bound") == 2 and not p.escape.can_untie(Site) and p.escape.hand_assists(Site), "reach: forearm alone blocks removal")
	sheet._select(Site)
	check(console.reach_hint.is_visible_in_tree() and console.reach_tint == console.Style.Mint and not sheet.untie.visible and console.reach_hint.text.contains("×2"), "reach HUD: bonus replaces removal")
	await process_frame
	await process_frame
	check(console.eq_heading.get_global_rect().encloses(console.reach_hint.get_global_rect()) and
		not console.equipment_marks.get_global_rect().intersects(console.reach_hint.get_global_rect()) and
		console.eq_heading.get_rect().end.y <= console.side_scroll.position.y, "reach HUD: hint fits beside status above actions")
	body.take_off(Forearm)
	for point in [&"wrist", &"palm", &"fingers"]:
		body.equip_binding(point)
		check(p.escape.hand_reaches(point) and not p.escape.can_untie(point) and not p.escape.can_untie(Site), "reach: no self removal " + point)
		check(p.escape.hand_assists(point) == (point == &"wrist"), "reach: only wrist permits hand leverage " + point)
		check(p.escape.hand_assists(Site) == (point == &"wrist"), "reach: palm or fingers block assistance elsewhere " + point)
		body.take_off(point)
	body.equip_binding(&"wrist")
	body.equip_binding(Forearm)
	check(body.trait_of("arm_bound") == 3 and body.add_lock(Site), "reach: locked target")
	check(p.inventory.receive(Loot.restraint_key(), Hand, p.held_height(Hand), p.held_height(Hand)), "reach: hold key")
	for pose in [p.Posture.STANDING,p.Posture.CROUCHING,p.Posture.SITTING,p.Posture.SUPINE]:
		for dex in [4,5,9,10]:
			p.dexterity = dex
			p.apply_fitted_posture(pose,p.global_position)
			sheet._refresh_heights()
			var ankle_reachable: bool = pose == p.Posture.SITTING or (pose == p.Posture.SUPINE and dex >= 10)
			check(console.reach_hint.is_visible_in_tree() == ankle_reachable and not sheet.untie.visible, "reach HUD: locked ankle tracks pose %d dex %d" % [pose,dex])
			for point in Body.FOOT_POINTS:
				var reachable: bool = pose == p.Posture.SITTING or (pose == p.Posture.SUPINE and dex >= (10 if point == Site else 5))
				var factor := 2 if reachable else 1
				var context := "reach: pose %d dex %d %s" % [pose,dex,point]
				check(p.escape.hand_assists(point) == reachable and not p.escape.can_untie(point), context + " eligibility")
				check(sheet.reachable_points.get(point,false) == reachable, context + " icon")
				check(p.personal_strength_at(point) == 5 * factor and p.dexterity_at(point) == dex * factor, context + " base stats")
				if point == Site: check(p.escape.can_start(point,Method.KEY,Hand) == reachable, context + " key")
	p.muscle_active = true
	check(p.personal_strength_at(Site) == 12 and p.dexterity_at(Site) == 22, "reach: muscle bonus applied once")
	p.muscle_active = false
	check(p.escape.start(Site, Pull) and p.escape.balance and p.escape.balance.strength == 10 and p.escape.balance.dexterity == 20, "reach: locked QTE")
	p.escape.cancel()
	check(p.escape.start(Site,Method.KEY,Hand), "reach: start key")
	p.escape.advance(20.0)
	check(not body.binding_at(Site).has_lock and not p.escape.can_untie(Site), "reach: unlock does not grant direct removal")
	p.inventory.confiscate()
	body.take_off(&"toes")
	body.take_off(&"sole")
	var feet = p.Inventory.Slot.FEET
	var key := Loot.restraint_key()
	check(p.inventory.receive(key, Hand, p.held_height(Hand), p.held_height(Hand)), "reach: key for transfer")
	p.dexterity = 4
	check(not p.transfer_item(Hand,feet), "reach: below transfer threshold")
	p.dexterity = 5
	check(p.transfer_item(Hand,feet), "reach: transfer to toes while lying")
	p._advance_transfer(10.0)
	check(p.inventory.item_at(feet) == key, "reach: transfer completed")
	p.inventory.confiscate()
	p.dexterity = 10
	body.equip_binding(&"palm")
	body.equip_binding(&"fingers")
	check(body.hand_capacity == 0 and p.escape.hand_reaches(Site) and not p.escape.can_untie(Site), "reach: contact does not require an inventory slot")
	check(not p.escape.hand_assists(Site) and p.personal_strength_at(Site) == 5 and p.dexterity_at(Site) == 10, "reach: no bonus with both hand sites bound")
	check(console.reach_hint.visible and console.reach_hint.text.is_empty() and not "×2" in sheet.hand_hint(Site), "reach HUD: show contact alone")
	check(p.escape.start(Site, Pull) and p.escape.balance and p.escape.balance.strength == 5 and p.escape.balance.dexterity == 10, "reach: blocked hand QTE starts without bonus")
	body.take_off(&"palm")
	p.escape.advance(0.01)
	check(p.escape.balance and p.escape.balance.strength == 5, "reach: fingers alone still block leverage")
	body.take_off(&"fingers")
	p.escape.advance(0.01)
	check(p.escape.balance and p.escape.balance.strength == 10 and p.escape.balance.dexterity == 20, "reach: freeing both sites restores live bonus")
	p.escape.cancel()
	body.equip_binding(&"toes")
	for cover in [&"armbinder", Binding.SUIT_FRONT, Binding.TAPE_OUTER, Binding.TAPE_HANDS[0]]:
		body.equip_binding(cover)
		check(body.is_worn(cover) and p.escape.hand_reaches(&"toes") and not p.escape.hand_assists(&"toes"), "reach: wrapping blocks leverage on exposed toes " + cover)
		check(p.personal_strength_at(&"toes") == 5 and p.dexterity_at(&"toes") == 10, "reach: wrapped hands use unmodified stats " + cover)
		body.remove_binding(cover)
		if cover == Binding.TAPE_HANDS[0]:
			check(body.hand_capacity == 1 and not p.escape.hand_assists(&"toes"), "reach: remaining wrap still blocks leverage")
			body.remove_binding(Binding.TAPE_HANDS[1])
		check(p.escape.hand_assists(&"toes"), "reach: removing cover restores assistance " + cover)
	for point in body._worn.keys(): body.take_off(point)
	body.primary_family = Binding.Family.ROPE
	p.dexterity = 8
	p.apply_fitted_posture(p.Posture.STANDING,p.global_position)

func _layering(p) -> void:
	var body: Body = p.body
	for cuffs_first in [false, true]:
		if cuffs_first: body.equip_binding(&"wrist", Kind.HANDCUFFS)
		check(body.equip_upper_rope(1, Upper.Back.JAPANESE, 3, 0.6), "upper: fit layered wrist")
		if not cuffs_first: body.equip_binding(&"wrist", Kind.HANDCUFFS)
		var cuff := body.binding_at(&"wrist")
		var rope := body.binding_at(Wrist)
		check(cuff != null and cuff.trait_of("key_only") and not body.take_off(&"wrist"), "upper: locked wrist")
		check(not p.escape.start(Wrist, Pull) and not p.escape.start(Wrist, Slip), "upper: cuff and shoulders block direct efforts")
		var adjacent := body.occupied_neighbors(Forearm)
		check(adjacent.count(Wrist) == 1 and not adjacent.has(&"wrist"), "upper: wrist counted once")
		check(body.take_off(Left) and p.escape.start(Wrist, Slip), "upper: one shoulder permits slip despite cuffs")
		var dex: int = p.dexterity_at(Wrist)
		var clean := Body.Slip.Grade.CLEAN
		var stroke := Body.Slip.damage_for(clean, rope, dex)
		var prior := rope.slip_durability
		var linked := body.binding_at(Forearm)
		p.escape.slip_round.stroke_resolved.emit(clean)
		check(is_equal_approx(prior - rope.slip_durability, stroke * 0.5), "upper: halve final direct QTE damage")
		check(is_equal_approx(prior - linked.slip_durability, stroke * 0.5), "upper: linked QTE penalty applied once")
		p.escape.cancel()
		if cuffs_first:
			var key := Loot.restraint_key()
			check(p.inventory.receive(key, Hand, p.held_height(Hand), p.held_height(Hand)), "upper: hold cuff key")
			check(not p.escape.start(Wrist, Method.KEY, Hand) and p.escape.start(&"wrist", Method.KEY, Hand), "upper: key targets cuff only")
			p.escape.advance(20.0)
			check(key.uses_spent == 1 and not body.is_worn(&"wrist") and body.binding_at(Wrist) == rope and p.escape.can_start(Wrist, Pull), "upper: key leaves rope and restores struggle")
			body.apply_tool(Wrist, Method.OIL, 2.0)
			check(not body.is_worn(Wrist), "upper: oil frees rope with one shoulder")
		else:
			body.apply_tool(Wrist, Method.CUT, 2.0)
			check(body.binding_at(&"wrist") == cuff and not body.is_worn(Wrist), "upper: cut leaves locked cuff")
			check(body.unlock(&"wrist"), "upper: unlock remaining cuff")
		check(Body.Status.Id.WRIST not in body.active_effects, "upper: last wrist layer clears restriction")
		for part in body._worn.keys(): body.take_off(part)

func _bad_saves(saved: Dictionary) -> void:
	for invalid in [Vector3i(2, 0, 3), Vector3i(1, 3, 3), Vector3i(1, 0, 1), Vector3i(1, 0, 5), [1, 0, 3]]:
		var changed := saved.duplicate(true)
		changed.actor.upper_rope = invalid
		check(not Slots._can_restore(changed), "upper: reject invalid methods or grade " + str(invalid))
	var bad := saved.duplicate(true)
	bad.actor.erase("upper_rope")
	check(not Slots._can_restore(bad), "upper: reject orphaned live ropes")
	bad = saved.duplicate(true)
	bad.shift.erase("upper_rope")
	check(not Slots._can_restore(bad), "upper: reject orphaned inspection ropes")
	bad = saved.duplicate(true)
	bad.actor.wear[&"below_elbow"] = bad.actor.wear[Forearm].duplicate()
	check(not Slots._can_restore(bad), "upper: reject incompatible rear piece")
	for change in [{"kind":Kind.ROPE}, {"level":2}, {"has_lock":true}]:
		bad = saved.duplicate(true)
		bad.actor.wear[Wrist].merge(change, true)
		check(not Slots._can_restore(bad), "upper: reject incompatible wrist piece " + str(change))
	bad = saved.duplicate(true)
	bad.actor.wear[&"wrist"].kind = Kind.ROPE
	check(not Slots._can_restore(bad), "upper: reject ordinary wrist under wrist rope")
	bad = saved.duplicate(true)
	bad.shift.loadout.clear()
	check(not Slots._can_restore(bad), "upper: reject inspection methods without surviving pieces")

func _save_round() -> void:
	var p = current_scene.player
	var body: Body = p.body
	body.equip_binding(&"wrist", Kind.HANDCUFFS)
	check(body.equip_upper_rope(Upper.Front.JAPANESE, Upper.Back.JAPANESE, 3), "upper: save fitting")
	var encounter = current_scene.get_node("PatrolEncounter")
	encounter._remember_loadout()
	body.take_off(Left)
	body.apply_tool(Right, Method.CUT, 0.05)
	body.apply_tool(Wrist, Method.OIL, 0.05)
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	trial.inspector._select(Forearm)
	trial.inspector._act(Pull)
	check(trial.live and trial.round_state.full_round_only, "upper: tight forearm starts full round")
	_score(trial)
	_score(trial)
	var saved := State.capture(current_scene)
	check(saved.actor.upper_rope == Vector3i(1, 0, 3) and saved.shift.upper_rope == saved.actor.upper_rope, "upper: live and inspection pairing")
	_bad_saves(saved)
	if not Slots._can_restore(saved) or not Slots.load_run(self, bytes_to_var(var_to_bytes(saved))):
		check(false, "upper: load in-progress QTE")
		return
	await scene_changed
	p = current_scene.player
	body = p.body
	encounter = current_scene.get_node("PatrolEncounter")
	trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	var rope := body.binding_at(Wrist)
	var cuff := body.binding_at(&"wrist")
	var forearm := body.binding_at(Forearm)
	check(trial.live and trial.round_state.full_round_only and trial.round_state.scored_steps() == 2 and p.escape.target == forearm, "upper: resumed QTE target and progress")
	check(body.primary_family == Binding.Family.ROPE and rope.upper_rope == forearm.upper_rope and body.upper_back_method == Upper.Back.JAPANESE, "upper: restored common set")
	check(not body.is_worn(Left) and is_equal_approx(body.binding_at(Right).durability,75.6) and rope.oiled_slips == 3 and is_equal_approx(rope.slip_durability,45.9), "upper: independent wear restored")
	check(body.upper_slip_factor(rope) == 0.5 and body.cuffed_wrist(rope) and not body.allows_active(rope, Pull), "upper: restored shoulder and cuff rules")
	var snapshot: Dictionary = encounter._last_loadout
	check(snapshot[Left].upper_rope == snapshot[Wrist].upper_rope and snapshot[Left].upper_rope != body.upper_rope and snapshot[Wrist].slip_durability == 54, "upper: detached inspection set")
	_score(trial)
	_score(trial)
	check(trial.round_state.result_damage == 0 and rope.durability == 108 and forearm.durability == 108, "upper: no direct or linked wear before final pair")
	var damage := 9.6 # Five base strength minus one from the handcuffs.
	var locked := cuff.durability
	_score(trial)
	trial._advance_round(1.0)
	check(not p.escape.balance and trial.round_state.result_damage == damage and is_equal_approx(forearm.durability,108 - damage), "upper: single full payout")
	check(is_equal_approx(rope.durability,108 - damage / 2) and body.binding_at(Elbow).durability == rope.durability and cuff.durability == locked and cuff.has_lock, "upper: two neighbors share damage once despite cuff")
	trial._close()
	encounter._inspection_result()
	check(body.binding_at(Left).upper_rope == body.upper_rope and body.binding_at(Wrist) == rope and body.binding_at(&"wrist") == cuff, "upper: inspection restores only missing shoulder")
	check(not body.allows_active(rope, Slip, 20), "upper: restored shoulders block slip")
	body.apply_tool(Wrist, Method.OIL, 2.0)
	check(body.binding_at(Wrist) == rope and rope.slip_max_durability == 0, "upper: exhausted oil track held by shoulders")
	body.take_off(Left)
	body.advance_loose_escape(Wrist, Slip, p.struggle_strength_at, p.dexterity_at, 0.1, false, false)
	check(not body.is_worn(Wrist) and body.binding_at(&"wrist") == cuff and Body.Status.Id.WRIST in body.active_effects, "upper: exhausted rope releases separately")

func _removed_wrist_summary() -> void:
	var p = current_scene.player
	var body: Body = p.body
	for point in body._worn.keys(): body.remove_binding(point)
	p.stamina = 100.0
	check(body.equip_upper_rope(Upper.Front.BOX,Upper.Back.JAPANESE), "upper: summary fitting")
	body.apply_tool(Wrist,Method.OIL,2.0)
	body.take_off(Left)
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	trial.inspector._select(Wrist)
	trial.inspector._act(Pull)
	for i in 5: _score(trial)
	var saved := State.capture(current_scene)
	if body.is_worn(Wrist) or not saved.trial.has("removed") or not Slots._can_restore(saved) or not Slots.load_run(self,bytes_to_var(var_to_bytes(saved))):
		check(false, "upper: load summary after wrist rope releases")
		return
	await scene_changed
	trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	var sheet = trial.inspector
	check(trial.target_slot == Wrist and trial.binding.kind == Kind.UPPER_ROPE and not sheet.body.is_worn(Wrist), "upper: detached summary retains its target")
	trial._close()
	check(not sheet.points[Wrist].visible and sheet.selected == &"wrist" and sheet.selection_by_region[sheet.part_region[Wrist]] == &"wrist", "upper: closing summary selects visible wrist")

func run() -> void:
	_distribution()
	_recapture()
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	p.strength = 5
	p.dexterity = 8
	p.build.points = Vector3i(5, 8, p.magic_proficiency)
	p.stamina = 100.0
	var body: Body = p.body
	body.primary_family = Binding.Family.ROPE
	for front in Upper.Front.values():
		for back in Upper.Back.values():
			for level in [2, 3, 4]:
				_pair(body, front, back, level)
	for level in [2,3,4]:
		var prefix: String = ["普通","高级","强化"][level - 2]
		check(Binding.new(Kind.ROPE,level).display_name == prefix + "拘束绳" and Binding.new(Kind.FINE_ROPE,level).display_name == prefix + "细拘束绳", "upper: ordinary rope names at grade %d" % level)
	_hand_layers(body)
	_linked(body)
	_postures(p)
	await _hand_reach(p)
	_layering(p)
	await process_frame
	await _save_round()
	await _removed_wrist_summary()
	unload_current_scene()
	await create_timer(0.4).timeout
	print("UPPER ROPE ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
