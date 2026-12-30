extends "res://tools/verify_pickups.gd"

const Slots := preload("res://factory/save_slots.gd")
const Bag := preload("res://player/inventory.gd")
const Left := Bag.Slot.LEFT_HAND
const Right := Bag.Slot.RIGHT_HAND

func click_at(at: Vector2, button: MouseButton, control := false) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = root.get_final_transform() * at
		event.button_index = button
		event.pressed = down
		event.ctrl_pressed = control
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func check_combat(stage, actor, hud) -> void:
	var t = actor.techniques
	var bar = hud.get_node("TechniqueBar")
	var hits := []
	t.contact.connect(func(move): hits.append(move))
	var attacks := []
	t.strike.connect(func(move, _dir, _reach, _height, _damage): attacks.append(move))
	var before: float = actor.stamina
	t.punch_left = 0.11
	press(KEY_J)
	press(KEY_J,false)
	t.advance(0.02,true)
	check(attacks.is_empty() and actor.stamina == before, "early jab waits without paying")
	bar._refresh()
	check(bar.punch_cd.visible and bar.punch_cd.value > 0.5, "recovery visible before buffered strike")
	t.advance(0.10,true)
	check(attacks == [t.Move.PUNCH] and hits == attacks and t.contact_point.is_finite(), "jab resolves at contact")
	check(bar.punch_face._swing > 0 and bar.punch_face._impact > 0, "combat: jab confirms contact on its own button")
	check(is_equal_approx(actor.stamina, before - t.PUNCH_DRAIN * t.punch_interval()), "jab pays once")
	t.advance(0.5,true)
	check(attacks.size() == 1, "released tap does not auto-repeat")
	t.kick_left = 0.32
	press(KEY_K)
	press(KEY_K,false)
	t.advance(0.01,true)
	t.advance(0.4,true)
	check(attacks.size() == 1, "outside window expires")
	t.kick_left = 0.10
	t.kick_duration = t.kick_interval()
	bar._refresh()
	check(not bar.kick.disabled and bar.kick_face.recovery_fraction > 0 and bar.kick_face.recovery_fraction < .1, "kick accepts late input during recovery")
	actor.marker.rotation = PI
	tap(bar.kick)
	t.advance(0.01,true)
	check(attacks.size() == 1, "no premature touch kick")
	t.advance(0.10,true)
	check(attacks == [t.Move.PUNCH,t.Move.KICK] and hits.size() == 1 and not t.contact_point.is_finite(), "kick misses behind without hit feedback")
	check(bar.kick_face._swing > 0 and bar.kick_face._impact == 0, "combat: missed kick animates without contact flash")
	bar._refresh()
	check(bar.kick.disabled and is_equal_approx(bar.kick_face.recovery_fraction,1.0), "new kick begins a full sweep")
	t.advance(0.4,true)
	bar._refresh()
	check(is_equal_approx(bar.kick_face.recovery_fraction,t.kick_left / t.kick_duration), "kick sweep tracks actual recovery")
	t.kick_left = 0.09
	press(KEY_K)
	press(KEY_K,false)
	t.advance(0.01,true)
	paused = true
	paused = false
	t.advance(0.15,true)
	check(attacks.size() == 2, "pause clears the buffered kick")
	bar._refresh()
	check(bar.kick_face._ready_light > 0, "combat: recovery completes without a queued attack")
	t.punch_left = 0.1
	press(KEY_J)
	press(KEY_J,false)
	t.advance(0.03,true)
	t.advance(0.09,false)
	t.advance(0.05,true)
	check(attacks.size() == 2, "lock interrupts buffered attack")
	t.kick_left = 0.1
	press(KEY_K)
	press(KEY_K,false)
	t.advance(0.03,true)
	actor.stamina = 3
	t.advance(0.08,true)
	check(attacks.size() == 2 and actor.stamina == 3, "resource rechecked before kick")
	actor.stamina = before
	t.advance(0.03,true)
	check(attacks.size() == 2, "restoring stamina cannot revive a rejected kick")
	t.punch_left = 0.10
	for i in 3:
		press(KEY_J)
		press(KEY_J,false)
	t.advance(0.06,true)
	t.advance(0.05,true)
	t.advance(0.51,true)
	check(attacks.size() == 3, "multiple taps occupy only one pending strike")
	actor.marker.rotation = 0.0
	stage.aimed_spell = actor.Talents.BURST
	var mana: float = actor.mana
	click_at(Vector2(424,325), MOUSE_BUTTON_RIGHT)
	check(not stage.aimed_spell and not actor.casting and actor.mana == mana, "right click cancels aim without casting")

func check_inventory(stage, actor, hud) -> void:
	var bar = hud.get_node("InventoryBar")
	var bag: Bag = actor.inventory
	var knife = stage.Loot.tool(4)
	check(bag.receive(knife, Left, actor.held_height(Left), actor.held_height(Left)), "hold knife")
	bag.select(Left)
	await refresh()
	var hand: Vector2 = bar.buttons[Left].get_global_rect().get_center()
	var edge: Vector2 = bar.buttons[Right].get_global_rect().position
	var gap := Vector2(edge.x - 1, hand.y)
	var drag = bar.ItemDrag.new(actor,Left,bar.panel_bounds,bar.buttons)
	var preview = drag.make_preview()
	check(drag._slot_at(gap) == Right and drag._slot_at(hand) == Left, "drag chooses nearest edge in a gutter")
	check(drag._slot_at(Vector2(edge.x,edge.y-8)) != Right, "vertical slip cannot select the hand")
	preview.free()
	drag.free()
	click_at(hand, MOUSE_BUTTON_WHEEL_DOWN)
	check(bag.selected == Right, "wheel rotates held slots")
	click_at(hand, MOUSE_BUTTON_RIGHT)
	check(paused and hud.detail_window.item == knife and bag.selected == Right, "inspect without changing slot")
	hud.detail_window.close()
	await refresh()
	for down in [true,false]:
		var tab := InputEventKey.new()
		tab.physical_keycode = KEY_TAB
		tab.pressed = down
		tab.shift_pressed = true
		root.push_input(tab,true)
	check(bag.selected == Left, "reverse Tab")
	actor.mana = 20
	click_at(hand,MOUSE_BUTTON_LEFT,true)
	check(bag.pockets[0] == knife and not bag.item_at(Left) and actor.mana == 15, "Ctrl click stores and pays once")
	await refresh()
	var pocket: Vector2 = bar.buttons[Bag.Slot.size()].get_global_rect().get_center()
	actor.mana = 2
	click_at(pocket,MOUSE_BUTTON_LEFT,true)
	check(not paused and bag.pockets[0] == knife and actor.mana == 2, "failed shortcut consumes neither item nor mana")
	actor.mana = 20
	click_at(pocket,MOUSE_BUTTON_LEFT,true)
	check(not paused and bag.item_at(Left) == knife and not bag.pockets[0] and actor.mana == 15, "retrieve to selected slot")
	var layer = bar.ItemDrag.new(actor,Left,bar.panel_bounds,bar.buttons)
	hud.add_child(layer)
	bar.buttons[Left].force_drag(knife, layer.make_preview())
	check(root.gui_is_dragging(), "active item drag")
	click_at(Vector2(450,310),MOUSE_BUTTON_RIGHT)
	check(not root.gui_is_dragging() and bag.item_at(Left) == knife and not actor.casting, "cancel drag without dropping or shooting")
	bag.remove_at(Left)
	var second = stage.Loot.document(1)
	bag.receive(second,Left,actor.held_height(Left),actor.held_height(Left))
	bag.pockets[1] = stage.Loot.document(0)
	actor.mana = 20
	click_at(hand,MOUSE_BUTTON_LEFT,true)
	check(not bag.pockets[0] and bag.pockets[1].quantity == 2 and not bag.item_at(Left) and actor.mana == 15, "merge before using a free pocket")

func check_motion(stage, actor) -> void:
	var start_position: Vector2 = actor.global_position
	actor.marker.rotation = 0.0
	press(KEY_S)
	for tick in 8: actor._update_motion(1.0 / 60.0)
	check(actor.global_position.is_equal_approx(start_position), "turn before crossing the forward arc")
	actor._update_motion(1.0 / 60.0)
	check(actor.global_position.y > start_position.y and absf(rad_to_deg(actor.marker.rotation)) < 96.0, "about-face moves by frame nine at normal walk speed")
	press(KEY_S,false)
	actor.global_position = start_position
	actor.marker.rotation = 0.0
	var at := Vector2(270,336)
	finger(0,at,true)
	drag(0,at+Vector2(16,0))
	check(actor.movement_stick() == Vector2.ZERO, "drift before engagement")
	drag(0,at+Vector2(370,0))
	check(actor._touch_sprint, "long swipe sprints")
	drag(0,at+Vector2(150,0))
	check(actor.movement_stick() == Vector2.LEFT and not actor._touch_sprint, "reverse without crossing initial touch")
	finger(0,at,false)
	check(actor.movement_stick() == Vector2.ZERO, "release clears floating origin")
	actor.pointer_steering = true
	press(KEY_D)
	check(not actor.pointer_steering, "key takes over steering")
	press(KEY_D,false)
	var spring = stage.mana_springs.front()
	var start: Vector2 = spring.global_position
	spring.global_position = actor.global_position + Vector2.RIGHT * (spring.REACH + 2)
	stage._item_area = Rect2()
	actor.velocity = Vector2.RIGHT * actor.speed
	check(stage.interaction_target() == null, "approach starts out of reach")
	press(KEY_E)
	press(KEY_E,false)
	spring.global_position -= Vector2.RIGHT * 4
	stage._physics_process(0.04)
	check(not stage.channel, "release cancels approach")
	spring.global_position += Vector2.RIGHT * 4
	press(KEY_E)
	stage._physics_process(0.02)
	check(not stage.channel, "approach does not extend reach")
	spring.global_position -= Vector2.RIGHT * 4
	stage._physics_process(0.04)
	press(KEY_E,false)
	check(stage.channel == spring, "held interact engages after entering reach")
	stage._cancel_hold()
	spring.global_position += Vector2.RIGHT * 4
	press(KEY_E)
	for i in 10: stage._physics_process(0.02)
	spring.global_position -= Vector2.RIGHT * 4
	stage._physics_process(0.04)
	press(KEY_E,false)
	check(not stage.channel, "held interaction expires without collecting later targets")
	actor.velocity = Vector2.ZERO
	spring.global_position = start

func check_overlap(stage, actor) -> void:
	actor.apply_fitted_posture(actor.Posture.SUPINE, actor.global_position)
	actor.inventory.select(Bag.Slot.MOUTH)
	var a = place(stage,actor.inventory.remove_at(Bag.Slot.MOUTH))
	var b = place(stage,stage.Loot.tool(1))
	stage.select_pickup(a)
	check(stage.interaction_target(a.global_position) == a, "exact overlap uses chosen row")
	b.global_position += Vector2.RIGHT * 4
	check(stage.interaction_target(b.global_position) == b, "explicit click wins over selected row and player distance")
	check(stage.nearest_pickup(b.global_position,false,true) == b, "remote grab follows identical pointer priority")
	check(stage.interaction_target() == a, "pointer query preserves keyboard choice")
	var chosen = b.item
	check(stage.try_interact(stage.interaction_target(b.global_position), &"move_to_pointer") and actor.inventory.item_at(Left) == chosen and a.item != null, "direct pickup commits only the pointed item")

func run() -> void:
	root.size = Vector2i(1280, 576)
	await process_frame
	var stage = load(Slots.DEBUG_MAP).instantiate()
	var actor = stage.get_node("Player")
	actor.build.points = Vector3i(4,3,5)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	actor.set_physics_process(false)
	stage.set_physics_process(false)
	var hud = stage.get_node("Overlay/Location")
	check_combat(stage,actor,hud)
	await check_inventory(stage,actor,hud)
	check_motion(stage,actor)
	check_overlap(stage,actor)
	unload_current_scene()
	await create_timer(0.6).timeout
	print("CONTROL FEEL ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
