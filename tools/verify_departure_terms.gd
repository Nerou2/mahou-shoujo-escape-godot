extends "res://tools/verify_touch.gd"

const Terms := State.Terms
const Alert := State.Alert
const Build := preload("res://player/talent_build.gd")
const Inventory := preload("res://player/inventory.gd")
const Setup := preload("res://factory/terms_menu.gd")
const Left := Inventory.Slot.LEFT_HAND
var Pocket := Inventory.Slot.size()
const OLD := {"recharge":2,"floor":4,"effort":5,"rest":5,"tough":5,"signal":1,"mark":1,"buildup":2}

func departure() -> void:
	var build := Build.new(false)
	build.points = Vector3i.ZERO
	build.skills.clear()
	build.loadout.clear()
	var rules := Alert.new()
	rules.configure_departure(build,73)
	for variant in [2,3]:
		var choice := {"k9_mode":variant,"weak":4,"clumsy":4,"harness":1,"grade":2,"finger":1,"mask":1,"snug":3,"repeat":1}
		rules.prune(choice)
		check(choice=={"k9_mode":variant} and Terms.points(choice)==0,"K9: no duplicate opening points")
	for variant in [2,3]:
		var masks := {}
		var restored := Alert.new()
		restored.value = 90
		rules.value = 90
		for seed_value in 16:
			rules.configure_departure(build,seed_value)
			var check_set := {"k9_mode":variant,"padlocks":3,"extra":3}
			rules.prune(check_set)
			var locks := rules.lock_count(check_set,3)
			masks[locks] = true
			check(check_set.has("extra") and check_set.has("padlocks")==(locks>0),"K9: actual high-alert slots")
			for key in check_set:
				check(restored.unavailable(key,check_set[key],check_set).is_empty(),"K9: valid on restore")
		check(masks.size()>=2,"K9: both mask rolls covered")
	rules.value = 0
	var choice := {"no_cargo":1,"tamper":1,"weak_start":2,"shock_detection":1}
	rules.prune(choice)
	check(choice.is_empty(),"no cargo, initial collar, early visit or projection")
	build.points = Vector3i(1,2,0)
	build.skills = {&"power":1,&"projection":3}
	build.progress.archive.stock[Build.Progress.Pool.stock_key(Build.Progress.Pool.COMMON[0])] = 1
	rules.configure_departure(build,73)
	check(not rules.unavailable("tamper",1,{}).is_empty(),"missing decoy spell")
	build.loadout.append(Build.DECOY)
	rules.configure_departure(build,73)
	choice = {"weak":4,"clumsy":4,"no_cargo":1,"tamper":1,"early":1,"weak_start":2}
	rules.prune(choice)
	check(choice=={"weak":2,"clumsy":2,"no_cargo":1,"tamper":1,"early":1,"weak_start":2},"stat limits, stock and learned decoy")
	build.skills[&"projection"] = 2
	rules.configure_departure(build,73)
	check(not rules.unavailable("tamper",1,{}).is_empty(),"lower effective projection rank")
	for alert in [0,20,40]:
		rules.value=alert
		for i in 100:
			rules.configure_departure(build,2*i+1)
			choice={"padlocks":3}
			rules.prune(choice)
			check(choice=={"padlocks":1} and rules.lock_count(choice,1)==1,"single rope lock %d/%d"%[alert,i])
	rules.value = 0
	rules.configure_departure(build,73)
	check(rules.unavailable("snug",1,{}).is_empty(),"regular gear can still tighten")
	rules.value = 100
	choice = {"early_iron":2}
	rules.prune(choice)
	check(choice.is_empty(),"already awake")
	var menu := Setup.new()
	menu.opening_seed = 73
	menu.build = build
	menu.presets = preload("res://factory/terms_presets.gd").new()
	root.add_child(menu)
	var row := {"stats":Label.new(),"names":Label.new()}
	var preset := {"selected":{"padlocks":3,"tamper":1},"alert":20,"hardcore":false}
	menu._describe_preset(row,preset)
	check(row.stats.text.contains("危险值 13　") and row.names.text=="严格上锁" and menu.rules.value==0 and preset.selected.padlocks==3,"preset preview matches the applicable selection without changing the draft")
	row.stats.free()
	row.names.free()
	menu.page(7)
	menu.toggle("padlocks",1)
	check(menu.options.padlocks.more.disabled and menu.options.padlocks.desc.text.contains("1 件"),"only one distinct lock tier")
	menu.toggle("early",1)
	menu.toggle("weak_start",2)
	menu.page(-1)
	menu.toggle("early",0)
	check(not menu.options.has("weak_start") and menu.selected=={"padlocks":1},"dependent review rows removed")
	menu.free()

func legacy() -> void:
	check(Terms.valid(OLD,true) and not Terms.valid(OLD),"former limits only for earlier saves")
	var progress := Build.new(false).progress
	var previous := {"terms":{"floor":2,"effort":3},"danger":123.5}
	progress._record_clear(previous)
	check(progress.cleared_term_level("floor")==1 and progress.cleared_term_level("effort")==2,"old tiers by effective strength")
	check(progress.cleared_term_level("floor",true)==2 and progress.best_danger()==123.5 and previous.terms.floor==2,"original result intact")
	progress._record_clear({"terms":{"floor":2},"term_revision":Terms.REVISION,"danger":82.0})
	check(progress.cleared_term_level("floor")==2 and progress.best_danger()==123.5,"new tier clear")
	Terms.install(OLD,{"buildup":4},true)
	var rules := Alert.new()
	rules.configure_departure(Build.new(false),75)
	rules.lock_count({"k9_mode":2},1)
	check(Terms.old_run() and Terms.active==OLD and Terms.count("buildup")==4,"K9 preview preserves legacy runtime")
	check(Terms.factor("effort")==1.0 and Terms.factor("floor")==0.8 and Terms.factor("buildup")==0.05,"former factors")
	check(Terms.use("buildup") and not Terms.use("buildup"),"old cap")
	check(Terms.for_new_run(OLD,true)=={"floor":2,"effort":3,"rest":4,"tough":3,"buildup":2},"retired terms do not reappear in a new draft")
	var menu := Setup.new()
	menu.viewing = true
	menu.build = Build.new(false)
	menu.selected = Terms.active.duplicate()
	root.add_child(menu)
	check(menu.summary.total==Terms.danger and menu.options.has("recharge") and menu.options.floor.desc.text.contains("80%"),"earlier run shows former tiers")
	menu.free()
	Terms.install({"buildup":2})
	for i in 5: Terms.use("buildup")
	var meter := preload("res://player/pleasure.gd").new()
	meter.gain(10.0)
	check(Terms.count("buildup")==3 and is_equal_approx(meter.value,12.4),"three additive eight-percent gains")
	Terms.install()

func field(stage) -> void:
	var actor = stage.player
	var bag: Inventory = actor.inventory
	var cues := []
	actor.noise_made.connect(func(cue, _origin): cues.append(cue))
	Terms.install({"pocket_echo":2})
	actor.mana = 40
	var hand_height: int = actor.held_height(Left)
	check(bag.receive(stage.Loot.document(0),Left,hand_height,hand_height) and actor.move_pocket(Left,Pocket),"deposit document")
	check(cues.is_empty() and not actor.move_pocket(Left,Pocket),"failed repeat silent")
	actor._advance_cooldowns(9.0)
	check(bag.receive(stage.Loot.document(0),Left,hand_height,hand_height) and bag.pockets[0].quantity==2 and cues.is_empty(),"auto stack silent")
	actor._advance_cooldowns(1.0)
	check(actor.move_pocket(Pocket,Left) and cues.is_empty(),"auto stack did not extend window")
	bag.pockets[0] = stage.Loot.recording(&"sense",1)
	check(actor.move_pocket(Left,Pocket) and cues==[actor.NoiseCue.POCKET_LARGE],"exchange makes exactly one loud sound")
	actor._advance_cooldowns(10.0)
	Terms.install({"pocket_echo":1})
	actor.move_pocket(Left,Pocket)
	actor._advance_cooldowns(9.9)
	check(actor.move_pocket(Pocket,Left) and cues==[actor.NoiseCue.POCKET_LARGE,actor.NoiseCue.POCKET],"medium volume")
	Terms.install({"permanent_mark":1,"chest":2})
	var plates = stage.traps
	check(plates.Kind.MARK not in plates._chain_choices(plates.Kind.ALARM),"no duplicate mark")
	actor.body.equip_binding(State.Binding.SUIT_FRONT,State.Binding.Kind.LATEX_SUIT_II)
	var choices: Array = plates._chain_choices(plates.Kind.ALARM)
	check(plates.Kind.ALARM not in choices and plates.Kind.STIMULUS not in choices and plates.Kind.BIND not in choices and plates.Kind.HEELS not in choices,"blocked secondary traps")
	for box in stage.containers:
		if box.room==stage.Rooms.START or box.kind=="safe" or box.passcode or not box.searchable or box.loot.any(func(item):return item.key_for!=&""): continue
		var door = box.door
		if not door or door.opened or box.opened_once: continue
		while true:
			var before: int = stage.drop_rng.state
			if stage.drop_rng.randf()<0.2:
				stage.drop_rng.state=before
				break
		cues.clear()
		door.opened=true
		check(Terms.count("chest")==1 and cues==[actor.NoiseCue.BRACE_LARGE],"sealed gear triggers one loud latch")
		door.opened=false
		door.opened=true
		check(Terms.count("chest")==1 and cues.size()==2,"reopening only plays normal sound")
		break
	check(Terms.count("chest")==1,"found a test container")
	Terms.install()

func run() -> void:
	departure()
	legacy()
	set_meta(Terms.DRAFT_SEED,73)
	change_scene_to_file(State.Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	field(current_scene)
	unload_current_scene()
	await process_frame
	print("DEPARTURE TERMS ",checks," checks ",errors," errors")
	quit(int(errors>0))
