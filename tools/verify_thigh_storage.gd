extends "res://tools/verify_inventory_drag.gd"

const Loot := preload("res://factory_loot.gd")
const Slots := preload("res://factory/save_slots.gd")
const Root := &"thigh_root"
const Mid := &"mid_thigh"
const First := Inventory.THIGH_START
const Second := First + 1

func give(p, item, hand := Left) -> void:
	check(p.inventory.receive(item, hand, p.held_height(hand), p.held_height(hand)), "thigh: hand fixture")
	check(p.inventory.item_at(hand) == item, "thigh: fixture must reach the requested hand without merging")

func fitted(p, ratio: float) -> bool:
	var piece = p.body.binding_at(Root)
	return piece and is_equal_approx(piece.remaining_ratio(Method.STRUGGLE),ratio) and is_equal_approx(piece.remaining_ratio(Method.SLIP),ratio)

func reload_stage() -> bool:
	var data := State.capture(current_scene)
	var bad := data.duplicate(true)
	bad.items.thighs.fill(maxi(bad.items.thighs[0], bad.items.thighs[1]))
	check(not Slots._can_restore(bad),"thigh: duplicate item rejected")
	if not Slots._can_restore(data) or not Slots.load_run(self,bytes_to_var(var_to_bytes(data))):
		check(false,"thigh: valid save rejected")
		return false
	await scene_changed
	await refresh()
	return true

func check_stack_controls(p, bar) -> void:
	var bag: Inventory = p.inventory
	var mana = p.mana
	var papers := [Loot.document(0), Loot.document(1), Loot.document(0)]
	give(p, papers[0])
	check(p.move_thigh(Left, First), "thigh: store first document")
	bag.select(Right)
	give(p, papers[1], Right)
	check(bag.receive(papers[2], Right, p.held_height(Right), p.held_height(Right)), "thigh: collect a stack in hand")
	await refresh()
	tap(bar.buttons[First])
	await refresh()
	check(not bag.item_at(Right) and bag.thighs[0] == papers[0] and papers[0].documents() == papers, "thigh: tap merges the selected hand into storage, preserving order")
	check(bar.counts[First].visible and bar.counts[First].text == "3" and bag.thigh_count() == 1, "thigh: update quantity without taking a second slot")
	if bag.thighs[0] != papers[0]: return
	var more = Loot.document(1)
	give(p, more, Right)
	await refresh()
	var hand: Vector2 = bar.buttons[Right].get_global_rect().get_center()
	var leg: Vector2 = bar.buttons[First].get_global_rect().get_center()
	await swipe(hand, leg)
	check(not bag.item_at(Right) and papers[0].quantity == 4, "thigh: drag onto occupied storage")
	var last = Loot.document(0)
	give(p, last, Right)
	await refresh()
	await swipe(leg, hand)
	check(not bag.thighs[0] and bag.item_at(Right) == last and last.quantity == 5, "thigh: reverse drag merges into hand")
	check(p.move_thigh(Right, First) and p.mana == mana, "thigh: merges do not spend pocket mana")
	var tape = Loot.recording(&"sense", 1)
	give(p, tape, Right)
	check(p.move_thigh(Right, Second), "thigh: store recording")
	for i in tape.RECORDING_LIMIT - 1:
		give(p, Loot.recording(&"sense", 1), Right)
		bar.buttons[Second].pressed.emit()
	var extra = Loot.recording(&"sense", 1)
	give(p, extra, Right)
	bar.buttons[Second].pressed.emit()
	check(bag.thighs[1] == tape and tape.quantity == tape.RECORDING_LIMIT and bag.item_at(Right) == extra and not bag.item_at(Left), "thigh: full stack must not withdraw to the other hand")
	bag.remove_at(Right)

func check_transformed_hands(p) -> bool:
	var wraps = p.body.Binding.TAPE_HANDS
	p.body.equip_binding(wraps[0])
	check(p.inventory.hand_capacity == 1 and not p.can_move_thigh(First, Right), "thigh: separate tape disables the right slot")
	current_scene.miracle.transform_now(true)
	check(p.move_thigh(First, Right), "thigh: transformation frees the right hand for the garter")
	var inactive := State.capture(current_scene)
	inactive.actor.values.miracle_time = 0.0
	check(not Slots._can_restore(inactive), "thigh: right hand under tape still invalid outside transformation")
	if not await reload_stage(): return false
	p = current_scene.player
	var papers = p.inventory.item_at(Right)
	check(p.miracle_time > 0 and p.inventory.hand_capacity == 2 and papers and papers.documents().size() == 5 and not p.inventory.thighs[0], "thigh: reload right-hand documents during transformation")
	current_scene.miracle.finish()
	check(p.inventory.hand_capacity == 1 and not p.inventory.item_at(Right) and p.inventory.item_at(Left) == papers and Slots._can_restore(State.capture(current_scene)), "thigh: tape restores the shared grip without losing documents")
	for wrap in wraps: p.body.remove_binding(wrap)
	p.inventory.remove_at(Left)
	return true

func run() -> void:
	seed(174)
	var stage = load(Slots.DEBUG_MAP).instantiate()
	var p = stage.get_node("Player")
	p.build.points = Vector3i(4,3,5)
	root.add_child(stage)
	current_scene = stage
	await refresh()
	var hud = stage.get_node("Overlay/Location")
	var bar = hud.get_node("InventoryBar")
	var b = p.body
	var bag = p.inventory
	var ring = Loot.garter()
	var legacy := State.capture(stage)
	legacy.items.erase("thighs")
	legacy.items.erase("garter")
	check(Slots._can_restore(legacy), "thigh: legacy inventory")
	check(Guide.entries(Guide.Page.BINDINGS).any(func(page): return page.variants[0].kind == b.Binding.Kind.GARTER), "garter: guide entry")
	check(ring.rarity == ring.Rarity.UNCOMMON and not ring.usable(),"garter: uncommon wearable")
	check(not bar.buttons[First].visible,"thigh: hidden without support")
	give(p,ring)
	bag.select(Left)
	await refresh()
	check(bar.equip.visible and not bar.equip.disabled, "garter: equip action")
	var count = b.restraint_total()
	b.set_sensitivity(Root,5)
	bar.equip.pressed.emit()
	await refresh()
	check(b.wears_garter() and bag.garter == ring and not bag.item_at(Left),"garter: equip exact item")
	check(b.restraint_total() == count + 1 and b.trait_of("leg_bound") == 0 and not b.active_gear.has(b.binding_at(Root)), "garter: count without penalties")
	check(bar.buttons[First].visible and bar.buttons[Second].visible,"thigh: two buttons")
	var portrait = hud.console.portrait
	portrait.show_equipment(b)
	check(portrait.garter.texture != null and not (int(portrait.leg_material.get_shader_parameter("worn_slots")) & 1),"garter: independent portrait layer")
	await check_stack_controls(p, bar)
	if errors or not await reload_stage():
		quit(1)
		return
	bag = current_scene.player.inventory
	check(bag.thighs[0].documents().size() == 5 and bag.thighs[0].mixed_stack() and bag.thighs[1].stack_items().size() == 3, "thigh: merged stacks survive save/load")
	if not await check_transformed_hands(current_scene.player):
		quit(1)
		return
	p = current_scene.player
	b = p.body
	bag = p.inventory
	bar = current_scene.get_node("Overlay/Location/InventoryBar")
	bag.empty_thighs()
	bag.select(Left)
	var key = Loot.restraint_key()
	give(p,key)
	await refresh()
	var mana = p.mana
	check(not p.can_move_thigh(0, First) and not p.can_move_thigh(3, First) and not p.can_move_thigh(4, First), "thigh: only hands")
	check(p.thigh_move_block(0, First) == "请用手部栏存取", "thigh: non-hand hint")
	check(p.thigh_move_block(Left, First).is_empty(), "thigh: valid drag has no block")
	await swipe(bar.buttons[Left].get_global_rect().get_center(),bar.buttons[First].get_global_rect().get_center())
	check(bag.thighs[0] == key and not bag.item_at(Left) and p.mana == mana,"thigh: touch drag free")
	if bag.thighs[0] != key:
		print("LAYOUT ",bar.get_global_rect(),bar.buttons[Left].get_global_rect(),bar.buttons[First].get_global_rect(),bar.buttons[Second].get_global_rect())
		quit(1)
		return
	give(p,Loot.master_key(),Right)
	check(p.thigh_move_block(Right, First) == "收纳格已占用", "thigh: occupied storage hint")
	check(p.thigh_move_block(First, Right) == "手里已有道具", "thigh: occupied hand hint")
	bag.select(Right)
	bar.buttons[Second].pressed.emit()
	check(bag.thighs[1] != null and not bag.item_at(Right),"thigh: right hand")
	check(b.binding_at(Root).storage_gains.is_empty(),"garter: no tightening")
	b.equip_binding(&"palm")
	check(not p.take_from_thigh(First) and bag.thighs[0] == key,"thigh: inaccessible hands")
	check(not p.can_move_pocket(First,Left) and not p.escape.telekinesis.offer(First,key,Left).reason.is_empty(),"thigh: magic cannot bypass")
	b.remove_binding(&"palm")
	bag.select(Right)
	bar.buttons[First].pressed.emit()
	check(bag.item_at(Right) == key and not bag.thighs[0],"thigh: one click to free hand")
	check(p.move_thigh(Right,First),"thigh: return key")
	if not await reload_stage():
		quit(1)
		return
	p = current_scene.player
	b = p.body
	bag = p.inventory
	check(b.wears_garter() and bag.garter.is_garter and bag.thigh_count()==2,"garter: restored")
	var expected := [bag.garter,bag.thighs[0],bag.thighs[1]]
	var previous = b.inspection_snapshot()
	portrait = current_scene.get_node("Overlay/Location").console.portrait
	b.equip_binding(Root)
	portrait.show_equipment(b)
	check(not portrait.garter.texture,"garter: remove portrait on replacement")
	b.restore_missing(previous)
	bag.select(Left)
	check(not b.wears_garter() and b.is_worn(Root) and not bag.garter and bag.thigh_count()==0, "garter: displaced by a real binding")
	for obj in expected:
		check(current_scene.get_node("GroundItems").get_children().filter(func(node): return node.item == obj and node.settled and node.global_position.distance_to(p.global_position) <= 24.0).size()==1,"garter: drop exactly once")
	give(p,Loot.restraint_key())
	check(p.move_thigh(Left,First) and fitted(p,1.2),"thigh: one item")
	give(p,Loot.master_key())
	check(p.move_thigh(Left,Second) and fitted(p,1.4),"thigh: two items")
	if not await reload_stage():
		quit(1)
		return
	p = current_scene.player
	b = p.body
	bag = p.inventory
	check(fitted(p,1.4) and bag.thigh_count()==2,"thigh: no double gain on load")
	check(p.take_from_thigh(Second) and fitted(p,1.2),"thigh: undo second gain")
	check(p.take_from_thigh(First) and fitted(p,1.0),"thigh: undo first gain")
	b.binding_at(Root).set_fit(1.9)
	check(p.move_thigh(Left,First) and fitted(p,2.0) and p.take_from_thigh(First) and fitted(p,1.9),"thigh: reversible cap")
	b.equip_binding(Mid)
	b.remove_binding(Root)
	check(p.move_thigh(Left,First) and b.binding_at(Mid).remaining_ratio(Method.STRUGGLE)==1.0,"thigh: middle opens slots without tightening")
	b.equip_binding(Root)
	check(fitted(p,1.2),"thigh: new root inherits current load")
	b.remove_binding(Root)
	check(bag.thigh_count()==1,"thigh: other support retains items")
	var last = bag.thighs[0]
	b.remove_binding(Mid)
	check(bag.thigh_count()==0 and current_scene.pickups.any(func(node):return node.item==last),"thigh: drop on last removal")
	b.equip_binding(&"above_knee")
	give(p,Loot.garter())
	# The right hand still holds a restraint key after reloading and emptying both slots.
	check(p.equip_garter(),"thigh: other thigh sites do not block equipping")
	give(p,Loot.master_key())
	check(p.move_thigh(Left,First),"thigh: supply before removal")
	var old_ring = bag.garter
	var remembered = b.inspection_snapshot()
	check(p.escape.can_untie(Root) and b.take_off(Root),"garter: removable by hand")
	b.restore_missing(remembered)
	check(not b.wears_garter() and not bag.garter and bag.thigh_count()==0 and current_scene.pickups.any(func(node):return node.item==old_ring),"garter: no duplication at inspection")
	give(p,Loot.master_key())
	check(p.move_thigh(Left,First),"thigh: above knee only")
	b.equip_binding(b.Binding.SUIT_FRONT)
	check(not b.thigh_storage_site() and not p.take_from_thigh(First) and bag.thigh_count()==1,"thigh: inaccessible under suit")
	b.remove_binding(b.Binding.SUIT_FRONT)
	check(p.take_from_thigh(First),"thigh: reachable again")
	b.equip_binding(Root)
	check(p.move_thigh(Left,First),"thigh: before confiscation")
	var seized = bag.confiscate(false)
	check(bag.thigh_count()==0 and seized.size()>=1 and fitted(p,1.0),"thigh: confiscation unwinds bonus")
	unload_current_scene()
	await create_timer(0.5).timeout
	print("THIGH ",checks," checks ",errors," errors")
	quit(int(errors>0))
