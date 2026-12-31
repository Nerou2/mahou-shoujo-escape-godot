extends "res://tools/touch_input.gd"

const Progress := preload("res://player/escape_progress.gd")
const Terms := Progress.Terms
const Report := preload("res://factory/escape_report.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error("Medals: "+message)
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func secondary(button: Control) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.position = root.get_final_transform() * button.get_global_rect().get_center()
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func run() -> void:
	Progress.storage_path = "user://medal_test_%d_%d.cfg"%[OS.get_process_id(),Time.get_ticks_usec()]
	check(Progress.MEDALS==[20,30,40,50,60,75,95,120,150],"progressive medal thresholds")
	for i in Progress.MEDALS.size():
		var tier: int = Progress.MEDALS[i]
		check(Progress.medal_tier(tier-0.5)==(0 if i==0 else Progress.MEDALS[i-1]),"below tier %d"%tier)
		check(Progress.medal_tier(tier)==tier,"unlock tier %d"%tier)
	check(Progress.medal_tier(374)==150,"last plate reused")
	check(Terms.settlement_danger({"terms":{"weak":3},"alert_danger":56,"hard":true})==118,"legacy hardcore record keeps old multiplier")
	check(Terms.settlement_danger({"terms":{"suit":2,"tamper":1},"alert_danger":64,"hard":true})==144,"legacy clause weights")
	check(Terms.settlement_danger({"danger":118,"terms":{},"hard":true})==118,"saved score stays fixed")
	var cfg := ConfigFile.new()
	cfg.set_value("escape","credit",0)
	cfg.set_value("escape","awards",{"old":0,"missing":0})
	cfg.set_value("escape","settlements",{"old":{"terms":{"weak":2},"alert_danger":17,"hard":false},"missing":{},"unpaid":{"danger":300,"terms":{"weak":4}}})
	cfg.save(Progress.storage_path)
	var profile := Progress.new()
	check(profile.best_danger()==19 and not profile.wear_medal(20),"old near miss, missing fields and unbanked score")
	check(profile.cleared_term_level("weak")==2 and profile.cleared_term_level("slow")==0,"only banked runs grant term marks")
	var rows: Dictionary = cfg.get_value("escape","settlements")
	rows.old.terms.weak = 3
	cfg.set_value("escape","settlements",rows)
	cfg.save(Progress.storage_path)
	profile = Progress.new()
	check(profile.best_danger()==20 and profile.worn_medal()==0,"legacy award")
	check(profile.wear_medal(20) and not profile.wear_medal(21),"valid badge only")
	var report := Report.new()
	root.add_child(report)
	var cargo := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	profile.run_id = "preview"
	Terms.install({"weak":4})
	report.present(profile,cargo,100,0,true,0,100,true)
	check(not report.saved and report.new_medal==0 and profile.best_danger()==20,"debug preview excluded")
	check(profile.cleared_term_level("weak")==3,"preview grants no term mark")
	var stale := Progress.new()
	profile.run_id = "ordinary"
	Terms.install({"weak":3})
	report.present(profile,cargo,100,0,false,0,40,false)
	check(report.saved and report.new_medal==30 and profile.best_danger()==30,"opening alert plus selected clauses")
	check(profile.settlement("ordinary").danger==30,"snapshot danger")
	check(profile.worn_medal()==20 and not profile.wear_medal(40),"manual choice retained")
	check(not stale.wear_medal(0) and stale.worn_medal()==20,"stale profile cannot overwrite")
	stale.run_id = "failed"
	report.present(stale,cargo,100,0,false,0,100,true)
	check(not report.saved and report.new_medal==0 and stale.best_danger()==20,"failed bank grants nothing")
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await process_frame
	var entry := current_scene.get_node("Menu/Medal") as Button
	tap(entry)
	await process_frame
	var menu = current_scene.get_node("MedalMenu")
	secondary(menu.tiles[0])
	check(menu.hard and menu.best==0 and menu.equip.disabled and not menu.aura.hard and not menu.aura.animated,"right click switches without closing or inventing hard medals")
	tap(menu.mode)
	check(not menu.hard and menu.best==30 and menu.selected==20,"touch switch restores normal choice")
	tap(menu.tiles[8])
	check(menu.equip.disabled and menu.selected==150,"locked preview")
	tap(menu.equip)
	check(Progress.new().worn_medal()==20,"locked tap")
	tap(menu.tiles[1])
	tap(menu.equip)
	tap(menu.back)
	await process_frame
	check(current_scene.medal_score==30 and Progress.new().worn_medal()==30,"title refresh and reload")
	check(Progress.new(true).best_danger()==0 and Progress.new(true).worn_medal()==0,"preset isolation")
	unload_current_scene()
	await process_frame
	profile = Progress.new()
	profile.run_id = "near"
	var high := {"capacity":4,"rest":4,"tough":3,"chain":3,"chase":5,"sight":5}
	Terms.install(high)
	report.present(profile,cargo,100,0,false,0,100,true)
	check(profile.best_danger(true)==149.5 and profile.medal_limit(true)==120 and not profile.wear_medal(150,true),"fractional score below top medal")
	check(Progress.new().settlement("near").danger==149.5,"fractional score survives reload")
	cfg.load(Progress.storage_path)
	var old_slots: Dictionary = cfg.get_value("escape","archive")
	old_slots.hard_medal = 100
	cfg.set_value("escape","archive",old_slots)
	cfg.save(Progress.storage_path)
	profile = Progress.new()
	check(profile.worn_medal(true)==120 and profile.best_danger(true)==149.5,"legacy plate respects new threshold without changing history")
	profile.run_id = "hard"
	high.retighten = 1
	Terms.install(high)
	report.present(profile,cargo,100,0,false,0,100,true)
	check(report.new_medal==150 and profile.worn_medal()==30 and profile.worn_medal(true)==120,"unlock top tier without replacing choice")
	for tier in Progress.MEDALS:
		check(profile.wear_medal(tier,true),"skipped tier %d available"%tier)
	high.drones = 2
	high.slow = 1
	Terms.install(high)
	report.present(profile,cargo,100,0,false,0,100,true)
	check(report.new_medal==0 and profile.best_danger(true)==150 and profile.best_danger()==30,"replay cannot raise record")
	profile.run_id = "record"
	report.present(profile,cargo,100,0,false,0,100,true)
	check(report.new_medal==154.5 and profile.medal_number(profile.worn_medal(true),true)==154.5 and report.medal_aura.score==154.5,"top plate updates")
	profile.run_id = "lower"
	Terms.install()
	report.present(profile,cargo,100,0,false,0,0,false)
	var copy := Progress.new()
	check(report.new_medal==0 and copy.medal_number(copy.worn_medal(true),true)==154.5 and not report.medal_aura.visible,"high score survives easier run")
	check(copy.worn_medal()==30 and copy.medal_limit()==150 and copy.best_danger()==30,"hard unlocks normal tiers without replacing normal score")
	check(copy.medal_number(150)==150 and copy.medal_number(150,true)==154.5,"only hard top plate has hard record")
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await process_frame
	entry = current_scene.get_node("Menu/Medal")
	check(current_scene.medal_score==154.5 and current_scene.medal_aura.is_processing(),"worn hard record animates on title")
	secondary(entry)
	check(not current_scene.medal_hard and current_scene.medal_score==30 and not current_scene.medal_aura.hard,"title switches to normal")
	secondary(entry)
	check(current_scene.medal_hard and current_scene.medal_score==154.5,"title switches back")
	tap(entry)
	await process_frame
	menu = current_scene.get_node("MedalMenu")
	check(menu.hard and menu.selected==150 and menu.aura.score==154.5 and menu.glints[0].sparks<menu.glints[8].sparks,"hard tier intensity")
	check(not current_scene.medal_aura.is_processing(),"hidden title animation stopped")
	var before: Transform2D = menu.aura.face.get_transform()
	await process_frame
	check(menu.aura.face.get_transform()==before and before==Transform2D.IDENTITY,"medal and score stay fixed")
	check(menu.aura.gloss.get_shader_parameter("rank")==100 and menu.glints[8].face.material!=null and menu.glints[0].face.material==null,"record above 150 uses wing motif and inactive tiles stay static")
	tap(menu.tiles[5])
	await process_frame
	check(menu.aura.gloss.get_shader_parameter("rank")==70 and menu.aura.face.get_transform()==before,"flame motif on stationary red plate")
	tap(menu.tiles[4])
	check(menu.aura.gloss.get_shader_parameter("rank")==60 and menu.glints[5].face.material==null,"switching away clears fire")
	for index in Progress.MEDALS.size():
		tap(menu.tiles[index])
		await process_frame
		var motif: int = Progress.MEDAL_IDS[index]
		check(menu.aura.gloss.get_shader_parameter("rank")==motif and menu.aura.face.get_transform()==before,"fixed preview motif %d"%motif)
		check(menu.glints[index].face.material==menu.glints[index].gloss and menu.glints[index].gloss.get_shader_parameter("rank")==motif,"selected tile motif %d"%motif)
	secondary(menu.display)
	check(not menu.hard and menu.best==30 and not menu.aura.hard and not menu.glints[0].hard,"normal tab clears effects")
	tap(menu.tiles[0])
	tap(menu.equip)
	tap(menu.back)
	await process_frame
	secondary(entry)
	secondary(entry)
	check(current_scene.medal_score==20 and current_scene.medal_profile.best_danger()==30,"right click preserves lower equipped tier")
	tap(entry)
	await process_frame
	menu = current_scene.get_node("MedalMenu")
	tap(menu.equip)
	tap(menu.back)
	await process_frame
	secondary(entry)
	secondary(entry)
	check(current_scene.medal_score==0 and not current_scene.medal_aura.visible,"right click never re-equips removed tier")
	copy = Progress.new()
	for tier in Progress.MEDALS:
		check(copy.wear_medal(tier),"hard award also unlocks normal tier %d"%tier)
	check(copy.wear_medal(0) and Progress.new().worn_medal()==0,"remove")
	check(Progress.new().worn_medal(true)==150,"normal removal preserves hard choice")
	unload_current_scene()
	await process_frame
	cfg.load(Progress.storage_path)
	var legacy: Dictionary = cfg.get_value("escape","archive")
	legacy.erase("medal_mode")
	legacy.erase("hard_medal")
	legacy.medal = 100
	cfg.set_value("escape","archive",legacy)
	cfg.save(Progress.storage_path)
	copy = Progress.new()
	check(copy.medal_mode() and copy.worn_medal(true)==150 and copy.worn_medal()==0,"legacy top score retained only where earned")
	check(copy.wear_medal(20) and Progress.new().worn_medal(true)==150,"migrated choice survives normal equip")
	check(copy.cleared_term_level("weak")==3 and Progress.new(true).cleared_term_level("weak")==0,"best tier survives easier runs and stays profile-local")
	copy.run_id = "clauses"
	Terms.install({"slow":2,"hidden":1})
	report.present(copy,cargo,100,0,false,0,40,true)
	check(copy.cleared_term_level("slow")==2 and copy.cleared_term_level("hidden")==1,"fresh hard clear updates cached tiers")
	Terms.install({"weak":4})
	report.present(copy,cargo,100,0,false,0,40,true)
	Terms.install()
	const Setup := preload("res://factory/terms_menu.gd")
	var setup := Setup.new()
	setup.build = preload("res://player/talent_build.gd").new(false)
	setup.build.points.y = 4
	root.add_child(setup)
	await process_frame
	check(setup.build.progress.cleared_term_level("weak")==3,"replay cannot overwrite the original term tier")
	check(setup.options.weak.panel.has_node("Cleared") and setup.options.slow.panel.has_node("Cleared"),"partial and full clears appear after reload")
	setup.toggle("clumsy",4)
	setup.toggle("slow",1)
	setup.page(-1)
	check(not setup.options.clumsy.panel.has_node("Cleared") and setup.options.slow.panel.has_node("Cleared"),"selection alone grants no mark in review")
	setup._clear()
	setup.page(6)
	check(setup.options.hidden.panel.has_node("Cleared") and setup.selected.is_empty(),"single tier mark survives clearing the draft")
	setup.free()
	report.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))
	await process_frame
	print("MEDALS ",checks," checks ",failures," failures")
	quit(int(failures>0))
