extends "res://tools/verify_skills.gd"

const Terms := preload("res://factory/terms.gd")

const AlertRules := preload("res://factory/alert_rules.gd")
const Presets := preload("res://factory/terms_presets.gd")

func check_preset_storage() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("opening","last",{"selected":{"weak":99},"alert":10,"hardcore":false})
	cfg.set_value("opening","slot1",{"selected":{},"alert":35,"hardcore":false})
	cfg.set_value("opening","slot2",{"selected":{},"alert":30,"hardcore":true})
	cfg.set_value("opening","slot3",{"selected":{"weak":1},"alert":40,"hardcore":true})
	check(cfg.save(Presets.path())==OK,"write mixed preset fixture")
	var presets := Presets.new()
	check(presets.entries.keys()==["slot3"],"invalid rules, alert and mode do not affect valid slots")
	var original := Build.storage_path
	Build.storage_path = original+"/missing.cfg"
	check(not presets.save("slot3",{},0,false) and presets.entries.slot3.selected=={"weak":1},"failed write keeps previous preset")
	check(not presets.rename_slot("slot3","test") and not presets.delete_slot("slot3") and presets.entries.has("slot3") and not presets.entries.slot3.has("name"),"failed edits keep stored preset")
	Build.storage_path = original
	check(presets.delete_slot("slot3") and Presets.new().entries.is_empty(),"delete only remaining preset")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Presets.path()))

var launch_choice := {}

func check_presets(terms) -> void:
	click(terms.preset_button)
	await process_frame
	check(terms.preset_rows.size()==3 and terms.preset_rows.all(func(row): return row.apply.disabled),"three empty rule slots")
	click(terms.preset_rows[0].save)
	var raw := preload("res://factory/preset_slots.gd").new(Presets.path(),"opening")
	check(raw.entries.get("slot1",{}).get("term_revision",0)==Presets.Terms.REVISION,"rule preset saved with current revision before migration")
	check(Presets.new().entries.slot1==terms.preset_list.current,"rule preset matches draft after reload")
	click(terms.hard)
	click(terms.preset_rows[1].save)
	click(terms.tabs[0])
	terms.toggle("echo",2)
	terms.toggle("no_cargo",1)
	check(not terms.selected.has("no_cargo"),"empty warehouse cannot grant danger")
	terms.toggle("early",1)
	terms.toggle("weak_start",2)
	click(terms.preset_button)
	await process_frame
	click(terms.preset_rows[2].save)
	check(terms.preset_rows[2].save.disabled and terms.selected.has("weak_start"),"profile includes prerequisite and dependent clause")
	click(terms.preset_rows[0].save)
	click(terms.preset_rows[0].apply)
	check(terms.edit_slot==-1 and terms.hardcore and terms.selected.size()==3,"cancel overwrite keeps draft")
	var row: Dictionary = terms.preset_rows[1]
	tap(row.rename)
	check(row.field.has_focus(),"rename focuses text field")
	row.field.text="  快速通关  "
	click(row.save)
	check(row.title.text=="快速通关" and Presets.new().entries.slot2.name=="快速通关","trim and persist custom preset title")
	click(row.remove)
	menu_key(KEY_ESCAPE)
	check(terms.group==terms.PRESET_PAGE and row.title.text=="快速通关" and row.remove.visible,"cancel deletion preserves preset")
	click(terms.preset_rows[0].apply)
	check(not terms.hardcore and terms.selected.is_empty() and terms.pack.text.ends_with("0 / 2"),"empty selection is a valid preset")
	terms.set_alert(10)
	click(terms.preset_button)
	await process_frame
	click(terms.preset_rows[2].apply)
	check(terms.hardcore and terms.alert==80 and terms.selected=={"echo":2,"early":1,"weak_start":2} and terms.group==-1 and terms.pack.text.ends_with("0 / 2"),"apply restores alert, hardcore, clauses and preview")
	terms.toggle("echo",3)
	terms.toggle("barrage",1)
	terms.toggle("floor",2)
	click(terms.preset_button)
	await process_frame
	click(terms.preset_rows[1].save)
	click(terms.preset_rows[1].save)
	var saved := Presets.new().entries
	check(saved.get("slot2",{}).get("term_revision")==Presets.Terms.REVISION and saved.slot2.selected.get("barrage")==1 and saved.slot2.selected.get("floor")==2,"manual preset keeps new rules and tier strengths across reload")
	check(saved.size()==3 and saved.slot1.selected.is_empty() and saved.slot2.selected.echo==3 and saved.slot3.selected.echo==2,"manual slots independent on disk, last run untouched")
	check(saved.slot2.name=="快速通关","overwriting rules keeps custom name")
	row=terms.preset_rows[1]
	tap(row.remove)
	check(row.save.text=="确认删除" and Presets.new().entries.has("slot2"),"delete requires confirmation")
	tap(row.save)
	check(not Presets.new().entries.has("slot2") and row.apply.disabled and terms.selected.echo==3 and not row.remove.visible,"delete clears only saved slot")
	tap(row.save)
	check(not Presets.new().entries.slot2.has("name") and row.title.text=="预设 2","reuse deleted slot with default name")
	click(terms.preset_rows[0].apply)

func talents() -> Menu:
	for node in current_scene.hub.get_children():
		if node is Menu: return node
	return null

func equipment(body) -> Dictionary:
	var result:={}
	for slot in body._worn:
		var item=body.binding_at(slot)
		result[slot]=[item.kind,item.level,item.locked_at(slot),item.display_name]
	return result

func stock() -> Array:
	var result := []
	for box in current_scene.containers:
		result.append(box.loot.map(func(item): return [item.display_name,item.rarity]))
	return result

func run() -> void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	var prefix := "user://alert_start_%d_" % OS.get_process_id()
	Progress.profile_prefix = prefix
	Progress.storage_path = prefix+"progress.cfg"
	Build.storage_path = prefix+"talents.cfg"
	check_preset_storage()
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await create_timer(0.5).timeout
	var title = current_scene
	check(not title.has_node("Menu/AlertSummary") and not title.has_node("Menu/Actions/Abilities"),"home controls leave title")
	click(title.start_button)
	title.get_node("SaveMenu").rows[0].pressed.emit()
	await scene_changed
	var home = current_scene
	home.hub.book()
	await process_frame
	var page := talents()
	check(page != null and not page.launch_after_save and not page.save_button.disabled,"open book without starting")
	menu_key(KEY_ESCAPE)
	await process_frame
	check(talents()==null and not home.hub.visible,"cancel restores home")
	home.hub.book()
	await process_frame
	page = talents()
	click(page.allocation_button)
	click(page.save_button)
	await process_frame
	check(current_scene==home and not home.hub.visible,"save without launch")
	home.hub.warehouse()
	await process_frame
	var empty_pack = home.hub.get_child(-1)
	check(empty_pack.cards.is_empty() and empty_pack.selection.is_empty(),"empty warehouse is accessible")
	click(empty_pack.launch)
	await process_frame
	check(not home.hub.visible and home.hub.cargo.is_empty(),"confirm empty pack returns home")
	home.hub.depart()
	await process_frame
	var terms = home.hub.get_node("TermsMenu")
	check(terms.alert==0 and terms.hard.disabled and terms.selected.is_empty(),"first run defaults")
	for value in range(0,101,10):
		click(terms.levels[value/10])
		check(terms.alert==value and terms.levels[value/10].button_pressed,"alert: all eleven steps")
	click(terms.levels[8])
	check(terms.summary.rates[1].text=="31.99%" and terms.summary.rates[2].text=="20.17%","media rates at 80")
	await check_presets(terms)
	terms.set_alert(10)
	terms.page(7)
	await process_frame
	terms.list.ensure_control_visible(terms.options.shock_detection.panel)
	await process_frame
	click(terms.options.shock_detection.more)
	check(terms.selected.is_empty() and terms.options.shock_detection.more.disabled and terms.options.repeat.more.disabled,"detection unavailable without initial collar")
	click(terms.options.shock_detection.less)
	terms.list.scroll_vertical=0
	await process_frame
	click(terms.options.mask.more)
	click(terms.options.harness.more)
	click(terms.options.sleeve.more)
	check(not terms.options.has("shackles"),"unreachable cuff clause retired")
	terms.set_alert(40)
	check(not terms.selected.has("harness") and terms.options.harness.more.disabled,"automatic removal at medium")
	terms.set_alert(70)
	check(not terms.selected.has("mask") and not terms.selected.has("sleeve"),"automatic removal at high")
	click(terms.options.sleeve.more)
	check(terms.selected.get("sleeve")==2,"skip unavailable regular sleeve")
	terms.set_alert(90)
	check(terms.selected.is_empty(),"reinforced sleeve removed")
	terms.set_alert(80)
	terms.page(0)
	click(terms.options.capacity.more)
	check(not terms.options.rest.more.disabled,"stamina rules can coexist")
	click(terms.options.rest.more)
	terms.toggle("tough",1)
	terms.toggle("drones",1)
	terms.toggle("traps",2)
	terms.toggle("dark",1)
	for key in Terms.RULES:
		if Terms.RULES[key][0]<7 and not terms.selected.has(key): terms.toggle(key,1)
	var original_selection: Dictionary = terms.selected.duplicate()
	for key in Terms.RULES:
		if original_selection.has(key) and original_selection[key]!=Terms.RULES[key][3].size(): terms.toggle(key,Terms.RULES[key][3].size())
	check(terms.summary.capped and terms.summary.total==Terms.points(terms.selected)+Terms.alert_points(80),"max preview caps all pools")
	for key in original_selection:
		if terms.selected[key]!=original_selection[key]: terms.toggle(key,original_selection[key])
	terms.toggle("heels",1)
	terms.toggle("sleeve",2)
	terms.toggle("early",2)
	terms.toggle("weak_start",2)
	terms.toggle("empty_mana",1)
	terms.toggle("no_cargo",1)
	terms.toggle("shock_detection",1)
	terms.page(-2)
	var expected:=equipment(terms.preview_area.model)
	var total := Terms.points(terms.selected)
	launch_choice = terms.selected.duplicate()
	check(launch_choice.size()>=50 and launch_choice.has_all(["barrage","gate_recheck","zone_check","early","weak_start","gate_verify","junction","pocket_echo","brace_noise","spare_cell","spell_trace"]) and total>20,"all available clauses selected")
	check(terms.summary.total==total+Terms.alert_points(80) and terms.summary.quality.text=="20 / 20","preview keeps full danger above drop cap")
	for offset in [0,9]:
		check(terms.summary.rates[offset+2].text=="28.0%" and terms.summary.rates[offset+5].text=="40.0%" and terms.summary.rates[offset+8].text=="50.0%","max preview distinguishes box tiers")
	terms.summary.refresh(terms.selected,true,terms.alert,terms.hardcore)
	for offset in [0,9]:
		var displayed: Array = terms.summary.rates.slice(offset,offset+9).map(func(label): return label.text)
		check(displayed==["29.5%","37.5%","33.0%","17.5%","37.5%","45.0%","7.5%","37.5%","55.0%"],"luck applies to both capped previews")
	terms.summary.refresh(terms.selected,false,terms.alert,terms.hardcore)
	click(terms.start)
	await scene_changed
	await physics_frame
	var patrol = current_scene.get_node("PatrolEncounter")
	check(expected==equipment(current_scene.player.body),"exact preview loadout")
	check(current_scene.player.mana<1 and absf(current_scene.player.stamina/current_scene.player.stamina_limit-.2)<.01,"reduced starting resources")
	check(absf(patrol._inspection_left-30)<1,"first inspection")
	check(current_scene.initial_alert==80 and patrol.alert.value==80,"initial alert snapshot")
	check(current_scene.Terms.rank("capacity")==1 and current_scene.Terms.danger==total,"selected terms installed")
	check(current_scene.traps.plates.size()==75,"extra plates at high alert")
	check(patrol.units.size()>=patrol.Routes.BASE.size()+1,"extra drone")
	var plates = current_scene.traps
	var favoured := 0
	for cell in plates.plates:
		if Vector2(cell)*plates.GRID in plates.preferred: favoured+=1
	check(favoured>0,"priority pressure plate sites")
	var reset_cell = plates.plates.keys()[0]
	plates.spent[reset_cell]=true
	plates.rearm[reset_cell]=82.5
	var before := stock()
	patrol.alert.change(5)
	AlertRules.initial = 0
	var data := State.capture(current_scene)
	check(data.initial_alert==80 and Slots._can_restore(data),"save original alert")
	data.world.rearm[reset_cell]=-1.0
	check(not Slots._can_restore(data),"reject invalid rearm timer")
	data.world.rearm[reset_cell]=82.5
	data.term_progress={"buildup":4}
	check(not Slots._can_restore(data),"reject excessive counter")
	data.term_progress={}
	data.terms["rest"]=6
	check(not Slots._can_restore(data),"reject unknown clause level")
	data.terms["rest"]=1
	for invalid in [-1,101,"50"]:
		data.initial_alert = invalid
		check(not Slots._can_restore(data),"invalid initial alert")
	data.initial_alert = 80
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"load start snapshot")
	await scene_changed
	await physics_frame
	check(not has_meta(&"load_error") and current_scene.initial_alert==80 and current_scene.get_node("PatrolEncounter").alert.value==85,"independent live alert")
	check(current_scene.Terms.rank("tough")==1 and Terms.active==launch_choice and Terms.danger==total,"terms retained on restore")
	check(current_scene.traps.rearm.get(reset_cell,0)>81 and current_scene.traps.spent.has(reset_cell),"plate timer restored")
	check(before==stock(),"same box contents on load")
	await test_abandon_and_hardcore()
	unload_current_scene()
	await create_timer(0.5).timeout
	for path in [Build.storage_path,Progress.storage_path,Presets.path()]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("ALERT START ",checks," checks ",errors," errors")
	quit(int(errors>0))

func test_abandon_and_hardcore() -> void:
	var menu = current_scene.get_node("Overlay/Location/PauseMenu")
	check(menu.open_menu() and not menu.save_button.disabled, "normal run can save")
	await process_frame
	click(menu.term_button)
	await process_frame
	var view=menu.get_node("TermsMenu")
	check(view.viewing and view.selected==current_scene.Terms.active and view.preset_button==null,"pause shows clauses without presets")
	view.toggle("capacity",2)
	check(view.selected.capacity==1,"pause clauses are read only")
	click(view.start)
	await process_frame
	await process_frame
	click(menu.abandon)
	await process_frame
	check(menu.confirmation.visible and menu.cancel_abandon.has_focus(), "abandon defaults to cancel")
	menu_key(KEY_ESCAPE)
	await process_frame
	check(menu.home.visible and menu.abandon.has_focus() and paused, "back cancels abandonment")
	click(menu.abandon)
	await process_frame
	click(menu.confirm_abandon)
	await scene_changed
	await create_timer(0.5).timeout
	check(not paused and not FileAccess.file_exists(Progress.storage_path), "return without settlement")
	var home = current_scene
	check(home.player.bed.on_surface and home.player.posture==home.Actor.Posture.SUPINE,"rescue returns to bed")
	check(home.player.body.is_worn(&"armbinder") and not home.player.body.is_worn(&"suit"),"live alert 85 advances to reinforced sleeve")
	home.hub.depart()
	check(not home.hub.visible,"bound character cannot depart")
	# Isolate the next opening's preset checks from the rescue scenario.
	remove_meta(home.Passage.rescue_key())
	change_scene_to_file(home.Passage.HOME)
	await scene_changed
	home = current_scene
	home.hub.depart()
	await process_frame
	var terms = home.hub.get_node("TermsMenu")
	check(terms.alert==80 and not terms.hard.disabled and not terms.hardcore and terms.selected==launch_choice,"previous departure restored after loading and abandoning")
	check(home.hub.presets.entries.slot3.selected.echo==2,"auto save keeps manual presets")
	terms.set_alert(40)
	click(terms.hard)
	check(terms.hardcore,"hardcore at medium threshold")
	terms.set_alert(30)
	check(terms.hard.disabled and not terms.hardcore,"lowering alert clears mode")
	terms.set_alert(70)
	check(not terms.hard.disabled and not terms.hardcore,"high alert still opt-in")
	click(terms.hard)
	terms.set_alert(40)
	check(terms.hardcore and terms.selected.has("capacity") and terms.selected.get("sleeve")==2,"previous rules after alert edit")
	click(terms.clear)
	check(terms.selected.is_empty() and Presets.new().entries.last.selected==launch_choice,"clearing draft does not overwrite previous launch")
	terms.toggle("elite",1)
	terms.set_alert(30)
	check(not terms.hardcore and terms.selected.is_empty(),"lower alert removes elite repair and hardcore")
	terms.set_alert(40)
	click(terms.panel.get_node("Hard"))
	terms.toggle("chase",3)
	check(terms.summary.total==70.5 and terms.summary.quality.text=="14 / 20","hardcore adds 40 before step")
	check(terms.summary.rates[2].text=="22.54%","hardcore media preview")
	check(not terms.start.disabled,"fractional total allows departure")
	terms.toggle("slow",1)
	check(not terms.start.disabled and terms.summary.total==71,"two fractional clauses allow departure")
	terms.toggle("slow",0)
	click(terms.start)
	await scene_changed
	await physics_frame
	check(current_scene.hardcore and current_scene.initial_alert == 40 and Terms.danger==3.5, "hardcore launched with half point")
	current_scene.get_node("PatrolEncounter").change_alert(-5)
	check(not State.blocked(current_scene).is_empty() and State.capture(current_scene).is_empty(), "no snapshot after alert falls")
	menu = current_scene.get_node("Overlay/Location/PauseMenu")
	check(menu.open_menu() and menu.save_button.disabled and not menu.load_button.disabled, "hardcore disables save only")
	menu._open_saves(true)
	check(menu.panel.visible, "direct save menu blocked")
	await process_frame
	click(menu.abandon)
	await process_frame
	click(menu.cancel_abandon)
	await process_frame
	check(menu.home.visible and menu.save_button.disabled, "cancel keeps hardcore")
	click(menu.abandon)
	await process_frame
	click(menu.confirm_abandon)
	await scene_changed
	check(not paused and not AlertRules.hardcore_requested and not FileAccess.file_exists(Progress.storage_path), "abandon clears mode without settlement")
	var remembered: Dictionary = Presets.new().entries.last
	check(remembered.hardcore and remembered.alert==40 and remembered.selected=={"chase":3},"hardcore remembered for next departure only")
