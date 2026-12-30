extends "res://tools/verify_uncommon.gd"

const Bag := preload("res://player/inventory.gd")
const Feet := Bag.Slot.FEET
const Hand := Bag.Slot.LEFT_HAND
const Pocket := Feet + 1

func run() -> void:
	var prefix := "user://foot_slot_%d_" % OS.get_process_id()
	Build.storage_path = prefix + "talents.cfg"
	Progress.storage_path = prefix + "progress.cfg"
	var stage = load(Slots.DEBUG_MAP).instantiate()
	var p = stage.get_node("Player")
	p.build.skills.clear()
	p.build.skills[&"toes"] = 3
	p.build.points = Vector3i(2,5,5)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var body = p.body
	var bag = p.inventory
	var drops = stage.get_node("GroundItems")
	var control = p.escape.telekinesis
	bag.confiscate()
	p.apply_fitted_posture(p.Posture.SITTING,p.position)
	body.equip_binding(&"ankle")
	var keys := [Loot.restraint_key(), Loot.restraint_key(), Loot.restraint_key()]
	for key in keys: check(bag.receive(key,Feet,1,1), "ankle permits stacking")
	check(bag.can_use_slot(Feet) and keys[0].quantity == 3, "ankle alone keeps use")
	body.equip_binding(&"sole")
	check(bag.item_at(Feet) == keys[0] and keys[0].quantity == 1, "sole keeps the first item")
	var overflow = drops.get_child(-1)
	check(overflow.settled and overflow.item.stack_items() == keys.slice(1), "overflow settles together at feet")
	check(not bag.can_receive(Feet, Loot.restraint_key()) and bag.stack_slot(Loot.restraint_key()) < 0, "no automatic foot stacking")
	check(bag.receive(Loot.restraint_key(), Hand, 1, 1) and not p.transfer_item(Hand, Feet), "hand cannot merge into foot")
	bag.remove_at(Hand)
	bag.remove_at(Feet)
	var rare = Loot.master_key()
	check(not bag.receive(rare,Feet,1,1), "no rare consumable")
	check(bag.receive(rare,Hand,1,1), "rare in hand")
	var mana = p.mana
	check(not control.use(Hand,rare,Feet) and not p.transfer_item(Hand,Feet), "no rare transfer")
	check(p.mana == mana and bag.item_at(Hand) == rare, "rejected transfer preserves item and mana")
	check(p.move_pocket(Hand,Pocket), "store rare in pocket")
	mana = p.mana
	check(not p.move_pocket(Pocket,Feet) and p.mana == mana, "reject rare pocket withdrawal before payment")
	var ordinary = Loot.tool(1)
	check(bag.receive(ordinary,Feet,1,1), "ordinary foot item before exchange")
	check(not p.move_pocket(Feet,Pocket) and not p.move_pocket(Pocket,Feet), "reject exchanging rare consumable into limited feet from either side")
	check(p.mana == mana and bag.item_at(Feet)==ordinary and bag.pockets[0]==rare, "failed foot exchange is atomic")
	bag.remove_at(Feet)
	check(p.move_pocket(Pocket,Hand), "withdraw to hand")
	var tape = Loot.recording(&"toes",3)
	check(bag.receive(tape,Feet,1,1), "rare recording is not consumed")
	check(not p.transfer_item(Feet, Hand), "reverse swap cannot place rare consumable")
	bag.remove_at(Feet)
	bag.remove_at(Hand)
	body.equip_binding(&"wrist")
	var tool = Loot.tool(1)
	check(bag.receive(tool,Feet,1,1), "sole allows ordinary tool")
	bag.select(Feet)
	check(body.toe_rank == 3 and p.escape.tool_at(&"wrist", Feet) == tool, "sole leaves toe tools available")
	check(p.escape.toe_assists(&"wrist"), "free toes assist the wrist with sole bound")
	check(not p.escape.tool_at(&"ankle", Feet) and not p.escape.toe_assists(&"ankle"), "toe talent still targets hands only")
	check(not control.use(Feet,tool,&"wrist") and tool.uses_spent == 0, "cannot use held tool by magic")
	check(p.escape.start(&"wrist", tool.use_method, Feet), "start tool with sole bound")
	body.equip_binding(&"toes")
	p.escape.advance(10.0)
	check(not p.escape.target and tool.uses_spent == 0, "binding toes cancels without tool wear")
	body._remove_binding(&"toes")
	var wrist = body.binding_at(&"wrist")
	var before = wrist.max_durability
	check(p.escape.start(&"wrist", tool.use_method, Feet), "restart with toes free")
	p.escape.advance(10.0)
	check(tool.uses_spent == 1 and wrist.max_durability < before, "cut succeeds and spends one use")
	var site = stage.crevices[0]
	site.item = null
	site.global_position = p.global_position + Vector2(12,0)
	site.height = Loot.Item.Height.LOW
	site.global_rotation = 0
	p.marker.global_rotation = PI / 2
	check(site.pickup_slot(p) == Feet and site.take(p) and site.item == tool, "free toes install from sole at a wall")
	site.item = null
	check(bag.receive(tool,Feet,1,1), "carry tool again")
	body.equip_binding(&"toes")
	check(not p.escape.tool_at(&"wrist", Feet) and not p.escape.toe_assists(&"wrist"), "bound toes block tools and assistance")
	check(not site.take(p) and not control.use(Feet,tool,site) and bag.item_at(Feet) == tool, "bound toes block both installation paths")
	body._remove_binding(&"sole")
	check(not bag.can_install(Feet) and not bag.can_use_slot(Feet) and not p.escape.tool_at(&"wrist", Feet), "bound toes alone only carry")
	body._remove_binding(&"toes")
	check(p.escape.tool_at(&"wrist",Feet) == tool, "free feet restore talent use")
	body.equip_binding(&"sole")
	check(control.use(Feet,tool,site) and site.item == tool, "sole permits wall installation by magic")
	body._remove_binding(&"sole")
	check(bag.receive(rare,Feet,1,1), "ankle allows rare consumable")
	body.equip_binding(&"toes")
	check(not bag.feet_occupied() and drops.get_child(-1).item == rare and drops.get_child(-1).settled, "rare item drops at feet")
	var remote := Loot.Remote.new(true)
	check(bag.receive(remote,Feet,1,1) and not stage._remote_target(), "rare reusable can be held but not activated")
	body._remove_binding(&"toes")
	check(stage._remote_target() == remote, "remote usable again")
	body.equip_binding(&"footwear",body.Binding.Kind.HIGH_HEELS)
	check(not bag.slot_enabled(Feet) and not bag.feet_occupied() and not p.escape.toe_assists(&"wrist"), "heels disable foot inventory and toe assistance")
	body._remove_binding(&"footwear")
	body.equip_binding(body.Binding.SUIT_FRONT,body.Binding.Kind.LATEX_SUIT_II)
	check(body.sealed_suit and not bag.slot_enabled(Feet), "sealed feet disable foot inventory")
	await unload_fixture()
	await verify_reload()
	print("FOOT SLOT ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))

func verify_reload() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var bag = p.inventory
	for i in 3:
		check(bag.receive(Loot.restraint_key(),Feet,1,1), "prepare held stack for save")
	p.body.equip_binding(&"sole")
	p.body.equip_binding(&"wrist", -1, false, true)
	p.apply_fitted_posture(p.Posture.SITTING, p.position)
	check(p.body.toe_rank == 0 and not p.escape.tool_at(&"wrist", Feet), "no talent cannot use a foot key")
	var data := State.capture(current_scene)
	if not Slots.load_run(self, bytes_to_var(var_to_bytes(data))):
		check(false, "load restricted foot slot")
		return
	await scene_changed
	await physics_frame
	bag = current_scene.player.inventory
	check(not has_meta(&"load_error") and bag.can_install(Feet) and not bag.can_use_slot(Feet), "sole-only permissions survive reload")
	check(bag.item_at(Feet).quantity == 1, "one held item on reload")
	var count := 0
	for drop in current_scene.get_node("GroundItems").get_children():
		if drop.item and drop.item.key_for == &"restraint": count += drop.item.quantity
	check(count == 2, "reload preserves overflow exactly once")
	await unload_fixture()
