extends "res://tools/verify_patrol_loot.gd"

const Actions := preload("res://factory/field_actions.gd")
const Binding := Actions.Binding
const Patrol := Actions.Patrol

var box: Patrol
var drone: Patrol

func clear_gear() -> void:
	var body = stage.player.body
	for slot in body.inspection_locks():
		body.remove_binding(slot)
	check(body.inspection_locks().is_empty(),"field: gear cleared")

func check_field_items() -> void:
	var actor = stage.player
	var inv = actor.inventory
	var hand = actor.Inventory.Slot.RIGHT_HAND
	var key = stage.Loot.restraint_key()
	var spare = stage.Loot.restraint_key()
	var pocket = stage.Loot.master_key()
	inv._merge_stack(key,spare)
	inv._contents[hand] = key
	inv.pockets[0] = pocket
	box.global_position = actor.global_position + Vector2(10,0)
	var done := {}
	var result := Actions.perform(encounter,box,40,1,done,"tool")
	check(result.get("cost") == 1 and box.cargo.has(key) and key.quantity == 1,"field: single confiscation")
	check(inv._contents[hand] == spare and spare.quantity == 1,"field: remainder preserved")
	check(Actions.perform(encounter,box,40,1,done,"tool").is_empty() and inv._contents[hand] == spare,"field: one per visit")
	box.global_position += Vector2(100,0)
	check(Actions.perform(encounter,box,40,1,{},"tool").is_empty() and inv._contents[hand] == spare,"field: distant inventory")
	box.global_position = actor.global_position + Vector2(10,0)
	inv._contents[hand] = null
	var far = place(spare,box.global_position + Vector2(50,0))
	check(Actions.perform(encounter,box,40,1,{},"rest").is_empty() and far.item == spare,"field: distant drop")
	var close = place(stage.Loot.document(0),box.global_position)
	var document = close.item
	check(Actions.perform(encounter,box,40,1,{},"rest").get("cost") == 1 and not close.item and box.cargo.has(document),"field: nearby drop")
	check(inv.pockets[0] == pocket and pocket not in box.cargo,"field: pockets excluded")
	var knife = actor.make_magic_knife()
	actor.magic_knives.append(knife)
	inv._contents[hand] = knife
	check(Actions.perform(encounter,box,40,1,{},"tool").get("cost") == 1 and knife not in actor.magic_knives and knife not in box.cargo,"field: conjured knife dispelled")
	var garter_item = stage.Loot.document(1)
	inv.thighs[1] = garter_item
	check(not inv.confiscate_one(false) and inv.thighs[1] == garter_item,"field: concealed thigh storage excluded")
	actor.body.wear_garter()
	check(Actions.perform(encounter,box,40,1,{},"rest").get("cost") == 1 and not inv.thighs[1] and box.cargo.has(garter_item),"field: accessible thigh storage")
	clear_gear()

func check_maintenance() -> void:
	var body = stage.player.body
	body.primary_family = Binding.Family.LEATHER
	body.equip_binding(&"wrist",Binding.Kind.BELT,false,false,false,false,0.8)
	var item = body.binding_at(&"wrist")
	var done := {}
	var result := Actions.perform(encounter,box,70,1,done,"tool")
	check(result.get("cost") == 1 and item.has_lock and "手腕" in result.label,"field: restore lock and name site")
	item.durability = item.worn_fit.x - 0.000001
	item.slip_durability = item.worn_fit.y - 0.000001
	check(not body.retighten_site(&"wrist"),"field: fitting roundoff is not escape damage")
	item.durability -= 1
	item.slip_durability -= 1
	result = Actions.perform(encounter,drone,40,1,done,"struggle:wrist")
	check(result.get("cost") == 1 and "手腕" in result.label and item.durability == item.worn_fit.x and item.slip_durability == item.worn_fit.y,"field: both original tracks")
	item.durability -= 1
	check(Actions.perform(encounter,box,70,1,done,"struggle:wrist").is_empty() and item.durability < item.worn_fit.x,"field: lock and tension once")
	result = Actions.perform(encounter,box,70,3,done,"rest")
	check(result.get("cost") == 3 and "手腕" in result.label and body.binding_at(&"wrist") == item and item.level == 3 and item.has_lock and item.durability < item.worn_fit.x,"field: preserve wear on upgrade")
	check(not body.upgrade_site(&"wrist",2) and item.level == 3,"field: no downgrade")
	result = Actions.perform(encounter,box,90,5,done,"rest")
	check(result.get("cost") == 5 and body.binding_at(&"wrist") == item and body.is_worn(&"armbinder"),"field: compatible sleeve leaves wrist intact")
	check(not body.retighten_site(&"wrist") and not body.upgrade_site(&"wrist",4),"field: inner layer protected")
	clear_gear()
	body.equip_binding(&"vagina_outer",Binding.Kind.CROTCH_BELT,false,false,false,false,0.75)
	body.equip_binding(&"nipples",Binding.Kind.BELT,false,false,false,false,1.35)
	var belt = body.binding_at(&"vagina_outer")
	var chest = body.binding_at(&"nipples")
	body.active_gear[belt].spent = 1.0
	belt.durability -= 2
	chest.receive_escape_damage(-3,Binding.Method.STRUGGLE,true)
	var tighter: float = chest.durability
	chest.slip_durability = chest.worn_fit.y - 2
	check(body.retighten_tension() == 2 and body.retighten_tension() == 0,"field: each loose piece counted once even with shared slots")
	check(belt.durability == belt.worn_fit.x and body.active_gear[belt].spent == 1.0,"field: preserve tension timing and partial fit")
	check(chest.durability == tighter and chest.slip_durability == chest.worn_fit.y,"field: restore loose track without lowering a tighter track")
	clear_gear()
	body.equip_binding(&"nipples",Binding.Kind.VIBRATION_RING)
	var motor = body.binding_at(&"nipples").motor
	motor.switch_mode(motor.Mode.LOW)
	done.clear()
	result = Actions.perform(encounter,drone,40,1,done,"rest")
	motor.end_combat()
	check(result.get("cost") == 1 and motor.drive_tier == motor.Mode.MEDIUM,"field: real motor setting survives combat reset")
	Actions.perform(encounter,drone,40,1,done,"rest")
	check(motor.drive_tier == motor.Mode.MEDIUM,"field: single motor step")
	clear_gear()

func check_choices() -> void:
	var body = stage.player.body
	drone.stock = 0
	check(Actions.perform(encounter,drone,40,5,{},"spell").is_empty(),"field: empty drone stock")
	drone.stock = 1
	check(Actions.perform(encounter,drone,40,1,{},"spell").is_empty(),"field: no overdraft")
	for behavior in ["travel","tool","spell"]:
		var result := Actions.perform(encounter,drone,40,2,{},behavior)
		check(result.get("cost") == 2 and result.get("consumes_stock") == true and drone.stock == 1,"field: stock owned by encounter")
		check(Actions._targets(behavior).any(body.is_worn),"field: " + behavior)
		clear_gear()
	var done := {}
	Actions.perform(encounter,drone,40,2,done,"spell")
	body.remove_binding(&"mouth")
	Actions.perform(encounter,drone,40,2,done,"spell")
	check(not body.is_worn(&"mouth"),"field: no repeated action after intervening release")
	clear_gear()

func check_full() -> void:
	var body = stage.player.body
	for slot in [&"above_knee",&"below_knee",&"sole",&"above_elbow",&"below_elbow",&"wrist"]:
		body.equip_binding(slot,body.default_kind(slot),false,true,false,true,1.25)
	check(body.trait_of("arm_bound") == 3 and body.trait_of("leg_bound") == 3,"field: full restraint projection")
	var calf = body.binding_at(&"below_knee")
	calf.durability -= 1
	var done := {}
	var result := Actions.perform(encounter,box,100,12,done,"travel")
	check(result.get("cost") == 1 and calf.durability == calf.worn_fit.x,"field: maintain before adding layers")
	result = Actions.perform(encounter,box,100,11,done,"travel")
	check(result.get("cost") == 5 and body.is_worn(&"armbinder"),"field: outer layer budget")
	Actions.perform(encounter,box,100,6,done,"travel")
	check(not body.is_worn(Binding.SUIT_FRONT) and body.binding_at(&"below_knee") == calf,"field: no second wrap")
	check(Actions.perform(encounter,box,100,4,done,"travel").is_empty(),"field: stop when no useful action remains")
	check(done.keys().all(func(key):return key is String and done[key] is bool),"field: serializable visit keys")
	clear_gear()

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	encounter.rng.seed = 1809
	for unit in encounter.units:
		if unit.kind == Patrol.Kind.DRONE: drone = unit
		if unit.kind == Patrol.Kind.BOX and not unit.iron: box = unit
	clear_gear()
	check_field_items()
	check_maintenance()
	check_choices()
	check_full()
	unload_current_scene()
	await create_timer(0.5).timeout
	print("FIELD_ACTIONS ",checks," checks ",failures," failures")
	quit(int(failures > 0))
