extends SceneTree

const Controller := preload("res://factory/imbalance_feedback.gd")
const Options := preload("res://factory/display_options.gd")

var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failed += 1
		print("FAIL ", label)

func run() -> void:
	var mode := Options.imbalance_fx
	Options.imbalance_fx = 2
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await process_frame
	var stage := current_scene
	var player = stage.player
	var hud = stage.get_node("Overlay/Location")
	var fx = hud.feedback
	var water = fx.water
	var meter = player.pleasure
	var cutin = fx._cutin
	check(water.get_index() > cutin.get_index() and water.z_index >= cutin.z_index, "above cutin")
	check(water.get_index() < hud.get_node("PauseMenu").get_index(), "below pause")
	check(water.mouse_filter == Control.MOUSE_FILTER_IGNORE, "pass input")
	check(not water.visible, "idle")
	check(fx._weight() >= 0.0 and fx._weight() <= 1.0, "normalized tension")
	meter.gain(meter.maximum)
	if meter.voice == meter.Voice.WAITING:
		meter.try_quiet()
	check(meter.lock_left > 0, "locked")
	check(fx._due >= 0.0 and fx._due < meter.lock_left, "voice sync")
	var pending: float = fx.pending_delay()
	fx.restore(pending)
	check(is_equal_approx(fx.pending_delay(), pending), "resume delay")
	var before: float = meter.lock_left
	fx._physics_process(fx._due + 0.01)
	check(water.visible and meter.lock_left == before, "isolated burst")
	var cutin_area: Rect2 = cutin.stage.grow_side(SIDE_TOP, -Controller.Playfield.HEADER)
	check(water.get_rect().is_equal_approx(Rect2(Vector2.ZERO, hud.size)), "whole window")
	check(water._kick.get_rect().is_equal_approx(cutin_area), "impulse limited to scene")
	check(water._guard_count > 0, "protected UI")
	var first = water._impacts.front()
	var entry: Vector2 = first.jets[0].origin
	check(entry.y > 1.0 and entry.x >= 0.08 and entry.x <= 0.92, "bottom entry")
	check(water._rate > 0.0, "meter drives charge")
	_check_layers()
	check(fx.pending_delay() < 0.0, "one burst per resolution")
	fx.restore(fx.pending_delay())
	check(fx.pending_delay() < 0.0, "spent burst survives reload")
	fx.voice.stop()
	fx._schedule()
	check(is_equal_approx(fx.pending_delay(), minf(1.55, maxf(0.0, before-.45))), "silent fallback")
	fx.actor = {"pleasure":meter, "posture":Controller.Posture.STANDING}
	for pose in [Controller.Posture.CROUCHING, Controller.Posture.SITTING, Controller.Posture.SUPINE, Controller.Posture.STANDING]:
		fx.actor.posture = pose
		fx._physics_process(0.41)
		var expected: Vector2 = [Vector2.ONE, Vector2(0.50,1.90), Vector2(0.27,3.0), Vector2(0.72,1.35)][pose]
		check(fx.water._flow.is_equal_approx(expected), "follow actor posture")
	fx.actor = player
	water.advance(2.4,false)
	check(water._impacts.is_empty() and water.visible, "film breaks separately")
	Options.imbalance_fx = 0
	water.advance(0.1,false)
	check(not water.visible, "off")
	Options.imbalance_fx = 1
	water.advance(.1,false)
	check(water.visible and water.material.shader == water.Lite, "lite")
	water.advance(130.0,false)
	check(not water.visible, "complete drain")
	Options.imbalance_fx = mode
	print("IMBALANCE checks=",checks," failed=",failed)
	quit(1 if failed else 0)

func _check_layers() -> void:
	var w := Controller.Splash.new()
	root.add_child(w)
	w._rng.seed = 46315
	w.burst(1.0, 0.0)
	var first := w._impacts[0]
	check(first.jets.size() == 1 and is_equal_approx(first.reach, 0.225), "low frequency")
	check(w._runs.size() == 4 and w._beads.size() == 4, "low tension")
	var gap := w._gap
	w.advance(0.03, true)
	check(w._kick.visible, "visual impact")
	w.advance(0.13, true)
	check(not w._kick.visible, "impact released")
	var quality := Options.scene_quality
	Options.scene_quality = Options.Quality.HIGH
	w.advance(0.0,true)
	check(w._refresh.visible, "refraction samples the cutin above the blurred room")
	Options.scene_quality = Options.Quality.CLASSIC
	w.advance(0.0,true)
	check(not w._refresh.visible, "skip the extra copy without haze")
	Options.scene_quality = quality
	w.advance(0.42, true)
	var run := w._runs[0]
	var age := run.age
	var pos := run.pos.y
	w.set_flow(Vector2(0.27, 3.0))
	w.advance(0.2, true)
	check(w._flow.is_equal_approx(Vector2(0.635, 2.0)), "smooth posture")
	w.advance(0.2, true)
	check(w._flow.is_equal_approx(Vector2(0.27, 3.0)), "supine")
	check(run.age > age and run.pos.y > pos and run.age - age < 0.22, "existing flow slows")
	w.advance(4.5, false)
	w.burst(1.0, 1.0)
	var second := w._impacts.back() as Controller.Splash.Pulse
	check(run in w._runs and second.flight > first.flight, "overlap and viscosity")
	check(second.reach > 0.30 and second.reach < 0.36 and second.jets.size() == 2, "mid frequency")
	check(w._gap < gap and w._echoes > 0, "gap falls")
	w.advance(w._gap + 0.01, true)
	check(w._impacts.size() == 2 and run in w._runs, "second pulse over runoff")
	var pressure := w._pressure
	w.advance(0.1,true)
	check(w._pressure < pressure, "visual echo adds no pressure")
	for i in 5:
		w.burst(1.0,0.5)
		w.advance(0.12,true)
	var dense := w._impacts.back() as Controller.Splash.Pulse
	check(dense.reach > 0.43 and dense.reach <= 0.5 and dense.jets.size() == 3, "dense cap")
	for i in [1,2]:
		var ratio := (1.0 - dense.jets[i].tip.y) / dense.reach
		check(ratio >= 0.55 and ratio <= 0.75, "short branches")
	w.burst(0.60,0.5)
	check(w._impacts.back().reach < dense.reach, "quiet height")
	check(w._runs.size() <= w.RUN_LIMIT and w._beads.size() <= w.BEAD_LIMIT, "bounded layers")
	w.advance(130.0, false)
	check(not w.visible and w._echoes == 0, "no echoes after unlock")
	w.burst(1.0, 1.0)
	check(w._runs.size() == 2 and w._beads.size() == 8, "high tension")
	var wave := w._impacts[0]
	w._beads[0].pos = Vector2(0.07,0.20)
	w._beads[0].seed = 0.61
	w._beads[1].pos = Vector2(0.07,0.20)
	w._beads[2].pos = Vector2(0.8,-0.3)
	w._beads[3].pos = Vector2(1.1,0.3)
	w._beads[4].pos = Vector2(0.95,0.85)
	w._beads.resize(5)
	w._runs[0].pos = Vector2(0.16,0.73)
	var bead := w._beads[0]
	var other := w._beads[1]
	var lost := w._beads[2]
	var outside := w._beads[3]
	var low := w._beads[4]
	bead.radius = 0.010
	other.radius = 0.012
	var radius := bead.radius
	w.advance(0.72, true)
	check(w._beads.size() == 2 and bead.radius > radius and other not in w._beads, "nearby beads merge")
	check(lost not in w._beads and outside not in w._beads and lost.track == null and outside.track == null, "off glass")
	check(not low.final_drop and low.life < 0.55 and bead.final_drop, "only final drops have minimum travel")
	check(bead.track.users == 1 and bead.track.radius > 0.0, "one wet channel after merge")
	check(w._project(Vector2(.5,1.02), Vector2(-3.0,-4.5), 0.40).y < 0.0, "unrestricted trajectory")
	w.advance(0.45, false)
	check(is_equal_approx(wave.split, 0.45 * 0.27 / 0.60), "supine membrane speed")
	w.advance(0.83, false)
	check(wave.split > 0.53 and wave.split < 1.0, "film opens before retreat")
	var kinds := {}
	for mark in w._marks: kinds[mark.kind] = true
	check(kinds.has(w.Shape.GROOVE) and kinds.has(w.Shape.JET_RIM) and kinds.has(w.Shape.FILM_RIM) and kinds.has(w.Shape.RING), "residue types")
	var head := w._runs[0]
	var incoming := w._trace(w._impacts[0], w._impacts[0].jets[0], head.pos, false)
	var life := head.life
	check(w._feed_run(incoming, 1) and head.life > life and head.feed > 0.0, "run replenished")
	w.advance(3.5, false)
	check(w._impacts.is_empty() and head in w._runs, "run survives film")
	var track := bead.track
	for i in 1300:
		if w._beads.is_empty(): break
		w.advance(0.1,false)
	check(w._beads.is_empty() and bead.travel >= 0.55 and bead.pos.y <= 1.0, "distance drain")
	check(track in w._marks and track.users == 0 and track.head.y - track.tail.y >= 0.55, "wet path survives")
	w.advance(10.0,false)
	check(not w.visible and w._marks.is_empty(), "dry glass")
	for speed in [1.0, 0.72, 0.50, 0.27]:
		w.set_flow(Vector2(speed, 1.0))
		w.advance(0.5,false)
		w.burst(1.0,1.0)
		var sheet := w._impacts[0]
		w.advance(0.30,false)
		check(is_equal_approx(sheet.split, 0.50 * speed), "film follows posture")
		w.advance(120.0,false)
	bead.stretch = 1.0
	w._stretch(bead, 0.0, 0.8 + 0.7 * bead.seed)
	check(bead.stretch > 0.0 and bead.stretch < 0.06, "tail retracts smoothly")
	for i in 36:
		var last := w._last_x
		w.burst(1.0, 0.4)
		var pulse := w._impacts.back() as Controller.Splash.Pulse
		var source := pulse.jets[0].origin.x
		check(absf(last-source) >= 0.12 and source >= 0.08 and source <= 0.92, "new entry")
		for jet in pulse.jets:
			check(absf(jet.angle) <= 12.0 and jet.speed >= 0.85 and jet.speed <= 1.15, "incidence")
		w.advance(0.65, true)
	check(w._marks.size() <= w.MARK_LIMIT, "bounded history")
	w.advance(140.0,false)
	check(not w.visible and w._marks.is_empty(), "dense clear")
	w.free()
