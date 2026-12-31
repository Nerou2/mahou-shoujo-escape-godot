extends SceneTree

const Slots := preload("res://factory/save_slots.gd")
const Spell := preload("res://player/spell.gd")
const Build := preload("res://player/talent_build.gd")
const Skills := Build.Skills
const Guide := preload("res://factory/guide_catalog.gd")
const Terms := preload("res://factory/terms.gd")
const Catalog := preload("res://items/catalog.gd")
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("Sage: " + label)

func recover(p, seconds: float) -> void:
	# Rest starts on a fresh tick after movement unlocks.
	var locked: float = p.pleasure.lock_left
	p._physics_process(locked)
	p._physics_process(seconds - locked)

func trigger(p) -> void:
	p.pleasure.gain(p.pleasure.maximum)
	recover(p, 40.0)

func reload_run(stage, label: String) -> bool:
	var data = bytes_to_var(var_to_bytes(stage.RunState.capture(stage)))
	if label == "active invisibility":
		check(Slots._can_restore(data), "save accepts an active sage effect")
		var legacy = data.duplicate(true)
		legacy.actor.values.erase("sage_cooldowns")
		check(Slots._can_restore(legacy), "save predating sage timers remains readable")
		for invalid in [false, {"missing_spell":true}, {Build.INVISIBLE.id:1}, {Build.INVISIBLE.id:false}]:
			legacy.actor.values.sage_cooldowns = invalid
			check(not Slots._can_restore(legacy), "save rejects invalid sage timer " + str(invalid))
	if not Slots.load_run(self,data):
		check(false,"load " + label)
		return false
	await scene_changed
	await physics_frame
	check(not has_meta(&"load_error"),"restore " + label)
	return not has_meta(&"load_error")

func ranks(p, hud) -> void:
	for rank in 4:
		p.build.skills.clear()
		if rank: p.build.skills[&"ecstasy"] = rank
		p.pleasure.maximum = 120.0
		for level in [0,30,60,90]:
			p.pleasure.value = level
			var expected: float = ([0.0,0.5,1.0,1.0] if rank else [1.0,1.0,1.0,0.5])[level/30]
			check(is_equal_approx(p.cast_chance(p.PERCEPTION,p.cast_method(p.PERCEPTION)),expected),"curve %d at %d" % [rank,level])
			check(hud.spell_readout(p.PERCEPTION).chance == roundi(expected*1000),"live odds")
		p.mana = p.mana_limit
		p.pleasure.gain(60)
		check(is_equal_approx(p.mana,p.mana_limit * (0.875 if rank>=2 else 0.75)),"scaled mana loss")
		check(p.sage_ready == (rank==3),"grant rank %d" % rank)
		recover(p, 60.0)
	p.pleasure.maximum = 100.0

func verify_charge(stage) -> void:
	var p = stage.player
	var hud = stage.get_node("Overlay/Location/MagicHUD")
	var sheet = stage.get_node("Overlay/Location/BodyInspector")
	var strip = sheet.effects
	var sage = strip.Id.SAGE
	var cloak = Build.INVISIBLE
	check(not p.busy_for_spell(), "recovered after rank samples")
	p.body.equip_binding(&"palm")
	p.body.equip_binding(&"mouth",p.body.Binding.Kind.BALL_GAG,true)
	check(cloak.best_method(p.body) == Spell.Method.NONE,"both parts blocked")
	check(p.body.add_lock(&"mouth"),"lock for inspector")
	sheet._select(&"mouth")
	sheet._refresh_spells()
	check(sheet.unlock_spell.visible and sheet.unlock_spell.disabled and p.unlock_cost(p.UNLOCK,&"mouth")==p.LockBlock.CONTACT, "free chant still requires lock contact")
	var before: float = p.mana
	check(p.cast_spell(p.UNLOCK,&"mouth")==Spell.Result.NO_TARGET and p.mana==before and p.sage_ready, "unreachable lock keeps mana and charge")
	# Cuffs supply a reachable lock in both rope and leather runs.
	p.body.equip_binding(&"wrist",p.body.Binding.Kind.HANDCUFFS)
	sheet._select(&"wrist")
	sheet._refresh_spells()
	check(sheet.unlock_spell.visible and not sheet.unlock_spell.disabled, "inspector override")
	strip._refresh()
	var skill_index = strip.first_skill + strip.skill_ids.find(&"ecstasy")
	check(strip.buttons[skill_index].visible and strip.buttons[sage].visible, "separate skill and charge")
	strip.hovered = skill_index
	strip._show_name()
	check(strip.caption.text.contains("冷却翻倍"), "in-game skill caption includes the cooldown cost")
	strip.hovered = -1
	strip._show_name()
	for i in [skill_index,sage]:
		var icon = strip.buttons[i].icon
		check(icon.region.end.x <= icon.atlas.get_width(), "icon inside atlas")
	var entry = Guide.entries(Guide.Page.EFFECTS)[sage]
	check(entry.title == "大贤者" and entry.sections["影响"].contains("冷却翻倍"),"guide entry explains double cooldown")
	check(Skills.rank_effect(&"ecstasy",3).contains("冷却翻倍"),"rank three explains double cooldown")
	var tape = Guide.Loot.recording(&"ecstasy",3)
	check(tape.inspect_model != null and tape.rarity == tape.Rarity.RARE,"rare tape and inspection model")
	var badge = hud.spell_readout(cloak)
	var double_time = hud.Readout.time_text(2.0 * cloak.cooldown)
	check(hud.buttons[cloak].accessibility_description.contains("现身后冷却 " + double_time), "HUD previews next sage cooldown")
	check(badge.method == Spell.Method.FREE and badge.odds.text == "100%" and not badge.mouth.required and not badge.hands.required, "HUD shows free method")
	p.mana = 0
	check(p.cast_spell(cloak)==Spell.Result.NO_MANA and p.sage_ready,"no mana")
	p.mana = 100
	p.invisible_cooldown = 1.0
	check(p.cast_spell(cloak)==Spell.Result.INTERRUPTED and p.sage_ready, "cooldown")
	p.invisible_cooldown = 0
	check(p.cast_spell(p.UNLOCK)==Spell.Result.NO_TARGET and p.sage_ready,"missing target")
	check(p.cast_spell(Build.MUSCLE)==Spell.Result.INTERRUPTED and p.sage_ready,"spell not equipped")
	check(p.cast_spell(p.UNLOCK,&"wrist")==Spell.Result.STARTED,"start unlock")
	check(p.body.unlock(&"wrist"),"remove target during chant")
	if p.casting: p._advance_cast(10)
	check(p.sage_ready and not p.casting and p.cooldown_left(p.UNLOCK)==0, "lock gone during windup")
	p.body.equip_binding(&"wrist",p.body.Binding.Kind.HANDCUFFS)
	check(p.cast_spell(cloak)==Spell.Result.STARTED and p.casting==cloak and p.sage_ready, "windup still required")
	p.cancel_cast(true)
	check(p.sage_ready and not p.invisible_left and p.cooldown_left(cloak)==0,"cancelled chant")
	trigger(p)
	p.mana = 100
	hud._process(0)
	check(not hud.buttons[cloak].disabled, "enabled despite restraints")
	check(p.cast_spell(cloak)==Spell.Result.STARTED and p.mana==70,"charge normal cost")
	if not await reload_run(stage,"chant"): return
	stage = current_scene
	p = stage.player
	check(p.sage_ready and p.casting==cloak, "save and resume with charge")
	if p.casting: p._advance_cast(10)
	check(p.invisible_left==cloak.duration and not p.sage_ready and p.cooldown_left(cloak)==0,"charge spent before invisibility cooldown")
	hud = stage.get_node("Overlay/Location/MagicHUD")
	hud._process(0)
	sheet = stage.get_node("Overlay/Location/BodyInspector")
	sheet._select(&"wrist")
	sheet._refresh_spells()
	sheet.effects._refresh()
	check(sheet.unlock_spell.visible and sheet.unlock_spell.disabled and not sheet.effects.buttons[sage].visible, "inspector and buff reset")
	check(hud.buttons[p.PERCEPTION].disabled and p.cast_spell(p.PERCEPTION)==Spell.Result.NO_METHOD,"no second charge")
	check(hud.buttons[cloak].accessibility_description.contains("现身后冷却 " + double_time), "HUD retains the cooldown of a spent sage charge")
	if not await reload_run(stage,"active invisibility"): return
	p = current_scene.player
	check(p.invisible_left>0 and not p.sage_ready and p.cooldown_left(cloak)==0,"invisibility still active after load")
	p.advance_condition(p.invisible_left + 0.5)
	check(is_equal_approx(p.cooldown_left(cloak),2.0*cloak.cooldown - 0.5),"double invisibility cooldown minus spillover")
	trigger(p)
	p.mana = 100
	check(p.cast_spell(p.PERCEPTION)==Spell.Result.STARTED, "new charge")
	if p.casting: p._advance_cast(10)
	var base: float = p.PERCEPTION.cooldown
	check(not p.sage_ready and is_equal_approx(p.cooldown_left(p.PERCEPTION),2.0*base),"double perception cooldown")
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.advance_condition(base)
	check(p.cast_spell(p.PERCEPTION)==Spell.Result.INTERRUPTED,"still blocked after one base cooldown")
	hud = current_scene.get_node("Overlay/Location/MagicHUD")
	hud._process(0)
	check(is_equal_approx(hud.spell_readout(p.PERCEPTION).cooldown_fraction,0.5), "HUD reaches half at one base cooldown")
	p.advance_condition(base)
	p.pleasure.value = p.pleasure.maximum * 0.75
	check(p.cast_spell(p.PERCEPTION)==Spell.Result.STARTED,"recast when double cooldown ends")
	if p.casting: p._advance_cast(10)
	check(is_equal_approx(p.cooldown_left(p.PERCEPTION),base),"next perception has normal cooldown")
	hud._process(0)
	check(hud.buttons[p.PERCEPTION].accessibility_description.contains("冷却 " + hud.Readout.time_text(base)), "HUD returns to base cooldown")

func verify_delayed(stage) -> void:
	var p = stage.player
	var calm = Build.CALM
	var cloak = Build.INVISIBLE
	p.advance_condition(2.0*cloak.cooldown)
	trigger(p)
	p.mana = p.mana_limit
	p.pleasure.value = p.pleasure.maximum * 0.75
	check(p.sage_ready and p.cast_spell(calm)==Spell.Result.STARTED,"start calm with charge")
	if p.casting: p._advance_cast(10)
	check(not p.sage_ready and p.pleasure.calm_left==calm.duration and p.cooldown_left(calm)==0,"calm waits for effect end")
	# Both effects can be active at once, each with its own cooldown.
	check(p.cast_spell(cloak)==Spell.Result.STARTED,"ordinary cloak during calm")
	if p.casting: p._advance_cast(10)
	if not await reload_run(stage,"sage calm and ordinary cloak"): return
	p = current_scene.player
	check(p.invisible_left>0 and p.pleasure.calm_left>0 and p.cooldown_left(calm)==0,"both effects resume before cooldown")
	p.reveal_on_damage(1.0)
	check(p.cooldown_left(cloak)==cloak.cooldown,"ordinary reveal ignores earlier sage casts")
	p.advance_condition(p.pleasure.calm_left + 0.5)
	check(is_equal_approx(p.cooldown_left(calm),2.0*calm.cooldown - 0.5),"double calm cooldown minus spillover")
	p.advance_condition(p.cooldown_left(calm))
	p.pleasure.value = p.pleasure.maximum * 0.75
	check(p.cast_spell(calm)==Spell.Result.STARTED,"ordinary calm after sage calm")
	if p.casting: p._advance_cast(10)
	p.advance_condition(calm.duration)
	check(p.cooldown_left(calm)==calm.cooldown,"next calm has normal cooldown")

func verify_modifiers(p) -> void:
	p.advance_condition(2.0*Build.CALM.cooldown)
	p.build.extra_slots += Skills.COST[&"lucid"]
	p.build.skills[&"lucid"] = 2
	Terms.install({"cooldown":1,"shared":1})
	trigger(p)
	p.mana = p.mana_limit
	check(p.sage_ready and p.cast_spell(p.PERCEPTION)==Spell.Result.STARTED,"cast with cooldown modifiers")
	if p.casting: p._advance_cast(10)
	var normal: float = p.PERCEPTION.cooldown * 0.8 * 1.2
	check(is_equal_approx(p.cooldown_left(p.PERCEPTION),2.0*normal),"sage stacks with lucid and longer cooldowns")
	check(p.cooldown_left(p.UNLOCK)==2.0,"shared lockout is not doubled")
	trigger(p)
	p.mana = p.mana_limit
	check(p.sage_ready and p.cast_spell(Build.INVISIBLE)==Spell.Result.STARTED,"cast cloak with cooldown modifiers")
	if p.casting: p._advance_cast(10)
	p.reveal_on_damage(1.0)
	check(is_equal_approx(p.cooldown_left(Build.INVISIBLE),2.0*Build.INVISIBLE.cooldown*0.8*1.2),"early reveal starts full modified double cooldown")
	Terms.install()
	p.build.skills.erase(&"lucid")
	p.build.extra_slots -= Skills.COST[&"lucid"]

func cast_blink(p) -> bool:
	for i in 8:
		var at: Vector2 = p.global_position + Vector2.from_angle(i*TAU/8)*40
		if p.blink_allowed.call(at):
			return p.cast_spell(Build.BLINK,&"",null,&"",at)==Spell.Result.STARTED
	return false

func verify_dagger(stage) -> void:
	var p = stage.player
	var blink = Build.BLINK
	var hand = p.Inventory.Slot.LEFT_HAND
	var pocket = p.Inventory.Slot.size()
	trigger(p)
	p.mana = p.mana_limit
	p.inventory.remove_at(hand)
	check(p.inventory.receive(Catalog.make(&"dagger"),hand,1),"carry dagger")
	check(p.cast_spell(blink,&"",null,&"",p.global_position)==Spell.Result.NO_TARGET and p.sage_ready and p.cooldown_left(blink)==0,"invalid blink keeps charge")
	check(cast_blink(p) and not p.sage_ready and p.cooldown_left(blink)==2.0*p.DAGGER_COOLDOWN,"instant sage blink doubles dagger cooldown")
	p.advance_condition(5.0)
	p.inventory.move_pocket_item(hand,pocket,1)
	check(p.cooldown_left(blink)==2.0*blink.cooldown - 5.0,"stowing dagger restores elapsed double cooldown")
	if not await reload_run(stage,"sage blink without dagger"): return
	p = current_scene.player
	var elapsed: float = 2.0*blink.cooldown - p.cooldown_left(blink)
	p.inventory.move_pocket_item(pocket,hand,1)
	check(elapsed>=5.0 and elapsed<2.0*p.DAGGER_COOLDOWN and is_equal_approx(p.cooldown_left(blink),2.0*p.DAGGER_COOLDOWN - elapsed),"restored dagger uses the same elapsed time")
	p.advance_condition(p.cooldown_left(blink))
	p.pleasure.value = p.pleasure.maximum * 0.75
	check(cast_blink(p) and p.cooldown_left(blink)==p.DAGGER_COOLDOWN,"ordinary blink replaces the previous sage timer")
	p.inventory.move_pocket_item(hand,pocket,1)
	check(p.cooldown_left(blink)==blink.cooldown,"ordinary blink restores ordinary full cooldown")

func run() -> void:
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p = stage.get_node("Player")
	p.build.loadout.clear()
	p.build.points = Vector3i(0,0,7)
	p.build.equip(Build.INVISIBLE,true)
	p.build.equip(Build.CALM,true)
	p.build.equip(Build.BLINK,true)
	p.build.skills.clear()
	p.build.progress.tapes[&"ecstasy"] = 6
	p.build.extra_slots = 0
	check(Skills.group(&"ecstasy")==2 and not p.build.set_skill(&"ecstasy",true),"rare and needs more than three slots")
	p.build.extra_slots = 1
	check(p.build.set_skill(&"ecstasy",true) and p.build.skill(&"ecstasy")==3,"four slots")
	seed(812)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	ranks(p,stage.get_node("Overlay/Location/MagicHUD"))
	await verify_charge(stage)
	await verify_delayed(current_scene)
	verify_modifiers(current_scene.player)
	await verify_dagger(current_scene)
	# The audio mixer releases voices in real time even with fixed FPS.
	for channel in current_scene.find_children("*","AudioStreamPlayer",true,false):
		channel.stop()
	unload_current_scene()
	await process_frame
	var deadline := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(5)
		await process_frame
	print("SAGE ",checks," checks ",errors," errors")
	quit(int(errors>0))
