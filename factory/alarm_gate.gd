extends Node2D

const Rules := preload("res://factory/gate_rules.gd")
const Terms := preload("res://factory/terms.gd")
const AccessDoor := preload("res://factory/access_door.gd")
const Actor := Rules.Actor
const Readout := preload("res://factory/gate_readout.gd")
const ALARM_POINTS := [3, 6, 10]
const COOLDOWN := 30.0
const NOTICE_RANGE := 58.0
const SCAN_RANGE := 120.0
const RESPONSE_RANGE := 6.0 * preload("res://factory/patrol.gd").UNITS_PER_METRE
const Ink := Color("#11232e")
const Cyan := Color("#56edff")
const Red := Color("#ff504f")
const Green := Color("#75ffab")
const Grey := Color("#808e9c")

var foundry := preload("res://factory/display_options.gd").foundry
var door: AccessDoor
var actor: Actor
var encounter
var rules := Rules.new()
var screen := Readout.new()
var cooldown := 0.0
var _other_cooldown := 0.0
var _exit_rule := -1
var failed_check := ""
var _success := 0.0
var _side := 0
var _previous := Vector2.ZERO
var _scanned := false
var _time := 0.0
var _drawn_lamps := -1
var count: int:
	get: return 3 if encounter.alert.value >= 90 else (2 if encounter.alert.value >= 40 else 1)
var penalty: int:
	get: return ALARM_POINTS[count - 1]

func install(stage, target: AccessDoor) -> void:
	door = target
	actor = stage.player
	encounter = stage.get_node("PatrolEncounter")
	door.add_child(self)
	z_index = 2
	process_physics_priority = 3
	var hud = stage.get_node("Overlay/Location")
	hud.add_child(screen)
	screen.pressed.connect(func():
		hud.detail_window.show_facility(stage.describe_fixture(door), false, screen, null)
	)
	screen.gate = self
	screen.hide()
	stage.perception.scanned.connect(_on_scan)
	actor.noise_made.connect(_on_noise)
	reroll(stage.run_seed)

func reroll(seed_value: int) -> void:
	rules.roll(hash([seed_value,door.access_code]))
	_exit_rule = rules.exit_rule() if Terms.rank("gate_recheck") else -1
	rules.reset_zone()
	cooldown = 0.0
	_other_cooldown = 0.0
	failed_check = ""
	_success = 0.0
	_scanned = false
	_previous = to_local(actor.global_position)
	_side = int(signf(_previous.y))
	queue_redraw()

func capture() -> Dictionary:
	return {"rules":rules.conditions.duplicate(),"cooldown":cooldown,"opposite":_other_cooldown,"side":_side,"scan":_scanned,
		"elapsed":rules.elapsed,"still":rules.still,"stopped":rules.stopped,"waited":rules.waited,"noisy":rules.noisy}

func restore(data: Dictionary) -> void:
	_previous = to_local(actor.global_position)
	_side = int(signf(_previous.y))
	if data.is_empty(): return
	rules.conditions.assign(data.rules)
	_exit_rule = rules.exit_rule() if Terms.rank("gate_recheck") else -1
	cooldown = data.cooldown
	_other_cooldown = data.get("opposite",0.0)
	_side = data.side
	_scanned = data.scan
	rules.elapsed = data.elapsed
	rules.still = data.still
	rules.stopped = data.stopped
	rules.waited = data.waited
	rules.noisy = data.noisy

func _on_scan(_found: int) -> void:
	if encounter.get_node("../Sight").can_see(global_position,true,true):
		_scanned = true

func _in_zone(at: Vector2) -> bool:
	return absf(at.x) <= AccessDoor.HALF and absf(at.y) <= Rules.ZONE

func _on_noise(cue: Actor.NoiseCue, _origin: Vector2) -> void:
	if _in_zone(to_local(actor.global_position)) and actor.noise_volume(cue) >= 0: rules.noisy = true

func label(rule: int) -> String:
	return rules.label(rule, encounter._last_count)

func condition(index: int) -> int:
	if index == 0 and _exit_rule >= 0 and _side == door.room_side: return _exit_rule
	return rules.conditions[index]

func summary() -> String:
	var lines := PackedStringArray([tr("通行要求")])
	for i in count:
		lines.append("· " + label(condition(i)))
	return "\n".join(lines)

func _physics_process(delta: float) -> void:
	cooldown = maxf(0.0,cooldown-delta)
	_other_cooldown = maxf(0.0,_other_cooldown-delta)
	_success = maxf(0.0,_success-delta)
	var at := to_local(actor.global_position)
	var motion_squared := at.distance_squared_to(_previous)
	_previous = at
	var side := int(signf(at.y))
	var crossed := side != 0 and _side != 0 and side != _side
	# Only a continuous passage through this doorway counts. A duct, teleport
	# or escort can move the player to the opposite side of several gates.
	if actor.being_escorted or motion_squared > Rules.ZONE ** 2 or not _in_zone(at):
		if rules.elapsed > 0 or rules.noisy: rules.reset_zone()
	elif cooldown <= 0.0:
		rules.sample(delta,motion_squared > 0.0001)
		if crossed:
			_cross(side)
			rules.reset_zone()
	# Evaluate from the approach side first, then show the requirements for returning.
	if crossed and _exit_rule >= 0:
		var previous_cooldown := cooldown
		cooldown = _other_cooldown
		_other_cooldown = previous_cooldown
		rules.reset_zone()
		queue_redraw()
	if side: _side = side
	var distance_squared := at.length_squared()
	var radius := SCAN_RANGE if _scanned else NOTICE_RANGE
	screen.visible = not actor.being_escorted and not actor.restraint_controls and distance_squared <= radius*radius
	if screen.visible: screen.refresh()
	if distance_squared < 320.0 * 320.0:
		_time += delta
		var lamps := _cooldown_lamps()
		if lamps < 0 or lamps != _drawn_lamps: queue_redraw()

# A negative count means the scanner is animated. During cooldown only the lamps change.
func _cooldown_lamps() -> int:
	if cooldown <= 0 or cooldown > COOLDOWN - 1.3: return -1
	return ceili(5.0 * (1.0 - cooldown / COOLDOWN))

func _cross(side: int) -> void:
	var direction := Vector2(0,side).rotated(global_rotation)
	var backwards := Vector2.UP.rotated(actor.marker.global_rotation).dot(direction) < -0.5
	failed_check = "禁止隐身" if actor.invisible_left > 0.0 else ""
	for i in count:
		if not failed_check.is_empty(): break
		var rule := condition(i)
		if rules.status(rule,actor,encounter,door.access_code,true,backwards) == Rules.Status.FAIL:
			failed_check = label(rule)
	if failed_check.is_empty():
		_success = 0.8
		return
	cooldown = COOLDOWN
	_success = 0.0
	encounter.trigger_alarm(global_position,penalty,"安检报警", RESPONSE_RANGE)

func _draw() -> void:
	_drawn_lamps = _cooldown_lamps()
	var alert := cooldown > 0 and _drawn_lamps < 0
	var lamp := Red if alert else (Grey if cooldown > 0 else (Green if _success > 0 else Cyan))
	var span := AccessDoor.HALF
	for side in [-1,1]:
		var x: float = (span + 1.5) * side
		if foundry:
			_foundry_post(x,side,lamp,alert)
			continue
		draw_rect(Rect2(x-3.5,-13,7,27), Ink)
		draw_rect(Rect2(x-3,-12.5,6,25), Color("#536978"))
		draw_rect(Rect2(x-2.5,-12,5,23.5), Color("#243947"))
		for y in [-10,10]:
			draw_rect(Rect2(x-2.5,y-1.5,5,3),Color("#86989e"))
			draw_rect(Rect2(x-1.5,y-1,3,2),Color("#e6b15f"))
			draw_rect(Rect2(x-.5,y-1,1,2),Ink)
		draw_rect(Rect2(x-2,-7,4,14),Ink)
		for j in 5:
			draw_rect(Rect2(x-1.5,-6+j*2.5,3,1.5),lamp if _drawn_lamps < 0 or j < _drawn_lamps else Color("#38535f"))
		for y in [-6,6]:
			draw_rect(Rect2(x-side*2.5-1,y-1,2,2),lamp)
	if cooldown > 0 and not alert: return
	var pulse := 0.55 + 0.35*sin(_time * (15.0 if alert else 4.0))
	if foundry:
		for depth in [9,5,3]:
			draw_rect(Rect2(-span,-depth,span*2,depth*2),Color(lamp,pulse*0.08))
		var sweep := sin(_time*3.0)*5.5
		draw_rect(Rect2(-span,sweep,span*2,0.55),Color(lamp,0.48))
	draw_rect(Rect2(-span,-6,span*2,12),Color(lamp,0.075))
	draw_rect(Rect2(-span,-1,span*2,2),Color(lamp,0.24))
	draw_rect(Rect2(-span,-0.32,span*2,0.64),Color(lamp,pulse))
	for side in [-1,1]:
		for i in 9:
			draw_rect(Rect2(-span+i*4.0,side*6,2.5,0.45),Color(lamp,0.65))

func _foundry_post(x: float, side: int, lamp: Color, alert: bool) -> void:
	draw_set_transform(Vector2(x,0),0,Vector2(side,1))
	draw_rect(Rect2(-4,-12,8,25),Color("#08121f"))
	draw_rect(Rect2(-3.5,-11.5,7,23),Color("#506888"))
	draw_rect(Rect2(-3,-11,6,22),Color("#233755"))
	draw_rect(Rect2(-3,-7,5.5,14),Color("#091625"))
	draw_rect(Rect2(2.5,-6,0.5,12),Color("#87a3bc"))
	for end in [-1,1]:
		draw_rect(Rect2(-3,8.5*end-1,6,2),Color("#101c30"))
		for j in 3:
			draw_rect(Rect2(-2.8+j*2,8.5*end,1,1),Color("#bd8241"))
			draw_rect(Rect2(-2.2+j*2,8.5*end-1,1,1),Color("#f1cb72"))
		draw_rect(Rect2(-2.5,10.5*end-.25,4.5,.5),Color("#8ca7c2"))
	for j in 5:
		var lit := _drawn_lamps < 0 or j < _drawn_lamps
		var y := 4.3-j*2.5
		draw_rect(Rect2(-1.5,y,3,1.5),lamp if lit else Color("#2d4159"))
		if lit: draw_rect(Rect2(-1.5,y,3,0.5),lamp.lightened(.55))
	draw_rect(Rect2(-4.5,-2,2,4),Color("#081221"))
	draw_rect(Rect2(-4,-1.5,1,3),lamp)
	if cooldown == 0 or alert:
		for i in 5:
			draw_circle(Vector2(-4,0),6-i,Color(lamp,.045))
	draw_set_transform(Vector2.ZERO)
