extends SceneTree

const Slots := preload("res://factory/save_slots.gd")
const Spell := preload("res://player/spell.gd")
const Build := preload("res://player/talent_build.gd")
const Skills := Build.Skills
const Guide := preload("res://factory/guide_catalog.gd")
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
	for i in [skill_index,sage]:
		var icon = strip.buttons[i].icon
		check(icon.region.end.x <= icon.atlas.get_width(), "icon inside atlas")
	check(Guide.entries(Guide.Page.EFFECTS)[sage].title == "大贤者","guide entry")
	var tape = Guide.Loot.recording(&"ecstasy",3)
	check(tape.inspect_model != null and tape.rarity == tape.Rarity.RARE,"rare tape and inspection model")
	var badge = hud.spell_readout(cloak)
	check(badge.method == Spell.Method.FREE and badge.odds.text == "100%" and not badge.mouth.required and not badge.hands.required, "HUD shows free method")
	p.mana = 0
	check(p.cast_spell(cloak)==Spell.Result.NO_MANA and p.sage_ready,"no mana")
	p.mana = 100
	p.invisible_cooldown = 1.0
	check(p.cast_spell(cloak)==Spell.Result.INTERRUPTED and p.sage_ready, "cooldown")
	p.invisible_cooldown = 0
	check(p.cast_spell(p.UNLOCK)==Spell.Result.NO_TARGET and p.sage_ready,"missing target")
	check(p.cast_spell(Build.CALM)==Spell.Result.INTERRUPTED and p.sage_ready,"spell not equipped")
	check(p.cast_spell(p.UNLOCK,&"wrist")==Spell.Result.STARTED,"start unlock")
	check(p.body.unlock(&"wrist"),"remove target during chant")
	if p.casting: p._advance_cast(10)
	check(p.sage_ready and not p.casting, "lock gone during windup")
	p.body.equip_binding(&"wrist",p.body.Binding.Kind.HANDCUFFS)
	check(p.cast_spell(cloak)==Spell.Result.STARTED and p.casting==cloak and p.sage_ready, "windup still required")
	p.cancel_cast()
	check(p.sage_ready,"cancelled chant")
	trigger(p)
	p.mana = 100
	hud._process(0)
	check(not hud.buttons[cloak].disabled, "enabled despite restraints")
	check(p.cast_spell(cloak)==Spell.Result.STARTED and p.mana==70,"charge normal cost")
	var data = bytes_to_var(var_to_bytes(stage.RunState.capture(stage)))
	if not Slots.load_run(self,data):
		check(false,"load chant")
		return
	await scene_changed
	await physics_frame
	stage = current_scene
	p = stage.player
	check(not has_meta(&"load_error") and p.sage_ready and p.casting==cloak, "save and resume with charge")
	if p.casting: p._advance_cast(10)
	check(p.invisible_left>0 and not p.sage_ready,"successful cast spends exactly one")
	hud = stage.get_node("Overlay/Location/MagicHUD")
	hud._process(0)
	sheet = stage.get_node("Overlay/Location/BodyInspector")
	sheet._select(&"wrist")
	sheet._refresh_spells()
	sheet.effects._refresh()
	check(sheet.unlock_spell.visible and sheet.unlock_spell.disabled and not sheet.effects.buttons[sage].visible, "inspector and buff reset")
	check(hud.buttons[p.PERCEPTION].disabled and p.cast_spell(p.PERCEPTION)==Spell.Result.NO_METHOD,"no second charge")
	p.advance_condition(15.5,true)
	check(p.invisible_cooldown > 29.0,"normal cooldown after effect")
	trigger(p)
	p.mana = 100
	check(p.cast_spell(p.PERCEPTION)==Spell.Result.STARTED, "new charge")
	if p.casting: p._advance_cast(10)
	check(not p.sage_ready and p.cooldown_left(p.PERCEPTION)==3.0,"regular cooldown")

func run() -> void:
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p = stage.get_node("Player")
	p.build.loadout.clear()
	p.build.points = Vector3i(0,0,3)
	p.build.equip(Build.INVISIBLE,true)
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
	for slot in p.body._worn.keys(): p.body._remove_binding(slot)
	ranks(p,stage.get_node("Overlay/Location/MagicHUD"))
	await verify_charge(stage)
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
