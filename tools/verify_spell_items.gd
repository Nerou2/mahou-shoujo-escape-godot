extends SceneTree
var stage
var p
var q
var guard
var errors := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, reason: String):
	checks += 1
	if not ok:
		push_error(reason)
		errors += 1

func bind_stage():
	stage = current_scene
	p = stage.player
	q = stage.perception
	guard = stage.get_node("PatrolEncounter").units[0]
	for unit in stage.get_node("PatrolEncounter").units: unit.set_physics_process(false)
	p.invisible_left = 60.0

func talents():
	var menu = load("res://factory/talent_menu.gd").new()
	root.add_child(menu)
	menu._close_skills()
	var b = menu.build
	# A saved skill slot also spends a talent point. Isolate the allocation check.
	b.skills.clear()
	b.extra_slots = 0
	b.exchanged = 0
	b.progress.credit = 0
	b.points = Vector3i.ZERO
	b.sensitivity.clear()
	for i in 13:
		b.points = Vector3i(mini(5,i),clampi(i-5,0,4),maxi(0,i-9))
		menu._sync()
		check(b.sensitivity_remaining() == i>>1,"talent pair %d" % i)
		check(menu.save_button.disabled == (i>=2),"allocation gating %d" % i)
	menu._adjust_sensitive(&"sole",6)
	check(not menu.save_button.disabled and "6 / 6" in menu.sensitive_pool.text,"complete allocation")
	menu._adjust(0,-1)
	check(menu.save_button.disabled and b.sensitivity_remaining() == -1,"refund boundary")
	menu._adjust(0,1)
	for i in 5:
		menu.exchange_plus.pressed.emit()
		menu._adjust_sensitive(&"thigh_root",1)
		menu._adjust(2,1)
		check(b.remaining() == 0 and b.sensitivity_remaining() == 0 and b.sensitivity_budget() == 7+i, "exchange produces no pair bonus")
	check(menu.exchange_plus.disabled and menu.exchange_minus.disabled and b.budget()==17, "cap and spent refund guard")
	b.exchange(1)
	b.exchange(-1)
	check(b.exchanged == 5, "cannot bypass exchange controls")
	if not OS.get_cmdline_user_args().is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("exchange.png"))
	menu._adjust(2,-1)
	menu.exchange_minus.pressed.emit()
	check(b.exchanged == 4 and b.sensitivity_remaining() == -1 and menu.save_button.disabled, "refund must return sensitivity")
	menu._adjust_sensitive(&"thigh_root",-1)
	check(not menu.save_button.disabled and b.remaining()==0, "refunded exchange balanced")
	menu.queue_free()
	var catalog = load("res://factory/guide_catalog.gd")
	check(catalog._items().any(func(row):return row.title=="魔力小刀"),"catalog item")

func cast(spell):
	p._advance_cooldowns(p.cooldown_left(spell))
	p.mana = 90
	var code = p.cast_spell(spell)
	check(code == p.Spell.Result.STARTED,"began " + spell.resource_name)
	if code == p.Spell.Result.STARTED:
		p._advance_cast(12.0)
		check(not p.casting,"finished " + spell.resource_name)

func sense():
	var near = p.global_position + Vector2(25,0)
	guard.global_position = near
	guard.cargo.append(stage.Loot.master_key())
	check(q.sensed_cargo(guard).items.is_empty(),"unscanned cargo hidden")
	cast(p.PERCEPTION)
	var paid = p.mana
	check(p.cast_spell(p.PERCEPTION) == p.Spell.Result.INTERRUPTED and p.mana == paid, "scan cooldown keeps mana")
	q.magic_hud._process(0)
	var timer = q.magic_hud.readouts[p.PERCEPTION]
	check(q.magic_hud.buttons[p.PERCEPTION].disabled and timer.last_clock.y == timer.Phase.COOLDOWN and timer.clock.visible and timer.clock.text == "%ds" % ceili(p.cooldown_left(p.PERCEPTION)), "cooldown HUD")
	check(guard.sensed_cargo == 1 and "万能钥匙" in stage.describe_fixture(guard,false)[1],"perception reveals carried master")
	check(q.show_detail(q.indices.get(guard,-1)),"select guard")
	var marks = q.magic_hud.fixture_marks
	check(marks.contents.visible and marks.heading.text=="携带物品" and marks.listed.size()==1,"inventory UI")
	guard.cargo.append(stage.Loot.restraint_key())
	check(q.sensed_cargo(guard).items.size()==1,"post-scan changes stay hidden")
	cast(p.PERCEPTION)
	check(q.sensed_cargo(guard).items.size()==2 and marks.listed.size()==2,"repeat scan")
	check(q._has_tag(q.findings[q.indices[guard]]),"enemy with loot has a field marker")
	guard.global_position += Vector2(3000,3000)
	guard.cargo.append(stage.Loot.restraint_key())
	cast(p.PERCEPTION)
	check(guard.sensed_cargo==2,"out-of-view cargo hidden")
	guard.global_position=near
	var safe = stage.containers.filter(func(b):return b.kind=="safe")[0]
	var ordinary = stage.containers.filter(func(b):return b.room=="旧工具间")[0]
	var original = safe.global_position
	safe.global_position = ordinary.global_position
	q._scan_area = Rect2()
	cast(p.PERCEPTION)
	check(q.indices.has(safe) and not safe.loot.is_empty(),"safe in range")
	check(not q.sensed_contents(ordinary).items.is_empty(),"ordinary box detected")
	check(q.sensed_contents(safe).items.is_empty() and not q.sensed.has(safe.loot[0]),"safe contents hidden")
	var shown = stage.describe_fixture(ordinary,false)
	marks.present(shown)
	check(marks.contents.visible and marks.heading.text=="箱内物品","display ordinary box inventory")
	marks.present(stage.describe_fixture(safe,false))
	check(not marks.contents.visible,"safe has no inventory preview")
	q.sensed[safe.loot[0]] = true
	q._record_visible(safe.loot[0],safe.survey_bounds(),"legacy","",null,safe,true)
	check(q.anchor_for(q.findings[q.indices[safe.loot[0]]]) == Vector2.INF and q.sensed_contents(safe).items.is_empty(),"old safe discovery hidden")
	safe.global_position = original

func knife():
	var blade = p.Talents.BLADE
	check(p.cast_spell(blade) == p.Spell.Result.STARTED,"start cancellable cast")
	p.cancel_cast()
	check(p.magic_knife == null,"cancelled cast has no item")
	cast(blade)
	var knife = p.magic_knife
	check(knife.icon != null and knife.icon != stage.Loot.Knife.icon, "magic knife icon")
	check(knife.inspect_model != null and knife.inspect_model != stage.Loot.Knife.inspect_model, "magic knife model")
	check(knife != null and knife.remaining_uses == 2 and knife.effect_fraction == stage.Loot.Knife.effect_fraction,"knife template")
	var drops = stage.get_node("GroundItems").get_children().filter(func(g):return g.item == knife)
	check(drops.size()==1 and drops[0].settled and drops[0].global_position.distance_to(p.global_position)<=19,"spawned on nearby floor")
	var mana = p.mana
	check(p.cast_spell(blade)==p.Spell.Result.INTERRUPTED and p.mana==mana and p.magic_knife==knife,"cooldown still blocks a second cast")
	var slot = p.Inventory.Slot.LEFT_HAND
	var height = p.held_height(slot)
	check(p.inventory.receive(knife,slot,height,height),"receive magic knife")
	drops[0].finish_remote_pickup()
	q.magic_hud._process(0)
	check(q.magic_hud.buttons[blade].disabled,"cooldown active")
	p._advance_cooldowns(p.cooldown_left(blade))
	q.magic_hud._process(0)
	check(not q.magic_hud.buttons[blade].disabled,"one knife leaves one slot")
	cast(blade)
	check(p.magic_knife_count()==2 and p.blade_uses_left()==4,"second cast adds an independent knife")
	p._advance_cooldowns(p.cooldown_left(blade))
	q.magic_hud._process(0)
	mana = p.mana
	check(q.magic_hud.buttons[blade].disabled and p.cast_spell(blade)==p.Spell.Result.INTERRUPTED and p.mana==mana,"third cast blocked without payment")
	p.body.equip_binding(&"wrist")
	var target = p.body.binding_at(&"wrist")
	var before = target.max_durability
	check(p.escape.start(&"wrist",knife.use_method,slot),"normal tool action")
	p.escape.advance(12.0)
	check(target.max_durability < before,"cut lowered durability")
	check(knife.remaining_uses==1,"spend held durability")
	check(p.blade_uses_left()==3,"only the held knife was used")

func reload_snapshot(snapshot):
	var slots = load("res://factory/save_slots.gd")
	check(slots._can_restore(snapshot),"valid save")
	var invalid = snapshot.duplicate(true)
	invalid.shift.units[0].sensed_cargo = invalid.shift.units[0].cargo.size()+1
	check(not slots._can_restore(invalid),"reject excess sensed cargo")
	invalid = snapshot.duplicate(true)
	invalid.items.erase("knives")
	invalid.items.knife = invalid.items.records.size()+1
	check(not slots._can_restore(invalid),"reject missing magic knife")
	invalid = snapshot.duplicate(true)
	for ids in [[1,1],[1,2,3],["1"],[0],[snapshot.items.records.size()+1]]:
		invalid.items.knives = ids
		check(not slots._can_restore(invalid),"reject duplicate, excessive or invalid knife IDs")
	invalid = snapshot.duplicate(true)
	invalid.build.exchanged = 6
	check(not slots._can_restore(invalid),"reject excess talent exchange")
	invalid = snapshot.duplicate(true)
	invalid.actor.values.spell_cooldowns = {p.BOLT.resource_path: -1.0}
	check(not slots._can_restore(invalid),"reject negative cooldown")
	invalid = snapshot.duplicate(true)
	invalid.items.knife_limit = 0
	check(not slots._can_restore(invalid),"reject invalid knife limit")
	check(slots.load_run(self,bytes_to_var(var_to_bytes(snapshot))),"load")
	await scene_changed
	await physics_frame
	bind_stage()

func run():
	await talents()
	stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	p = stage.get_node("Player")
	p.build.exchanged = 0
	p.build.skills.clear()
	p.build.extra_slots = 0
	p.build.points = Vector3i(2,4,6)
	p.build.loadout.clear()
	p.build.equip(p.Talents.BLADE,true)
	p.build.sensitivity.clear()
	p.build.sensitivity[&"sole"]=6
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	bind_stage()
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	sense()
	knife()
	p.build.exchange(1)
	p.build.adjust_sensitivity(&"sole",1)
	await reload_snapshot(stage.RunState.capture(stage))
	check(p.build.exchanged==1 and p.build.sensitivity_remaining()==0,"exchange restored")
	var hand = p.Inventory.Slot.LEFT_HAND
	var knife_item = p.inventory.item_at(hand)
	check(knife_item in p.magic_knives and knife_item.remaining_uses==1 and knife_item.use_method == stage.Loot.Knife.use_method,"restore held knife")
	check(guard.sensed_cargo == 3 and q.sensed_cargo(guard).items.size()==2,"persist sensed stacks")
	var ground = stage.get_node("GroundItems").get_children().filter(func(g):return g.item in p.magic_knives)[0]
	var second = ground.item
	check(second!=knife_item and second.remaining_uses==2 and p.blade_full(),"restore independent floor knife")
	var original = guard.cargo.duplicate()
	guard.global_position = ground.global_position
	guard.begin_pickup(ground)
	guard.advance_pickup(guard.PICKUP_SECONDS * 0.5)
	check(second.usable() and ground.item == second,"blade stays usable during pickup")
	guard.advance_pickup(guard.PICKUP_SECONDS * 0.5)
	check(not second.usable() and not ground.item and guard.cargo==original,"patrol pickup dispels only the floor knife")
	q.magic_hud._process(0)
	check(not q.magic_hud.buttons[p.Talents.BLADE].disabled and p.magic_knife==knife_item,"pickup immediately frees capacity")
	var old_knife = stage.RunState.capture(stage)
	old_knife.items.knife = old_knife.items.knives[0]
	old_knife.items.erase("knives")
	old_knife.items.erase("knife_limit")
	old_knife.items.records[old_knife.items.knife-1][0] = 2
	var seized_save = old_knife.duplicate(true)
	seized_save.items.held[hand] = 0
	var unit = seized_save.shift.units[0]
	var original_size = unit.cargo.size()
	unit.cargo.push_front(seized_save.items.knife)
	unit.sensed_cargo += 1
	await reload_snapshot(seized_save)
	check(not p.has_magic_knife() and guard.cargo.size()==original_size and guard.sensed_cargo==3,"migrate seized knife out of legacy cargo")
	await reload_snapshot(old_knife)
	check(p.magic_knife.remaining_uses == 1, "old three-use knife keeps its last use")
	cast(p.Talents.BLADE)
	p.inventory.use_held(hand)
	check(p.magic_knife_count()==1 and not p.inventory.item_at(hand),"depleted knife removed independently")
	q.magic_hud._process(0)
	check(q.magic_hud.buttons[p.Talents.BLADE].disabled and p.cooldown_left(p.Talents.BLADE)>0,"cooldown independent of knife count")
	await reload_snapshot(stage.RunState.capture(stage))
	check(p.magic_knife_count()==1 and p.cooldown_left(p.Talents.BLADE)>0,"save excludes spent knife and keeps cooldown")
	cast(p.Talents.BLADE)
	var dropped = stage.get_node("GroundItems").get_children().filter(func(g):return g.item in p.magic_knives)
	check(p.inventory.receive(dropped[0].item,hand,p.held_height(hand),p.held_height(hand)),"take one before inspection")
	dropped[0].finish_remote_pickup()
	var cargo_size = guard.cargo.size()
	var removed = p.magic_knives.duplicate()
	check(stage.confiscate_items(guard)==2 and guard.cargo.size()==cargo_size,"inspection counts both but carries neither")
	check(not p.has_magic_knife() and not p.inventory.item_at(hand),"seized knives vanish")
	cast(p.Talents.BLADE)
	var kept = p.magic_knife
	var node = stage.get_node("GroundItems").get_children().filter(func(g):return g.item==kept)[0]
	node.finish_remote_pickup()
	p.inventory.pockets[0] = kept
	cast(p.Talents.BLADE)
	var seized = p.magic_knives[1]
	stage.reset_after_custody()
	check(p.magic_knife_count()==1 and not seized.usable() and not stage.containers.any(func(b):return b.loot.has(seized)),"no restock on custody")
	check(p.inventory.pockets[0]==kept and p.magic_knife==kept,"custody preserves protected knife")
	check(stage.confiscate_items(guard)==0 and p.inventory.pockets[0]==kept and p.magic_knife==kept and kept.usable(),"patrol cannot detect or dispel pocket knife")
	p.inventory.move_pocket_item(p.Inventory.Slot.size(),hand,p.held_height(hand))
	check(stage.confiscate_items(guard)==1 and not p.has_magic_knife(),"withdrawn knife is dispelled on inspection")
	guard.take_hit(guard.health,false)
	check(not stage.get_node("GroundItems").get_children().any(func(g):return g.item==seized or g.item in removed or g.item==kept),"no enemy knife drops")
	p._advance_cooldowns(p.cooldown_left(p.Talents.BLADE))
	q.magic_hud._process(0)
	check(not q.magic_hud.buttons[p.Talents.BLADE].disabled,"spell re-enabled")
	var legacy = stage.RunState.capture(stage)
	legacy.build.erase("exchanged")
	legacy.actor.values.erase("spell_cooldowns")
	legacy.actor.values.blade_uses=2
	legacy.build.sensitivity[&"sole"]=7
	legacy.build.sensitivity[&"thigh_root"]=5
	await reload_snapshot(legacy)
	check(p.magic_knife != null and p.magic_knife.remaining_uses==2,"old charges")
	check(p.build.sensitivity_remaining()==0 and p.build.sensitivity[&"sole"]==4,"old talent ratio")
	var first = stage.get_node("GroundItems").get_children().filter(func(g):return g.item==p.magic_knife)[0]
	var pos = first.global_position
	first.finish_remote_pickup()
	p.magic_knife.use_once()
	p.magic_knife.use_once()
	cast(p.Talents.BLADE)
	check(stage.get_node("GroundItems").get_child(-1).global_position.distance_to(pos)>0.001,"randomized placement")
	unload_current_scene()
	await create_timer(1.0).timeout
	print("RESULT SPELL_ITEMS ",checks," checks ",errors," errors")
	quit(int(errors>0))
