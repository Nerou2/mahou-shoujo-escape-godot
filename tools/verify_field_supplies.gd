extends "res://tools/verify_pickups.gd"

const Build := preload("res://player/talent_build.gd")
const Catalog := preload("res://items/catalog.gd")
const Inv := preload("res://player/inventory.gd")
const Left := Inv.Slot.LEFT_HAND
const Right := Inv.Slot.RIGHT_HAND
const Mouth := Inv.Slot.MOUTH
const Feet := Inv.Slot.FEET

func use_key() -> void:
	press(KEY_U)
	press(KEY_U, false)

func give(p, item, slot: int) -> void:
	var height: int = p.held_height(slot)
	check(p.inventory.receive(item, slot, height, height), "supplies: receive " + item.display_name)
	p.inventory.select(slot)

func run() -> void:
	var prefix := "user://field_supplies_%d_" % OS.get_process_id()
	Build.storage_path = prefix + "talents.cfg"
	Build.Progress.storage_path = prefix + "progress.cfg"
	seed(197)
	change_scene_to_file(State.Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	await check_hand()
	if not errors:
		check_drink()
		await check_ground()
		check_vent()
	unload_current_scene()
	await process_frame
	OS.delay_msec(140)
	await process_frame
	print("FIELD_SUPPLIES ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))

func check_hand() -> void:
	var stage = current_scene
	var p = stage.player
	var bag = p.inventory
	var pouch := Catalog.make(&"energy_pouch")
	var driver := Catalog.make(&"screwdriver")
	give(p, driver, Right)
	give(p, pouch, Left)
	var hud = stage.get_node("Overlay/Location")
	var button: Button = hud.get_node("InventoryBar").remote_button
	stage._sync_remote()
	await refresh()
	check(button.is_visible_in_tree() and button.text.contains("撕开") and button.icon == pouch.icon, "supplies: visible tear action")
	var click := InputEventMouseButton.new()
	click.position = button.get_global_transform_with_canvas() * (button.size / 2)
	click.button_index = MOUSE_BUTTON_LEFT
	for down in [true, false]:
		click.pressed = down
		root.push_input(click, true)
	check(not stage.hold_target and not pouch.opened, "supplies: occupied mouth and other hand block tear")
	bag.remove_at(Right)
	for down in [true, false]:
		click.pressed = down
		root.push_input(click, true)
	check(stage.hold_target == stage.supplies and stage._hold_item == pouch, "supplies: empty hand helps with occupied mouth")
	stage._advance_hold(0.99)
	hud._sync_interrupt()
	check(not pouch.opened and hud.action_strip.visible and hud.action_strip.title == "撕开", "supplies: progress before one second")
	press(KEY_X)
	press(KEY_X, false)
	check(not stage.hold_target and not pouch.opened, "supplies: interrupt keeps the sealed pouch")
	check(hud.interruption.visible and hud.interruption.cause==p.Disruption.CANCEL and hud.interruption.fraction>.98,"supplies: one manual stop preserves paid progress")
	paused = true
	paused = false
	check(not hud.interruption.visible,"supplies: stop cue does not replay on unpause")
	use_key()
	stage._advance_hold(0.5)
	give(p, driver, Right)
	bag.select(Left)
	stage._advance_hold(0.5)
	check(not stage.hold_target and not pouch.opened, "supplies: losing the spare hand interrupts tear")
	check(hud.interruption.visible and hud.interruption.cause==p.Disruption.ACTION and is_equal_approx(hud.interruption.fraction,.5),"supplies: losing a hand breaks the actual hold")
	hud.interruption.clear()
	bag.remove_at(Right)
	p.body.equip_binding(&"palm")
	use_key()
	check(not stage.hold_target, "supplies: limited palm blocks tear")
	p.body.remove_binding(&"palm")
	use_key()
	p.body.equip_binding(&"fingers", State.Binding.Kind.FINGER_CUFFS)
	stage._advance_hold(1.0)
	check(not stage.hold_target and not pouch.opened, "supplies: lost finger control interrupts")
	p.body.remove_binding(&"fingers")
	use_key()
	stage._advance_hold(1.0)
	check(pouch.opened and bag.item_at(Left) == pouch and not stage.hold_target, "supplies: one second only opens")
	check(not hud.interruption.visible,"supplies: a completed hold never breaks")
	use_key()
	check(not stage.hold_target and bag.item_at(Mouth) != null, "supplies: occupied mouth cannot drink")
	bag.remove_at(Mouth)
	bag.select(Left)
	p.body.equip_binding(&"wrist")
	use_key()
	check(not stage.hold_target, "supplies: hand cannot reach mouth")
	p.body.remove_binding(&"wrist")
	var sealed := Catalog.make(&"energy_pouch")
	give(p, sealed, Right)
	p.body.equip_binding(&"wrist")
	use_key()
	check(not stage.hold_target, "supplies: empty mouth must be within reach to tear")
	p.body.remove_binding(&"wrist")
	use_key()
	check(stage.hold_target == stage.supplies, "supplies: right hand can bring a sealed pouch to the mouth")
	stage._advance_hold(0.5)
	p.body.equip_binding(&"mouth", State.Binding.Kind.BALL_GAG)
	stage._advance_hold(0.5)
	check(not stage.hold_target and not sealed.opened, "supplies: losing mouth assistance interrupts tear")
	p.body.remove_binding(&"mouth")
	use_key()
	stage._advance_hold(1.0)
	check(sealed.opened and bag.item_at(Right) == sealed and bag.item_at(Left) == pouch and not bag.item_at(Mouth), "supplies: mouth helps tear without swapping or drinking")
	bag.remove_at(Right)
	bag.select(Left)
	use_key()
	stage._advance_hold(1.99)
	p.body.equip_binding(&"mouth", State.Binding.Kind.BALL_GAG)
	stage._advance_hold(0.1)
	check(not stage.hold_target and p.energy_left == 0.0 and pouch.opened and bag.item_at(Left) == pouch, "supplies: interruption leaves opened pouch")
	p.body.remove_binding(&"mouth")
	use_key()
	bag.remove_at(Left)
	check(not State.capture(stage).has("hold"), "supplies: save after removal drops invalid action")
	var other := Catalog.make(&"energy_pouch")
	other.opened = true
	give(p, other, Left)
	stage._advance_hold(2.0)
	check(not stage.hold_target and p.energy_left == 0.0 and bag.item_at(Left) == other, "supplies: another pouch cannot finish this drink")
	use_key()
	stage._advance_hold(0.8)
	var data := State.capture(stage)
	check(data.has("hold") and data.hold.has("supply"), "supplies: pending action saved")
	check(State.Slots._can_restore(data), "supplies: saved item is valid")
	if not State.Slots.load_run(self, bytes_to_var(var_to_bytes(data))):
		check(false, "supplies: load drink")
		return
	await scene_changed
	await physics_frame
	stage = current_scene
	check(not has_meta(&"load_error") and stage.hold_target == stage.supplies and stage.player.inventory.item_at(Left).opened, "supplies: original opened pouch rebound")
	check(absf(stage.hold_progress() - 0.4) < 0.08, "supplies: restored drink progress")

func check_drink() -> void:
	var stage = current_scene
	var p = stage.player
	stage._advance_hold(1.2)
	check(p.energy_left == 40.0 and not p.inventory.item_at(Left), "supplies: consume at two seconds")
	p.stamina = p.stamina_limit - 20
	var before: float = p.stamina
	p.advance_condition(1.5)
	check(is_equal_approx(p.stamina - before, 4.5) and p.energy_left == 38.5, "supplies: independent recovery rate")
	var pouch := Catalog.make(&"energy_pouch")
	pouch.opened = true
	give(p, pouch, Mouth)
	use_key()
	stage._advance_hold(2.0)
	before = p.stamina
	p.advance_condition(1.0)
	check(not p.inventory.item_at(Mouth) and p.energy_left == 39 and is_equal_approx(p.stamina - before, 3.0), "supplies: mouth use refreshes without stacking")
	give(p, pouch, Feet)
	use_key()
	check(not stage.hold_target, "supplies: feet cannot drink")
	p.inventory.remove_at(Feet)
	p.apply_fitted_posture(p.Posture.SITTING, p.global_position)
	var bag = p.inventory
	for slot in [Mouth, Feet]:
		var spare := Catalog.make(&"energy_pouch")
		give(p, spare, slot)
		check(bag.has_room(Left) and p.transfer_targets(slot) & (1 << Left), "supplies: spare hand is reachable")
		use_key()
		check(not stage.hold_target and not spare.opened and bag.item_at(slot) == spare, "supplies: sealed pouch requires a hand")
		bag.remove_at(slot)
	p.apply_fitted_posture(p.Posture.STANDING, p.global_position)

func check_ground() -> void:
	var stage = current_scene
	var p = stage.player
	p.inventory.select(Mouth)
	var pouch := Catalog.make(&"energy_pouch")
	pouch.opened = true
	stage._drop_item(pouch, true)
	var drop = stage.pickups.back()
	drop.global_position = p.global_position
	check(drop.item == pouch and drop.item.opened, "supplies: dropped bag keeps identity and open state")
	use_key()
	check(not stage.hold_target, "supplies: mouth misses ground when standing")
	p.apply_fitted_posture(p.Posture.SUPINE, p.global_position)
	use_key()
	check(stage.hold_target == stage.supplies, "supplies: mouth can touch low pouch")
	drop.global_position += Vector2.RIGHT * 48
	stage._advance_hold(2.0)
	check(not stage.hold_target and drop.item == pouch and p.energy_left == 39, "supplies: losing contact keeps the bag")
	drop.global_position = p.global_position
	use_key()
	stage._advance_hold(0.5)
	var data := State.capture(stage)
	if not State.Slots.load_run(self, bytes_to_var(var_to_bytes(data))):
		check(false, "supplies: load effect and ground contact")
		return
	await scene_changed
	await physics_frame
	stage = current_scene
	p = stage.player
	check(absf(p.energy_left - 39) < 0.1 and stage.hold_target == stage.supplies, "supplies: restored duration and contact")
	drop = stage.supplies.ground
	stage._advance_hold(1.5)
	check(p.energy_left == 40 and drop.item == null and drop.is_queued_for_deletion(), "supplies: consume directly from ground")
	var strip = stage.get_node("Overlay/Location/BodyInspector").effects
	strip._refresh()
	strip._hover(strip.Id.ENERGY, true)
	check(strip.buttons[strip.Id.ENERGY].visible and strip.caption.text.contains("3 点体力") and strip.caption.text.contains("00:40"), "supplies: status and countdown")
	strip._hover(strip.Id.ENERGY, false)
	p.advance_condition(39.5)
	check(p.stamina == p.stamina_limit, "supplies: stamina capped")
	p.stamina -= 10
	var before: float = p.stamina
	p.advance_condition(2.0)
	strip._refresh()
	check(is_equal_approx(p.stamina - before, 1.5) and p.energy_left == 0.0 and not strip.buttons[strip.Id.ENERGY].visible, "supplies: fractional last tick and expiry")

func check_vent() -> void:
	var stage = current_scene
	var p = stage.player
	var encounter = stage.get_node("PatrolEncounter")
	var vent = encounter._tool_vents.front()
	var tool := Catalog.make(&"screwdriver")
	var sounds := []
	p.noise_made.connect(func(cue, at): sounds.append([cue, at]))
	p.marker.global_rotation = Vector2.UP.angle_to(-vent.normal)
	var at: Vector2 = vent.global_position + vent.normal * 15
	p.apply_fitted_posture(p.Posture.STANDING, at)
	give(p, tool, Left)
	use_key()
	check(not stage.hold_target, "supplies: standing hands too high")
	p.apply_fitted_posture(p.Posture.CROUCHING, at)
	p.body.equip_binding(&"palm")
	use_key()
	check(not stage.hold_target, "supplies: bound palm cannot use screwdriver")
	p.body.remove_binding(&"palm")
	use_key()
	check(stage.hold_target == stage.supplies and stage.supplies.vent == vent, "supplies: engage near low grille")
	stage._advance_hold(2.99)
	p.global_position = at + vent.normal * 40
	stage._advance_hold(0.02)
	check(not stage.hold_target and not vent.opened and vent.hits == 0 and sounds.is_empty(), "supplies: losing reach gives no partial hit or noise")
	p.global_position = at
	encounter._hunt_active = true
	encounter._inspection_left = 100.0
	for attempt in 2:
		use_key()
		stage._advance_hold(3.0)
		check(vent.opened and not vent.other.opened and p.inventory.item_at(Left) == tool and not tool.uses_spent, "supplies: open near side and retain driver")
		if attempt == 0:
			check(encounter._inspection_left == 100.0 * encounter.OPEN_VENT_FACTOR, "supplies: earlier inspection without loud penalty")
			vent.restore_grille()
	check(sounds == [[p.NoiseCue.CONTAINER_SMALL, vent.global_position], [p.NoiseCue.CONTAINER_SMALL, vent.global_position]], "supplies: one quiet sound per use")
	stage._duct_motion = -vent.normal
	stage._advance_duct()
	check(not vent.other.opened, "supplies: crouching cannot enter")
	p.apply_fitted_posture(p.Posture.SUPINE, p.global_position)
	p.global_position = vent.landing(p)
	stage._duct_motion = -vent.normal
	stage._advance_duct()
	check(vent.other.opened and stage._duct_arrival == vent.other, "supplies: traversal opens far side")
