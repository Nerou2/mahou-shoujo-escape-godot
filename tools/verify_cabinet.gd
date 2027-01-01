extends SceneTree

const Room := preload("res://pixel_top/residence/fitting_room.gd")
const Cabinet := preload("res://pixel_top/residence/gear_cabinet.gd")
const Profile := preload("res://player/escape_progress.gd")
const State := Room.State
const B := Room.B
const Upper := Room.Upper
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Cabinet: "+message)

func _initialize() -> void:
	run.call_deferred()

func _layers(body: Room.Body, profile: Profile) -> void:
	var start := profile.cabinet().size()
	for damage in [true,false]:
		check(body.equip_upper_rope(Upper.Front.BOX,Upper.Back.PRAYER,3),"apply rope set")
		var points := Upper.slots_for(Upper.Back.PRAYER)
		var carried := Room.Collection.at_gate(body,false)
		check(carried.count(Room.Collection.pattern(points.front(),body.binding_at(points.front())))==1,"gate counts the entire rope set once")
		if damage: body.apply_tool(points.front(),B.Method.CUT,.01)
		for point in points:
			check(profile.cabinet().size()==start,"no partial collection")
			body.remove_binding(point,&"escaped")
		check(profile.cabinet().size()==start+int(not damage),"whole set cut eligibility")
	var rope: Dictionary = profile.cabinet().back()
	var bag := Room.Collection.pattern(B.JACKET_WRIST,B.new(B.Kind.PRAYER_BAG))
	var suit := Room.Collection.pattern(B.SUIT_FRONT,B.new(B.Kind.LATEX_SUIT))
	var room := Room.new(body,[rope,bag,suit])
	check(not room.try_on(B.JACKET_WRIST,bag),"bag requires matching rope first")
	check(room.try_on(Upper.WRIST_SLOT,rope) and room.try_on(B.JACKET_WRIST,bag),"matching bag")
	var data := {}
	data.wear = State._bindings(room.model._worn,data,room.model.active_gear)
	check(State.Slots._valid_bindings(data,data.wear),"layered gear valid after save")
	room.undo(true)
	check(room.try_on(B.SUIT_FRONT,suit) and room.lock(B.SUIT_BACK),"back lock")
	check(not room.model.binding_at(B.SUIT_FRONT).locked_at(B.SUIT_FRONT) and room.lock(B.SUIT_FRONT),"independent front lock")
	check(not room.lock(B.SUIT_FRONT) and not room.lock(&"ankle"),"already locked and covered")
	room.undo()
	check(room.model.binding_at(B.SUIT_FRONT).locked_at(B.SUIT_BACK) and not body.is_worn(B.SUIT_FRONT),"single lock rollback")

func _device_modes(home, profile: Profile) -> void:
	var body: Room.Body = home.player.body
	var slot := body.equip_egg(B.BEADS,1)
	var old := body.binding_at(slot).motor
	old.charge = 8.0
	old.respond_to_remote(true)
	check(body.take_off(slot),"collect depleted device")
	slot = body.equip_egg(B.BEADS,1)
	old = body.binding_at(slot).motor
	old.charge = 12.0
	old.respond_to_remote(true)
	home.hub.cabinet()
	var page: Cabinet = home.hub.get_child(-1)
	page._select(B.INSERT)
	var pattern: Dictionary = page.fitting.choices[B.INSERT][0]
	check(not page.fitting.try_on(B.INSERT,pattern,99) and page.fitting.plan.is_empty(),"reject invalid setting")
	page.rows.get_child(0).pressed.emit()
	check(page.choosing_mode and page.accept.disabled and body.egg_slots().size()==1,"choose a mode before fitting")
	if OS.has_environment("CABINET_MODE_CAPTURE"):
		for i in 24: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("CABINET_MODE_CAPTURE"))
	page.rows.get_child(0).get_child(1).pressed.emit()
	check(not page.choosing_mode and page.fitting.plan.is_empty(),"cancel mode selection")
	for mode in [B.Motor.Mode.HIGH,B.Motor.Mode.RANDOM]:
		page.rows.get_child(0).pressed.emit()
		page.rows.get_child(0).get_child(2+mode).pressed.emit()
		var preview := page.fitting.model
		var motor := preview.binding_at(preview.egg_slots(B.INSERT).back()).motor
		check(motor.mode==mode and motor.charge==motor.capacity and not motor.switched_off,"preview mode and full charge")
	check(body.egg_slots().size()==1,"preview has no live side effects")
	page.undo.pressed.emit()
	var kept := page.fitting.model.egg_slots(B.INSERT)
	check(kept.size()==1 and page.fitting.model.binding_at(kept[0]).motor.mode==B.Motor.Mode.HIGH,"undo restores previous mode")
	page.rows.get_child(0).pressed.emit()
	page.rows.get_child(0).get_child(2+B.Motor.Mode.LOW).pressed.emit()
	page.accept.pressed.emit()
	var slots := body.egg_slots(B.INSERT)
	check(slots.size()==2 and body.binding_at(slots[0]).motor.mode==B.Motor.Mode.HIGH and body.binding_at(slots[1]).motor.mode==B.Motor.Mode.LOW,"each copy gets its own mode")
	check(old.switched_off and old.charge==12.0,"existing equipment is not recharged")
	for point in slots:
		var motor := body.binding_at(point).motor
		check(motor.charge==motor.capacity and not motor.switched_off,"confirmed new device starts full")
	check(not pattern.has("mode") and profile.cabinet().has(pattern),"mode does not split the collection")
	await process_frame
	for point in body.egg_slots(): body.remove_binding(point)
	var collar := Room.Collection.pattern(&"neck",B.new(B.Kind.SHOCK_COLLAR))
	var enabled := Room.Options.shock_collar_enabled
	Room.Options.shock_collar_enabled = true
	var room := Room.new(body,[collar])
	check(room.try_on(&"neck",collar,B.Motor.Mode.MEDIUM) and room.confirm(),"fit powered collar")
	Room.Options.shock_collar_enabled = enabled
	var worn := body.binding_at(&"neck")
	check(worn and worn.shock.mode==B.Motor.Mode.MEDIUM and worn.shock.charge==worn.shock.capacity,"collar mode and charge")

func run() -> void:
	Profile.profile_prefix = "user://cabinet_%d_" % Time.get_ticks_usec()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	current_scene.get_node("Menu/Actions/Start").pressed.emit()
	current_scene.get_node("SaveMenu").rows[1].pressed.emit()
	await scene_changed
	await physics_frame
	await physics_frame
	var home = current_scene
	var p = home.player
	var body: Room.Body = p.body
	var profile: Profile = p.build.progress
	check(body.at_home and profile.cabinet().is_empty(),"fresh collection")
	body.equip_binding(&"wrist",B.Kind.BELT)
	body.apply_tool(&"wrist",B.Method.CUT,0.05)
	var saved := State._actor(p)
	State.restore_wear(body,saved)
	body.settle_equipment()
	check(body.binding_at(&"wrist").was_cut and body.take_off(&"wrist"),"partial cut survives save")
	check(profile.cabinet().is_empty(),"cut then untie excluded")
	body.equip_binding(&"wrist",B.Kind.BELT,false,true,true)
	check(body.unlock(&"wrist") and profile.cabinet().is_empty(),"unlock alone is not removal")
	check(body.take_off(&"wrist") and profile.cabinet().size()==1,"unlock and remove")
	body.equip_binding(&"wrist",B.Kind.BELT,false,false,true)
	body.remove_binding(&"wrist",&"slipped")
	check(profile.cabinet().size()==1,"repeat release")
	body.equip_binding(&"wrist",B.Kind.BELT)
	body.remove_binding(&"wrist",&"escaped")
	check(profile.cabinet().size()==2,"distinct grade")
	body.equip_binding(&"armbinder",B.Kind.ARMBINDER)
	check(body.open_zipper(&"armbinder") and profile.cabinet().size()==3,"zipper assistance")
	body.commit_binding(B.SUIT_FRONT,B.new(B.Kind.LATEX_SUIT_II))
	check(Room.Collection.at_gate(body,false).is_empty(),"wearing suit II alone does not unlock it at the gate")
	check(Room.Collection.at_gate(body,true)==[Room.Collection.iron_suit()],"defeating iron grants suit II once")
	body.remove_binding(B.SUIT_FRONT,&"escaped")
	check(profile.cabinet().size()==3,"suit II cannot be learned at home")
	check(Profile.new().cabinet()==profile.cabinet(),"profile persists")
	var temp := "user://cabinet_%d.check" % Time.get_ticks_usec()
	var record := State.capture(home)
	check(State.Slots._write_temp(temp,record),"write valid home snapshot")
	var stored := State.Slots._read(temp)
	check(stored.has("data") and stored.data.profile.progress.escape.archive.cabinet==profile.cabinet(),"save file includes collection")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
	check(Profile.new(24).cabinet().is_empty(),"other slot independent")
	body.equip_binding(&"ankle",B.Kind.BELT)
	var ankle := body.binding_at(&"ankle")
	p.position = home.coat_closet.position + Vector2.LEFT * 11
	home.interact()
	var page: Cabinet = home.hub.get_child(-1)
	page._select(&"wrist")
	page.rows.get_child(0).pressed.emit()
	check(page.fitting.model.is_worn(&"wrist") and not body.is_worn(&"wrist"),"preview detached")
	check(page.fitting.model.binding_at(&"wrist").level==3,"preserve grade")
	check(not page.fitting.try_on(&"ankle",profile.cabinet()[0]),"no replacement")
	page.locks.pressed.emit()
	page._lock(&"ankle")
	check(page.fitting.model.binding_at(&"ankle").has_lock and not ankle.has_lock,"preview original lock")
	page.undo.pressed.emit()
	check(not page.fitting.model.binding_at(&"ankle").has_lock and page.fitting.plan.size()==1,"undo lock")
	page._lock(&"wrist")
	page._select(&"armbinder")
	page.rows.get_child(0).pressed.emit()
	check(page.fitting.model.is_worn(&"armbinder"),"sleeve over wrist")
	check(not page.fitting.try_on(&"mid_upper_arm",profile.cabinet()[0]),"no inner gear after sleeve")
	page._select(&"wrist")
	if OS.has_environment("CABINET_CAPTURE"):
		for i in 25: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("CABINET_CAPTURE"))
	page.reset.pressed.emit()
	check(page.fitting.plan.is_empty() and not body.is_worn(&"wrist"),"reset preview")
	page._lock(&"ankle")
	page._close()
	await process_frame
	check(not ankle.has_lock and not body.is_worn(&"wrist"),"close discards changes")
	home.interact()
	page = home.hub.get_child(-1)
	page._select(&"wrist")
	page.rows.get_child(0).pressed.emit()
	page.quick_lock.pressed.emit()
	page.locks.pressed.emit()
	page.rows.get_child(0).pressed.emit()
	page.accept.pressed.emit()
	await process_frame
	check(body.binding_at(&"ankle")==ankle and ankle.has_lock,"original kept and locked")
	check(body.is_worn(&"wrist") and body.binding_at(&"wrist").has_lock,"wear with lock")
	check(body.unlock(&"wrist") and body.take_off(&"wrist") and profile.cabinet().size()==3,"reusable")
	var cargo := Profile.Cargo.new(p.inventory,&"exit")
	profile.run_id = "test_cabinet"
	cargo.gate_patterns = Room.Collection.at_gate(body,false)
	check(profile.bank(profile.credit,{},cargo) and profile.cabinet().size()==3,"repeat belt pattern at gate")
	cargo.gate_patterns = Room.Collection.at_gate(body,true)
	check(profile.bank(profile.credit,{},cargo) and Profile.new().cabinet().has(Room.Collection.iron_suit()),"iron gate reward")
	var room := Room.new(body,profile.cabinet())
	check(room.try_on(B.SUIT_FRONT,Room.Collection.iron_suit()) and room.model.sealed_suit,"suit II fitting")
	check(not room.try_on(&"wrist",profile.cabinet()[0]),"suit blocks inner gear")
	_layers(body,profile)
	if OS.has_environment("CABINET_CAPTURE"):
		body.remove_binding(&"ankle")
		p.position = home.wardrobe.position + Vector2(-11,-12)
		home.interact()
		var outfits = home.hub.get_child(-1)
		for i in 24: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("CABINET_CAPTURE").get_basename()+"-outfits.png")
		outfits._close()
	await _device_modes(home,profile)
	var scene := current_scene
	scene.queue_free()
	for i in 8: await process_frame
	print("CABINET %d checks %d failures" % [checks, failures])
	quit(int(failures!=0))
