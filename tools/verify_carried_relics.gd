extends SceneTree

const Actor := preload("res://player/player.gd")
const Catalog := preload("res://items/catalog.gd")
const Slots := preload("res://factory/save_slots.gd")
const State := preload("res://factory/run_state.gd")
const Terms := preload("res://factory/terms.gd")
const SoundWave := preload("res://factory/sound_wave.gd")
const Drawer := preload("res://cabinet_track.gd")
const Cue := Actor.NoiseCue
const Left := Actor.Inventory.Slot.LEFT_HAND
const Right := Actor.Inventory.Slot.RIGHT_HAND
const Pocket := Actor.Inventory.Slot.FEET + 1
const Result := Actor.Spell.Result
var checks := 0
var failures := 0
var p: Actor
var e

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("Carried relics: " + message)

func bind_stage() -> void:
	p = current_scene.player
	e = current_scene.get_node("PatrolEncounter")
	current_scene.process_mode = Node.PROCESS_MODE_DISABLED

func check_watch() -> void:
	var bag := p.inventory
	var original: float = e._inspection_left
	check(original > 0 and e._watch_available, "opening clock can use the watch")
	check(bag.receive(Catalog.make(&"watch"),Left,1), "receive watch")
	check(e._inspection_left == original + 30.0 and not e._watch_available, "extend the current clock once")
	bag.move_pocket_item(Left,Pocket,1)
	bag.move_pocket_item(Pocket,Left,1)
	check(e._inspection_left == original + 30.0, "moving the watch does not stack")
	Terms.install({"early":2})
	e._record_custody(false)
	check(e._inspection_left == 60.0, "opening modifier precedes watch")
	Terms.install()
	e._record_custody()
	check(e._inspection_left == 270.0, "ordinary post-custody timer")
	bag.move_pocket_item(Left,Pocket,1)
	e._schedule_inspection()
	check(e._inspection_left == 240.0 and e._watch_available, "pocket cannot consume a fresh interval")
	e._advance_inspection(10)
	bag.move_pocket_item(Pocket,Left,1)
	check(e._inspection_left == 260.0, "mid-interval equip preserves elapsed time")
	e._hunt_active = true
	e._schedule_inspection()
	var hunt_time: float = e._inspection_left
	bag.move_pocket_item(Left,Pocket,1)
	bag.move_pocket_item(Pocket,Left,1)
	e._hunt_active = false
	check(e._inspection_left == hunt_time and not e._watch_available, "search timer cannot claim an ordinary bonus")
	e._schedule_inspection()
	check(e._inspection_left == 270.0, "next scheduled ordinary check starts a new interval")

func check_reload() -> bool:
	check(p.inventory.receive(Catalog.make(&"stone"),Right,1), "receive stone")
	p.mana = 80.0
	check(p.cast_spell(p.PERCEPTION) == Result.STARTED, "begin paid cast")
	current_scene.get_node("Overlay/Location")._interrupt_action()
	check(p.mana == 75.0 and p.inventory.item_at(Right).stored_mana == 2.5, "manual interrupt stores half of net cost")
	check(p.cast_spell(p.PERCEPTION) == Result.STARTED and p.mana == 65.0, "charge cannot discount the next cast")
	var data := State.capture(current_scene)
	var invalid := data.duplicate(true)
	invalid.shift.timers._watch_available = 1
	check(not Slots._can_restore(invalid), "reject malformed watch allowance")
	for charge in [-0.5, 15.25, INF, NAN]:
		invalid = data.duplicate(true)
		invalid.items.records[invalid.items.held[Right]-1][10].stored_mana = charge
		check(not Slots._can_restore(invalid), "reject invalid stored mana " + str(charge))
	invalid = data.duplicate(true)
	invalid.items.records[invalid.items.held[Left]-1][10].stored_mana = 3.0
	check(not Slots._can_restore(invalid), "a watch cannot carry a mana charge")
	var legacy := data.duplicate(true)
	legacy.shift.timers.erase("_watch_available")
	check(Slots._can_restore(legacy), "clock record without watch allowance remains readable")
	if not Slots.load_run(self,bytes_to_var(var_to_bytes(data))):
		check(false, "restore charged stone and current cast")
		return false
	await scene_changed
	bind_stage()
	check(p.casting == p.PERCEPTION and p.inventory.item_at(Right).stored_mana == 2.5, "restore charge during a cast")
	p.cancel_cast(true)
	check(p.mana == 70.0 and p.inventory.item_at(Right).stored_mana == 5.0, "saved payment is used once")
	var remaining: float = e._inspection_left
	p.inventory.move_pocket_item(Left,Pocket,1)
	p.inventory.move_pocket_item(Pocket,Left,1)
	check(e._inspection_left == remaining and not e._watch_available, "restore does not rearm the watch")
	p.inventory.remove_at(Left)
	return true

func check_stone() -> void:
	var bag := p.inventory
	var stone := bag.item_at(Right)
	var bar = current_scene.get_node("Overlay/Location/InventoryBar")
	check(bar._stone_slot == Right, "restored stone meter follows the held item")
	p.mana = 9.0
	check(p.cast_spell(p.PERCEPTION) == Result.NO_MANA and stone.stored_mana == 5.0, "underfunded casts leave the charge untouched")
	p.mana = 90.0
	p.cast_spell(p.PERCEPTION)
	p.cancel_cast()
	check(p.mana == 80.0 and stone.stored_mana == 5.0, "forced interruption does not charge")
	p.cast_spell(p.PERCEPTION)
	p._finish_cast(Result.FAILED,p.cast_method(p.PERCEPTION))
	check(p.mana == 70.0 and stone.stored_mana == 5.0, "failed spell neither stores nor returns mana")
	p.cast_spell(p.BOLT,&"",null,&"bolt_button")
	p.cancel_cast(true)
	check(p.mana == 66.25 and stone.stored_mana == 6.875, "fractional cost preserves both refunds")
	bag.move_pocket_item(Right,Pocket,1)
	check(bar._stone_slot == Pocket, "inactive stone meter follows the pocket")
	p.cast_spell(p.PERCEPTION)
	p.cancel_cast(true)
	check(stone.stored_mana == 6.875, "pocket does not charge")
	p.sage_ready = true
	p.cast_spell(p.PERCEPTION)
	p._advance_cast(10)
	check(stone.stored_mana == 6.875 and p.cooldown_left(p.PERCEPTION) > 0, "pocket does not discharge")
	p._advance_cooldowns(30)
	bag.move_pocket_item(Pocket,Right,1)
	p.mana = 90
	for i in 5:
		p.cast_spell(p.PERCEPTION)
		p.cancel_cast(true)
	check(stone.stored_mana == 15.0 and p.mana == 65.0, "charge capped at fifteen")
	p.build.skills[&"affinity"] = 3
	p.sage_ready = true
	p.cast_spell(p.PERCEPTION)
	check(p.mana == 55 and stone.stored_mana == 15.0, "bill first, refund after resolution")
	p._advance_cast(10)
	check(p.mana == 70 and stone.stored_mana == 0.0 and p.mana_gain_factor() > 1, "no recovery multiplier")
	bag.remove_at(Right)
	check(bar._stone_slot == -1, "stone meter removed with item")

func wave_reach() -> float:
	var wave := e.get_child(-1) as SoundWave
	return wave.material.get_shader_parameter("reach") if wave else -1.0

func check_silence() -> void:
	var bag := p.inventory
	var at: Vector2 = e._sound_zones.regions(Actor.Rooms.START)[0].get_center()
	p.global_position = at
	check(bag.receive(Catalog.make(&"silence"),Left,1), "receive silence")
	var timer: float = e._inspection_left
	for cue in [Cue.FALL,Cue.VENT,Cue.BELL_LARGE]:
		p.emit_noise(cue,at)
		check(wave_reach() == 160 and e._inspection_left == timer, "lower loud action without advancing inspection " + str(cue))
	for cue in [Cue.HEELS,Cue.HOOK_BREAK,Cue.CONTAINER,Cue.BELL_MEDIUM]:
		p.emit_noise(cue,at)
		check(wave_reach() == 50, "medium becomes small " + str(cue))
	Terms.install({"echo":2})
	p.emit_noise(Cue.HEELS,at)
	check(wave_reach() == 75, "echo follows the reduction")
	Terms.install()
	p.emit_noise(Cue.MONITOR,at)
	check(wave_reach() == 60, "motion monitor uses its own radius")
	p.emit_noise(Cue.BELL_MEDIUM,at,false)
	check(wave_reach() == 160, "collar alarm remains medium")
	p.emit_noise(Cue.ALARM,at)
	check(wave_reach() == 280 and e._inspection_left == timer - 20, "alarm remains loud")
	var drawer := Drawer.new()
	drawer.size = Vector2(16,12)
	drawer.drawer = true
	current_scene.add_child(drawer)
	drawer.open_changed.connect(current_scene._container_changed.bind(drawer))
	drawer.global_position = at
	drawer.passcode = "1234"
	drawer.has_lock = true
	check(drawer.unlock("1234") and wave_reach() == 160, "automatic safe bypasses silence")
	drawer.close_for_enemy(p)
	p.apply_fitted_posture(Actor.Posture.STANDING,drawer.interaction_point()+Vector2.DOWN*12)
	check(drawer.attach_grip(p,Right), "hold the cabinet")
	p._grip_trace.clear()
	drawer.opened = true
	check(wave_reach() == 50, "manual cabinet reduced")
	drawer.release_grip()
	drawer.queue_free()
	var gate = current_scene.alarm_gates.values()[0]
	p.global_position = gate.global_position
	gate.rules.noisy = false
	p.body.equip_binding(&"nipples",p.body.Binding.Kind.BELL_RING)
	var count: int = e.get_child_count()
	check(p.bells.ring(0), "worn bell reacts")
	p.emit_noise(Cue.CONTAINER_SMALL,p.global_position)
	check(e.get_child_count() == count and not gate.rules.noisy, "silent bell and slow pull pass quiet gate")
	p.bells.ring(1)
	check(gate.rules.noisy and wave_reach() == 50, "a reduced but audible bell still fails quiet gate")
	bag.move_pocket_item(Left,Pocket,1)
	gate.rules.noisy = false
	p.bells.ring(0)
	check(gate.rules.noisy and wave_reach() == 50, "pocket restores normal bell")

func run() -> void:
	seed(31416)
	preload("res://factory/alert_rules.gd").initial = 0
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	for i in Actor.Inventory.Slot.size(): p.inventory.remove_at(i)
	p.pleasure.value = 0
	check_watch()
	if await check_reload():
		check_stone()
		check_silence()
	unload_current_scene()
	await create_timer(0.3).timeout
	print("CARRIED RELICS ",checks," checks ",failures," errors")
	quit(int(failures > 0))
