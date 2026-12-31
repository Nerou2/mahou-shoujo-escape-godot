extends "res://tools/verify_touch.gd"

const Terms := preload("res://factory/terms.gd")
const Slots := preload("res://factory/save_slots.gd")
const Pick := preload("res://factory/lockpick_trial.gd")
const Kind := State.Binding.Kind
const THIGH := &"mid_thigh"
var cues: Array = []
var alarms := 0
var actor
var body
var rng := RandomNumberGenerator.new()

func _bare() -> void:
	for slot in body._worn.keys():
		body.remove_binding(slot)
	cues.clear()

func _effort(slot: StringName, method: int, seconds := 0.06) -> float:
	return body.advance_loose_escape(slot,method,actor.struggle_strength_at,actor.slip_dexterity_at,seconds,false,true)

func _check_tag() -> void:
	_bare()
	body.equip_binding(&"wrist",Kind.BELT)
	body.equip_binding(&"armbinder",Kind.ARMBINDER)
	check(body.binding_at(&"wrist") not in body.tamper_candidates(),"tag excludes covered wrist")
	_bare()
	for slot in [THIGH, &"above_knee", &"below_knee"]:
		body.equip_binding(slot,Kind.BELT)
	body.equip_binding(&"wrist",Kind.HANDCUFFS)
	body.begin_security_round(rng)
	check(body.tamper_candidates().size() == 3 and body.tamper_candidates().all(func(piece): return piece.tamper_tag), "tag all three breakable pieces")
	check(not body.binding_at(&"wrist").tamper_tag, "tag excludes unbreakable cuffs")
	var sheet = current_scene.get_node("Overlay/Location/BodyInspector")
	check(sheet.points[THIGH].tooltip_text.contains("防拆标签"),"tag appears on site")
	body.apply_tool(THIGH,Method.CUT,0.01,true)
	check(alarms == 0, "tag ignores partial cut")
	body.apply_tool(THIGH,Method.CUT,1.0,true)
	check(alarms == 1 and not body.is_worn(THIGH), "tagged cut alarms")
	body.take_off(&"above_knee")
	check(alarms == 1 and not body.is_worn(&"above_knee"), "unfastening is silent")
	body.fit_site(&"below_knee",0.05)
	_effort(&"below_knee",Method.SLIP,20.0)
	check(alarms == 1 and not body.is_worn(&"below_knee"), "slipping is silent")
	_bare()
	for slot in [THIGH,&"above_knee"]:
		body.equip_binding(slot,Kind.BELT)
		body.fit_site(slot,0.2)
		var item = body.binding_at(slot)
		item.max_durability = item.durability
	body.begin_security_round(rng)
	_effort(THIGH,Method.STRUGGLE,100.0)
	check(alarms == 2 and not body.is_worn(THIGH) and not body.is_worn(&"above_knee"), "linked breaks dispatch only once")

func _check_locks() -> void:
	_bare()
	body.equip_binding(THIGH,Kind.BELT,false,true)
	var item = body.binding_at(THIGH)
	var trial = Pick.begin(actor,item,1.0,func(_result): pass,THIGH)
	check(trial.zones.size() == trial.level + 2, "one additional pin on the worn lock")
	trial.ready_in = 0.0
	for zone in trial.zones:
		trial.phase = (zone.x+zone.y)*0.5
		trial.strike()
	check(trial.outcome == Pick.Result.OPEN,"all pins accepted")
	trial.end(Pick.Result.OPEN)
	trial = Pick.begin(actor,current_scene.cell_gate,1.0,func(_result): pass,&"",{},3)
	check(trial.zones.size() == 3,"door lock unaffected")
	trial.end(Pick.Result.CANCEL)

func _check_hooks() -> void:
	_bare()
	var hook = actor.hook_sources[0]
	actor.apply_fitted_posture(actor.Posture.STANDING,hook.global_position + hook.inward*13)
	actor.marker.global_rotation = Vector2.UP.angle_to(-hook.inward)
	body.equip_binding(&"mouth",Kind.BALL_GAG)
	body.fit_site(&"mouth",0.35)
	check(hook.attach(actor,&"mouth"), "fixed hook caught")
	_effort(&"mouth",Method.SLIP)
	_effort(&"mouth",Method.SLIP)
	check(cues == [actor.NoiseCue.BRACE_LARGE], "only one noise per hook within 10 seconds")
	current_scene.run_seconds += 10.0
	_effort(&"mouth",Method.SLIP)
	check(cues.size() == 2,"same hook can rattle after cooldown")
	hook.remaining = 0.01
	cues.clear()
	current_scene.run_seconds += 10.0
	_effort(&"mouth",Method.SLIP)
	check(cues == [actor.NoiseCue.HOOK_BREAK],"hook break emits only one impact")
	var second = actor.hook_sources[1]
	var quality: int = second.quality
	var remaining: float = second.remaining
	second.quality = second.MAGNETIC
	second.remaining = 2
	actor.rattle_support(second,true)
	check(cues.size() == 1,"no magnetic hook rattle")
	second.quality = quality
	second.remaining = remaining

func _check_handle() -> void:
	_bare()
	var door = current_scene.cell_gate
	body.equip_binding(THIGH,Kind.BELT)
	body.fit_site(THIGH,0.35)
	actor.apply_fitted_posture(actor.Posture.STANDING,door.interaction_point()+door.face_normal()*11)
	door.has_lock = true
	door.round_knob = true
	_effort(THIGH,Method.STRUGGLE)
	check(not cues, "round knob cannot rattle")
	door.round_knob = false
	_effort(THIGH,Method.SLIP)
	check(not cues, "handle does not assist slip")
	check(door.supports_part(actor,THIGH), "stationary handle setup")
	_effort(THIGH,Method.STRUGGLE)
	_effort(THIGH,Method.STRUGGLE)
	check(cues == [actor.NoiseCue.BRACE], "one medium handle impact")

func _deplete() -> void:
	var motor = body.motor
	motor.charge = 0.001
	motor.offset = 0
	motor.clip = 0
	motor.elapsed = 0
	motor.startup = false
	actor._advance_motors(0.05)

func _check_round() -> void:
	_bare()
	body.equip_binding(THIGH,Kind.BELT)
	body.fit_site(THIGH,0.35)
	body.nipple_rings = true
	body.begin_security_round(rng)
	var piece = body.binding_at(THIGH)
	check(piece.tamper_tag and not body.binding_at(&"nipples").tamper_tag, "tag skips equipment")
	body.retighten_one()
	check(Terms.count("retighten") == 0, "initial loose gear is not progress")
	_effort(THIGH,Method.SLIP,1.5)
	var progress: float = piece.slip_progress()
	check(progress > 0.70,"player slip passed 5 percent")
	_deplete()
	check(absf(body.motor.charge-body.motor.capacity * 0.15) < 0.1 and body.motor.clip == 0, "15 percent reserve maintains the current pulse")
	var data := State.capture(current_scene)
	check(Slots._can_restore(data),"valid snapshot")
	var broken := data.duplicate(true)
	broken.actor.wear[THIGH].tamper_tag = 2
	check(not Slots._can_restore(broken),"reject malformed tag")
	broken = data.duplicate(true)
	broken.actor.last_slip.start = INF
	check(not Slots._can_restore(broken),"reject infinite slip checkpoint")
	broken = data.duplicate(true)
	broken.actor.wear[&"nipples"].motor.spare_used = 0
	check(not Slots._can_restore(broken),"reject malformed reserve marker")
	broken = data.duplicate(true)
	broken.actor.brace_times["hook0"] = NAN
	check(not Slots._can_restore(broken),"reject malformed support time")
	if not Slots.load_run(self,data):
		check(false,"reload")
		return
	await scene_changed
	await physics_frame
	actor = current_scene.player
	body = actor.body
	piece = body.binding_at(THIGH)
	check(piece.tamper_tag and body.motor.spare_used and not actor.brace_times.is_empty(),"gear and support flags survive reload")
	body.retighten_one()
	check(is_equal_approx(piece.slip_progress(),progress-0.05), "restore last slip only, exactly 5 points")
	body.retighten_one()
	body.retighten_one()
	check(Terms.count("retighten")==2 and piece.slip_progress() >= 0.65 - 0.00001, "two recoveries never exceed starting fit")
	actor.recharge_equipment(true)
	_deplete()
	check(body.motor.charge == 0.0, "routine charge cannot recycle a reserve")
	Terms.install({"spare_cell":2})
	actor.recharge_equipment(true)
	body.begin_security_round(rng)
	body.motor.respond_to_remote(true)
	actor._advance_motors(1.0)
	check(not body.motor.spare_used and body.motor.switched_off,"remote shutdown preserves reserve")
	body.motor.switch_on()
	_deplete()
	check(absf(body.motor.charge-body.motor.capacity * 0.30) < 0.1 and body.motor.spare_used,"new custody renews 30 percent reserve")

func run() -> void:
	rng.seed = 73
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	actor = current_scene.player
	body = actor.body
	body.primary_family = State.Binding.Family.LEATHER
	body.tamper_broken.connect(func(): alarms += 1)
	actor.noise_made.connect(func(cue,_origin): cues.append(cue))
	Terms.install({"tag":2,"extra_pin":1,"brace_noise":2})
	_check_tag()
	_check_locks()
	_check_hooks()
	Terms.install({"tag":1,"spare_cell":1,"retighten":1,"brace_noise":1})
	_check_handle()
	await _check_round()
	Terms.install()
	print("CUSTODY GEAR ",checks," checks ",errors," failures")
	unload_current_scene()
	await process_frame
	quit(int(errors > 0))
