extends SceneTree

const Catalog := preload("res://items/catalog.gd")
const Slots := preload("res://factory/save_slots.gd")
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("Combat recovery: " + label)

func recovered(p, seconds := 1.0) -> float:
	var before: float = p.stamina
	p.recover_stamina(seconds)
	return p.stamina - before

func play(rank: int) -> void:
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p = stage.get_node("Player")
	p.build.loadout.clear()
	p.build.points = Vector3i(0,0,3)
	p.build.equip(p.Talents.BLINK,true)
	p.build.skills = {&"breath":1}
	if rank: p.build.skills[&"focus"] = rank
	seed(812)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var encounter = stage.get_node("PatrolEncounter")
	var drone = encounter.units.filter(func(unit): return unit.kind == unit.Kind.DRONE).front()
	var box = encounter.units.filter(func(unit): return unit.kind == unit.Kind.BOX).front()
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.pleasure.value = 0
	p.stamina = p.stamina_limit * .65
	var normal := recovered(p)
	check(is_equal_approx(normal,(3.0 + p.strength * .1)*1.25), "out of combat with breathing bonus")
	p.body.equip_binding(&"ankle")
	check(p.stamina_lock_left == 0.0, "out-of-combat equipment")
	drone.begin_chase()
	var rate: float = [1.0,.3,.6,.6][rank]
	p.spend_stamina(2)
	check(is_equal_approx(recovered(p),normal*rate), "voluntary spend at rank %d" % rank)
	var before: float = p.stamina
	preload("res://tools/verify_touch.gd").normal_drone_hit(p)
	drone._drone_action()
	if rank == 3:
		check(p.stamina == before and not p.dodge_ready, "first hit avoided")
		box.begin_chase()
		check(not p.dodge_ready, "new pursuer does not reset dodge")
		drone._drone_action()
	check(p.stamina < before, "drone hit")
	var after_hit := normal*rate if rank else 0.0
	check(is_equal_approx(recovered(p),after_hit), "recovery immediately after hit at rank %d" % rank)
	p._advance_cooldowns(2.0)
	p.body.equip_binding(&"wrist")
	check(p.stamina_lock_left == (0.0 if rank else 3.0), "binding refresh")
	p._advance_cooldowns(2.99)
	check(is_equal_approx(recovered(p),after_hit), "refresh survives original deadline")
	p._advance_cooldowns(.01)
	check(is_equal_approx(recovered(p),normal*rate), "recovery at deadline")
	box.begin_chase()
	box._box_action(.1)
	p._advance_cooldowns(.25)
	box._box_action(.1)
	check(p.stamina_lock_left == (0.0 if rank else 3.0), "repeat hit refresh")
	var panel = stage.get_node("Overlay/Location").console
	panel._process(0)
	check(panel.endurance.recovery_lock == (0.0 if rank else 1.0), "HUD lock")
	if rank == 0 or rank == 3:
		p._advance_cooldowns(1.25)
		var data = bytes_to_var(var_to_bytes(stage.RunState.capture(stage)))
		if Slots.load_run(self,data):
			await scene_changed
			await physics_frame
			stage = current_scene
			p = stage.player
			encounter = stage.get_node("PatrolEncounter")
			check(not has_meta(&"load_error") and p.focus_active and not p.dodge_ready, "resume pursuit without extra dodge")
			check(absf(p.stamina_lock_left - (0.0 if rank else 1.75)) < .05, "remaining timer after reload")
			check(is_equal_approx(recovered(p),after_hit), "restored recovery")
		else:
			check(false, "load combat")
	for unit in encounter.units: unit.disengage()
	encounter._physics_process(.01)
	check(p.stamina_lock_left == 0.0 and is_equal_approx(recovered(p),normal), "immediate normal recovery on disengage")
	# Both passives can be carried at once. The dagger still locks with Focus equipped.
	for i in 4: p.inventory.remove_at(i)
	var relics = stage.Loot.Item.Relic
	check(p.inventory.receive(Catalog.make(&"dagger"),1,1), "carry dagger")
	check(p.inventory.receive(Catalog.make(&"orb"),2,1), "carry orb")
	p._advance_cooldowns(12.0)
	drone = encounter.units.filter(func(unit): return unit.kind == unit.Kind.DRONE).front()
	drone.begin_chase()
	check(p.dodge_attack() and not p.orb_ready and p.dodge_ready == (rank == 3), "orb used first")
	check(p.dodge_attack() == (rank == 3) and not p.dodge_attack(), "one additional dodge at rank three")
	encounter.damage_player(1.0)
	check(p.cooldown_left(p.Talents.BLINK) == 3.0 and p.stamina_lock_left == (0.0 if rank else 3.0), "independent interruptions")
	drone.disengage()
	encounter._physics_process(.01)
	check(p.cooldown_left(p.Talents.BLINK) == 3.0 and p.stamina_lock_left == 0.0, "disengagement keeps dagger timer")
	unload_current_scene()
	await process_frame

func run() -> void:
	for rank in 4: await play(rank)
	await create_timer(.3).timeout
	print("COMBAT RECOVERY ",checks," checks ",errors," errors")
	quit(int(errors>0))
