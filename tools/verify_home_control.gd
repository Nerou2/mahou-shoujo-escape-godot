extends "res://tools/verify_telekinesis.gd"

func run() -> void:
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(1440,900)
	await process_frame
	preload("res://player/escape_progress.gd").profile_prefix = "user://home-control-%d-" % Time.get_ticks_usec()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	current_scene.get_node("Menu/Actions/Start").pressed.emit()
	current_scene.get_node("SaveMenu").rows[1].pressed.emit()
	await scene_changed
	var home = current_scene
	var actor = home.player
	var control = actor.escape.telekinesis
	var bag = actor.inventory
	var left = bag.Slot.LEFT_HAND
	var bar = home.hud.console.bag
	var knife = home.desk.item
	actor.position = Vector2(60,120)
	actor.mana = 50
	home._layout()
	await refresh()
	check(bar.manipulate.is_visible_in_tree(), "home control visible")
	tap(bar.manipulate)
	check(bar.manipulate.button_pressed, "tap enables home control")
	var held: Vector2 = bar.buttons[left].get_global_rect().get_center()
	var desk: Vector2 = home.desk.get_global_transform_with_canvas().origin
	var cost: int = control.offer(home.desk, knife, left).get("cost", -1)
	check(cost == 2, "desk price depends on distance")
	await mouse_drag(desk, held)
	check(bag.item_at(left) == knife and not home.desk.item, "mouse retrieves desk knife")
	check(actor.mana == 50 - cost and actor.control_left() > 0, "home pays mana and cooldown")
	check(not control.use(left,knife,bag.Slot.RIGHT_HAND), "cooldown blocks second action")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	actor.position = Vector2(88,58)
	home._layout()
	await refresh()
	var rack = home.racks[1]
	var mount: Vector2 = home.get_canvas_transform() * (rack.position + Vector2.DOWN*5)
	await swipe(held, mount)
	check(rack.item == knife and not bag.item_at(left), "touch installs knife on middle rack")
	check(home.capture_home().tools[0] == bag.Slot.size()+1, "rack slot saved")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	actor.position = Vector2(149,50)
	home._layout()
	await refresh()
	check(not control.use(rack,knife,left), "bedroom wall blocks control")
	actor.position = Vector2(88,58)
	home._layout()
	await refresh()
	actor.mana = 0
	check(not control.use(rack,knife,left), "no free control at home")
	actor.mana = 50
	actor.body.equip_binding(&"eyes")
	check(bar.manipulate.disabled and not bar.manipulate.button_pressed and not control.use(rack,knife,left), "blindfold blocks control")
	actor.body.set_sample_worn(&"eyes", false)
	await refresh()
	tap(bar.manipulate)
	await swipe(mount, held)
	check(bag.item_at(left) == knife and not rack.item, "touch retrieves mounted knife")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	actor.body.equip_binding(&"ankle")
	var ankle = actor.body.binding_at(&"ankle")
	var before: float = ankle.max_durability
	var mana: float = actor.mana
	if home.hud.console.auto_fold.button_pressed: tap(home.hud.console.auto_fold)
	home.release._select(&"ankle")
	await refresh()
	await mouse_drag(bar.buttons[left].get_global_rect().get_center(),home.hud.console.gear_surface.get_global_rect().get_center())
	check(actor.escape.target == ankle and home.release.field_read, "start remote cut")
	actor.escape.advance(15.0)
	check(ankle.max_durability < before and actor.mana == mana-1 and bag.item_at(left) == knife, "remote cut spends once and keeps reusable tool")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	actor.position = Vector2(60,120)
	await refresh()
	check(control.use(home.kit,home.kit.item,bag.Slot.RIGHT_HAND), "take pick case")
	actor._advance_cooldowns(actor.CONTROL_COOLDOWN)
	actor.position = Vector2(88,58)
	home._layout()
	await refresh()
	check(not control.use(bag.Slot.RIGHT_HAND,bag.item_at(bag.Slot.RIGHT_HAND),rack), "pick case cannot be mounted")
	check(control.use(left,knife,rack), "mount knife before save")
	const Slots := State.Slots
	const SaveSlot := 3
	check(Slots.checkpoint(SaveSlot,State.capture(home),{}), "write home control save")
	var record: Dictionary = Slots.read(SaveSlot)
	if record.has("data") and Slots.load_run(self,record.data,SaveSlot,record):
		await scene_changed
		await refresh()
		var restored = current_scene
		var mounted = restored.racks[1]
		check(mounted.item and mounted.item.enchanted and not restored.desk.item and not restored.player.inventory.item_at(left), "load one mounted knife")
		restored.player._advance_cooldowns(restored.player.CONTROL_COOLDOWN)
		check(restored.player.escape.telekinesis.use(mounted,mounted.item,left), "use control after loading")
	else:
		check(false, "load home control save")
	print("HOME CONTROL ",checks," checks ",errors," errors")
	quit(int(errors > 0))
