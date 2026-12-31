extends "res://tools/verify_touch.gd"

func refresh() -> void:
	await physics_frame
	await process_frame
	await process_frame

func move_finger(from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0
	event.position = root.get_final_transform() * to
	event.relative = event.position - root.get_final_transform() * from
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func swipe(start: Vector2, end: Vector2) -> void:
	finger(0, start, true)
	move_finger(start, start.lerp(end, 0.3))
	await process_frame
	move_finger(start.lerp(end, 0.3),end)
	await process_frame
	finger(0, end, false)
	await refresh()

func mouse_drag(start: Vector2, end: Vector2) -> void:
	var a := root.get_final_transform() * start
	var b := root.get_final_transform() * end
	var event := InputEventMouseButton.new()
	event.position = a
	event.global_position = a
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	for point: Vector2 in [a.lerp(b, 0.5), b]:
		var move := InputEventMouseMotion.new()
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		move.position = point
		move.global_position = point
		move.relative = (b - a) * 0.5
		Input.parse_input_event(move)
		Input.flush_buffered_events()
		await process_frame
	event = event.duplicate()
	event.position = b
	event.global_position=b
	event.button_mask=0
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await refresh()

func check_ground_move(stage, drop) -> void:
	var actor = stage.player
	var control = actor.escape.telekinesis
	var item = drop.item
	var wear: int = item.uses_spent
	var mana: float = actor.mana
	var start: Vector2 = drop.global_position
	var near := start + Vector2(16, 0)
	var far := start + Vector2(46, 0)
	var at: Vector2 = stage.get_canvas_transform() * (start + Vector2(2, 0))
	finger(0, at, true)
	finger(0, at, false)
	await refresh()
	check(drop.global_position == start and actor.mana == mana and actor.control_left() == 0, "tapping off-center does not move a drop")
	await mouse_drag(at, at + Vector2(4, 0))
	await swipe(at, at + Vector2(8, 0))
	check(drop.global_position == start and actor.mana == mana and actor.control_left() == 0, "minor mouse and finger drift does not move a drop")
	check(not control.use(drop, item, start), "zero-distance ground move rejected")
	check(control.offer(drop, item, start + Vector2(24, 0)).get("cost") == 1 and control.offer(drop, item, start + Vector2(25, 0)).get("cost") == 2,
		"ground move rounds up at 24 units from the item")
	actor.mana = 1
	check(not control.use(drop, item, far) and actor.mana == 1, "ground move rejects insufficient mana")
	actor.mana = mana
	# Keep the item visible and pan just the valid landing point out of view.
	var sight = stage.perception.sight
	var view := root.canvas_transform
	var shifted := view
	shifted.origin.x += (sight.view().end.x - near.x) * view.x.x
	root.canvas_transform = shifted
	check(sight.can_see(start, false, true) and not sight.can_see(far, false, true) and not control.use(drop, item, far), "ground move rejects an unseen destination")
	root.canvas_transform = view
	check(control.offer(drop, item, far).get("reason") == "", "same destination is valid when visible again")
	var target: Vector2 = stage.get_canvas_transform() * far
	finger(0, at, true)
	move_finger(at, target)
	await process_frame
	check(root.gui_is_dragging(), "touch has a pending drop")
	finger(0, target, false, true)
	await refresh()
	check(not root.gui_is_dragging() and drop.global_position == start and actor.mana == mana and actor.control_left() == 0, "canceling a touch drag never commits the move")
	# Both ends remain in sight. Only the sweep between them meets this wall.
	var wall := StaticBody2D.new()
	var hitbox := CollisionShape2D.new()
	hitbox.shape = RectangleShape2D.new()
	hitbox.shape.size = Vector2(4, 20)
	wall.add_child(hitbox)
	stage.add_child(wall)
	wall.global_position = start.lerp(far, 0.5)
	await refresh()
	check(not control.offer(drop, item, wall.global_position).get("reason", "").is_empty(), "no landing inside an obstacle")
	check(sight.can_see(far, false, true) and not control.use(drop, item, far), "ground move cannot cross a wall to a visible destination")
	await mouse_drag(drop.get_global_transform_with_canvas().origin, stage.get_canvas_transform() * far)
	check(drop.global_position == start and actor.mana == mana and actor.control_left() == 0, "blocked ground drag leaves position, mana and cooldown intact")
	# A sliding door may already overlap the edge of the item before a drag starts.
	wall.global_position = start + Vector2(6, 0)
	await refresh()
	check(not control.offer(drop, item, far).get("reason", "").is_empty(), "overlapping door still blocks a move through its leaf")
	# The practice post stands just behind the drop. Five units clear the door on this side.
	check(control.offer(drop, item, start - Vector2(5, 0)).get("reason") == "", "move away from a door touching the drop")
	wall.queue_free()
	await refresh()
	await mouse_drag(drop.get_global_transform_with_canvas().origin, stage.get_canvas_transform() * near)
	check(drop.global_position.is_equal_approx(near) and actor.mana == mana - 1 and actor.control_left() > 0, "mouse moves a ground item for one mana")
	check(not control.use(drop, item, far) and drop.global_position.is_equal_approx(near) and actor.mana == mana - 1, "ground move respects control cooldown")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	await swipe(drop.get_global_transform_with_canvas().origin, stage.get_canvas_transform() * far)
	check(drop.global_position.is_equal_approx(far) and actor.mana == mana - 3 and actor.control_left() > 0, "touch moves a ground item 30 units for two mana")
	check(drop.settled and drop.item == item and item.uses_spent == wear and stage.pickups.count(drop) == 1, "ground moves preserve the worn tool and its registration")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)

func run() -> void:
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(1440,900)
	await process_frame
	var slots = load("res://factory/save_slots.gd")
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var actor = stage.player
	actor.body.primary_family = actor.body.Binding.Family.LEATHER
	var hud = stage.get_node("Overlay/Location")
	var bar = hud.get_node("InventoryBar")
	var sheet = hud.get_node("BodyInspector")
	var bag = actor.inventory
	var left = bag.Slot.LEFT_HAND
	var right = bag.Slot.RIGHT_HAND
	var knife = preload("res://items/sharp_knife.tres").duplicate()
	actor.body.equip_binding(&"ankle")
	actor.body.equip_binding(&"mid_thigh")
	var ankle = actor.body.binding_at(&"ankle")
	var thigh = actor.body.binding_at(&"mid_thigh")
	check(bag.receive(knife, left, actor.held_height(left), actor.held_height(left)), "knife fixture")
	stage.miracle.transform_now(true)
	check(not actor.escape.telekinesis.offer(left, knife, &"ankle").get("reason","").is_empty(), "transformation: suspended ankle cannot be cut remotely")
	stage.miracle.finish()
	check(actor.escape.telekinesis.offer(left, knife, &"ankle").get("reason","missing").is_empty(), "transformation: ankle can be cut again after expiry")
	if hud.console.auto_fold.button_pressed: tap(hud.console.auto_fold)
	sheet._select(&"ankle")
	await refresh()
	check(hud.console.gear_surface.is_visible_in_tree(), "control: drag target is open")
	var original_mana = actor.mana
	await swipe(bar.buttons[left].get_global_rect().get_center(), bar.buttons[right].get_global_rect().get_center())
	check(bag.item_at(right) == knife and actor.mana == original_mana, "ordinary drag still transfers without mana")
	await swipe(bar.buttons[right].get_global_rect().get_center(), bar.buttons[left].get_global_rect().get_center())
	check(bag.item_at(left) == knife, "ordinary return transfer")
	tap(bar.manipulate)
	check(bar.manipulate.button_pressed, "control enabled")
	var energy: float = actor.mana
	var hp: float = ankle.max_durability
	await mouse_drag(bar.buttons[left].get_global_rect().get_center(), hud.console.gear_surface.get_global_rect().get_center())
	check(actor.escape.target == ankle and sheet.field_read, "held knife starts timed cut")
	actor.escape.advance(12.0)
	check(ankle.max_durability < hp and knife.uses_spent == 1 and actor.mana == energy - 1, "held cut spends one use and mana")
	await refresh()
	check(bar.manipulate.text == "控物" and bar._control_clock > 0, "control label remains during cooldown")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	await refresh()
	check(bar._control_clock == 0, "control countdown clears on recovery")
	var drop = stage.GroundPickup.new()
	stage.get_node("GroundItems").add_child(drop)
	drop.global_position = actor.global_position + Vector2(32,0)
	drop.stock(knife, actor.support_height_at)
	stage._register_ground(drop)
	await refresh()
	var world_tool = drop.item
	var world_at = drop.get_global_transform_with_canvas().origin
	var before: float = actor.mana
	var previous: int = world_tool.uses_spent
	await swipe(world_at, hud.console.quick_slots[&"mid_thigh"].get_global_rect().get_center())
	check(sheet.selected == &"mid_thigh" and actor.escape.target == thigh, "world tool targets another point")
	actor.escape.advance(12.0)
	check(world_tool.uses_spent == previous + 1 and actor.mana == before - 2, "world tool spends distance cost")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	await refresh()
	await check_ground_move(stage, drop)
	await swipe(drop.get_global_transform_with_canvas().origin, bar.buttons[right].get_global_rect().get_center())
	check(bag.item_at(right) == world_tool, "world pickup into explicit slot")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	var control = actor.escape.telekinesis
	var control_cost: float = actor.mana
	await swipe(bar.buttons[left].get_global_rect().get_center(), Vector2(360,350))
	check(bag.item_at(left) == knife and actor.mana == control_cost, "empty drop cancels without discarding")
	check(not control.use(left, knife, &"eyes") and actor.mana == control_cost, "empty slot rejected")
	actor.mana = 0
	check(not control.use(left, knife, &"ankle") and actor.mana == 0, "no mana")
	actor.mana = control_cost
	check(control.use(left, knife, &"ankle"), "start before cancel")
	sheet._cancel_action()
	check(actor.mana == control_cost and knife.uses_spent == 1, "cancelled action spends nothing")
	actor.apply_fitted_posture(actor.Posture.SUPINE, actor.global_position)
	bag.select(bag.Slot.MOUTH)
	var pile = []
	for id in [4,3]:
		var pickup = stage.GroundPickup.new()
		stage.get_node("GroundItems").add_child(pickup)
		pickup.global_position = actor.global_position
		pickup.stock(stage.Loot.tool(id), actor.support_height_at)
		stage._register_ground(pickup)
		pile.append(pickup)
	await refresh()
	var list: ItemList = hud.pickup_list
	check(list.visible and list.item_count == 2, "two reachable items")
	if list.visible:
		var oil = pile[1].item
		await swipe(list.global_position + list.get_item_rect(1).get_center(), hud.console.quick_slots[&"ankle"].get_global_rect().get_center())
		check(actor.escape._tool == oil and actor.escape.slot == &"ankle", "second row drag uses that oil")
		actor.escape.advance(15.0)
		await refresh()
		check(oil.remaining_uses == 0 and not is_instance_valid(pile[1]) and is_instance_valid(pile[0]), "consumed world tool is removed")
		actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	var prop = stage.Fixture.new()
	prop.prepare("toolbox", true)
	prop.scale = Vector2.ONE * stage.FIXTURE_SCALE
	prop.position = actor.position + Vector2(0,-32)
	stage.add_child(prop)
	prop.install_door()
	var scissors = stage.Loot.tool(1)
	prop.loot.assign([scissors])
	check(not control.use(prop, scissors, &"ankle"), "shut toolbox rejected")
	prop.door.opened = true
	var panel = preload("res://container_contents.gd").new()
	panel.drag_item = bar.drag_container_item
	hud.add_child(panel)
	panel.display(prop, Rect2(400,100,230,36))
	await refresh()
	await swipe(panel.buttons[scissors].get_global_rect().get_center(), hud.console.gear_surface.get_global_rect().get_center())
	check(actor.escape._tool == scissors, "drag directly from an open container")
	prop.door.opened = false
	actor.escape.advance(15.0)
	check(not actor.escape.target and scissors.uses_spent == 0, "source closed before completion")
	panel.queue_free()
	prop.queue_free()
	await refresh()
	var site = stage.crevices[0]
	site.global_position = actor.global_position + Vector2(14, 0)
	check(control.use(left, knife, site) and site.item == knife and not bag.item_at(left), "install tool in wall")
	var fx = stage.spell_fx
	var sent = fx.flashes.back()
	check(sent.effect == fx.Cue.TRANSFER and sent.travel == Vector2(14,0) and site.is_processing(), "outgoing tool and blade glint")
	check(not control.use(site, knife, left) and site.item == knife,"cannot retrieve while control cools")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	check(control.use(site, knife, left) and site.item == null and bag.item_at(left) == knife, "retrieve tool")
	check(fx.flashes.back().travel == -sent.travel and not site.is_processing(), "reversed tool path clears glint")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	var count: int = fx.flashes.size()
	check(not control.use(site, knife, left) and fx.flashes.size() == count, "empty crevice has no trail")
	actor.magic_proficiency = 5
	var oil = stage.Loot.tool(3)
	bag.pockets[0] = oil
	var mana_before: float = actor.mana
	check(control.use(bag.Slot.size(), oil, &"ankle"), "start from pocket")
	actor.escape.advance(15.0)
	check(not bag.pockets[0] and actor.mana == mana_before - 1 - actor.POCKET_COST, "pocket cost and tool exhaustion")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	await refresh()
	actor.body.equip_binding(&"eyes")
	check(bar.manipulate.disabled and not bar.manipulate.button_pressed, "blindfold turns control off")
	check(not control.use(left, knife, &"ankle"), "no use while blind")
	actor.body.set_sample_worn(&"eyes", false)
	await refresh()
	check(not bar.manipulate.disabled and not bar.manipulate.button_pressed, "mode stays off")
	actor.body.equip_binding(&"wrist")
	actor.body.equip_binding(&"armbinder")
	check(not control.use(left, knife, &"wrist"), "covered equipment rejected")
	# Use an original stock item so the serialized ID belongs to the real run.
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await refresh()
	stage = current_scene
	actor = stage.player
	hud = stage.get_node("Overlay/Location")
	actor.body.equip_binding(&"ankle")
	var original
	for box in stage.containers:
		for item in box.loot:
			if item.use_method == Method.CUT and item.remaining_uses > 1 and item.can_use_on(actor.body.binding_at(&"ankle")):
				original = item
				box.loot.erase(item)
				break
		if original: break
	check(original != null, "stock cutter")
	if original:
		original.use_once()
		var wear: int = original.uses_spent
		actor.item_to_ground.emit(original, true, Vector2.ZERO)
		var ground = stage.get_node("GroundItems").get_child(-1)
		await refresh()
		var landing: Vector2 = actor.global_position + Vector2(44, 0)
		check(actor.escape.telekinesis.use(ground, original, landing), "move the stock cutter before saving")
		actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
		var cost = actor.escape.telekinesis.offer(ground, original, &"ankle").get("cost", 0)
		check(actor.escape.telekinesis.use(ground, original, &"ankle"), "start a saved tool action")
		actor.escape.advance(0.2)
		var saved = State.capture(stage)
		check(slots.load_run(self, saved), "restore mid-action")
		await scene_changed
		hud = current_scene.get_node("Overlay/Location")
		actor = current_scene.player
		var restored = actor.escape._tool
		check(restored and actor.escape.telekinesis.origin.item == restored and actor.escape.progress > 0, "restore original source and progress")
		var source = actor.escape.telekinesis.origin
		check(source and source.settled and source.global_position.is_equal_approx(landing) and restored.uses_spent == wear, "restore moved tool at its new location with its wear")
		var before_load_finish = actor.mana
		actor.escape.advance(20.0)
		check(restored and restored.uses_spent == wear + 1 and actor.mana == before_load_finish - cost, "restored tool pays once")
	hud.get_node("PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	print("CONTROL ",checks," checks ",errors," errors")
	quit(int(errors > 0))
