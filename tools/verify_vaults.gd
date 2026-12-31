extends SceneTree

const Catalog := preload("res://items/catalog.gd")
const Remote := preload("res://items/remote.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Loot := preload("res://factory_loot.gd")
const Vaults := preload("res://factory/vaults.gd")
var errors := 0
var checks := 0

func _initialize():
	run.call_deferred()

func start(value: int, n := 384):
	Alert.initial = value
	seed(n)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	Alert.initial = 0

func approach(door):
	var p = current_scene.player
	p.marker.global_rotation = door.global_rotation
	p.global_position = door.interaction_point() + Vector2.DOWN.rotated(door.global_rotation)*11
	p.force_update_transform()
	current_scene.camera.reset_smoothing()
	current_scene.camera.force_update_scroll()
	await physics_frame
	await physics_frame
	await process_frame

func vaults():
	return current_scene.containers.filter(func(box):return not box.passcode.is_empty())

func clear_body():
	var body = current_scene.player.body
	# Removing an outer sleeve or ring can reveal another layer in the same slot.
	for layer in 3:
		if body._worn.is_empty(): break
		for slot in body._worn.keys(): body.remove_binding(slot)
	check(body._worn.is_empty(), "keypad fixture starts without covered hands or feet")

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		errors += 1
		push_error("Vault: " + label)

func keypad():
	return current_scene.ui.get_node_or_null("VaultKeypad")

func key(code: int):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func tap(button: Control):
	var at := root.get_final_transform() * button.get_global_rect().get_center()
	for pressed in [true,false]:
		var touch := InputEventScreenTouch.new()
		touch.position = at
		touch.pressed = pressed
		Input.parse_input_event(touch)
		Input.flush_buffered_events()

func check_stock(count: int):
	check(vaults().size() == 2, "two fixed safes")
	for room in Vaults.ROOMS:
		var matching = vaults().filter(func(b): return b.room == room)
		check(matching.size() == 1, room)
		for box in matching:
			check(box.picture == (box.SafeLid if box.Options.foundry else box.ClassicSafe), room + " dedicated keypad lid")
			check(box.loot.size() == count and box.loot.all(func(it):return it.rarity == Loot.Item.Rarity.RARE), room + " exact rare count")
			check(box.passcode == Vaults.code(current_scene.vault_seed, room), room + " seed")

func check_elites():
	var e = current_scene.get_node("PatrolEncounter")
	var elites = e.units.filter(func(u):return u.elite)
	check(elites.size() == 2, "elite count")
	for u in elites:
		var drone = u.kind == u.Kind.DRONE
		check(u.speed == (60 if drone else 40) and u.base_health == roundi((u.DRONE_HEALTH if drone else u.BOX_HEALTH) * 1.5), "elite stats")
		check(u.attack_interval < (u.DRONE_INTERVAL if drone else u.BOX_INTERVAL), "faster attack")
		var box = vaults().filter(func(b):return b.room == Vaults.ROOMS[u.kind]).front()
		var cards = u.cargo.filter(func(it):return it.key_for == box.door.lock_kind)
		check(cards.size() == 1 and box.passcode in cards[0].inspection_note, "corresponding card")

func reload_run(legacy := false):
	var snapshot = current_scene.RunState.capture(current_scene)
	if legacy: snapshot.erase("vault_seed")
	if not current_scene.RunState.Slots.load_run(self, bytes_to_var(var_to_bytes(snapshot))):
		check(false,"load")
		return
	await scene_changed
	await physics_frame
	await physics_frame

func check_blank_keypad():
	check(keypad()._cells.all(func(cell):return cell.text.is_empty()), "no prefilled digits")
	for label in keypad().find_children("*","Label",true,false):
		check(label.text.is_empty() or label.text == keypad().door.get_parent().title(), "no answer or carrier hint on keypad")

func check_model(box, opened: bool):
	var info = current_scene.describe_fixture(box)
	var model = load(info[4]).instantiate()
	root.add_child(model)
	const Art := preload("res://pixel_top/models/fixture_model.gd")
	check(model is Art and model.kind == (Art.Kind.ELECTRONIC_SAFE_OPEN if opened else Art.Kind.ELECTRONIC_SAFE), "electronic cabinet inspection matches door")
	check(model.get_child_count() > 0, "inspection mesh present")
	model.queue_free()

func test_keypad(box):
	var s = current_scene
	var p = s.player
	var door = box.door
	check_model(box,false)
	await approach(door)
	check(s.interaction_target() == door and s.lock_in_reach(door), box.room + " reachable")
	check(not p._valid_cast_lock(p.UNLOCK,&"",door) and not p._valid_cast_lock(p.Talents.REMOTE,&"",door), "no magic")
	check(not s.try_interact(door,&"mouth_nudge",true) and not paused, "shortcut blocked")
	check(not door.unlock() and not Catalog.make(&"master_key").opens_lock(door.lock_kind) and not Catalog.template(&"wire").opens_lock(door.lock_kind), "no mechanical bypass")
	var hand = p.Inventory.Slot.LEFT_HAND
	var wire = Catalog.template(&"wire").duplicate()
	var held = p.inventory.item_at(hand)
	p.inventory._contents[hand] = wire
	s.begin_door_pick(door,hand)
	check(not paused and not get_first_node_in_group(&"active_lockpick") and door.has_lock and wire.uses_spent==0,"keypad rejects lockpick trial")
	p.inventory._contents[hand] = held
	check(s.interaction_slot(door)==p.Inventory.Slot.LEFT_HAND, "hand")
	p.body.equip_binding(&"fingers",p.body.Binding.Kind.FINGER_CUFFS)
	check(s.interaction_slot(door)==p.Inventory.Slot.FEET, "toes only")
	p.body.equip_binding(&"toes",p.body.Binding.Kind.TOE_CUFFS)
	check(s.interaction_slot(door)<0 and not s.try_interact(door,&"interact") and not paused, "both unavailable")
	s.miracle.transform_now(true)
	check(s.interaction_slot(door)==hand, "keypad: transformation frees fingers")
	s.miracle.finish()
	check(s.interaction_slot(door)<0, "keypad: restrictions return on expiry")
	p.body.remove_binding(&"fingers")
	check(s.try_interact(door,&"interact") and paused and keypad()!=null, "fingers only")
	if not keypad():return
	var encounter = s.get_node("PatrolEncounter")
	var alarms: Array[Vector2] = []
	var listen := func(cue, at):
		if cue == p.NoiseCue.ALARM: alarms.append(at)
	p.noise_made.connect(listen)
	check_blank_keypad()
	key(KEY_ESCAPE)
	await process_frame
	check(not paused and door.has_lock and not keypad(),"cancel")
	p.body.remove_binding(&"toes")
	check(s.try_interact(door,&"interact"), "retry")
	if not keypad():return
	key(KEY_KP_0)
	key(KEY_ENTER)
	check(door.has_lock and keypad()._digits == "0","incomplete and leading zero")
	key(KEY_BACKSPACE)
	var other = vaults().filter(func(b):return b!=box).front()
	for digit in other.passcode: key(KEY_0+int(digit))
	check(alarms.is_empty(), "cancel, partial code and editing stay silent")
	var before: int = encounter.alert.value
	var origin: Vector2 = door.interaction_point()
	key(KEY_ENTER)
	var notice = s.get_node("Overlay/Location").event_log.entries.back()
	var expected := "警戒已满" if before >= 100 else "警戒 +%d" % mini(6,100-before)
	check(notice.compact() and "密码错误" in notice.brief and expected in notice.brief and expected in notice.words, "keypad feedback shows actual capped alert")
	check(alarms == [origin] and encounter.alert.value == mini(100, before + 6), "one alarm at keypad with capped alert")
	check(encounter.units.any(func(unit):return unit.reinforcement and unit.sound_origin == origin), "drone investigates wrong code")
	check(encounter.get_children().any(func(node):return node.get_script() == encounter.SoundWave and node.global_position == origin and node.can_process()), "alarm plays during keypad pause")
	check(door.has_lock and paused and keypad()._digits.is_empty(), "wrong code")
	check("".join(keypad()._cells.map(func(cell):return cell.text))=="密码错误", "error in digit cells")
	key(KEY_1)
	check("".join(keypad()._cells.map(func(cell):return cell.text))=="1", "retry clears error")
	key(KEY_BACKSPACE)
	await process_frame
	await process_frame
	var grid = keypad()._confirm.get_parent()
	for digit in box.passcode:
		tap(grid.get_child(10 if digit=="0" else int(digit)-1))
	tap(keypad()._confirm)
	await process_frame
	check(not paused and not door.has_lock and door.opened and box.contents_in_front(p), "touch open and search")
	if paused: keypad()._close()
	check(s.interaction_target() == box, "loot available after unlock")
	check_model(box,true)
	check(alarms.size() == 1, "correct retry stays silent")
	p.noise_made.disconnect(listen)

func check_loot_pool():
	var s = current_scene
	var ordinary = s.containers.filter(func(b):return b.passcode.is_empty())
	seed(s.run_seed)
	var layout = s.TableLayout.roll(s.get_node("Floor").active_plan,s.run_seed,s.FIXTURE_SCALE)
	var total := 0
	for room in layout: total += layout[room].size()
	check(ordinary.size() == total, "ordinary quota preserved")
	var dry := false
	# The current ordinary stock first rolls no rare items at seed 344 on this layout.
	for n in 512:
		for box in s.containers: box.loot.clear()
		seed(n)
		Loot._fill_boxes(ordinary,s.card_rooms,false)
		if ordinary.any(func(box):return box.loot.any(func(item):return item.rarity==Loot.Item.Rarity.RARE)):continue
		dry = true
		for box in s.containers: box.loot.clear()
		seed(n)
		Loot._base_stock(s.containers,s.card_rooms)
		var original_sizes := {}
		for box in ordinary:
			check(not box.loot.any(func(item):return not item is Remote and item.rarity==Loot.Item.Rarity.RARE),"no bonus on dry roll")
			original_sizes[box] = box.loot.size()
		for box in s.containers: box.loot.clear()
		seed(n)
		Loot.populate(s.containers,s.card_rooms)
		for box in ordinary:
			for i in box.loot.size():
				var item = box.loot[i]
				if item is Remote or item.rarity!=Loot.Item.Rarity.RARE: continue
				check(i>=original_sizes[box] and item.supply_id in Catalog.ids("tool"),"only extra tools may roll rare on dry stock")
		check_stock(1)
		break
	check(dry,"dry roll exercised")

func check_rotation():
	var old_codes = vaults().map(func(box):return box.passcode)
	var map_seed = current_scene.run_seed
	var pocket_card = current_scene.player.inventory.pockets[0]
	current_scene.reset_after_custody()
	if pocket_card:
		check(current_scene.get_node("PatrolEncounter")._reserve[1].cargo.has(pocket_card), "original pocket card returned to drone")
	check(current_scene.run_seed == map_seed, "rotation leaves map seed intact")
	for box in vaults():
		check(box.passcode not in old_codes and box.door.passcode == box.passcode, "new code on both safe and lock")
		for old in old_codes:
			check(not box.door.unlock(old), "old codes rejected")
	check_elites()
	var new_codes = vaults().map(func(box):return box.passcode)
	await reload_run()
	check(vaults().map(func(box):return box.passcode) == new_codes, "save/load preserves rotated codes")
	check_elites()

func check_card_owners():
	current_scene.player.magic_proficiency = 5
	var e = current_scene.get_node("PatrolEncounter")
	var bag = current_scene.player.inventory
	var old = e._reserve[1].cargo.pop_back()
	bag.pockets[0] = old
	var exit_code = current_scene.exit_gate.access_code
	var safe = current_scene.mission.vault
	var index = safe.loot.find_custom(func(item):return item.key_for==exit_code)
	check(index>=0,"exit card in mission safe")
	bag._merge_stack(old,safe.loot.pop_at(index))
	var key = Catalog.make(&"master_key")
	bag.pockets[1] = key
	await reload_run()
	check(current_scene.player.inventory.pockets[0].has_key(exit_code) and current_scene.player.inventory.pockets[0].is_vault_card(),"mixed card stack survives load")
	await check_rotation()
	bag = current_scene.player.inventory
	check(bag.pockets[0].key_for==exit_code and bag.pockets[0].quantity==1 and bag.pockets[1].key_for == key.key_for, "only expired PIN returned, access card and key preserved across reload")
	e = current_scene.get_node("PatrolEncounter")
	var guard = e.units[0]
	var normal = Catalog.make(&"binding_key")
	var guard_card = e._reserve[1].cargo.pop_back()
	guard.cargo.append_array([guard_card,normal])
	guard.sensed_cargo = guard.cargo.size()
	var card = e._reserve[0].cargo.pop_back()
	current_scene._drop_item(card,true)
	current_scene.reset_after_custody()
	check(e._reserve[1].cargo.has(guard_card) and e._reserve[0].cargo.has(card), "original cards returned to their respective elites")
	check(guard.cargo == [normal] and guard.sensed_cargo == 1, "other carrier keeps ordinary cargo and perception count")
	check(not current_scene.pickups.any(func(x):return x.item == card), "airborne expired card removed immediately")
	check_elites()
	bag = current_scene.player.inventory
	bag.thighs[0] = e._reserve[1].cargo.pop_back()
	bag._contents[bag.Slot.LEFT_HAND] = e._reserve[0].cargo.pop_back()
	current_scene.reset_after_custody()
	check(not bag.thighs[0] and not bag.item_at(bag.Slot.LEFT_HAND), "expired held and thigh cards cleared")
	check(not current_scene.pickups.any(func(x):return x.item and x.item.is_vault_card()), "no expired cards dropped during confiscation")
	check(e._reserve[1].cargo.has(guard_card) and e._reserve[0].cargo.has(card), "same two cards after repeated custody")
	check_elites()
	var bin = current_scene.containers.filter(func(b):return b.passcode.is_empty()).front()
	bin.loot.append(e._reserve[0].cargo.pop_back())
	current_scene.reset_after_custody()
	check(not bin.loot.has(card) and e._reserve[0].cargo.has(card), "stored card returned to box elite")
	check_elites()

func test_fixture_pick(door):
	clear_body()
	var s = current_scene
	var p = s.player
	p.apply_fitted_posture(p.Posture.STANDING,p.global_position)
	var hand = p.Inventory.Slot.LEFT_HAND
	var wire = Catalog.template(&"wire").duplicate()
	p.inventory._contents[hand] = wire
	p.inventory.select(hand)
	await approach(door)
	check(s.interaction_slot(door) == hand,"fixture lock reachable with wire")
	check(s.try_interact(door,&""),"start fixture lock interaction")
	s._advance_hold(0.3)
	var trial = get_first_node_in_group(&"active_lockpick")
	check(trial != null and trial.zones.size() == 3 and trial.face.total == 3,"three distinct pins for "+door.pick_label)
	if not trial: return
	if trial.zones.size() != 3:
		trial.end(trial.Result.CANCEL)
		return
	check(trial.level==door.pick_difficulty,"pin width retains fixture difficulty")
	trial.ready_in = 0.0
	for index in [2,0]:
		trial.phase = (trial.zones[index].x + trial.zones[index].y)*0.5
		trial.strike()
	check(trial.hits == 2 and trial.outcome == -1 and door.has_lock and wire.uses_spent == 0,"two hits do not open or spend")
	trial.strike()
	check(trial.hits == 2 and trial.misses == 1 and door.has_lock,"duplicate zone cannot finish")
	await reload_run()
	trial = get_first_node_in_group(&"active_lockpick")
	check(trial != null and trial.hits == 2 and trial.zones.size() == 3,"restore two pins")
	if not trial: return
	door = current_scene.openables[trial.door_index]
	wire = current_scene.player.inventory.item_at(hand)
	trial.phase = (trial.zones[1].x + trial.zones[1].y)*0.5
	trial.strike()
	trial._process(0.6)
	check(not door.has_lock and wire.uses_spent == 1 and not paused,"third distinct hit opens and spends once")

func run():
	for n in 100:
		var a := Vaults.code(n,Vaults.ROOMS[0])
		var b := Vaults.code(n,Vaults.ROOMS[1])
		check(a.length()==4 and b.length()==4 and a!=b, "different four-digit codes")
		var next := Vaults.next_seed(n)
		for room in Vaults.ROOMS:
			check(Vaults.code(next, room) not in [a,b], "rotation never repeats or swaps")
	await start(0)
	var patrol = current_scene.get_node("PatrolEncounter")
	patrol.units[0].take_hit(999,false)
	check(patrol.alert.value == 2, "drone shutdown raises alert by two")
	var safe_door = current_scene.mission.vault.door
	safe_door.opened = true
	check(patrol.alert.value == 8, "first safe opening raises alert by six")
	safe_door.opened = false
	safe_door.opened = true
	check(patrol.alert.value == 8, "reopening the same safe adds no alert")
	safe_door.opened = false
	await test_fixture_pick(safe_door)
	await test_fixture_pick(current_scene.new_doors.keys().filter(func(d):return d.has_lock and Catalog.template(&"wire").opens_lock(d.lock_kind)).front())
	await start(32)
	var initial = current_scene.vault_seed
	var enc = current_scene.get_node("PatrolEncounter")
	var escort = enc.units[1]
	escort.global_position = current_scene.player.global_position
	enc._start_escort(escort)
	enc._advance_escort(0.0)
	check(current_scene.vault_seed == initial, "no change before arrival")
	enc._route.clear()
	enc._route.append({"at":escort.global_position})
	enc._advance_escort(0.0)
	check(current_scene.vault_seed != initial and enc.alert.value == 40, "rotate on arrival before first elite spawn")
	check_elites()
	var returned = enc._reserve[1].cargo.pop_back()
	current_scene.player.inventory.pockets[0] = returned
	enc.change_alert(-5)
	enc._withdraw_reserves()
	await physics_frame
	check(enc._reserve.size() == 1, "one elite withdrew before custody")
	current_scene.reset_after_custody()
	enc.change_alert(8)
	check(enc._reserve[1].cargo.has(returned), "same card when elite rejoins on custody alert")
	check_elites()
	await start(36)
	var shift = current_scene.get_node("PatrolEncounter")
	shift._reserve[0].take_hit(999,false)
	check(shift.alert.value == 40 and shift._reserve[0].cargo.size() == 1, "ordinary kill does not drop new elite card")
	check_elites()
	clear_body()
	var card_holder = shift._reserve[1]
	var player = current_scene.player
	var slot = player.Inventory.Slot.LEFT_HAND
	var credential = card_holder.cargo.pop_back()
	check(player.inventory.receive(credential,slot,player.held_height(slot),player.held_height(slot)), "hold matching card")
	var door = vaults().filter(func(box):return box.door.lock_kind==credential.key_for).front().door
	await approach(door)
	check(current_scene.try_interact(door,&"interact") and paused, "open keypad with matching card")
	if keypad():
		check_blank_keypad()
		key(KEY_ESCAPE)
		await process_frame
	await start(39)
	check_stock(1)
	var e = current_scene.get_node("PatrolEncounter")
	check(not e.units.any(func(u):return u.elite), "no elite below 40")
	e.change_alert(1)
	check_elites()
	e.change_alert(50)
	check_stock(1)
	check_elites()
	check_loot_pool()
	await start(89, 478)
	check_stock(1)
	check_elites()
	check(current_scene.get_node("PatrolEncounter").alert.tier == 3 and Alert.tier_for(70)==3, "global high tier unchanged")
	await start(90)
	check_stock(2)
	check_elites()
	clear_body()
	var s = current_scene
	var ordinary = s.mission.vault.door
	await approach(ordinary)
	var p = s.player
	check(s.lock_in_reach(ordinary) and not p._valid_cast_lock(p.UNLOCK,&"",ordinary) and not p._valid_cast_lock(p.Talents.REMOTE,&"",ordinary), "ordinary safe rejects both spells")
	check(Catalog.make(&"master_key").opens_lock(ordinary.lock_kind) and Catalog.template(&"wire").opens_lock(ordinary.lock_kind),"ordinary mechanical methods")
	for box in vaults(): await test_keypad(box)
	await reload_run(true)
	check(current_scene.vault_seed == current_scene.run_seed, "old save retains original PINs")
	check_elites()
	check_stock(2)
	check(vaults().all(func(b):return b.door.opened and not b.door.has_lock), "restored open")
	await check_rotation()
	check(vaults().all(func(b):return not b.door.opened and b.door.has_lock), "relocked")
	check_stock(2)
	check_elites()
	e = current_scene.get_node("PatrolEncounter")
	var carrier = e._reserve[0]
	var card = carrier.cargo[0]
	carrier.take_hit(999, false)
	await physics_frame
	check(not carrier.cargo.has(card) and current_scene.get_node("GroundItems").get_children().any(func(g):return g.item==card), "card drop")
	e._update_roster()
	check(not carrier.cargo.has(card) and carrier.cargo.is_empty(), "no reissue")
	await reload_run()
	e = current_scene.get_node("PatrolEncounter")
	check(e._cards_issued and e._reserve[0].cargo.is_empty(), "issuance survives load")
	var drops = current_scene.get_node("GroundItems").get_children().filter(func(g):return g.item and g.item.key_for==card.key_for)
	check(drops.size()==1 and drops[0].item.inspection_note==card.inspection_note, "ground code survives load")
	await check_card_owners()
	for box in vaults(): check(box.door.unlock(box.passcode), "new code accepted")
	unload_current_scene()
	await create_timer(0.5).timeout
	print("VAULTS ",checks," checks ",errors," errors")
	quit(int(errors>0))
