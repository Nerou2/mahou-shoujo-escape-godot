extends SceneTree

const Settings := preload("res://factory/display_options.gd")
const Skills := preload("res://player/skills.gd")
const Loot := preload("res://factory_loot.gd")
const Strip := preload("res://factory/status_strip.gd")
var errors := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func click(stage, at: Vector2):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = stage.get_canvas_transform()*at
	stage._unhandled_input(event)

func run():
	Settings.foundry = true
	seed(131)
	var stage=load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var p=stage.get_node("Player")
	var spell=p.Talents.DECOY
	p.build.points.z=5
	p.build.loadout.clear()
	p.build.equip(spell,true)
	root.add_child(stage)
	current_scene=stage
	await physics_frame
	var e=stage.get_node("PatrolEncounter")
	var hud=stage.get_node("Overlay/Location/MagicHUD")
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.mana=100
	check(Skills.group(&"projection")==1 and Skills.COST[&"projection"]==2,"uncommon skill")
	check(Loot.recording(&"projection",1).inspect_model!=null,"tape model")
	check(Strip.skill_bits[&"projection"]!=0 and Strip.status_icon(Strip.first_skill+Strip.skill_ids.find(&"projection")).get_width()>0,"buff icon")
	e._place_decoy()
	check(e.decoy_left==90 and e.decoy.global_position==p.global_position,"base")
	p.build.skills[&"projection"]=1
	e._place_decoy()
	check(e.decoy_left==120 and not e.select_decoy(p.global_position),"duration only")
	e._dismiss_decoy()
	p.build.skills[&"projection"]=2
	var origin=p.global_position
	var axis=Vector2.RIGHT
	for i in 8:
		axis=Vector2.from_angle(i*PI/4)
		if e.decoy_allowed(origin+axis*52): break
	var here=origin+axis*50
	check(e.decoy_allowed(here),"clear spot")
	check(p.cast_spell(spell,&"",null,&"",origin+axis*61)==p.Spell.Result.NO_TARGET and p.mana==100,"outside range")
	hud._optional_cast(spell)
	check(stage.aimed_spell==spell,"targeting")
	click(stage,here)
	check(p.casting==spell and p.mana==60,"aimed cast")
	p._advance_cast(20)
	check(e.decoy and e.decoy.global_position.is_equal_approx(here) and e.decoy_left==120,"placement")
	if not e.decoy: quit(1); return
	check(not e.select_decoy(here),"rank two stationary")
	p.build.skills[&"projection"]=3
	click(stage,here)
	check(p.steering_decoy and e.decoy.selected,"world click selects")
	p.set_touch_axis(-axis,false)
	p.advance_condition(.1,true)
	e._advance_decoy(.1)
	check(p.global_position==origin and absf(e.decoy.global_position.distance_to(here)-p.base_move_speed()*.1)<.001,"stick only moves copy")
	p.set_touch_axis(Vector2.ZERO,false)
	if not OS.get_cmdline_user_args().is_empty():
		await create_timer(.52).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("projection.png"))
	click(stage,e.decoy.global_position)
	check(not p.steering_decoy,"click again exits")
	click(stage,e.decoy.global_position)
	click(stage,p.global_position)
	check(not p.steering_decoy,"body click exits")
	e._place_decoy(origin+axis*121)
	check(e.select_decoy(e.decoy.global_position) and not p.steering_decoy,"out of control range")
	e._place_decoy(origin)
	click(stage,origin)
	Input.action_press("move_east")
	e._advance_decoy(.1)
	Input.action_release("move_east")
	check(e.decoy.global_position.x>origin.x and p.global_position==origin,"keys steer overlapping copy")
	e._dismiss_decoy()
	var traps=stage.traps
	var key=Vector2i((here/traps.GRID).round())
	traps.plates[key]=-1
	traps.spent.erase(key)
	e._place_decoy(Vector2(key)*traps.GRID)
	e.select_decoy(e.decoy.global_position)
	Input.action_press("move_east")
	e._advance_decoy(.016)
	p.advance_condition(.016,true)
	check(p.global_position==origin,"held input stays off caster when copy disappears")
	Input.action_release("move_east")
	p.advance_condition(.016,true)
	check(not e.decoy and not p.steering_decoy and traps.spent.has(key) and p.body.restraint_total()==0,"plate consumed by projection")
	var wire=stage.lines.devices.filter(func(d):return d.kind==0).front()
	e._place_decoy(wire.strip.get_center())
	e._advance_decoy(.016)
	check(wire.spent and not e.decoy and p.body.restraint_total()==0,"wire")
	var beam=stage.lines.devices.filter(func(d):return d.kind>0).front()
	beam.clock=0
	var before=e.alert.value
	e._place_decoy(beam.strip.get_center())
	e._advance_decoy(.016)
	check(beam.cooldown>0 and e.alert.value>before and not e.decoy,"infrared alarm")
	# Let the mixer start the alarm before tearing down its player.
	await process_frame
	await process_frame
	unload_current_scene()
	await create_timer(.25).timeout
	print("PROJECTION ",checks," checks ",errors," errors")
	quit(int(errors>0))
