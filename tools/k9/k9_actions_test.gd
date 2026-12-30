extends "res://tools/k9/k9_suite.gd"

const Gear = preload("res://mods/k9/equipment.gd")
const C = Gear.C
const B = Gear.B
const Terms = Gear.Terms
const Actor = preload("res://player/player.gd")
const Body = Actor.Body
const P = Actor.Posture
const M = B.Method
const Alert = preload("res://factory/alert_rules.gd")
const FRONT := &"armbinder"
const HIND := &"thigh_root"

func _init():
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	run.call_deferred()

func clear_body(body: Body):
	for point in body._worn.keys(): body._remove_binding(point)

func fitting():
	var body := Body.new()
	body.settle_equipment()
	Terms.install({"k9_mode":3})
	var old: Dictionary[StringName, B] = {}
	old[FRONT] = B.new(B.Kind.PRAYER_ARMBINDER)
	old[FRONT].liner = B.new(B.Kind.ARMBINDER)
	old[HIND] = B.new(B.Kind.BELT)
	old[B.SUIT_FRONT] = B.new(B.Kind.LATEX_SUIT)
	old[&"eyes"] = B.new(B.Kind.BLINDFOLD)
	assert(body._commit_binding(FRONT, old[FRONT]))
	assert(not Gear.add_paw(body,C.FRONT,50))
	var liner = old[FRONT].liner
	assert(body._remove_binding(FRONT) and body.binding_at(FRONT) == liner)
	assert(not Gear.add_paw(body,C.FRONT,50))
	clear_body(body)
	body.equip_binding(&"palm")
	assert(body.is_worn(&"palm") and not Gear.add_paw(body,C.FRONT,50))
	clear_body(body)
	body.equip_binding(&"mid_thigh")
	assert(body.is_worn(&"mid_thigh") and not Gear.add_paw(body,C.HIND,50))
	clear_body(body)
	body.equip_binding(&"above_elbow")
	body.equip_binding(&"toes")
	assert(Gear.add_paw(body,C.FRONT,50) and Gear.add_paw(body,C.HIND,70))
	assert(body.is_worn(&"toes") and body.is_worn(&"above_elbow"))
	assert(not body.can_cast_with_toes and not body.can_hold_with_toes)
	assert(not body.in_armbinder_contest(FRONT) and body.arm_struggle_choices(func(_s): return 10).is_empty())
	assert(body.occupied_neighbors(FRONT).is_empty() and FRONT not in body.occupied_neighbors(&"above_elbow"))
	assert(not body.can_equip_upper_rope(B.Upper.Back.STRAIGHT,true))
	assert(not body.can_wear_armbinder() and not body.can_wear_suit())
	var front := body.binding_at(FRONT)
	var hind := body.binding_at(HIND)
	for slot in [FRONT,HIND,&"wrist",&"mid_calf",&"armbinder_upper_band",B.TAPE_OUTER,B.Upper.SHOULDERS[0],B.SUIT_FRONT]:
		assert(body.fitting_blocked(slot))
		body.equip_binding(slot,-1,false,false,false,false,1.0)
	assert(not body._install_binding(FRONT, B.new(B.Kind.JACKET)))
	body.fit_iron_suit()
	body.restore_missing(old)
	assert(body.binding_at(FRONT) == front and body.binding_at(HIND) == hind)
	assert(body.is_worn(&"eyes") and not body.is_worn(B.SUIT_FRONT))
	assert(body.is_worn(&"above_elbow") and not body.is_worn(&"wrist"))
	assert(not body.is_worn(&"mid_calf") and not body.is_worn(B.TAPE_OUTER))
	var tail := Gear.add_tail(body,2)
	var accessory := body.binding_at(tail)
	assert(not body.take_off(tail))
	body.reinforce_all()
	assert(front.durability == 720 and front.slip_durability == 360 and hind.durability == 840)
	for i in 8: body.reinforce_all()
	assert(front.durability == 1200 and hind.slip_durability == 700)
	assert(accessory.durability == accessory.initial_for(M.STRUGGLE) and not accessory.has_lock)
	clear_body(body)
	assert(Gear.add_paw(body,C.HIND,50) and body.equip_wand(2))
	assert(body._remove_binding(HIND) and not body.is_worn(B.WAND))
	body.primary_family = B.Family.ROPE
	assert(body.equip_upper_rope(B.Upper.Front.BOX,B.Upper.Back.STRAIGHT))
	assert(not Gear.add_paw(body,C.FRONT,70) and body.upper_rope != null)
	clear_body(body)
	body.primary_family = B.Family.LEATHER
	body.fit_iron_suit()
	assert(body.is_worn(B.SUIT_FRONT) and not Gear.add_paw(body,C.FRONT,50) and Gear.add_tail(body,1) == &"")
	body.free()
	Terms.install({})
	print("K9 FIT PASS")

func speeds(p: Actor):
	var b := p.body
	var base := p.base_move_speed()
	var crawl: float = base * p.POSTURE_MOVEMENT[P.SUPINE].move
	Input.action_press("move_east")
	for front in [-1,50,70,100]:
		for hind in [-1,50,70,100]:
			clear_body(b)
			if front >= 0: assert(Gear.add_paw(b,C.FRONT,front,front == 100))
			if hind >= 0: assert(Gear.add_paw(b,C.HIND,hind,hind == 100))
			assert(b.leg_pieces == int(hind >= 0))
			for pose in [P.SITTING,P.CROUCHING,P.SUPINE]:
				p.apply_fitted_posture(pose,p.global_position)
				var speed: float = base * p.POSTURE_MOVEMENT[pose].move
				var expected := speed
				if hind >= 0 or (front >= 0 and pose == P.SUPINE):
					expected = crawl / (6.0 if (hind if hind >= 0 else front) == 50 else 12.0)
				for walking in [true,false]:
					assert(is_equal_approx(p.movement_speed(walking,speed),expected))
				var pull: float = speed * p.SPEED_FACTORS[b.movement_penalty(false)]
				assert(is_equal_approx(p.tethered_motion(0.25).length(),pull*0.25))
	Input.action_release("move_east")
	clear_body(b)
	assert(Gear.add_paw(b,C.HIND,50))
	b.equip_binding(&"ankle",B.Kind.ANKLE_STOCKS)
	assert(b.wearing_stocks and b.leg_pieces == 1)
	Terms.install({"k9_mode":3,"weight":2,"legs":2})
	p.spell_cooldowns["terms_fatigue"] = 10.0
	p.pleasure.after_left = 1.0
	assert(is_equal_approx(p.movement_speed(false,crawl),crawl/6.0 * 0.95 * 0.75 * 0.75 * 0.5))
	p.pleasure.after_left = 0.0
	p.spell_cooldowns.erase("terms_fatigue")
	Terms.install({"k9_mode":3})
	clear_body(b)
	print("K9 PACE PASS 16 x 3")

func escapes(p: Actor):
	var b := p.body
	for id in [C.FRONT,C.HIND]:
		var slot: StringName = FRONT if id == C.FRONT else HIND
		for method in [M.STRUGGLE,M.SLIP]:
			for alert in [50,70]:
				assert(Gear.add_paw(b,id,alert))
				var item := b.binding_at(slot)
				if method == M.STRUGGLE:
					var round_result := Body.Balance.new(item,10,123)
					round_result.completed = round_result.total_pairs
					assert(b.resolve_escape(slot,method,p.struggle_strength_at,p.dexterity_at,round_result,Body.Slip.Grade.CLEAN))
					assert(item.durability < item.initial_for(method))
				else:
					item.set_fit(0.55)
					var before := item.slip_durability
					assert(b.resolve_escape(slot,method,p.struggle_strength_at,func(_point): return 10,null,Body.Slip.Grade.CLEAN))
					assert(item.slip_durability < before)
				item.receive_escape_damage(item.remaining_for(method)-1.0,method,false)
				assert(p.escape.start(slot,method))
				p.escape.advance(2.0)
				assert(not b.is_worn(slot) and not p.escape.target)
		assert(Gear.add_paw(b,id,100,true,true))
		assert(b.unlock(slot))
		assert(p.escape.can_start(slot,M.STRUGGLE) and not p.escape.can_start(slot,M.UNTIE))
		b.apply_tool(slot,M.CUT,10.0,true)
		assert(b.is_worn(slot) and not b.take_off(slot))
		b._remove_binding(slot)
	print("K9 ESCAPE PASS 8")

func run():
	fitting()
	set_meta(Terms.PENDING, {"k9_mode":3})
	set_meta(Terms.DRAFT_SEED,701)
	Alert.initial = 0
	var stage = load("res://factory.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await process_frame
	var p: Actor = stage.player
	var b := p.body
	clear_body(b)
	Terms.install({})
	p.apply_fitted_posture(P.SITTING,p.global_position)
	assert(not p.can_request_posture(P.CROUCHING) and p.can_request_posture(P.STANDING))
	assert(not Gear.add_paw(b,C.HIND,70) and not Gear.add_paw(b,C.FRONT,50))
	b.equip_binding(FRONT,B.Kind.REINFORCED_ARMBINDER)
	assert(b.in_armbinder_contest(FRONT) and b.is_worn(B.JACKET_UPPER))
	assert(b._remove_binding(FRONT) and not b.is_worn(B.JACKET_UPPER))
	Terms.install({"k9_mode":3})
	print("K9 MODE ZERO PASS")
	speeds(p)
	escapes(p)
	p.apply_fitted_posture(P.STANDING,p.global_position)
	assert(Gear.add_paw(b,C.FRONT,70))
	assert(p.posture == P.STANDING and p.inventory.hand_capacity == 0)
	assert(Gear.add_paw(b,C.HIND,50))
	assert(p.posture == P.SITTING and not p.inventory.feet_enabled)
	assert(not p.can_request_posture(P.STANDING) and p.can_request_posture(P.CROUCHING))
	assert(not p.techniques.allowed(p.Techniques.Move.KICK))
	assert(not p.escape.hand_reaches(HIND) and not p.escape.can_untie(HIND))
	assert(p._contact_heights(&"foot") == 0 and p._contact_heights(&"hand") == 0)
	b.toe_rank = 3
	var spell := Actor.Spell.new()
	spell.conditions = Actor.Spell.Method.HANDS
	assert(b.can_cast_with_toes and spell.best_method(b) == Actor.Spell.Method.HANDS)
	b.toe_rank = 2
	assert(spell.best_method(b) == Actor.Spell.Method.NONE)
	var panel = stage.find_child("PostureControls",true,false)
	panel._refresh_actions()
	assert(panel.k9_down.visible and not panel.buttons[P.STANDING].visible)
	panel.k9_down.pressed.emit()
	assert(p.k9_prone and p.posture == P.SUPINE)
	assert(p.movement_speed(false,30) == 0 and p.grip_slot() == -1)
	Input.action_press("move_east")
	var at := p.global_position
	p._update_motion(0.1)
	assert(at == p.global_position and p.tethered_motion(1.0) == Vector2.ZERO)
	Input.action_release("move_east")
	assert(not p.can_request_posture(P.SITTING))
	panel.buttons[P.SUPINE].pressed.emit()
	assert(not p.k9_prone and p._contact_heights(&"mouth") == p.Item.Height.LOW)
	p._land_fall(P.SITTING,false)
	assert(p.k9_prone)
	b.miracle_rank = 2
	b.settle_equipment()
	assert(not p.k9_prone and p.inventory.feet_enabled and p.inventory.hand_capacity == 2)
	assert(Gear.add_tail(b,2) == &"")
	p.apply_fitted_posture(P.STANDING,p.global_position)
	assert(p.techniques.allowed(p.Techniques.Move.KICK))
	assert(p.movement_speed(true,120) == 120)
	b.miracle_rank = 0
	b.settle_equipment()
	assert(p.posture == P.SITTING and b.is_worn(FRONT) and b.is_worn(HIND))
	var tail := Gear.add_tail(b,2)
	assert(tail != &"" and not p.escape.can_untie(tail))
	var inspector
	for node in stage.find_children("*","",true,false):
		if node.get_script() and node.get_script().resource_path == "res://factory/body_inspector.gd":
			inspector = node
			break
	assert(inspector != null)
	inspector.backdrop.show()
	for slot in [FRONT,HIND,tail]:
		inspector._select(slot)
		assert(inspector.selected == slot)
	inspector.backdrop.hide()
	print("K9 INSPECTOR PASS")
	assert(b._remove_binding(FRONT) and p.escape.can_untie(tail))
	assert(b._remove_binding(HIND))
	panel._refresh_actions()
	assert(not panel.k9_down.visible and panel.buttons[P.STANDING].visible)
	p.set_posture(P.SUPINE)
	assert(is_equal_approx(p.movement_speed(false,12.0),1.0))
	panel.buttons[P.SUPINE].pressed.emit()
	assert(p.k9_prone and b.take_off(tail))
	panel._refresh_actions()
	assert(not p.k9_prone and panel.buttons[P.SUPINE].tooltip_text == "仰躺")
	print("K9 POSTURE PASS")
	stage.queue_free()
	await process_frame
	await finish_suite()
