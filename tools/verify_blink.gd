extends SceneTree

const Catalog := preload("res://items/catalog.gd")
const Remote := preload("res://items/remote.gd")
const Loot := preload("res://factory_loot.gd")
const Slots := preload("res://factory/save_slots.gd")
const Progress := preload("res://player/escape_progress.gd")
const Relic := Loot.Item.Relic
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok:bool, label:String):
	if not ok:
		failures += 1
		push_error(label)

func check_exit(stage, p, blink):
	var gate = stage.exit_gate
	var origin: Vector2 = p.global_position
	var approach: Vector2 = gate.to_global(Vector2(0,17))
	p.global_position = approach
	check(stage._can_blink(gate.to_global(Vector2(0,32))),"blink on the hall side")
	for opened in [false,true]:
		if opened: check(gate.open_for_enemy(p),"open exit for landing checks")
		for depth in [15,36]:
			var at: Vector2 = gate.to_global(Vector2(0,-depth))
			check(approach.distance_to(at)<stage.spell_reach(p.Talents.BLINK) and stage.get_node("Floor").location_at(at)==gate.get_meta(&"room"),"exit test in range")
			check(not p.blink_allowed.call(at) and not stage._blink_to(at),"exit landing unavailable before and past the escape line")
			check(p.cast_spell(blink,&"",null,&"",at)==p.Spell.Result.NO_TARGET,"exit rejects cast")
			check(p.global_position==approach and p.mana==100 and p.cooldown_left(blink)==0 and not stage.escaped,"no relocation or charge")
	p.global_position = origin
	check(gate.close_for_enemy(p),"secure exit after check")

func run():
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p = stage.get_node("Player")
	var blink = p.Talents.BLINK
	p.build.loadout.clear()
	p.build.points = Vector3i(0,0,2)
	p.build.equip(blink,true)
	check(p.build.loadout.is_empty(),"blink needs three slots")
	p.build.points.z = 3
	p.build.equip(blink,true)
	check(p.build.used_slots()==3,"blink costs three slots")
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.pleasure.value = 0
	for spell in [blink,p.Talents.DAZZLE]:
		check(spell.best_method(p.body)==p.Spell.Method.MOUTH and spell.part_chance(p.Spell.Method.HANDS,p.body)==0.0,"mouth only: "+spell.resource_name)
	p.body.equip_binding(&"mouth",p.body.Binding.Kind.BALL_GAG,true)
	for spell in [blink,p.Talents.DAZZLE]:
		check(p.body.palm_finger_count==0 and spell.best_method(p.body)==p.Spell.Method.NONE,"no hand fallback: "+spell.resource_name)
	p.body.remove_binding(&"mouth")
	p.mana = 100
	check_exit(stage,p,blink)
	var origin = p.global_position
	var at = Vector2.INF
	for i in 4:
		var point = origin + Vector2.from_angle(i*TAU/4)*40
		if stage._can_blink(point):
			at = point
			break
	check(at.is_finite() and stage.spell_reach(p.Talents.BLINK)==60,"valid blink point")
	check(p.cast_spell(blink,&"",null,&"",origin+Vector2(61,0))==p.Spell.Result.NO_TARGET and p.mana==100,"range guard")
	stage.aimed_spell=blink
	stage._cast_at(at)
	check(p.global_position==at and p.mana==80 and p.cooldown_left(blink)==240 and not p.casting,"instant blink")
	var inv = p.inventory
	for i in 4: inv.remove_at(i)
	var orb = Catalog.make(&"orb")
	var dagger = Catalog.make(&"dagger")
	p._advance_cooldowns(5)
	check(inv.receive(dagger,1,1) and p.cooldown_left(blink)==10,"equip after five seconds")
	p.impacted.emit()
	check(p.cooldown_left(blink)==10,"normal cooldown protected")
	inv.move_pocket_item(1,4,1)
	check(p.cooldown_left(blink)==235,"restore original remaining duration")
	inv.move_pocket_item(4,1,1)
	p._advance_cooldowns(10)
	check(p.cooldown_left(blink)==0,"dagger ready")
	p.impacted.emit()
	check(p.cooldown_left(blink)==3,"damage lock")
	p._advance_cooldowns(2)
	p.body.equip_binding(&"ankle")
	check(p.cooldown_left(blink)==3,"equip refresh")
	p._advance_cooldowns(3)
	check(p.cooldown_left(blink)==0,"lock ends")
	check(inv.receive(orb,2,1),"receive orb")
	p.mana = 20
	p.mana_stored = 0
	p.mana_clock = 0
	p._refill_mana(5)
	check(p.mana==21,"orb mana")
	p.dodge_ready=true
	p._advance_cooldowns(24)
	check(p.dodge_attack() and p.dodge_ready and not p.orb_ready,"orb priority")
	check(p.dodge_attack() and not p.dodge_attack(),"no excess dodge")
	p._advance_cooldowns(11)
	check(not p.orb_ready,"orb charging")
	p._advance_cooldowns(1)
	check(p.orb_ready,"orb ready")
	var data = stage.RunState.capture(stage)
	check(Slots._can_restore(data) and data.actor.values.orb_ready,"save with relics")
	inv.move_pocket_item(2,4,1)
	p._advance_cooldowns(12)
	check(not p.dodge_attack() and not p.carries_orb,"no pocket passive")
	inv.receive(Remote.new(true),2,1)
	inv.receive(Catalog.make(&"needle"),0,1)
	check(inv.item_at(0).is_needle,"rare needle carried but not redeemed")
	var profile = Progress.new()
	profile.run_id="blink-test"
	var cargo = Progress.Cargo.new(inv,&"exit")
	var reward: Dictionary = profile.coin_reward(cargo,0)
	check(reward.gross_coins==30 and reward.total==22 and cargo.relics.size()==3,"three rare payouts including pocket")
	var extra := Progress.Inventory.new()
	var extras := [&"magnet_hook",&"stone",&"watch",&"silence"]
	for slot in extras.size():
		check(extra.receive(Catalog.make(extras[slot]),slot,1),"receive "+String(extras[slot]))
	var bonus := Progress.Cargo.new(extra,&"exit")
	reward = profile.coin_reward(bonus,0)
	check(bonus.supplies.is_empty() and bonus.relics.size()==2 and reward.gross_coins==20 and reward.total==15,"rare uniques pay once, no invalid stash keys")
	profile._awards[profile.run_id]=0
	check(profile.coin_reward(cargo,0).total==0,"single settlement")
	set_meta(Slots.PENDING,data)
	unload_current_scene()
	await process_frame
	stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	p = stage.get_node("Player")
	check(p.carries_orb and p.carries_dagger and p.orb_ready and blink in p.build.loadout,"load passive and spell states")
	# Use the floor's real collision builder between the two known open positions.
	var center = origin.lerp(at,0.5)
	var side = (at-origin).normalized().orthogonal().abs()*12
	stage.get_node("Floor")._wall_between(center-side,center+side)
	await physics_frame
	check(not stage._can_blink(center),"wall itself blocks landing")
	p.mana=100
	p.pleasure.value=0
	stage.aimed_spell=blink
	stage._cast_at(origin)
	check(p.global_position.is_equal_approx(origin) and p.mana==80,"blink across wall")
	var found := {}
	var hints := 0
	for i in 128:
		for box in stage.containers: box.loot.clear()
		seed(i)
		Loot.populate(stage.containers,stage.card_rooms,false,true,100,true)
		var seen := {}
		var remotes := 0
		var monitor_home := ""
		var records := []
		for box in stage.containers:
			for item in box.loot:
				if item.document_id == &"shift": records.append(item)
				if item.key_for and item.key_for == stage.card_rooms.get(Loot.Rooms.MONITOR): monitor_home = box.room
				if item is Remote: remotes+=1
				if Catalog.once(item.supply_id):
					check(not seen.has(item.supply_id),"single-use deployment cap")
					seen[item.supply_id]=true
					found[item.supply_id]=true
				if not item.relic: continue
				check(not seen.has(item.relic),"relic cap")
				seen[item.relic]=true
				found[item.relic]=true
		check(remotes==4,"remote quota")
		for file in records:
			var expected := "" if monitor_home == Loot.Rooms.START else monitor_home
			check(file.handover_room == expected,"shift records original monitor card room")
			if expected: hints += 1
	check(hints > 0,"no monitor card clues generated")
	for kind in Catalog.RELICS.values():
		check(found.has(kind),"missing relic in loot: %s" % kind)
	check(found.has(&"magnet_hook"),"missing magnetic hook in loot")
	unload_current_scene()
	await create_timer(0.3).timeout
	print("BLINK ",failures," errors")
	quit(int(failures>0))
