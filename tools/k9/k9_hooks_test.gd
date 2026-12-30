extends "res://tools/k9/k9_suite.gd"

const Gear = preload("res://mods/k9/equipment.gd")
const C = Gear.C
const Terms = Gear.Terms
const B = Gear.B
const M = B.Method
const Plus = B.K9Plus
const F = Plus.FRONT
const H = Plus.HIND
const Hook = preload("res://pixel_top/thin_hook.gd")
const Alert = preload("res://factory/alert_rules.gd")
const State = preload("res://factory/run_state.gd")
const Slots = preload("res://factory/save_slots.gd")

func _init():
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	run.call_deferred()

func prepare(stage):
	var actor = stage.player
	var body = actor.body
	for slot in body._worn.keys(): body.remove_binding(slot)
	assert(Gear.add_paw(body,C.FRONT,100,true))
	assert(Gear.add_paw(body,C.HIND,100,true))
	var front = body.binding_at(F)
	var hind = body.binding_at(H)
	assert(not Plus.ready(front) and not Plus.ready(hind))
	for method in [M.CUT,M.OIL]:
		assert(not front.allows(method))
		body.apply_tool(F,method,50.0,true)
	assert(front.durability == 900 and not body.take_off(F))
	assert(not actor.make_magic_knife().can_use_on(front,F))
	for slot in [F,H]:
		var item = body.binding_at(slot)
		var method := M.STRUGGLE if slot == F else M.SLIP
		item.receive_escape_damage(item.remaining_for(method)-3.0,method,false)
		assert(not Plus.ready(item))
		assert(actor.escape.start(slot,method))
		actor.escape.advance(3.0)
		assert(not actor.escape.target and body.binding_at(slot) == item)
		assert(item.remaining_for(method) == 1.0 and Plus.ready(item))
		assert(not actor.escape.can_start(slot,M.SLIP) and not actor.escape.can_start(slot,M.STRUGGLE))
		assert(not item.released_by(method) and not body.take_off(slot))
	body.set_thigh_load(1)
	assert(not Plus.ready(hind))
	hind.receive_escape_damage(2000,M.STRUGGLE,false)
	body.set_thigh_load(0)
	assert(body.binding_at(H) == hind and hind.durability == 1 and hind.slip_durability == 1)
	body.reinforce_all()
	assert(not Plus.ready(front) and front.has_lock)
	assert(not Plus.ready(hind) and hind.has_lock)
	front.receive_escape_damage(3000,M.STRUGGLE,false)
	hind.receive_escape_damage(3000,M.SLIP,false)
	assert(Plus.ready(front) and Plus.ready(hind))
	assert(body.unlock(H))
	var patrol = stage.get_node("PatrolEncounter")
	patrol._remember_loadout()
	assert(Slots.write(21,State.capture(stage)))
	var saved := Slots.read(21)
	assert(saved.has("data"))
	var restored := State._binding(saved.data.actor.wear[F])
	assert(Plus.ready(restored) and restored.has_lock and restored.k9_spec == C.PLUS)
	print("K9 PLUS WEAR PASS")

func align_actor(actor, hook, slot):
	actor.apply_fitted_posture(actor.Posture.SITTING,hook.global_position + hook.inward * 14.0)
	actor.marker.global_rotation = Vector2.UP.angle_to(-hook.inward if slot == F else hook.inward)

func trial(stage, hook, slot):
	var actor = stage.player
	var hud = stage.get_node("Overlay/Location")
	assert(stage.interaction_slot(hook) == 0)
	assert(stage._finish_interaction(hook,0,&""))
	var game = hud.hook_trial
	assert(game and game.reference_slot == slot and game.points.size() == 1)
	assert(game.points[slot].enabled and game.points[slot].radius > 0.0)
	# Exercise the actual moving target and hit detection, not just attach().
	for i in 600:
		if game.finished: break
		var delta: Vector2 = game.pin - game.points[slot].aim
		game.advance(1.0/60.0,clampf(delta.x/18.0,-1,1),clampf(-delta.y/10.0,-1,1))
	assert(game.finished and not hud.hook_trial)
	assert(not actor.body.is_worn(slot) and not actor.zipper_hook)
	print("K9 HOOK HIT ",slot)

func run():
	var reloading := "--hooks_reload" in OS.get_cmdline_user_args()
	if reloading:
		var saved := Slots.read(21)
		assert(saved.has("data"))
		set_meta(Slots.PENDING,saved.data)
	else:
		set_meta(Terms.PENDING,{"k9_mode":3})
		set_meta(Terms.DRAFT_SEED,701)
	Alert.initial = 100
	var stage = load("res://factory.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await process_frame
	var actor = stage.player
	var body = actor.body
	if reloading:
		assert(Plus.ready(body.binding_at(F)) and body.binding_at(F).has_lock)
		assert(Plus.ready(body.binding_at(H)) and not body.binding_at(H).has_lock)
		assert(not actor.escape.can_start(H,M.SLIP) and not body.take_off(H))
		assert(body.unlock(F))
		assert(Plus.ready(body.binding_at(F)))
		print("K9 PLUS RELOAD PASS")
		stage.queue_free()
		await process_frame
		await finish_suite()
		return
	prepare(stage)
	var lows := []
	for fixture in actor.hook_sources:
		if fixture.mount_height == Hook.Height.LOW: lows.append(fixture)
	print("Low hooks ",lows.size())
	assert(lows.size() > 0)
	var hook = lows[0]
	var sheet
	for node in stage.find_children("*","",true,false):
		if node.get_script() and node.get_script().resource_path == "res://factory/body_inspector.gd":
			sheet = node
			break
	assert(sheet != null)
	sheet.backdrop.show()
	sheet._select(F)
	assert(sheet.notes.text.contains("先解锁"))
	sheet._select(H)
	assert(sheet.notes.text.contains("背对") and sheet.slip.disabled)
	sheet.backdrop.hide()
	align_actor(actor,hook,F)
	assert(not hook.available(actor,F) and not hook.attach(actor,F))
	assert(body.unlock(F))
	assert(hook.available(actor,F) and not hook.available(actor,H))
	assert(not hook.attach(actor,F,true))
	var before: float = hook.remaining
	assert(stage._finish_interaction(hook,0,&""))
	var interrupted = stage.get_node("Overlay/Location").hook_trial
	body.add_lock(F)
	interrupted.advance(0.02,1.0,0.0)
	assert(interrupted.finished and body.is_worn(F) and body.unlock(F))
	for height in [Hook.Height.HIGH,Hook.Height.MEDIUM]:
		hook.mount_height = height
		assert(not hook.available(actor,F) and not hook.attach(actor,F))
	hook.mount_height = Hook.Height.LOW
	actor.marker.global_rotation += PI
	assert(not hook.available(actor,F) and hook.available(actor,H))
	actor.global_position += hook.inward * 50
	assert(not hook.available(actor,H))
	align_actor(actor,hook,F)
	actor.k9_prone = true
	assert(not hook.available(actor,F))
	actor.k9_prone = false
	assert(hook.remaining == before)
	trial(stage,hook,F)
	assert(hook.remaining == before - Plus.HOOK_COST and body.is_worn(H))
	assert(Gear.add_paw(body,C.FRONT,100,true))
	body.binding_at(F).receive_escape_damage(901.0,M.STRUGGLE,false)
	hook.remaining = 1.0
	align_actor(actor,hook,F)
	trial(stage,hook,F)
	assert(hook.remaining == 0.0 and body.is_worn(H))
	align_actor(actor,hook,H)
	if lows.size() > 1: assert(not hook.available(actor,H))
	for low in lows: low.remaining = 0.0
	assert(Plus.hint(actor,H,body.binding_at(H)).contains("推车断钩底座"))
	assert(hook.available(actor,H))
	trial(stage,hook,H)
	assert(hook.remaining == 0 and not body.is_worn(H))
	assert(Gear.add_paw(body,C.HIND,99))
	assert(not hook.can_use(actor) and not hook.attach(actor,H))
	assert(body.remove_binding(H))
	assert(Gear.add_paw(body,C.FRONT,100,true))
	body.binding_at(F).receive_escape_damage(901.0,M.STRUGGLE,false)
	assert(Gear.add_paw(body,C.HIND,100,true,true))
	stage.miracle._cleanse()
	assert(not body.is_worn(F) and body.is_worn(H))
	print("K9 LOW HOOK PASS")
	stage.queue_free()
	for i in 12: await process_frame
	await finish_suite()
