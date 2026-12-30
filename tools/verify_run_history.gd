extends "res://tools/touch_input.gd"

const Progress := preload("res://player/escape_progress.gd")
const Report := preload("res://factory/escape_report.gd")
const Loot := preload("res://factory_loot.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func _initialize():
	run.call_deferred()

func run():
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	Progress.storage_path = "user://test_history_%d.cfg" % Time.get_ticks_usec()
	var old := ConfigFile.new()
	old.set_value("escape","credit",150)
	old.set_value("escape","awards",{"old":150})
	old.set_value("escape","tape_awards",{"old":{&"home":1}})
	old.set_value("escape","tapes",{&"home":1})
	old.save(Progress.storage_path)
	var profile := Progress.new()
	check(profile.settled_runs()==["old"] and profile.settlement("old").tapes.home==1,"legacy record")
	var report := Report.new()
	root.add_child(report)
	var bag := Progress.Inventory.new()
	bag._contents[0] = Loot.document(0)
	bag._contents[1] = Loot.document(4)
	bag._contents[2] = Loot.tool(4)
	var cargo := Progress.Cargo.new(bag,&"exit")
	cargo.recordings = {&"home":1,&"wave":1}
	profile.run_id = "preview"
	report.present(profile,cargo,70,9,true)
	check(profile.settled_runs().size()==1,"exclude preview")
	var stale := Progress.new()
	for i in 7:
		if i==6: Report.Terms.install({"shock_detection":1})
		profile.run_id = str(i)
		cargo.custody_count = i
		report.present(profile,cargo,22+i*10,7+i,false,317.0+i*67,10+i*5,i%2==0 and i>=6)
		check(report.saved,"settlement %d" % i)
	Report.Terms.install()
	stale.run_id = "stale"
	report.present(stale,cargo,50,9,false)
	check(not report.saved and not Progress.new().settled_runs().has("stale"),"reject stale write")
	var copy := Progress.new()
	copy.run_id = "6"
	var row := copy.settlement("6")
	check(row.get("terms")=={"shock_detection":1} and Report.Terms.settlement_danger(row)==row.alert_danger+41,"history preserves detection and one danger point")
	check(row.custody_count==6 and row.coins==12 and row.custody_bonus==4,"history: first shipment includes capped bonus")
	cargo.custody_count = 0
	check(row.get("seconds")==719 and row.get("searched")==13 and row.get("initial")==40 and row.get("hard")==true and row.get("items",[]).size()==3,"reload details")
	report.present(copy,cargo,82,13,false)
	check(copy.settled_runs().size()==8 and copy.settlement("6")==row,"no duplicates")
	cargo.recordings[&"home"]=2
	report.present(copy,cargo,92,18,false)
	var replay := Progress.new().settlement("6")
	check(replay.get("extras",[]).size()==1 and replay.xp==960 and replay.alert==82 and replay.extras[0][2].home==1,"supplement preserves original")
	check(copy.draw_prizes(1).size()==1 and Progress.new().settlement("6")==replay,"persist after unrelated commit")
	report.free()
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await process_frame
	tap(current_scene.get_node("Menu/More"))
	await process_frame
	tap(current_scene.get_node("Menu/History"))
	await create_timer(.5).timeout
	var view = current_scene.get_node("RunHistory")
	check(view.list.get_child_count()==6 and view.info.get_child_count()>6,"open from title")
	check(view.get_rect().encloses(view.frame.get_rect()),"inside viewport")
	tap(view.next)
	await process_frame
	check(view.list.get_child_count()==2 and view.page==1,"page forward")
	tap(view.list.get_child(1))
	await process_frame
	check(view.info.get_child(0).text=="旧记录  ·  1","select earlier settlement")
	tap(view.back)
	await process_frame
	check(current_scene.get_node("Menu").visible,"return to utilities")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))
	tap(current_scene.get_node("Menu/History"))
	await process_frame
	check(current_scene.get_node("RunHistory").ids.is_empty(),"empty history")
	unload_current_scene()
	await create_timer(.3).timeout
	print("RUN HISTORY ",failures," errors")
	quit(int(failures>0))
