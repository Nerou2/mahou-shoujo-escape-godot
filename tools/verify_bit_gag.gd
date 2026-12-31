extends "res://tools/verify_touch.gd"

const Slots := preload("res://factory/save_slots.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Spell := preload("res://player/spell.gd")
const Kind := State.Binding.Kind
const Mouth := &"mouth"

func _capture(label: String) -> void:
	if OS.get_cmdline_user_args().is_empty(): return
	await create_timer(2.5 if label in ["before", "equipped"] else 0.25).timeout
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + label)

func _odds(spell: Spell, method: Spell.Method, percent: int) -> void:
	var p = current_scene.player
	var readout = current_scene.get_node("Overlay/Location/MagicHUD").spell_readout(spell)
	var label := "%s at %d%%" % [spell.resource_name, percent]
	check(readout.method == method and readout.odds.text == "%d%%" % percent, "HUD " + label)
	check(spell.best_method(p.body) == method and is_equal_approx(p.cast_chance(spell, method), percent * 0.01), "cast " + label)

func _cast_pair(spell: Spell, fail_seed: int, pass_seed: int) -> void:
	var p = current_scene.player
	var unlock: bool = spell == p.UNLOCK
	if unlock: check(p.body.add_lock(Mouth), "lock bit")
	for roll in [fail_seed, pass_seed]:
		var success: bool = roll == pass_seed
		p.mana = 100.0
		p.spell_rng.seed = roll
		check(p.cast_spell(spell, Mouth if unlock else &"") == Spell.Result.STARTED, "begin " + spell.resource_name)
		if not p.casting: return
		p._advance_cast(20.0)
		check(not p.casting and p.mana == 100.0 - spell.mana_cost, "pay once " + spell.resource_name)
		var applied: bool = not p.body.binding_at(Mouth).has_lock if unlock else p.invisible_left > 0.0
		check(applied == success, "effect %s seed %d" % [spell.resource_name, roll])

func _spells(p) -> void:
	_odds(p.UNLOCK, Spell.Method.MOUTH, 80)
	_odds(p.Talents.INVISIBLE, Spell.Method.BOTH, 80)
	_odds(p.PERCEPTION, Spell.Method.HANDS, 100)
	# Godot 4.7 rolls just above and just below 80% and 30% respectively.
	_cast_pair(p.UNLOCK, 1012, 138)
	p.body.equip_binding(&"palm")
	_odds(p.PERCEPTION, Spell.Method.MOUTH, 80)
	_odds(p.Talents.INVISIBLE, Spell.Method.NONE, 0)
	check(p.cast_spell(p.Talents.INVISIBLE) == Spell.Result.NO_METHOD, "hand method remains blocked")
	p.body.take_off(&"palm")
	p.pleasure.value = 50
	_odds(p.BOLT, Spell.Method.HANDS, 100)
	p.pleasure.value = 75
	_odds(p.Talents.INVISIBLE, Spell.Method.BOTH, 30)
	_cast_pair(p.Talents.INVISIBLE, 241, 44)
	p.pleasure.value = 91
	_odds(p.UNLOCK, Spell.Method.MOUTH, 0)
	p.magic_proficiency = 10
	_odds(p.UNLOCK, Spell.Method.MOUTH, 30)
	p.pleasure.value = 0
	_odds(p.PERCEPTION, Spell.Method.HANDS, 100)
	p.magic_proficiency = p.build.points.z

func _other_gags(p, panel, bit: Texture2D) -> void:
	check(Kind.BALL_GAG == 2 and Kind.HARNESS_GAG == 6, "legacy mouth save IDs")
	for kind in [Kind.BALL_GAG, Kind.HARNESS_GAG]:
		p.body.equip_binding(Mouth, kind)
		check(panel.gag.visible and panel.gag.texture != bit, "legacy portrait %d" % kind)
		_odds(p.UNLOCK, Spell.Method.MOUTH, 50)
		_odds(p.Talents.INVISIBLE, Spell.Method.BOTH, 50)
		_odds(p.PERCEPTION, Spell.Method.HANDS, 100)
		p.body.equip_binding(Mouth, kind, true)
		_odds(p.UNLOCK, Spell.Method.NONE, 0)
		_odds(p.Talents.INVISIBLE, Spell.Method.NONE, 0)
		p.body.binding_at(Mouth).set_fit(0.5)
		p.body.durability_changed.emit()
		_odds(p.UNLOCK, Spell.Method.MOUTH, 25)

func _new_mouth_gear(p, panel) -> void:
	const Effect := preload("res://player/status_effect.gd").Id.BREATHLESS
	const Guide := preload("res://factory/guide_catalog.gd")
	var gear := Guide.entries(Guide.Page.BINDINGS)
	var effects := Guide.entries(Guide.Page.EFFECTS)
	check(effects.any(func(e): return e.title == "呼吸不畅" and e.icon != null), "breathless guide")
	for kind in [Kind.X_GAG, Kind.OPENER, Kind.CLOTH_WAD]:
		p.body.equip_binding(Mouth, kind)
		var item = p.body.binding_at(Mouth)
		var tape: bool = kind == Kind.X_GAG
		check(gear.any(func(e): return e.title == item.display_name), "mouth guide")
		check(item.kind == kind and item.level == (1 if tape else 2 if kind == Kind.CLOTH_WAD else 3), "mouth grade")
		check(not p.inventory.slot_enabled(p.Inventory.Slot.MOUTH), "mouth sealed")
		check(panel.gag.visible and panel.gag.texture.resource_name == item.display_name, "mouth portrait")
		_odds(p.UNLOCK, Spell.Method.MOUTH, 80 if tape else 50)
		_odds(p.PERCEPTION, Spell.Method.HANDS, 100)
	for kind in [Kind.BALL_GAG, Kind.HARNESS_GAG]:
		p.body.equip_binding(Mouth, kind)
		p.stamina = 20.0
		p.recover_stamina(1.0)
		var normal: float = p.stamina - 20.0
		p.body.equip_binding(Mouth, kind, true)
		p.stamina = 20.0
		p.recover_stamina(1.0)
		check(normal > 0 and is_equal_approx(p.stamina - 20.0, normal * 0.6), "breathless recovery")
		check(Effect in p.body.active_effects, "breathless applied")
		p.body.equip_binding(Mouth, kind)
		check(Effect not in p.body.active_effects, "breathless variant reset")
		p.body.equip_binding(Mouth, kind, true)
		p.body.take_off(Mouth)
		p.stamina = 20.0
		p.recover_stamina(1.0)
		check(Effect not in p.body.active_effects and is_equal_approx(p.stamina - 20.0, normal), "breathless cleared")
	p.stamina = 100.0

func _muzzle(p, panel, sheet) -> void:
	const Cover := State.Binding.MUZZLE
	const Method := State.Binding.Method
	const Run := preload("res://factory/run_state.gd")
	const Effect := preload("res://player/status_effect.gd").Id.BREATHLESS
	var body = p.body
	body.equip_binding(Mouth,Kind.CLOTH_WAD)
	check(bool(body.trait_of("breathless")) and Effect in body.active_effects, "cloth wad breathing")
	p.stamina = 20.0
	p.recover_stamina(1.0)
	var reduced: float = p.stamina - 20.0
	body.take_off(Mouth)
	p.stamina = 20.0
	p.recover_stamina(1.0)
	check(not bool(body.trait_of("breathless")) and is_equal_approx(reduced, (p.stamina - 20.0)*0.6), "cloth wad recovery ratio")
	p.stamina = 100.0
	body.equip_binding(Cover)
	check(not body.is_worn(Cover), "no muzzle alone")
	body.equip_binding(Mouth, Kind.BALL_GAG)
	body.equip_binding(Cover)
	check(not body.is_worn(Cover), "no muzzle on ordinary gag")
	for variant in [false,true]:
		body.equip_binding(Mouth, Kind.HARNESS_GAG, variant)
		var base = body.binding_at(Mouth)
		sheet.trial.button_pressed = true
		sheet._select(Cover)
		check(not body.is_worn(Cover) and sheet.selected == Cover and "体力恢复 −40%" in sheet.notes.text, "muzzle preview recovery note")
		sheet.trial.button_pressed = false
		body.equip_binding(Cover)
		var cover = body.binding_at(Cover)
		check(cover != null and cover.level == base.level, "muzzle matches harness")
		if not cover: return
		check(panel.gag.texture.resource_name == "口套", "muzzle art")
		check(body.active_effects.count(Effect) == 1 and bool(body.trait_of("breathless")), "single breathing penalty")
		check(body.allows_active(cover,Method.CUT) and not body.allows_active(cover,Method.STRUGGLE), "tight muzzle allows cutting only vs struggle")
		cover.slip_durability = cover.initial_for(Method.SLIP)*0.5
		body.settle_equipment(false)
		check(body.muzzle_factor() == 0.5 and bool(body.trait_of("breathless")) == variant and (Effect in body.active_effects) == variant, "slip loosens muzzle independently")
		for i in 4:
			body.set_sample_fit(Cover, 100 - i*25)
			check(p.escape.can_start(Cover,Method.STRUGGLE) == (i > 0), "muzzle gate %d" % i)
			check(is_equal_approx(body._struggle_factor(cover), i*0.25), "muzzle struggle factor %d" % i)
			check(bool(body.trait_of("breathless")) == (variant or i < 2) and (Effect in body.active_effects) == bool(body.trait_of("breathless")), "muzzle breathing %d" % i)
			sheet._select(Cover)
			check(("体力恢复 −40%" in sheet.notes.text) == (i < 2), "muzzle recovery note %d" % i)
			check(p.escape.can_start(Mouth,Method.STRUGGLE) == (i > 0), "gag interaction %d" % i)
			check(body.allows_active(base,Method.STRUGGLE) == (i > 0), "gag gate %d" % i)
			check(is_equal_approx(body._struggle_factor(base), i*0.25), "gag struggle factor %d" % i)
		var data := Run._actor(p)
		check(Slots._valid_bindings(data,data.wear), "muzzle save")
		var bad: Dictionary = data.wear.duplicate(true)
		bad.erase(Mouth)
		check(not Slots._valid_bindings(data,bad), "orphan muzzle rejected")
		body.apply_tool(Cover,Method.CUT,1.0)
		check(not body.is_worn(Cover) and body.binding_at(Mouth) == base and bool(body.trait_of("breathless")) == variant, "muzzle cut alone")
		Run._restore_actor(p,data)
		check(body.is_worn(Cover) and body.muzzle_factor() == 0.75, "muzzle restored")
		body.take_off(Mouth)
		check(not body.is_worn(Cover) and not bool(body.trait_of("breathless")), "muzzle follows gag")
	body.equip_binding(Mouth, Kind.HARNESS_GAG)
	body.equip_binding(Cover)
	body.equip_binding(Mouth, Kind.BIT_GAG)
	check(not body.is_worn(Cover) and not bool(body.trait_of("breathless")), "muzzle removed on replacement")
	body.take_off(Mouth)

func _harness(p, panel) -> void:
	const Art := preload("res://factory/art/portrait_harness_mouth.tres")
	var body = p.body
	body.equip_binding(&"eyes")
	var blindfold = body.binding_at(&"eyes")
	for kind in [Kind.HARNESS_BIT, Kind.HARNESS_OPENER, Kind.HARNESS_PLUG]:
		body.equip_binding(Mouth, kind)
		var frame := &"bit" if kind == Kind.HARNESS_BIT else (&"opener" if kind == Kind.HARNESS_OPENER else &"plug")
		check(panel.gag.texture == Art.get_frame_texture(frame, 0) and panel.blindfold.texture == Art.get_frame_texture(&"blindfold", 0), "harness: fitted face %d" % kind)
		check(body.harness_secures_blindfold(blindfold) and not body.has_harness_gag(), "harness: fixes blindfold without muzzle mount")
		check(body.take_off(Mouth) and not body.harness_secures_blindfold(blindfold), "harness: releases blindfold")
	body.take_off(&"eyes")

func _plug(p, panel, sheet, kind: int, grade: int) -> void:
	const Core := State.Binding.PLUG_CORE
	const Method := State.Binding.Method
	const Run := preload("res://factory/run_state.gd")
	var art := preload("res://factory/art/portrait_harness_mouth.tres") if kind == Kind.HARNESS_PLUG else preload("res://factory/art/portrait_mouth_plug.tres")
	var body = p.body
	body.equip_binding(Mouth, kind)
	var plug = body.binding_at(Mouth)
	var worn_count: int = body.worn_restraints
	var core = body.binding_at(Core)
	check(plug.level == grade and plug.durability == 108.0 and core != null, "level %d plug with core" % grade)
	if not core: return
	check(core.durability == 43.0 and not core.trait_of("slip_track") and not core.trait_of("lockable"), "core durability")
	check(panel.gag.texture == art.get_frame_texture(&"plug",0) and bool(body.trait_of("breathless")) and plug.trait_of("deep_gag"), "silver plug")
	_odds(p.UNLOCK, Spell.Method.NONE, 0)
	for way in Method.values():
		check(core.allows(way) == (way == Method.STRUGGLE), "core method %d" % way)
	body.apply_tool(Core,Method.CUT,1.0)
	check(not body.take_off(Core) and core.durability == 43.0, "no removal shortcut")
	sheet._select(Core)
	check(body.add_lock(Mouth) and p.escape.can_start(Core,Method.STRUGGLE) and not sheet.struggle.disabled and sheet.struggle.tooltip_text.is_empty(), "plug: outer lock permits core struggle")
	check(body.unlock(Mouth) and p.escape.can_start(Core,Method.STRUGGLE), "plug: unlocked body also permits core struggle")
	core.receive_escape_damage(28.8, Method.STRUGGLE, true)
	body.settle_equipment(false)
	check(body.add_lock(Mouth), "plug: lock outer body with loose core")
	var data := Run._actor(p)
	check(Slots._valid_bindings(data,data.wear), "plug save")
	var bad: Dictionary = data.wear.duplicate(true)
	bad.erase(Mouth)
	check(not Slots._valid_bindings(data,bad), "orphan core rejected")
	Run._restore_actor(p,data)
	plug = body.binding_at(Mouth)
	check(plug.has_lock and p.escape.can_start(Core,Method.STRUGGLE) and is_equal_approx(body.binding_at(Core).durability,14.2), "plug: restored outer lock and independent core wear")
	check(body.unlock(Mouth), "unlock restored plug")
	check(p.escape.start(Core,Method.STRUGGLE), "start core struggle")
	check(body.add_lock(Mouth), "relock during struggle")
	p.escape.advance(0.2)
	check(p.escape.target == body.binding_at(Core) and plug.has_lock, "plug: relock leaves core struggle active")
	p.escape.advance(120.0)
	check(body.worn_restraints == worn_count, "core does not add walking penalty")
	check(not body.is_worn(Core) and body.binding_at(Mouth) == plug and plug.has_lock and plug.durability == 108.0, "core releases alone with exterior still locked")
	check(panel.gag.texture == art.get_frame_texture(&"plug",1) and not bool(body.trait_of("breathless")) and not plug.trait_of("deep_gag"), "open plug")
	_odds(p.UNLOCK, Spell.Method.MOUTH, 50)
	Run._restore_actor(p,Run._actor(p))
	check(not body.is_worn(Core) and body.binding_at(Mouth).plug_open and body.binding_at(Mouth).has_lock and not bool(body.trait_of("breathless")), "open plug persists with exterior locked")
	check(not body.take_off(Mouth) and body.unlock(Mouth), "plug: outer lock still holds after the core is removed")
	body.take_off(Mouth)
	body.equip_binding(Mouth,kind)
	check(body.is_worn(Core) and body.take_off(Mouth) and not body.is_worn(Core), "core follows plug removal")

func _soft_mouthpieces() -> void:
	var body := Alert.Body.new()
	root.add_child(body)
	var rules := Alert.new()
	for kind in [Kind.CLOTH_GAG, Kind.CLOTH_WAD, Kind.X_GAG]:
		body.equip_binding(Mouth, kind, false, true)
		var item := body.binding_at(Mouth)
		check(item.kind == kind and not item.has_lock and not body.add_lock(Mouth), "mouth: reject forced and manual locks %d" % kind)
		body.reinforce_all()
		check(not item.has_lock and not item.allows(Method.KEY) and not item.allows(Method.PICK) and item.allows(Method.UNTIE), "mouth: patrol cannot lock %d" % kind)
		check(Guide.binding_facts(item)["锁扣"] == "不可上锁", "mouth: guide lock state %d" % kind)
		rules.head_trap(body)
		var gag := body.binding_at(Mouth)
		check(gag.kind == Kind.BALL_GAG and gag.has_lock, "mouth: low-alert trap replaces non-lockable gear %d" % kind)
	body.free()

func _random_gear() -> void:
	var body := Alert.Body.new()
	root.add_child(body)
	# Leave only the mouth vacant. The candidate pool can then be tested without relying on its order.
	for point in Alert.Body.LIMBS[0] + Alert.Body.LIMBS[1] + [&"neck", &"eyes", &"vagina_outer", &"nipples"]:
		body.equip_binding(point)
	# Isolate the target site from equipment draws.
	body.equip_binding(&"nipples",Kind.VIBRATION_RING)
	for i in Alert.Binding.EGG_SLOTS.size(): body.equip_egg(&"anus_inner")
	check(body.equip_beads() and body.equip_wand(2) and body.equip_insert(2), "fill accessory slots for mouth rolls")
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1215
	for alert in [0, 20, 39, 40, 69, 70]:
		rules.value = alert
		if alert == 70:
			body.equip_binding(Mouth)
			check(rules.add_random(body, rng, true) == Alert.Binding.TAPE_OUTER, "drone fills the high-alert outer wrap")
			body.equip_binding(&"armbinder")
			body.remove_binding(Mouth)
		check(rules.add_random(body, rng, true) == Mouth, "drone fills vacant mouth %d" % alert)
		var gag := body.binding_at(Mouth)
		if alert < 40:
			check(gag.kind == Kind.BALL_GAG and gag.level == 2, "basic drone gag")
		elif alert < 70:
			check(gag.kind == Kind.HARNESS_GAG or (gag.kind == Kind.BALL_GAG and gag.dildo_gag), "medium drone gag")
		else:
			check(gag.kind == Kind.HARNESS_GAG and gag.dildo_gag, "high drone gag")
		body.remove_binding(&"eyes")
		var site := rules.add_random(body, rng, true)
		if alert < 20:
			check(site == &"", "no drone blindfold below 20")
			body.equip_binding(&"eyes")
		else:
			check(site == &"eyes" and body.binding_at(site).level == (4 if alert >= 70 else (3 if alert >= 40 else 2)), "drone blindfold grade")
		check(rules.add_random(body, rng, true) == &"" and body.binding_at(Mouth) == gag, "drone skips occupied sites")
		body.remove_binding(Mouth)
		var kinds := {}
		for i in 128:
			if rules.add_random(body, rng, false) != Mouth: break
			var item := body.binding_at(Mouth)
			kinds[item.kind] = item.level
			body.remove_binding(Mouth)
		if alert < 40:
			check(kinds == {Kind.BALL_GAG: 2, Kind.BIT_GAG: 1, Kind.CLOTH_GAG: 1, Kind.X_GAG: 1, Kind.CLOTH_WAD: 2, Kind.HARNESS_BIT: 2}, "basic random mouth pieces %d" % alert)
		else:
			check(not kinds.has(Kind.HARNESS_BIT), "no low harness at high alert %d" % alert)
			for kind in [Kind.HARNESS_OPENER, Kind.HARNESS_PLUG]:
				check(kinds.get(kind, 0) == (4 if alert >= 70 else 0), "top harness %d at alert %d" % [kind, alert])
			check(kinds.get(Kind.MOUTH_PLUG, 0) == (3 if alert < 70 else 0), "plug tier %d" % alert)
			check(kinds.get(Kind.OPENER, 0) == (3 if alert < 70 else 0) and not kinds.has(Kind.X_GAG), "opener tier %d" % alert)
			check(kinds.has(Kind.HARNESS_GAG) and not kinds.has(Kind.BIT_GAG) and not kinds.has(Kind.CLOTH_GAG), "high alert mouth pieces %d" % alert)
	body.equip_binding(Mouth, Kind.HARNESS_GAG)
	check(rules.add_random(body,rng,false) == State.Binding.MUZZLE, "box adds muzzle to existing harness")
	check(body.binding_at(State.Binding.MUZZLE).level == 3, "high alert respects harness level")
	body.queue_free()

func _cloth(hud, p) -> void:
	var sheet = hud.get_node("BodyInspector")
	var panel = hud.console.portrait
	sheet._open()
	sheet.trial.button_pressed = true
	sheet.region_buttons[0].pressed.emit()
	sheet.points[Mouth].pressed.emit()
	var options = sheet.sample_type
	var matches := 0
	for i in options.item_count:
		if options.get_item_metadata(i).kind == Kind.CLOTH_GAG:
			matches += 1
			options.select(i)
			options.item_selected.emit(i)
	check(matches == 1 and sheet.selected_name.text == "白布口塞" and sheet.marks.visible and sheet.marks.level == 1, "cloth: single fitting option")
	check(sheet.studio.source == preload("res://items/models/gear/cloth_gag.glb"), "cloth: preview")
	sheet.equip.pressed.emit()
	check(not sheet.add_lock.visible, "cloth: no trial lock action")
	sheet._close()
	var item = p.body.binding_at(Mouth)
	check(item.kind == Kind.CLOTH_GAG and item.level == 1 and item.max_durability == 54 and item.slip_max_durability == 27, "cloth: grade and durability")
	check(not p.inventory.slot_enabled(p.Inventory.Slot.MOUTH), "cloth: mouth blocked")
	_odds(p.UNLOCK, Spell.Method.MOUTH, 80)
	_odds(p.PERCEPTION, Spell.Method.HANDS, 100)
	check(panel.gag.visible and panel.ClothGag in panel.message_face() and not panel.mouth_expression.visible, "cloth: face overlay")
	p.body.equip_binding(&"eyes")
	var trial = hud.get_node("StruggleTrial").portrait
	trial.present(p.body, Mouth)
	check(trial.still.gag.texture == panel.ClothGag and trial.still.blindfold.visible, "cloth: QTE layering")
	check(panel.gag.surface.mesh == panel.WhiteCloth.band(panel.WhiteCloth.FRONT), "cloth: registered mesh")
	for style in 3:
		var preview = panel.UpperRope.new(panel.UpperRope.Front.JAPANESE, style, 2, false, false, false)
		panel.show_equipment(p.body, preview)
		panel.show_facing(p.body, Mouth, panel.Facing.BACK)
		panel._process(0.016)
		check(panel.rear_cloth.visible and panel.rear_cloth.style == style + 1 and panel.rear_cloth.get_parent() == panel.rope_back.surface, "cloth: rear rope %d" % style)
	panel.show_facing(p.body, Mouth, panel.Facing.FRONT)
	panel.show_equipment(p.body)
	check(not panel.rear_cloth.visible and panel.gag.surface.texture == panel.ClothGag, "cloth: back to front")
	await _capture("cloth")
	var saved = State.capture(current_scene)
	await _legacy_cloth_pick(p)
	check(Slots._can_restore(saved) and Slots.load_run(self, bytes_to_var(var_to_bytes(saved))), "cloth: load")
	await scene_changed
	await physics_frame
	var actor = current_scene.player
	var portrait = current_scene.get_node("Overlay/Location").console.portrait
	check(actor.body.binding_at(Mouth).kind == Kind.CLOTH_GAG and portrait.gag.texture == portrait.ClothGag, "cloth: restored")
	check(actor.body.take_off(Mouth) and not portrait.gag.visible and portrait.blindfold.visible, "cloth: remove independently")
	actor.body.equip_binding(Mouth, Kind.CLOTH_GAG)
	for slot in [&"armbinder", &"suit"]:
		actor.body.equip_binding(slot)
		portrait.show_facing(actor.body, slot, portrait.Facing.BACK)
		portrait._process(0.016)
		var source = portrait.suit_back.surface if slot == &"suit" else portrait.armbinder_motion
		var style = portrait.WhiteCloth.SUIT if slot == &"suit" else portrait.WhiteCloth.SLEEVE
		check(portrait.rear_cloth.visible and portrait.rear_cloth.style == style and portrait.rear_cloth.get_parent() == source, "cloth: follow " + slot)
	Alert.new().head_trap(actor.body)
	check(not portrait.rear_cloth.visible, "cloth: hidden on replacement")
	check(actor.body.binding_at(Mouth).kind == Kind.BALL_GAG and actor.body.binding_at(Mouth).has_lock, "cloth: head trap upgrade")

func _legacy_cloth_pick(p) -> void:
	var patrol = current_scene.get_node("PatrolEncounter")
	check(p.body.add_lock(&"eyes"), "cloth: independent blindfold lock")
	# The bit has identical wear and difficulty, so it can supply a live pick trial for the old cloth save.
	const Hand := preload("res://player/inventory.gd").Slot.LEFT_HAND
	var wire := preload("res://items/catalog.gd").supply(&"wire")
	current_scene._seize(false)
	p.body.take_off(&"wrist")
	p.body.equip_binding(Mouth, Kind.BIT_GAG, false, true)
	check(p.inventory.receive(wire, Hand, p.held_height(Hand), p.held_height(Hand)), "cloth: hold wire")
	check(p.escape.start(Mouth, Method.PICK, Hand), "cloth: start pending pick")
	p.escape.advance(0.1)
	patrol._remember_loadout()
	var saved = State.capture(current_scene)
	check(saved.has("pick") and saved.shift.timers._last_locks[Mouth], "cloth: pending pick and lock recorded")
	check(Slots.load_run(self, bytes_to_var(var_to_bytes(saved))), "bit: load valid pick")
	await scene_changed
	check(get_first_node_in_group(&"active_lockpick") and current_scene.player.escape.target == current_scene.player.body.binding_at(Mouth), "bit: resume valid pick")
	saved.actor.wear[Mouth].kind = Kind.CLOTH_GAG
	saved.shift.loadout[Mouth].kind = Kind.CLOTH_GAG
	check(Slots._can_restore(saved) and Slots.load_run(self, bytes_to_var(var_to_bytes(saved))), "cloth: load legacy pick")
	await scene_changed
	var pick = get_first_node_in_group(&"active_lockpick")
	check(not pick and not current_scene.player.escape.target, "cloth: cancel obsolete pick on load")
	if pick: pick.end(pick.Result.CANCEL)
	await physics_frame
	var actor = current_scene.player
	check(actor.body.binding_at(Mouth).kind == Kind.CLOTH_GAG, "cloth: keep old mouthpiece")
	var held = actor.inventory.item_at(Hand)
	check(held and held.supply_id == wire.supply_id and held.uses_spent == 0, "cloth: keep unused wire")
	patrol = current_scene.get_node("PatrolEncounter")
	check(not actor.body.binding_at(Mouth).has_lock and not patrol._last_loadout[Mouth].has_lock and not patrol._last_locks[Mouth], "cloth: drop obsolete locks on load")
	check(actor.body.binding_at(&"eyes").has_lock and patrol._last_locks[&"eyes"], "cloth: retain blindfold lock on load")
	current_scene._seize(false)
	patrol._inspection_result()
	check(patrol._passed_last_check, "cloth: obsolete lock is not an inspection violation")

func _hint(strip, detail: String, label: String) -> void:
	check(strip.caption.visible and strip.caption.text == "施法干扰 · " + detail, "interference %s: %s" % [label, strip.caption.text])

# The INTERFERENCE hover text follows the gag that is actually in effect.
func _interference(p) -> void:
	const Suit := State.Binding.SUIT_FRONT
	const Sealed := "乳胶全身拘束衣Ⅱ型阻止口部施法"
	const Ball := "普通口球 · 口部施法基础成功率 50%"
	const Dildo := "普通假阳具口球阻止口部施法"
	var strip = current_scene.get_node("Overlay/Location/BodyInspector").effects
	var body = p.body
	body.set_sample_worn(Suit, false)
	body.remove_binding(Mouth)
	body.equip_binding(Suit, Kind.LATEX_SUIT_II)
	strip._hover(strip.Id.INTERFERENCE, true)
	_hint(strip, Sealed, "suit II alone")
	body.set_sample_worn(Suit, false)
	check(not strip.caption.visible, "interference closes with suit II")
	body.equip_binding(Mouth, Kind.BALL_GAG)
	strip._hover(strip.Id.INTERFERENCE, true)
	_hint(strip, Ball, "ball gag")
	body.equip_binding(Suit, Kind.LATEX_SUIT_II)
	_hint(strip, Sealed, "suit II over ball gag")
	body.set_sample_worn(Suit, false)
	_hint(strip, Ball, "suit II removed")
	body.equip_binding(Mouth, Kind.BIT_GAG)
	_hint(strip, "口衔 · 口部施法基础成功率 80%", "bit")
	body.equip_binding(Mouth, Kind.CLOTH_GAG)
	_hint(strip, "白布口塞 · 口部施法基础成功率 80%", "cloth")
	body.equip_binding(Mouth, Kind.BALL_GAG, true)
	_hint(strip, Dildo, "tight dildo ball gag")
	current_scene.miracle.transform_now(true)
	check(not strip.caption.visible, "interference closes on transformation")
	current_scene.miracle.finish()
	strip._hover(strip.Id.INTERFERENCE, true)
	_hint(strip, Dildo, "after transformation")
	body.remove_binding(Mouth)
	check(not strip.caption.visible, "interference closes when gag removed")
	strip._hover(strip.Id.INTERFERENCE, false)

func run() -> void:
	_soft_mouthpieces()
	_random_gear()
	var stage = load(Slots.DEBUG_MAP).instantiate()
	stage.get_node("Player").build.points = Vector3i(5, 3, 4)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	var sheet = hud.get_node("BodyInspector")
	var panel = hud.console.portrait
	var p = current_scene.player
	# Keep the same base pose and expression tier on both sides of the comparison.
	p.body.equip_binding(&"wrist")
	panel.set_process(false)
	await _capture("before")
	var base = panel.figure.texture
	sheet._open()
	sheet.trial.button_pressed = true
	sheet.region_buttons[0].pressed.emit()
	sheet.points[Mouth].pressed.emit()
	var options = sheet.sample_type
	var matches := 0
	for i in options.item_count:
		if options.get_item_metadata(i).kind == Kind.BIT_GAG:
			matches += 1
			options.select(i)
			options.item_selected.emit(i)
	check(matches == 1 and options.is_visible_in_tree() and sheet.studio.model != null, "one fitting option with model")
	check(sheet.studio.source == preload("res://items/models/bit_gag.glb"), "bit model")
	check(sheet.selected_name.text == "口衔" and sheet.marks.visible and sheet.marks.level == 1 and "−20%" in sheet.notes.text, "fitting preview")
	await _capture("preview")
	sheet.equip.pressed.emit()
	check(sheet.add_lock.visible, "bit: trial lock action")
	sheet._close()
	var item = p.body.binding_at(Mouth)
	check(item and item.kind == Kind.BIT_GAG and item.level == 1 and not item.dildo_gag, "equip level 1 bit")
	check(not p.inventory.slot_enabled(p.Inventory.Slot.MOUTH), "mouth inventory blocked")
	check(panel.figure.texture == base and panel.gag.visible and not panel.mouth_expression.visible, "same pose with mouth covered")
	var bit: Texture2D = panel.BitGag.get_frame_texture(&"bit", 0)
	check(panel.gag.texture == bit, "bit plate")
	await _capture("equipped")
	var patrol = stage.get_node("PatrolEncounter")
	check(p.body.add_lock(Mouth), "bit: lock before inspection")
	patrol._remember_loadout()
	check(p.body.unlock(Mouth), "bit: open lock before field check")
	patrol.remember_field_changes()
	var saved = State.capture(current_scene)
	# The face plate needs a bound wrist. Free it for the contact casts.
	p.body.take_off(&"wrist")
	_spells(p)
	p.body.equip_binding(&"wrist")
	p.pleasure.value = 60
	check(panel.eye_expression.visible and panel.expression_tier == 3 and not panel.mouth_expression.visible, "eyes change independently")
	check(bit in panel.message_face() and panel.mouth_expression.texture not in panel.message_face(), "message face")
	await _capture("expression")
	p.body.equip_binding(&"eyes")
	p.body.equip_binding(&"neck")
	check(panel.gag.texture == bit and panel.blindfold.visible and panel.collar.visible and not panel.eye_expression.visible, "layered face")
	check(not p.body.harness_secures_blindfold(p.body.binding_at(&"eyes")), "bit does not secure blindfold")
	await _capture("layers")
	p.body.equip_binding(&"suit")
	var trial = hud.get_node("StruggleTrial").portrait
	trial.present(p.body, Mouth)
	check(panel.figure.texture == panel.SuitArt and panel.gag.visible and panel.gag.texture == bit, "suit with bit")
	check(trial.still.gag.visible and trial.still.gag.texture == bit, "trial with bit")
	await _capture("suit")
	check(Slots._can_restore(saved) and Slots.load_run(self, bytes_to_var(var_to_bytes(saved))), "reload bit")
	await scene_changed
	await physics_frame
	p = current_scene.player
	hud = current_scene.get_node("Overlay/Location")
	panel = hud.console.portrait
	check(p.body.binding_at(Mouth).kind == Kind.BIT_GAG and panel.gag.visible and panel.gag.texture == bit, "restored bit")
	patrol = current_scene.get_node("PatrolEncounter")
	check(not p.body.binding_at(Mouth).has_lock and patrol._last_locks[Mouth], "bit: inspection still detects a real unlock after reload")
	_odds(p.UNLOCK, Spell.Method.MOUTH, 80)
	p.body.binding_at(Mouth).set_fit(0.25)
	p.body.durability_changed.emit()
	_odds(p.UNLOCK, Spell.Method.MOUTH, 80)
	check(p.body.take_off(Mouth) and not panel.gag.visible and panel.mouth_expression.visible, "uncover mouth")
	check(p.inventory.slot_enabled(p.Inventory.Slot.MOUTH), "mouth inventory restored")
	_odds(p.UNLOCK, Spell.Method.MOUTH, 100)
	_odds(p.PERCEPTION, Spell.Method.HANDS, 100)
	var menu = hud.get_node("PauseMenu")
	menu.open_menu()
	menu.open_console.pressed.emit()
	var switches = menu.switches.filter(func(button): return button.get_meta(&"kind") == Kind.BIT_GAG)
	check(switches.size() == 1 and switches[0].is_visible_in_tree(), "single bit console entry")
	if switches:
		switches[0].button_pressed = true
		check(p.body.binding_at(Mouth).kind == Kind.BIT_GAG, "console equip")
		switches[0].button_pressed = false
		check(not p.body.is_worn(Mouth), "console remove")
	menu._resume()
	_new_mouth_gear(p, panel)
	_muzzle(p, panel, hud.get_node("BodyInspector"))
	_harness(p, panel)
	_plug(p, panel, hud.get_node("BodyInspector"), Kind.MOUTH_PLUG, 3)
	_plug(p, panel, hud.get_node("BodyInspector"), Kind.HARNESS_PLUG, 4)
	_other_gags(p, panel, bit)
	p.body.take_off(Mouth)
	await _cloth(hud, p)
	_interference(current_scene.player)
	await create_timer(0.5).timeout
	unload_current_scene()
	await create_timer(0.5).timeout
	var book = load("res://factory/field_guide.gd").new()
	root.add_child(book)
	book._switch_page(Guide.Page.BINDINGS)
	await process_frame
	book._filter("口衔")
	check(book.heading.text == "口衔" and book.studio.model != null and book.studio.source == preload("res://items/models/bit_gag.glb"), "guide model")
	await _capture("guide")
	book._filter("白布口塞")
	check(book.heading.text == "白布口塞" and book.studio.source == preload("res://items/models/gear/cloth_gag.glb"), "cloth: guide")
	book._close()
	await create_timer(1.0).timeout
	print("BIT_GAG ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
