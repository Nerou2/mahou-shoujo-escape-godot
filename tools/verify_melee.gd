extends SceneTree

const Patrol := preload("res://factory/patrol.gd")
const Slots := preload("res://factory/save_slots.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error("Melee/map: " + message)
		failures += 1

func _capture(label: String) -> void:
	if OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(1000, roundi(1000.0 * image.get_height() / image.get_width()))
	check(image.save_png(OS.get_cmdline_user_args()[0].path_join(label + ".png")) == OK, "capture " + label)

func _action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	root.push_input(event)

func _target(stage, at: Vector2) -> Patrol:
	var unit := Patrol.new()
	# This target must survive all contact boundary probes.
	unit.max_health = 200
	unit.flight_height = Patrol.Item.Height.MEDIUM
	unit.position = at
	stage.get_node("Patrols").add_child(unit)
	unit.set_physics_process(false)
	return unit

func _seated_kick(s, target: Patrol, points: Array, grade: int) -> void:
	var p = s.player
	var tech = p.techniques
	for point in points: p.body.equip_binding(point)
	check(p.body.trait_of("leg_bound")==grade, "seated kick fixture %s" % str(points))
	var damage := 1 if grade > 0 else 0
	var panel = s.get_node("Overlay/Location").console
	panel.preview.source = panel.moves.kick
	panel.moves.describe_move(panel.preview)
	check(panel.preview.effect.text.contains("1 点伤害" if damage else "不造成伤害"), "seated kick preview %s" % str(points))
	panel.preview.dismiss()
	var before := target.health
	target.down_left = 0.0
	tech.kick_requested = true
	tech.advance(tech.kick_left,true)
	check(target.health==before-damage and target.down_left==2.5, "seated kick damage and stun %s" % str(points))
	check(p.posture==(p.Posture.SUPINE if grade==3 else p.Posture.SITTING), "only full binding tips the kicker over %s" % str(points))
	for point in points: p.body.take_off(point)

func _crawl(s, vent) -> void:
	s.player.perform_motion(-vent.normal * 1.0)
	s._advance_duct()

func _check_ducts(s, vent) -> void:
	var p = s.player
	var other = vent.other
	check(not other.opened, "kicks alone do not remove exit grille")
	p.apply_fitted_posture(p.Posture.SUPINE, p.position)
	p.global_position = vent.landing(p)
	var blocker := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var wall := RectangleShape2D.new()
	wall.size = Vector2(48,48)
	shape.shape = wall
	blocker.add_child(shape)
	blocker.position = other.position
	s.add_child(blocker)
	await physics_frame
	_crawl(s,vent)
	check(s.landmarks.routes.is_empty(),"blocked duct reveals no connection")
	check(s._blocked_duct==vent and not other.opened,"blocked exit keeps grille")
	blocker.free()
	await physics_frame
	_crawl(s,vent)
	check(s._duct_arrival==other and other.opened and vent.opened,"crossing opens both ends")
	check(s.landmarks.routes.size()==1 and s.landmarks.sites.has(vent) and s.landmarks.sites.has(other),"crossing reveals both grilles and route")
	check(not s.ducts.front().opened,"unrelated vent stays closed")
	p.set_touch_axis(-other.normal,false)
	_crawl(s,other)
	check(s._duct_arrival==other,"held direction cannot bounce back through exit")
	p.set_touch_axis(Vector2.ZERO,false)
	s._advance_duct()
	_crawl(s,other)
	check(s._duct_arrival==vent and vent.touching(p),"return through exit without kicking")
	var first = s.ducts.front()
	for i in first.REQUIRED_KICKS:
		first.kick(first.position,-first.normal)
	p.marker.global_rotation = Vector2.UP.angle_to(-first.normal)
	p.global_position = first.landing(p)
	_crawl(s,first)
	check(first.other.opened and s._duct_arrival==first.other,"fixed duct also opens on traversal")
	_crawl(s,first.other)
	check(s._duct_arrival==first,"return through fixed duct without kicking")
	check(s.landmarks.routes.size()==2,"round trips keep one route per pair")
	s.open_map()
	var map = s.overview
	s.landmarks.toggle_tracking(first)
	check(map._opposite.visible and map._focused_route()==0,"known route has a switch")
	map._hover(vent)
	check(map._focused_route()!=0 and s.landmarks.tracked==first,"preview preserves target")
	map._hover(null)
	for expected in [first.other, first]:
		var at = map._opposite.get_global_rect().get_center()
		for down in [true,false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = at
			click.global_position = at
			click.pressed = down
			root.push_input(click,true)
		await process_frame
		check(map.visible and paused and s.landmarks.tracked==expected and map._zoom==1,"switch between connected vents")
	s.landmarks.toggle_tracking(first)
	check(not map._opposite.visible and map._focused_route()==-1,"clear removes route controls")
	map.dismissed.emit()
	var routes = s.landmarks.routes.duplicate()
	var data = s.RunState.capture(s)
	if not Slots.load_run(self,data):
		check(false,"reload open ducts")
		return
	await scene_changed
	await process_frame
	s = current_scene
	check(not has_meta(&"load_error") and s._tool_duct[0].opened and s._tool_duct[1].opened and s.ducts[0].opened and s.ducts[1].opened,"both pairs persist on load")
	check(not s.ducts.any(func(v):return v.is_processing()),"loaded grilles skip impacts")
	s.reset_after_custody()
	check(s.landmarks.route_by_vent.size()==4 and s.landmarks.route_by_vent[s.ducts.front()]==0,"loaded route lookup")
	check(s.landmarks.routes==routes,"survey routes persist through load and custody")
	check(s.ducts.all(func(v):return v.hits==0),"custody restores all grilles")

func run() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await process_frame
	var s = current_scene
	var p = s.player
	var tech = p.techniques
	var post = s.get_node("PracticePost")
	var origin: Vector2 = p.global_position
	var roster = s.get_node("PatrolEncounter")
	check(s.debug_factory and post.is_in_group(&"melee_targets") and post.get_parent()==s and not roster.enemies.has(post), "post is not a patrol")
	# The debug loadout can trigger Iron on the first physics tick.
	check(s.get_node("Patrols").get_children().all(func(unit):return unit==roster.iron_unit),"no scheduled patrols in debug")
	p.marker.rotation = PI
	await _capture("start")
	p.invisible_left = 5.0
	p.visibility_spell_changed.emit(true)
	_action(&"punch",true)
	await physics_frame
	await physics_frame
	_action(&"punch",false)
	check(post.hits==1 and post.total_damage>=tech.PUNCH_DAMAGE,"input punches post from spawn")
	check(p.invisible_left==0 and p.invisible_cooldown>0, "damaging the practice post breaks cloak")
	check(Vector2.UP.rotated(tech.swing_angle).is_equal_approx(origin.direction_to(post.position)), "aim follows hit")
	check(is_equal_approx(p.marker.rotation,PI), "punch preserves heading")
	await _capture("hit")
	_action(&"kick",true)
	_action(&"kick",false)
	await physics_frame
	await physics_frame
	check(post.hits==1 and is_equal_approx(tech.swing_angle,p.marker.global_rotation),"kick ignores the post behind the player")
	p.marker.rotation = Vector2.UP.angle_to(origin.direction_to(post.position))
	tech.kick_requested = true
	tech.advance(2.0,true)
	check(post.hits==2 and post.total_damage>=tech.PUNCH_DAMAGE+tech.KICK_DAMAGE,"kick hits post")
	for posture in [p.Posture.STANDING,p.Posture.SITTING,p.Posture.SUPINE]:
		p.apply_fitted_posture(posture, origin)
		s.open_map()
		check(paused and s.overview.visible and s.overview.posture==posture,"map posture")
		var point: Vector2 = s.overview._geometry.transform * s.overview.player_point
		check(Rect2(Vector2.ZERO,s.overview.size).grow(-40).has_point(point),"marker inside map")
		await _capture("map"+str(posture))
		s.overview.dismissed.emit()
		check(not paused, "map closes")
	p.apply_fitted_posture(p.Posture.STANDING,origin)
	post.free()
	p.marker.rotation = 0.0
	var left := _target(s,origin + Vector2.LEFT*19)
	var up := _target(s,origin + Vector2.UP*25)
	await physics_frame
	var start_hp := left.health
	tech.punch_held = true
	tech.advance(2.0,true)
	check(left.health<start_hp and up.health==start_hp,"nearest in reach, one enemy only")
	var after: int = left.health
	left.flight_height = Patrol.Item.Height.HIGH
	tech.advance(1.0,true)
	check(left.health==after and up.health<start_hp,"held punch reacquires, skips high drone")
	tech.punch_held = false
	left.flight_height = Patrol.Item.Height.MEDIUM
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(1,12)
	shape.shape = rect
	wall.add_child(shape)
	wall.position = origin+Vector2.LEFT*9
	s.add_child(wall)
	await physics_frame
	var before: int = up.health
	tech.kick_requested = true
	tech.advance(2.0,true)
	check(left.health==after and up.health<before and up.down_left==1.0,"wall blocks nearer hit; standing kick stuns for one second")
	p.apply_fitted_posture(p.Posture.SITTING,origin)
	up.position = origin + Vector2.UP * 13
	var base_strength: int = p.build.points.x
	p.strength = 8
	p.stamina = p.stamina_limit
	p.invisible_cooldown = 0.0
	p.invisible_left = 5.0
	p.visibility_spell_changed.emit(true)
	_seated_kick(s,up,[],0)
	_seated_kick(s,up,[&"sole"],0)
	check(p.invisible_left==5.0 and p.invisible_cooldown==0, "stun-only seated kicks keep cloak")
	_seated_kick(s,up,[&"mid_thigh"],1)
	check(p.invisible_left==0 and p.invisible_cooldown>0, "one point of seated kick damage breaks cloak")
	_seated_kick(s,up,[&"mid_calf"],2)
	_seated_kick(s,up,[&"mid_thigh",&"mid_calf",&"sole"],3)
	p.strength = base_strength
	tech.advance(tech.kick_left,true)
	p.apply_fitted_posture(p.Posture.STANDING,origin)
	up.position = origin + Vector2.UP * 25
	wall.free()
	p.marker.rotation = PI/2
	before = up.health
	tech.kick_requested = true
	tech.advance(3.0,true)
	check(left.health==after and up.health<before,"kick includes side boundary and skips closer rear target")
	p.marker.rotation = 0.0
	up.take_hit(up.health,false)
	check(up._flash_left == Patrol.SHUTDOWN_FLASH and up.health == 0, "shutdown sparks on final hit")
	left.position = origin + Vector2.RIGHT*(tech.PUNCH_REACH+left.hull_radius+0.1)
	tech.punch_held = true
	tech.advance(2.0,true)
	check(left.health==after and is_equal_approx(tech.swing_angle,p.marker.global_rotation),"no aim outside reach or at disabled enemy")
	left.position.x -= 0.1
	tech.advance(1.0,true)
	check(left.health<after,"inclusive rim distance")
	p.body.equip_binding(&"mid_upper_arm")
	check(p.body.trait_of("arm_bound")==1 and tech.allowed(tech.Move.PUNCH),"restricted punch fixture")
	var rim: float = p.Footprint.RADIUS + p.HAND_EXTENSION[1] + left.hull_radius
	after = left.health
	left.position = origin + Vector2.UP*19
	tech.advance(1.0,true)
	check(left.health==after,"restricted punch excludes forward blind sector")
	left.position = origin + Vector2.RIGHT*(rim+0.1)
	tech.advance(1.0,true)
	check(left.health==after,"restricted punch checks contact extension")
	left.position = origin + Vector2.RIGHT*rim
	tech.advance(1.0,true)
	check(left.health<after,"restricted punch contacts near rim")
	after = left.health
	left.position = origin + Vector2.UP.rotated(PI/4)*20
	tech.advance(1.0,true)
	check(left.health<after,"restricted punch includes angular boundary")
	tech.punch_held = false
	p.body.take_off(&"mid_upper_arm")
	left.free()
	up.free()
	p.stamina = p.stamina_limit
	var vent = s._tool_duct.front()
	p.global_position = vent.global_position + vent.normal*14
	p.marker.global_rotation = Vector2.UP.angle_to(-vent.normal)
	for i in 3:
		tech.kick_requested = true
		tech.advance(2.0,true)
	check(vent.opened,"untargeted kicks still open vent")
	check(vent.is_processing() and vent._impact_left == vent.IMPACT, "grille impact starts on last kick")
	vent._process(vent.IMPACT)
	check(not vent.is_processing() and not vent.kick(vent.position,-vent.normal), "spent grille stays quiet")
	await _check_ducts(s,vent)
	change_scene_to_file(ProjectSettings.get_setting("application/run/play_scene"))
	await scene_changed
	await process_frame
	s = current_scene
	check(not s.has_node("PracticePost"),"normal stage excludes post")
	s.open_map()
	check(paused and not s.overview.reveal_all,"normal map retains fog")
	await _capture("normal")
	s.overview.dismissed.emit()
	print("MELEE_MAP ",checks," checks ",failures," failures")
	quit(int(failures>0))
