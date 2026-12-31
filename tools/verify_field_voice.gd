extends "res://tools/verify_uncommon.gd"

const Barks := preload("res://factory/action_barks.gd")
var heard: Array[StringName] = []
var generic: Array[StringName] = []

func listen(hud) -> void:
	hud.hero_voice.event_spoken.connect(func(key,_take,_length): heard.append(key))
	hud.action_feed.spoken_action.connect(func(key,_tone,_take,_muted): generic.append(key))

func quiet(v) -> void:
	v.stop()
	v.clear_pending()
	heard.clear()
	generic.clear()

func check_hop_voice(p, v) -> void:
	quiet(v)
	v.muted_by_menu=true
	v.field_action(&"hop",0,0,false)
	v.muted_by_menu=false
	check(not v.playing and v.next_hop_ms==0,"muted hop keeps voice ready")
	var start := Time.get_ticks_msec()
	p.action_reported.emit("",&"hop")
	var deadline: int=v.next_hop_ms
	check(v.playing and v.stream.resource_path.contains("/field/hop") and deadline>=start+2000 and deadline<=Time.get_ticks_msec()+2000,"first hop starts two-second cooldown")
	quiet(v)
	v.field_action(&"hop_bound",0,0,false)
	check(not v.playing and not v.pending_line.is_valid(),"silent repeat is not queued")
	v.field_action(&"punch",0,0,false)
	var attack=v.stream
	p.action_reported.emit("",&"hop")
	v.field_action(&"hop_ankle",0,0,false)
	v.field_action(&"hop",0,0,true)
	check(v.playing and attack.resource_path.contains("/field/punch") and v.stream==attack and v.next_hop_ms==deadline,"hop variants preserve other speech and share the original deadline")
	v.next_hop_ms=Time.get_ticks_msec()
	v.field_action(&"hop",0,0,true)
	check(v.playing and v.stream.resource_path.contains("/field/hop_muffled/") and v.next_hop_ms>Time.get_ticks_msec(),"hop resumes at expiry")
	quiet(v)

func check_hook(stage, hud) -> void:
	var p=stage.player
	var hook=p.hook_sources[0]
	var at:Vector2=hook.global_position+hook.inward*17.0
	p.apply_fitted_posture(p.Posture.SUPINE,at)
	p.marker.global_rotation=Vector2.DOWN.angle_to(-hook.inward)
	hook.mount_height=hook.Height.LOW
	p.body.equip_binding(&"toes")
	p.body.binding_at(&"toes").set_fit(0.5)
	quiet(hud.hero_voice)
	check(stage.try_interact(hook,&"interact"),"hook interaction")
	var trial=hud.hook_trial
	if trial:
		var target=trial.points[&"toes"]
		trial.advance(0,0,0)
		for i in 850:
			if trial.finished: break
			var delta:Vector2=trial.pin-target.aim
			trial.advance(0.016,clampf(delta.x/3,-1,1),clampf(-delta.y/3,-1,1))
		check(trial.finished and heard==[&"hooked"],"say once after hook contact")
		if not trial.finished: trial._close()
	hook.release()
	p.body.remove_binding(&"toes")
	p.apply_fitted_posture(p.Posture.STANDING,at)

const SuitI := State.Binding.Kind.LATEX_SUIT
const SuitII := State.Binding.Kind.LATEX_SUIT_II

func speech_stage():
	var stage = load(ProjectSettings.get_setting("application/run/play_scene")).instantiate()
	var build = stage.get_node("Player").build
	build.skills = {&"wave": 3}
	build.extra_slots = 10
	seed(812)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	await physics_frame
	listen(stage.get_node("Overlay/Location"))
	return stage

# Fit the gear first, then transform through the same call as the first iron defeat.
func dress(stage, gear: Dictionary, transformed: bool) -> void:
	var p = stage.player
	stage.miracle.finish()
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.apply_fitted_posture(p.Posture.STANDING, p.position)
	for slot in gear: p.body.equip_binding(slot, gear[slot])
	if p.body.needs_puncture(&"palm"): p.body.pierce_suit(&"palm")
	if transformed: stage.miracle.transform_now(true)
	p.pleasure.value = 0.0
	p.stamina = p.stamina_limit
	p.mana = p.mana_limit
	await physics_frame

func silence(v) -> void:
	quiet(v)
	v.pending_physical = -1
	v.next_play_ms = 0

func check_trial_beat(trial, v, said: Array, gagged: bool, label: String) -> void:
	check(said.size() == 1, label + ": one line")
	if said.size() != 1: return
	var group: StringName = said[0][0]
	check(String(group).ends_with("_muffled") == gagged, "%s: line group %s" % [label, group])
	var pool: Array = Barks.VOCALIZATIONS[group] if Barks.VOCALIZATIONS.has(group) else trial.voice.GROUPS[group]
	var shown: Array = trial.voice.feed.lines
	check(not shown.is_empty() and shown[0].speech.begins_with(pool[said[0][1]]), label + ": caption shows selected line")
	check(v.playing and v.stream and v.stream.resource_path.contains("/reaction/gag_" if gagged else "/qte/%s/" % group), label + ": recording matches caption")

# A transformation hides worn gear until it ends. A rejected input must stay silent.
func check_hidden_trial(stage, trial, slot: StringName, said: Array, label: String) -> void:
	var v = stage.get_node("Overlay/Location").hero_voice
	var body = stage.player.body
	var item = body.binding_at(slot)
	silence(v)
	said.clear()
	trial.inspector._select(slot)
	trial.inspector.struggle.pressed.emit()
	check(item != null and body.effective_binding_at(slot) == null and not trial.shade.visible, label + ": hidden gear cannot start a trial")
	check(said.is_empty() and heard.is_empty() and not v.playing, label + ": no hidden trial voice")
	stage.miracle.finish()
	await physics_frame
	check(body.effective_binding_at(slot) == item, label + ": original gear returns")
	silence(v)
	said.clear()

func check_trial_speech() -> void:
	var stage = await speech_stage()
	var v = stage.get_node("Overlay/Location").hero_voice
	var trial = stage.get_node("Overlay/Location/StruggleTrial")
	var said := []
	trial.voice.line_selected.connect(func(group, index, _beat): said.append([group, index]))
	var gag: int = stage.player.body.default_kind(&"mouth")
	var rope: int = stage.player.body.default_kind(&"ankle")
	var sole: int = stage.player.body.default_kind(&"sole")
	for row in [
		["trial free", {&"ankle": rope}, false, &"ankle", false],
		["trial gag", {&"mouth": gag, &"ankle": rope}, false, &"ankle", true],
		["trial suit I", {&"suit": SuitI, &"sole": sole}, false, &"sole", false],
		["trial suit II", {&"suit": SuitII}, false, &"suit", true],
		["trial transformed gag", {&"mouth": gag, &"ankle": rope}, true, &"ankle", true],
		["trial transformed suit II", {&"suit": SuitII}, true, &"suit", true],
		["trial gag after transformation", {}, false, &"ankle", true],
	]:
		if row[0] == "trial gag after transformation":
			await dress(stage, {&"mouth": gag, &"ankle": rope}, true)
			stage.miracle.finish()
			await physics_frame
		else: await dress(stage, row[1], row[2])
		if row[2]: await check_hidden_trial(stage, trial, row[3], said, row[0])
		silence(v)
		said.clear()
		trial.inspector._select(row[3])
		trial.inspector.struggle.pressed.emit()
		check(trial.live and trial.shade.visible, row[0] + ": trial opens")
		if not trial.shade.visible: continue
		check_trial_beat(trial, v, said, row[4], row[0] + " begin")
		silence(v)
		said.clear()
		trial.close_button.pressed.emit()
		check_trial_beat(trial, v, said, row[4], row[0] + " miss")
		trial._close()
	await unload_fixture()

func check_wave_speech() -> void:
	var stage = await speech_stage()
	var p = stage.player
	var hud = stage.get_node("Overlay/Location")
	var v = hud.hero_voice
	var bar = hud.get_node("TechniqueBar")
	bar.mode.button_pressed = true
	var gag: int = p.body.default_kind(&"mouth")
	# Any suit binds the hands, so an untransformed type II suit cannot reach a wave.
	for row in [
		["wave free", {}, false, true, false],
		["wave gag", {&"mouth": gag}, false, true, true],
		["wave suit II", {&"suit": SuitII}, false, false, true],
		["wave transformed gag", {&"mouth": gag}, true, true, false],
		["wave transformed suit II", {&"suit": SuitII}, true, true, false],
		["wave gag after transformation", {&"mouth": gag}, true, true, true],
	]:
		await dress(stage, row[1], row[2])
		if row[0] == "wave gag after transformation":
			stage.miracle.finish()
			await physics_frame
		for strong in [false, true]:
			var label := "%s%s" % [row[0], " strong" if strong else ""]
			bar.boost.button_pressed = strong
			p.techniques.advance(3.0, false)
			p.mana = p.mana_limit
			silence(v)
			var swings := []
			var note := func(move, _direction, _reach, _heights, _damage): swings.append([move, p.techniques.swing_ranged])
			p.techniques.strike.connect(note)
			for down in [true, false]:
				var event := InputEventKey.new()
				event.physical_keycode = KEY_J
				event.pressed = down
				Input.parse_input_event(event)
				Input.flush_buffered_events()
				await physics_frame
				await physics_frame
			p.techniques.strike.disconnect(note)
			check(swings == ([[p.techniques.Move.PUNCH, true]] if row[3] else []), label + ": ranged swing")
			if not row[3]:
				check(heard.is_empty() and generic.is_empty(), label + ": no swing, no line")
				continue
			var key := &"hadouken_power" if strong else &"hadouken"
			var latest = hud.action_feed.lines[0]
			if row[4]:
				check(heard.is_empty() and generic == [&"punch_muffled"], label + ": report without move name")
				check(latest.words == ("强化波动拳" if strong else "波动拳") and v.playing and v.stream and v.stream.resource_path.contains("/field/punch_muffled/"), label + ": muffled caption and recording")
			else:
				check(heard == [key] and generic.is_empty(), label + ": call move name")
				check(latest.speech == Barks.MOMENTS[key] and v.playing and v.stream and v.stream.resource_path.contains("/field/%s/" % key), label + ": spoken caption and recording")
	await unload_fixture()

func point_at(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = Vector2.RIGHT
	root.push_input(event, true)
	await process_frame

# A script error only aborts its own function, so the checks around it still pass.
class ScriptErrors extends Logger:
	var count := 0
	func _log_error(_function, _file, _line, _code, _rationale, _notify, type, _traces) -> void:
		if type == ERROR_TYPE_SCRIPT: count += 1

func check_interference_icon() -> void:
	var script_errors := ScriptErrors.new()
	OS.add_logger(script_errors)
	var stage = await speech_stage()
	var p = stage.player
	var strip = stage.get_node("Overlay/Location/BodyInspector").effects
	var icon: Button = strip.buttons[strip.Id.INTERFERENCE]
	var gag: int = p.body.default_kind(&"mouth")
	var open_mouth := "口部施法基础成功率 50%"
	var sealed := "阻止口部施法"
	# Last column: the change made while the pointer stays on the icon, and the caption it leaves.
	for row in [
		["icon gag", {&"mouth": gag}, &"mouth", open_mouth, &"mouth", &""],
		["icon cloth gag", {&"mouth": State.Binding.Kind.CLOTH_GAG}, &"mouth", "口部施法基础成功率 80%", &"transform", &""],
		["icon suit II", {&"suit": SuitII}, &"suit", sealed, &"transform", &""],
		["icon suit II removed", {&"suit": SuitII}, &"suit", sealed, &"suit", &""],
		["icon suit II over gag", {&"mouth": gag, &"suit": SuitII}, &"suit", sealed, &"suit", &"mouth"],
		# Hiding a pinned icon under the pointer refreshes its caption once more without a gag.
		["icon gag pinned", {&"mouth": gag}, &"mouth", open_mouth, &"mouth", &""],
	]:
		await point_at(Vector2.ZERO)
		await dress(stage, row[1], false)
		await process_frame
		await point_at(icon.get_global_rect().get_center())
		if row[0] == "icon gag pinned":
			for down in [true, false]:
				var event := InputEventMouseButton.new()
				event.button_index = MOUSE_BUTTON_LEFT
				event.position = icon.get_global_rect().get_center()
				event.global_position = event.position
				event.pressed = down
				root.push_input(event, true)
			check(strip.selected == strip.Id.INTERFERENCE, row[0] + ": click pins caption")
		var words: String = strip.caption.text
		check(icon.is_visible_in_tree() and strip.hovered == strip.Id.INTERFERENCE and strip.caption.visible, row[0] + ": hover shows caption")
		check(words.contains(p.body.binding_at(row[2]).display_name) and words.ends_with(row[3]), "%s: caption %s" % [row[0], words])
		if row[4] == &"transform": stage.miracle.transform_now(true)
		else: p.body.remove_binding(row[4])
		await process_frame
		if row[5]:
			words = strip.caption.text
			check(strip.caption.visible and words.contains(p.body.binding_at(row[5]).display_name) and words.ends_with(open_mouth), "%s: caption follows change %s" % [row[0], words])
		else: check(not icon.visible and not strip.caption.visible, row[0] + ": caption leaves with the gag")
		check(script_errors.count == 0, row[0] + ": no script error")
		script_errors.count = 0
	OS.remove_logger(script_errors)
	await point_at(Vector2.ZERO)
	await unload_fixture()

func check_fitting_voice() -> void:
	var stage = await speech_stage()
	var body = stage.player.body
	var v = stage.get_node("Overlay/Location").hero_voice
	var menu = stage.get_node("Overlay/Location/PauseMenu")
	var encounter = stage.get_node("PatrolEncounter")
	var gag: int = body.default_kind(&"mouth")
	var wear := func(slot, kind): body.equip_binding(slot, kind)
	var remove := func(slot, _kind): body.remove_binding(slot)
	# Hiding the trial drops queued lines in the same frame as the release.
	var trial = stage.get_node("Overlay/Location/StruggleTrial")
	var free := func(slot, _kind):
		trial.inspector._select(slot)
		trial.inspector.struggle.pressed.emit()
		check(trial.live and trial.shade.visible, "fitting trial opens")
		silence(v)
		body.remove_binding(slot)
		trial._close()
	var toggle := func(slot, kind):
		check(menu.open_menu(), "fitting menu opens")
		menu._console()
		for option in menu.switches:
			if option.get_meta(&"slot") == slot and option.get_meta(&"kind") == kind and not option.get_meta(&"dildo_gag"):
				option.button_pressed = not option.button_pressed
				break
		check(heard.is_empty() and not v.playing, "menu holds the fitting line")
		menu._resume()
	var restore := func(_slot, _kind):
		var saved: Dictionary[StringName, State.Binding] = {}
		for slot in [&"mouth", &"suit"]: saved[slot] = State.Binding.new(gag if slot == &"mouth" else SuitII)
		body.restore_missing(saved)
	var custody := func(_slot, _kind):
		encounter.Terms.active = {"repeat": 1, "suit": 2, "harness": 1}
		encounter.apply_custody()
		encounter.Terms.active = {}
	# An escort can arrive in the physics step between closing the menu and its deferred line.
	var arrive := func(_slot, _kind):
		check(menu.open_menu(), "fitting menu opens")
		menu._resume()
		stage.reset_after_custody()
	var suit := {&"suit": SuitII}
	var both := {&"mouth": gag, &"suit": SuitII}
	for row in [
		["wear gag", {}, false, wear, &"mouth", gag, &"gag_on"],
		["wear suit II", {}, false, wear, &"suit", SuitII, &"gag_on"],
		["wear suit II over gag", {&"mouth": gag}, false, wear, &"suit", SuitII, &"gag_on"],
		["wear suit I over gag", {&"mouth": gag}, false, wear, &"suit", SuitI, &""],
		["wear gag transformed", {}, true, wear, &"mouth", gag, &""],
		["wear suit II transformed", {}, true, wear, &"suit", SuitII, &""],
		["remove gag", {&"mouth": gag}, false, remove, &"mouth", gag, &"gag_off"],
		["remove suit II", suit, false, remove, &"suit", SuitII, &"gag_off"],
		["remove gag as trial closes", {&"mouth": gag}, false, free, &"mouth", gag, &"gag_off"],
		["menu wear gag", {}, false, toggle, &"mouth", gag, &"gag_on"],
		["menu wear suit II over gag", {&"mouth": gag}, false, toggle, &"suit", SuitII, &"gag_on"],
		["menu remove suit II over gag", both, false, toggle, &"suit", SuitII, &"gag_on"],
		["menu remove suit II", suit, false, toggle, &"suit", SuitII, &"gag_off"],
		["menu wear suit I over gag", {&"mouth": gag}, false, toggle, &"suit", SuitI, null],
		["menu wear gag transformed", {}, true, toggle, &"mouth", gag, null],
		["menu closes as custody ends transformation", {&"mouth": gag}, true, arrive, &"mouth", gag, null],
		["restore gag and suit II", {}, false, restore, &"suit", SuitII, &"gag_on"],
		["restore gag and suit II transformed", {}, true, restore, &"suit", SuitII, &""],
		["custody refits suit II", suit, false, custody, &"suit", SuitII, &"gag_on"],
	]:
		await dress(stage, row[1], row[2])
		silence(v)
		var worn: bool = body.is_worn(row[4])
		row[3].call(row[4], row[5])
		await process_frame
		await process_frame
		if row[3] == arrive: check(body.effective_gag() != null, row[0] + ": gag blocks speech again")
		else: check(row[3] == custody or body.is_worn(row[4]) != worn, row[0] + ": gear changed")
		var lines := heard.filter(func(cue): return cue in [&"gag_on", &"gag_off"])
		if row[6] and row[3] in [restore, custody]:
			# One call refits several pieces, and each later mouth line replaces the one before it.
			check(not lines.is_empty() and lines.back() == row[6], "%s: last mouth line %s" % [row[0], lines])
			check((body.effective_gag() != null) == (row[6] == &"gag_on"), row[0] + ": last line matches the mouth")
		else: check(lines == ([row[6]] if row[6] else []), "%s: mouth lines %s" % [row[0], lines])
		if row[6] == null: check(not v.playing, row[0] + ": stays quiet")
		else:
			var family: String = row[6] if row[6] else ("impact" if body.effective_gag() == null else "impact_muffled")
			check(v.playing and v.stream and v.stream.resource_path.contains("/reaction/%s/" % family), "%s: recording %s" % [row[0], family])
	await unload_fixture()

func check_exit_line() -> void:
	for row in [
		["exit free", {}, false, false],
		["exit gag", {&"mouth": State.Binding.Kind.BALL_GAG}, false, true],
		["exit suit II", {&"suit": SuitII}, false, true],
		["exit transformed gag", {&"mouth": State.Binding.Kind.BALL_GAG}, true, false],
	]:
		var stage = await speech_stage()
		var v = stage.get_node("Overlay/Location").hero_voice
		await dress(stage, row[1], row[2])
		silence(v)
		stage._finish_escape()
		stage._finish_escape()
		check(stage.report.visible and heard == [&"escaped"], row[0] + ": one exit line over paused report")
		check(stage.report.exit_line == ("唔……（出来了。）" if row[3] else Barks.MOMENTS[&"escaped"]), "%s: report line %s" % [row[0], stage.report.exit_line])
		check(v.playing and v.stream.resource_path.contains("/reaction/gag_" if row[3] else "/field/escaped/"), row[0] + ": recording matches report")
		paused = false
		await unload_fixture()

func score_hit(trial) -> void:
	var game = trial.round_state
	var side: int = game.active_side
	game.zones[side] = Vector2(0.0, 99.0)
	trial._set_input(side, &"key", true)
	trial._advance_round(3.0)
	trial._clear_inputs()

# Wear the piece down inside a live round, then free it with one scored hit.
func free_in_trial(stage, trial, slot: StringName, said: Array) -> void:
	var v = stage.get_node("Overlay/Location").hero_voice
	trial.inspector._select(slot)
	trial.inspector.struggle.pressed.emit()
	var game = trial.round_state
	check(trial.live and trial.shade.visible and game != null, "release trial opens")
	if game == null: return
	var item = trial.binding
	item.receive_escape_damage((item.durability if item.leaking else item.max_durability) - 0.5, State.Binding.Method.STRUGGLE, true)
	silence(v)
	said.clear()
	score_hit(trial)
	check(stage.player.body.binding_at(slot) != item and trial.shade.visible, "release hit frees the piece")

func check_release_voice() -> void:
	var stage = await speech_stage()
	var body = stage.player.body
	var v = stage.get_node("Overlay/Location").hero_voice
	var trial = stage.get_node("Overlay/Location/StruggleTrial")
	var said := []
	trial.voice.line_selected.connect(func(group, index, beat): said.append([group, index, beat]))
	var gag := State.Binding.Kind.BALL_GAG
	var rope: int = body.default_kind(&"ankle")
	# Last column: null when gag_off speaks alone, else whether the trial line is muffled.
	for row in [
		["release gag", {&"mouth": gag}, false, &"mouth", null],
		["release gag transformed", {&"mouth": gag}, true, &"mouth", null],
		["release suit II", {&"suit": SuitII}, false, &"suit", null],
		["release suit II over gag", {&"mouth": gag, &"suit": SuitII}, false, &"suit", true],
		["release suit II transformed", {&"suit": SuitII}, true, &"suit", null],
		["release ankle", {&"ankle": rope}, false, &"ankle", false],
		["release ankle gagged", {&"ankle": rope, &"mouth": gag}, false, &"ankle", true],
	]:
		await dress(stage, row[1], row[2])
		if row[2]: await check_hidden_trial(stage, trial, row[3], said, row[0])
		# A tight rope only pays for a whole round.
		if body.is_worn(&"ankle"): body.binding_at(&"ankle").set_fit(0.7)
		free_in_trial(stage, trial, row[3], said)
		if row[4] == null:
			check(said.is_empty() and heard == [&"gag_off"], "%s: only the mouth line %s %s" % [row[0], said, heard])
			var shown: Array = trial.voice.feed.lines
			check(not shown.is_empty() and shown[0].speech in Barks.EVENT_LINES[&"gag_off"], row[0] + ": caption shows mouth line")
			check(v.playing and v.stream.resource_path.contains("/reaction/gag_off/"), row[0] + ": recording matches caption")
		else:
			check(heard.is_empty(), "%s: no mouth line %s" % [row[0], heard])
			check_trial_beat(trial, v, said, row[4], row[0])
			check(said.size() == 1 and said[0][2] == trial.voice.Beat.FREED, "%s: line beat %s" % [row[0], said])
		trial._close()
	# A mouth line from a finished live round must not silence practice opened from the menu.
	await dress(stage, {&"mouth": gag}, false)
	free_in_trial(stage, trial, &"mouth", said)
	check(heard == [&"gag_off"], "practice after release: mouth line came first")
	trial._close()
	var menu = stage.get_node("Overlay/Location/PauseMenu")
	check(menu.open_menu(), "practice after release: menu opens")
	menu._console()
	menu.practice.pressed.emit()
	check(not trial.live and trial.round_state != null, "practice after release: practice opens")
	silence(v)
	said.clear()
	score_hit(trial)
	check_trial_beat(trial, v, said, false, "practice after release")
	check(said.size() == 1 and said[0][2] == trial.voice.Beat.PROGRESS, "practice after release: line beat %s" % [said])
	trial._close()
	menu._resume()
	await unload_fixture()

func run() -> void:
	var prefix := "user://field_voice_%d_" % OS.get_process_id()
	Progress.storage_path=prefix+"progress.cfg"
	Build.storage_path=prefix+"talents.cfg"
	var s=stage_with(3)
	await physics_frame
	var p=s.player
	var hud=s.get_node("Overlay/Location")
	var v=hud.hero_voice
	listen(hud)
	check_hop_voice(p,v)
	for cue in Barks.MOMENTS:
		for tier in [1,2]:
			var clip=load(v.ROOT+"field/%s/%d-01.wav"%[cue,tier])
			check(clip is AudioStreamWAV and clip.get_length()>0.35 and clip.get_length()<4.0,"recording "+str(cue))
	v.moment(&"hooked")
	check(v.first_pickup(&"rare_tape") and v.pending_line.is_valid(),"pickup waits for a previous line")
	v.stop()
	v._finish_line()
	check(heard==[&"hooked",&"rare_tape"],"deferred pickup still announces")
	v.pickup_lines.clear()
	var t=p.techniques
	quiet(v)
	t.ranged=false
	t.empowered=true
	t.punch_held=true
	t.advance(0.01,true)
	t.cancel_input()
	check(heard.is_empty() and generic==[&"punch"],"melee keeps original punch")
	quiet(v)
	p.casting=p.PERCEPTION
	p._finish_cast(Spell.Result.INTERRUPTED,Spell.Method.HANDS)
	check(heard.is_empty(),"interruption is not a failed cast")
	for i in 2:
		p.casting=p.PERCEPTION
		p._finish_cast(Spell.Result.FAILED,Spell.Method.HANDS)
		v.stop()
	check(heard==[&"spell_failed"] and v.next_failure_ms>Time.get_ticks_msec()+14000,"failure cooldown")
	var bag=p.inventory
	var slot=bag.Slot.LEFT_HAND
	var card=bag.remove_at(bag.Slot.MOUTH)
	for item in [Loot.access_card("监控室",s.card_rooms["监控室"]),card,Loot.recording(&"luck",3)]:
		quiet(v)
		var key := &"exit_pass" if item==card else (&"rare_tape" if item.recording_id else &"monitor_pass")
		check(bag.receive(item,slot,1,1),"receipt")
		p.action_reported.emit("拾取",&"take")
		check(heard==[key] and generic.is_empty() and v.playing,"exclusive pickup "+str(key))
		bag.remove_at(slot)
		quiet(v)
		bag.receive(item,slot,1,1)
		check(heard.is_empty(),"no repeat "+str(key))
		bag.remove_at(slot)
		await process_frame
	quiet(v)
	bag.receive(Loot.recording(&"home",1),slot,1,1)
	p.action_reported.emit("普通录像带",&"take")
	check(heard.is_empty() and generic==[&"take"],"ordinary pickup")
	bag.remove_at(slot)
	var gate=s.exit_gate
	p.global_position=gate.front.to_global(Vector2(0,12))
	p.marker.global_rotation=gate.front.global_rotation
	bag.receive(card,bag.Slot.MOUTH,p.held_height(bag.Slot.MOUTH),p.held_height(bag.Slot.MOUTH))
	quiet(v)
	for tick in 200: gate.advance(1.0/60,p)
	check(gate.opened and heard==[&"gate_open"] and generic.is_empty(),"exit scan")
	quiet(v)
	var data=State.capture(s)
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"save and load")
	await scene_changed
	await physics_frame
	s=current_scene
	p=s.player
	hud=s.get_node("Overlay/Location")
	v=hud.hero_voice
	listen(hud)
	check(v.pickup_lines.size()==3 and not v.first_pickup(&"rare_tape"),"pickup flags restored")
	check_hook(s,hud)
	quiet(v)
	var plate=next_plate(s.traps,s.traps.Kind.ALARM)
	p.global_position=Vector2(plate)*s.traps.GRID
	s.traps._physics_process(0.01)
	check(not heard.has(&"alarm_trap"),"alarm leads voice")
	await create_timer(0.32).timeout
	check(heard.has(&"alarm_trap"),"alarm voice")
	p.body.equip_binding(&"mouth")
	quiet(v)
	check(v.moment(&"hooked") and v.stream.resource_path.contains("/reaction/gag_"),"muffled reaction")
	p.body.remove_binding(&"mouth")
	await unload_fixture()
	await check_trial_speech()
	await check_wave_speech()
	await check_interference_icon()
	await check_fitting_voice()
	await check_exit_line()
	await check_release_voice()
	print("FIELD VOICE ",checks," checks ",errors," errors")
	quit(int(errors>0))
