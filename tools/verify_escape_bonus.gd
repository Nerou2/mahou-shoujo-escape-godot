extends SceneTree

const Catalog := preload("res://items/catalog.gd")
const Progress := preload("res://player/escape_progress.gd")
const Bonus := Progress.Bonus
const Kind := Bonus.Binding.Kind
const Gate := preload("res://factory/gate_rules.gd")
const Loot := preload("res://factory_loot.gd")
var errors := 0

func _initialize():
	run.call_deferred()

func check(ok:bool,label:String):
	if not ok:
		errors += 1
		push_error(label)

func shot(label:String):
	await process_frame
	await process_frame
	if OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(label+".png"))

func check_custody_payout():
	var profile := Progress.new()
	profile.credit = Progress.LIMIT
	var cargo := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	cargo.tiers = [1,1,0]
	cargo.relics.append(Catalog.make(&"orb"))
	# 4 from documents, 10 from the item and 9 from alert. Round only once.
	for pair in [[0,23],[1,25],[2,27],[3,29],[4,32],[5,34],[9,34]]:
		cargo.custody_count = pair[0]
		var award := profile.coin_reward(cargo,90)
		check(award.base_coins == pair[1] and award.total == floori(pair[1]*0.75) and award.custody_bonus == pair[1]-23,"custody: payout "+str(pair))
	cargo.tiers = [0,0,0]
	cargo.relics.clear()
	check(profile.coin_reward(cargo,0).total == 0,"custody: no flat award")

func check_income_carry():
	var profile := Progress.new()
	var cargo := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	check(Progress.valid_archive(profile.archive) and profile.coin_income(100)==Vector2i(75,0),"income: legacy archive, 100 becomes 75")
	for invalid in [-1,4,1.5]:
		check(not Progress.valid_archive(profile.archive.merged({"coin_quarters":invalid},true)),"income: invalid carry "+str(invalid))
	profile.run_id = "first"
	check(profile.bank(0,{},cargo,10) and profile.archive.coins==0 and profile.archive.coin_quarters==3,"income: keep fractional first coin")
	var stale := Progress.new()
	stale.run_id = "failed"
	var base := 1
	for i in 11:
		profile = Progress.new()
		profile.run_id = "income_%d" % i
		var alert := 90
		base += 9
		var quote := profile.coin_reward(cargo,alert)
		check(quote==profile.coin_reward(cargo,alert),"income: preview is stable")
		var before: int = profile.archive.coins
		check(profile.bank(0,{},cargo,alert) and profile.archive.coins==before+quote.total,"income: quote matches payout")
		check(profile.archive.coins==floori(base*0.75) and profile.archive.coin_quarters==base*3%4,"income: carry after reload "+str(i))
	check(not stale.bank(0,{},cargo,10) and stale.archive.coin_quarters==3 and stale.archive.coins==0,"income: stale write cannot spend carry")
	check(Progress.new().archive.coins==75,"income: 100 across multiple shipments becomes 75")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))

func check_coin_curve():
	for pair in [[0,0],[69,69],[70,70],[71,70],[72,71],[129,99],[130,100],[134,100],[135,101],[140,102],[210,116],[235,121],[300,134]]:
		check(Progress.escape_coins(pair[0])==pair[1],"coin curve: "+str(pair))
	var profile := Progress.new()
	profile.run_id = "level"
	check(profile.bank(Progress.LIMIT),"coin curve: max level")
	profile.run_id = "iron_and_escape"
	var cargo := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	cargo.tiers = [0,0,13]
	cargo.custody_count = 5
	check(profile.defeat_iron()==1 and profile.archive.coins==7 and profile.archive.coin_quarters==2,"coin curve: immediate boss payout")
	var report := preload("res://factory/escape_report.gd").new()
	root.add_child(report)
	report.present(profile,cargo,100,0,true)
	check(report.coins==87 and profile.archive.coins==7 and profile.archive.coin_quarters==2,"coin curve: preview")
	report.present(profile,cargo,100,0,false)
	var copy := Progress.new()
	copy.run_id = profile.run_id
	var row := copy.settlement(copy.run_id)
	check(report.saved and row.coins==87 and row.base_coins==116 and row.coin_carry==2 and copy.archive.coins==94,"coin curve: independent boss payout")
	check(row.custody_bonus==70 and row.gross_coins==210,"coin curve: custody before conversion")
	check(Progress.income_formula(row)=="210 → 116 × 75% + 0.5","coin curve: receipt uses the original carry")
	report.present(copy,cargo,100,0,false)
	check(report.coins==0 and copy.defeat_iron()==0 and copy.archive.coins==94 and copy.archive.coin_quarters==2,"coin curve: no replay payout")
	report.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))

func check_miracle_escape():
	var stage = load("res://pixel_top/factory_top.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var p = stage.player
	var body = p.body
	var bag = p.inventory
	var patrol = stage.get_node("PatrolEncounter")
	var menu = stage.get_node("Overlay/Location/PauseMenu")
	var panel = stage.get_node("Overlay/Location").console
	var gate := Gate.new()
	for slot in body._worn.keys(): body.remove_binding(slot)
	# This fixture needs two leather belts even if the generated run uses rope.
	body.primary_family = Bonus.Binding.Family.LEATHER
	patrol.alert.value = 100
	stage.hardcore = true
	body.equip_binding(&"wrist",Kind.HANDCUFFS)
	body.equip_binding(&"mid_thigh",Kind.BELT,false,true)
	body.equip_binding(&"sole",Kind.FINE_BELT,false,true)
	body.equip_binding(&"mouth",Kind.BALL_GAG)
	body.equip_binding(&"nipples",Kind.VIBRATION_RING)
	check(body.is_worn(&"mid_thigh") and body.is_worn(&"sole"), "miracle: both leather restraints fitted before gate check")
	var wrist = body.binding_at(&"wrist")
	var reward := Bonus.new(p,100,true)
	check(reward.coins > 0 and body.shackle_strength_penalty() == 1 and p.has_motors(), "miracle: initial effects")
	check(gate.status(Gate.Rule.LEGS,p,patrol,&"") == Gate.Status.PASS and gate.status(Gate.Rule.NO_CUFFS,p,patrol,&"") == Gate.Status.FAIL, "miracle: initial gate conditions")
	p.build.progress.tapes[&"miracle"] = 6
	for rank in [1,2,3]:
		if rank == 3:
			body.fit_iron_suit()
			check(body.sealed_suit and not body.can_wear_garter(), "miracle: suit blocks garter before transformation")
		check(p.build.choose_rank(&"miracle",rank), "miracle: choose rank")
		stage.miracle.transform_now(false)
		stage.miracle._end_intro()
		var preview := Bonus.new(p,100,true)
		check(body.miracle_rank == rank and preview.rows.is_empty() and preview.gross == 0 and preview.coins == 0, "miracle: no reward at rank " + str(rank))
		check(not body.restraint_total() and not body.worn_restraints and not body.restraint_count and body.active_effects.is_empty(), "miracle: effective counts")
		check(panel.worn_grid.slots.is_empty() and body.inspection_snapshot().is_empty() and body.inspection_locks().is_empty(), "miracle: panel and inspection agree")
		check(not body.shackle_strength_penalty() and not body.landing_stimulus() and not p.has_motors() and not body.thigh_storage_site(), "miracle: equipment effects suspended")
		for rule in [Gate.Rule.LEGS,Gate.Rule.LOCKED,Gate.Rule.WRISTS,Gate.Rule.MOUTH,Gate.Rule.CUSTODY]:
			check(gate.status(rule,p,patrol,&"") == Gate.Status.FAIL, "miracle: no binding satisfies " + str(rule))
		for rule in [Gate.Rule.FREE_HANDS,Gate.Rule.FREE_FEET,Gate.Rule.NO_CUFFS]:
			check(gate.status(rule,p,patrol,&"") == Gate.Status.PASS, "miracle: free at gate " + str(rule))
		if rank < 3:
			stage.miracle.finish()
			check(wrist == body.binding_at(&"wrist") and body.shackle_strength_penalty() == 1 and p.has_motors() and Bonus.new(p,100,true).coins == reward.coins, "miracle: same gear and reward on expiry")
	var hand := Gate.Slot.LEFT_HAND
	var height: int = p.held_height(hand)
	bag.select(hand)
	check(bag.receive(Loot.garter(),hand,height,height) and p.equip_garter(), "miracle: suit no longer blocks garter")
	check(p.escape.start(&"thigh_root",Bonus.Binding.Method.UNTIE), "miracle: begin removing garter under suit")
	p.escape.advance(10.0)
	check(not bag.garter and not body.wears_garter() and body.sealed_suit, "miracle: only the garter was removed")
	var garter := Loot.garter()
	check(bag.receive(garter,hand,height,height) and p.equip_garter() and bag.garter == garter, "miracle: wear garter while immune")
	check(body.thigh_storage_site() == &"thigh_root" and body.restraint_total() == 1 and body.worn_restraints == 0, "miracle: only garter remains")
	check(panel.worn_grid.slots == [&"thigh_root"] and body.inspection_snapshot().keys() == [&"thigh_root"] and body.inspection_locks().keys() == [&"thigh_root"], "miracle: garter visible to panel and inspection")
	check(not body.equip_wand() and not body.is_worn(Bonus.Binding.WAND), "miracle: garter exception does not admit gear")
	for i in 2:
		check(bag.receive(Loot.document(i),hand,height,height) and p.move_thigh(hand,Gate.Inventory.THIGH_START), "miracle: stash and merge papers")
	check(bag.receive(Loot.document(0),hand,height,height) and bag.thighs[0].quantity == 2, "miracle: carry an extra file")
	check(gate.status(Gate.Rule.EMPTY,p,patrol,&"") == Gate.Status.FAIL, "miracle: gate still checks inventory")
	menu.open_menu()
	check(menu.estimate.text.contains("+0 "), "miracle: pause preview")
	menu._resume()
	stage._finish_escape()
	var report = stage.report
	report._finish_gain()
	check(report.saved and report.paid_bonus == 0 and report.cargo.bonus.rows.is_empty(), "miracle: no bonus in settlement")
	check(report.cargo.count == 3 and report.coins == 7, "miracle: keep hand, garter and alert reward")
	var history := Progress.new().settlement(p.build.progress.run_id)
	check(history.get("bound",-1) == 0 and history.get("bonus",[]).size() == 2 and history.get("tiers") == report.cargo.tiers, "miracle: saved summary without hidden gear")
	unload_current_scene()
	paused = false
	await process_frame

func run():
	Progress.storage_path="user://bonus_test_%d.cfg" % OS.get_process_id()
	check_custody_payout()
	check_income_carry()
	check_coin_curve()
	for pair in [[0,0],[9.99,9],[10,10],[12,11],[30,20],[42,23],[90,35]]:
		check(Bonus.payout(pair[0])==pair[1],"payout "+str(pair))
	for pair in [[19,1],[20,1.15],[40,1.3],[70,1.5],[90,1.75],[100,2]]:
		check(Bonus.factor(pair[0])==pair[1],"alert "+str(pair))
	var stage = load("res://pixel_top/factory_top.tscn").instantiate()
	root.add_child(stage)
	current_scene=stage
	await physics_frame
	var p=stage.player
	var balance: int = p.build.progress.archive.coins
	var body=p.body
	body.primary_family=Bonus.Binding.Family.LEATHER
	for slot in body._worn.keys(): body.remove_binding(slot)
	check(Bonus.new(p,100,true).coins==0,"unbound")
	body.equip_binding(&"mouth",Kind.MOUTH_PLUG)
	var core := Bonus.Binding.PLUG_CORE
	check(body.is_worn(core) and p.escape.can_untie(&"mouth") and Bonus.new(p,100,true).rows.is_empty(),"plug: core alone never awards coins")
	check(body.add_lock(&"mouth"),"plug: lock the outer piece")
	var plug_reward := Bonus.new(p,0,false)
	check(plug_reward.rows.size()==1 and plug_reward.subtotal==3.75 and plug_reward.coins==3,"plug: score only the locked body")
	body.remove_binding(core)
	check(body.binding_at(&"mouth").has_lock and Bonus.new(p,0,false).rows==plug_reward.rows,"plug: unchanged locked body reward without core")
	body.remove_binding(&"mouth")
	body.equip_binding(&"mid_thigh",Kind.BELT)
	var item=body.binding_at(&"mid_thigh")
	check(p.escape.can_untie(&"mid_thigh") and Bonus.new(p,100,true).rows.is_empty(),"direct removal")
	item.has_lock=true
	check(Bonus.new(p,0,false).subtotal==1.875,"locked tight belt")
	item.slip_durability=item.slip_max_durability*0.2
	check(Bonus.new(p,0,false).subtotal==0.3125,"weaker track")
	item.set_fit(1)
	body.equip_binding(&"armbinder",Kind.REINFORCED_ARMBINDER,false,true)
	p.inventory.pockets[0]=stage.report.Loot.stocked("knife/4")
	check(Bonus.new(p,0,false).rows.size()==4,"sleeve, two bands and thigh")
	for site in [&"mid_calf",&"above_knee",&"below_knee",&"ankle"]:
		body.equip_binding(site,Kind.BELT,false,true,true)
	stage.hardcore=true
	stage.get_node("PatrolEncounter").alert.value=90
	var reward=Bonus.new(p,90,true)
	check(reward.gross==reward.subtotal*1.75*1.5,"hardcore before diminishing returns")
	var menu=stage.get_node("Overlay/Location/PauseMenu")
	stage.custody_count = 6
	menu.open_menu()
	check(menu.estimate.text.contains("+%d " % reward.coins),"estimate")
	check(menu.estimate.text.contains("×1.5"),"custody: pause shows capped multiplier")
	await shot("pause")
	menu._resume()
	stage._finish_escape()
	var report=stage.report
	report._finish_gain()
	check(report.paid_bonus==reward.coins and report.saved,"same reward")
	var total := floori((reward.coins+9)*1.5)
	var net := floori(Progress.escape_coins(total)*0.75)
	check(Progress.new().archive.coins==balance+net and report.coins==net,"custody: all escape coins multiplied once")
	check(menu.estimate.text.contains("+%d 魔法币" % net),"custody: pause matches actual deposit")
	var history := Progress.new().settlement(p.build.progress.run_id)
	check(history.custody_count==6 and history.custody_bonus==total-reward.coins-9,"custody: history separates extra coins")
	check(history.get("hard")==true and history.get("alert")==90 and history.get("bound")==reward.coins and history.get("bonus",[]).size()==reward.rows.size()+2,"escape history bonus breakdown")
	await shot("report")
	report.bound_button.pressed.emit()
	check(report.expanded and report.showing_bonus,"open breakdown")
	await shot("details")
	check(report._limit()>0 and not report.following.disabled,"next page available")
	report.following.pressed.emit()
	await create_timer(0.5).timeout
	check(report.tape_scroll.scroll_vertical>0,"scroll reward list")
	report.detail.pressed.emit()
	check(not report.expanded and report.bound_button.visible,"close breakdown")
	report.detail.pressed.emit()
	await process_frame
	check(report.expanded and not report.showing_bonus and report.item_rows==1 and report.tapes.get_child(0).visible and not report.tapes.get_child(1).visible,"inventory separate")
	report.detail.pressed.emit()
	var profile=p.build.progress
	check(profile.coin_reward(report.cargo,90).total==0,"no repeat")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))
	unload_current_scene()
	paused=false
	await create_timer(0.2).timeout
	await check_miracle_escape()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))
	print("BONUS ",errors," failures")
	quit(int(errors>0))
