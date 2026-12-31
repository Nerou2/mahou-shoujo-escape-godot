extends "res://tools/verify_touch.gd"

const Catalog := preload("res://items/catalog.gd")
const Slots = preload("res://factory/save_slots.gd")
const Alert = preload("res://factory/alert_rules.gd")
const Kind = State.Binding.Kind

func needles(stage):
	return stage.get_node("GroundItems").get_children().filter(func(g): return g.item and g.item.is_needle and not g.is_queued_for_deletion())

func run() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var p = stage.player
	var b = p.body
	var original_position: Vector2 = p.global_position
	var original_heading: float = p.marker.global_rotation
	var pickup = needles(stage)[0]
	p.global_position = pickup.global_position + Vector2.RIGHT * 10
	p.marker.global_rotation = PI/2
	await physics_frame
	var slot: int = pickup.pickup_slot(p)
	check(slot >= 0 and pickup.take(p) and p.inventory.remove_at(slot).is_needle,"needle: take from right edge while standing outside bench")
	p.global_position = original_position
	p.marker.global_rotation = original_heading
	if slot >= 0 and not pickup.item: stage._place_needle()
	var rng := RandomNumberGenerator.new()
	rng.seed = 421
	var alert := Alert.new()
	alert.value = 99
	check(&"suit" not in alert.uniform_slots(b,rng),"no suit at 99")
	alert.value = 100
	var seen := {}
	for i in 20:
		alert.fit_uniform_piece(b,&"suit",rng)
		var suit = b.binding_at(&"suit")
		seen[suit.kind] = true
		alert.fit_uniform_piece(b,&"suit",rng)
		check(b.binding_at(&"suit") == suit,"preserve worn suit")
		check(not b.pierce_suit(&"mouth"),"needle cannot open type I")
		b.unlock(&"suit")
		b.open_zipper(&"suit")
	check(seen.keys()==[Kind.LATEX_SUIT],"full alert only issues type I")
	b.equip_binding(&"ankle",b.default_kind(&"ankle"))
	var inner = b.binding_at(&"ankle")
	check(inner != null,"fit inner gear in the current run material")
	b.equip_binding(&"suit",Kind.LATEX_SUIT_II)
	check(b.sealed_suit and bool(b.trait_of("breathless")) and b.wearing_heels,"type II effects")
	check(not b.pierce_suit(&"toes") and not b.pierce_suit(&"suit"),"hand sites only")
	check(not b.needs_puncture(&"eyes") and not b.open_zipper(&"suit") and not b.take_off(&"suit"),"sealed suit resists normal removal")
	var hud=stage.get_node("Overlay/Location")
	var sheet=hud.get_node("BodyInspector")
	var grid=hud.console.worn_grid
	check(grid.slots.has(&"wrist") and grid.slots.has(&"palm") and grid.slots.has(&"fingers"),"expose covered hands")
	check(not b.is_worn(&"palm") and grid.worn_count==2,"no phantom gear")
	check(not b.is_worn(&"footwear") and &"toes" in alert.uniform_slots(b,rng,true),"type II: heel effect leaves toes available for inner gear")
	alert.fit_trap_gear(b,&"toes",rng)
	check(not b.is_worn(&"toes"),"type II: external traps cannot fit inner toe gear")
	alert.fit_uniform_piece(b,&"toes",rng)
	check(b.is_worn(&"toes") and b.covered_for_tools(&"toes"),"type II: recapture fits covered toe gear")
	b.set_sample_worn(&"toes",false)
	check(not b.is_worn(&"toes"),"type II: debug can remove inner toe gear")
	b.set_sample_worn(&"toes",true,Kind.TOE_CUFFS)
	var toe_snapshot = b.inspection_snapshot()
	b.set_sample_worn(&"toes",false)
	b.restore_missing(toe_snapshot)
	var toes = b.binding_at(&"toes")
	check(toes and toes.kind == Kind.TOE_CUFFS and toes.has_lock and not b.unlock(&"toes"),"type II: inspection restores locked inner toe cuffs")
	check(not p.escape.can_start(&"toes",Method.STRUGGLE) and &"footwear" not in b.occupied_neighbors(&"toes"),"type II: no direct escape or phantom shoe")
	b.equip_binding(&"sole")
	check(not b.is_worn(&"sole") and b.forefoot_binding_count == 2,"type II: keep sole covered and avoid double counting")
	hud.console._quick_select(&"palm")
	check(sheet.selected==&"palm" and sheet.displayed_binding(&"palm")==b.binding_at(&"suit"),"quick hand target")
	check(needles(stage).size()==1 and stage.needle_home!=Vector2.ZERO,"one sewing bench needle")
	var g = needles(stage)[0]
	p.global_position = g.global_position + Vector2(0,48)
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	await process_frame
	await physics_frame
	await physics_frame
	check(not p.escape.telekinesis.use(g,g.item,&"mouth"),"reject mouth")
	for hand in [&"wrist",&"palm",&"fingers"]:
		check(b.needs_puncture(hand),"allow needle at "+hand)
	check(p.escape.telekinesis.use(g,g.item,&"palm"),"target palm with needle")
	check(Slots._can_restore(State.capture(stage)),"save hand tool action")
	p.escape.advance(10.0)
	check(b.sealed_suit and b.is_worn(&"ankle") and b.binding_at(&"ankle")==inner and g.item and g.item.uses_spent==0,"retain needle and inner gear")
	var damaged=b.binding_at(&"suit")
	check(damaged.leaking and damaged.display_name=="漏气的拘束衣" and damaged.max_durability==999. and damaged.durability==749.25 and damaged.state()==State.Binding.State.FITTED,"puncture fitted")
	await physics_frame
	await physics_frame
	sheet._select(&"suit")
	check(sheet.struggle.visible and not sheet.slip.visible,"leaking actions")
	check(not b.pierce_suit(&"wrist") and bool(b.trait_of("breathless")) and b.wearing_heels,"no reset")
	check(not p.escape.can_start(&"suit",Method.SLIP) and p.escape.start(&"suit",Method.STRUGGLE),"struggle no slip")
	p.escape.cancel()
	b.apply_tool(&"suit",Method.CUT,1.)
	b.apply_tool(&"ankle",Method.CUT,1.)
	check(damaged.durability==749.25,"no cut outside hands")
	b.apply_tool(&"fingers",Method.CUT,.3)
	check(is_equal_approx(damaged.durability,449.55) and damaged.state()==State.Binding.State.LOOSE,"cut changes state")
	var snapshot=State.capture(stage)
	check(Slots._can_restore(snapshot) and is_equal_approx(State._binding(snapshot.actor.wear[&"suit"]).durability,449.55),"save leaking")
	b.apply_tool(&"wrist",Method.CUT,.4499)
	check(p.escape.start(&"suit",Method.STRUGGLE),"loose struggle")
	p.escape.advance(1.)
	check(not b.sealed_suit and b.binding_at(&"ankle")==inner,"struggle release")
	check(not b.wearing_heels and b.binding_at(&"toes")==toes and b.unlock(&"toes") and not b.is_worn(&"toes"),"type II: release leaves toe cuffs independently unlockable")
	b.equip_binding(&"footwear",Kind.HIGH_HEELS)
	b.restore_missing(toe_snapshot)
	b.set_sample_worn(&"toes",true,Kind.TOE_CUFFS)
	check(b.is_worn(&"footwear") and not b.is_worn(&"toes") and &"toes" not in alert.uniform_slots(b,rng,true),"real shoes exclude toe gear during inspection, debug and recapture")
	b.set_sample_worn(&"suit",false)
	b.set_sample_worn(&"footwear",false)
	g.global_position += Vector2(80,0)
	stage.reset_after_custody()
	check(needles(stage).size()==1 and needles(stage)[0].global_position == stage.needle_home,"return confiscated needle")
	await physics_frame
	b.equip_binding(&"toes")
	b.equip_binding(&"suit",Kind.LATEX_SUIT_II)
	check(b.is_worn(&"toes") and b.covered_by_suit(&"toes"),"type II: preserve pre-fitted toe gear")
	var data := State.capture(stage)
	check(Slots._can_restore(data),"valid saved needle")
	if Slots.load_run(self,data):
		await scene_changed
		await physics_frame
		check(needles(current_scene).size()==1,"no duplicate after reload")
		stage = current_scene
		b = stage.player.body
		check(b.sealed_suit and b.wearing_heels,"reload sealed suit")
		check(b.is_worn(&"toes") and b.covered_for_tools(&"toes") and not b.is_worn(&"footwear"),"type II: reload inner toe gear without shoes")
		g = needles(stage)[0]
		var needle = g.item
		g.finish_remote_pickup()
		stage.player.inventory.pockets[0] = needle
		stage.reset_after_custody()
		check(needles(stage).is_empty() and stage.player.inventory.pockets[0] == needle,"normal protected pocket custody")
		p = stage.player
		p.inventory.pockets[0] = null
		var site = stage.crevices[0]
		site.global_position = p.global_position + Vector2(12,0)
		site.height = needle.Height.MEDIUM
		site.item = needle
		p.marker.global_rotation = -PI/2
		check(not p.escape.start(&"wrist",Method.CUT,p.escape.WALL_SOURCE),"needle beyond hand reach")
		site.global_position = p.global_position + Vector2(9,0)
		check(not p.escape.start(&"suit",Method.CUT,p.escape.WALL_SOURCE),"no whole suit needle")
		check(p.escape.start(&"wrist",Method.CUT,p.escape.WALL_SOURCE),"use installed needle")
		p.escape.advance(10.0)
		check(b.sealed_suit and b.binding_at(&"suit").leaking and site.item == needle and needle.usable(),"wall needle reusable")
		site.item=preload("res://items/sharp_knife.tres").duplicate()
		check(p.escape.start(&"wrist",Method.CUT,p.escape.WALL_SOURCE),"wall cutter")
		p.escape.advance(10.)
		check(b.binding_at(&"suit").durability<749.25,"wall cut")
		b.apply_tool(&"palm",Method.CUT,1.)
		check(not b.sealed_suit,"cut release")
		_check_shards(stage,site)
		alert.apply_uniform(b,rng)
		check(b.is_worn(&"suit"),"full alert loadout")
		seen.clear()
		for i in 16:
			b.set_sample_worn(&"suit",false)
			for j in 32:
				if b.is_worn(&"suit"): break
				alert.add_random(b,rng,false)
			if b.is_worn(&"suit"): seen[b.binding_at(&"suit").kind]=true
		check(seen.keys()==[Kind.LATEX_SUIT],"full alert box only issues type I")
	else: check(false,"reload")
	unload_current_scene()
	await create_timer(0.6).timeout
	print("SUIT II ",checks," checks, ",errors," errors")
	quit(int(errors>0))

func _check_shards(stage,site) -> void:
	var p = stage.player
	var b = p.body
	var escape = p.escape
	var wall = escape.WALL_SOURCE
	var rare = Catalog.make(&"sharp_shard")
	var common = Catalog.make(&"pointed_shard")
	b.equip_binding(&"suit",Kind.LATEX_SUIT_II)
	var suit = b.binding_at(&"suit")
	site.item = common
	check(not escape.start(&"palm",Method.CUT,wall) and common.usable(),"drone shard cannot puncture")
	site.item = preload("res://items/sharp_knife.tres").duplicate()
	check(not escape.start(&"palm",Method.CUT,wall),"ordinary cutter cannot puncture")
	site.item = rare
	check(not escape.start(&"suit",Method.CUT,wall) and not rare.can_use_on(suit,&"toes"),"box shard requires a hand site")
	check(escape.start(&"wrist",Method.CUT,wall),"box shard at wall")
	escape.cancel()
	check(not suit.leaking and rare.usable(),"cancelled puncture leaves shard intact")
	check(escape.start(&"wrist",Method.CUT,wall),"restart wall puncture")
	escape.advance(10.0)
	check(suit.leaking and suit.durability==749.25 and not site.item and not rare.usable(),"first shard consumed for puncture only")
	check(common.can_use_on(suit,&"palm") and not Catalog.make(&"needle").can_use_on(suit,&"palm"),"ordinary cut only after puncture")
	b.set_sample_worn(&"suit",false)
	b.equip_binding(&"suit",Kind.LATEX_SUIT_II)
	suit = b.binding_at(&"suit")
	var stack = Catalog.make(&"sharp_shard")
	stack.stack_members.append(Catalog.shard(stack.rarity))
	stack.quantity = 2
	var ground = stage.GroundPickup.new()
	stage.get_node("GroundItems").add_child(ground)
	ground.drop_from(p,stack,true)
	stage._register_ground(ground)
	var magic = escape.telekinesis
	p._advance_cooldowns(p.CONTROL_COOLDOWN)
	var offer = magic.offer(ground,stack,&"fingers")
	check(offer.get("label","").begins_with("刺破") and not offer.reason,"remote puncture preview: "+offer.reason)
	check(magic.use(ground,stack,&"fingers"),"remote box shard")
	check(Slots._can_restore(State.capture(stage)),"save shard puncture in progress")
	var sheet = stage.get_node("Overlay/Location/BodyInspector")
	sheet._physics_process(10.0)
	check(suit.leaking and suit.durability==749.25 and ground.item==stack and stack.quantity==1 and stack.usable(),"one shard from stack punctures")
	p._advance_cooldowns(p.CONTROL_COOLDOWN)
	check(magic.offer(ground,stack,&"palm").get("label","").begins_with("切割"),"remote cut preview after puncture")
	check(magic.use(ground,stack,&"palm"),"remaining shard can cut")
	sheet._physics_process(10.0)
	check(is_equal_approx(suit.durability,349.65) and not ground.item,"second shard cuts 40 percent")
	b.apply_tool(&"wrist",Method.CUT,1.)
