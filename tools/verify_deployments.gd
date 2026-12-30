extends "res://tools/verify_touch.gd"

const Deployments := preload("res://factory/deployments.gd")
const Catalog := preload("res://items/catalog.gd")
const Build := preload("res://player/talent_build.gd")
const Patrol := preload("res://factory/patrol.gd")
const Left := Deployments.Inventory.Slot.LEFT_HAND
const Feet := Deployments.Inventory.Slot.FEET

func _give(actor,which: StringName,slot: int):
	var item := Catalog.make(which)
	actor.inventory.select(slot)
	var height: int = actor.held_height(slot)
	check(actor.inventory.receive(item,slot,height,height),"deployment: supply "+which)
	return item

func run():
	var prefix := "user://deployment_%d_" % OS.get_process_id()
	Build.storage_path = prefix+"talent.cfg"
	Build.Progress.storage_path = prefix+"progress.cfg"
	seed(31416)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	await inspect()
	unload_current_scene()
	await create_timer(.25).timeout
	print("DEPLOYMENTS ",checks," checks ",errors," errors")
	quit(int(errors>0))

func inspect():
	var stage = current_scene
	var actor = stage.player
	for slot in actor.body._worn.keys(): actor.body._remove_binding(slot)
	actor.inventory.confiscate()
	actor.invisible_left = 90.0
	var base := stage.stools.size() as int
	var place_at: Vector2 = stage.cell_bounds.get_center()
	actor.apply_fitted_posture(actor.Posture.STANDING,place_at)
	actor.marker.global_rotation = 0.0
	actor.force_update_transform()
	var item = _give(actor,Deployments.WEDGE,Left)
	stage._use_remote()
	check(stage.stools.size()==base and actor.inventory.item_at(Left)==item,"deployment: standing hand cannot place on floor")
	actor.apply_fitted_posture(actor.Posture.CROUCHING,place_at)
	stage._use_remote()
	check(stage.stools.size()==base+1 and not actor.inventory.item_at(Left),"deployment: hand placed one wedge")
	if stage.stools.size()<=base: return
	var wedge = stage.stools.back()
	var start: Vector2 = wedge.position
	check(stage.interaction_slot(wedge)==Left and wedge.collision_layer==1,"deployment: low and recoverable")
	check(stage.try_interact(wedge,&"interact") and not actor.seat and actor.inventory.item_at(Left)==item,"deployment: recover instead of sit")
	check(stage.stools.size()==base and not stage._nearby().scenery.has(wedge),"deployment: removal clears index")
	stage._use_remote()
	wedge = stage.stools.back()
	actor.perform_motion(Vector2.UP * 2)
	check(wedge.position.y<start.y,"deployment: push in motion")
	actor.apply_fitted_posture(actor.Posture.STANDING,place_at + Vector2.DOWN*22)
	actor.force_update_transform()
	var mat = _give(actor,Deployments.MAT,Feet)
	var sink = stage.scenery.filter(func(prop): return prop is Deployments.Furnishing and prop.kind=="wash-sink").front()
	var dry: Vector2 = actor.position
	actor.apply_fitted_posture(actor.Posture.STANDING,sink.leverage_bounds().get_center())
	actor.force_update_transform()
	stage._use_remote()
	check(stage.deployments.placed.size()==1 and actor.inventory.item_at(Feet)==mat,"deployment: wet floor rejected without consuming mat")
	actor.apply_fitted_posture(actor.Posture.STANDING,dry)
	actor.force_update_transform()
	stage._use_remote()
	check(stage.deployments.placed.size()==2 and actor.inventory.item_at(Feet)==null,"deployment: use mat with feet")
	if stage.deployments.placed.size()!=2:return
	actor.body.equip_binding(&"wrist")
	var wrist = actor.body.binding_at(&"wrist")
	check(stage.surface_bonus(&"wrist",wrist).y==0,"deployment: wrist above mat")
	actor.apply_fitted_posture(actor.Posture.SUPINE,actor.position)
	check(stage.surface_bonus(&"wrist",wrist).y==2,"deployment: wrist touching mat")
	wrist.assist_hook = stage
	check(stage.surface_bonus(&"wrist",wrist).y==0,"deployment: hook supersedes mat")
	wrist.assist_hook = null
	var patch = stage.deployments.placed.find_key(mat)
	check(patch in stage._nearby().surfaces,"deployment: mat indexed")
	var copy: Vector2 = wedge.position
	var state := State.capture(stage)
	check(state.world.stools.size()==base and state.world.deployments.size()==2,"deployment: dynamic stool saved separately")
	var bad := state.duplicate(true)
	bad.world.deployments.append(bad.world.deployments[0])
	check(not State.Slots._can_restore(bad),"deployment: reject duplicate equipment")
	bad = state.duplicate(true)
	bad.world.deployments[0][1] = Vector2.INF
	check(not State.Slots._can_restore(bad),"deployment: reject invalid position")
	var old := state.duplicate(true)
	old.world.erase("deployments")
	old.world.erase("magnets")
	check(State.Slots._can_restore(old),"deployment: older saves optional fields")
	if not State.Slots.load_run(self,bytes_to_var(var_to_bytes(state))):
		check(false,"deployment: load")
		return
	await scene_changed
	await physics_frame
	stage = current_scene
	actor = stage.player
	check(stage.deployments.placed.size()==2 and stage.stools.size()==base+1,"deployment: restore both")
	wedge = stage.stools.back()
	check(wedge.position.is_equal_approx(copy),"deployment: preserve pushed position")
	check(stage.surface_bonus(&"wrist",actor.body.binding_at(&"wrist")).y==2,"deployment: restored mat")
	actor.body._remove_binding(&"wrist")
	actor.apply_fitted_posture(actor.Posture.STANDING,actor.position)
	patch = stage.deployments.placed.keys().filter(func(n): return n is Deployments.Mat).front()
	check(stage.try_interact(patch,&"interact") and not stage._nearby().surfaces.has(patch),"deployment: roll up mat")
	actor.apply_fitted_posture(actor.Posture.CROUCHING,actor.position)
	actor.force_update_transform()
	var second_item = _give(actor,Deployments.WEDGE,Left)
	stage._use_remote()
	var second = stage.stools.back()
	check(stage.stools.size()==base+2 and second!=wedge,"deployment: two independent wedges")
	check(stage.try_interact(second,&"interact") and actor.inventory.item_at(Left)==second_item,"deployment: reclaim one wedge")
	var left = stage.deployments.placed[wedge]
	_check_wedged_door(stage,actor,wedge)
	var gate = stage._door_by_room["监控室"]
	gate.open_for_enemy(actor)
	wedge.relocate(gate.to_global(Vector2(-3,0)))
	gate.close_for_enemy(actor)
	check(not gate.is_closed(),"deployment: wedge jams gate")
	check(absf(gate.to_local(wedge.position).x + gate.HALF - wedge.radius)<.15,"deployment: panel presses wedge flush against jamb")
	var e = stage.get_node("PatrolEncounter")
	var box = e.units.filter(func(u):return u.kind==Patrol.Kind.BOX).front()
	box.global_position = gate.to_global(Vector2(-3,-30))
	box.force_update_transform()
	check(e._open_passage(gate,box) and gate.to_local(wedge.position).y>8,"deployment: patrol kicks wedge")
	stage.reset_after_custody()
	check(stage.deployments.placed.is_empty() and stage.stools.size()==base,"deployment: custody cleanup")
	check(stage.containers.filter(func(c):return left in c.loot).size()==1,"deployment: custody returns deployed item once")

func _check_wedged_door(stage,actor,wedge):
	var door = stage.cell_gate
	door.unlock()
	check(door.open_for_enemy(actor),"deployment: prepare sliding door")
	wedge.relocate(door.to_global(Vector2(-3,0)))
	actor.inventory.select(Deployments.Inventory.Slot.RIGHT_HAND)
	actor.apply_fitted_posture(actor.Posture.STANDING,door.interaction_point(-1)-door.face_normal()*11)
	actor.marker.global_rotation = door.global_rotation+PI
	actor.force_update_transform()
	check(door.grab(actor),"deployment: grip sliding door")
	if not door.is_gripped():return
	var reports := []
	var record := func(message, cue):
		if cue==&"open":reports.append(message)
	actor.action_reported.connect(record)
	var pull: Vector2 = door.opening_motion(-0.05)
	for i in 24:door._pull(pull)
	check(not door.opened and not door.is_closed(),"deployment: wedge stops door below passage threshold")
	check(reports.is_empty(),"deployment: no closed report with a wedged door")
	wedge.relocate(stage.cell_bounds.get_center())
	reports.clear()
	for i in 12:door._pull(pull)
	check(door.is_closed() and reports==["你关上了%s" % stage.door_names[door]],"deployment: report once when fully closed")
	reports.clear()
	for i in 24:door._pull(-pull)
	check(door.opened and reports==["你打开了%s" % stage.door_names[door]],"deployment: reopening still reported once")
	door.release_grip()
	actor.action_reported.disconnect(record)
