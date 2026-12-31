extends SceneTree

const Catalog := preload("res://items/catalog.gd")
const Slots := preload("res://factory/save_slots.gd")
const Loot := preload("res://factory_loot.gd")
var checks := 0
var errors := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, reason: String):
	checks += 1
	if not ok:
		errors += 1
		push_error(reason)

func run():
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p = stage.get_node("Player")
	var spell = p.Talents.DAZZLE
	p.build.loadout.clear()
	p.build.points = Vector3i(0,0,1)
	p.build.equip(spell,true)
	check(p.build.loadout.is_empty(),"dazzle needs two slots")
	p.build.points.z = 2
	p.build.equip(spell,true)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.pleasure.value = 0
	p.mana = 19
	check(p.cast_spell(spell)==p.Spell.Result.NO_MANA and p.mana==19 and p.cooldown_left(spell)==0,"reject below 20 mana")
	p.mana = 100
	var e = stage.get_node("PatrolEncounter")
	var a = e.units[0]
	var b = e.units[1]
	for unit in e.enemies: unit.global_position = p.global_position + Vector2(180,0)
	check(stage.spell_reach(spell)==40.0,"one metre radius")
	a.global_position = p.global_position + Vector2(stage.spell_reach(spell),0)
	b.global_position = p.global_position + Vector2(stage.spell_reach(spell)+1,0)
	check(p.build.used_slots()==2 and p.cast_seconds(spell)==0 and spell.cooldown==3,"two slot instant spell")
	check(p.cast_spell(spell)==p.Spell.Result.STARTED and not p.casting and p.mana==80,"instant payment")
	check(a.down_left==3 and a.is_stunned() and b.down_left==0 and b.dazzle_rank==0,"area and first stun")
	check(p.cast_spell(spell)==p.Spell.Result.INTERRUPTED and p.mana==80 and a.dazzle_rank==1,"cooldown rejection")
	var data = stage.RunState.capture(stage)
	check(Slots._can_restore(data) and data.shift.units[0].dazzle_left==15,"save with resistance")
	data.shift.units[0].dazzle_rank=4
	check(not Slots._can_restore(data),"invalid resistance")
	b.global_position = p.global_position + Vector2(-10,0)
	for duration in [1.5,0.5,0.0]:
		check(a.resistance_text().contains("%.1f 秒" % duration if duration else "免疫"),"next stun preview")
		p._advance_cooldowns(3)
		a._physics_process(3.0)
		p.cast_spell(spell)
		check(a.down_left==duration and a.is_stunned()==(duration>0),"falloff %.1f" % duration)
		if duration==1.5: check(b.down_left==3,"independent target")
	a.take_hit(0,true,19)
	a._physics_process(14.9)
	check(a.dazzle_rank==3,"resistance renewed on immunity")
	a._physics_process(0.1)
	check(a.dazzle_rank==0 and a.dazzle() and is_equal_approx(a.down_left,4.0),"expiry and longer stun preserved")
	a._physics_process(5.0)
	a._physics_process(10.0)
	check(a.dazzle() and a.down_left==3,"full stun restored")
	var seen := {}
	var ordinary := 0
	for box in stage.containers:
		if box.passcode.is_empty(): ordinary += 1
	var supplies := Catalog.ids("tool").duplicate()
	for id in Catalog.ids("general"):
		if not Catalog.once(id): supplies.append(id)
	check(Catalog.make(&"energy_pouch").supply_id in supplies,"repeatable general supply allowed")
	check(Catalog.make(&"watch").supply_id not in supplies and &"watch" not in supplies,"unique relic excluded from extra supplies")
	var totals := [0,0]
	var most_added := 0
	for i in 128:
		for box in stage.containers: box.loot.clear()
		seed(i)
		Loot._base_stock(stage.containers,stage.card_rooms,false,i%2==1,i%101,i%3==0)
		var baseline := {}
		for box in stage.containers:
			baseline[box] = box.loot.map(func(it):return [it.display_name,it.rarity,it.key_for])
			for it in box.loot:
				if it.supply_id in supplies: totals[0]+=1
			box.loot.clear()
		seed(i)
		Loot._supplied_stock(stage.containers,stage.card_rooms,false,i%2==1,i%101,i%3==0)
		var count := 0
		var extras := 0
		for box in stage.containers:
			var old: Array = baseline[box]
			check(box.loot.slice(0,old.size()).map(func(it):return [it.display_name,it.rarity,it.key_for])==old,"original stock preserved")
			most_added=maxi(most_added,box.loot.size()-old.size())
			for added in box.loot.slice(old.size()):
				check(box.passcode.is_empty(),"ordinary bonus bins only")
				check(added.supply_id in supplies,"additional consumable")
				extras+=1
			var rings = box.loot.filter(func(item): return item.is_garter).size()
			if rings: check(rings==1 and box.passcode.is_empty(),"separate ordinary containers")
			count += rings
		check(extras==floori(ordinary/2.0),"one extra consumable per two bins")
		totals[1]+=extras
		seen[count]=true
		check(count in [1,2],"quota seed %d" % i)
	check(most_added>1,"multiple bonus items can land in one bin")
	print("SUPPLIES max per bin ",most_added,", ",ordinary," ordinary bins, 128 runs base + extras ",totals)
	check(seen.size()==2,"both quotas occur")
	unload_current_scene()
	await create_timer(0.3).timeout
	print("DAZZLE ",checks," checks ",errors," errors")
	quit(int(errors>0))
