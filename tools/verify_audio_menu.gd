extends "res://tools/verify_touch.gd"

const Mix := preload("res://factory/audio_mix.gd")
const Options := Mix.Options
const Device := preload("res://factory/input_device.gd")

func wheel(track: HSlider, fine: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP
	e.position = track.get_global_rect().get_center()
	e.global_position = e.position
	e.shift_pressed = fine
	for down in [true,false]:
		e.pressed = down
		root.push_input(e.duplicate(),true)

func stroke(code: Key, ctrl := false) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event,true)

func run() -> void:
	var file := "user://test_volume_%d.cfg" % OS.get_process_id()
	Options.settings_path = file
	check(Engine.max_fps == 60,"video: default frame cap")
	var bad := ConfigFile.new()
	bad.set_value("window","max_fps",-1)
	check(bad.save(file)==OK,"video: invalid cap fixture")
	Options.settings_path = file
	check(Engine.max_fps == 60,"video: invalid saved cap falls back to 60")
	check(Options.store_option("map","pixel_actor",false), "seed unrelated setting")
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await process_frame
	var title := current_scene
	tap(current_scene.get_node("Menu/More"))
	await process_frame
	var entry := title.get_node("Menu/Audio") as Button
	check(not entry.get_global_rect().intersects(title.get_node("Menu/Catalog").get_global_rect()), "audio entry clear of catalog")
	tap(entry)
	await process_frame
	var menu = title.get_node("AudioMenu")
	var count := AudioServer.bus_count
	for key in Mix.CHANNELS:
		var index := AudioServer.get_bus_index(key)
		check(index >= 0 and not AudioServer.is_bus_mute(index), "default unmuted "+key)
		check(is_zero_approx(AudioServer.get_bus_volume_db(index)), "default gain "+key)
		if index > 0: check(AudioServer.get_bus_send(index)==&"Master","send "+key)
	var motor := AudioServer.get_bus_index(&"Motor")
	var voice := AudioServer.get_bus_index(&"Voice")
	var track: HSlider = menu.sliders[&"Motor"]
	tap(track)
	check(absf(track.value - 50) <= 1, "adjust from touch")
	tap(menu.readouts[&"Motor"])
	check(track.value == 100 and menu.reset_button.disabled, "audio: individual reset clears only override")
	track.value = 25
	wheel(track,false)
	check(track.value == 30, "audio: wheel increments by five once")
	wheel(track,true)
	check(track.value == 31, "audio: shift wheel adjusts one point")
	stroke(KEY_UP)
	check(menu.sliders[&"Voice"].has_focus(),"audio: previous channel")
	stroke(KEY_DOWN)
	check(track.has_focus(),"audio: next channel")
	stroke(KEY_SPACE)
	check(menu.preview.playing and menu.preview.bus==&"Motor","audio: keyboard audition")
	stroke(KEY_M)
	check(not menu.preview.playing and AudioServer.is_bus_mute(motor),"audio: mute cuts preview")
	tap(menu.compare)
	check(track.value==100 and not AudioServer.is_bus_mute(motor),"audio: opening mix")
	tap(menu.compare)
	check(track.value==31 and AudioServer.is_bus_mute(motor),"audio: revised mix with mute")
	track.grab_focus()
	stroke(KEY_M)
	stroke(KEY_TAB,true)
	check(menu.keyboard.visible and not menu.compare.visible,"audio: ctrl tab opens keyboard")
	stroke(KEY_TAB,true)
	check(menu.video_page.visible and menu.qualities[Options.scene_quality].has_focus(),"settings: ctrl tab focuses active quality")
	await process_frame
	await process_frame
	var ticks := Engine.physics_ticks_per_second
	check(menu.frame_choices[0].button_pressed, "video: 60 selected on first open")
	for i in [1,2,3,4,0,2]:
		var choice: Button = menu.frame_choices[i]
		tap(choice)
		var expected: int = [60,90,120,144,0][i]
		check(Engine.max_fps == expected and Engine.physics_ticks_per_second == ticks, "video: render cap only %d" % expected)
		check(choice.button_pressed and menu.frame_choices.filter(func(b): return b.button_pressed).size()==1, "video: one cap selected")
		check(not choice.get_global_rect().intersects(menu.scale_choices[i].get_global_rect()),"video: frame and scale rows separated")
	stroke(KEY_TAB,true)
	check(track.has_focus() and menu.audio_page.visible,"audio: restores channel focus")
	stroke(KEY_HOME)
	check(track.value==0,"audio: home silences track")
	tap(menu.mutes[&"Motor"])
	check(track.value == 31 and not AudioServer.is_bus_mute(motor), "audio: restore previous nonzero level")
	var start := track.get_global_rect().get_center()
	finger(0,start,true)
	drag(0,start-Vector2(190,0))
	finger(0,start-Vector2(190,0),false)
	check(track.value == 0, "audio: drag reaches zero")
	tap(menu.mutes[&"Motor"])
	check(track.value == 31, "audio: drag restores level from before gesture")
	tap(menu.mutes[&"Motor"])
	check(AudioServer.is_bus_mute(motor) and not AudioServer.is_bus_mute(voice), "mute only motor")
	var speaker := AudioServer.get_bus_index(&"Speaker")
	menu.sliders[&"Speaker"].value = 38
	check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(speaker)),.38),"speaker slider gain")
	tap(menu.mutes[&"Speaker"])
	check(AudioServer.is_bus_mute(speaker) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Effects")),"independent speaker mute")
	tap(menu.mutes[&"Speaker"])
	menu.sliders[&"Voice"].value = 67
	check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(voice)),0.67), "live level")
	Device.navigate_back(root)
	await process_frame
	await process_frame
	check(title.get_node("Menu").visible and not title.has_node("AudioMenu"),"title back")
	var cfg := ConfigFile.new()
	check(cfg.load(file)==OK and not cfg.get_value("map","pixel_actor",true), "preserve map setting")
	check(cfg.get_value("audio","levels",{}).get("Motor")==[31,true], "flush on close")
	Options.settings_path = file+".other"
	check(Engine.max_fps == 60, "video: clean profile")
	Mix.route(&"Master")
	check(not AudioServer.is_bus_mute(motor),"independent defaults")
	Options.settings_path = file
	check(Engine.max_fps == 120, "video: restore cap from disk")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	for channel in current_scene.player.motor_channels.values():
		check(channel.bus == &"Motor","motor routing")
	check(hud.hero_voice.bus == &"Voice" and hud.ui_sounds.bus == &"Interface","voice and UI routing")
	for player in current_scene.find_children("*","AudioStreamPlayer",true,false):
		check(player.bus != &"Master","unrouted "+str(player.get_path()))
	check(AudioServer.bus_count==count and AudioServer.is_bus_mute(motor), "reload mute, reuse buses")
	var pause = hud.get_node("PauseMenu")
	check(pause.open_menu(),"pause")
	await process_frame
	await process_frame
	tap(pause.home.get_node("Audio"))
	await process_frame
	menu = pause.get_node("AudioMenu")
	check(menu.sliders[&"Speaker"].value == 38,"speaker level persists")
	tap(menu.video_tab)
	await process_frame
	await process_frame
	check(menu.frame_choices[2].button_pressed,"video: paused menu reflects title choice")
	tap(menu.frame_choices[4])
	Options.settings_path = file
	check(paused and Engine.max_fps == 0,"video: unlimited persists without unpausing")
	tap(menu.sound_tab)
	await process_frame
	await process_frame
	tap(menu.mutes[&"Motor"])
	check(not AudioServer.is_bus_mute(motor) and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(motor)),0.31),"restore motor volume")
	for key in menu.tests:
		tap(menu.tests[key])
		check(menu.preview.playing and menu.preview.bus == key and not menu.preview.stream_paused, "preview in pause "+key)
	tap(menu.tests[&"Interface"])
	check(not menu.preview.playing and not menu.is_processing(), "audio: repeat tap stops preview and drawing")
	tap(menu.tests[&"Voice"])
	menu.sliders[&"Master"].value = 0
	check(not menu.preview.playing and menu.tests[&"Voice"].text == "试听", "audio: master mute ends preview")
	check(AudioServer.is_bus_mute(0) and menu.tests[&"Voice"].disabled,"global mute at zero")
	var patrol = current_scene.get_node("PatrolEncounter")
	var before: float = patrol._inspection_left
	var actor = current_scene.player
	actor.noise_made.emit(actor.NoiseCue.FALL,actor.global_position)
	var wave = patrol.get_child(-1)
	check(wave.get_child(0).bus == &"Effects","dynamic sound routing")
	check(is_equal_approx(before - patrol._inspection_left,20.0),"muted noise advances inspection")
	var snapshot := Mix.levels.duplicate(true)
	tap(menu.reset_button)
	check(menu.reset_button.text == "撤销" and not AudioServer.is_bus_mute(0), "audio: offer undo")
	tap(menu.reset_button)
	check(snapshot == Mix.levels and AudioServer.is_bus_mute(0), "audio: undo restores mix and silence")
	tap(menu.mutes[&"Master"])
	check(menu.sliders[&"Master"].value == 100,"audio: undo retains last audible level")
	menu._reset()
	menu.sliders[&"Voice"].value = 42
	check(menu.reset_button.text == "重置", "audio: new edit invalidates snapshot")
	menu._reset()
	for key in Mix.CHANNELS:
		check(Mix.levels[key]==[100,false], "restore defaults "+key)
	for down in [true,false]:
		var back := InputEventMouseButton.new()
		back.button_index = MOUSE_BUTTON_RIGHT
		back.pressed = down
		root.push_input(back,true)
	await process_frame
	await process_frame
	check(paused and pause.panel.visible and not pause.has_node("AudioMenu"),"back stays paused")
	pause._resume()
	unload_current_scene()
	await create_timer(0.6).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("AUDIO ",checks," checks ",errors," errors")
	quit(int(errors>0))
