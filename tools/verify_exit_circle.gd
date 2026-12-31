extends SceneTree

const State := preload("res://factory/run_state.gd")
const Slots := preload("res://factory/save_slots.gd")
const Progress := preload("res://player/escape_progress.gd")
const Build := preload("res://player/talent_build.gd")
const Terms := preload("res://factory/terms.gd")
const Catalog := preload("res://items/catalog.gd")
const Art := preload("res://pixel_top/residence/interior.gd")
const Report := preload("res://factory/escape_report.gd")
var failures := 0
var checks := 0
var alerts := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error("Exit circle: "+label)
		failures += 1

func _initialize():
	run.call_deferred()

func run():
	var base := "user://circle_test_%d" % Time.get_ticks_usec()
	Progress.storage_path = base+"_profile.cfg"
	Build.storage_path = base+"_build.cfg"
	var b := Build.new()
	b.points = Vector3i(2,0,10)
	b.sensitivity.clear()
	b.adjust_sensitivity(&"sole",b.sensitivity_remaining())
	check(b.save(),"isolated profile")
	set_meta(Terms.DRAFT_SEED,45791)
	var path := String(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	change_scene_to_file(path)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var p = stage.player
	var ring = stage.exit_circle
	p.action_reported.connect(func(words, _kind):
		if words == "撤离魔法阵浮现": alerts += 1)
	stage.run_seconds = 1499.95
	await physics_frame
	check(not ring.active,"not before 25 minutes")
	for i in 6: await physics_frame
	check(ring.active and alerts == 1,"appears at 25 minutes once")
	var at: Vector2 = ring.position
	print("SPAWN ",at," ",stage.get_node("Floor").location_at(at))
	check(ring.accepts({"at":at,"seconds":0.0}),"reachable room")
	check(not ring.accepts({"at":at,"seconds":15.0}),"reject completed timer")
	check(not ring.accepts({"at":Vector2.INF,"seconds":2.0}),"reject invalid site")
	for seed_value in 30:
		stage.run_seed = seed_value
		var candidate = ring._choose()
		check(ring._sites.has(candidate) and ring._clear(candidate),"clear footprint %d" % seed_value)
		var room = stage.get_node("Floor").location_at(candidate)
		check(not stage.card_rooms.has(room) and room not in stage.Vaults.ROOMS and not stage.Rooms.info(room).is_empty(),"ordinary room %d" % seed_value)
	stage.run_seed = 45791
	var solids: Array[Rect2] = [Rect2(at+Vector2(16,-2),Vector2(4,4))]
	var reach := preload("res://factory/floor_access.gd").new(stage.get_node("Floor"),solids,at,p.RIM_RADIUS)
	check(reach.contains(at) and not reach.covers(Rect2(at,Vector2.ZERO).grow(ring.CLEARANCE)),"reachable centre with obstructed rim")
	var obstacle := StaticBody2D.new()
	var hit := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(4,4)
	hit.shape = box
	obstacle.add_child(hit)
	obstacle.position = at+Vector2(21,0)
	stage.add_child(obstacle)
	await physics_frame
	var alternate: Vector2 = ring._choose()
	check(not ring._clear(at) and alternate.is_finite() and alternate != at and ring._clear(alternate),"moved furniture blocks outer arc only")
	ring.restore(at,5.0)
	check(not ring.visible,"wait for restored obstacles before display")
	await physics_frame
	check(ring.active and ring.position == alternate and ring.elapsed == 0.0,"restore relocates obstructed ring and resets timer")
	obstacle.free()
	await physics_frame
	check(ring._choose()==at,"clear site available again")
	ring.reveal(at)
	var before_contact := alerts
	p.apply_fitted_posture(p.Posture.SITTING,at)
	for i in 6: await physics_frame
	check(ring.elapsed>0 and alerts==before_contact,"ground contact")
	paused = true
	var elapsed: float = ring.elapsed
	for i in 4: await physics_frame
	check(ring.elapsed==elapsed,"pause holds timer")
	paused = false
	p.position = at + Vector2.RIGHT*19
	await physics_frame
	check(ring.elapsed==0,"outside breaks contact")
	p.position = at
	ring._physics_process(3)
	p.sync_focus(true)
	ring._physics_process(.1)
	check(ring.elapsed==0,"combat clears timer")
	p.sync_focus(false)
	ring._physics_process(3)
	p.pleasure.lock_left=.5
	ring._physics_process(.1)
	check(ring.elapsed==0,"climax clears timer")
	p.pleasure.lock_left=0
	ring._physics_process(4)
	stage.traps.reset_layout()
	check(not stage.traps.plates.has(stage.traps.reserved_cell),"plate refresh excludes circle")
	var save := State.capture(stage)
	check(Slots._can_restore(save) and save.world.exit_circle.seconds==4.0,"save partial progress")
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(save))),"reload map")
	await scene_changed
	stage = current_scene
	p = stage.player
	ring = stage.exit_circle
	check(ring.active and ring.position==at and is_equal_approx(ring.elapsed,4.0),"restore same circle and progress")
	var bag = p.inventory
	for i in 4: bag.pockets[i] = Catalog.make(&"capsule")
	for rank in 4:
		var cargo := Progress.Cargo.new(bag,stage.exit_gate.access_code,rank)
		check(cargo.supplies.get("capsule/0",0)==rank and cargo.lost_pockets==4-rank,"pyramid %d" % rank)
	check(Progress.Cargo.new(bag,stage.exit_gate.access_code).supplies.get("capsule/0",0)==4,"gate keeps every slot")
	bag.pockets[0] = stage.Loot.document(0)
	bag._merge_stack(bag.pockets[0],stage.Loot.document(1))
	check(Progress.Cargo.new(bag,stage.exit_gate.access_code,1).count==2,"one slot keeps the whole stack")
	check(Progress.Cargo.new(bag,stage.exit_gate.access_code,0).count==0,"unprotected stack lost")
	bag.pockets[2] = stage.Loot.recording(&"luck",3)
	bag._merge_stack(bag.pockets[2],stage.Loot.recording(&"pyramid",3))
	check(Progress.Cargo.new(bag,stage.exit_gate.access_code,2).recordings.is_empty(),"unprotected tape stack lost")
	var kept := Progress.Cargo.new(bag,stage.exit_gate.access_code,3)
	check(kept.recordings.get(&"luck")==1 and kept.recordings.get(&"pyramid")==1 and kept.lost_pockets==1,"one protected slot keeps mixed tapes")
	bag.pockets[0] = null
	bag.pockets[2] = Catalog.make(&"knife")
	p.build.skills[&"pyramid"]=1
	p.marker.rotation = .5
	p.stamina = 11
	p.mana = 7
	p.pleasure.value = 37
	var worn: Dictionary = State._actor(p).wear
	var pose: int = p.posture
	var rules := Terms.active.duplicate()
	p.miracle_time = .2
	p.body.miracle_rank = 1
	p.body.settle_equipment()
	ring._physics_process(10.98)
	check(not stage.escaped,"requires full 15 seconds")
	ring._physics_process(.02)
	check(stage.escaped and paused,"departure freezes factory")
	await scene_changed
	var home = current_scene
	p = home.player
	check(paused and p.position==Art.RUG and not p.bed.on_surface,"arrive on rug before closing")
	check(p.posture==pose and is_equal_approx(p.marker.rotation,.5),"posture and direction")
	check(p.stamina==11 and p.mana==7 and p.pleasure.value==37,"live meters")
	check(State._actor(p).wear==worn,"worn gear")
	check(p.miracle_time>0 and not home.hub.can_depart(),"temporary transformation keeps gear")
	var report = home.hub.get_parent().get_child(-1)
	check(report is Report and report.visible and report.saved and report.summary.terms==rules,"report on arrival")
	check(report.cargo.lost_pockets==2 and report.cargo.supplies.get("capsule/0")==1 and not report.cargo.supplies.has("knife/0"),"first occupied slot only")
	check(not report.restart.visible and not report.map.visible,"home controls")
	report.home.pressed.emit()
	await process_frame
	check(not paused and current_scene == home and p.can_process(),"close resumes home")
	for i in 20: await physics_frame
	check(p.miracle_time==0.0 and not p.body.miracle_rank and p.body.has_bindings(),"form expires at home")
	for rank in 4:
		await check_shipment(path,rank,false)
	await check_shipment(path,3,true)
	unload_current_scene()
	await process_frame
	for file in [Progress.storage_path,Build.storage_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("CIRCLE ",checks," checks ",failures," failures")
	quit(int(failures>0))

# Follow real withdrawals through the scene switch and reopen the saved profile.
func check_shipment(path: String, rank: int, surrender: bool) -> void:
	var build := Build.new()
	var profile := build.progress
	var stock := profile.archive.duplicate(true)
	stock.stock = {"capsule/0":3,"knife/0":3}
	var tapes := profile.tapes.duplicate()
	tapes[&"pyramid"] = Build.Skills.thresholds(&"pyramid").back()
	check(profile._commit(stock,tapes),"prepare warehouse")
	build.set_skill(&"pyramid",false)
	if rank:
		check(build.choose_rank(&"pyramid",rank) and build.set_skill(&"pyramid",true),"equip rank %d" % rank)
	check(build.save(),"save loadout")
	change_scene_to_file(path)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var bag = stage.player.inventory
	check(stage.player.build.skill(&"pyramid")==rank,"loaded rank %d" % rank)
	var keys := ["capsule/0","knife/0","capsule/0","knife/0"]
	check(stage._load_supplies(keys),"withdraw four slots")
	var expected := {"capsule/0":1,"knife/0":1}
	check(Progress.new().archive.stock == expected,"withdrawal persisted")
	for i in bag._contents.size(): bag._contents[i] = Catalog.make(&"capsule")
	bag.thighs[0] = Catalog.make(&"knife")
	bag.thighs[1] = stage.Loot.recording(&"luck",3)
	if surrender:
		bag.garter = stage.Loot.garter()
		bag._merge_stack(bag.thighs[1],stage.Loot.recording(&"luck",3))
		bag._contents[0] = stage.Loot.document(0)
		var pause = stage.get_node("Overlay/Location/PauseMenu")
		pause.open_menu()
		pause._surrender()
	else:
		stage._finish_escape(true)
		for i in rank: expected[keys[i]] += 1
		expected["capsule/0"] += 4
		expected["knife/0"] += 1
	await scene_changed
	var home = current_scene
	var saved := Progress.new()
	check(saved.archive.stock == expected,"warehouse %d surrender %s: %s" % [rank,surrender,saved.archive.stock])
	if surrender:
		check(not paused and home.player.bed.on_surface,"surrender returns to bed")
		check(home.hub.cargo.is_empty() and not has_meta(Progress.Pool.PENDING),"no supplies staged for the next run")
		check(saved.tapes==tapes and saved.credit==profile.credit and saved.archive.coins==profile.archive.coins,"no surrender rewards")
	else:
		var report = home.hub.get_parent().get_child(-1)
		check(report is Report and report.saved and report.cargo.lost_pockets==4-rank,"settle rank %d" % rank)
		check(report.cargo.recordings.get(&"luck",0)==1,"thigh tape outside pocket quota")
		report.home.pressed.emit()
		await process_frame
	var returned = home.player.inventory
	check(not returned.garter and returned.thigh_count()==0 and returned.pockets.count(null)==4 and returned._contents.count(null)==4,"no physical duplicates")
	print("SHIPMENT rank ",rank," surrender ",surrender," stock ",saved.archive.stock)
