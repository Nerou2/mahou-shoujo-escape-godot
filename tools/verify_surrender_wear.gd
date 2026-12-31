extends SceneTree

const State := preload("res://factory/run_state.gd")
const Passage := preload("res://factory/scene_passage.gd")
const Build := preload("res://player/talent_build.gd")
const Progress := State.Slots.Progress
const Binding := State.Binding
const Upper := State.Upper
const Report := preload("res://factory/escape_report.gd")
var failures := 0
var checks := 0
var collected := []

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Surrender wear: "+message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var folder := "user://surrender_test_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(folder) != OK:
		check(false,"create isolated save directory")
		quit(1)
		return
	Progress.profile_prefix = folder.path_join(Progress.SAVE_PREFIX)
	Progress.storage_path = Progress.profile_prefix+"escape_progress.cfg"
	Build.storage_path = Progress.profile_prefix+"talents.cfg"
	for suited in [false,true]:
		await enter_factory(45791 if suited else 45792)
		await surrender(suited)
		remove_meta(Passage.rescue_key())
	await enter_factory(45792)
	await circle_return()
	for alert in [0,40,99,100]:
		await enter_factory(45792)
		await surrender_motors(alert)
		remove_meta(Passage.rescue_key())
	unload_current_scene()
	await process_frame
	await process_frame
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("SURRENDER WEAR ",checks," checks ",failures," failures")
	quit(int(failures>0))

func enter_factory(seed_value: int) -> void:
	set_meta(State.Terms.DRAFT_SEED,seed_value)
	set_meta(State.Terms.PENDING,{"retighten":1})
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame

func fit_belt(body: State.Body) -> void:
	body.equip_binding(&"above_knee",Binding.Kind.BELT)
	var belt := body.binding_at(&"above_knee")
	check(belt and belt.kind == Binding.Kind.BELT and belt.level == 2 and not belt.has_lock,"ordinary unlocked belt in factory")

func collect_belt(level: int) -> void:
	var body: State.Body = current_scene.player.body
	var profile: Progress = current_scene.player.build.progress
	var belt := body.binding_at(&"above_knee")
	check(belt and belt.kind == Binding.Kind.BELT and belt.level == level,"belt grade at home %d" % level)
	check(profile.cabinet() == collected,"arrival alone does not add a pattern")
	if level == 4:
		check(body.unlock(&"above_knee") and profile.cabinet() == collected,"unlock alone does not add a pattern")
	check(body.take_off(&"above_knee") and not body.is_worn(&"above_knee"),"remove the whole belt")
	collected.append({"kind":Binding.Kind.BELT,"level":level,"slot":&"wrist"})
	check(profile.cabinet() == collected,"only the removed belt grade is added %d" % level)
	check(Progress.new().cabinet() == collected,"persist belt grade %d" % level)

func circle_return() -> void:
	var stage = current_scene
	fit_belt(stage.player.body)
	var slot: StringName = stage.player.body.equip_egg(Binding.BEADS,1)
	var motor: Binding.Motor = stage.player.body.binding_at(slot).motor
	motor.charge = 13.5
	check(stage.player.apply_remote(true,RandomNumberGenerator.new()) and motor.switched_off,"power down before circle return")
	var belt: Dictionary = State._actor(stage.player).wear[&"above_knee"]
	stage.get_node("PatrolEncounter").alert.value = 40
	stage._finish_escape(true)
	await scene_changed
	var home = current_scene
	var report = home.hub.get_parent().get_child(-1)
	check(paused and report is Report and report.visible and report.saved,"circle settlement")
	motor = home.player.body.binding_at(slot).motor
	check(not motor.switched_off and motor.running and motor.charge == 13.5,"circle restarts motor without topping up")
	report.home.pressed.emit()
	await process_frame
	check(not paused and State._actor(home.player).wear.get(&"above_knee") == belt,"circle keeps the original belt")
	collect_belt(2)

func surrender_from_menu(alert: int) -> void:
	current_scene.get_node("PatrolEncounter").alert.value = alert
	var menu = current_scene.get_node("Overlay/Location/PauseMenu")
	check(menu.open_menu() and paused,"pause factory")
	menu.abandon.pressed.emit()
	check(menu.confirm_abandon.is_visible_in_tree() and not menu.confirm_abandon.disabled,"confirm surrender")
	menu.confirm_abandon.pressed.emit()
	await scene_changed
	var home = current_scene
	check(not paused and home.player.bed.on_surface and not home.hub.can_depart(),"arrive restrained on bed")

func reenter_home() -> void:
	current_scene.leave_residence()
	await scene_changed
	change_scene_to_file(Passage.HOME)
	await scene_changed

func surrender_motors(alert: int) -> void:
	var p = current_scene.player
	var body: State.Body = p.body
	var remote := RandomNumberGenerator.new()
	var off_slot := body.equip_egg(&"vagina_inner",3)
	var off := body.binding_at(off_slot).motor
	off.charge = 9.5
	check(p.apply_remote(true,remote) and off.switched_off,"shut down a low battery in the factory")
	var boosted_slot := body.equip_egg(&"anus_inner",0)
	var boosted := body.binding_at(boosted_slot).motor
	boosted.charge = 32.25
	boosted.raise_in_combat()
	check(boosted.continuous and p.in_combat_drive(),"temporary combat boost before surrender")
	await surrender_from_menu(alert)
	var home = current_scene
	p = home.player
	body = p.body
	off = body.binding_at(off_slot).motor
	boosted = body.binding_at(boosted_slot).motor
	check(off.running and not off.switched_off and off.charge == off.capacity,"restart and refill at every surrender tier")
	check(not boosted.continuous and boosted.drive_tier == Binding.Motor.Mode.LOW and boosted.charge == boosted.capacity,"leave combat boost in factory")
	if alert >= 99:
		check(body.is_worn(Binding.SUIT_FRONT) and body.sealed_suit == (alert == 100),"type II suit only at 100")
		check(body.egg_slots().size() == 3,"top tier adds a third device")
	var powered := []
	for slot in p.MOTOR_SLOTS:
		var item := body.binding_at(slot)
		if not item or not item.motor: continue
		powered.append(slot)
		check(not item.motor.switched_off and not item.motor.continuous,"powered on at home "+String(slot))
		check(item.motor.charge == item.motor.capacity,"battery full on arrival "+String(slot))
		if alert >= 99 and slot not in [off_slot,boosted_slot]:
			check(item.motor.charge > 0.0 and item.motor.mode == Binding.Motor.Mode.HIGH,"new high mode device "+String(slot))
	for i in 900:
		await physics_frame
		if i > 0 and home.target() == p.bed: break
	home.interact()
	for i in 120:
		await physics_frame
		if not home.getting_up: break
	check(not p.bed.on_surface and p.posture == p.Posture.SITTING,"leave the bed while high mode is enabled")
	off.charge = 17.0
	check(p.apply_remote(true,remote),"switch devices off at home")
	var residence := State.capture(home)
	check(State.Slots._valid_residence(residence),"valid powered-down residence save")
	check_shutdown(powered,"manual shutdown")
	await reenter_home()
	check_shutdown(powered,"reentry")
	check(current_scene.player.body.binding_at(off_slot).motor.charge == 17.0,"reentry does not recharge")
	if not State.Slots.load_run(self,bytes_to_var(var_to_bytes(residence))):
		check(false,"reload powered-down residence")
		return
	await scene_changed
	check_shutdown(powered,"residence save")
	check(current_scene.player.body.binding_at(off_slot).motor.charge == 17.0,"load does not recharge")

func check_shutdown(slots: Array, phase: String) -> void:
	var body: State.Body = current_scene.player.body
	for slot in slots:
		var item := body.binding_at(slot)
		check(item and item.motor and item.motor.switched_off and not item.motor.running,phase+" keeps device off "+String(slot))

func surrender(suited: bool) -> void:
	var p = current_scene.player
	var body: State.Body = p.body
	body.equip_binding(&"mouth",Binding.Kind.HARNESS_PLUG,false,true,false,false,1.0)
	check(body.binding_at(&"mouth").level == 4 and body.binding_at(&"mouth").has_lock and body.is_worn(Binding.PLUG_CORE),"level four locked plug and core")
	if suited:
		check(body.equip_upper_rope(Upper.Front.BOX,Upper.Back.STRAIGHT,3,0.8,false,0.0,true),"fit rope assembly")
		body.equip_binding(Binding.SUIT_FRONT,Binding.Kind.LATEX_SUIT,false,true)
		check(body.unlock(Binding.SUIT_FRONT) and body.binding_at(Binding.SUIT_FRONT).suit_locks == 2,"open only the front suit lock")
	else:
		fit_belt(body)
		body.equip_binding(&"mid_thigh",Binding.Kind.BELT,false,true,false,true)
		check(body.unlock(&"mid_thigh"),"unlock worn belt")
		body.apply_tool(&"mid_thigh",Binding.Method.CUT,0.05)
		body.apply_tool(&"mid_thigh",Binding.Method.OIL,0.3)
		body.advance_loose_escape(&"mid_thigh",Binding.Method.SLIP,p.struggle_strength_at,p.slip_dexterity_at,0.25,true,true)
		check(body.slip_checkpoint().get("slot") == &"mid_thigh","partial slip checkpoint")
		var belt := body.binding_at(&"mid_thigh")
		check(belt and belt.level == 4 and belt.durability < belt.worn_fit.x and belt.slip_durability < belt.worn_fit.y,"level four belt with partial wear on both tracks")
		check(not body.is_worn(&"eyes"),"vacant before surrender")
		p.miracle_time = 2.0
		body.miracle_rank = 1
		body.settle_equipment()
	var before := State._actor(p)
	var family := body.primary_family
	if not suited:
		var saved := State.capture(current_scene)
		check(State.Slots._can_restore(saved),"valid mid-run save")
		if not State.Slots.load_run(self,bytes_to_var(var_to_bytes(saved))):
			check(false,"reload factory")
			return
		await scene_changed
		p = current_scene.player
		check(State._actor(p).wear == before.wear and p.body.miracle_rank and not p.body.has_bindings(),"transformation hides the saved bindings")
	await surrender_from_menu(100 if suited else 40)
	var home = current_scene
	check_wear(before,family,"arrival")
	var residence := State.capture(home)
	check(State.Slots._valid_residence(residence),"valid residence save")
	if not suited:
		var eye: Binding = home.player.body.binding_at(&"eyes")
		check(eye and eye.level == 4 and eye.has_lock and is_equal_approx(eye.remaining_ratio(Binding.Method.STRUGGLE),1.8),"new blindfold uses next tier and rescue fit")
		check(home.player.build.progress.cabinet().is_empty(),"surrender does not collect the replaced belt")
		home.player.body.apply_tool(&"eyes",Binding.Method.CUT,1.0)
		check(not home.player.body.is_worn(&"eyes"),"free a filled slot without collecting the cut blindfold")
	await reenter_home()
	check_wear(before,family,"reentry")
	if not suited: check(not current_scene.player.body.is_worn(&"eyes"),"no second fill on reentry")
	if not State.Slots.load_run(self,bytes_to_var(var_to_bytes(residence))):
		check(false,"reload residence")
		return
	await scene_changed
	check_wear(before,family,"residence save")
	if not suited:
		check(current_scene.player.body.is_worn(&"eyes"),"load the saved state before removing the blindfold")
		collect_belt(4)

func check_wear(before: Dictionary, family: int, phase: String) -> void:
	var p = current_scene.player
	var after := State._actor(p)
	check(p.body.primary_family == family and after.get("upper_rope") == before.get("upper_rope"),phase+" material and rope layout")
	check(after.get("last_slip") == before.get("last_slip"),phase+" slip checkpoint")
	for slot in before.wear:
		var original: Dictionary = before.wear[slot]
		var actual: Dictionary = after.wear.get(slot,{})
		if slot == Binding.SUIT_FRONT:
			# A type I suit has a fixed fit. Saves track the two zipper locks independently.
			check(actual.get("kind") == original.kind and actual.get("suit_locks") == original.suit_locks and actual.get("durability") == original.durability,phase+" suit and both zipper locks")
		elif family == Binding.Family.LEATHER and Binding.Traits.of(original.kind,"upgradable") and not original.navy:
			var upgraded: Binding = p.body.binding_at(slot)
			check(upgraded and upgraded.kind == original.kind and upgraded.level == 4 and upgraded.has_lock,phase+" replace lower grade and lock at "+String(slot))
			check(upgraded and is_equal_approx(upgraded.remaining_ratio(Binding.Method.STRUGGLE),1.8),phase+" replacement fit at "+String(slot))
		else:
			check(actual == original,phase+" original gear, locks and wear at "+String(slot))
