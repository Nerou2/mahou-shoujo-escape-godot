extends "res://tools/touch_input.gd"

const Settings := preload("res://factory/display_options.gd")
const Arm := preload("res://factory/capture_arm.gd")
const State := preload("res://factory/run_state.gd")
const Slots := State.Slots
var stage
var p
var a: Arm
var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok:bool, label:String):
	checks+=1
	if not ok:
		failures+=1
		push_error("Arm: "+label)

func bind():
	stage=current_scene
	p=stage.player
	for unit in stage.get_node("PatrolEncounter").enemies:unit.set_physics_process(false)
	for arm in stage.capture_arms:
		if arm.room=="监控室":a=arm
	check(is_instance_valid(a),"monitoring room mount")

func place(offset:Vector2):
	p.global_position=a.global_position+offset
	p.force_update_transform()
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()

func tick(count:int):
	for i in count:await physics_frame

func reload_run(data:Dictionary):
	check(Slots._can_restore(data),"snapshot validation")
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"load slot")
	await scene_changed
	await physics_frame
	bind()

func check_touch_controls(ui):
	var original := root.canvas_transform
	var moved := original
	var area: Rect2 = ui.Field.rect(root.get_visible_rect().size)
	moved.origin += Vector2(area.get_center().x,area.end.y-120)-p.get_global_transform_with_canvas().origin
	root.canvas_transform=moved
	ui._layout()
	check(not ui.get_global_rect().intersects(ui.board.get_global_rect().grow(9)),"panel clear of board near bottom edge")
	check(ui.board.keys==PackedStringArray(["向左","向右"]),"touch directions")
	tap(ui.button)
	check(ui.game==null,"stop at bottom edge")
	if not ui.game:tap(ui.button)
	root.canvas_transform=original
	ui._layout()
	if not ui.game:return
	var center: Vector2 = ui.board.get_global_rect().get_center()
	var right: Vector2 = ui.board.global_position+ui.board.key_origin(1)
	var edge: Vector2 = ui.board.get_global_rect().end - Vector2(8,110)
	check(area.end.x-edge.x >= 80,"thumb room before portrait")
	finger(0,edge,true)
	drag(0,edge+Vector2(21,4))
	check(ui.sticks.held(1),"short swipe right near portrait")
	var across := Vector2(area.end.x+40,edge.y)
	drag(0,across)
	check(ui.sticks.held(1),"cross portrait without losing drag")
	finger(0,across,false)
	check(ui.sticks.contacts.is_empty(),"release over portrait")
	var gap := Vector2(center.x-10,right.y)
	finger(0,gap,true)
	drag(0,gap+Vector2(60,4))
	check(ui.sticks.held(1) and not ui.sticks.held(-1),"gap between keys is a swipe area")
	finger(0,gap,false,true)
	check(ui.sticks.contacts.is_empty(),"cancel in key gap")
	finger(0,center,true)
	drag(0,center+Vector2.LEFT*60)
	finger(1,right,true)
	await tick(2)
	check(ui.game.held[0] and ui.game.held[1],"drag and second finger")
	finger(1,right,false,true)
	await tick(2)
	check(ui.game.held[0] and not ui.game.held[1],"cancel only second finger")
	paused=true
	await process_frame
	finger(0,center,false)
	paused=false
	await tick(2)
	check(ui.sticks.contacts.is_empty() and not (true in ui.game.held),"pause clears touch")

func hold_side(side: int, down: bool, touch: bool, use_drag := false):
	if not touch:
		var action := "move_west" if side==0 else "move_east"
		if down:Input.action_press(action)
		else:Input.action_release(action)
		return
	var board := a.controls.board
	var at := board.get_global_rect().get_center() if use_drag else board.global_position+board.key_origin(side)
	finger(0,at,down)
	if down and use_drag:drag(0,at+Vector2(64 if side else -64,0))

func check_arm_shortcut():
	var ui = a.controls
	var event := InputEventKey.new()
	event.physical_keycode = ui.Keys.bindings[&"arm_struggle"]
	event.pressed = true
	p.qte_interrupt_left = 0.2
	root.push_input(event)
	check(not ui.game,"interrupt blocks shortcut")
	p.qte_interrupt_left = 0.0
	root.push_input(event)
	check(ui.game != null and ui.Keys.label(&"arm_struggle") in ui.button.text,"keyboard starts arm struggle and shows key")
	event.echo = true
	root.push_input(event)
	check(ui.game != null,"holding shortcut cannot toggle twice")
	event.echo = false
	event.pressed = false
	root.push_input(event)
	event.pressed = true
	root.push_input(event)
	check(not ui.game and not ui.board.visible,"second press stops arm struggle")
	event.pressed = false
	root.push_input(event)

func check_voice_priority():
	var ui := a.controls
	var meter := a.actor.pleasure
	var cutin = stage.get_node("Overlay/Location/ClimaxCutin")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.keycode = KEY_SPACE
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	var touch := InputEventScreenTouch.new()
	for press in [key,click,touch,pad]:
		check(ui.game and ui.board.is_visible_in_tree(),"start with a live struggle")
		p.stamina = p.stamina_limit
		meter.gain(meter.maximum)
		check(p.capture_arm==a and not ui.game and not ui.is_visible_in_tree(),"climax interrupts the struggle without releasing the grip")
		meter.advance((meter.voice_window.x+meter.voice_window.y)*0.5)
		check(meter.in_voice_window() and cutin.prompt.is_visible_in_tree(),"visible voice window while held")
		touch.position = cutin.prompt.get_global_rect().get_center()
		click.position = touch.position
		press.pressed = true
		root.push_input(press,true)
		press.pressed = false
		root.push_input(press,true)
		check(meter.voice==meter.Voice.QUIET and not ui.game,"voice input owns the press: "+press.get_class())
		meter.advance(0.5)
		check(not ui.visible and meter.voice==meter.Voice.QUIET,"no arm controls during the remaining lock")
		meter.advance(90.0)
		check(not cutin.visible and ui.button.is_visible_in_tree() and not ui.button.disabled,"grip controls return on recovery")
		key.pressed = true
		root.push_input(key,true)
		key.pressed = false
		root.push_input(key,true)
		check(ui.game and ui.board.visible,"space resumes struggle after recovery")

func run():
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	var dims := OS.get_cmdline_user_args()
	var touch := dims.size()==2
	if touch:
		root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_IGNORE
		root.content_scale_size=Vector2i(int(dims[0]),int(dims[1]))
		await process_frame
		check(root.get_visible_rect().size.is_equal_approx(Vector2(root.content_scale_size)),"viewport")
	Settings.foundry=true
	State.Alert.initial=0
	var scene=load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	seed(131)
	root.add_child(scene)
	current_scene=scene
	await physics_frame
	bind()
	print("mounts ",stage.capture_arms.size())
	if not a:quit(1);return
	var rooms=stage.capture_arms.map(func(arm):return arm.room)
	check("档案室" in rooms and "环廊" in rooms and "机体装配间" in rooms,"site types")
	for arm in stage.capture_arms:
		check(arm.room!="旧工具间","spawn safe")
		var recess=arm.position+arm.socket
		if arm.room=="环廊":
			check(stage.get_node("Floor").walls.any(func(w):return w.has_point(recess)),"socket inside corridor wall")
		else:
			var point:=PhysicsPointQueryParameters2D.new()
			point.position=recess
			point.collision_mask=1
			var contacts=arm.get_world_2d().direct_space_state.intersect_point(point)
			check(contacts.any(func(hit):return hit.collider is StaticBody2D),"socket inside fixture "+arm.room)
		for door in stage.alarm_gates:check(door.global_position.distance_to(arm.global_position)>32,"gate safe")
	for slot in p.body._worn.keys():p.body.remove_binding(slot)
	for row in [[39,0,10,80],[40,1,15,100],[89,1,15,100],[90,2,20,120],[0,0,10,80]]:
		a.encounter.alert.value=row[0]
		a._grade()
		check(a.tier==row[1] and a.hp==row[2] and a.reach==row[3],"threshold "+str(row[0]))
		var legacy:=a.snapshot()
		legacy.erase("max_hp")
		legacy.hp=[12.0,18.0,24.0][a.tier]
		check(Arm.valid_snapshots({a.position:legacy}),"legacy full health accepted")
		legacy.hp*=0.5
		a.restore(legacy)
		check(a.hp==row[2]*0.5,"legacy damage ratio preserved")
		legacy.hp*=2.0
		a.restore(legacy)
		legacy.hp+=0.1
		check(not Arm.valid_snapshots({a.position:legacy}),"legacy health capped by tier")
	var spot:=Vector2(53,0)
	place(spot)
	p.invisible_left=2.0
	await tick(5)
	check(a.phase==Arm.Phase.IDLE,"invisibility before lock")
	check(not a.visible and a.pivot_offset()==a.socket and not a.bolt_target(),"idle unit fully stowed")
	p.invisible_left=0
	await tick(8)
	var partial=a.deployment()
	check(a.visible and partial>0 and partial<1 and a.bolt_target(),"carriage deploys during lock")
	place(Vector2(87,0))
	await tick(1)
	check(a.phase==Arm.Phase.RETURN and a.deployment()<=partial+.001,"abort retracts without popping out")
	await tick(26)
	check(a.phase==Arm.Phase.COOL and not a.visible and not a.bolt_target(),"cooldown conceals the unit")
	a.left=0
	place(spot)
	p.invisible_left=2.0
	await tick(3)
	stage.perception.on_spell_cast(p.PERCEPTION,p.Spell.Result.SUCCESS,p.Spell.Method.HANDS)
	await tick(1)
	check(a.scanned and a.visible and a.bolt_target() and a.deployment()==0,"perception marks a closed socket")
	p.invisible_left=0
	await tick(2)
	check(a.phase==Arm.Phase.AIM,"locks")
	place(Vector2(87,0))
	await tick(32)
	check(a.phase==Arm.Phase.COOL and not p.capture_arm,"range escape")
	check(not a._clear(a.position+Vector2.DOWN*57),"cover")
	a.left=0
	place(spot)
	await tick(65)
	place(spot+Vector2.UP*23)
	await tick(65)
	check(a.phase==Arm.Phase.COOL,"sidestep after aim")
	a.left=0
	place(spot)
	await tick(98)
	check(p.capture_arm==a and a.controls.visible,"caught")
	check(a.visible and a.pivot_offset()==Vector2.ZERO,"clamping at original firing point")
	if not p.capture_arm:quit(1);return
	check(not p.can_request_posture(p.Posture.CROUCHING),"posture blocked")
	var anchor=p.global_position
	Input.action_press("move_north")
	await tick(8)
	Input.action_release("move_north")
	check(p.global_position==anchor,"travel blocked")
	p.invisible_left=1.0
	await tick(3)
	check(p.capture_arm==a,"no cloak release")
	p.invisible_left=0
	var before:float=p.stamina
	if not touch: check_arm_shortcut()
	tap(a.controls.button)
	await tick(2)
	if a.controls.game:await check_touch_controls(a.controls)
	var g=a.controls.game
	check(g!=null,"touch to start")
	if not g:quit(1);return
	check(is_equal_approx(g.hold_factor,0.8*p.attribute_time_factor(p.current_strength)),"shortened target hold time")
	State.Terms.install({"shock_detection":1})
	p.body.equip_binding(&"neck",State.Binding.Kind.SHOCK_COLLAR)
	var collar = p.shock_collar()
	collar.switch_mode(State.Binding.Motor.Mode.LOW)
	collar.activity=2.95
	collar.remaining=20.0
	var side:int=g.active_side
	hold_side(side,true,touch,true)
	# A low-strength round can take over three more seconds before the first zone.
	await tick(10)
	check(collar.charge==345.0 and collar.activity<0.25,"live grip struggle triggers the shared three-second clock")
	p.body.remove_binding(&"neck")
	State.Terms.install()
	for i in 270:
		await physics_frame
		if a.hp<10:break
	hold_side(side,false,touch,true)
	print("first zone ",a.hp," strength ",g.strength," stamina ",p.stamina)
	check(a.hp<10 and p.stamina<before,"score pays stamina and hits")
	var hp:=a.hp
	var remaining:=a.left
	paused=true
	for i in 5:await process_frame
	check(a.left==remaining,"pause freezes timer")
	var saved=State.capture(stage)
	var bad=saved.duplicate(true)
	bad.world.arms[a.position].hp=10.1
	check(not Slots._can_restore(bad),"reject excess health in current snapshot")
	bad.world.arms[a.position].max_hp=12.0
	check(not Slots._can_restore(bad),"reject wrong tier maximum")
	bad=saved.duplicate(true)
	bad.world.arms[a.position].pull.round.erase("zones")
	check(not Slots._can_restore(bad),"reject incomplete round")
	bad=saved.duplicate(true)
	bad.world.arms[a.position].tier=Arm.HP.size()
	check(not Slots._can_restore(bad),"reject invalid grade")
	bad=saved.duplicate(true)
	bad.world.arms[Vector2.ZERO]=bad.world.arms[a.position]
	check(not Slots._can_restore(bad),"reject duplicate capture")
	paused=false
	await reload_run(saved)
	check(a.phase==Arm.Phase.HOLD and a.hp==hp and p.capture_arm==a,"resume grip")
	check(a.controls.game!=null and a.controls.game.scored_steps()==1,"resume round")
	check(a.controls.game and not (true in a.controls.game.held),"resume without stale input")
	var held_side := -1
	for i in 960:
		if not a.controls.game:break
		var side_now=a.controls.game.active_side
		if side_now!=held_side:
			if held_side!=-1:hold_side(held_side,false,touch)
			hold_side(side_now,true,touch)
			held_side=side_now
		await physics_frame
	if held_side!=-1:hold_side(held_side,false,touch)
	check(a.hp==0 and not p.capture_arm and not a.controls.visible,"struggle alone destroys and releases")
	await reload_run(saved)
	check_voice_priority()
	await reload_run(saved)
	if a.controls.game:a.controls.button.pressed.emit()
	p.mana=80
	p.marker.rotation=PI/2
	p.invisible_left=5.0
	p.visibility_spell_changed.emit(true)
	a.take_hit(0.0)
	check(p.invisible_left==5.0,"zero arm damage keeps cloak")
	check(p.cast_spell(p.BOLT)==p.Spell.Result.STARTED,"cast while held")
	await tick(65)
	check(is_equal_approx(a.hp,hp-p.BOLT.damage) and p.mana<80,"auto-lock backwards shot")
	check(p.invisible_left==0 and p.invisible_cooldown>0,"damaging the arm reveals the attacker")
	var total=p.body.restraint_total()
	a.left=.01
	await tick(2)
	check(p.body.restraint_total()>total and a.left>7,"equip once")
	var kept:=a.hp
	check(stage._teleport_randomly(),"teleport")
	check(p.capture_arm==null and a.hp==kept and not a.controls.visible,"teleport keeps damage")
	stage._burst(a.position)
	check(a.phase==Arm.Phase.BROKEN and a.hp==0,"burst destruction")
	stage.reset_after_custody()
	check(a.hp==0,"custody keeps wreck")
	await reload_run(State.capture(stage))
	check(a.phase==Arm.Phase.BROKEN and a.hp==0,"wreck saved")
	Settings.foundry=false
	var snapshot=State.capture(stage)
	check(Slots.load_run(self,snapshot),"switch to original")
	await scene_changed
	await physics_frame
	check(current_scene.capture_arms.is_empty(),"classic unaffected")
	Settings.foundry=true
	await reload_run(State.capture(current_scene))
	check(a.phase==Arm.Phase.BROKEN,"wreck survives scene style change")
	unload_current_scene()
	await process_frame
	OS.delay_msec(150)
	await process_frame
	print("ARMS ",checks," checks ",failures," failures")
	quit(int(failures>0))
