extends SceneTree

# The tools directory is excluded from exports. Run this script externally
# with --main-pack to exercise the game's own scenes and imported animations.
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("Climax cutin: " + label)

func _capture(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty(): return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(args[0].path_join(label + ".png")) == OK, label)

func _play(stage, rope: bool, amount: float) -> void:
	var actor = stage.player
	var meter = actor.pleasure
	var cutin = stage.get_node("Overlay/Location/ClimaxCutin")
	var figure = cutin.figure
	var cue := &"climax_muffled" if actor.body.is_worn(&"mouth") else &"climax"
	check(not cutin.visible, "cutin hidden before threshold")
	var origin: int = actor.posture
	meter.gain(amount)
	if origin != actor.posture:
		check(cutin.contact==actor.impact_delay(origin) and cutin.figure.modulate.a==0,"acknowledge the fall before covering the room")
		check(stage.get_node("Overlay/Location/HopAudio").landing_wait>0,"a direct climax fall schedules one local impact")
	else:
		check(cutin.contact==0.0,"no fall entrance while supported or already down")
	check(cutin.is_visible_in_tree() and actor.movement_locked, "threshold presents cutin during lock")
	check(figure.mesh == (cutin.RopeClip if rope else cutin.Clip), "motion follows run material")
	check(figure.texture == (cutin.RopeAtlas if rope else cutin.Atlas), "atlas matches motion")
	check(cutin.lettering.text.is_empty() and cutin.prompt.visible, "wait for voice before speaking")
	check(is_zero_approx(figure._frame), "motion starts at first frame")
	check(cutin.mouth_path.size() == figure.last_frame+1 and cutin.breath.mouse_filter == Control.MOUSE_FILTER_IGNORE, "breath follows motion without intercepting input")
	check(cutin.track.end.y < cutin.prompt.position.y and cutin.aura.position.y >= cutin.Playfield.HEADER,"presentation clears input and header")
	for entry in stage.get_node("Overlay/Location").value_feedback.changes:
		check(entry.kind != stage.get_node("Overlay/Location").value_feedback.Kind.PLEASURE,"no double popup on threshold reset")
	if rope:
		check(figure.last_frame == 150 and figure.fps == 30, "rope uses complete five-second motion")
		check(cutin.card.position.y >= 58.0, "rope clears the top bar")
	var duration: float = meter.lock_duration
	var tag := ("rope" if rope else "leather") + str(int(amount))
	for part in [0.24, 0.62, 0.94]:
		meter.advance(meter.lock_left - duration * (1.0 - part))
		check(cutin.visible and is_equal_approx(cutin.progress, part), "cutin follows remaining lock")
		check(cutin.aura.heat>0 and cutin.aura.heat<=1 and figure.shader_material.get_shader_parameter(&"cheek_heat").z>0,"heat follows active clip")
		if meter.voice_elapsed >= meter.VOICE_TIMEOUT:
			check(cutin.lettering.text in load("res://factory/action_barks.gd").choices_for(cue, 0), "speech follows mouth state")
		var cycles := 1 if rope else maxi(1, roundi(duration * figure.fps / figure.last_frame))
		var expected := fposmod(part * cycles, 1.0) * float(figure.last_frame)
		check(is_equal_approx(figure.shader_material.get_shader_parameter(&"motion_frame"), expected), "pose at " + str(part))
		if rope:
			var history = stage.get_node("Overlay/Location").event_log
			check(not cutin.lettering.get_global_rect().intersects(history.list.get_global_rect()), "rope line clears live event log")
			check(cutin.stage.encloses(cutin.lettering.get_rect()), "rope line stays on stage")
		if part != 0.94:
			await _capture(tag + "_" + str(roundi(part * 100)))
	meter.advance(meter.lock_left)
	check(not cutin.visible and not actor.movement_locked and meter.after_left > 0, "cutin and lock end together")
	meter.advance(meter.after_left)

func _check_feedback(stage) -> void:
	var hud = stage.get_node("Overlay/Location")
	var fx = hud.get_node("PleasureVignette")
	var p = stage.player
	var m = p.pleasure
	var echo = fx.echo
	var cutin = hud.get_node("ClimaxCutin")
	var children: int = stage.get_node("Overlay").get_child_count()
	m.value_changed.emit(0.0)
	check(not echo.is_processing() and fx._release == 0.0,"restore clears past cues")
	m.gain(.01)
	fx.gauge.display_pleasure(m)
	check(fx.gauge._gain>0 and echo.pressure>0,"small gains animate without waiting for a whole point")
	m.gain(m.maximum*.5-m.value)
	check(echo.is_processing() and echo.rise>0 and echo.remaining[echo.Cue.HIGH]==0,"exactly half shows a gain without the penalty cue")
	m.gain(.1)
	check(echo.remaining[echo.Cue.HIGH]>0,"threshold cue follows penalty")
	p.vibration_started.emit()
	p.vibration_started.emit()
	check(fx._ripple==1.0 and stage.get_node("Overlay").get_child_count()==children,"simultaneous motors share one pass")
	check(not fx.can_process() and not echo.can_process() and not fx.heart_audio.can_process(),"pause freezes new effects")
	m.value_changed.emit(0.0)
	check(fx._ripple==0 and not echo.is_processing() and not fx.heart_audio.playing,"snapshot does not replay motor or heart")
	check(fx.gauge._gain==0 and echo.landing==0 and hud.get_node("HopAudio").landing_wait==0,"restore clears delayed effects")
	var quiet := 0.0
	var quality: int = cutin.aura.Options.scene_quality
	for success in [true,false]:
		p.stamina = p.stamina_limit
		m.gain((m.maximum-m.value)/(m.AFTERGLOW_GAIN if m.after_left>0 else 1.0))
		p.vibration_started.emit()
		check(fx._ripple==0 and not echo.is_processing(),"lock suppresses field pulses")
		cutin.aura.Options.scene_quality = cutin.aura.Options.Quality.HIGH if success else cutin.aura.Options.Quality.CLASSIC
		m.advance((m.voice_window.x+m.voice_window.y)*.5 if success else .15)
		check((cutin.aura.blur.material != null) == success, "cutin follows live quality selection")
		m.try_quiet()
		if success:
			quiet = cutin.aura.release
			check(m.voice==m.Voice.QUIET and quiet>0.0,"quiet response")
		else:
			check(m.voice==m.Voice.MISSED and cutin.aura.release>quiet,"miss produces a stronger response")
		m.advance(m.lock_left)
		check(fx._release==1.0 and echo.remaining[echo.Cue.RECOVERY]>0,"end of lock starts recovery once")
		check(m.tolerance_level==(0 if success else 1),"only repeat earns tolerance")
	cutin.aura.Options.scene_quality = quality
	m.apply_mark(1.0)
	check(echo.remaining[echo.Cue.MARK]>0.0,"temporary mark feedback")
	m.value_changed.emit(0.0)
	check(not echo.is_processing() and fx._release==0,"restoring tolerance does not fire a second recovery")

func _check_voice(stage, muffled: bool) -> void:
	var hud = stage.get_node("Overlay/Location")
	var v = hud.hero_voice
	var p = stage.player
	var m = p.pleasure
	m.advance(m.after_left + 1.0)
	if muffled: p.body.equip_binding(&"mouth", p.body.Binding.Kind.BALL_GAG)
	var bank := "/albion_delivery/4/" + ("reaction/gag_" if muffled else "qte/high/")
	var result := "/field/climax_muffled/" if muffled else "/field/climax/"
	var lines := []
	hud.action_feed.climax_line_selected.connect(func(words): lines.append(words))
	v.breaths.rng.seed = 235
	p.stamina = p.stamina_limit
	m.gain(m.maximum * 2.0)
	check(m.voice == m.Voice.WAITING and v.playing and v.stream.resource_path.contains(bank), "high tier fills the wait immediately")
	check(lines.is_empty() and not v.can_process(), "waiting breath respects pause and has no caption")
	m.advance((m.voice_window.x + m.voice_window.y) * .5)
	m.try_quiet()
	check(m.voice == m.Voice.QUIET and v.stream.resource_path.contains(result) and v.volume_db == -17.0, "quiet result replaces intro")
	var next: float = v._breath_until
	check(next > m.voice_elapsed and next - m.voice_elapsed < v.stream.get_length() - .6, "skip the recorded silence")
	m.advance(next - m.voice_elapsed + .02)
	check(v.playing and v.stream.resource_path.contains(bank) and v.volume_db <= -15.0, "quiet fill returns after result")
	m.value_changed.emit(0.0)
	m.changed.emit()
	check(v.playing and v.stream.resource_path.contains(bank), "resume fills only remaining time")
	var changes := 0
	for i in 100:
		if m.lock_left < .5: break
		var before: float = v._breath_until
		m.advance(.1)
		if v._breath_until != before: changes += 1
		check(v.playing and v.stream.resource_path.contains(bank) and v.volume_db <= -15.0, "extended fill follows the current mouth and volume")
	check(changes >= 3 and lines.size() == 1, "a long lock varies the take without another result")
	m.advance(m.lock_left)
	check(not v.playing and v._breath_until < 0.0 and v.volume_db == v.NORMAL_DB, "lock ends without stale voice or volume")

func run() -> void:
	var scene := load(ProjectSettings.get_setting("application/run/play_scene")) as PackedScene
	for rope in [true, false]:
		var stage := scene.instantiate()
		for candidate in 100:
			seed(candidate)
			if (randi() & 1) == int(rope):
				seed(candidate)
				break
		root.add_child(stage)
		current_scene = stage
		await process_frame
		paused = true
		var body = stage.player.body
		check(body.primary_family == (body.Binding.Family.ROPE if rope else body.Binding.Family.LEATHER), "real run material")
		await _play(stage, rope, 100.0)
		for site in body._worn.keys():
			body.unlock(site)
			body.take_off(site)
		await _play(stage, rope, 200.0)
		_check_feedback(stage)
		_check_voice(stage, rope)
		unload_current_scene()
		paused = false
		# Let the mixer release voice playback after the accelerated lock.
		await create_timer(0.3).timeout
	print("CLIMAX CUTIN ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
