extends "res://tools/verify_pickups.gd"

const Catalog := preload("res://items/catalog.gd")
const Magnet := preload("res://factory/magnet_hook.gd")
const Hook := preload("res://pixel_top/thin_hook.gd")
const Build := preload("res://player/talent_build.gd")
const Inventory := preload("res://player/inventory.gd")
const HAND := Inventory.Slot.LEFT_HAND
const FEET := Inventory.Slot.FEET
const Sleeve := &"armbinder"

func run() -> void:
	var prefix := "user://magnet_hook_%d_" % OS.get_process_id()
	Build.storage_path = prefix+"talents.cfg"
	Build.Progress.storage_path = prefix+"progress.cfg"
	seed(8315)
	change_scene_to_file(State.Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var stage = current_scene
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	var p = stage.player
	var plates = stage.magnet_plates
	var initial: int = p.hook_sources.size()
	check(plates.wall_count>0 and plates.anchors.size()>plates.wall_count,"metal walls and cabinets")
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	for i in 4: p.inventory.remove_at(i)
	check_foot_install(stage,initial)
	var hook_item := Catalog.make(&"magnet_hook")
	check(hook_item.rarity == Catalog.Item.Rarity.RARE and p.inventory.receive(hook_item,HAND,1),"rare magnet received")
	p.inventory.select(HAND)
	var mounted := false
	var cabinet := false
	for idx in range(plates.wall_count,plates.anchors.size()):
		var site: Array = plates.anchors[idx]
		p.marker.global_rotation = Vector2.DOWN.angle_to(site[1])
		p.apply_fitted_posture(p.Posture.STANDING,site[0]+site[1]*13)
		if not Magnet._spot(stage,HAND).is_empty():
			cabinet=true
			break
	check(cabinet,"cabinet side reachable")
	for idx in plates.wall_count:
		var site: Array = plates.anchors[idx]
		p.marker.global_rotation = Vector2.DOWN.angle_to(site[1])
		p.apply_fitted_posture(p.Posture.CROUCHING,site[0]+site[1]*13)
		var point := Magnet._spot(stage,HAND)
		if point.is_empty() or point[1] != Hook.Height.MEDIUM: continue
		p.apply_fitted_posture(p.Posture.CROUCHING,site[0]+site[1]*(p.Footprint.CONTACT_REACH+1.0))
		check(not stage.deployments.use(HAND) and p.inventory.item_at(HAND)==hook_item,"out of hand contact keeps item")
		p.apply_fitted_posture(p.Posture.CROUCHING,site[0]+site[1]*13)
		stage._use_remote()
		mounted=p.hook_sources.size()==initial+1
		break
	check(mounted and p.inventory.item_at(HAND)==null,"place from use action")
	if mounted: await exercise(stage,initial)
	unload_current_scene()
	await process_frame
	await create_timer(0.35).timeout
	print("MAGNET ",checks," checks ",errors," errors")
	quit(int(errors>0))

func check_foot_install(stage,initial: int) -> void:
	var p = stage.player
	var bag = p.inventory
	var item := Catalog.make(&"magnet_hook")
	var previous_rank: int = p.body.toe_rank
	p.body.toe_rank = 0
	var placements := []
	p.foot_item_placed.connect(func(placed): placements.append(placed))
	p.body.equip_binding(Sleeve,State.Binding.Kind.ARMBINDER)
	var site: Array = stage.magnet_plates.anchors[0]
	var facing := Vector2.DOWN.angle_to(site[1])
	var at: Vector2 = site[0]+site[1]*13
	p.apply_fitted_posture(p.Posture.SITTING,at)
	p.marker.global_rotation = facing
	check(bag.hand_capacity == 0 and bag.receive(item,FEET,Hook.Height.LOW),"magnet: hold with feet while hands disabled")
	bag.select(FEET)
	p.marker.global_rotation = facing+PI
	check(not stage.deployments.use(FEET) and bag.item_at(FEET)==item,"magnet: sitting feet cannot reach behind")
	p.marker.global_rotation = facing
	var mask: int = site[2]
	site[2] = Hook.Height.MEDIUM | Hook.Height.HIGH
	p.apply_fitted_posture(p.Posture.SUPINE,at)
	p.marker.global_rotation = facing+PI
	check(Magnet._spot(stage,FEET).is_empty() and not stage.deployments.use(FEET) and bag.item_at(FEET)==item,"magnet: no medium mount even with raised feet")
	site[2] = mask
	var low := Magnet._spot(stage,FEET)
	check(not low.is_empty() and low[1]==Hook.Height.LOW,"magnet: supine feet reach low behind")
	p.apply_fitted_posture(p.Posture.STANDING,at)
	p.marker.global_rotation = facing
	check(not stage.deployments.use(FEET) and bag.item_at(FEET)==item,"magnet: standing feet cannot reach the wall")
	p.apply_fitted_posture(p.Posture.SITTING,at)
	p.marker.global_rotation = facing
	p.body.equip_binding(&"toes")
	check(p.body.is_worn(&"toes") and not stage.deployments.use(FEET) and bag.item_at(FEET)==item,"magnet: bound toes block mounting")
	check(placements.is_empty() and p.hook_sources.size()==initial,"magnet: failed attempts play no placement")
	p.body.remove_binding(&"toes")
	stage._use_remote()
	check(not bag.item_at(FEET) and p.hook_sources.size()==initial+1 and p.hook_sources.back().mount_height==Hook.Height.LOW,"magnet: mount low without hands or toe skill")
	check(placements==[item],"magnet: regular foot placement plays once")
	Magnet.clear(stage)
	p.body.equip_binding(&"sole")
	check(p.body.is_worn(&"sole") and bag.receive(item,FEET,Hook.Height.LOW) and stage.deployments.use(FEET),"magnet: sole restraint allows placement without skill")
	Magnet.clear(stage)
	p.body.remove_binding(&"sole")
	p.body.remove_binding(Sleeve)
	p.body.toe_rank = previous_rank

func exercise(stage,initial: int) -> void:
	var p = stage.player
	var hook: Hook = p.hook_sources.back()
	check(hook.quality==Hook.MAGNETIC and hook.remaining==2 and hook in stage._nearby().scenery,"hook indexed")
	check(Magnet._spot(stage,HAND).is_empty(),"reject overlaps")
	check(not Magnet.valid(stage,[[-1,1,1]]) and not Magnet.valid(stage,[[0,8,2]]) and not Magnet.valid(stage,[[0,1,3]]),"malformed anchors")
	check(not Magnet.valid(stage,[[0,1.0,2]]) and not Magnet.valid(stage,[[0,1,2.0]]),"reject non-integral types")
	check(not hook.spend(p,0.0) and not hook.spend(p,20.0,true) and hook.remaining==2,"no wear on failure or falls")
	hook.spend(p,0.3)
	check(hook.remaining==1,"one effective assist")
	var saved := State.capture(stage)
	check(saved.world.hooks.size()==initial and saved.world.magnets==Magnet.capture(stage),"stored separately")
	if not State.Slots.load_run(self,bytes_to_var(var_to_bytes(saved))):
		check(false,"restore valid magnet run")
		return
	await scene_changed
	await physics_frame
	stage=current_scene
	p=stage.player
	if p.hook_sources.size()!=initial+1:
		check(false,"round trip hook count")
		return
	hook=p.hook_sources.back()
	check(hook.remaining==1 and hook in stage._nearby().scenery,"one use persists")
	var site := Magnet.capture(stage)
	hook.spend(p,0.3)
	check(p.hook_sources.size()==initial and hook not in stage._nearby().scenery,"two assists remove magnet")
	site[0][2]=2
	Magnet.restore(stage,site)
	hook=p.hook_sources.back()
	p.marker.global_rotation=Vector2.DOWN.angle_to(-hook.inward)
	p.apply_fitted_posture(p.Posture.CROUCHING,hook.global_position+hook.inward*13)
	p.body.equip_binding(Sleeve,State.Binding.Kind.ARMBINDER)
	check(hook.attach(p,Sleeve) and hook.remaining==2,"latching free")
	hook.release()
	check(hook.attach(p,Sleeve) and hook.remaining==2,"relatch free")
	if p.zipper_hook:
		p.posture=p.Posture.STANDING
		hook.posture_settled()
	check(p.hook_sources.size()==initial and not p.zipper_hook and not p.body.binding_at(Sleeve),"zipper consumes magnet")
	Magnet.restore(stage,site)
	stage.reset_after_custody()
	check(p.hook_sources.size()==initial and Magnet.capture(stage).is_empty(),"custody removes temporary hooks")
