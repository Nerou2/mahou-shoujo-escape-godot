extends "res://tools/verify_touch.gd"

func press(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func place(stage, item):
	var drop = stage.GroundPickup.new()
	stage.get_node("GroundItems").add_child(drop)
	drop.global_position = stage.player.global_position
	drop.stock(item, stage.player.support_height_at)
	stage._register_ground(drop)
	return drop

func refresh() -> void:
	await process_frame
	await process_frame

func spring_overlap(stage, actor, hud, drop) -> void:
	var spring = stage.mana_springs.front()
	var start: Vector2 = spring.global_position
	var mana: float = actor.mana
	actor.mana = actor.mana_limit - 10
	spring.global_position = actor.global_position
	drop.global_position += Vector2.RIGHT * 6
	stage._item_area = Rect2()
	await refresh()
	actor.stamina = 0.0
	actor.stamina = 10.0
	check(stage.interaction_target() == spring and not stage.try_interact(drop, &"interact"), "recovery: an unreachable pickup does not mask a usable spring")
	actor.stamina = actor.stamina_limit * 0.2
	check(stage.interaction_target() == drop, "recovery: pickup returns at 20%")
	actor.stamina = actor.stamina_limit
	check(stage.interaction_target() == drop and hud.prompt_target == drop, "last reachable item under spring keeps its action")
	check(stage.interaction_target(spring.global_position, true) == drop, "drop hit area takes priority inside spring")
	var rim: Vector2 = spring.global_position + Vector2.LEFT * 9
	check(stage.interaction_target(rim, true) == spring, "spring outside drop stays selectable")
	drop.global_position += Vector2.RIGHT * 40
	await refresh()
	check(hud.prompt_target == spring, "moving item away restores spring")
	tap(hud.door_prompt)
	tap(hud.door_prompt)
	check(stage.channel == spring, "same-frame taps on absorb do not immediately stop it")
	await refresh()
	tap(hud.door_prompt)
	check(not stage.channel, "updated stop button responds immediately")
	tap(hud.door_prompt)
	check(not stage.channel, "same-frame taps on stop do not restart absorption")
	stage._stop_absorption()
	actor.mana = mana
	drop.global_position = actor.global_position
	spring.global_position = start
	stage._item_area = Rect2()
	await refresh()

func landing_order(stage, actor) -> void:
	var area: Rect2 = stage._item_area
	var incoming = stage.GroundPickup.new()
	stage.get_node("GroundItems").add_child(incoming)
	incoming.drop_from(actor, stage.Loot.tool(1), false)
	incoming.global_position = area.end + Vector2.ONE * 40
	stage._register_ground(incoming)
	var local = place(stage, stage.Loot.tool(4))
	incoming.global_position = actor.global_position
	stage.interaction_target()
	check(stage._item_area == area and local in stage.pickup_choices and incoming not in stage.pickup_choices, "drop in flight stays out of the list")
	incoming._settle()
	stage.interaction_target()
	check(stage.pickup_choices.slice(-2) == [incoming, local], "boundary landing restores registration order")
	incoming.queue_free()
	local.queue_free()
	await refresh()
	check(stage.pickup_choices.size() == 1, "removed drops leave no stale rows")

func run() -> void:
	var slots = load("res://factory/save_slots.gd")
	var stage = load(slots.DEBUG_MAP).instantiate()
	var actor = stage.get_node("Player")
	actor.build.points = Vector3i(4,3,5)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var mouth = actor.Inventory.Slot.MOUTH
	var hand = actor.Inventory.Slot.LEFT_HAND
	var hud = stage.get_node("Overlay/Location")
	var list: ItemList = hud.pickup_list
	actor.apply_fitted_posture(actor.Posture.SUPINE, actor.global_position)
	actor.inventory.select(mouth)
	var card = place(stage, actor.inventory.remove_at(mouth))
	await spring_overlap(stage, actor, hud, card)
	await landing_order(stage, actor)
	var area: Rect2 = stage._item_area
	var scissors = place(stage, stage.Loot.tool(1))
	check(area.has_area() and stage._item_area == area and scissors in stage._near_pickups, "local drop updates nearby items without a full map scan")
	var oil = place(stage, stage.Loot.tool(3))
	await refresh()
	check(list.visible and list.item_count == 3, "all reachable drops listed")
	if list.item_count == 3:
		for i in 3:
			var drop = [card, scissors, oil][i]
			check(list.get_item_text(i) == drop.item.inventory_label() and list.get_item_icon(i) == drop.item.icon, "row matches item")
		var layout := [list.get_rect(), hud.door_prompt.get_rect(), hud.nudge_prompt.get_rect()]
		var at := list.global_position + list.get_item_rect(1).get_center()
		finger(0, at, true)
		await refresh()
		check(hud.input_device.using_touch and layout == [list.get_rect(), hud.door_prompt.get_rect(), hud.nudge_prompt.get_rect()], "first touch preserves pickup targets until release")
		finger(0, at, false)
		await refresh()
		check(list.is_selected(1) and stage.interaction_target() == scissors, "tap picks second row")
		check(hud.door_prompt._icon == scissors.item.icon, "pickup prompt shows the selected item")
		press(KEY_Z)
		press(KEY_Z, false)
		await refresh()
		check(not hud.input_device.using_touch and layout == [list.get_rect(), hud.door_prompt.get_rect(), hud.nudge_prompt.get_rect()], "key caps restore without shifting actions")
		check(list.is_selected(2) and stage.interaction_target() == oil, "cycle follows visible order")
		var event := InputEventMouseButton.new()
		event.position = root.get_final_transform() * at
		event.button_index = MOUSE_BUTTON_WHEEL_UP
		event.pressed = true
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await refresh()
		check(list.is_selected(1) and stage.interaction_target() == scissors, "wheel over list")
		var selected = scissors.item
		press(KEY_E)
		press(KEY_E, false)
		await refresh()
		var notice = hud.event_log.entries.back()
		check(notice.compact() and notice.icon == selected.icon and selected.display_name in notice.words, "selected pickup icon and full history")
		check(actor.action_subject == null and actor.action_brief.is_empty(), "pickup context cleared before next report")
		check(actor.inventory.remove_at(hand) == selected and list.item_count == 2, "take selected item only")
		check(stage.interaction_target() == oil and list.is_selected(1), "taking a middle row selects its successor")
		var moved = oil.item
		await refresh()
		var list_rect := list.get_rect()
		var button_rect: Rect2 = hud.nudge_prompt.get_rect()
		press(KEY_F)
		check(stage.hold_target == oil and not stage.cycle_pickup(), "nudge locks selection")
		stage._advance_hold(0.1)
		await refresh()
		check(list.visible and list.is_selected(1) and list.get_rect() == list_rect, "hold keeps the selected pickup in place")
		check(hud.nudge_prompt.visible and hud.nudge_prompt.get_rect() == button_rect and hud.nudge_prompt.progress > 0 and hud.door_prompt.progress < 0, "hold advances the selected action only")
		press(KEY_F,false)
		await refresh()
		check(stage.hold_target == null and hud.nudge_prompt.progress < 0 and list.visible and list.is_selected(1), "cancel clears progress without losing selection")
		press(KEY_F)
		stage._advance_hold(10.0)
		press(KEY_F, false)
		await refresh()
		var side = stage.get_node("GroundItems").get_child(-1)
		check(side.item == moved and side.global_position != card.global_position, "nudge moves selected item only")
		stage.select_pickup(side)
		side.global_position += Vector2(120, 0)
		await refresh()
		check(not list.visible and stage.interaction_target() == card and hud.door_prompt.text.contains(card.item.inventory_label()), "out of reach restores single prompt")
		var second = place(stage, stage.Loot.tool(1))
		var second_item = second.item
		await refresh()
		at = list.global_position + list.get_item_rect(1).get_center()
		finger(0, at, true)
		finger(0, at, false)
		tap(hud.door_prompt)
		await refresh()
		check(actor.inventory.remove_at(hand) == second_item, "immediate tap takes newly selected drop")
		var last
		var count := ceili(hud.console.dock.position.y / 36.0) + 2
		for i in count:
			last = place(stage, stage.Loot.tool(1))
		await refresh()
		check(list.visible and list.item_count == count + 1 and hud.door_prompt.get_rect().end.y <= hud.console.dock.position.y, "long list fits playfield")
		var center: Vector2 = actor.get_global_transform_with_canvas().origin
		var bounds: Rect2 = hud._prompt_bounds()
		var narrow := Vector2(bounds.end.x - 346, center.y)
		hud._place_pickup_list(narrow)
		check(list.position.x > narrow.x and hud.nudge_prompt.position.y >= hud.door_prompt.get_rect().end.y, "narrow column stacks actions away from actor")
		check(bounds.encloses(list.get_rect()) and bounds.encloses(hud.nudge_prompt.get_rect()), "stacked controls stay inside playfield")
		hud._place_pickup_list(Vector2(bounds.end.x - 60, center.y))
		check(list.get_rect().end.x < bounds.end.x - 60 and not hud.door_prompt.get_rect().intersects(hud.nudge_prompt.get_rect()), "near right edge puts pickups on the left")
		hud._place_pickup_list(center)
		check(list.get_item_rect(0).size.y >= 40 and list.size.y < list.get_item_rect(0).size.y * 6, "long list keeps five large rows")
		var start := list.get_global_rect().get_center() + Vector2.DOWN * 60
		finger(0, start, true)
		finger(0, start, false, true)
		await refresh()
		check(stage.interaction_target() == card, "cancelled list press keeps previous item")
		finger(0, start, true)
		for i in range(1,6):
			drag(0, start - Vector2.DOWN * (i*25))
			await process_frame
		finger(0, start - Vector2.DOWN * 125, false)
		await refresh()
		check(list.get_v_scroll_bar().value > 0 and stage.interaction_target() == card, "swipe scrolls without selecting or taking")
		var offset := list.get_v_scroll_bar().value
		var extra = place(stage, stage.Loot.tool(3))
		await refresh()
		check(list.get_v_scroll_bar().value == offset and stage.interaction_target() == card, "another drop does not reset manual scrolling")
		var visible_at := list.size * .5
		var scrolled_index := list.get_item_at_position(visible_at,true)
		finger(0, list.global_position + visible_at, true)
		finger(0, list.global_position + visible_at, false)
		await refresh()
		check(scrolled_index > 0 and list.is_selected(scrolled_index) and stage.interaction_target() == hud.listed_pickups[scrolled_index], "tap selects visible row after swipe")
		var next = hud.listed_pickups[scrolled_index + 1]
		var picked = stage.interaction_target().item
		tap(hud.door_prompt)
		await refresh()
		check(actor.inventory.remove_at(hand) == picked and stage.interaction_target() == next, "tap takes the visible item and advances by identity")
		check(list.get_v_scroll_bar().value == offset and list.is_selected(scrolled_index), "next item stays under the finger")
		stage.select_pickup(card)
		await refresh()
		stage.cycle_pickup(-1)
		await refresh()
		check(stage.interaction_target() == extra, "wrap reaches newly added item")
		var tail = extra.item
		press(KEY_E)
		press(KEY_E,false)
		await refresh()
		check(actor.inventory.remove_at(hand) == tail and stage.interaction_target() == last, "taking the last item selects the previous one")
		count -= 1
		await refresh()
		check(list.is_selected(count) and stage.interaction_target() == last and list.get_v_scroll_bar().value > 0, "wrap scrolls to final identical item")
		last.queue_free()
		await refresh()
		check(list.item_count == count and stage.interaction_target() == card, "deleted selection falls back")
		actor.apply_fitted_posture(actor.Posture.STANDING,actor.global_position)
		actor.inventory.select(actor.Inventory.Slot.LEFT_HAND)
		await refresh()
		stage.select_pickup(hud.listed_pickups[7])
		await refresh()
		list.get_v_scroll_bar().value = 240
		var crouched_item = hud.listed_pickups[7].item
		next = hud.listed_pickups[8]
		press(KEY_E)
		press(KEY_E,false)
		await refresh()
		check(actor.posture_target == actor.Posture.CROUCHING and not list.visible, "crouching suspends the list")
		actor._advance_posture(10)
		await refresh()
		actor._advance_posture(10)
		await refresh()
		check(stage.interaction_target() == next and list.get_v_scroll_bar().value == 240, "auto pickup restores the scrolled row after rising")
		for drop in hud.listed_pickups: drop.queue_free()
		await refresh()
		actor.apply_fitted_posture(actor.Posture.SUPINE,actor.global_position)
		var bag = actor.inventory
		check(bag.remove_at(hand) == crouched_item, "pickup: take the selected item into the hand before rising")
		bag.select(mouth)
		var file = stage.Loot.document(0)
		check(bag.receive(file,mouth,actor.held_height(mouth),actor.held_height(mouth)), "hold a document")
		var spare = place(stage,stage.Loot.document(1))
		await refresh()
		check(spare.pickup_slot(actor) == hand and hud.door_prompt._detail.is_empty() and hud.door_prompt.lens.visible, "pickup: free hand takes precedence over a mouth stack")
		var right = actor.Inventory.Slot.RIGHT_HAND
		var paper = spare.item
		check(spare.take(actor) and bag.item_at(hand) == paper and file.quantity == 1, "pickup: keep mouth stack untouched")
		bag.select(right)
		spare = place(stage,stage.Loot.document(1))
		check(spare.pickup_slot(actor) == hand and spare.take(actor) and paper.quantity == 2 and file.quantity == 1, "pickup: merge into hand before opening another slot")
		bag.remove_at(hand)
		bag.select(mouth)
		for slot in [hand,right]:
			check(bag.receive(stage.Loot.tool(1),slot,actor.held_height(slot),actor.held_height(slot)), "pickup: fill hands")
		spare = place(stage,stage.Loot.document(1))
		await refresh()
		check(spare.pickup_slot(actor) == mouth and hud.door_prompt._detail == "1 → 2" and hud.door_prompt.lens.visible, "full hands: preview the combined mouth stack")
		bag.remove_at(right)
		check(spare.pickup_slot(actor) == right, "pickup: use the other free hand")
		bag.remove_at(hand)
		actor.mana = actor.POCKET_COST
		check(actor.move_pocket(mouth,actor.Inventory.Slot.size()), "store the document")
		var tool = place(stage,stage.Loot.tool(1))
		stage.select_pickup(spare)
		await refresh()
		check(list.visible and hud.door_prompt._detail.is_empty(), "no pocket charge without mana")
		actor.mana = actor.POCKET_COST
		await refresh()
		check(hud.door_prompt._pocket and hud.door_prompt._detail == "−%d" % actor.POCKET_COST and "魔力" in hud.door_prompt.accessibility_description, "selected drop shows pocket cost when funded")
		var limit: Rect2 = hud._prompt_bounds(true)
		hud._place_pickup_list(Vector2(limit.end.x - hud.PickupMinWidth - 66, center.y))
		check(limit.encloses(hud.door_prompt.get_rect()), "pocket cost and inspect lens fit beside the right edge")
		stage.select_pickup(tool)
		await refresh()
		check(not hud.door_prompt._pocket and hud.door_prompt._detail.is_empty(), "other items clear the pocket preview")
		stage.select_pickup(spare)
		await refresh()
		tap(hud.door_prompt)
		await refresh()
		check(file.quantity == 2 and actor.mana == 0 and not list.visible, "tap merges into pocket for the shown price")
	hud.get_node("PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	print("PICKUPS ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
