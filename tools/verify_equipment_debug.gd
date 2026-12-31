extends "res://tools/verify_upper_rope_ui.gd"

# Keep the real grade logic without writing the player's portrait preferences.
class MemoryPreset extends "res://player/belt_preset.gd":
	func _save() -> void:
		pass

const Upper := Binding.Upper
const Kind := Binding.Kind
var menu
var page

func _escape() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = down
		root.push_input(key, true)
	await process_frame

func _enter() -> void:
	await _escape()
	check(paused and menu.is_visible_in_tree(), "Esc opens pause")
	await _click(menu.open_console)
	check(menu.console.is_visible_in_tree(), "open equipment console")

func _tab(index: int) -> void:
	var tabs: TabBar = menu.console.get_tab_bar()
	if tabs.current_tab != index:
		var at := tabs.global_position + tabs.get_tab_rect(index).get_center()
		finger(0, at, true)
		finger(0, at, false)
		await process_frame
	check(tabs.current_tab == index and root.get_visible_rect().encloses(menu.panel.get_global_rect()), "visible tab %d" % index)

func _mouth_plugs() -> void:
	var head: int = sheet.part_region[&"mouth"]
	await _tab(head)
	var grid := menu.console.get_tab_control(head) as GridContainer
	var zoom := grid.get_node("MouthPlugZoom") as Button
	var first = grid.get_node("MouthPlug1")
	var second = grid.get_node("MouthPlug2")
	check(first.plate.region != second.plate.region and first.plate.margin == second.plate.margin,
			"mouth plugs: distinct plates share portrait registration")
	check(grid.get_global_rect().encloses(first.get_global_rect()) and grid.get_global_rect().encloses(second.get_global_rect())
			and not first.get_global_rect().intersects(second.get_global_rect()), "mouth plugs: previews fit side by side")
	var gag := _switch(menu, &"mouth", Kind.BALL_GAG)
	await _click(gag)
	var worn = body.binding_at(&"mouth")
	var original = panel.gag.texture
	var saved: Dictionary = State.capture(current_scene).actor.wear
	await _click(zoom)
	check(first.zoomed and second.zoomed, "mouth plugs: enlarge both previews")
	await _tab(sheet.part_region[&"wrist"])
	check(not first.is_visible_in_tree() and not second.is_visible_in_tree(), "mouth plugs: head tab only")
	await _tab(head)
	await _click(zoom)
	check(not first.zoomed and not second.zoomed, "mouth plugs: return to both faces")
	check(body.binding_at(&"mouth") == worn and panel.gag.texture == original and State.capture(current_scene).actor.wear == saved,
			"mouth plugs: preview preserves equipped gag, live portrait and saved wear")
	await _click(gag)

func _all_rows() -> void:
	var seen := {}
	for button: CheckBox in menu.switches:
		var slot: StringName = button.get_meta(&"slot")
		var kind: int = button.get_meta(&"kind")
		await _tab(sheet.part_region[slot])
		var key := [slot, kind, button.get_meta(&"dildo_gag")]
		check(not seen.has(key) and slot != &"nipples_outer", "unique row " + str(key))
		seen[key] = true
		if kind == Kind.PRAYER_BAG:
			check(button.disabled, "bag disabled in leather run")
			body.primary_family = Binding.Family.ROPE
			body.equip_upper_rope(Upper.Front.BOX,Upper.Back.PRAYER)
			await process_frame
		if slot == Binding.MUZZLE:
			check(button.disabled,"muzzle requires a harness")
			await _click(_switch(menu,&"mouth",Kind.HARNESS_GAG))
		if Binding.is_chest_rope_at(slot, kind):
			check(button.disabled and button.tooltip_text.contains("大臂上侧"), "chest: missing front anchors")
			tap(button)
			await process_frame
			check(not body.is_worn(slot) and not button.button_pressed, "chest: unavailable row cannot equip")
			await _tab(page.get_index())
			await _click(page.wear)
			await _tab(sheet.part_region[slot])
		await _click(button)
		var item := body.binding_at(slot)
		check(button.button_pressed and item and item.kind == kind and item.dildo_gag == key[2], "equip " + str(key))
		if kind == Kind.PRAYER_ARMBINDER:
			check(not body.take_off(slot) and not body.open_zipper(slot) and body.wearing_prayer_sleeve(), "debug: protected shell remains locked in gameplay")
		if Binding.Traits.of(kind, "nipple_ring") or kind == Kind.LATEX_SUIT:
			check(menu.fit_empty.visible and (not menu.fit_rows.has(slot) or not menu.fit_rows[slot].row.visible),
					"no fit slider for fixed or decorative piece " + slot)
		await _click(button)
		if kind == Kind.PRAYER_BAG:
			check(body.upper_rope and body.upper_rope.back == Upper.Back.PRAYER, "bag leaves inner ropes")
			body.primary_family = Binding.Family.LEATHER
			body.remove_upper_rope()
			await process_frame
		if Binding.is_chest_rope_at(slot, kind):
			check(not body.is_worn(slot) and not panel.upper_rope.chest, "chest: console removes only chest rope")
			await _tab(page.get_index())
			await _click(page.remove)
		if slot == Binding.MUZZLE:
			check(not body.is_worn(slot) and body.has_harness_gag(),"remove muzzle independently")
			await _click(_switch(menu,&"mouth",Kind.HARNESS_GAG))
		check(not button.button_pressed and body._worn.is_empty() and body.active_gear.is_empty(), "remove " + str(key))
	await _tab(sheet.part_region[Binding.INSERT])
	await _click(menu.insert_button)
	check(body.is_worn(Binding.INSERT) and menu.insert_button.disabled, "debug insert button")
	await _click(menu.egg_buttons[Binding.INSERT])
	check(body.egg_slots(Binding.INSERT).size()==1 and body.is_worn(Binding.INSERT),"debug independent egg")
	await _click(menu.egg_buttons[Binding.EGG_SLOTS[0]])
	check(body.take_off(Binding.INSERT) and body._worn.is_empty(),"debug insert cleanup")
	await _click(menu.classic_insert_button)
	check(body.is_worn(Binding.INSERT) and body.binding_at(Binding.INSERT).kind == Kind.CLASSIC_INSERT and menu.insert_button.disabled,"classic insert shares slot")
	check(body.take_off(Binding.INSERT),"classic insert cleanup")
	for kind in [Kind.HARNESS_BIT, Kind.HARNESS_OPENER, Kind.HARNESS_PLUG]:
		check(seen.has([&"mouth", kind, false]), "harness: console row %d" % kind)
	check(seen.size() == 73 and seen.has([&"armbinder", Kind.PRAYER_BAG, false]) and seen.has([&"armbinder", Kind.PRAYER_ARMBINDER, false]) and seen.has([&"neck", Kind.BELL_COLLAR, false]) and seen.has([&"neck", Kind.SHOCK_COLLAR, false]), "four regions include all single-equipment rows and both tape forms")
	check(seen.has([&"ankle", Kind.ANKLE_STOCKS, false]) and seen.has([Binding.SUIT_FRONT, Kind.LATEX_SUIT_II, false]), "ankle stocks and second suit have dedicated rows")
	print("CONSOLE ROWS ", seen.size())

func _reach_icons() -> void:
	var values := {&"thigh_root": 1, &"sole": 10}
	for slot in values:
		body.set_sensitivity(slot, values[slot])
		body.set_sample_worn(slot, true)
	sheet._select(&"thigh_root")
	await process_frame
	await process_frame
	for slot in values:
		var button: Button = sheet.points[slot]
		var heart: Label = sheet.sensitivity_labels[slot]
		var hand: Rect2 = sheet._hand_rect(slot)
		check(button.is_visible_in_tree() and sheet.reachable_points[slot] and heart.visible and
				heart.text == str(values[slot]), "reach: both marks visible " + slot)
		check(Rect2(Vector2.ZERO, button.size).encloses(hand) and hand.end.x <= heart.position.x and
				button.get_theme_stylebox("normal").get_margin(SIDE_RIGHT) >= button.size.x - hand.position.x,
				"reach: separate text, hand and heart " + slot)
	await _capture("reach-icons")
	for slot in values:
		body.set_sensitivity(slot, 0)
		check(not sheet.sensitivity_labels[slot].visible and sheet.reachable_points[slot] and
				sheet.points[slot].theme_type_variation == &"WornBodySlot", "reach: hand alone " + slot)
		body.take_off(slot)

func _crotch_rope() -> void:
	const Site := &"vagina_outer"
	await _tab(sheet.part_region[Site])
	var rope := _switch(menu, Site, Kind.CROTCH_ROPE)
	var belt := _switch(menu, Site, Kind.CROTCH_BELT)
	var other := Kind.CROTCH_ROPE if body.primary_family == Binding.Family.LEATHER else Kind.CROTCH_BELT
	body.equip_binding(Site, other)
	check(not body.is_worn(Site), "crotch: automatic placement respects run material")
	await _click(belt)
	await _click(rope)
	var item := body.binding_at(Site)
	check(rope.button_pressed and not belt.button_pressed and item == body.binding_at(&"anus") and
			body.active_gear.keys() == [item], "crotch: shared rope replaces belt once")
	menu.fit_rows[Site].slider.value = 65
	check(is_equal_approx(item.durability, item.initial_for(Binding.Method.STRUGGLE) * 0.65), "crotch: fit slider")
	for grade in [1, 2, 0]:
		await _click(menu.sample_grades[grade])
		check(item.level == grade + 2 and item.display_name.ends_with("股绳") and panel.belt.texture is AtlasTexture and
				panel.belt.texture == Portrait.UpperRope.crotch_frame(item.level), "crotch: grade matches portrait")
		check(panel.belt.surface.material.get_shader_parameter(&"waist_y_only") == true, "crotch: standalone Y")
	var saved := State.capture(current_scene)
	check(State.Slots._can_restore(saved) and saved.actor.wear.keys() == [Site] and
			saved.actor.wear[Site].kind == Kind.CROTCH_ROPE, "crotch: single saved piece")
	await _capture("crotch-console")
	check(body.equip_upper_rope(0, 0, item.level, 1.0, true), "crotch: add upper rope")
	check(panel.belt.surface.material.get_shader_parameter(&"waist_y_only") == false, "crotch: restore upper anchor")
	body.remove_upper_rope()
	check(panel.belt.surface.material.get_shader_parameter(&"waist_y_only") == true, "crotch: return to standalone Y")
	await _click(belt)
	check(panel.belt.surface.material.get_shader_parameter(&"waist_y_only") == false, "crotch: no clipping on belt")
	check(not rope.button_pressed and belt.button_pressed and body.binding_at(&"anus").kind == Kind.CROTCH_BELT and
			body.active_gear.size() == 1, "crotch: belt replaces rope once")
	await _click(rope)
	await _click(rope)
	check(body._worn.is_empty() and body.active_gear.is_empty() and not panel.belt.texture, "crotch: remove both sites")

func _chastity_belt() -> void:
	const Site := Binding.CHASTITY
	var belt := _switch(menu, &"vagina_outer", Kind.CROTCH_BELT)
	var sample := _switch(menu, Site, Kind.CHASTITY_BELT)
	var rope := _switch(menu, &"vagina_outer", Kind.CROTCH_ROPE)
	await _tab(sheet.part_region[Site])
	await _click(belt)
	var original := body.binding_at(&"anus")
	await _click(sample)
	var worn := body.binding_at(Site)
	check(worn.kind == Kind.CHASTITY_BELT and worn.display_name == "贞操带" and belt.button_pressed and
			body.binding_at(Binding.CHASTITY_BACK) == worn and body.active_gear.keys() == [original] and
			body.restraint_count == 4 and body.worn_restraints == 2, "chastity: two shared layers")
	check(worn.trait_of("key_only") and worn.has_lock and not worn.trait_of("slip_track") and not worn.allows(Method.CUT) and
			not worn.allows(Method.STRUGGLE) and not body.take_off(Site), "chastity: lock required")
	var layer := panel.chastity_belt
	check(panel.belt.texture and layer.texture == load("res://factory/art/portrait_chastity_belt.tres") and
			layer.texture.atlas == preload("res://factory/art/portrait_chastity_belt.png") and load(sheet.ModelPaths[worn.kind]) is PackedScene, "chastity: independent layer matches details")
	var saved := State.capture(current_scene)
	check(State.Slots._can_restore(saved) and saved.actor.wear.size() == 2 and
			saved.actor.wear[Site].kind == Kind.CHASTITY_BELT, "chastity: one row per layer")
	var row: Dictionary = saved.actor.wear[Site]
	check(not State.Slots._valid_bindings({}, {Site:row, Binding.CHASTITY_BACK:row}) and
			not State.Slots._valid_bindings({}, {&"neck":row}) and State.Slots._valid_bindings({}, {Binding.CHASTITY_BACK:row}, true),
			"chastity: reject duplicates and wrong site, allow detached result at either site")
	State._restore_actor(current_scene.player, saved.actor)
	var restored := body.binding_at(Site)
	check(restored != worn and restored.has_lock and body.binding_at(Binding.CHASTITY_BACK) == restored and
			body.binding_at(&"anus").kind == Kind.CROTCH_BELT, "chastity: restore shared state")
	check(body.unlock(Binding.CHASTITY_BACK) and body.binding_at(Site) == restored and not restored.has_lock, "chastity: unlock leaves belt")
	for grade in [1, 2, 0]:
		await _click(menu.sample_grades[grade])
		check(restored.level == grade + 2 and restored.display_name == "贞操带" and sample.text.ends_with("贞操带"), "chastity: preset keeps name")
	var plate := layer.texture
	var mesh := layer.surface.mesh
	check(plate.region.size == plate.atlas.get_size() and plate.margin.position == Vector2(118, 933),
			"chastity: plate uses the original crop at native size")
	body.set_sample_worn(&"mid_forearm", true, Kind.BELT)
	body.set_sample_worn(&"palm", true, Kind.FINE_BELT)
	check(panel.arms.surface.material == panel.trimmed_harness and layer.texture == plate and
			layer.surface.mesh == mesh and layer.get_index() > panel.belt.get_index() and layer.get_index() > panel.arms.get_index(),
			"chastity: overlay the unchanged plate and trim only the underlying full arm harness")
	body.equip_binding(Binding.SUIT_FRONT)
	check(panel.figure.texture == Portrait.SuitArt and not layer.visible and body.binding_at(Site) == restored,
			"chastity: outer suit hides the plate without removing the belt")
	check(not panel.leg_material.get_shader_parameter(&"fitted_waist"), "chastity: suit keeps its own silhouette")
	check(body.open_zipper(Binding.SUIT_FRONT) and panel.figure.texture == Portrait.BaseArt and
			layer.visible and layer.surface.visible and layer.texture == plate and body.binding_at(Site) == restored,
			"chastity: opening the suit restores the same belt above the harness")
	check(panel.leg_material.get_shader_parameter(&"fitted_waist"), "chastity: restore the fitted silhouette")
	check(not current_scene.player.escape.can_untie(Site), "chastity: bound hands cannot remove")
	for point in [&"mid_forearm", &"palm"]: body.take_off(point)
	check(current_scene.player.escape.can_untie(Site) and body.take_off(Site) and panel.belt.texture and not layer.texture,
			"chastity: removing leaves leather")
	check(not panel.leg_material.get_shader_parameter(&"fitted_waist"), "chastity: leather keeps the normal silhouette")
	await _click(rope)
	await _click(sample)
	check(body.binding_at(&"anus").kind == Kind.CROTCH_ROPE and sample.button_pressed and layer.texture, "chastity: worn over rope")
	check(body.unlock(Site) and body.take_off(Binding.CHASTITY_BACK) and body.take_off(&"anus") and body._worn.is_empty() and
			body.active_gear.is_empty() and not panel.belt.texture and not layer.texture and panel.figure.texture == Portrait.UnboundArt,
			"chastity: removal at second site restores unbound portrait")

func _tape() -> void:
	const Left := Binding.TAPE_HANDS[0]
	const Right := Binding.TAPE_HANDS[1]
	const Outer := Binding.TAPE_OUTER
	const Slot := preload("res://player/inventory.gd").Slot
	var bag = console.bag
	var pair := _switch(menu, Left, Kind.TAPE_SEPARATE)
	var outer := _switch(menu, Outer, Kind.TAPE_TOGETHER)
	var finger := _switch(menu, &"fingers", Kind.FINGER_CUFFS)
	await _tab(sheet.part_region[Left])
	await _click(finger)
	check(pair.disabled and not outer.disabled, "tape: only together can cover cuffs")
	await _click(outer)
	check(finger.disabled and finger.button_pressed and not menu.fit_rows[&"fingers"].row.visible,
			"tape: covered finger cuff stays equipped")
	await _click(outer)
	await _click(finger)
	await _tab(page.get_index())
	await _click(page.back[Upper.Back.JAPANESE])
	await _click(page.wear)
	await _tab(sheet.part_region[Left])
	await _click(outer)
	check(panel.upper_rope.taped and not pair.button_pressed, "tape: outer alone shows both hands wrapped")
	check(console.hud.event_log.entries.back().words == "双手被胶带缠在一起", "tape: both hands together notice")
	await _click(outer)
	check(not panel.upper_rope.taped, "tape: last outer removal clears the rear patch")
	await _click(pair)
	var right := body.binding_at(Right)
	check(console.hud.event_log.entries.back().words == "双手分别缠上了胶带", "tape: pair notice covers both hands")
	check(right and body.binding_at(Left) != right and panel.upper_rope.taped, "tape: two separate pieces and actual rear")
	check(not bag.buttons[Slot.LEFT_HAND].disabled and not bag.buttons[Slot.RIGHT_HAND].visible,
			"tape: one shared hand slot")
	menu.fit_rows[Right].slider.value = 50
	var retained := right.durability
	check(body.binding_at(Left).durability == retained * 2, "tape: independent fit")
	await _click(outer)
	check(pair.disabled and not menu.fit_rows[Right].row.visible and menu.fit_rows[Outer].row.visible,
			"tape: only outer fit accessible")
	check(bag.buttons[Slot.LEFT_HAND].disabled and not bag.buttons[Slot.RIGHT_HAND].visible, "tape: no hand slots")
	await _capture("tape_console")
	await _click(outer)
	await _click(menu.back)
	await _click(menu.resume)
	await _open_trial(false)
	await _click(sheet.region_buttons[sheet.part_region[Left]])
	await _click(sheet.points[&"palm"])
	check(sheet.selected == Left and not sheet.add_lock.visible, "tape: palm redirects to left")
	await _click(flip)
	check(panel.rope_back.surface.material.get_shader_parameter(&"taped"), "tape: shader follows actual pair")
	await _capture("tape_separate")
	await _click(sheet.equip)
	check(not sheet.points[Left].visible and sheet.selected == Right and sheet.notes.text.contains("右手") and not panel.upper_rope.taped,
			"tape: no one-sided addition, focus follows remaining hand")
	check(console.hud.event_log.entries.back().words == "取下了左手的胶带", "tape: left removal notice")
	await _capture("tape_right")
	await _click(sheet.points[Outer])
	await _click(sheet.equip)
	check(panel.rope_back.surface.material.get_shader_parameter(&"taped"), "tape: outer over one hand restores rear patch")
	await _click(sheet.trial)
	await _click(sheet.points[Right])
	check(not sheet.effort_buttons.visible and not sheet.tool_row.visible and not sheet.unlock_spell.visible,
			"tape: covered hand is read-only")
	await _click(sheet.points[&"fingers"])
	check(sheet.selected == Outer and sheet.struggle.visible and not sheet.untie.visible and not sheet.slip.visible and
			not sheet.slip_meter.visible and sheet.struggle_meter.visible, "tape: fingers redirect to one struggle track")
	await _capture("tape_together")
	await _click(sheet.struggle)
	var trial = console.practice
	check(trial.live and trial.target_slot == Outer and trial.mode_buttons[1].disabled and
			trial.portrait.figure.is_visible_in_tree() and trial.portrait.figure.texture == trial.portrait.ArmAtlas and
			not (trial.portrait.still and trial.portrait.still.visible), "tape: arm action only, cannot switch to slip")
	await create_timer(0.25).timeout
	await _click(trial.close_button)
	await _click(trial.close_button)
	await _click(sheet.close_button)
	await _capture("tape_hud")
	await _enter()
	await _tab(sheet.part_region[Left])
	await _click(outer)
	check(body.binding_at(Right) == right and right.durability == retained and not body.is_worn(Left) and
			pair.button_pressed and not pair.disabled and not panel.upper_rope.taped, "tape: outer removal preserves only right")
	check(not panel.rope_back.surface.material.get_shader_parameter(&"taped"), "tape: exposed single hand clears shader")
	await _click(pair)
	check(bag.buttons[Slot.RIGHT_HAND].visible and not bag.buttons[Slot.LEFT_HAND].disabled and
			not sheet.points[Right].visible, "tape: release last hand and restore inventory")
	await _click(menu.back)
	await _click(menu.resume)
	await _open_trial(false)
	await _click(sheet.points[Left])
	await _click(sheet.equip)
	check(body.is_worn(Left) and body.is_worn(Right), "tape: sheet also applies only a full pair")
	await _click(sheet.points[Right])
	await _click(sheet.equip)
	check(sheet.selected == Left and not panel.upper_rope.taped, "tape: only left remains")
	await _click(sheet.equip)
	await _click(sheet.points[Outer])
	await _click(sheet.equip)
	await _click(sheet.close_button)
	await process_frame
	check(panel.rope_back.is_visible_in_tree() and panel.rope_back.surface.material.get_shader_parameter(&"taped") and
			sheet.selected == Outer and not body.is_worn(Left) and not body.is_worn(Right), "tape: outer alone on actual HUD")
	check(not sheet.part_index.get_global_rect().intersects(console.gear_surface.get_global_rect()) and
			not console.gear_surface.get_global_rect().intersects(bag.get_global_rect()), "tape: HUD slots and controls do not overlap")
	await _capture("tape_outer_hud")
	await _enter()
	await _tab(sheet.part_region[Left])
	await _click(outer)
	await _tab(page.get_index())
	await _click(page.remove)

func _sleeve_tape() -> void:
	const Left := Binding.TAPE_HANDS[0]
	const Right := Binding.TAPE_HANDS[1]
	await _tab(sheet.part_region[Left])
	var pair := _switch(menu, Left, Kind.TAPE_SEPARATE)
	var sleeve := _switch(menu, &"armbinder", Kind.ARMBINDER)
	await _click(pair)
	for single in [false, true]:
		if single: body.set_sample_worn(Left, false)
		await _click(sleeve)
		sheet._select(Right)
		check(body.hand_capacity == 0 and sheet.struggle.visible and sheet.notes.text.contains("单手套") and
				not sheet.notes.text.contains("共用一个道具栏") and not sheet.notes.text.contains("恢复"),
				"tape: sleeve keeps both hand slots closed")
		check(sheet.notes.text.contains("只剩右手") == single, "tape: sleeve retains side information")
		await _click(sleeve)
		check(body.hand_capacity == 1 and sheet.notes.text.contains("共用一个道具栏"), "tape: sleeve removal restores shared grip")
	await _click(pair)

func _replacements() -> void:
	for slot: StringName in [&"thigh_root", &"sole", &"nipples"]:
		if slot == &"nipples":
			await _tab(page.get_index())
			await _click(page.wear)
		await _tab(sheet.part_region[slot])
		body.set_sensitivity(slot, 2)
		var belt := _switch(menu, slot, Kind.FINE_BELT if slot == &"sole" else Kind.BELT)
		var rope := _switch(menu, slot, Kind.FINE_ROPE if slot == &"sole" else Kind.ROPE)
		await _click(belt)
		await _click(rope)
		check(not belt.button_pressed and rope.button_pressed and body.active_gear.keys() == [body.binding_at(slot)],
				"replacement removes previous effect " + slot)
		await _click(rope)
		check(body.active_gear.is_empty(), "no effect after removal " + slot)
		body.set_sensitivity(slot, 0)
	await _tab(page.get_index())
	await _click(page.remove)

func _chest_rope() -> void:
	var site: int = sheet.part_region[&"nipples"]
	var ring := _switch(menu, &"nipples", Kind.TENSION_RING)
	var belt := _switch(menu, &"nipples", Kind.BELT)
	var rope := _switch(menu, &"nipples", Kind.ROPE)
	await _tab(page.get_index())
	await _click(page.front[Upper.Front.BOX])
	await _click(page.wear)
	await _tab(site)
	await _click(ring)
	var original := body.binding_at(&"nipples")
	await _click(rope)
	var wrap := body.binding_at(&"nipples_outer")
	check(rope.text.begins_with("乳头外侧") and rope.text.contains("胸绳") and wrap and wrap.is_chest_rope and panel.upper_rope.chest,
			"chest: named outer rope on box front")
	await _capture("chest_console")
	await _tab(page.get_index())
	await _click(page.front[Upper.Front.JAPANESE])
	await _click(page.wear)
	check(panel.upper_rope.front == Upper.Front.JAPANESE and panel.upper_rope.chest and
			body.binding_at(&"nipples_outer") == wrap, "chest: whole set replacement preserves existing wrap")
	await _click(page.pieces[&"shoulder_left"])
	check(body.binding_at(&"nipples_outer") == wrap and panel.upper_rope.chest, "chest: shoulder removal independent")
	for point in Upper.CHEST_ANCHORS:
		await _click(page.pieces[point])
		check(not panel.upper_rope.chest and not body.is_worn(&"nipples_outer") and
				body.binding_at(&"nipples") == original and not rope.button_pressed and rope.disabled,
				"chest: missing anchor removes outer rope only " + point)
		await _click(page.pieces[point])
		check(not panel.upper_rope.chest and not rope.disabled and not rope.button_pressed,
				"chest: replacing anchor permits a new wrap without silently equipping one")
		await _tab(site)
		await _click(rope)
		await _tab(page.get_index())
	await _tab(site)
	await _click(belt)
	var retained := body.binding_at(&"nipples_outer")
	await _tab(page.get_index())
	await _click(page.remove)
	check(not panel.upper_rope and body.binding_at(&"nipples") == original and retained and
			retained.kind == Kind.BELT and body.binding_at(&"nipples_outer") == retained and panel.chest.texture and
			panel.rings.texture, "chest: unrelated belt and ring restored on portrait")
	await _tab(site)
	await _click(belt)
	await _click(ring)
	await _click(belt)
	var target := body.binding_at(&"nipples")
	await _click(menu.back)
	await _click(menu.resume)
	var actor = current_scene.player
	var hand = actor.Inventory.Slot.LEFT_HAND
	var tool = preload("res://items/sharp_knife.tres").duplicate()
	check(actor.inventory.receive(tool, hand, actor.held_height(hand), actor.held_height(hand)) and
			actor.escape.telekinesis.use(hand, tool, &"nipples"), "chest: start remote cut in sidebar")
	sheet._physics_process(0.4)
	await _enter()
	await _tab(site)
	var progress: float = actor.escape.progress
	for point: StringName in [&"nipples_outer", &"nipples"]:
		await _click(ring)
		_check_chest_target(point, target)
		check(progress > 0.0 and actor.escape.progress == progress, "chest: changing layer preserves paused timer")
	await _click(menu.back)
	await _click(menu.resume)
	await _click(sheet.cancel)
	actor.inventory.remove_at(hand)
	await _enter()
	await _tab(site)
	await _click(belt)

func _layers() -> void:
	await _tab(sheet.part_region[&"nipples"])
	var ring := _switch(menu, &"nipples", Kind.TENSION_RING)
	var belt := _switch(menu, &"nipples", Kind.BELT)
	await _click(belt)
	var inner := body.binding_at(&"nipples")
	await _click(ring)
	check(ring.button_pressed and belt.button_pressed and body.binding_at(&"nipples_outer") == inner, "belt moves over ring")
	await _click(belt)
	check(body.nipple_rings and not body.is_worn(&"nipples_outer"), "remove only outer belt")
	await _click(belt)
	await _click(ring)
	check(body.binding_at(&"nipples").kind == Kind.BELT and belt.button_pressed and not belt.text.contains("外侧"), "remove only inner ring")
	await _click(belt)
	check(body._worn.is_empty() and body.active_gear.is_empty(), "chest clear")
	for site in Binding.EGG_SITES:
		await _click(menu.egg_buttons[site])
		var slot: StringName = Binding.EGG_SLOTS[0]
		check(body.egg_slots(site) == [slot] and menu.fit_empty.visible and not menu.fit_rows.has(slot),
				"accessory has no fit slider " + site)
		await _click(menu.egg_buttons[slot])
		check(body.egg_slots().is_empty(), "remove accessory " + site)

func _grades() -> void:
	await _tab(sheet.part_region[&"thigh_root"])
	var belt := _switch(menu, &"thigh_root", Kind.BELT)
	var rope := _switch(menu, &"sole", Kind.FINE_ROPE)
	await _click(belt)
	await _click(rope)
	var updates := []
	var observe := func(): updates.append(body.binding_at(&"thigh_root").level)
	body.equipment_changed.connect(observe)
	for grade in [0, 1, 2, 0]:
		updates.clear()
		await _click(menu.sample_grades[grade])
		check(updates == [grade + 2], "only one notification with the final grade")
		check(menu.sample_grades[grade].button_pressed and body.binding_at(&"thigh_root").level == grade + 2 and
				body.binding_at(&"sole").level == grade + 2, "common grade for belt and rope %d" % grade)
	body.equipment_changed.disconnect(observe)
	await _click(belt)
	await _click(rope)
	# A restored level-four piece may differ from the current palette.
	body.equip_binding(&"thigh_root", Kind.BELT, false, false, false, true, 0.0, -1, true)
	check(body.binding_at(&"thigh_root").level == 4 and not body.belt_preset.navy, "mixed grade fixture")
	await _click(menu.sample_grades[0])
	check(body.binding_at(&"thigh_root").level == 2, "ordinary grade also resets independent navy flag")
	await _click(belt)

func _sets() -> void:
	await _tab(page.get_index())
	check(page.remove.disabled and page.refit.disabled and page.pieces.size() == Upper.ALL_SLOTS.size(), "empty set")
	for button: CheckBox in page.pieces.values():
		check(button.disabled and not button.button_pressed, "no loose pieces before fitting")
	await _click(page.cuffs)
	var cuff := body.binding_at(&"wrist")
	check(cuff and cuff.kind == Kind.HANDCUFFS and _switch(menu, &"wrist", Kind.HANDCUFFS).button_pressed,
			"both pages show same cuff")
	for front in 2:
		for rear in 3:
			for grade in 3:
				var before := body.upper_rope
				for button: Button in [page.front[front], page.back[rear], page.grade[grade]]:
					if not button.button_pressed: await _click(button)
					check(button.button_pressed and body.upper_rope == before, "choice alone does not change equipment")
				await _click(page.wear)
				var combo := body.upper_rope
				check(combo and combo.front == front and combo.back == rear and combo.grade == grade + 2,
						"actual set %d/%d/%d" % [front, rear, grade + 2])
				check(body.binding_at(&"wrist") == cuff and page.cuffs.button_pressed, "keep original cuff")
				for slot in Upper.ALL_SLOTS:
					var expected: bool = rear != Upper.Back.JAPANESE or slot != &"below_elbow"
					var item := body.binding_at(slot)
					var toggle: CheckBox = page.pieces[slot]
					check(toggle.button_pressed == expected and toggle.disabled != expected and
							((item and item.upper_rope == combo and item.level == grade + 2) if expected else not item),
							"piece and control agree " + slot)
				if front == 0 and rear == 0 and grade == 0:
					await _capture("japanese_%d" % root.size.x)
	await _click(page.remove)
	check(not body.upper_rope and body.binding_at(&"wrist") == cuff, "clear only set")
	await _click(page.cuffs)

func _pieces() -> void:
	await _click(page.back[Upper.Back.STRAIGHT])
	await _click(page.grade[1])
	await _click(page.wear)
	var combo := body.upper_rope
	var left: CheckBox = page.pieces[&"shoulder_left"]
	var right := body.binding_at(&"shoulder_right")
	var wrist: CheckBox = page.pieces[Wrist]
	await _tab(menu.fit_list.get_parent().get_index())
	check(menu.fit_rows[Wrist].row.visible, "wrist rope has fit controls")
	var slider: HSlider = menu.fit_rows[&"shoulder_right"].slider
	await process_frame
	var at := slider.global_position + slider.size * Vector2(0.25, 0.5)
	finger(0, at, true)
	finger(0, at, false)
	await process_frame
	check(right.state() == Binding.State.LOOSE or right.state() == Binding.State.FITTED, "adjust right shoulder fit")
	body.set_sample_fit(&"shoulder_right", 47)
	# The shared SpinBox schedules its LineEdit redraw after the slider update.
	await process_frame
	await process_frame
	check(slider.value == 47 and menu.fit_rows[&"shoulder_right"].percent.get_line_edit().text.to_int() == 47,
			"fit field follows external updates")
	var retained := right.durability
	await _tab(page.get_index())
	await _click(page.cuffs)
	var cuff := body.binding_at(&"wrist")
	var wrist_piece := body.binding_at(Wrist)
	await _tab(sheet.part_region[&"thigh_root"])
	var thigh := _switch(menu, &"thigh_root", Kind.BELT)
	await _click(thigh)
	var ordinary := body.binding_at(&"thigh_root")
	check(ordinary.level == 2, "ordinary belt before grade change")
	await _click(menu.sample_grades[2])
	check(body.binding_at(&"thigh_root") == ordinary and ordinary.level == 4, "common grade reaches ordinary belt")
	check(body.binding_at(&"wrist") == cuff and cuff.has_lock and cuff.level == 0 and body.upper_rope == combo and
			body.binding_at(Wrist) == wrist_piece and wrist_piece.level == 3 and right.level == 3 and
			right.durability == retained, "common grade preserves set, fit and locked cuff")
	await _click(thigh)
	await _tab(page.get_index())
	await _click(left)
	await _click(wrist)
	check(not body.is_worn(&"shoulder_left") and not body.is_worn(Wrist) and body.is_worn(&"wrist"),
			"independent left shoulder and wrist removal")
	check(not menu.fit_rows[Wrist].row.visible and menu.fit_rows[&"wrist"].row.visible, "fit rows follow equipment")
	check(page.summary.text.contains("5 / 7"), "summary counts only worn pieces")
	await _capture("partial_%d" % root.size.x)
	await _click(page.grade[0])
	await _click(page.back[0])
	await _click(wrist)
	await _click(left)
	check(body.binding_at(Wrist).upper_rope == combo and body.binding_at(&"shoulder_left").upper_rope == combo and
			body.binding_at(&"shoulder_right") == right and right.durability == retained, "refill without resetting other pieces")
	await _click(page.cuffs)
	check(body.is_worn(Wrist) and not body.is_worn(&"wrist"), "remove cuff over rope")
	await _click(wrist)
	await _tab(sheet.part_region[&"wrist"])
	var belt := _switch(menu, &"wrist", Kind.BELT)
	await _click(belt)
	await _tab(page.get_index())
	check(wrist.disabled and page.refit.disabled, "ordinary wrist piece blocks refill")
	tap(wrist)
	await process_frame
	check(body.binding_at(&"wrist").kind == Kind.BELT and not wrist.button_pressed, "blocked click keeps existing belt")
	await _click(left)
	await _click(page.refit)
	check(body.binding_at(&"shoulder_left").upper_rope == combo and not body.is_worn(Wrist) and
			body.binding_at(&"wrist").kind == Kind.BELT and page.refit.disabled, "refill skips occupied wrist")
	await _click(left)
	await _tab(sheet.part_region[&"wrist"])
	await _click(belt)
	var suit := _switch(menu, &"suit", Kind.LATEX_SUIT)
	await _click(suit)
	await _tab(menu.fit_list.get_parent().get_index())
	check(not menu.fit_rows.has(&"suit") and not menu.fit_rows.has(Binding.SUIT_BACK) and
			not menu.fit_rows[&"shoulder_right"].row.is_visible_in_tree(),
			"fit tab omits suit and covered pieces")
	for site in Binding.EGG_SITES:
		check(menu.egg_buttons[site].disabled, "suit blocks accessory " + site)
	await _tab(page.get_index())
	check(body.is_worn(&"suit") and wrist.disabled and left.disabled and page.refit.disabled and page.wear.disabled and
			page.remove.disabled and page.cuffs.disabled, "suit blocks changes underneath")
	tap(page.pieces[&"shoulder_right"])
	await process_frame
	check(page.pieces[&"shoulder_right"].disabled and body.binding_at(&"shoulder_right") == right,
			"suit blocks removal underneath")
	await _tab(sheet.part_region[&"wrist"])
	await _click(suit)
	await _tab(page.get_index())
	check(not wrist.disabled and not left.disabled, "removing suit allows refitting")
	await _click(page.refit)
	check(body.binding_at(&"shoulder_left").upper_rope == combo and body.binding_at(Wrist).upper_rope == combo and
			body.binding_at(&"shoulder_right") == right and right.durability == retained and page.refit.disabled,
			"refill both missing pieces without resetting other pieces")
	for slot in Upper.ALL_SLOTS:
		if body.is_worn(slot): await _click(page.pieces[slot])
	check(not body.upper_rope and page.remove.disabled and left.disabled, "last piece clears set")

func _reopen() -> void:
	await _escape()
	await _escape()
	check(not paused and not menu.visible, "Esc exits console and pause")
	await _open_trial(false)
	_pick(sheet.rope_front, 1)
	_pick(sheet.rope_style, 0)
	_pick(sheet.rope_grade, 1)
	await _click(sheet.rope_equip)
	await _click(sheet.points[&"shoulder_right"])
	await _click(sheet.equip)
	await _click(sheet.close_button)
	await _enter()
	await _tab(page.get_index())
	check(page.front[0].button_pressed and page.back[0].button_pressed and page.grade[1].button_pressed,
			"reopen reflects inspector selection")
	check(not page.pieces[&"shoulder_right"].button_pressed and page.pieces[&"shoulder_left"].button_pressed,
			"reopen reflects partial removal")
	await _tab(sheet.part_region[&"suit"])
	var suit := _switch(menu, &"suit", Kind.LATEX_SUIT)
	tap(suit)
	await process_frame
	check(suit.disabled and not suit.button_pressed and not body.is_worn(&"suit"), "Japanese back blocks suit")
	await _tab(page.get_index())
	await _click(page.remove)
	check(not body.upper_rope and not panel.upper_rope, "console updates portrait")

func run() -> void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	if not OS.get_cmdline_user_args().is_empty(): output = OS.get_cmdline_user_args()[0]
	Portrait.Body.belt_preset = MemoryPreset.new()
	change_scene_to_file(State.Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	sheet = hud.get_node("BodyInspector")
	console = hud.console
	flip = console.portrait_flip
	menu = hud.get_node("PauseMenu")
	body = current_scene.player.body
	body.primary_family = Binding.Family.LEATHER
	for slot in body._worn.keys():
		body.unlock(slot)
		body.take_off(slot)
	print("EQUIPMENT DEBUG ", root.size)
	page = menu.rope_page
	panel = hud.console.portrait
	await _click(sheet.launcher)
	check(sheet.backdrop.visible, "open part list to inspect reach")
	await _reach_icons()
	await _click(sheet.close_button)
	check(not sheet.backdrop.visible, "back to play after inspecting reach")
	await _enter()
	await _mouth_plugs()
	await _all_rows()
	await _crotch_rope()
	await _chastity_belt()
	await _tape()
	await _sleeve_tape()
	await _replacements()
	await _chest_rope()
	await _layers()
	await _grades()
	await _sets()
	await _pieces()
	await _reopen()
	await _click(menu.back)
	await _click(menu.resume)
	check(not paused and not menu.visible, "resume from console")
	menu._return_to_title()
	await scene_changed
	await create_timer(0.25).timeout
	print("EQUIPMENT DEBUG ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
