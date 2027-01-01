extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Enemy cues: " + label)

func run() -> void:
	seed(197)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	await physics_frame
	var stage = current_scene
	var player = stage.player
	var encounter = stage.get_node("PatrolEncounter")
	var cues = encounter.enemy_cues
	var sight = stage.get_node("Sight")
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	encounter.change_alert(-encounter.alert.value, true)
	var gun = encounter.turrets[1]
	player.global_position = gun.global_position + Vector2.from_angle(deg_to_rad(150)) * 64
	player.body.commit_binding(&"eyes", player.body.Binding.new(player.body.Binding.Kind.BLINDFOLD, 5))
	stage.camera.offset = Vector2.ZERO
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	var view: Rect2 = sight.view()
	var at: Vector2 = player.global_position
	check(cues.z_index > sight.room.z_index and not cues.z_as_relative, "cues above fog")
	var unit = encounter.units[0]
	var second = encounter.units[1]
	unit.global_position = at + Vector2.LEFT * 60
	second.global_position = unit.global_position + Vector2.DOWN * 8
	for bot in [unit, second]:
		bot.visible = sight.can_see(bot.global_position, false, true)
		bot.echo_previous = Vector2.INF
		bot.echo_wait = 0.0
		bot.echo_action = false
	var bots := [unit, second]
	var rng_before = encounter.rng.state
	cues.advance(bots, at, view, 2.0)
	cues.advance(bots, at, view, 0.1)
	check(cues.pulses.is_empty(), "arrival and idle are quiet")
	for bot in bots: bot.position.x += 0.8
	cues.advance(bots, at, view, 0.016)
	check(cues.pulses.size() == 1 and not cues.pulses[0].action, "nearby movement merges")
	var step = cues.pulses[0]
	var origin: Vector2 = step.origin
	var near_strength: float = step.strength_at(origin + Vector2.RIGHT * 30)
	var mid_strength: float = step.strength_at(origin + Vector2.RIGHT * 60)
	var far_strength: float = step.strength_at(origin + Vector2.RIGHT * 90)
	check(1.0 >= near_strength and near_strength > mid_strength and mid_strength > far_strength and far_strength > 0.0, "movement fades with distance")
	check(step.strength_at(origin + Vector2.RIGHT * 120) == 0.0 and step.strength_at(origin + Vector2.RIGHT * 130) == 0.0, "silent at and beyond hearing range")
	for i in 15:
		unit.position.x += 0.7
		cues.advance(bots, at, view, 0.016)
	check(cues.pulses.size() == 1 and cues.pulses[0].origin == origin, "no continuous tracking")
	unit.position.x += 0.7
	cues.advance(bots, at, view, 0.5)
	check(cues.pulses.is_empty(), "quiet interval between steps")
	unit.position.x += 0.7
	cues.advance(bots, at, view, 1.0)
	check(cues.pulses.size() == 1, "next movement pulse")
	second.show_contact(false)
	cues.advance(bots, at, view, 0.016)
	check(cues.pulses.size() == 1 and cues.pulses[0].source == second and cues.pulses[0].action, "action supersedes a nearby step")
	var hit = cues.pulses[0]
	check(hit.strength_at(hit.origin + Vector2.UP * 60) == mid_strength, "actions use the same falloff in every direction")
	unit.visible = true
	second.visible = true
	unit.show_contact(false)
	cues.advance(bots, at, view, 0.016)
	check(cues.pulses.is_empty(), "visible enemy clears pulse and suppresses action")
	unit.visible = false
	cues.advance(bots, at, view, 0.016)
	check(cues.pulses.is_empty(), "no delayed replay")
	unit.show_contact(true)
	cues.advance(bots, at, view, 0.016)
	check(cues.pulses.size() == 1 and cues.pulses[0].action, "hidden action")
	unit.down_left = 1.0
	cues.advance(bots, at, view, 0.016)
	check(cues.pulses.is_empty(), "stunned unit clears pulse")
	unit.down_left = 0.0
	unit.global_position = at + Vector2.RIGHT * 60
	cues.advance(bots, at, view, 2.0)
	check(cues.pulses.is_empty(), "teleport is quiet")
	unit.global_position = at + Vector2.RIGHT * 121
	unit.echo_action = true
	cues.advance(bots, at, view.grow(200), 0.016)
	check(cues.pulses.is_empty() and encounter.rng.state == rng_before, "range and RNG isolation")
	gun._physics_process(0.10)
	cues.advance([gun], at, view, 0.10)
	check(not gun.visible and gun.spotted_for > 0 and cues.locks.is_empty(), "dark acquisition stays hidden")
	gun._physics_process(0.36)
	cues.advance([gun], at, view, 0.36)
	check(not gun.visible and cues.locks == [gun] and gun.warning_left > 0, "locked in darkness")
	gun._physics_process(0.56)
	cues.advance([gun], at, view, 0.56)
	check(gun.firing and cues.locks == [gun] and cues.pulses.size() == 1, "firing and muzzle pulse")
	player.invisible_left = 1.0
	gun._physics_process(0.01)
	cues.advance([gun], at, view, 0.01)
	check(cues.locks.is_empty(), "lost target removes warning")
	player.invisible_left = 0.0
	gun._physics_process(0.46)
	cues.advance([gun], at, view, 0.46)
	check(cues.locks == [gun], "reacquire")
	gun.take_hit(0, true)
	cues.advance([gun], at, view, 0.01)
	check(cues.locks.is_empty() and cues.pulses.is_empty(), "shutdown clears cues")
	unload_current_scene()
	# The audio mixer runs in real time even under --fixed-fps.
	await process_frame
	OS.delay_msec(180)
	await process_frame
	print("ENEMY CUES ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
