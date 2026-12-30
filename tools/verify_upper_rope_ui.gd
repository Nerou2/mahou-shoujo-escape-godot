extends "res://tools/verify_upper_rope_portrait.gd"

# The preview matrix verifies pre-baked plates. Exercise the separate action
# that commits those choices and the equipment-driven portrait used in play.
const Wrist := Portrait.Body.Upper.WRIST_SLOT
const FieldGuide := preload("res://factory/field_guide.gd")

func _capture(label: String) -> void:
	if not graphics or output.is_empty(): return
	await process_frame
	await RenderingServer.frame_post_draw
	_save(root.get_texture().get_image(), label)

func _switch(menu, slot: StringName, kind: Binding.Kind) -> CheckBox:
	for button in menu.switches:
		if button.get_meta(&"slot") == slot and button.get_meta(&"kind") == kind: return button
	return null

func _console_options(menu) -> void:
	# The Japanese back permits both an existing palm rope and new hand pieces.
	body.set_sample_worn(&"palm", true, Binding.Kind.FINE_ROPE)
	check(body.equip_upper_rope(0, 0, 2, 1.0, true), "debug console fitting")
	body.set_sample_worn(&"wrist", true, Binding.Kind.HANDCUFFS)
	var cuff := body.binding_at(&"wrist")
	check(menu.open_menu(), "open equipment debug menu")
	await _click(menu.open_console)
	menu.console.current_tab = sheet.part_region[&"wrist"]
	await process_frame
	var palm := _switch(menu, &"palm", Binding.Kind.FINE_ROPE)
	check(palm.button_pressed and not palm.disabled, "remove a previously worn palm rope")
	await _click(palm)
	check(not body.is_worn(&"palm"), "debug console removed previous palm rope")
	var cuff_button := _switch(menu, &"wrist", Binding.Kind.HANDCUFFS)
	for hand: CheckBox in [palm, _switch(menu, &"fingers", Binding.Kind.FINE_ROPE)]:
		await _click(hand)
		check(hand.button_pressed and body.is_worn(hand.get_meta(&"slot")), "Japanese back allows " + hand.text)
		await _click(hand)
		check(not body.is_worn(hand.get_meta(&"slot")), "remove only " + hand.text)
	var blocked := [_switch(menu, &"wrist", Binding.Kind.ROPE), _switch(menu, &"wrist", Binding.Kind.BELT)]
	for button: CheckBox in blocked:
		check(button.disabled and not button.button_pressed, "incompatible option disabled " + button.text)
		tap(button)
		await process_frame
		check(not button.button_pressed, "rejected option cannot look equipped " + button.text)
		tap(button)
		await process_frame
		check(cuff_button.button_pressed and cuff and body.binding_at(&"wrist") == cuff, "two taps preserve real cuffs")
	await _click(cuff_button)
	check(not body.is_worn(&"wrist") and body.is_worn(Wrist), "remove only actual cuffs in console")
	body.remove_upper_rope()
	for button: CheckBox in blocked:
		check(not button.disabled, "option restored " + button.text)
		await _click(button)
		var slot: StringName = button.get_meta(&"slot")
		check(body.is_worn(slot) and body.binding_at(slot).kind == button.get_meta(&"kind"), "restored option equips")
		await _click(button)
		check(not body.is_worn(slot), "restored option removes")
	await _click(menu.back)
	await _click(menu.resume)

func _guide_grades() -> void:
	await _click(current_scene.get_node("Menu/More"))
	await _click(current_scene.get_node("Menu/Catalog"))
	var guide := current_scene.get_node("FieldGuide") as FieldGuide
	var names := {Binding.Kind.ROPE: "拘束绳", Binding.Kind.FINE_ROPE: "细拘束绳", Binding.Kind.UPPER_ROPE: "上身绳缚"}
	for kind in names:
		var index := guide.results.find_custom(func(entry): return entry.variants[0].kind == kind)
		check(index != -1, "guide includes " + names[kind])
		if index < 0: continue
		guide.index.select(index)
		guide.index.ensure_current_is_visible()
		guide.index.item_selected.emit(index)
		for grade in Binding.BELT_GRADES.size():
			var label: String = Binding.BELT_GRADES[grade]
			var button: Button = guide.grades[grade]
			await _click(button)
			check(button.text == label and guide.heading.text == label + names[kind], "guide grade and title " + label + names[kind])
		if kind == Binding.Kind.UPPER_ROPE:
			var impact: String = guide.active.sections["佩戴影响"]
			check(impact.contains("摔倒值获得量 +25%，换姿耗时 +25%") and impact.contains("任一段背绳") and
					impact.contains("有读条的换姿") and impact.contains("不叠加"), "guide: prayer effects, timing and last back segment")
			await _capture("guide_grade")
	var fixed_names := {Binding.Kind.LEATHER_ANKLE_CUFFS:"皮革踝铐", Binding.Kind.CHASTITY_BELT:"贞操带"}
	var accessories := {Binding.Kind.CROTCH_BELT:"股间皮带", Binding.Kind.BELL_COLLAR:"铃铛项圈"}
	for kind in fixed_names.keys() + accessories.keys():
		var index := guide.results.find_custom(func(entry): return entry.variants[0].kind == kind)
		check(index >= 0, "guide: graded entry %s" % kind)
		if index < 0: continue
		guide.index.select(index)
		guide.index.item_selected.emit(index)
		for grade in 3:
			var prefix: String = Binding.BELT_GRADES[grade]
			var caption: String = "%d 级" % (grade + 2) if kind in fixed_names else prefix
			var title: String = fixed_names[kind] if kind in fixed_names else prefix + accessories[kind]
			await _click(guide.grades[grade])
			check(guide.grades[grade].text == caption and guide.heading.text == title, "guide: " + title + " " + caption)
	var chest := guide.results.find_custom(func(entry): return entry.variants[0].is_chest_rope)
	check(chest >= 0, "guide: separate chest rope entry")
	if chest >= 0:
		guide.index.select(chest)
		guide.index.ensure_current_is_visible()
		guide.index.item_selected.emit(chest)
		for grade in Binding.BELT_GRADES.size():
			await _click(guide.grades[grade])
			var wrap: Binding = guide.active.variants[grade]
			var methods := Guide.binding_facts(wrap)
			check(guide.heading.text == Binding.BELT_GRADES[grade] + "胸绳" and methods["解除方式"] == "解开、切割" and
					not methods.has("滑脱耐久"), "guide: chest rope actions and grade")
		await _capture("chest_guide")
	for kind in Binding.Kind.values().filter(func(k): return Binding.Traits.of(k, "tape") > 0):
		var index := guide.results.find_custom(func(entry): return entry.variants[0].kind == kind)
		check(index != -1, "guide includes tape variant %d" % kind)
		if index < 0: continue
		guide.index.select(index)
		guide.index.ensure_current_is_visible()
		guide.index.item_selected.emit(index)
		await process_frame
		if graphics: await RenderingServer.frame_post_draw
		var facts: Dictionary = guide.active.facts
		check(guide.grades.is_empty() and guide.studio.source == load(FieldGuide.ModelPaths[kind]) and
				facts["等级"] == "2 级" and facts["初始耐久"] == "58" and facts["解除方式"] == "挣扎、切割" and
				not facts.has("滑脱耐久"), "guide: tape model, fixed level and struggle and cutting")
	await _click(guide.back)
	await process_frame

func _fit_pair(front: int, rear: int) -> void:
	_pick(sheet.rope_front, front + 1)
	_pick(sheet.rope_style, rear)
	_pick(sheet.rope_grade, rear)
	var label: String = Binding.BELT_GRADES[rear]
	check(sheet.rope_grade.text == "%d 级 · %s" % [rear + 2, label], "preview grade " + label)
	check(not body.upper_rope and not sheet.points[Wrist].visible, "preview leaves wrist free")
	check(not sheet.notes.text.contains("摔倒值获得量"), "prayer: preview has no active effect")
	if front == 1 and rear == 2: await _capture("preview_grade")
	await _click(sheet.rope_equip)
	check(sheet.selected == &"mid_upper_arm" and not sheet.rope_preview, "wear selects real upper arm")
	var prayer := rear == Binding.Upper.Back.PRAYER
	check(sheet.notes.text.count("摔倒值获得量 +25%，换姿耗时 +25%") == int(prayer), "prayer: only current method, once")
	check(body.upper_rope and panel.upper_rope and panel.upper_rope.back == rear and
			panel.upper_rope.front == front and panel.upper_rope.grade == rear + 2, "actual set and dye")
	var methods: String = Portrait.Body.Upper.FRONT_LABELS[front] + "＋" + Portrait.Body.Upper.BACK_LABELS[rear]
	var history = console.hud.event_log.entries
	check(history.back().words == "绑上了上身绳缚（%s%s）" % [label, methods], "upper rope: whole set notice")
	if front == 1 and rear == 0: check(methods == "日式前缚＋日式后缚", "upper rope: distinguish Japanese methods")
	check(sheet.selected_name.text.begins_with(label) and sheet.selected_name.text.contains(methods) and
			sheet.rope_worn.text.contains(label) and sheet.rope_worn.text.contains(methods), "worn grade and methods " + methods)
	check(not panel.upper_rope.taped and not panel.upper_rope.chest and not panel.upper_rope.crotch,
			"optional preview details do not become equipment")
	check(not sheet.add_lock.visible and sheet.studio.source == load(sheet.ModelPaths[Binding.Kind.UPPER_ROPE]),
			"rope model without lock control")
	check(sheet.sheet.get_global_rect().end.x <= sheet.rope_home.get_global_rect().position.x,
			"actual portrait has a separate column")
	# Meet the ordinary wear threshold before testing the extra shoulder restriction.
	body.binding_at(&"mid_upper_arm").set_fit(0.4)
	sheet._refresh_selected()
	check(sheet.slip.disabled and sheet.slip.tooltip_text.contains("肩绳"), "two shoulders block slip")
	await _click(sheet.points[&"shoulder_left"])
	await _click(sheet.equip)
	check(not body.is_worn(&"shoulder_left") and body.is_worn(&"shoulder_right"), "separate shoulder removal")
	check(history.back().words == "取下了左肩绳", "upper rope: single shoulder notice")
	await _click(sheet.points[&"mid_upper_arm"])
	check(not sheet.slip.disabled and sheet.slip.tooltip_text.contains("减半"), "single shoulder allows half damage")
	await _click(sheet.points[&"wrist"])
	check(sheet.selected_name.text == "手铐", "cuff sample for a layered wrist")
	check(not sheet.notes.text.contains("摔倒值获得量"), "prayer: no rope effect on unrelated equipment")
	await _click(sheet.equip)
	check(not sheet.slip.visible and sheet.marks.is_visible_in_tree() and sheet.marks.level == 0 and sheet.marks.locked,
			"locked shackle details")
	await _click(sheet.points[Wrist])
	check(sheet.struggle.disabled and sheet.struggle.tooltip_text.contains("手铐") and sheet.notes.text.contains("手铐"),
			"cuffs block direct struggle on wrist rope")
	if front == 1 and rear == 0:
		await _capture("wear_cuffs")
		await _click(sheet.trial)
		check(sheet.struggle.visible and sheet.struggle.disabled, "normal actions reflect wrist restriction")
		await _capture("wrist_restriction")
		await _click(sheet.trial)
	await _click(sheet.points[&"wrist"])
	await _click(sheet.equip)
	await _click(sheet.points[Wrist])
	check(not sheet.struggle.disabled and not sheet.struggle.tooltip_text.contains("手铐"), "remove only the cuffs")
	await _click(flip)
	check(panel.rope_back.is_visible_in_tree() and panel.rope_back.current.resource_path.ends_with(Rear[rear] + ".png"),
			"actual rear method")
	if front == 1 and rear == 2:
		await _capture("wear_rear")
		await _click(sheet.close_button)
		check(panel.rope_back.is_visible_in_tree() and panel.get_parent() == console, "actual rear on HUD")
		await _capture("hud_rear")
		await _click(flip)
		check(panel.figure.is_visible_in_tree(), "actual front on HUD")
		await _open_trial(false)
	else:
		await _click(flip)
	if prayer and front == Binding.Upper.Front.BOX:
		for slot in Binding.Upper.BACK_SLOTS:
			await _click(sheet.points[slot])
			check(sheet.notes.text.contains("摔倒值获得量 +25%，换姿耗时 +25%"), "prayer: any remaining back segment " + slot)
			await _click(sheet.equip)
		await _click(sheet.points[&"shoulder_right"])
		check(body.upper_rope and not sheet.notes.text.contains("摔倒值获得量"), "prayer: front alone has no penalty")
		await _capture("prayer_front_only")
		check(body.refit_upper_rope(1.0, true), "prayer: restore back pieces")
		check(sheet.notes.text.contains("摔倒值获得量 +25%，换姿耗时 +25%"), "prayer: refit refreshes selected front")
		await _click(sheet.points[Wrist])
	await _click(sheet.rope_remove)
	check(sheet.selected == &"wrist" and not sheet.points[Wrist].visible and not body.upper_rope and not panel.upper_rope,
			"take off actual set and return to wrist")

func _chest_sheet() -> void:
	const Site := &"nipples"
	const Outer := &"nipples_outer"
	var actor = current_scene.player
	body.primary_family = Binding.Family.ROPE
	await _click(sheet.region_buttons[sheet.part_region[Site]])
	await _click(sheet.points[Site])
	check(sheet.notes.text.contains("大臂上侧") and not _has_chest_sample(), "chest: prerequisites before fitting")
	_pick(sheet.rope_front, 1)
	_pick(sheet.rope_style, Binding.Upper.Back.JAPANESE)
	_pick(sheet.rope_grade, 1)
	check(not _has_chest_sample(), "chest: preview cannot unlock real chest rope")
	await _click(sheet.rope_equip)
	await _click(sheet.region_buttons[sheet.part_region[Site]])
	await _click(sheet.points[Site])
	check(_has_chest_sample() and sheet.selected_name.text.contains("胸绳"), "chest: actual set enables fitting")
	await _click(sheet.equip)
	var wrap := body.binding_at(Site)
	check(wrap and wrap.is_chest_rope and not sheet.slip_meter.visible and not sheet.add_lock.visible and
			panel.upper_rope.chest and sheet.notes.text.contains("切割"), "chest: actual front and details")
	await _capture("chest_sheet")
	await _click(sheet.nipple_rings)
	await _click(sheet.points[Outer])
	check(body.binding_at(Outer) == wrap and sheet.selected_name.text == wrap.display_name, "chest: follows outer layer")
	await _click(sheet.trial)
	check(not sheet.struggle.visible and not sheet.slip.visible and not sheet.untie.visible,
			"chest: no escape action with arms fully bound")
	await _click(sheet.trial)
	await _click(sheet.region_buttons[sheet.part_region[Wrist]])
	for slot in [Wrist, &"mid_forearm"]:
		await _click(sheet.points[slot])
		await _click(sheet.equip)
	await _click(sheet.region_buttons[sheet.part_region[Outer]])
	await _click(sheet.points[Outer])
	await _click(sheet.trial)
	var hand = actor.Inventory.Slot.LEFT_HAND
	var tool = preload("res://items/sharp_knife.tres").duplicate()
	check(actor.inventory.receive(tool, hand, actor.held_height(hand), actor.held_height(hand)), "chest: receive cutting tool")
	sheet._refresh_selected()
	check(sheet.untie.is_visible_in_tree() and sheet.tool_buttons[hand].is_visible_in_tree() and
			not sheet.struggle.visible and not sheet.slip.visible and not sheet.slip_meter.visible, "chest: hand and cut only")
	await _capture("chest_actions")
	var before := wrap.durability
	await _click(sheet.tool_buttons[hand])
	check(sheet.field_read and actor.escape.target == wrap and actor.escape.method == Method.CUT, "chest: start cutting")
	sheet._physics_process(100.0)
	check(tool.uses_spent == 1 and wrap.durability < before and body.binding_at(Outer) == wrap, "chest: cut takes effect")
	var history = console.hud.event_log.entries
	check(history.back().words == "切割了" + wrap.display_name, "chest: incomplete cut notice")
	actor.inventory.remove_at(hand)
	await _click(sheet.untie)
	check(sheet.field_read and actor.escape.target == wrap and actor.escape.method == Method.UNTIE, "chest: start hand removal")
	for point: StringName in [Site, Outer]:
		await _click(sheet.nipple_rings)
		_check_chest_target(point, wrap)
	sheet._physics_process(100.0)
	check(not body.is_worn(Outer) and body.nipple_rings and not panel.upper_rope.chest, "chest: untie only outer rope")
	check(history.back().words == "解开了" + wrap.display_name, "chest: manual untie notice")
	await _click(sheet.trial)
	await _click(sheet.equip)
	await _click(sheet.region_buttons[sheet.part_region[Wrist]])
	await _click(sheet.points[&"above_elbow"])
	check(sheet.notes.text.contains("胸绳"), "chest: anchor removal warning")
	await _click(sheet.equip)
	check(history.back().words.ends_with("胸绳随大臂绳一起脱落"), "chest: linked removal notice")
	await _click(sheet.region_buttons[sheet.part_region[Outer]])
	await _click(sheet.points[Outer])
	check(not _has_chest_sample() and not body.is_worn(Outer) and not panel.upper_rope.chest and body.nipple_rings,
			"chest: missing anchor refreshes available choices and plate")
	await _capture("chest_detached")
	await _click(sheet.nipple_rings)
	await _click(sheet.rope_remove)
	await _click(sheet.region_buttons[sheet.part_region[Wrist]])

func _check_chest_target(point: StringName, wrap: Binding) -> void:
	var escape = current_scene.player.escape
	check(sheet.field_read and sheet.finish_bar.is_visible_in_tree() and escape.target == wrap and
			escape.slot == point and sheet.selected == point and sheet.selection_by_region[sheet.part_region[point]] == point,
			"chest: active timer follows layer " + point)
	check(sheet.points[point].button_pressed and sheet.selected_name.text == wrap.display_name and
			console.selected_heading.text == wrap.display_name and console.equipment_meta.text.begins_with(sheet.names_by_point[point]),
			"chest: both headings follow the active piece " + point)

func _has_chest_sample() -> bool:
	for i in sheet.sample_type.item_count:
		if sheet.sample_type.get_item_metadata(i).kind == Binding.Kind.ROPE: return true
	return false

func _live() -> void:
	body.primary_family = Binding.Family.ROPE
	body.equip_binding(&"wrist", Binding.Kind.HANDCUFFS)
	var cuff := body.binding_at(&"wrist")
	check(body.equip_upper_rope(0, 0, 3), "production fitting over cuffs")
	check(body.binding_at(&"wrist") == cuff and body.is_worn(Wrist), "keep original cuff")
	body.equip_binding(&"nipples", Binding.Kind.ROPE)
	body.nipple_rings = true
	check(panel.upper_rope and panel.upper_rope.chest and not panel.rings.current and not panel.ring_motor,
			"real chest rope replaces overlay without showing motor")
	_pick(sheet.rope_front, 2)
	_pick(sheet.rope_front, 0)
	check(panel.upper_rope.front == 0 and panel.upper_rope.chest, "preview off restores actual outfit")
	await _click(sheet.points[Wrist])
	await _click(sheet.equip)
	check(not sheet.points[Wrist].visible and body.binding_at(&"wrist") == cuff and panel.upper_rope,
			"remove only the rope and keep the rest of the set")
	await _click(sheet.points[&"mid_forearm"])
	await _click(sheet.trial)
	await _click(sheet.struggle)
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	check(trial.live and trial.round_state.full_round_only and trial.portrait.figure.is_visible_in_tree() and
			trial.portrait.figure.texture == trial.portrait.ArmAtlas and not (trial.portrait.still and trial.portrait.still.visible),
			"rear forearm uses arm motion alone in a full rope round")
	trial._close()

func _check_heading(slot: StringName, expected: String) -> void:
	await process_frame
	check(console.worn_grid.get_global_rect().grow(1).encloses(console.quick_slots[slot].get_global_rect()), "sidebar: site visible without scrolling " + slot)
	await _click(console.quick_slots[slot])
	var heading: Label = console.selected_heading
	var item := body.binding_at(slot)
	check(sheet.selected == slot and heading.is_visible_in_tree() and heading.text == expected, "sidebar: heading " + slot)
	check(heading.get_tooltip() == item.display_name and sheet.selected_name.text == item.display_name,
			"sidebar: full name in tooltip and details " + slot)
	var width := heading.get_theme_font("font").get_string_size(expected, HORIZONTAL_ALIGNMENT_LEFT, -1, heading.get_theme_font_size("font_size")).x
	check(width <= heading.size.x and console.equipment_meta.text.begins_with(sheet.names_by_point[slot]), "sidebar: fits and names site " + slot)

func _sidebar() -> void:
	for rear in Binding.Upper.Back.values():
		var front := Binding.Upper.Front.JAPANESE if rear == Binding.Upper.Back.JAPANESE else Binding.Upper.Front.BOX
		check(body.equip_upper_rope(front, rear, rear + 2, 1.0, true), "sidebar: fit methods")
		await _check_heading(&"shoulder_right", Binding.Upper.FRONT_NAMES[front])
		if rear == Binding.Upper.Back.JAPANESE: await _capture("sidebar_front")
		await _check_heading(Wrist, Binding.Upper.BACK_NAMES[rear])
		if rear == Binding.Upper.Back.JAPANESE: await _capture("sidebar_back")
	await _check_heading(&"wrist", "手铐")
	await _capture("sidebar_cuff")

func run() -> void:
	if not OS.get_cmdline_user_args().is_empty(): output = OS.get_cmdline_user_args()[0]
	change_scene_to_file(State.Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	sheet = hud.get_node("BodyInspector")
	console = hud.console
	panel = console.portrait
	flip = console.portrait_flip
	body = current_scene.player.body
	for slot in body._worn.keys():
		body.unlock(slot)
		body.take_off(slot)
	root.size = Vector2i(1024, 640)
	await process_frame
	await _console_options(hud.get_node("PauseMenu"))
	await _open_trial(false)
	for toggle in [sheet.rope_tape, sheet.rope_chest, sheet.rope_crotch]:
		toggle.button_pressed = true
	for front in 2:
		for rear in 3:
			await _fit_pair(front, rear)
	await _chest_sheet()
	await _live()
	await _click(sheet.close_button)
	await _sidebar()
	hud.get_node("PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	await _guide_grades()
	current_scene.queue_free()
	await process_frame
	await process_frame
	print("UPPER UI ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
