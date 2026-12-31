extends "res://tools/verify_touch.gd"

const Catalog := preload("res://items/catalog.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Loot := preload("res://factory_loot.gd")
const Slots := preload("res://factory/save_slots.gd")
const Spell := preload("res://player/spell.gd")
const Body := Alert.Body
const Binding := Body.Binding
const Kind := Binding.Kind
const Family := Binding.Family
const Fingers := &"fingers"
const Wrist := &"wrist"
const Ankle := &"ankle"
const Short := Kind.SHORT_ANKLE_SHACKLES
const Stocks := Kind.ANKLE_STOCKS
const Joined := Kind.ANKLE_SHACKLES
const Effect := Body.Status.Id
const Cuff := Kind.FINGER_CUFFS
const Hand := preload("res://player/inventory.gd").Slot.LEFT_HAND
const Cases := {
	Stocks: [Ankle, "stocks", "木枷"],
	Kind.HANDCUFFS: [Wrist, "hand", "手铐"],
	Cuff: [Fingers, "finger", "手指铐"],
	Short: [Ankle, "short_ankle", "踝短镣"],
	Joined: [Ankle, "ankle", "踝镣铐"],
}
const Models := {
	Stocks: "res://items/models/ankle_stocks.glb",
	Kind.HANDCUFFS: "res://items/models/handcuffs.glb",
	Cuff: "res://items/models/finger_cuffs.glb",
	Short: "res://items/models/short_ankle_shackles.glb",
	Joined: "res://items/models/ankle_shackles.glb",
}

func _fixed(item: Binding, kind: Binding.Kind) -> bool:
	return item != null and item.kind == kind and item.family == Family.CUFF and item.has_lock and item.trait_of("key_only") and item.level == 0 and item.difficulty == 2 and not item.advanced and not item.navy

func _pool(family: Binding.Family, point: StringName) -> void:
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1215
	var body := Body.new()
	body.primary_family = family
	root.add_child(body)
	var ordinary := [body.default_kind(point)]
	if point == Ankle and family == Family.LEATHER:
		ordinary.append(Kind.LEATHER_ANKLE_CUFFS)
	# A high-alert outer wrap or sleeve may also be drawn. Remove it between draws.
	for other in Body.LIMBS[0] + Body.LIMBS[1] + [&"mouth", &"neck", &"eyes", &"vagina_outer", &"nipples"]:
		if other != point: body.equip_binding(other)
	# Isolate the target site from equipment draws.
	body.equip_binding(&"nipples",Kind.VIBRATION_RING)
	body.equip_beads()
	body.equip_insert()
	body.equip_wand()
	for i in Alert.Binding.EGG_SLOTS.size(): body.equip_egg(&"anus_inner")
	for drone in [false, true]:
		for points in [0, 19, 20, 39, 40, 69, 70, 89, 90, 100]:
			rules.value = points
			var seen := {}
			var expected := ordinary.duplicate()
			expected.append((Short if points < 70 else Joined) if point == Ankle else Binding.CUFFS_BY_SLOT[point][0])
			if point == Ankle: expected.append(Stocks)
			var valid := true
			for i in 192:
				var chosen := rules.add_random(body, rng, drone, i % 2 == 0)
				if chosen == Binding.TAPE_OUTER and points >= 70:
					if body.binding_at(chosen).kind != Kind.TAPE_TOGETHER: valid = false
					body.remove_binding(chosen)
					continue
				if chosen == &"armbinder" and points >= 70 and not drone:
					# Jackets and prayer sleeves replace the inner arms. Reset the fixture after either draw.
					body.remove_binding(chosen)
					body.remove_binding(Binding.JACKET_UPPER)
					for arm in Body.LIMBS[0]:
						if arm != point and not body.is_worn(arm): body.equip_binding(arm)
					continue
				if chosen != point:
					valid = false
					break
				var item := body.binding_at(point)
				if item.kind in Cases:
					if not _fixed(item, item.kind) or item.durability != 999.0: valid = false
				elif not is_equal_approx(item.remaining_ratio(Method.STRUGGLE),rules.fit):
					valid = false
				seen[item.kind] = true
				body.remove_binding(point)
			check(valid and seen.has_all(expected) and seen.size() == expected.size(), "%s family %d drone %s alert %d" % [point, family, drone, points])
	rules.value = 70
	rules.fit_uniform_piece(body, point, rng)
	var equipped := body.binding_at(point)
	check(equipped and (equipped.kind in ordinary or (point == Ankle and _fixed(equipped, Stocks)) or _fixed(equipped, Joined if point == Ankle else Binding.CUFFS_BY_SLOT[point][0])), "custody uses compatible gear")
	var normal := body.inspection_snapshot()
	body.remove_binding(point)
	for kind in Cases:
		if Cases[kind][0] != point: continue
		body.equip_binding(point, kind, false, false, true, true, 1.5)
		var current := body.binding_at(point)
		# Use an ordinary sleeve here so the occupied inner site survives.
		rng.seed = 2
		var added := [rules.add_random(body, rng, true),rules.add_random(body, rng, false)]
		check(added == [Binding.TAPE_OUTER, &"armbinder"] and body.binding_at(point) == current, "high alert can add sleeve and tape over occupied sites")
		check(_fixed(current, kind) and rules.add_random(body, rng, false) == &"", "occupied slot")
		body.remove_binding(&"armbinder")
		body.remove_binding(Binding.TAPE_OUTER)
		rules.fit_uniform_piece(body, point)
		rules.fit_trap_gear(body, point)
		body.restore_missing(normal)
		check(body.binding_at(point) == current, "recapture, traps and inspection cannot replace locked shackles")
		var snapshot := body.inspection_snapshot()
		if snapshot.has(Binding.TAPE_OUTER): body.remove_binding(Binding.TAPE_OUTER)
		body.remove_binding(point)
		body.restore_missing(snapshot)
		check(_fixed(body.binding_at(point), kind), "inspection restores shackles")
		if snapshot.has(Binding.TAPE_OUTER):
			check(body.is_worn(Binding.TAPE_OUTER), "inspection restores outer tape after finger cuffs")
			body.remove_binding(Binding.TAPE_OUTER)
		body.remove_binding(point)
	if family == Family.LEATHER and point == Fingers:
		body.equip_binding(&"armbinder")
		check(rules.add_random(body, rng, false) == &"" and not body.is_worn(point), "no cuffs through sleeve")
	body.free()

func _roll_rates() -> void:
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1216
	var body := Body.new()
	root.add_child(body)
	var rates := {0:10, 19:10, 20:20, 39:20, 40:30, 69:30, 70:40, 89:40, 90:50, 100:50}
	for points in rates:
		rules.value = points
		var hits := 0
		for i in 2000:
			if rules._roll_cuff(rng): hits += 1
		check(absi(hits - rates[points] * 20) < 100, "cuff chance at %d" % points)
		var seen := {}
		for i in 80:
			rules.fit_uniform_piece(body, &"toes", rng)
			var piece := body.binding_at(&"toes")
			if piece.kind == Kind.TOE_CUFFS:
				if piece.durability != 999.0 or not piece.has_lock: break
			elif not is_equal_approx(piece.remaining_ratio(Method.STRUGGLE), rules.fit) or piece.state() != (Binding.State.FITTED if points < 40 else Binding.State.TIGHT):
				break
			seen[piece.kind] = true
			body.remove_binding(&"toes")
		check(not body.is_worn(&"toes") and seen.has_all([Kind.TOE_CUFFS, Kind.FINE_BELT]), "toe alternatives at %d" % points)
	body.equip_binding(&"footwear", Kind.HIGH_HEELS)
	rules.fit_uniform_piece(body, &"toes", rng)
	check(body.wearing_heels and not body.is_worn(&"toes"), "heels exclude both toe alternatives")
	body.free()

func _legacy() -> void:
	check(Cuff == 21 and Kind.HANDCUFFS == 5 and Kind.TOE_CUFFS == 9 and Kind.VIBRATION_EGG == 20, "stable save IDs")
	var item := Binding.new(Kind.TOE_CUFFS)
	check(not item.trait_of("key_only") and Catalog.make(Catalog.ids("tool")[2]).can_use_on(item) and item.allows(Method.OIL), "legacy toe cuff methods")
	item.set_fit(0.2)
	check(item.allows(Method.SLIP, 10), "legacy toe cuff slip")
	item = Binding.new(Kind.HANDCUFFS)
	item.set_fit(0.2)
	check(_fixed(item, Kind.HANDCUFFS) and Catalog.make(Catalog.ids("tool")[2]).can_use_on(item) and not item.allows(Method.OIL) and not item.allows(Method.SLIP, 10), "even loose handcuffs require unlocking")

	var body := Body.new()
	root.add_child(body)
	body.equip_binding(Ankle, Kind.LEATHER_ANKLE_CUFFS)
	check(body.unlock(Ankle) and body.is_worn(Ankle) and body.take_off(Ankle), "leather remains equipped after unlocking")
	body.primary_family = Family.ROPE
	body.equip_binding(Ankle)
	var rope := body.binding_at(Ankle)
	check(not body.add_lock(Ankle) and not Catalog.make(Catalog.ids("tool")[2]).can_use_on(rope) and not Catalog.make(&"master_key").can_use_on(rope), "rope has no lock")
	body.free()

func _detector(p) -> void:
	const Gate := preload("res://factory/gate_rules.gd")
	var gate := Gate.new()
	var slots := [Wrist, Fingers, Ankle, &"toes", &"footwear"]
	# Leather pieces are only accepted in a leather run.
	var family: int = p.body.primary_family
	p.body.primary_family = Family.LEATHER
	for slot in slots:
		if p.body.is_worn(slot): p.body.remove_binding(slot)
	check(gate.status(Gate.Rule.NO_CUFFS, p, null, &"") == Gate.Status.PASS, "detector: bare")
	for row in [[Wrist,Kind.HANDCUFFS,true],[Fingers,Kind.FINGER_CUFFS,true],[&"toes",Kind.TOE_CUFFS,true],[Ankle,Short,true],[Ankle,Joined,true],
		[Ankle,Stocks,false],[Ankle,Kind.LEATHER_ANKLE_CUFFS,false],[Ankle,Kind.BELT,false]]:
		p.body.equip_binding(row[0], row[1])
		var name: String = Binding.belt_name(row[1], false)
		check(p.body.is_worn(row[0]) and p.body.binding_at(row[0]).kind == row[1], "detector: wear " + name)
		check((gate.status(Gate.Rule.NO_CUFFS, p, null, &"") == Gate.Status.FAIL) == row[2], "detector: " + name)
		p.body.remove_binding(row[0])
	p.body.primary_family = family

func _legacy_actions() -> void:
	for way in [Method.OIL, Method.SLIP, Method.KEY]:
		var p = current_scene.player
		var body: Body = p.body
		var tool := Catalog.make(&"binding_key") if way == Method.KEY else Catalog.template(&"oil").duplicate()
		_hold(p, tool)
		if way != Method.KEY:
			body.equip_binding(Wrist)
			body.binding_at(Wrist).set_fit(0.55)
		if way == Method.SLIP:
			var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
			trial.inspector._select(Wrist)
			trial.inspector._act(way)
			check(trial.live and p.escape.slip_round != null, "legacy: capture live slip board")
		else:
			check(p.escape.start(Wrist, way, Hand), "legacy: capture tool action")
			p.escape.advance(0.1)
		var saved := State.capture(current_scene)
		# Old wrist cuffs had the same active oil and slip fields as ordinary straps.
		var row: Dictionary = saved.actor.wear[Wrist]
		row.merge({"kind":Kind.HANDCUFFS, "has_lock":true}, true)
		var stamina: float = p.stamina
		if not Slots._can_restore(saved) or not Slots.load_run(self, bytes_to_var(var_to_bytes(saved))):
			check(false, "legacy: load pending handcuff action")
			return
		await scene_changed
		p = current_scene.player
		tool = p.inventory.item_at(Hand)
		check(_fixed(p.body.binding_at(Wrist), Kind.HANDCUFFS) and tool.uses_spent == 0 and p.stamina == stamina, "legacy: restore cuff without charging")
		if way == Method.KEY:
			check(p.escape.target == p.body.binding_at(Wrist) and p.escape.method == Method.KEY, "legacy: valid key use continues")
			p.escape.advance(20.0)
			check(not p.body.is_worn(Wrist) and tool.uses_spent == 1, "legacy: finish unlock once")
		else:
			check(not p.escape.target and not current_scene.get_node("Overlay/Location/StruggleTrial").live, "legacy: cancel obsolete handcuff effort")
			p.inventory.remove_at(Hand)
			if way == Method.OIL: p.body.unlock(Wrist)

func _capture(label: String) -> void:
	if OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name() == "headless": return
	await create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + label)

func _fitting(hud, kind: Binding.Kind, point: StringName, label: String) -> void:
	var sheet = hud.get_node("BodyInspector")
	sheet._open()
	sheet.trial.button_pressed = true
	sheet.region_buttons[sheet.part_region[point]].pressed.emit()
	sheet.points[point].pressed.emit()
	var options = sheet.sample_type
	var matches := 0
	for i in options.item_count:
		if options.get_item_metadata(i).kind == kind:
			matches += 1
			options.select(i)
			options.item_selected.emit(i)
	check(matches == 1 and options.is_visible_in_tree(), "one fitting option")
	check(sheet.studio.model != null and sheet.studio.source.resource_path == Models[kind], "fitting model")
	check(sheet.marks.is_visible_in_tree() and sheet.marks.level == 0 and "无等级" in sheet.marks.tooltip_text, "ungraded fitting preview " + label)
	await _capture(label + "_preview")
	sheet.equip.pressed.emit()
	sheet.trial.button_pressed = false
	check(sheet.marks.is_visible_in_tree() and sheet.marks.level == 0 and sheet.marks.locked, "ungraded worn details " + label)
	check(sheet.preview_lock.visible and not sheet.slip_meter.visible and not sheet.struggle_meter.visible, "locked without durability meters")
	check(not sheet.effort_buttons.visible and sheet.unlock_spell.is_visible_in_tree() and not sheet.tool_row.visible, "only spell when no tool held")
	check(hud.get_node("MagicHUD")._unlock_target() == point, "HUD spell target")
	await _capture(label + "_worn")
	sheet._close()
	check(hud.console.selected_heading.text == Cases[kind][2] and hud.console.equipment_marks.locked, "HUD locked details")
	check(hud.console.equipment_marks.is_visible_in_tree() and hud.console.equipment_marks.level == 0 and
		"无等级" in hud.console.equipment_marks.tooltip_text and hud.console.equipment_meta.text == sheet.names_by_point[point], "ungraded HUD " + label)
	await _capture(label + "_hud")

func _rejections(p, kind: Binding.Kind, point: StringName) -> void:
	var body: Body = p.body
	var item := body.binding_at(point)
	check(_fixed(item, kind) and not item.trait_of("slip_track"), "fitted locked cuffs")
	check(not body.take_off(point), "no bare-handed removal")
	for way in [Method.STRUGGLE, Method.UNTIE, Method.SLIP]:
		check(not item.allows(way, 20) and not p.escape.start(point, way), "blocked method %d" % way)
	var mana: float = p.mana
	for tool in [Catalog.Key.duplicate(), Catalog.make(Catalog.ids("tool")[4]), Catalog.make(Catalog.ids("tool")[5])]:
		_hold(p, tool)
		check(not p.escape.start(point, tool.use_method, Hand), "held " + tool.display_name)
		check(not p.escape.telekinesis.use(Hand, tool, point), "remote " + tool.display_name)
		var held = p.inventory.remove_at(Hand)
		check(tool.uses_spent == 0 and p.mana == mana and held == tool, "no cost " + tool.display_name)
	var neighbor := &"sole" if point == Ankle else &"palm"
	var prior := item.durability
	for way in [Method.STRUGGLE, Method.SLIP]:
		body.equip_binding(neighbor)
		if point == Fingers: check(p.inventory.hand_capacity == 0, "palm and finger block both hands")
		body.binding_at(neighbor).set_fit(0.2)
		check(body.advance_loose_escape(neighbor, way, p.struggle_strength_at, p.dexterity_at, 60.0, false, true) > 0.0, "neighbor escape %d" % way)
		check(body.binding_at(point) == item and item.durability == prior and item.has_lock, "neighbor cannot free cuffs")
		body.take_off(neighbor)

func _hold(p, tool) -> void:
	check(p.inventory.receive(tool, Hand, p.held_height(Hand), p.held_height(Hand)), "hold " + tool.display_name)

func _unlock(p, sheet, kind: Binding.Kind, point: StringName, label: String) -> void:
	var key := Catalog.make(&"binding_key")
	_hold(p, key)
	check(p.escape.start(point, Method.KEY, Hand), "begin unlocking")
	p.escape.advance(0.1)
	p.escape.cancel()
	check(key.uses_spent == 0 and _fixed(p.body.binding_at(point), kind), "cancel preserves key and lock")
	sheet._open()
	sheet._select(point)
	var button = sheet.tool_buttons[Hand]
	check(button.is_visible_in_tree() and sheet.unlock_spell.is_visible_in_tree(), "key alongside unlock spell")
	await _capture(label + "_key")
	button.pressed.emit()
	check(p.escape.target == p.body.binding_at(point), "inspector starts unlock")
	p.escape.advance(20.0)
	check(not p.body.is_worn(point) and key.uses_spent == 1 and p.inventory.item_at(Hand) == null, "remove and spend one key")
	sheet._close()
	check(p.inventory.hand_capacity == 2 and p.PERCEPTION.best_method(p.body) == Spell.Method.HANDS, "restore hands and casting")

func _unlock_spells(p, kind: Binding.Kind, point: StringName) -> void:
	var body: Body = p.body
	for spell in [p.UNLOCK, p.Talents.REMOTE]:
		p._advance_cooldowns(p.cooldown_left(spell))
		body.equip_binding(point, kind)
		var item := body.binding_at(point)
		p.mana = 100.0
		var mana: float = p.mana
		if kind == Cuff and spell == p.UNLOCK:
			check(p.cast_spell(spell,point) == Spell.Result.NO_TARGET and p.mana == mana and item.has_lock, "finger cuffs block contact without spending mana")
			check(body.unlock(point), "remove finger cuffs before next spell")
			continue
		var price: int = 45 if kind == Cuff else 30
		check(p.unlock_cost(spell,point) == price, "quote contact or ranged cuff cost")
		body.equip_binding(&"mouth", Kind.BALL_GAG, true)
		check(p.cast_spell(spell, point) == Spell.Result.NO_METHOD and p.mana == mana, "blocked mouth cannot chant")
		body.equip_binding(&"mouth", Kind.BALL_GAG)
		# Same high roll as verify_bit_gag, against the ordinary gag's 50% chance.
		p.spell_rng.seed = 1012
		check(p.cast_spell(spell, point) == Spell.Result.STARTED and p.casting == spell, "begin fallible unlock")
		if p.casting: p._advance_cast(20.0)
		check(body.binding_at(point) == item and item.has_lock and p.mana == mana - price, "failed unlock still costs mana")
		body.take_off(&"mouth")
		p.mana = price - 1
		check(p.cast_spell(spell, point) == Spell.Result.NO_MANA and p.mana == price - 1, "insufficient mana")
		p.mana = price
		mana = p.mana
		check(spell.mana_cost == 30 and spell.best_method(body) == Spell.Method.MOUTH and p.cast_spell(spell, point) == Spell.Result.STARTED, "chant with exactly the quoted unlock cost")
		if p.casting: p._advance_cast(20.0)
		check(not body.is_worn(point) and not item.has_lock and p.mana == mana - price, "successful spell removes cuff")
	p.mana = 100.0

func _picks(p, kind: Binding.Kind, point: StringName) -> void:
	var body: Body = p.body
	body.equip_binding(point, kind)
	var original: int = p.build.points.y
	p.build.points.y = 5
	var wire := Loot.stocked("wire/0",p.build.points.y)
	_hold(p, wire)
	for spent in 4:
		var cancel := spent == 0
		check(p.escape.start(point, Method.PICK, Hand), "begin wire trial")
		p.escape.advance(0.1)
		var trial = get_first_node_in_group(&"active_lockpick")
		if not trial:
			check(false, "wire trial missing")
			return
		check(trial.miss_limit==3, "three misses even with dexterity trait")
		if cancel:
			trial.end(trial.Result.CANCEL)
		else:
			trial._process(2.0)
			for i in trial.miss_limit: trial.strike()
			trial._process(1.0)
		check(_fixed(body.binding_at(point), kind) and wire.uses_spent == spent, "cancel or spend one wire use")
		check(p.inventory.item_at(Hand) == (wire if spent < 3 else null), "wire lasts three failed attempts with trait")
	p.build.points.y = original
	for id in [&"wire", &"spring", &"picks"]:
		var remote: bool = id == &"picks"
		body.equip_binding(point, kind)
		var tool := Catalog.supply(id)
		_hold(p, tool)
		var mana: float = p.mana
		p._advance_cooldowns(maxf(p.control_left(),p.cooldown_left(p.UNLOCK)))
		var started: bool = p.escape.telekinesis.use(Hand, tool, point) if remote else p.escape.start(point, Method.PICK, Hand)
		check(started, "start held or remote pick "+str(id))
		p.escape.advance(0.1)
		var trial = get_first_node_in_group(&"active_lockpick")
		if not trial:
			check(false, "pick trial missing")
			return
		check(trial.level == 2 and trial.zones.size() == 3, "fixed lock difficulty")
		trial._process(2.0)
		for i in trial.zones.size():
			var zone: Vector2 = trial.zones[i]
			trial.phase = (zone.x + zone.y) * 0.5
			trial.strike()
			if i == 0 and kind == Cuff and not remote:
				var saved := State.capture(current_scene)
				if not Slots._can_restore(saved) or not Slots.load_run(self, bytes_to_var(var_to_bytes(saved))):
					check(false, "load pick trial")
					trial.end(trial.Result.CANCEL)
					return
				await scene_changed
				p = current_scene.player
				body = p.body
				tool = p.inventory.item_at(Hand)
				trial = get_first_node_in_group(&"active_lockpick")
				check(trial and trial.hits == 1 and trial.cleared == 1 and tool.uses_spent == 0 and _fixed(body.binding_at(point), kind), "pending pick trial restored")
				if not trial: return
		trial._process(1.0)
		check(not body.is_worn(point) and tool.uses_spent == 1 and p.mana == mana - int(remote), "pick success removes cuff and spends once")
		check(tool.remaining_uses == {&"wire":1,&"spring":3,&"picks":5}[id] and p.inventory.remove_at(Hand) == tool, "remaining pick durability after unlock")
		# The inspector releases the restored trial's input lock on its next tick.
		await physics_frame
		await process_frame

func _guide() -> void:
	var book = load("res://factory/field_guide.gd").new()
	root.add_child(book)
	book._switch_page(Guide.Page.BINDINGS)
	await process_frame
	for kind in Cases:
		book.search.text = Cases[kind][2]
		book._filter(book.search.text)
		check(book.heading.text == book.search.text and book.studio.model != null and book.studio.source.resource_path == Models[kind], "guide model")
		var facts: Dictionary = book.active.facts
		check(book.grades.is_empty() and "开锁" in facts["解除方式"] and not facts.has("滑脱耐久") and not facts.has("初始耐久"), "guide locked facts")
		check(facts.get("等级") == "无等级", "ungraded catalogue fact " + Cases[kind][1])
		# The guide rebuilds its visible facts from the selected variant.
		var shown := false
		for row in book.stats.get_children():
			if row is HBoxContainer and row.get_child_count() == 2 and row.get_child(0).text == "等级":
				var value: Label = row.get_child(1)
				shown = value.is_visible_in_tree() and value.text == "无等级"
		check(shown, "ungraded guide display " + Cases[kind][1])
		await _capture(Cases[kind][1] + "_guide")
	book._close()
	await create_timer(0.4).timeout

func _effects(p, kind: Binding.Kind) -> void:
	var body: Body = p.body
	if kind == Kind.HANDCUFFS:
		check(Effect.WRIST in body.active_effects and body.trait_of("arm_bound") == 2, "handcuff wrist restriction")
	elif kind == Cuff:
		check(Effect.FINGERS in body.active_effects and body.trait_of("arm_bound") == 2 and p.inventory.hand_capacity == 1, "finger restriction and merged hands")
		check(p.PERCEPTION.best_method(body) == Spell.Method.MOUTH, "hands blocked for casting")
	elif kind == Short:
		check(body.trait_of("leg_bound") == 2 and Effect.LEG_HIGH in body.active_effects and not bool(body.trait_of("ankles_together")) and not bool(body.trait_of("feet_bound")), "short ankle spread")
		for neighbor in [&"sole", &"toes", &"mid_calf"]:
			body.equip_binding(neighbor)
			check(body.trait_of("leg_bound") == 2 and not bool(body.trait_of("ankles_together")) and Effect.ANKLE not in body.active_effects, "short ankle closed stance " + neighbor)
			body.take_off(neighbor)
	else:
		check(bool(body.trait_of("ankles_together")) and body.forefoot_binding_count == 0 and Effect.ANKLE in body.active_effects and body.trait_of("leg_bound") == 0, "joined ankle like ordinary strap")
		body.equip_binding(&"mid_calf")
		body.equip_binding(&"mid_thigh")
		check(body.trait_of("leg_bound") == 3, "joint restriction with calf and thigh")
		body.take_off(&"mid_calf")
		body.take_off(&"mid_thigh")

func _no_hands(kind: Binding.Kind, family: Binding.Family) -> void:
	var stage = current_scene
	var p = stage.player
	var body: Body = p.body
	var encounter = stage.get_node("PatrolEncounter")
	# This seed used to roll an incompatible jacket over the finger cuffs.
	body.primary_family = family
	body.equip_binding(Fingers, Cuff)
	body.equip_binding(Ankle, kind)
	body.equip_binding(&"palm")
	check(p.inventory.hand_capacity == 0 and not p.escape.can_start(Fingers, Method.KEY, Hand), "both hand slots unavailable")
	var drop = stage.GroundPickup.new()
	stage.get_node("GroundItems").add_child(drop)
	drop.global_position = p.global_position + Vector2(32, 0)
	drop.stock(Catalog.make(&"binding_key"), p.support_height_at)
	stage._register_ground(drop)
	await physics_frame
	var key = drop.item
	var control = p.escape.telekinesis
	var mana: float = p.mana
	p.mana = 0
	check(not control.use(drop, key, Fingers) and key.uses_spent == 0, "ground key requires mana")
	p.mana = mana
	check(control.use(drop, key, Fingers), "apply visible ground key without hands")
	p.escape.advance(20.0)
	check(not body.is_worn(Fingers) and key.uses_spent == 1 and p.mana == mana - 2 and p.inventory.hand_capacity == 1, "recover one hand with ground key")
	await physics_frame
	p.apply_fitted_posture(p.Posture.SITTING, p.global_position)
	_hold(p, Catalog.make(&"binding_key"))
	check(p.escape.start(Ankle, Method.KEY, Hand), "seated ankle reach with one free hand")
	p.escape.advance(20.0)
	check(not body.is_worn(Ankle), "free ankles with recovered hand")
	p.apply_fitted_posture(p.Posture.STANDING, p.global_position)
	body.equip_binding(Fingers, Cuff)
	body.equip_binding(Ankle, kind)
	encounter._remember_loadout()
	var site = stage.crevices[0]
	site.global_position = p.global_position + Vector2(12, 0)
	site.height = Loot.Item.Height.MEDIUM
	var feet = p.Inventory.Slot.FEET
	key = Catalog.make(&"master_key")
	check(p.inventory.receive(key, feet, p.held_height(feet), p.held_height(feet)), "hold key with feet")
	p._advance_cooldowns(maxf(p.control_left(),p.cooldown_left(p.UNLOCK)))
	check(control.use(feet, key, site) and site.item == key, "install key with telekinesis")
	p.marker.global_rotation = PI / 2.0
	check(not p.escape.can_start(Fingers, Method.KEY, p.escape.WALL_SOURCE), "cannot reach in front")
	p.marker.global_rotation = -PI / 2.0
	check(stage.nearby_crevice() == site and site.tool_at(p, Fingers) == key, "reach installed key behind")
	check(p.escape.start(Fingers, Method.KEY, p.escape.WALL_SOURCE), "use wall key without hands")
	p.escape.advance(20.0)
	check(not body.is_worn(Fingers) and not site.item and key.uses_spent == 1, "wall key spent")
	encounter._inspection_result()
	check(_fixed(body.binding_at(Fingers), Cuff) and _fixed(body.binding_at(Ankle), kind), "inspection restores missing cuffs and reinforces")
	encounter.rng.seed = 5
	encounter.alert.value = 70
	encounter.apply_custody()
	check(_fixed(body.binding_at(Fingers), Cuff) and _fixed(body.binding_at(Ankle), kind), "high alert custody preserves both shackles")
	if family == Family.LEATHER:
		check(not body.wearing_jacket() and body.covered_by_armbinder(Fingers), "custody selects a compatible sleeve over cuffs")
		body.equip_binding(&"armbinder", Binding.Kind.JACKET)
		check(body.wearing_jacket() and not body.is_worn(Fingers) and _fixed(body.binding_at(Ankle), kind), "explicit jacket replaces only the inner hand cuff")

func _check_strength(p) -> void:
	var body: Body = p.body
	body.equip_binding(Fingers, Cuff)
	body.equip_binding(&"toes", Kind.TOE_CUFFS)
	var family := body.primary_family
	body.primary_family = Family.LEATHER
	body.equip_binding(Ankle, Kind.LEATHER_ANKLE_CUFFS)
	check(body.is_worn(Fingers) and body.is_worn(&"toes") and body.is_worn(Ankle) and p.strength == 5, "light cuffs preserve strength")
	body.remove_binding(Ankle)
	body.primary_family = family
	body.equip_binding(Wrist, Kind.HANDCUFFS)
	check(p.strength == 4 and p.stamina_limit == 120, "wrist penalty reduces base stamina")
	body.equip_binding(Ankle, Joined)
	check(p.strength == 3 and p.current_strength == 3 and p.stamina_limit == 115, "metal wrist and ankle penalties stack")
	p.strength = 1
	check(p.strength == 0 and p.build.points.x == 1, "strength floor preserves talent")
	p.strength = 5
	for point in [Fingers, &"toes", Ankle, Wrist]: body.remove_binding(point)
	check(p.strength == 5 and p.stamina_limit == 125, "strength recovers on removal")

func run() -> void:
	_legacy()
	_roll_rates()
	for family in [Family.LEATHER, Family.ROPE]:
		for point in [Wrist, Fingers, Ankle]:
			_pool(family, point)
	var stage = load(Slots.DEBUG_MAP).instantiate()
	stage.get_node("Player").build.points = Vector3i(5, 3, 4)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	_check_strength(stage.player)
	for kind in Cases:
		var point: StringName = Cases[kind][0]
		var label: String = Cases[kind][1]
		var hud = current_scene.get_node("Overlay/Location")
		var p = current_scene.player
		await _fitting(hud, kind, point, label)
		if not _fixed(p.body.binding_at(point), kind):
			check(false, "unable to equip " + label)
			quit(1)
			return
		_effects(p, kind)
		_rejections(p, kind, point)
		var saved := State.capture(current_scene)
		var altered: Dictionary = saved.actor.wear[point].duplicate()
		altered.merge({"has_lock":false, "advanced":true, "navy":true, "level":4}, true)
		check(_fixed(State._binding(altered), kind), "invalid saved lock and grade cannot override shackles")
		await _unlock(p, hud.get_node("BodyInspector"), kind, point, label)
		if not Slots._can_restore(saved) or not Slots.load_run(self, bytes_to_var(var_to_bytes(saved))):
			check(false, "load " + label)
			quit(1)
			return
		await scene_changed
		await physics_frame
		p = current_scene.player
		check(_fixed(p.body.binding_at(point), kind), "restored locked " + label)
		check(p.strength == (5 if kind in [Cuff, Stocks] else 4), "restored strength " + label)
		_effects(p, kind)
		var master := Catalog.make(&"master_key")
		_hold(p, master)
		p._advance_cooldowns(maxf(p.control_left(),p.cooldown_left(p.UNLOCK)))
		check(p.escape.telekinesis.use(Hand, master, point), "remote master key")
		p.escape.advance(20.0)
		check(p.strength == 5, "unlock restores strength " + label)
		check(not p.body.is_worn(point) and master.uses_spent == 1 and p.inventory.hand_capacity == 2, "remote master key spent")
		await physics_frame
		_unlock_spells(p, kind, point)
		await _picks(p, kind, point)
		await physics_frame
	var p = current_scene.player
	var menu = current_scene.get_node("Overlay/Location/PauseMenu")
	menu.open_menu()
	menu.open_console.pressed.emit()
	for kind in Cases:
		var switches = menu.switches.filter(func(button): return button.get_meta(&"kind") == kind)
		check(switches.size() == 1, "single console entry")
		if switches:
			var point: StringName = Cases[kind][0]
			switches[0].button_pressed = true
			check(_fixed(p.body.binding_at(point), kind), "console sample")
			switches[0].button_pressed = false
			check(not p.body.is_worn(point), "console removes sample")
	menu._resume()
	p.body.equip_binding(&"wrist", Kind.HANDCUFFS)
	p._advance_cooldowns(maxf(p.control_left(),p.cooldown_left(p.UNLOCK)))
	check(p.cast_spell(p.UNLOCK, &"wrist") == Spell.Result.STARTED, "legacy handcuff spell")
	p._advance_cast(20.0)
	check(not p.body.is_worn(&"wrist"), "legacy handcuffs still removable by spell")
	check(is_equal_approx(p.cooldown_left(p.UNLOCK), p.skill_cooldown(30.0)), "unlock starts a 30 second base cooldown")
	_detector(p)
	await _legacy_actions()
	for kind in [Short, Joined]:
		for family in [Family.ROPE, Family.LEATHER]:
			change_scene_to_file(Slots.DEBUG_MAP)
			await scene_changed
			await physics_frame
			await _no_hands(kind,family)
	await create_timer(0.5).timeout
	unload_current_scene()
	await create_timer(0.5).timeout
	await _guide()
	print("METAL CUFFS ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
