extends "res://tools/touch_input.gd"

const Catalog := preload("res://items/catalog.gd")
const Menu := preload("res://factory/archive_menu.gd")
const Build := preload("res://player/talent_build.gd")
const State := preload("res://factory/run_state.gd")
const Slots := preload("res://factory/save_slots.gd")
const Report := preload("res://factory/escape_report.gd")
const Progress := Menu.Profile
const Pool := Menu.Pool
const Loot := Menu.Loot
var failures := 0
var checks := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		push_error("Archive: "+label)
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func rates() -> void:
	check(Pool.rarity(72,0,60)==4 and Pool.rarity(73,0,659)==5 and Pool.rarity(73,0,660)==4,"gold ramp")
	check(Pool.rarity(0,7,570)==3 and Pool.rarity(0,8,5669)==4 and Pool.rarity(0,9,9999)==4,"purple ramp")
	check(Pool.rarity(89,9,9999)==5,"gold takes precedence")
	var rng := RandomNumberGenerator.new()
	rng.seed = 129678
	var a := Pool.initial()
	a.five = 89
	a.four = 9
	a.tape_due = true
	a.choice_due = true
	check(Pool.roll(a,rng).id == Pool.CHOICE and a.four==10 and not a.choice_due,"gold guarantee")
	var deferred := Pool.roll(a,rng)
	check(deferred.stars==4 and (deferred.id in Menu.Skills.UNCOMMON or deferred.id==Pool.COMMON_CHOICE) and a.four==0 and not a.tape_due,"deferred purple")
	var counts := [0,0,0]
	var longest := 0
	var since := 0
	var violations := 0
	var seen := {}
	var nonfeatured := 0
	var cards := [0,0]
	var purple := [0,0,0]
	for i in 300000:
		var due: bool = a.choice_due
		var r := Pool.roll(a,rng)
		seen[r.id] = true
		if r.stars==5 and r.id!=Pool.CHOICE:
			nonfeatured += 1
			if not a.choice_due: violations += 1
			if r.id in Pool.CARDS: cards[Pool.CARDS.find(r.id)] += 1
		elif r.id in Pool.CARDS: violations += 1
		if r.stars == 4:
			var kind := 0 if r.id == Pool.COMMON_CHOICE else (1 if r.id in Menu.Skills.UNCOMMON else 2)
			purple[kind] += 1
			if kind == 2 and r.id not in Pool.UNCOMMON: violations += 1
		elif r.id == Pool.COMMON_CHOICE or r.id in Menu.Skills.UNCOMMON: violations += 1
		counts[r.stars-3] += 1
		since = since+1 if r.stars==3 else 0
		longest = maxi(longest,a.five)
		if since>=10 or (due and r.stars==5 and r.id!=Pool.CHOICE) or a.tape_due: violations+=1
	check(longest<90 and not violations,"hard pity and guarantee transitions")
	check(seen.has_all(Pool.COMMON+Pool.UNCOMMON+Menu.Skills.UNCOMMON+Menu.Skills.RARE+Pool.CARDS+[Pool.CHOICE,Pool.COMMON_CHOICE]),"all prizes reachable")
	for kind in 3:
		check(absf(float(purple[kind])/counts[1] - [0.1,0.1,0.8][kind]) < 0.01,"four-star prize share %d" % kind)
	print("Four-star common choice, uncommon tape, supply: ",purple)
	check(counts[1] in range(36500,41600) and counts[2] in range(4500,5100),"aggregate rates")
	for n in cards:
		check(absf(float(n)/nonfeatured-.25)<.035,"each room card takes a quarter of nonfeatured gold")
	print("300k pulls: ",counts," max gap ",longest+1," cards ",cards," out of ",nonfeatured)
	var guaranteed := [0,0]
	violations = 0
	for i in 10000:
		a.four = 9
		a.five = 0
		a.tape_due = true
		var prize := Pool.roll(a,rng)
		if prize.stars == 5:
			if not a.tape_due: violations += 1
			continue
		if prize.stars != 4 or a.tape_due: violations += 1
		if prize.id == Pool.COMMON_CHOICE: guaranteed[0] += 1
		elif prize.id in Menu.Skills.UNCOMMON: guaranteed[1] += 1
		else: violations += 1
	check(violations == 0,"legacy guarantee survives gold and pays out once on purple")
	check(guaranteed[0] > 0 and absf(float(guaranteed[0]) / (guaranteed[0]+guaranteed[1]) - 0.5) < 0.02,"legacy tape split")
	# The table's weight decides which item of a rarity wins; stars, recordings and cards stay pull for pull.
	# Every listed prize is set to the same weight first, so the expected share holds whatever the shipped ones are.
	var kept: Dictionary = Catalog._rows
	var runs: Array = []
	for weight in [1000,9000]:
		var tilted: Dictionary = kept.duplicate(true)
		for names: Array in [Pool.COMMON,Pool.UNCOMMON]:
			for id in names: tilted[id]["weight"] = 1000
			tilted[names[1]]["weight"] = weight
		Catalog._rows = tilted
		rng.seed = 40517
		var data := Pool.initial()
		runs.append(range(40000).map(func(_i): return Pool.roll(data,rng)))
	Catalog._rows = kept
	var items: Array = Pool.COMMON+Pool.UNCOMMON
	var rest: Array = runs.map(func(run): return run.map(func(r): return [r.stars,&"item" if r.id in items else r.id]))
	check(rest[0]==rest[1],"weights leave stars, recordings and cards as they were")
	for tier in [1,2]:
		var names: Array = [Pool.COMMON,Pool.UNCOMMON][tier-1]
		var won: Array = runs[1].filter(func(r): return r.id in names)
		var expected := 9000.0/(9000+1000*(names.size()-1))
		var share := float(won.filter(func(r): return r.id==names[1]).size())/won.size()
		check(absf(share-expected)<.03,"rarity %d item share follows its weight: %.3f, expected %.3f" % [tier,share,expected])

func economy() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("escape","credit",Progress.LIMIT-200)
	cfg.set_value("escape","tapes",{&"home":12,&"luck":6})
	cfg.save(Progress.storage_path)
	var p := Progress.new()
	p.run_id = "edge"
	var bag := Progress.Inventory.new()
	check(Catalog.template(&"wire").maximum_uses==2 and Loot.stocked("wire/1").remaining_uses==1 and Loot.stocked("wire/3")==null,"two uses per wire")
	check(Loot.stocked("picks/5").remaining_uses==1 and Loot.stocked("picks/8")==null,"six uses per pick set")
	for key in ["wire/2","picks/6","picks/7","wire/3/last","picks/8/last"]:
		check(Loot.stocked(key).remaining_uses==1,"legacy pick wear "+key)
	check(Loot.stocked("spring/4")==null and Loot.stocked("spring/3").remaining_uses==1,"four uses per spring")
	var limits := {"wire":2,"spring":4,"picks":6}
	for id in limits:
		var base: int = limits[id]
		var pick := Loot.stocked(id+"/1",4)
		check(pick.maximum_uses==base,"no trait at four dexterity")
		pick.apply_pick_limit(5)
		pick.apply_pick_limit(10)
		check(pick.maximum_uses==base+1 and pick.remaining_uses==base,"one extra use without stacking")
		pick.uses_spent=base
		bag.pockets.assign([pick])
		var stock := Progress.Cargo.new(bag,&"exit").supplies
		var last := Loot.stocked(stock.keys()[0])
		check(last and last.remaining_uses==1,"retain last bonus use in warehouse")
		last.use_once()
		check(last.remaining_uses==0,"last use is consumed")
	check(Loot.stocked("knife/1",10).maximum_uses==6 and Catalog.template(&"wire").maximum_uses==2,"unaffected tools and shared wire")
	var knife := Catalog.make(Catalog.ids("tool")[4])
	check(knife.maximum_uses==6 and Catalog.template(&"knife").maximum_uses==6,"six uses per knife")
	check(Loot.stocked("knife/6").remaining_uses==1 and Loot.stocked("knife/9").remaining_uses==1 and Loot.stocked("knife/10")==null,"legacy knife wear")
	check(Catalog.make(Catalog.ids("tool")[6]).maximum_uses==6 and Catalog.make(Catalog.ids("tool")[6]).effect_fraction==0.15,"six uses per leather shears")
	check(Loot.stocked("shears/6").remaining_uses==1 and Loot.stocked("shears/7").remaining_uses==1 and Loot.stocked("shears/8")==null,"legacy shears wear")
	knife.uses_spent = 4
	bag.pockets.assign([knife,Catalog.template(&"capsule").duplicate()])
	bag.thighs[0] = Catalog.make(&"master_key")
	bag.thighs[1] = Catalog.make(&"binding_key")
	bag._contents[0] = Catalog.make(Catalog.ids("paper")[0])
	bag._contents[1] = Catalog.make(Catalog.ids("paper")[2])
	bag._contents[2] = Catalog.make(Catalog.ids("paper")[4])
	bag._contents[3] = Catalog.access_card("test",&"exit")
	var cargo := Progress.Cargo.new(bag,&"exit")
	check(cargo.tiers==[1,1,1] and cargo.supplies.size()==4 and not cargo.supplies.has("exit/0"),"all inventory locations; no access cards")
	check(p.conversion(cargo,0)==[0,1,1] and p.conversion(cargo,100)==[1,1,1],"cap crossover")
	cargo.recordings = {&"home":3,&"wave":11,&"luck":2}
	var report := Report.new()
	root.add_child(report)
	report.present(p,cargo,0,0,true)
	check(p.archive.stock.is_empty() and p.archive.coins==0 and report.coins==9,"preview: 13 gross pays 9 without spending the carry")
	report.present(p,cargo,0,0,false)
	check(report.saved and report.coins==9 and p.archive.coins==9 and p.archive.shards==[2,2,2],"settlement and overflow")
	check(p.archive.stock.has("knife/4") and p.archive.stock.has("capsule/0"),"wear and capsule")
	report.free()
	var copy := Progress.new()
	copy.run_id = p.run_id
	check(copy.readable and copy.archive==p.archive and copy.bank(Progress.LIMIT,cargo.recordings,cargo),"reload settlement")
	check(copy.archive.coins==9 and copy.archive.stock["knife/4"]==1 and copy.archive.shards==[2,2,2],"one shipment across slots")
	check(not copy.choose(&"luck",false) and not copy.choose(&"toes",true),"prevent maxed and unowned redemptions")
	check(copy.choose(&"toes",false) and copy.choose(&"home",false)==false and copy.choose(&"eye",false) and copy.choose(&"current",false),"per-quality exchange")
	check(copy.archive.shards==[0,0,0] and copy.skill_level(&"toes")==1,"consume exactly two")
	check(p.draw_prizes(1).is_empty() and p.archive.coins==9,"stale writers cannot charge")
	# A fresh 5-coin shipment carries the previous 3/4 into its 3.75 award.
	copy.run_id = "draw_funds"
	var supplies := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	check(copy.bank(Progress.LIMIT,{},supplies,50) and copy.archive.coins==13,"carry survives reload and shard exchange before draws")
	check(not copy.withdraw(["knife/4","knife/4"],5) and not copy.withdraw(["unknown/0"],5),"reject excess")
	check(copy.draw_prizes(2).is_empty(),"no invalid count")
	var old := copy.archive.duplicate(true)
	old.version += 1
	check(not Pool.valid(old),"reject future archive")
	old = copy.archive.duplicate(true)
	old.shards = [-1,0,0]
	check(not Pool.valid(old),"reject negative balance")
	copy.archive.five = 89
	copy.archive.choice_due = true
	var menu := Menu.new()
	menu.profile = copy
	menu.view = Menu.View.BANNER
	root.add_child(menu)
	menu._pull(10)
	var disk := Progress.new()
	check(menu.view==Menu.View.REVEAL and disk.archive.coins==3 and disk.archive.vouchers>=1 and disk.archive.history[0].id==Pool.CHOICE and disk.archive.history.size()==10,"committed before reveal")
	check(menu.stage.grade==5 and menu.stage.awards.size()==10 and menu.stage.highlights.front().label=="自选券" and not disk.archive.history[0].has("icon"),"stage follows saved order without polluting draw history")
	menu._pull(1)
	menu.stage._process(2.16)
	menu._back()
	menu.stage.end()
	check(menu.view==Menu.View.RESULT and copy.archive.coins==3 and copy.archive.draws==10,"skip or double tap cannot charge")
	var tickets: int = copy.archive.vouchers
	check(not copy.choose(&"current",true) and copy.choose(&"lucid",true) and copy.archive.vouchers==tickets-1,"single-use rare choice")
	menu._pull(1)
	check(menu.stage.awards.size()==1 and menu.stage.impact==2.0,"single pull resets the reel")
	menu.stage._process(4.5)
	check(menu.view==Menu.View.RESULT and not menu.stage.sky_plane.visible,"normal finish restores result view")
	check(copy.archive.coins==2 and copy.archive.draws==11 and copy.draw_prizes(10).is_empty(),"single and insufficient funds")
	menu._open(Menu.View.HISTORY)
	check(menu.log_indices.size()==11 and menu.log_rows.get_child_count()==10 and menu.log_prev.disabled,"history newest page")
	press(menu.log_next)
	check(menu.log_page==1 and menu.log_rows.get_child_count()==1 and menu.log_next.disabled,"history final partial page")
	press(menu.filters[3])
	check(menu.log_page==0 and 0 in menu.log_indices and menu.log_next.disabled,"five star filter resets page and retains original index")
	for index in menu.log_indices:
		check(copy.archive.history[index].stars==5,"history filter excludes other grades")
	menu._back()
	check(menu.view==Menu.View.BANNER and copy.archive.draws==11,"history back does not spend")
	projector(menu)
	menu.free()
	var prev := Progress.storage_path
	Progress.storage_path = prev+"/bad"
	var bad := Progress.new(true)
	check(bad.draw_prizes(1).is_empty() and bad.archive.coins==80 and bad.archive.draws==0,"write failure rollback")
	Progress.storage_path = prev

func projector(menu: Menu) -> void:
	var before := menu.profile.archive.duplicate(true)
	var stage := menu.stage
	for id in Pool.COMMON:
		menu._reveal([{"id":id,"stars":3}])
		var icon: Texture2D = stage.awards[0].icon
		# The four framed tools keep their sheet frame; any other id falls back to its own icon.
		if Menu.ToolFrames.has(id):
			check(stage.grade==3 and icon is AtlasTexture,"projector tool %s"%id)
		else:
			check(stage.grade==3 and icon!=null and icon==Catalog.supply(id).icon,"projector tool %s"%id)
		stage._process(2.4)
		check(menu.view==Menu.View.REVEAL and stage.next_chime==0,"skip missed beats past single impact")
		stage._process(.61)
		check(menu.view==Menu.View.RESULT,"common finish")
	var ten := []
	for i in 10: ten.append({"id":&"wire","stars":3})
	ten[5] = {"id":&"knife","stars":4}
	menu._reveal(ten)
	stage._process(1.6)
	check(stage.grade==4 and stage.feature==5 and stage.next_chime==1,"first beat and four-star rewind target")
	stage._process(1.82)
	check(stage.next_chime==10 and stage.highlights.is_empty(),"catch up without replaying earlier sounds")
	stage._process(1.59)
	check(menu.view==Menu.View.RESULT,"four-star finish")
	ten[2] = {"id":Pool.CARDS[1],"stars":5}
	ten[9] = {"id":Pool.CHOICE,"stars":5}
	menu._reveal(ten)
	stage._process(4.1)
	check(stage.feature==2 and stage.spotlight==0 and stage.highlights.size()==2 and stage.highlights[0].card,"card spotlight first")
	stage._process(2.4)
	check(stage.spotlight==1 and not stage.highlights[1].card and menu.view==Menu.View.REVEAL,"second spotlight")
	stage._process(2.4)
	check(menu.view==Menu.View.RESULT and not stage.grade and menu.profile.archive==before,"projection has no economic effects")

func alert_rewards() -> void:
	var p := Progress.new()
	var cargo := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	var report := Report.new()
	root.add_child(report)
	var balance: int = p.archive.coins
	var expected := {0:0,9:0,10:1,19:1,89:8,90:9,99:9,100:10}
	var gross := 0
	for value in expected:
		p.run_id = "alert_%d" % value
		gross += expected[value]
		var award := floori(gross * .75) - balance
		report.present(p,cargo,value,0,true)
		check(report.alert_bonus==expected[value] and report.coins==award and p.archive.coins==balance,"preview at %d"%value)
		report.present(p,cargo,value,0,false)
		balance += award
		check(report.saved and report.alert_bonus==expected[value] and report.coins==award and p.archive.coins==balance,"alert before level cap at %d"%value)
		p = Progress.new()
		p.run_id = "alert_%d" % value
		report.present(p,cargo,100,0,false)
		check(report.coins==0 and p.archive.coins==balance,"loaded run cannot pay alert twice")
	p.run_id = "level_cap"
	check(p.bank(Progress.LIMIT),"reach cap")
	p.run_id = "files_and_alert"
	cargo.tiers = [1,1,1]
	report.present(p,cargo,89,0,false)
	check(report.saved and report.alert_bonus==8 and report.summary.gross_coins==22 and report.coins==17 and Progress.new().archive.coins==balance+17,"stack alert coins and files with prior half-coin")
	report.free()

func press(b: Button) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = b.get_global_rect().get_center()
	for down in [true,false]:
		event.pressed = down
		root.push_input(event,true)

func skin_up() -> void:
	const Skins := Pool.Skins
	var rng := RandomNumberGenerator.new()
	rng.seed = 97813
	var candidates := Skins.remaining({})
	var hits := 0
	var wrong := 0
	var misses := {}
	for i in 10000:
		var pool := Skins.counters({})
		pool.five = 89
		pool.up = Skins.SWIM
		var drop := Pool.roll(pool,rng,candidates)
		if drop.id == Skins.SWIM:
			hits += 1
			if pool.has("up") or pool.has("up_due"): wrong += 1
		else:
			misses[drop.id] = true
			if not pool.get("up_due",false): wrong += 1
			pool.five = 89
			if Pool.roll(pool,rng,candidates).id != Skins.SWIM or pool.has("up_due") or pool.has("up"): wrong += 1
	print("Skin UP gold hits: ",hits,"/10000")
	check(hits>4800 and hits<5200 and misses.size()==candidates.size()-1,"skin UP splits gold evenly, hits=%d" % hits)
	check(wrong==0,"skin UP guarantees exactly one gold after a miss")
	var last := Skins.counters({})
	last.up = Skins.HAT
	last.five = 89
	check(Pool.roll(last,rng,[Skins.HAT]).id==Skins.HAT and not last.has("up"),"sole remaining skin is guaranteed")
	var hidden := Pool.initial()
	hidden.skin_pool = Skins.counters(hidden)
	hidden.skin_pool.up = Skins.NUDE_TONE
	hidden.skin_pool.up_due = true
	hidden.skin_pool.five = 89
	Skins.healthy = true
	var safe := Pool.roll(hidden.skin_pool,rng,Skins.remaining(hidden))
	check(Pool.valid(hidden) and safe.id!=Skins.NUDE_TONE and Skins.target(hidden.skin_pool)==&"","device-hidden target stays unavailable")
	Skins.healthy = false
	check(Skins.target(hidden.skin_pool)==Skins.NUDE_TONE and hidden.skin_pool.up_due,"hidden UP guarantee restored")
	var a := Pool.initial()
	a.coins = 20
	a.skin_pool = Skins.counters(a)
	a.skin_pool.five = 89
	# Gold on pulls 1 and 5, with an off-target first gold.
	a.draw_id = "0000000000000000000000000000001c"
	var config := ConfigFile.new()
	config.set_value("escape","credit",0)
	config.set_value("escape","archive",a)
	config.save(Progress.storage_path)
	var stale := Progress.new()
	var menu := Menu.new()
	menu.view = Menu.View.BANNER
	root.add_child(menu)
	menu._switch_pool(true)
	await process_frame
	var at := menu.sheet.global_position + Vector2(565,663)
	finger(0,at,true)
	finger(0,at,false)
	await process_frame
	check(menu.view==Menu.View.SKIN_UP,"skin banner opens UP picker")
	at = menu.sheet.global_position + Vector2(546,362)
	finger(0,at,true)
	finger(0,at,false)
	await process_frame
	check(menu.view==Menu.View.BANNER and menu.cover_id==Skins.SWIM and Skins.target(Skins.counters(menu.profile.archive))==Skins.SWIM,"touch chooses UP and previews the target")
	menu.free()
	var p := Progress.new()
	check(p.archive.coins==20 and p.archive.skin_pool.five==89 and p.archive.skin_pool.draws==0,"selecting UP preserves coins and pity")
	check(not stale.select_skin_up(Skins.HAT) and not stale.archive.skin_pool.has("up"),"stale selection rolls back")
	var first := p.draw_prizes(1,true)
	check(first.size()==1 and first[0].id==Skins.OFFICE and p.archive.skin_pool.get("up_due",false),"skin UP miss persists")
	p = Progress.new()
	check(not p.select_skin_up(Skins.OFFICE) and not p.select_skin_up(&"invalid"),"cannot select owned or unknown skins")
	check(p.select_skin_up(&"") and p.select_skin_up(Skins.HAT) and p.archive.skin_pool.get("up_due",false),"change target retains guarantee")
	check(p.draw_prizes(1).size()==1 and p.archive.skin_pool.get("up_due",false),"normal pool leaves skin UP intact")
	for i in 3:
		check(p.draw_prizes(1,true)[0].stars<5 and p.archive.skin_pool.get("up_due",false),"non-gold draw keeps UP")
	p = Progress.new()
	check(p.draw_prizes(1,true)[0].id==Skins.HAT and not p.archive.skin_pool.has("up_due") and not p.archive.skin_pool.has("up"),"next gold after reload grants changed target and clears UP")
	var bad := p.archive.duplicate(true)
	bad.skin_pool.up = Skins.HAT
	check(not Pool.valid(bad),"owned UP rejected")
	bad.skin_pool.up = &"unknown"
	check(not Pool.valid(bad),"unknown UP rejected")
	bad.skin_pool.up = Skins.SWIM
	bad.skin_pool.up_due = 1
	check(not Pool.valid(bad),"non-boolean UP guarantee rejected")
	config.save(Progress.storage_path)
	p = Progress.new()
	check(p.select_skin_up(Skins.SWIM),"choose skin before ten-pull")
	var ten := p.draw_prizes(10,true)
	check(ten.size()==10 and ten[0]==first[0] and ten[4].id==Skins.SWIM and p.archive.coins==10 and not p.archive.skin_pool.has("up"),"ten-pull resolves miss and UP in the same batch")

func skin_rewards() -> void:
	const Skins := Pool.Skins
	const Wardrobe := preload("res://pixel_top/residence/outfits.gd")
	var config := ConfigFile.new()
	var old := Pool.initial()
	old.erase("santa_hat")
	old.draws = 200
	old.coins = 100
	old.five = 89
	old.choice_due = true
	config.set_value("escape","credit",0)
	config.set_value("escape","archive",old)
	config.save(Progress.storage_path)
	var p := Progress.new()
	check(p.readable and not p.toggle_santa_hat(), "200 legacy draws no longer unlock hat")
	var stale := Progress.new()
	var all := Skins.remaining(p.archive)
	check(all.size()==7, "seven unique skins")
	var preview := Menu.new()
	preview.view = Menu.View.BANNER
	root.add_child(preview)
	preview._switch_pool(true)
	check(preview.cover_buttons.size()==5 and not preview.cover_buttons.has(Skins.HAT) and not preview.cover_buttons.has(Skins.NUDE_TONE),"only full illustrations featured")
	preview.cover_buttons[Skins.SWIM].pressed.emit()
	preview._cover(Skins.HAT)
	check(preview.cover_id==Skins.SWIM and preview.cover_texture==load(Skins.LIST[Skins.SWIM].card),"preview cannot select unfeatured rewards")
	preview.free()
	var next := p.archive.duplicate(true)
	next.skin_pool = Skins.counters(next)
	next.skin_pool.five = 89
	check(p._commit(next,p.tapes),"seed independent skin pity")
	check(stale.draw_prizes(10,true).is_empty() and stale.archive.coins==100 and not stale.archive.has("skin_pool"),"stale skin roll rolls back")
	for i in all.size():
		if i:
			next = p.archive.duplicate(true)
			next.skin_pool.five = 89
			check(p._commit(next,p.tapes),"seed skin pity")
		var prizes := p.draw_prizes(1,true)
		if prizes.is_empty():
			check(false,"skin draw failed")
			return
		var prize: Dictionary = prizes.front()
		check(prize.stars==5 and prize.id in all and Skins.owns(p.archive,prize.id),"new skin")
		all.erase(prize.id)
		p = Progress.new()
		check(p.readable and Skins.remaining(p.archive)==all and p.archive.skin_pool.five==0,"skin persists without duplicates")
		check(p.archive.five==89 and p.archive.choice_due and p.archive.draws==200,"ordinary pity unchanged")
	check(p.draw_prizes(1).front().id==Pool.CHOICE and p.archive.skin_pool.draws==7,"ordinary draw preserves skin pity")
	check(p.toggle_santa_hat() and Progress.new().wears_santa_hat,"hat can be worn after unlock")
	var full := p.archive.duplicate(true)
	check(p.draw_prizes(10,true).is_empty() and p.archive==full,"empty pool does not charge")
	var bad := full.duplicate(true)
	bad.skins.append(bad.skins.front())
	check(not Pool.valid(bad),"duplicate ownership rejected")
	bad = full.duplicate(true)
	bad.skin_pool.five = 90
	check(not Pool.valid(bad),"invalid skin pity rejected")
	old.santa_hat = Pool.Hat.ON
	check(Skins.HAT not in Skins.remaining(old) and Pool.valid(old),"legacy equipped hat never drops again")
	old.santa_hat = Pool.Hat.UNCLAIMED
	old.skins = Skins.LIST.keys()
	old.skins.erase(Skins.HAT)
	old.skin_pool = Skins.counters(old)
	old.skin_pool.five = 88
	old.draw_id = "11111111111111111111111111111111"
	config.set_value("escape","archive",old)
	config.save(Progress.storage_path)
	var menu := Menu.new()
	menu.view = Menu.View.BANNER
	root.add_child(menu)
	await process_frame
	menu._switch_pool(true)
	check(menu.skin_pool and menu.cover_buttons.is_empty() and not menu.cover_texture,"last unfeatured reward keeps pool open without art")
	menu._pull(10)
	check(menu.results.back().id==Skins.HAT and menu._award(menu.results.back()).icon==load(Skins.LIST[Skins.HAT].card),"unfeatured hat has reveal art")
	var n := menu.results.size()
	check(n>0 and n<=2 and menu.stage.highlights.size()==1,"ten stops on last skin")
	menu.stage.end()
	await process_frame
	p = Progress.new()
	check(p.archive.coins==100-n and p.archive.skin_pool.draws==n and p.archive.draws==200,"only actual rolls paid")
	check(p.archive.santa_hat==Pool.Hat.OFF and Skins.remaining(p.archive).is_empty(),"drawn hat owned but not auto-worn")
	menu._pull(1)
	check(menu.view==Menu.View.RESULT and menu.profile.archive.coins==100-n,"closed pool cannot be pulled")
	menu._back()
	check(not menu.skin_pool and menu.view==Menu.View.BANNER,"empty banner returns to ordinary")
	menu.free()
	var wardrobe := Wardrobe.new()
	wardrobe.profile = p
	root.add_child(wardrobe)
	wardrobe.tabs[1].pressed.emit()
	wardrobe.filters[2].pressed.emit()
	wardrobe.choices[Wardrobe.Hat].pressed.emit()
	check(Progress.new().wears_santa_hat,"wardrobe equips hat")
	wardrobe.free()

func common_choice() -> void:
	var cfg := ConfigFile.new()
	var old := Pool.initial()
	old.erase("common_vouchers")
	old.vouchers = 1
	old.tape_due = true
	old.four = 9
	cfg.set_value("escape","credit",0)
	cfg.set_value("escape","archive",old)
	cfg.save(Progress.storage_path)
	var p := Progress.new()
	check(p.readable and p.archive.common_vouchers == 0 and p.archive.vouchers == 1 and p.archive.tape_due and p.archive.four == 9,"legacy voucher and pity migration")
	var odds := Menu.new()
	odds.view = Menu.View.ODDS
	root.add_child(odds)
	var shows_guarantee := func(node): return node is Label and node.text.contains("下次四星保底")
	check(odds.sheet.get_children().any(shows_guarantee),"show pending legacy guarantee")
	check(not p.choose(&"power",true),"rare voucher cannot pay for common tape")
	var data := p.archive.duplicate(true)
	var rng := RandomNumberGenerator.new()
	var prize := {}
	for n in 100:
		rng.seed = n
		data = p.archive.duplicate(true)
		prize = Pool.roll(data,rng)
		if prize.id == Pool.COMMON_CHOICE: break
	check(prize.id == Pool.COMMON_CHOICE and prize.stars == 4 and not data.tape_due,"guaranteed common choice resets pity")
	Pool.grant(data,p.tapes,prize)
	check(p._commit(data,p.tapes) and Progress.new().archive == data and data.common_vouchers == 1 and data.stock.is_empty(),"common choice saved separately")
	odds.profile = Progress.new()
	odds._open(Menu.View.ODDS)
	check(not odds.sheet.get_children().any(shows_guarantee),"clear paid guarantee from odds")
	odds.free()
	var bad := data.duplicate(true)
	bad.common_vouchers = -1
	check(not Pool.valid(bad),"reject negative common tickets")
	bad = data.duplicate(true)
	bad.history[0].stars = 5
	check(not Pool.valid(bad),"reject five-star common choice")
	var menu := Menu.new()
	root.add_child(menu)
	menu._reveal([prize])
	menu.stage.end()
	await process_frame
	check(menu.view==Menu.View.RESULT and menu._name(prize)=="普通录像带自选" and menu.stage.awards[0].icon==Catalog.Tapes[0],"common choice result")
	for button in menu.sheet.get_children():
		if button is Button and button.text.begins_with("普通自选"):
			press(button)
			break
	await process_frame
	check(menu.view==Menu.View.EXCHANGE and menu.group==0 and menu.voucher,"common choice shortcut")
	var available := 0
	for button in menu.sheet.find_children("*","Button",true,false):
		if button.accessibility_name in Menu.Skills.NAMES.values(): available += 1
		if button.accessibility_name == Menu.Skills.NAMES[&"power"]: press(button)
	await process_frame
	check(available == Menu.Skills.COMMON.size() and menu.selected == &"power","common selection grid")
	var mastery: Button = menu.tape_cards[&"bolt_mastery"]
	check(mastery.get_rect().end.y < 648, "bolt mastery clears redemption panel")
	for other in menu.tape_cards.values():
		if other != mastery: check(not mastery.get_rect().intersects(other.get_rect()), "bolt mastery clears other tapes")
	var plumber: Button = menu.tape_cards[&"plumber"]
	check(plumber.get_rect().end.y < 648 and not plumber.get_rect().intersects(menu.tape_cards[&"power"].get_rect()),"common grid clears redemption panel")
	press(plumber)
	check(menu.selected == &"plumber" and not menu.tape_confirm.disabled, "plumber common voucher preview")
	var same_sheet := menu.sheet
	press(menu.tape_cards[&"swift"])
	check(menu.sheet==same_sheet and menu.selected==&"swift" and not menu.tape_confirm.disabled and menu.profile.archive.common_vouchers==1,"preview preserves grid and voucher")
	press(menu.tape_cards[&"power"])
	check(menu.tape_effect.text.contains(Menu.Skills.description(&"power",1)),"preview uses next rank effect")
	for button in menu.sheet.get_children():
		if button is Button and button.text == "确认兑换":
			press(button)
			break
	check(not menu.selected and menu.tape_confirm.disabled,"redeem clears confirmation")
	press(menu.tape_cards[&"power"])
	check(menu.tape_confirm.disabled and menu.tape_title.text.contains("3 盘"),"insufficient ticket previews progress only")
	var saved := Progress.new()
	check(saved.skill_level(&"power")==1 and saved.archive.vouchers==1 and saved.archive.common_vouchers==0 and not saved.choose(&"swift",true),"single common redemption leaves rare ticket")
	menu.free()

func packing_controls() -> void:
	var menu := Menu.new()
	menu.capacity = 2
	menu.view = Menu.View.PACK
	var card := Pool.stock_key(Pool.CARDS[0])
	var stock := {"knife/4":1,"knife/0":2,"master_key/0":1,"capsule/0":2}
	for tool in Catalog.ids("tool"): stock[Pool.stock_key(tool)] = 1
	stock[card] = 2
	menu.profile.archive.stock = stock.duplicate()
	root.add_child(menu)
	for i in 4: await process_frame
	var grid := menu.stock_grid
	var scroll := grid.get_parent() as ScrollContainer
	var at := (grid.get_child(4) as Control).get_global_rect().get_center()
	finger(0,at,true)
	drag(0,at-Vector2(0,60))
	await process_frame
	finger(0,at-Vector2(0,60),false)
	await process_frame
	check(scroll.scroll_vertical==60 and menu.selection.is_empty(),"pack: drag on an item scrolls without adding it")
	finger(0,at,true)
	drag(0,at+Vector2(0,90))
	drag(0,at+Vector2(0,65))
	finger(0,at+Vector2(0,65),false)
	await process_frame
	check(scroll.scroll_vertical==25 and menu.selection.is_empty(),"pack: reverse at edge without a dead zone")
	finger(0,at,true)
	finger(0,at,false,true)
	check(menu.selection.is_empty(),"pack: cancelled touch leaves selection alone")
	finger(0,at,true)
	drag(0,at-Vector2(0,35))
	drag(0,at)
	finger(0,at,false)
	check(menu.selection.is_empty(),"pack: returning to pressed item after drag does not add it")
	check(menu.cards["knife/0"].button.get_index()<menu.cards["knife/4"].button.get_index(),"pack: highest durability first")
	press(menu.filters[1])
	await process_frame
	check(not menu.cards[card].button.visible and menu.cards["knife/4"].button.visible,"pack: filter tools")
	tap(menu.cards["knife/4"].button)
	check(menu.selection==["knife/4"] and menu.cards["knife/4"].button.disabled,"pack: select worn knife")
	press(menu.filters[3])
	for i in 3: await process_frame
	press(menu.cards[card].button)
	check(menu.selection==["knife/4",card] and menu.cards[card].button.disabled,"pack: one card per room")
	press(menu.filters[2])
	for i in 3: await process_frame
	press(menu.cards["master_key/0"].button)
	check(menu.proposed=="master_key/0" and menu.launch.disabled and menu.selection[0]=="knife/4","pack: preview does not spend")
	menu._send()
	check(not menu.sending,"pack: cannot launch during swap")
	menu._back()
	check(not menu.proposed and not menu.launch.disabled and menu.selection.size()==2,"pack: back cancels swap first")
	press(menu.cards["master_key/0"].button)
	press(menu.pockets[0].button)
	check(menu.selection==["master_key/0",card] and not menu.cards["knife/4"].button.disabled,"pack: replace in place and return old stock")
	press(menu.undo)
	check(menu.selection==["knife/4",card],"pack: undo restores wear")
	press(menu.clear)
	check(menu.selection.is_empty() and menu.clear.disabled,"pack: clear all")
	press(menu.undo)
	check(menu.selection==["knife/4",card] and menu.stock_grid==grid and menu.stock_page==2,"pack: undo clear keeps filter and controls")
	press(menu.pockets[0].button)
	check(menu.selection==[card] and menu.profile.archive.stock==stock,"pack: remove compacts slots without profile writes")
	menu.free()

func expedition() -> void:
	var build := Build.new()
	var host := Control.new()
	root.add_child(host)
	for rank in [0,4,5,9,10]:
		build.points.z = rank
		var limit := 2 if rank < 5 else (3 if rank < 10 else 4)
		Menu.prepare(host,build,func(): pass,func(_keys): pass,[])
		var window := host.get_child(-1) as Menu
		check(window.view == Menu.View.PACK and window.capacity == limit,"packing capacity at %d" % rank)
		var keys := ["capsule/0","master_key/0","binding_key/0","knife/4"].slice(0,limit)
		for key in keys: window._toggle_item(key,-1)
		check(window.selection == keys and window.pockets.size() == limit,"packing limit at %d" % rank)
		var last: Dictionary = window.pockets.back()
		check(last.button.get_rect().end.y < window.launch.position.y and last.wear.get_rect().end.y <= last.button.size.y,"last slot clears launch at %d" % rank)
		press(last.button)
		check(window.selection == keys.slice(0,-1),"remove final packed item at %d" % rank)
		window.free()
	host.free()
	# The restart scenario below selects rank 2 of the strength penalty.
	build.points = Vector3i(2,0,5)
	build.adjust_sensitivity(&"sole",build.sensitivity_remaining())
	check(build.save(),"loadout")
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await create_timer(.5).timeout
	press(current_scene.get_node("Menu/Load"))
	current_scene.get_node("SaveMenu").rows[0].pressed.emit()
	await scene_changed
	var home = current_scene
	home.player.position = home.spring.position
	await process_frame
	await process_frame
	press(home.prompt)
	await process_frame
	var pool = home.hub.get_child(-1)
	check(pool is Menu and pool.view==Menu.View.BANNER,"living room pool")
	if not pool is Menu: return
	pool._back()
	await process_frame
	home.player.position = home.storage.position + Vector2.UP*18
	await process_frame
	await process_frame
	press(home.prompt)
	await process_frame
	var menu = home.hub.get_child(-1)
	check(menu is Menu and menu.view==Menu.View.PACK,"storage cabinet opens pack")
	if not menu is Menu: return
	menu._toggle_item("knife/4",-1)
	menu._toggle_item("capsule/0",-1)
	menu._toggle_item("",1)
	menu._back()
	await process_frame
	check(Progress.new().archive.stock.has("knife/4") and not has_meta(Pool.PENDING),"cancel leaves stock untouched")
	check(home.hub.cargo.is_empty() and not home.hub.visible,"cancel returns to house")
	press(home.prompt)
	await process_frame
	menu = home.hub.get_child(-1)
	menu._toggle_item("knife/4",-1)
	menu._toggle_item("capsule/0",-1)
	press(menu.launch)
	await process_frame
	check(home.hub.cargo == ["knife/4","capsule/0"] and Progress.new().archive.stock.has("knife/4"),"packing is a draft")
	press(home.prompt)
	await process_frame
	menu = home.hub.get_child(-1)
	check(menu.selection == home.hub.cargo,"reopen pack with selected items")
	menu._clear_pack()
	menu._back()
	await process_frame
	check(home.hub.cargo.size()==2,"cancel preserves earlier selection")
	var stock_before: Dictionary = Progress.new().archive.stock
	press(home.prompt)
	await process_frame
	menu = home.hub.get_child(-1)
	menu._toggle_item("master_key/0",-1)
	press(menu.launch)
	await process_frame
	check(home.hub.cargo.size()==3,"pack the last slot before changing build")
	home.player.position = Vector2(23,144)
	home.interact()
	var book = home.hub.get_child(-1)
	book._adjust(2,-1)
	book._save()
	await process_frame
	check(home.hub.cargo==["knife/4","capsule/0"] and Progress.new().archive.stock==stock_before,"lost capacity returns excess pick without withdrawing stock")
	home.interact()
	book = home.hub.get_child(-1)
	book._adjust(2,1)
	book._save()
	await process_frame
	check(home.hub.cargo.size()==2 and Build.new().points.z==5,"increasing capacity does not restore a dropped selection")
	home.player.position = Vector2(278,208)
	await process_frame
	await process_frame
	press(home.prompt)
	await process_frame
	var terms = home.hub.get_node("TermsMenu")
	check(terms.cargo == home.hub.cargo,"door inherits pack")
	terms.cancel()
	await process_frame
	check(home.hub.cargo.size()==2 and Progress.new().archive.stock.has("knife/4"),"leaving setup preserves loadout and stock")
	press(home.prompt)
	await process_frame
	terms = home.hub.get_node("TermsMenu")
	terms.selected["no_cargo"] = 1
	terms.update()
	check(terms.pack.text == "禁止携带","no cargo disables pack")
	terms._clear()
	check(terms.pack.text.ends_with("2 / 3") and terms.cargo.size()==2,"removing restriction restores pack")
	press(terms.start)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var items = stage.player.inventory.pockets
	check(items[0]!=null and items[1]!=null and items[0].remaining_uses==2 and items[1].supply_id==&"capsule","real backpack")
	check(not has_meta(Pool.PENDING) and not Progress.new().archive.stock.has("knife/4"),"remove once at launch")
	var snapshot := State.capture(stage)
	var broken := snapshot.duplicate(true)
	broken.items.records[broken.items.pockets[0]-1][10].tool = &"missing"
	check(not Slots._can_restore(broken),"reject unknown supply")
	var tmp := Progress.storage_path+".run"
	check(Slots._write_temp(tmp,snapshot) and Slots._read(tmp).has("data"),"disk save validation")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(snapshot))),"load run")
	await scene_changed
	await physics_frame
	stage = current_scene
	items = stage.player.inventory.pockets
	check(items[0].supply_id==&"knife" and items[0].remaining_uses==2 and items[1].supply_id==&"capsule","saved tool identity")
	stage.reset_after_custody()
	check(items[0].remaining_uses==2 and stage.player.inventory.pockets[0]==items[0],"protected during custody")
	var cargo := Progress.Cargo.new(stage.player.inventory,stage.exit_gate.access_code)
	stage.report.present(stage.player.build.progress,cargo,20,0,false)
	check(stage.report.saved and Progress.new().archive.stock.get("knife/4")==1,"unused items return to storage")
	press(stage.report.restart)
	await scene_changed
	terms = current_scene.hub.get_node("TermsMenu")
	check(terms.cargo.is_empty() and Progress.new().archive.stock.get("knife/4")==1,"restart opens rules without packing or spending stock")
	terms.cancel()
	await process_frame
	check(not current_scene.hub.visible and current_scene.player.can_process(),"restart cancel returns control to resident")
	current_scene.hub.warehouse()
	var repack = current_scene.hub.get_child(-1)
	repack._toggle_item("knife/4",-1)
	repack._send()
	await process_frame
	current_scene.hub.depart()
	press(current_scene.hub.get_node("TermsMenu").start)
	await scene_changed
	await physics_frame
	check(current_scene.player.inventory.pockets[0].remaining_uses==2 and not Progress.new().archive.stock.has("knife/4"),"equipment on restart")
	current_scene._finish_escape()
	check(current_scene.report.home.text=="返回住宅" and paused,"settlement offers residence")
	press(current_scene.report.home)
	await scene_changed
	check(not paused and not current_scene.hub.visible and current_scene.player.can_process(),"return home without rules")
	current_scene.hub.warehouse()
	var depot = current_scene.hub.get_child(-1)
	depot._toggle_item("knife/4",-1)
	depot._send()
	await process_frame
	current_scene.hub.depart()
	terms = current_scene.hub.get_node("TermsMenu")
	check(terms.cargo == ["knife/4"],"no-cargo test starts with packed knife")
	terms.set_alert(40)
	terms._toggle_hard()
	terms.toggle("no_cargo",1)
	terms.toggle("weak",2)
	press(terms.start)
	await scene_changed
	await physics_frame
	current_scene._finish_escape()
	check(Progress.new().archive.stock.has("knife/4"),"restart has stock to offer")
	press(current_scene.report.restart)
	await scene_changed
	terms = current_scene.hub.get_node("TermsMenu")
	check(not paused and terms.hardcore and terms.alert==40 and terms.selected=={"no_cargo":1,"weak":2},"restart keeps rules, initial alert and hardcore")
	check(terms.cargo.is_empty() and terms.pack.text=="禁止携带","no cargo still shows editable rules")
	terms.set_alert(50)
	press(terms.start)
	await scene_changed
	await physics_frame
	check(current_scene.hardcore and current_scene.initial_alert==50 and State.Terms.active=={"no_cargo":1,"weak":2},"restart applies edited rules")
	check(current_scene.player.inventory.pockets[0]==null and Progress.new().archive.stock.has("knife/4"),"restart leaves stock untouched")
	unload_current_scene()
	State.Alert.initial = 0
	State.Alert.hardcore_requested = false
	await process_frame

func cards_in_boxes(stage) -> int:
	var count := 0
	for box in stage.containers:
		for item in box.loot:
			if item.key_for in Pool.CARDS: count += 1
	return count

func swipe_twice(stage, i: int) -> void:
	var actor = stage.player
	var pocket := Progress.Inventory.Slot.size()+i
	var mouth := Progress.Inventory.Slot.MOUTH
	var card = actor.inventory.pockets[i]
	var gate = stage._door_by_room[String(card.key_for).trim_prefix("access_")]
	var side := -int(gate.room_side)
	var reader = gate.front if side>0 else gate.back
	var origin = actor.global_position
	var heading = actor.marker.global_rotation
	check(actor.move_pocket(pocket,mouth),"take room card from backpack")
	for attempt in 2:
		actor.marker.global_rotation = reader.global_rotation
		actor.global_position = reader.to_global(Vector2(0,10))
		for tick in 240: gate.advance(1.0/60,actor)
		check(gate.opened and reader.granted and actor.inventory.item_at(mouth)==card,"reusable room scan "+str(card.key_for))
		actor.global_position = gate.to_global(Vector2(0,-48*side))
		for tick in 100: gate.advance(1.0/60,actor)
		check(is_zero_approx(gate.slide),"reader relocks after crossing")
	actor.global_position = origin
	actor.marker.global_rotation = heading
	check(actor.move_pocket(mouth,pocket),"return room card to backpack")

func keycards() -> void:
	var p := Progress.new()
	var data := p.archive.duplicate(true)
	var keys := []
	for id in Pool.CARDS:
		for i in 2: Pool.grant(data,p.tapes,{"stars":5,"id":id})
		keys.append(Pool.stock_key(id))
	check(p._commit(data,p.tapes) and Progress.new().archive==data,"star card history and stock reload")
	var invalid := data.duplicate(true)
	invalid.stock[Pool.stock_key(Pool.CARDS[0],1)]=1
	check(not Pool.valid(invalid),"room cards cannot have wear")
	check(not p.withdraw([keys[0],keys[0]],5) and Progress.new().archive==data,"cannot pay for duplicate access")
	var menu := Menu.new()
	menu.capacity = Progress.Inventory.pocket_capacity(5)
	menu.view = Menu.View.PACK
	root.add_child(menu)
	for key in keys:
		menu._toggle_item(key,-1)
		menu._toggle_item(key,-1)
	check(menu.selection==keys,"one card per room in departure menu")
	menu.packed.connect(func(loadout): set_meta(Pool.PENDING,loadout))
	menu._send()
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var stage = current_scene
	var bag = stage.player.inventory
	var stock: Dictionary = Progress.new().archive.stock
	check(stock.get(keys[0])==1 and stock.get(keys[1])==1 and cards_in_boxes(stage)==0,"move both seeded cards into pockets once")
	check(bag.pockets.size() == 3 and not bag.pockets[2],"two cards leave the third pocket free")
	if bag.pockets.slice(0,keys.size()).has(null): return
	# Isolate the two reader scans from the random starting restraints.
	for slot in stage.player.body._worn.keys(): stage.player.body.remove_binding(slot)
	stage.player.mana = stage.player.POCKET_COST*4
	for i in keys.size():
		var card = bag.pockets[i]
		var code: StringName = Pool.CARDS[i]
		swipe_twice(stage,i)
		check(card.key_for==code and card.reusable and card.opens_lock(code) and not card.opens_lock(Pool.CARDS[1-i]) and not card.opens_lock(&"pin_test"),"door key scope")
	var snapshot := State.capture(stage)
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(snapshot))),"reload with both room cards")
	await scene_changed
	await physics_frame
	stage = current_scene
	stage.reset_after_custody()
	bag = stage.player.inventory
	check(cards_in_boxes(stage)==0 and bag.pockets.count(null)==1 and bag.pockets[0].key_for==Pool.CARDS[0] and bag.pockets[1].key_for==Pool.CARDS[1],"custody keeps one of each room card")
	var cargo := Progress.Cargo.new(bag,stage.exit_gate.access_code)
	stage.report.present(stage.player.build.progress,cargo,20,0,false)
	check(stage.report.saved and cargo.supplies.is_empty() and Progress.new().archive.stock==stock,"no second charge or extraction refund")
	unload_current_scene()
	await process_frame

func pick_durability() -> void:
	var build := Build.new()
	build.points = Vector3i(0,5,0)
	build.sensitivity.clear()
	build.adjust_sensitivity(&"sole",build.sensitivity_remaining())
	check(build.save(),"save dexterity trait")
	var stock := build.progress.archive.duplicate(true)
	Pool.grant(stock,{},{"stars":3,"id":&"wire"})
	stock.stock["wire/1"] = 1
	check(build.progress._commit(stock,build.progress.tapes),"stock new and used wires")
	var parent := Control.new()
	root.add_child(parent)
	check(Menu.prepare(parent,build,func():pass,func(_items):pass,["wire/0"]),"open pack with dexterity")
	var menu := parent.get_child(0) as Menu
	check(menu.cards["wire/0"].item.wear_label()=="2/2" and menu.pockets[0].wear.text=="2/2","new wire stays full at base limit in both pack views")
	check(menu.cards["wire/1"].item.wear_label()=="1/2","used wire keeps wear outside run")
	parent.free()
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	check(current_scene._load_supplies(["wire/0"]) and current_scene.player.inventory.pockets[0].wear_label()=="3/3","dexterity applies on entry only")
	unload_current_scene()
	await process_frame
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	check(current_scene._load_supplies(["wire/1"]),"pack a used wire")
	var data := State.capture(current_scene)
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"save and reload pick bonus")
	await scene_changed
	await physics_frame
	var stage = current_scene
	var bag = stage.player.inventory
	var wire = bag.pockets[0]
	check(wire.wear_label()=="2/3","reload without stacking dexterity bonus")
	var found := false
	var full := true
	for box in stage.containers:
		for item in box.loot:
			if item.supply_id==&"wire":
				found = true
				full = full and item.wear_label()=="3/3"
	check(found,"starting wire")
	check(full,"generated wire has bonus")
	var cargo := Progress.Cargo.new(bag,stage.exit_gate.access_code)
	stage.report.present(stage.player.build.progress,cargo,0,0,true)
	check(stage.report.entries.any(func(entry):return entry[2]=="耐久　2 / 3"),"show final wear with trait")
	unload_current_scene()
	await process_frame

func check_capacity(rank: int, count: int) -> void:
	var b := Build.new()
	b.points = Vector3i(0,0,rank)
	b.sensitivity.clear()
	b.adjust_sensitivity(&"sole",b.sensitivity_remaining())
	check(b.save(),"capacity build %d" % rank)
	var seeded := b.progress.archive.duplicate(true)
	seeded.stock["capsule/0"] = 5
	check(b.progress._commit(seeded,b.progress.tapes),"capacity stock")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var before := State.capture(current_scene)
	check(before.items.pockets.size() == count and Slots._can_restore(before),"empty bag save %d" % rank)
	before.items.pockets.append(0)
	check(not Slots._can_restore(before),"reject extra pocket %d" % rank)
	before.items.pockets = [] if rank == 0 else [0]
	check(not Slots._can_restore(before),"reject incomplete bag %d" % rank)
	before.items.pockets = [0,0]
	check(Slots._can_restore(before),"accept old two-slot save %d" % rank)
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(before))), "old two-slot save %d" % rank)
	await scene_changed
	await physics_frame
	var bag = current_scene.player.inventory
	check(bag.pockets.size() == count, "resize old save %d" % rank)
	var keys := []
	keys.resize(count+1)
	keys.fill("capsule/0")
	check(not current_scene.player.build.progress.withdraw(keys,rank) and not current_scene._load_supplies(keys) and Progress.new().archive.stock["capsule/0"] == 5, "no overdraw %d" % rank)
	keys.pop_back()
	check(current_scene._load_supplies(keys) and Progress.new().archive.stock["capsule/0"] == 5-count,"exact capacity %d" % rank)
	var save := State.capture(current_scene)
	check(Slots._can_restore(save),"accept full save %d" % rank)
	var broken := save.duplicate(true)
	broken.items.pockets[-1] = broken.items.pockets[0]
	check(not Slots._can_restore(broken),"reject duplicate pocket item %d" % rank)
	broken.items.pockets[-1] = save.items.records.size()+1
	check(not Slots._can_restore(broken),"reject unknown pocket item %d" % rank)
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(save))), "full save %d" % rank)
	await scene_changed
	await physics_frame
	bag = current_scene.player.inventory
	check(bag.pockets.size() == count and bag.pockets.all(func(item):return item and item.supply_id == &"capsule"),"restored full bag %d" % rank)
	current_scene.reset_after_custody()
	check(not bag.pockets.has(null), "custody preserved full bag %d" % rank)
	check(Progress.Cargo.new(bag,current_scene.exit_gate.access_code).supplies.get("capsule/0") == count,"settle all pockets %d" % rank)
	await check_previous_bag(count)
	unload_current_scene()
	await process_frame

func check_previous_bag(count: int) -> void:
	var actor = current_scene.player
	var bag = actor.inventory
	var stock := ["knife/4","wire/1","capsule/0"].slice(0,count-1)
	bag.pockets.fill(null)
	for i in stock.size(): bag.pockets[i] = Loot.stocked(stock[i])
	if count == 4:
		for slot in actor.body._worn.keys(): actor.body.remove_binding(slot)
		var hand := Progress.Inventory.Slot.LEFT_HAND
		bag.select(hand)
		var h: int = actor.held_height(hand)
		check(bag.receive(Loot.garter(),hand,h,h) and actor.equip_garter(),"legacy: wear garter")
		check(bag.receive(Loot.master_key(),hand,h,h) and actor.move_thigh(hand,Progress.Inventory.THIGH_START),"legacy: fill first thigh")
		check(bag.receive(Loot.restraint_key(),hand,h,h) and actor.move_thigh(hand,Progress.Inventory.THIGH_START+1),"legacy: fill second thigh")
	var old := State.capture(current_scene)
	old.items.pockets.pop_back()
	check(Slots._can_restore(old),"accept previous %d-pocket save" % stock.size())
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(old))),"load previous %d-pocket save" % stock.size())
	await scene_changed
	await physics_frame
	bag = current_scene.player.inventory
	check(bag.pockets.size() == count and not bag.pockets[-1],"legacy: append empty pocket %d" % count)
	for i in stock.size():
		var item = bag.pockets[i]
		check(item and Pool.stock_key(item.supply_id,item.uses_spent) == stock[i],"legacy: pocket order and wear %d" % i)
	if count == 4:
		var first = bag.drag_item(Progress.Inventory.THIGH_START)
		var second = bag.drag_item(Progress.Inventory.THIGH_START+1)
		check(bag.garter and first and first.supply_id == &"master_key" and second and second.supply_id == &"binding_key","legacy: both thigh items stay separate from the fourth pocket")
	check(Slots._can_restore(State.capture(current_scene)),"legacy: save expanded pockets %d" % count)

func run() -> void:
	var base := "user://archive_test_%d" % Time.get_ticks_usec()
	Progress.profile_prefix = base+"_"
	Build.storage_path = base+"_build.cfg"
	rates()
	Progress.storage_path = base+"_up.cfg"
	await skin_up()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))
	Progress.storage_path = base+"_hat.cfg"
	await skin_rewards()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))
	Progress.storage_path = base+"_common.cfg"
	await common_choice()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))
	Progress.storage_path = base+"_alert.cfg"
	alert_rewards()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.storage_path))
	Progress.storage_path = base+".cfg"
	economy()
	await packing_controls()
	await expedition()
	Progress.Session.current = null
	var archive := Progress.storage_path
	Progress.storage_path = base+"_cards.cfg"
	await keycards()
	await pick_durability()
	await check_capacity(0,2)
	await check_capacity(5,3)
	await check_capacity(10,4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(archive))
	for file in [Progress.storage_path,Build.storage_path,preload("res://factory/terms_presets.gd").path()]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	await create_timer(.5).timeout
	print("ARCHIVE ",checks," checks ",failures," errors")
	quit(int(failures>0))
