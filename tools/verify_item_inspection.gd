extends "res://tools/verify_box_interaction.gd"
const Catalog := preload("res://items/catalog.gd")

func swipe_on(control: Control, delta: Vector2) -> void:
	var at := control.get_global_rect().get_center()
	finger(0,at,true)
	drag(0,at+delta)
	finger(0,at+delta,false)

func send_key(code: Key, shift := false) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.shift_pressed = shift
		event.pressed = down
		root.push_input(event,true)

func shoulder(button: JoyButton) -> void:
	for down in [true,false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		root.push_input(event,true)

func right_click(at: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		root.push_input(event,true)

func check_contents() -> void:
	var detail = hud.detail_window
	var first = box.loot[0]
	var second = box.loot[1]
	var initial = box.loot.duplicate()
	var lens: Button = panel.buttons[second].find_child("Inspect",true,false)
	var at := lens.get_global_rect().get_center()
	finger(0,at,true)
	finger(0,at,false,true)
	await refresh()
	check(not paused and not detail.visible and box.loot == initial, "cancelled lens tap has no action")
	var current = panel.selected
	var row: Vector2 = panel.buttons[second].get_global_rect().get_center()
	right_click(row)
	await refresh()
	check(paused and detail.item == second and not stage._hold_item, "inspection: secondary click previews without taking")
	wheel_up(detail.exhibit)
	right_click(row)
	await refresh()
	check(not paused and not detail.visible and box.loot == initial and panel.selected == current, "inspection: secondary click during page change restores pickup focus")
	var edge := Vector2(panel.buttons[second].get_global_rect().end.x-2,at.y)
	finger(0,edge,true)
	finger(0,edge,false)
	await refresh()
	check(paused and detail.visible and detail.item == second, "inspect non-selected item")
	check(detail.height_badge.mask == box.contact_height(), "use cabinet contact height")
	check(detail.section.text.contains(box.title()) and detail.value.text.contains(second.wear_label()), "source and condition")
	var panel_size: Vector2 = detail.panel.size
	detail.measure.grab_focus()
	await refresh()
	check(detail.caption.visible and detail.caption.text.contains(second.rarity_label()) and detail.value.text == "剩余 %s 次" % second.wear_label(), "inspection: keyboard focus explains grade with visible uses")
	detail.exhibit.grab_focus()
	await refresh()
	check(not detail.caption.visible and detail.panel.size == panel_size, "inspection: leaving facts collapses the caption without moving the panel")
	var hover := InputEventMouseMotion.new()
	hover.position = detail.measure.get_global_rect().get_center()
	root.push_input(hover,true)
	await refresh()
	check(detail.caption.visible and detail.exhibit.has_focus(), "inspection: mouse reveals facts without stealing rotation focus")
	hover.position = Vector2.ZERO
	root.push_input(hover,true)
	await refresh()
	check(not detail.caption.visible, "inspection: mouse exit restores compact facts")
	check(panel.selected == first and box.loot == initial and not stage.hold_target, "inspection keeps search target and stock")
	check(detail.pager.visible and detail.tiles[1].button_pressed and not detail.tiles[3].visible, "only stocked thumbnails, opened at inspected item")
	wheel_up(detail.exhibit)
	await refresh()
	check(detail.item == first and detail.value.text.contains(first.wear_label()), "wheel compares remaining uses")
	tap(detail.tiles[2])
	await refresh()
	check(detail.item == initial[2] and detail.tiles[2].button_pressed and detail.height_badge.mask == box.contact_height(), "touch changes preview and preserves source height")
	tap(detail.pager.get_child(-1))
	await refresh()
	check(detail.item == first and detail.exhibit.source == first.inspect_model, "next wraps to first and updates model")
	swipe_on(detail.section,Vector2(-85,4))
	await refresh()
	check(detail.item == second and paused,"swipe text advances")
	swipe_on(detail.section,Vector2(10,75))
	check(detail.item == second,"vertical gesture keeps item")
	swipe_on(detail.section,Vector2(85,0))
	await refresh()
	check(detail.item == first,"swipe text returns")
	var yaw: float = detail.exhibit.yaw
	var pivot: Vector2 = detail.exhibit.get_global_rect().get_center()
	finger(2,pivot,true)
	finger(1,pivot+Vector2(28,0),true)
	var rotation := InputEventScreenDrag.new()
	rotation.position = root.get_final_transform() * (pivot+Vector2(44,0))
	rotation.relative = Vector2(16,0)
	rotation.index = 1
	Input.parse_input_event(rotation.duplicate())
	Input.flush_buffered_events()
	check(detail.exhibit.yaw == yaw, "inspection: second finger cannot rotate the first finger's preview")
	finger(1,pivot,false)
	rotation.index = 2
	Input.parse_input_event(rotation.duplicate())
	Input.flush_buffered_events()
	check(detail.exhibit.yaw != yaw, "inspection: owner can still rotate after second finger lifts")
	var angle: float = detail.exhibit.yaw
	detail.exhibit.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	Input.parse_input_event(rotation.duplicate())
	Input.flush_buffered_events()
	check(detail.exhibit.yaw == angle, "inspection: focus loss ends rotation")
	finger(2,pivot,false)
	send_key(KEY_RIGHT)
	check(detail.item == first and detail.exhibit.yaw != yaw, "arrow still rotates the preview")
	for down in [true,false]:
		var reset := InputEventMouseButton.new()
		reset.button_index = MOUSE_BUTTON_LEFT
		reset.position = detail.exhibit.get_global_rect().get_center()
		reset.global_position = reset.position
		reset.double_click = down
		reset.pressed = down
		root.push_input(reset,true)
	check(detail.exhibit.yaw==yaw and not detail.exhibit.dragging,"double click resets angle")
	var original_size: float = detail.exhibit.camera.size
	tap(detail.exhibit.view_keys[2])
	await create_timer(.25).timeout
	check(detail.exhibit.camera.size < original_size and detail.exhibit.view_keys[1].visible, "inspection: zoom updates camera while paused")
	send_key(KEY_RIGHT)
	send_key(KEY_0)
	check(is_equal_approx(detail.exhibit.camera.size,original_size) and detail.exhibit.yaw == yaw and not detail.exhibit.view_keys[1].visible, "inspection: reset restores zoom and angle")
	send_key(KEY_PAGEUP)
	check(detail.item == initial[2], "page up wraps to last")
	send_key(KEY_PAGEDOWN)
	check(detail.item == first, "page down wraps to first")
	shoulder(JOY_BUTTON_RIGHT_SHOULDER)
	check(detail.item == second, "controller next")
	shoulder(JOY_BUTTON_LEFT_SHOULDER)
	check(detail.item == first and paused and panel.selected == first and box.loot == initial, "controller previous keeps box untouched")
	tap(detail.close_button)
	await refresh()
	check(not paused and not detail.visible and actor.inventory.item_at(actor.Inventory.Slot.LEFT_HAND) == null, "close without taking")
	for i in 7: box.loot.append(Catalog.make(Catalog.ids("tool")[i%5]))
	box.restocked.emit()
	await refresh()
	lens = panel.buttons[box.loot[3]].find_child("Inspect",true,false)
	at = lens.get_global_rect().get_center()
	finger(0,at,true)
	drag(0,at-Vector2(0,92))
	finger(0,at-Vector2(0,92),false)
	await refresh()
	var offset: int = panel.scroll.scroll_vertical
	check(offset > 0 and not detail.visible and box.loot.size() == 10, "swipe on lens scrolls without opening or taking")
	var visible_tool = box.loot[3]
	lens = panel.buttons[visible_tool].find_child("Inspect",true,false)
	tap(lens)
	await refresh()
	check(detail.item == visible_tool and not detail.description.text.is_empty(), "scrolled lens previews the visible tool")
	for i in 6: send_key(KEY_PAGEDOWN)
	await refresh()
	check(detail.item == box.loot[9] and detail.tiles.back().button_pressed, "long strip follows last item")
	check(detail.item != first and detail.item.display_name == first.display_name and detail.value.text.contains(box.loot[9].wear_label()) and not detail.value.text.contains(first.wear_label()), "same-name items retain separate wear")
	tap(detail.tiles[1])
	await refresh()
	check(detail.item == box.loot[6], "tap uses shifted strip index")
	send_key(KEY_HOME)
	check(detail.item==first and detail.tiles.front().button_pressed,"home resets strip")
	send_key(KEY_END)
	check(detail.item==box.loot.back() and detail.tiles.back().button_pressed,"end selects last")
	var before = panel.selected
	tap(detail.pin_button)
	await refresh()
	check(detail.reference.disabled and detail.rail.is_visible_in_tree(),"inspection: pinned source on long list")
	swipe_on(detail.rail,Vector2(-detail.rail.size.x*.49,0))
	await refresh()
	check(detail.item == first and detail.reference.text.contains(box.loot.back().wear_label()), "inspection: scrub to first keeps last condition")
	check(detail.difference.visible and detail.difference.text == "-2","inspection: matching tools compare remaining uses")
	send_key(KEY_RIGHT)
	var turn: float = detail.exhibit.yaw
	tap(detail.reference)
	await refresh()
	check(detail.item == box.loot.back() and detail.reference.text.contains(first.wear_label()) and panel.selected == before, "inspection: swap preserves pickup target")
	check(detail.difference.text == "+2" and detail.exhibit.yaw == turn,"inspection: swap keeps camera and reverses delta")
	send_key(KEY_C)
	check(not detail.difference.visible and not detail.reference.visible,"inspection: keyboard releases reference")
	send_key(KEY_C)
	send_key(KEY_ESCAPE)
	await refresh()
	check(not paused and panel.scroll.scroll_vertical == offset and panel.selected == first, "escape restores scrolled list")
	stage.finish_box_pickup(box,visible_tool,true)
	panel.inspect_requested.emit(box,visible_tool)
	check(not paused and not detail.visible, "stale item rejected")
	for i in range(box.loot.size()-1,1,-1): stage.finish_box_pickup(box,box.loot[i],true)
	await refresh()
	tap(panel.buttons[second])
	stage._advance_hold(2.0)
	await refresh()
	check(actor.inventory.remove_at(actor.Inventory.Slot.LEFT_HAND) == second and not detail.visible, "tap outside lens takes the row")

func check_ground() -> void:
	var detail = hud.detail_window
	var prompt = hud.door_prompt
	var mouth = actor.Inventory.Slot.MOUTH
	actor.apply_fitted_posture(actor.Posture.SUPINE,actor.global_position)
	actor.inventory.select(mouth)
	actor.inventory.remove_at(mouth)
	var a = place(stage,Catalog.make(Catalog.ids("paper")[2]))
	await refresh()
	tap(prompt.lens)
	await refresh()
	check(detail.item == a.item and detail.description.text.contains(str(a.item.tier)) and detail.value.text == "×1" and detail.measure.accessibility_name.contains("数量"), "document experience and quantity")
	detail.close()
	for i in [0,1,3,4,5]: actor.inventory._merge_stack(a.item,Catalog.make(Catalog.ids("paper")[i]))
	var b = place(stage,Catalog.make(Catalog.ids("tool")[1]))
	await refresh()
	var list: ItemList = hud.pickup_list
	check(list.visible and prompt.lens.is_visible_in_tree(), "pile preview is visible")
	var at := list.global_position + list.get_item_rect(hud.listed_pickups.find(b)).get_center()
	finger(0,at,true)
	finger(0,at,false)
	tap(prompt.lens)
	await refresh()
	check(paused and detail.item == b.item and not detail.description.text.is_empty(), "same-frame selection inspects correct tool")
	check(not stage.hold_target and actor.inventory.item_at(mouth) == null, "preview does not start pickup")
	var previous: Button = detail.pager.get_child(0)
	var before := previous.get_global_rect()
	tap(previous)
	await refresh()
	check(before == previous.get_global_rect() and detail.description.text.count("\n") == 5, "full document list keeps arrows in place")
	check(detail.item == a.item and detail.value.text == "×6" and not detail.marks.visible and detail.height_badge.mask == a.item.height, "pile switches to document and resets height and wear")
	tap(detail.close_button)
	await refresh()
	check(not paused and stage.interaction_target() == b and list.is_selected(hud.listed_pickups.find(b)), "return to selected drop")
	var survey = stage.perception
	check(survey.show_detail(survey.indices.get(b.item,-1)), "inspectable survey result")
	hud._inspect_finding()
	check(paused and detail.item == b.item and not detail.pager.visible, "survey does not expose neighboring items")
	finger(0,Vector2(12,12),true)
	finger(0,Vector2(12,12),false)
	await refresh()
	check(not paused and not detail.visible and survey.selected==survey.indices[b.item],"backdrop returns to finding")
	var original: int = survey.selected
	var card = hud.get_node("MagicHUD").panel
	send_key(KEY_C)
	var next: int = survey.selected
	check(next!=original,"cycle finding")
	send_key(KEY_C,true)
	check(survey.selected==original,"reverse keyboard cycle")
	swipe_on(card,Vector2(-70,0))
	check(survey.selected==next,"swipe finding")
	wheel_up(card)
	check(survey.selected==original,"wheel back to finding")
	stage.select_pickup(a)
	await refresh()
	tap(prompt.lens)
	await refresh()
	check(detail.item == a.item and detail.description.text == a.item.stack_summary() and detail.value.text.contains("6"), "mixed document titles and quantity")
	detail.close()
	stage.select_pickup(b)
	await refresh()
	a.global_position += Vector2(125,0)
	tap(prompt.lens)
	check(detail.item == b.item and not detail.pager.visible, "drop moved out of reach before list refreshed")
	detail.close()
	a.queue_free()
	await refresh()
	check(not list.visible and prompt.lens.is_visible_in_tree(), "single drop keeps preview")
	tap(prompt.lens)
	await refresh()
	wheel_up(detail.panel)
	check(detail.visible and detail.item == b.item and not stage.hold_target and not detail.pager.visible and not detail.counter.visible, "single drop has no stale pages")
	detail.close()
	b.global_position += Vector2(125,0)
	hud._inspect_pickup()
	check(not paused and not detail.visible, "moved drop rejected before HUD refresh")
	await refresh()
	check(not prompt.lens.is_visible_in_tree(), "no preview on unrelated action")

func check_inventory() -> void:
	var detail = hud.detail_window
	var bar = hud.get_node("InventoryBar")
	var bag = actor.inventory
	var left = actor.Inventory.Slot.LEFT_HAND
	var pocket: int = actor.Inventory.Slot.size()
	var oil = Catalog.make(Catalog.ids("tool")[3])
	var knife = Catalog.make(Catalog.ids("tool")[4])
	var height = actor.held_height(left)
	bag.select(left)
	check(bag.receive(oil,left,height,height), "inventory oil fixture")
	bag.move_pocket_item(left,pocket,height)
	for i in 3: knife.use_once()
	check(bag.receive(knife,left,height,height), "inventory knife fixture")
	await refresh()
	tap(bar.caption)
	await refresh()
	check(detail.item == knife and detail.section.text.contains(bag.slot_label(left)), "caption opens active tool")
	check(detail.value.text == "剩余 3/6 次" and detail.marks.visible, "inspection: knife remaining uses visible without focus")
	check(not detail.reference.visible and not detail.rail.visible,"inspection: new inventory resets comparison")
	tap(detail.pin_button)
	tap(detail.tiles[1])
	await refresh()
	check(detail.reference.text.contains(knife.wear_label()) and bag.selected == left,"inspection: pocket comparison preserves selection")
	check(detail.item == oil and detail.section.text.contains("空间背包"), "carried item source follows preview")
	detail.close()
	bag.remove_at(left)
	await refresh()
	var mana: float = actor.mana
	tap(bar.buttons[pocket])
	await refresh()
	check(paused and detail.item == oil and not detail.pager.visible, "inspect pocket with empty hands")
	send_key(KEY_ESCAPE)
	check(not paused and bag.selected == left and not bag.item_at(left) and bag.pockets[0] == oil and actor.mana == mana, "pocket preview costs nothing and moves nothing")

	for i in 3:
		check(bag.receive(Catalog.make(&"pointed_shard"),left,height,height), "inspection: stack shard")
	for remaining in [3,2,1]:
		await refresh()
		tap(bar.caption)
		await refresh()
		check(detail.value.text == "剩余使用次数　%d 次" % remaining and not detail.marks.visible, "inspection: one use per shard")
		check(detail.measure.accessibility_name.contains(detail.value.text), "inspection: accessible uses")
		detail.close()
		bag.use_held(left)

func check_facilities() -> void:
	var detail = hud.detail_window
	var info: Array = stage.describe_fixture(stage.exit_gate)
	detail.show_facility(info, false, panel, null)
	await refresh()
	check(paused and detail.fixture_marks.visible and not detail.measure.visible and detail.description.text == info[1], "inspection: door marks keep the interaction hint")
	detail.fixture_marks.facts.get_child(0).grab_focus()
	await refresh()
	check(detail.fixture_marks.note.visible and detail.fixture_marks.note.text == info[3], "inspection: door type revealed on focus")
	send_key(KEY_ESCAPE)
	var other := info.duplicate(true)
	other[3] = "自动门"
	other.back().height = 0
	detail.show_facility(other, false, panel, null)
	check(detail.fixture_marks.facts.get_child(0).tooltip_text == other[3] and not detail.fixture_marks.facts.get_child(1).visible, "inspection: same reader refreshes type and height")
	detail.close()
	other = other.duplicate(true)
	other.back().height = stage.Loot.Item.Height.MEDIUM
	detail.show_facility(other, false, panel, null)
	check(detail.fixture_marks.facts.get_child(1).visible, "inspection: same kind refreshes changed contact height")
	detail.close()
	detail.show_facility(stage.describe_fixture(stage.bed), false, panel, null)
	await refresh()
	check(not detail.fixture_marks.visible and detail.height_badge.visible and not detail.measure.visible, "inspection: bed clears door facts and keeps height")
	detail.close()
	check(not paused, "inspection: facility releases pause")

func run() -> void:
	await open_box()
	await check_contents()
	await check_ground()
	await check_inventory()
	await check_facilities()
	unload_current_scene()
	paused = false
	await create_timer(.5).timeout
	print("INSPECTION ",checks," checks ",errors," errors")
	quit(int(errors>0))
