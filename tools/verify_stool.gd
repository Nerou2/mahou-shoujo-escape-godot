extends "res://tools/verify_touch.gd"

const Hinge = preload("res://factory/hinged_door.gd")
const Access = preload("res://factory/access_door.gd")
const Patrol = preload("res://factory/patrol.gd")
var stage
var p
var stool
var e
var box

func place(node, at: Vector2):
	node.global_position = at
	node.force_update_transform()

func bind_stage():
	stage = current_scene
	p = stage.player
	stool = stage.stools[0]
	e = stage.get_node("PatrolEncounter")
	box = e.units.filter(func(unit): return unit.kind == Patrol.Kind.BOX).front()
	p.invisible_left = 90.0

func shove(gate, distance: int, direction := 1):
	for tick in distance:
		p.perform_motion(Vector2.DOWN.rotated(gate.global_rotation) * direction)

func check_seat() -> void:
	var home: Vector2 = stool.position
	check(stool.get_index() < p.get_index(), "seat drawn underneath player")
	place(p, home + Vector2.UP * 15)
	p.marker.global_rotation = PI
	check(stage.interaction_target() != stool and not stage.try_interact(stool, &"move_to_pointer"), "cannot sit facing stool")
	for angle in [-PI/2, PI/2]:
		p.marker.global_rotation = angle
		check(stage.interaction_target() == stool, "rear semicircle includes side")
	p.marker.global_rotation = 0.0
	place(p, home + Vector2.UP * (p.Footprint.CONTACT_REACH + 0.1))
	check(stage.interaction_slot(stool) < 0, "out of reach")
	place(p, home + Vector2.UP * 15)
	p.step.active = true
	check(stage.interaction_slot(stool) < 0, "cannot sit mid-hop")
	p.step.active = false
	p.apply_fitted_posture(p.Posture.CROUCHING, p.position)
	check(stage.interaction_slot(stool) < 0, "crouch cannot sit on stool")
	p.apply_fitted_posture(p.Posture.STANDING, p.position)
	var hud = stage.get_node("Overlay/Location")
	hud._process(0.0)
	check(hud.prompt_target == stool and hud.door_prompt.visible and hud.door_prompt.text == "坐下", "instant seat prompt")
	check(stage.interaction_target(home) == stool and not stage.needs_hold(stool), "pointer and key share instant action")
	p.stamina = 0.0
	check(stage.try_interact(stage.interaction_target(), &"interact"), "sit exhausted")
	check(p.on_stool and p.posture == p.Posture.SITTING and p.posture_target < 0 and not stage.hold_target and p.position == home, "seated immediately")
	check(stage.interaction_slot(stool) < 0, "no repeated sit")
	check(p._contact_heights(&"neck_front") == p.Contact.MID, "high becomes mid")
	check(p._contact_heights(&"hand") == p.Contact.MID, "mid and high becomes mid")
	check(p._contact_heights(&"thigh") == p.Contact.MID and p._contact_heights(&"calf") == p.Contact.LOW, "preserve standing mid and low")
	var here: Vector2 = p.position + Vector2.UP * 5
	var hand = p.Inventory.Slot.LEFT_HAND
	check(p.reaches_height(hand, p.Contact.MID, here) and not p.reaches_height(hand, p.Contact.LOW | p.Contact.HIGH, here), "seated hand contact")
	p.recover_stamina(1.0)
	var boosted: float = p.stamina
	var snap := State.capture(stage)
	var bad := snap.duplicate(true)
	bad.actor.seat = stage.stools.size()
	check(not State.Slots._can_restore(bad), "reject missing seat")
	bad.actor.seat = 0
	bad.actor.position += Vector2.RIGHT
	check(not State.Slots._can_restore(bad), "reject displaced seat")
	if not State.Slots.load_run(self, bytes_to_var(var_to_bytes(snap))):
		check(false, "load seated save")
		return
	await scene_changed
	await physics_frame
	bind_stage()
	check(p.on_stool and p.seat == stool and p.position == home and p.held_height(hand) == p.Contact.MID, "seated after load")
	var sheet = stage.get_node("Overlay/Location/BodyInspector")
	sheet._physics_process(0.0)
	check(sheet.point_heights[&"thigh_root"] == p.Contact.MID, "seat height after restoring UI")
	p.perform_motion(Vector2.UP * 2)
	sheet._physics_process(0.0)
	check(sheet.point_heights[&"thigh_root"] == p.Contact.LOW, "update height without posture change")
	check(not p.on_stool and p.held_height(hand) == (p.Contact.LOW | p.Contact.MID), "scoot restores ordinary sitting")
	p.stamina = 0.0
	p.recover_stamina(1.0)
	check(is_equal_approx(boosted, 1.5 * p.stamina), "stool recovery bonus")
	p.perform_motion(Vector2.UP * 13)
	check(not p.seat and stool not in p.get_collision_exceptions() and stool.position == home, "restore collision on exit")
	p.apply_fitted_posture(p.Posture.STANDING, p.position)
	check(stage.try_interact(stool, &"move_to_pointer"), "sit by click")
	p.stamina = p.stamina_limit
	p.set_posture(p.Posture.STANDING)
	p._advance_posture(10.0)
	check(p.posture == p.Posture.STANDING and not p.on_stool and p.position == home, "stand normally")
	p.perform_motion(Vector2.UP * 15)
	check(stage.try_interact(stool, &"interact"), "sit again")
	stool.relocate(home + Vector2.RIGHT * 22)
	check(not p.seat and not p.on_stool and p.position == home, "kicked stool ends rest")
	stool.relocate(home)
	place(p, home + Vector2.UP * 15)
	p.apply_fitted_posture(p.Posture.STANDING, p.position)

func run() -> void:
	seed(31416)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	for slot in p.body._worn.keys(): p.body._remove_binding(slot)
	await check_seat()
	var gate = stage._door_by_room["监控室"]
	var sight = stage.get_node("RoomSight")
	var grid = e.grid_for(box)
	grid.sync()
	var original: Vector2 = stool.position
	# Approach from the hallway. The inside sensor opens without a card.
	var inward: int = gate.room_side
	stool.relocate(gate.to_global(Vector2(-3,-21 * inward)))
	place(p,gate.to_global(Vector2(-3,-35 * inward)))
	check(stool in stage._nearby().scenery,"stool indexed at new position")
	var revision = sight.cover_revision
	var approach := Vector2.DOWN.rotated(gate.global_rotation) * inward
	# A live patrol can consume the dirty area during the push. Test the vacated lane.
	grid.sync()
	var behind := Vector2i(((stool.position - approach * box.hull_radius) / grid.cell_size).round())
	check(grid.is_point_solid(behind) and not grid.can_stand(grid.get_point_position(behind)), "stool blocks patrol before push")
	p.marker.global_rotation = approach.angle() + PI / 2
	var action := "move_south" if approach.y > 0 else "move_north"
	if absf(approach.x) > 0.5: action = "move_east" if approach.x > 0 else "move_west"
	Input.action_press(action)
	for tick in 25: await physics_frame
	Input.action_release(action)
	check(gate.is_closed() and gate.to_local(stool.position).y * inward < -7,"cannot push through secured reader")
	check(gate.to_local(stool.position).y * inward > -15,"player moves stool")
	grid.sync()
	check(sight.cover_revision > revision, "sight updated after push")
	check(not grid.is_point_solid(behind) and grid.can_stand(grid.get_point_position(behind)), "patrol lane clears after push")
	gate._begin_opening(-inward)
	for tick in 60: gate.advance(1.0/60,p)
	shove(gate,9,inward)
	check(absf(gate.to_local(stool.position).y)<2,"push into doorway")
	place(p, stool.position + Vector2.UP.rotated(gate.global_rotation) * 15)
	p.marker.global_rotation = gate.global_rotation
	check(p.can_sit_on(stool) and stage.interaction_slot(stool) < 0, "reader wedge blocks otherwise valid seat")
	check(stage.interaction_target() != stool and not stage.try_interact(stool, &"move_to_pointer"), "no prompt or click through gate")
	place(p,gate.to_global(Vector2(-3,37 * inward)))
	for tick in 120: gate.advance(1.0/60,p)
	check(gate.phase==Access.Phase.CLOSING and not gate.is_closed(),"automatic leaf stays blocked")
	var at: Vector2 = stool.position
	check(absf(gate.to_local(at).x + gate.HALF - stool.radius)<0.15, "automatic door pins against jamb")
	check(absf(gate._solid_panel(gate.slide).position.x - gate.to_local(at).x - stool.radius)<0.15, "door stays flush with seat")
	var snap := State.capture(stage)
	check(State.Slots._can_restore(snap),"valid wedged save")
	var bad := snap.duplicate(true)
	bad.world.stools = [Vector2.INF]
	check(not State.Slots._can_restore(bad),"reject invalid position")
	var legacy := snap.duplicate(true)
	legacy.world.erase("stools")
	check(State.Slots._can_restore(legacy),"previous save version")
	place(p,gate.to_global(Vector2(gate.to_local(at).x,-15)))
	shove(gate,16)
	place(p,gate.to_global(Vector2(-3,37)))
	for tick in 90: gate.advance(1.0/60,p)
	check(gate.is_closed(),"automatic close resumes")
	if State.Slots.load_run(self,bytes_to_var(var_to_bytes(snap))):
		await scene_changed
		await physics_frame
		bind_stage()
	else:
		check(false,"load wedged save")
	gate = stage._door_by_room["监控室"]
	check(stool.position.is_equal_approx(at) and not gate.is_closed(),"restore wedged door")
	place(p,stage.cell_bounds.get_center())
	place(box,gate.to_global(Vector2(-3,-30)))
	check(e._open_passage(gate,box),"enemy opens reader")
	check(gate.to_local(stool.position).y>10,"enemy kicks wedge out")
	var end: Vector2 = gate.to_global(Vector2(-3,27))
	for tick in 160:
		box.move_toward_point(end,1.0/60,60.0)
	check(gate.to_local(box.position).y>15,"enemy crosses threshold")
	check(gate.close_for_enemy(p),"reader can resecure")
	gate.open_for_enemy(p)
	stool.relocate(at)
	place(box,gate.to_global(Vector2(-3,30)))
	gate.close_for_enemy(p)
	check(e._open_passage(gate,box),"enemy opens reader in reverse")
	check(gate.to_local(stool.position).y < -10 and gate.to_local(stool.position).x < -14,"reverse kick clears passage")
	var manual = stage.cell_gate
	place(p,gate.to_global(Vector2(-3,37)))
	manual.unlock()
	check(manual.open_for_enemy(p),"open sliding door")
	stool.relocate(manual.to_global(Vector2(-1,0)))
	check(manual.blocks_seat(stool.position, stool.radius), "sliding door wedge")
	manual._slide_by(-manual.TRAVEL,p)
	check(not manual.is_closed() and absf(manual.to_local(stool.position).x+manual.HALF-stool.radius)<0.2,"manual door pushes seat along local rail")
	var hinge = stage.new_doors.keys().filter(func(door): return door is Hinge).front()
	stool.relocate(hinge.to_global(Vector2(-4,14)))
	check(hinge.blocks_seat(stool.position, stool.radius), "swing path blocks seat before contact")
	check(not hinge.blocks_seat(hinge.to_global(Vector2(-4,-14)), stool.radius), "clear seat outside swing")
	place(box,hinge.to_global(Vector2(-3,-33)))
	for tick in 8:
		if e._open_passage(hinge,box):break
	check(hinge.opened,"enemy clears swing")
	stool.relocate(hinge.to_global(Vector2(-4,0)))
	var wedge: Vector2 = stool.position
	check(not hinge.close_for_enemy(p) and not hinge.is_closed() and stool.position==wedge,"swing door stops on stool")
	stage.reset_after_custody()
	check(stool.position==original,"custody restores stool")
	check(hinge.is_closed(),"cleared door closes")
	unload_current_scene()
	await create_timer(0.5).timeout
	print("STOOL ",checks," checks ",errors," errors")
	quit(int(errors>0))
