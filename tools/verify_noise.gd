extends "res://tools/verify_touch.gd"

const Actor = preload("res://player/player.gd")
const Kind = State.Binding.Kind
enum Airway { FREE, GAGGED, CHOKED }
# Shared with the breathing checks in verify_skills. Row: airway, kind, dildo variant, muzzle fit.
const MOUTHS := {
	"no gag": [Airway.FREE],
	"bit": [Airway.GAGGED, Kind.BIT_GAG],
	"cloth": [Airway.GAGGED, Kind.CLOTH_GAG],
	"tape": [Airway.GAGGED, Kind.X_GAG],
	"opener": [Airway.GAGGED, Kind.OPENER],
	"ball": [Airway.GAGGED, Kind.BALL_GAG],
	"dildo ball": [Airway.CHOKED, Kind.BALL_GAG, true],
	"harness": [Airway.GAGGED, Kind.HARNESS_GAG],
	"dildo harness": [Airway.CHOKED, Kind.HARNESS_GAG, true],
	"tight muzzle": [Airway.CHOKED, Kind.HARNESS_GAG, false, 100],
	"fitted muzzle": [Airway.CHOKED, Kind.HARNESS_GAG, false, 75],
	"loose muzzle": [Airway.GAGGED, Kind.HARNESS_GAG, false, 50],
	"loose muzzle over dildo": [Airway.CHOKED, Kind.HARNESS_GAG, true, 50],
	"wad": [Airway.CHOKED, Kind.CLOTH_WAD],
	"plug": [Airway.CHOKED, Kind.MOUTH_PLUG],
	"open plug": [Airway.GAGGED, Kind.MOUTH_PLUG],
	"type II suit": [Airway.CHOKED, Kind.LATEX_SUIT_II],
	"transformed dildo ball": [Airway.FREE, Kind.BALL_GAG, true],
}
var cues := []

static func wear_mouth(body, label: String) -> void:
	const Binding := State.Binding
	body.miracle_rank = 0
	for slot in [Binding.SUIT_FRONT, &"mouth"]:
		if body.is_worn(slot): body.remove_binding(slot)
	var row: Array = MOUTHS[label]
	if row.size() == 1: return
	if row[1] == Kind.LATEX_SUIT_II:
		body.fit_iron_suit()
		return
	body.equip_binding(&"mouth", row[1], row.size() > 2 and row[2])
	if row.size() > 3:
		body.equip_binding(Binding.MUZZLE)
		body.set_sample_fit(Binding.MUZZLE, row[3])
	if label == "open plug": body.remove_binding(Binding.PLUG_CORE)
	if label.begins_with("transformed"):
		body.miracle_rank = 1
		body.settle_equipment()

func check_noise(fall: bool, loud: bool, label: String, simultaneous := false) -> void:
	var p: Actor = current_scene.player
	var encounter = current_scene.get_node("PatrolEncounter")
	# Every loud cue spends 20 seconds. Refill so that a long matrix never reaches zero.
	encounter._inspection_left = 120.0
	var before: float = encounter._inspection_left
	var children: int = encounter.get_child_count()
	cues.clear()
	p.pleasure.lock_left = 0.0
	p.pleasure.climax_count = 0
	p.pleasure.value = p.pleasure.MAXIMUM - 0.01 if simultaneous else 0.0
	if fall:
		p._lose_balance()
	else:
		p.pleasure.gain(p.pleasure.MAXIMUM)
	check((p.pleasure.lock_left > 0.0) == (not fall or simultaneous), label + " climax")
	var bell := not fall and p.body.loudest_bell() != null
	if not fall and not bell: check(cues.is_empty(), label + " no early voice")
	if p.pleasure.lock_left > 0:
		if simultaneous:
			p.pleasure.advance(1.0)
			p.pleasure.try_quiet()
		p.pleasure.advance(1.8)
	var expected := Actor.NoiseCue.FALL if fall else (Actor.NoiseCue.BELL_LARGE if bell else Actor.NoiseCue.CLIMAX)
	check(cues == [expected], label + " single cue")
	check(encounter.get_child_count() == children + 1, label + " wave count")
	var wave = encounter.get_child(-1)
	check(wave.material.get_shader_parameter("loud") == loud, label + " ring")
	check(is_equal_approx(before - encounter._inspection_left, 20.0 if loud else 0.0), label + " patrol")

func check_quiet(p: Actor, encounter, unit) -> void:
	var hud = current_scene.get_node("Overlay/Location")
	var meter := p.pleasure
	var cutin = hud.get_node("ClimaxCutin")
	var button := InputEventKey.new()
	button.keycode = KEY_SPACE
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	var tap := InputEventScreenTouch.new()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	for sample in [[-0.1,button],[0.0,button],[0.3,click],[0.5,tap],[1.0,pad],[1.1,button]]:
		meter.advance(meter.lock_left + 100.0)
		meter.climax_count = 0
		p.stamina = p.stamina_limit
		p.exhausted = false
		unit.mode = unit.Mode.PATROL
		unit.global_position = p.global_position + Vector2.RIGHT * (Actor.Bells.SMALL_RADIUS + 1.0)
		var before: float = encounter._inspection_left
		cues.clear()
		meter.gain(meter.maximum)
		var t := lerpf(meter.voice_window.x, meter.voice_window.y, sample[0])
		meter.advance(t)
		check(cues.is_empty() and cutin.prompt.is_visible_in_tree(),"pending voice " + str(t))
		check(cutin.prompt.get_global_rect().end.y <= hud.console.spell_dock.position.y,"clear spell dock")
		tap.position = cutin.prompt.get_global_rect().get_center()
		click.position = cutin.stage.get_center()
		var press = sample[1]
		press.pressed = true
		root.push_input(press,true)
		press.pressed = false
		root.push_input(press,true)
		var quiet: bool = sample[0] >= 0.0 and sample[0] <= 1.0
		check(meter.voice == (meter.Voice.QUIET if quiet else meter.Voice.MISSED),"press window " + str(t))
		check((unit.mode == unit.Mode.INVESTIGATE) != quiet, "hearing beyond small radius " + str(t))
		check(is_equal_approx(before - encounter._inspection_left, 0.0 if quiet else 20.0),"inspection after press " + str(t))
		check(hud.hero_voice.volume_db == (-17.0 if quiet else -5.0),"spoken gain " + str(t))
		meter.try_quiet()
		meter.advance(2.0)
		check(cues == [Actor.NoiseCue.CLIMAX], "one voice on repeated press and timeout")

func check_voice_position() -> void:
	var meter := Actor.Pleasure.new()
	meter.rng.seed = 3612
	for pressure in [0.0, 1.29]:
		var earliest := meter.VOICE_TIMEOUT
		var latest := 0.0
		for i in 64:
			meter.prepare_voice(1.0, 1.0, pressure)
			var window := meter.voice_window
			earliest = minf(earliest, window.x)
			latest = maxf(latest, window.y)
			check(is_equal_approx(window.y - window.x, 0.5 - 0.28 * pressure), "position preserves width")
		check(earliest >= 0.35 - 0.000001 and latest <= 1.40 + 0.000001, "both ends stay clear")
		check(earliest < 0.45 and latest > 1.30, "same pressure can roll either side")
	var state := meter.rng.state
	meter.prepare_voice(1.0, 1.0, 1.30)
	check(meter.voice_window == Vector2.ZERO and meter.rng.state == state, "no position draw for forced outcome")

func check_voice_pressure(p: Actor) -> void:
	var meter := p.pleasure
	for sample in [[0.75,0.0,1.0,0.0],[0.375,0.0,1.0,0.25],[1.0,15.0,1.0,0.15],
[1.0,0.0,1.1,0.15],[0.10,32.0,1.3,1.0 + 1.0/30.0]]:
		meter.advance(150.0)
		meter.climax_count = 0
		meter.after_left = sample[1]
		p.stamina = p.stamina_limit * sample[0]
		meter.gain(meter.maximum * sample[2] / (meter.AFTERGLOW_GAIN if meter.after_left > 0.0 else 1.0))
		var window := meter.voice_window
		check(is_equal_approx(window.y - window.x, 0.5 - 0.28 * sample[3]), "voice pressure before costs " + str(sample))
		p.stamina = p.stamina_limit
		meter.advance(window.x)
		check(meter.voice_window == window and meter.in_voice_window(), "recovery keeps the opening boundary")
		meter.advance(window.y - window.x)
		check(meter.in_voice_window(), "inclusive closing boundary")
		meter.advance(0.005)
		check(not meter.in_voice_window(), "past adaptive window")
		meter.try_quiet()
		check(is_equal_approx(meter.voice_stop, window.y + 0.005) and meter.voice == meter.Voice.MISSED, "late input stays visible")
	meter.advance(150.0)
	p.stamina = p.stamina_limit

func check_gag_and_count(p: Actor) -> void:
	var meter := p.pleasure
	var body := p.body
	var cutin = current_scene.get_node("Overlay/Location/ClimaxCutin")
	for sample in [[Kind.BIT_GAG,false,0.04],[Kind.CLOTH_GAG,false,0.04],[Kind.X_GAG,false,0.04],
			[Kind.OPENER,false,0.08],[Kind.BALL_GAG,false,0.12],[Kind.CLOTH_WAD,false,0.16],
			[Kind.HARNESS_GAG,false,0.20],[Kind.BALL_GAG,true,0.30],[Kind.MOUTH_PLUG,false,0.30],
			[Kind.HARNESS_GAG,true,0.40]]:
		body.equip_binding(&"mouth", sample[0], sample[1])
		check(is_equal_approx(body.gag_pressure(),sample[2]),"mouth pressure " + str(sample))
		if sample[0] == Kind.MOUTH_PLUG:
			body.remove_binding(State.Binding.PLUG_CORE)
			check(is_equal_approx(body.gag_pressure(),0.12),"open plug matches a regular gag")
	body.equip_binding(State.Binding.MUZZLE,Kind.MUZZLE)
	check(is_equal_approx(body.gag_pressure(),0.48),"cover adds difficulty")
	body.remove_binding(State.Binding.MUZZLE)
	meter.climax_count = 0
	for n in range(1,13):
		meter.advance(150.0)
		meter.after_left = 30.0
		p.stamina = p.stamina_limit
		cues.clear()
		meter.gain(meter.maximum * 1.2 / meter.AFTERGLOW_GAIN)
		var expected_count := n % 11
		check(meter.climax_count == expected_count, "only a forced outcome clears the count " + str(n))
		meter.gain(1.0)
		if n != 11:
			if n == 12:
				check(is_equal_approx(meter.voice_window.y - meter.voice_window.x, 0.22),"reset restores the first width")
			check(meter.voice == meter.Voice.WAITING and cues.is_empty(), "playable below limit " + str(n))
			meter.advance((meter.voice_window.x+meter.voice_window.y)*0.5)
			if n % 2: meter.try_quiet()
		else:
			check(meter.voice == meter.Voice.OVERWHELMED and not cutin.is_processing_input() and
					cutin.prompt.visible and not cutin.lettering.text.is_empty(), "forced outcome skips input " + str(n))
			check(cues == [Actor.NoiseCue.CLIMAX],"immediate voice " + str(n))
			meter.try_quiet()
		meter.advance(2.0)
		check(meter.climax_count == expected_count and cues == [Actor.NoiseCue.CLIMAX],"no duplicate voice or count")
	body.remove_binding(&"mouth")
	meter.advance(150.0)
	p.stamina = p.stamina_limit
	meter.gain(meter.maximum)
	check(meter.climax_count == 2 and is_equal_approx(meter.voice_window.y - meter.voice_window.x, 0.4916),
			"rest and removal keep the first count of the new sequence")
	meter.advance(150.0)
	meter.climax_count = 14
	p.stamina = p.stamina_limit
	meter.gain(meter.maximum)
	check(meter.climax_count == 15 and is_equal_approx(meter.voice_window.y - meter.voice_window.x, 0.416),
			"count penalty stops growing after ten events")
	meter.advance(150.0)
	p.stamina = p.stamina_limit

func check_cabinet(p: Actor, encounter, unit) -> void:
	p.pleasure.after_left = 0.0
	p.pleasure.lock_left = 0.0
	for slot in p.body._worn.keys():
		p.body.remove_binding(slot)
	var drawer := preload("res://cabinet_track.gd").new()
	drawer.size = Vector2(16, 12)
	drawer.drawer = true
	current_scene.add_child(drawer)
	drawer.open_changed.connect(current_scene._container_changed.bind(drawer))
	var start: Vector2 = current_scene.get_node("Floor").local_world("旧工具间",122,359)
	drawer.global_position = start
	var opened_at := drawer.interaction_point() + Vector2.DOWN * drawer.travel() * 0.72
	var pace := p.base_move_speed()
	for sample in [[0.25, false], [1.0, false], [1.0, true]]:
		var slow: bool = sample[0] <= 0.5 or sample[1]
		p.marker.rotation = PI
		p.stamina = p.stamina_limit
		p.exhausted = false
		p.apply_fitted_posture(Actor.Posture.SUPINE if sample[1] else Actor.Posture.STANDING, drawer.interaction_point()+Vector2.DOWN*12)
		unit.mode = unit.Mode.PATROL
		unit.global_position = opened_at + Vector2.RIGHT * (Actor.Bells.SMALL_RADIUS+2)
		check(drawer.attach_grip(p, Actor.Inventory.Slot.FEET if sample[1] else Actor.Inventory.Slot.LEFT_HAND),"cabinet grip")
		cues.clear()
		p.begin_handle_drag(drawer.drag_destination, Vector2.DOWN * 3.0)
		for tick in 120:
			p._drag_displacement = Vector2.DOWN * (30.0 if sample[1] else pace * float(sample[0]) * (tick+1) / 60.0)
			p._update_motion(1.0/60.0)
			if drawer.opened: break
		check(drawer.opened and cues == [Actor.NoiseCue.CONTAINER_SMALL if slow else Actor.NoiseCue.CONTAINER],"one cabinet sound " + str(sample))
		check((unit.mode == unit.Mode.INVESTIGATE) != slow, "cabinet hearing " + str(sample))
		var wave = encounter.get_child(-1)
		check(wave.get_child_count() == 1 and wave.get_child(0).volume_db == (-17.0 if slow else -12.0),"cabinet volume")
		if slow: check(wave.material.get_shader_parameter("reach") <= Actor.Bells.SMALL_RADIUS,"small cabinet wave")
		drawer.release_grip()
		drawer.close_for_enemy(p)
		check(cues.size()==1,"no closing sound")
	cues.clear()
	drawer.passcode = "1234"
	drawer.has_lock = true
	check(drawer.unlock("1234") and cues == [Actor.NoiseCue.CONTAINER],"automatic cabinet stays medium")
	drawer.queue_free()

func check_echo(p: Actor, encounter) -> void:
	const Terms := preload("res://factory/terms.gd")
	const Encounter := preload("res://factory/patrol_encounter.gd")
	var previous := Terms.active.duplicate()
	var counters := Terms.counters.duplicate()
	var door = encounter.cell
	var box = encounter.units.filter(func(u): return u.kind == u.Kind.BOX and not u.elite)[0]
	var inside: Vector2 = encounter._sound_zones.regions("旧工具间")[0].get_center()
	var outside: Vector2 = door.to_global(Vector2(encounter._passage_x(door), -52.0 * encounter._inside_side(door)))
	check(door.is_closed() and encounter._floor_plan.location_at(outside) == "环廊", "closed tool room and hallway")
	p.global_position = inside
	box.global_position = outside
	var before: float = encounter._inspection_left
	encounter._inspection_left = 146.0
	for level in range(5):
		Terms.install({"echo":level} if level else {})
		for cue in [Actor.NoiseCue.CONTAINER, Actor.NoiseCue.FALL]:
			box.mode = box.Mode.PATROL
			p.noise_made.emit(cue, inside)
			check(box.mode == box.Mode.PATROL, "indoor noise stays inside at echo %d cue %d" % [level, cue])
	check(is_equal_approx(encounter._inspection_left, 46.0), "echo retains loud inspection penalty")
	box.global_position = inside + Vector2.RIGHT * 60.0
	p.noise_made.emit(Actor.NoiseCue.CONTAINER_SMALL, inside)
	check(box.mode == box.Mode.INVESTIGATE, "echo extends small sounds within the room")
	p.global_position = outside
	p.force_update_transform()
	current_scene.camera.offset = Vector2.ZERO
	current_scene.camera.align()
	current_scene.camera.reset_smoothing()
	current_scene.camera.force_update_scroll()
	var sight = current_scene.get_node("Sight")
	current_scene.camera.offset = door.global_position - sight.view().get_center()
	current_scene.camera.force_update_scroll()
	var view: Rect2 = sight.view()
	check(view.has_point(box.global_position), "indoor listener in view")
	box.mode = box.Mode.PATROL
	p.noise_made.emit(Actor.NoiseCue.CONTAINER, outside)
	check(box.mode == box.Mode.PATROL, "medium corridor noise stays outside with echo")
	p.noise_made.emit(Actor.NoiseCue.FALL, outside)
	check(box.mode == box.Mode.PATROL, "closed door stops loud corridor noise even with echo")
	p.noise_made.emit(Actor.NoiseCue.ALARM, inside)
	check(encounter.get_child(-1).get_child_count() == 0, "closed door silences a remote alarm")
	# Keep the same listener and change only the actual gap and path length.
	Terms.install()
	var side: float = encounter._inside_side(door)
	p.global_position = door.to_global(Vector2(0, side * 80))
	door._slide_by(door.TRAVEL * 0.5, p, true)
	var alarm: Vector2 = door.to_global(Vector2(0, -side * 40.0))
	p.noise_made.emit(Actor.NoiseCue.ALARM, alarm)
	var sound = encounter.get_child(-1).get_child(-1)
	check(sound is AudioStreamPlayer and is_equal_approx(sound.volume_db, -6.0 + linear_to_db(40.0 / 280.0)), "alarm attenuates on both sides of a half-open door")
	for distance in [39.0, 40.0, 41.0]:
		box.mode = box.Mode.PATROL
		box.global_position = door.to_global(Vector2(0, -side * distance))
		p.noise_made.emit(Actor.NoiseCue.CONTAINER, p.global_position)
		check((box.mode == box.Mode.INVESTIGATE) == (distance <= 40.0), "half-open door boundary %s" % distance)
		var wave = encounter.get_child(-1)
		check(wave.get_child_count() == 2, "one relay and one audio player")
		var relay = wave.get_child(0)
		check(relay.global_position == door.global_position and is_equal_approx(relay.material.get_shader_parameter("reach"), 40.0), "shared visual and hearing radius")
		check(is_equal_approx(relay.material.get_shader_parameter("travelled"), 80.0), "relay starts after sound reaches the door")
	p.noise_made.emit(Actor.NoiseCue.FALL, p.global_position)
	check(box.mode == box.Mode.INVESTIGATE and box.sound_origin == p.global_position, "loud noise retains real target")
	box.mode = box.Mode.PATROL
	p.noise_made.emit(Actor.NoiseCue.CONTAINER_SMALL, p.global_position)
	check(box.mode == box.Mode.PATROL, "sound fades before reaching door")
	door.open_for_enemy(p)
	p.noise_made.emit(Actor.NoiseCue.CONTAINER, p.global_position)
	check(box.mode == box.Mode.INVESTIGATE, "fully open door extends audible path")
	p.global_position = outside
	box.global_position = inside
	box.mode = box.Mode.PATROL
	p.noise_made.emit(Actor.NoiseCue.FALL, outside)
	check(box.mode == box.Mode.INVESTIGATE, "loud corridor noise crosses open door")
	# An offscreen segment is audible with echo, independent of the camera.
	var found := false
	for area: Rect2 in encounter._sound_zones.regions("环廊"):
		for point in [area.position + area.size * 0.1, area.end - area.size * 0.1]:
			var distance := outside.distance_to(point)
			if view.has_point(point) or distance <= 160.0 or distance >= 320.0: continue
			box.global_position = point
			found = true
			break
		if found: break
	check(found, "offscreen hallway listener")
	for level in [0, 4]:
		Terms.install({"echo":level} if level else {})
		box.mode = box.Mode.PATROL
		p.noise_made.emit(Actor.NoiseCue.CONTAINER, outside)
		check((box.mode == box.Mode.INVESTIGATE) == (level == 4), "offscreen hallway echo %d" % level)
	for doors in encounter._doors_by_room.values():
		for panel in doors:
			if panel is Encounter.HingedDoor:
				panel._turn_to(PI * 0.25, null, true)
				check(is_equal_approx(encounter.SoundZones.opening(panel), 0.5), "hinge 45 degrees")
				panel.close_for_enemy(p)
			elif panel is Encounter.IronReader:
				panel._slide_by(panel.TRAVEL * 0.25, p, true)
				check(is_equal_approx(encounter.SoundZones.opening(panel), 0.25), "card reader quarter open")
				panel.close_for_enemy(p)
	door.break_panel()
	check(encounter.SoundZones.opening(door) == 1.0, "breached passage")
	# Isolate the second door from the random corridor length.
	var archive = encounter._doors_by_room["档案室"][0]
	var span: float = door.global_position.distance_to(archive.global_position)
	var origin: Vector2 = door.to_global(Vector2(0, side * 40.0))
	var zones = encounter._sound_zones
	var closed = zones.propagate("旧工具间", origin, span + 120.0)
	check(closed.size() == 2 and closed[1].zone == "环廊", "closed archive blocks the second crossing")
	archive._slide_by(archive.TRAVEL * 0.5, p, true)
	var through = zones.propagate("旧工具间", origin, span + 120.0)
	check(through.size() == 3 and through[2].zone == "档案室" and absf(through[2].radius - 40.0) < 0.01, "two doors deduct the travelled distance before transmission")
	archive.close_for_enemy(p)
	check(through[2].contains(archive.to_global(Vector2(0, encounter._inside_side(archive) * 30.0))), "closing after emission preserves the sound snapshot")
	Terms.install(previous, counters)
	encounter._inspection_left = before

func run() -> void:
	const TouchBuild := preload("res://player/talent_build.gd")
	TouchBuild.Progress.profile_prefix = "user://noise_%d_" % Time.get_ticks_usec()
	TouchBuild.storage_path = "user://hook_build_%d.cfg" % OS.get_process_id()
	TouchBuild.Progress.storage_path = "user://hook_progress_%d.cfg" % OS.get_process_id()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await process_frame
	tap(current_scene.get_node("Menu/Actions/Start"))
	await create_timer(.35).timeout
	tap(current_scene.get_node("SaveMenu").rows[0])
	await scene_changed
	current_scene.hub.depart()
	await process_frame
	tap(current_scene.hub.get_node("TermsMenu").start)
	await scene_changed
	await process_frame
	var p: Actor = current_scene.player
	# The starting loadout can have no impact-triggered gear.
	p.body.primary_family = State.Binding.Family.LEATHER
	p.body.equip_binding(&"vagina_outer")
	check(p.body.fall_stimulus() > 0.01, "impact can cross the threshold")
	p.noise_made.connect(func(cue, _origin): cues.append(cue))
	for label in MOUTHS:
		wear_mouth(p.body, label)
		var choked: bool = MOUTHS[label][0] == Airway.CHOKED
		if MOUTHS[label].size() > 1:
			var gag := p.body.binding_at(State.Binding.SUIT_FRONT if label == "type II suit" else &"mouth")
			check(gag != null and gag.kind == MOUTHS[label][1] and gag.dildo_gag == (MOUTHS[label].size() > 2 and MOUTHS[label][2]), label + " equipped")
		check_noise(false, not choked, label)
		check_noise(true, true, label + " fall")
		if choked: check_noise(true, true, label + " fall at threshold", true)
	wear_mouth(p.body, "dildo harness")
	p.body.equip_binding(&"nipples",Kind.BELL_RING)
	check_noise(false,true,"ring overrides muffled voice")
	check_noise(true,true,"combined impact",true)
	var encounter = current_scene.get_node("PatrolEncounter")
	var u = encounter.units[-1]
	p.global_position = encounter._sound_zones.regions("旧工具间")[0].get_center()
	u.mode = u.Mode.PATROL
	u.global_position = p.global_position + Vector2(Actor.Bells.SMALL_RADIUS+1.0,0)
	p.bells.ring(0)
	check(u.mode != u.Mode.INVESTIGATE,"outside small")
	var patrol: float = encounter._inspection_left
	p.noise_made.emit(Actor.NoiseCue.HOOK_BREAK,p.global_position)
	check(u.mode == u.Mode.INVESTIGATE and encounter._inspection_left == patrol,"hook: medium investigation without loud patrol penalty")
	u.mode = u.Mode.PATROL
	p.bells.ring(1)
	check(u.mode == u.Mode.INVESTIGATE,"inside medium")
	u.mode = u.Mode.PATROL
	u.global_position = p.global_position + Vector2(Actor.Bells.SMALL_RADIUS,0)
	p.bells.ring(0)
	check(u.mode == u.Mode.INVESTIGATE,"small boundary")
	p.body.remove_binding(&"nipples")
	check(p.body.take_off(&"mouth"), "remove gag")
	encounter._inspection_left = 120.0
	check_quiet(p,encounter,u)
	check_voice_position()
	check_voice_pressure(p)
	check_gag_and_count(p)
	check_cabinet(p,encounter,u)
	check_echo(p, encounter)
	current_scene.get_node("Overlay/Location/PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(preload("res://factory/terms_presets.gd").path()))
	print("NOISE ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
