extends SceneTree

const Art := preload("res://pixel_top/residence/interior.gd")
const Actor := preload("res://player/player.gd")
const Catalog := preload("res://items/catalog.gd")
var failures := 0
var checks := 0

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("Residence: " + message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var enter := current_scene.get_node("Menu/Actions/Start") as Button
	check(enter.text == "开始游戏" and not current_scene.has_node("Menu/Residence"),"single home entry")
	check(enter.is_visible_in_tree(),"menu entry")
	enter.pressed.emit()
	await scene_changed
	await physics_frame
	await physics_frame
	var home = current_scene
	var p: Actor = home.player
	var knife = home.desk.item
	check(knife.reusable and knife.wear_label() == "∞" and not Catalog.make(&"knife").reusable,"isolated knife")
	check(home.target() == null,"spawn clear")
	home.interact()
	check(home.desk.item == knife,"out of range")
	check(p.marker.scale == Vector2.ONE and is_equal_approx(p.marker.shape.radius,Actor.RIM_RADIUS),"actor contact radius")
	check(home.door.is_closed() and p.test_move(p.global_transform,Vector2(84,0)),"closed bedroom")
	p.position = Art.DOOR + Vector2.LEFT * 16
	check(home.target() == home.door,"inside handle")
	check(home.door.round_knob and home.door.double_sided_handle,"round knobs on both sides")
	var pin: Vector2 = home.door.to_global(home.door.hinge)
	var knob: Vector2 = home.door.interaction_point()
	home.interact()
	for i in 24: await physics_frame
	check(is_equal_approx(home.door.angle,PI/2) and home.door.interaction_point().x < knob.x - 20,"door swings inward")
	check(is_equal_approx(pin.distance_to(knob),pin.distance_to(home.door.interaction_point())),"fixed hinge")
	check(p.position.x < 112 and not p.test_move(p.global_transform,Vector2(56,0)),"pull retreats clear of open door")
	p.position = Art.DOOR + Vector2.LEFT * 16
	check(home.door.opened and not p.test_move(p.global_transform,Vector2(48,0)),"clear bedroom passage")
	check(p.test_move(p.global_transform,Vector2(80,0)),"coffee table stops movement")
	p.move_and_collide(Vector2(16,0))
	home.interact()
	for i in 48: await physics_frame
	check(home.door.opened and p.position.is_equal_approx(Art.DOOR),"blocked panel retracts")
	p.move_and_collide(Vector2(16,0))
	check(home.target() == home.door and p.position.x > Art.PARTITION,"outside handle")
	home.interact()
	for i in 24: await physics_frame
	check(home.door.is_closed() and p.test_move(p.global_transform,Vector2(-36,0)),"closed on living side")
	home.interact()
	for i in 24: await physics_frame
	check(home.door.opened and not p.test_move(p.global_transform,Vector2(-36,0)),"reopen from living side")
	for point in [Vector2(112,68), Vector2(116,92)]:
		p.position = Vector2(144,81)
		home.interact()
		for i in 24: await physics_frame
		check(home.door.is_closed(),"close before repeating pull")
		p.position = point
		home.interact()
		for i in 28: await physics_frame
		check(home.door.opened and p.position.x < point.x,"pull from knob or hinge position")
	check(p.test_move(Transform2D(0,Vector2(146,40)),Vector2(188,0)),"dining recess has a wall")
	check(p.test_move(Transform2D(0,Vector2(146,91)),Vector2(204,0)),"coffee table blocks the direct shortcut")
	var route := [Vector2(144,81),Vector2(144,100),Vector2(256,100),Vector2(256,89),Vector2(350,89)]
	for i in range(1,route.size()):
		check(not p.test_move(Transform2D(0,route[i-1]),route[i]-route[i-1]),"dining route segment %d" % i)
	check(not p.test_move(Transform2D(0,Vector2(258,91)),Vector2(0,117)),"hall to entrance")
	check(not p.test_move(Transform2D(0,Vector2(257,152)),Vector2(-78,0)),"window seat aisle")
	check(p.test_move(Transform2D(0,Vector2(259,192)),Vector2(-30,0)),"shoe cabinet collision")
	check(p.test_move(Transform2D(0,Vector2(179,152)),Vector2(0,26)),"bench collision")
	check(p.test_move(Transform2D(0,Vector2(66,125)),Vector2(0,40)),"study desk collision")
	var source = home.spring
	var approach: Vector2 = source.position + Vector2.RIGHT * 24
	p.position = approach + Vector2.RIGHT
	check(home.target() != source and not p.test_move(p.global_transform, Vector2.LEFT * 50),"walk across hall spring")
	p.position = approach
	check(home.target() == source,"star pool reach boundary")
	home.interact()
	var menu = home.hub.get_child(-1)
	check(menu.view == menu.View.BANNER and not p.can_process() and not home.get_node("HUD").visible,"pool freezes house")
	menu._back()
	await process_frame
	check(p.can_process() and not home.hub.visible and p.position == approach,"close resumes house")
	p.position = Vector2(148,40)
	check(home.target() == home.storage and p.test_move(p.global_transform,Vector2.UP*14),"cabinet contact")
	home.interact()
	menu = home.hub.get_child(-1)
	check(menu.view == menu.View.PACK and menu.pockets.size() == preload("res://player/inventory.gd").pocket_capacity(p.build.points.z),"storage opens pack")
	menu.launch.pressed.emit()
	await process_frame
	p.position = Art.EXIT + Vector2.UP*19
	check(home.target() != home.doorway,"outside exit range")
	p.position.y += 1
	check(home.target() == home.doorway,"front door reach boundary")
	home.interact()
	menu = home.hub.get_node("TermsMenu")
	menu.set_alert(60)
	menu.cancel()
	await process_frame
	check(not home.hub.visible and home.hub.draft.alert==60,"return from departure")
	home.interact()
	menu = home.hub.get_node("TermsMenu")
	check(menu.alert==60,"restore draft")
	menu.cancel()
	await process_frame
	var art = home.get_node("Art/Interior")
	p.position = Vector2(256,192)
	check(home.target() == home.shoe_cabinet,"reach shoes from entry")
	home.interact()
	check(art.shoes_open and not art.coat_open,"shoe cabinet only")
	home.interact()
	check(not art.shoes_open,"close shoe cabinet")
	p.position = Vector2(86,131)
	check(home.target() == home.coat_closet,"reach hanging wardrobe inside bedroom")
	check(p.test_move(p.global_transform,Vector2(0,16)),"hanging wardrobe collision")
	home.interact()
	check(art.coat_open and not art.closet_open,"coat wardrobe opens independently")
	home.hub.get_child(-1)._close()
	await process_frame
	check(not art.coat_open,"close coat wardrobe")
	p.position = Art.BOOK + Vector2.UP*17
	check(home.target() in home.books and home.target().position == Art.BOOK,"book selection")
	home.interact()
	check(art.book_open[Art.BOOK] and home.desk.item == knife,"read without taking knife")
	home.hub.get_child(-1)._close()
	await process_frame
	check(not art.book_open[Art.BOOK],"close book")
	p.position = Art.BOOK + Vector2.UP*21
	check(home.target() not in home.books,"book out of reach")
	check(Art.TV.get_center().x == Art.SOFA.get_center().x and Art.TV.end.y < Art.LOW_TABLE.position.y and Art.LOW_TABLE.end.y < Art.SOFA.position.y,"TV, coffee table and sofa")
	p.position = Art.KNIFE + Vector2.UP*14
	p.marker.rotation = PI
	home.interact()
	check(home.desk.item == null and p.inventory.item_at(1) == knife,"collect from desktop")
	for i in 24: p.inventory.use_held(1)
	check(p.inventory.item_at(1) == knife and knife.uses_spent == 0,"knife after 24 uses")
	for i in 3:
		var rack = home.racks[i]
		var pose := Actor.Posture.CROUCHING if i == 0 else Actor.Posture.STANDING
		p.apply_fitted_posture(pose,rack.position+Vector2.DOWN*10)
		p.marker.rotation = 0.0
		check(home.target() == rack and p.escape.installation == rack,"rack proximity %d" % i)
		home.interact()
		check(rack.item == knife and knife.height == [1,2,4][i],"install %d" % i)
		home.interact()
		check(not rack.item and p.inventory.item_at(1) == knife,"retrieve %d" % i)
		var hook = p.hook_sources[i]
		p.position = hook.position + Vector2.DOWN*12
		check(home.target() == hook and hook.mount_height == [1,2,4][i],"hook proximity %d" % i)
		check(not hook.can_use(p),"empty hook")
	p.apply_fitted_posture(Actor.Posture.STANDING,Vector2(92,130))
	home.interact()
	check(home.get_node("Art/Interior").closet_open,"open wardrobe from the aisle")
	home.hub.get_child(-1)._close()
	await process_frame
	check(not home.get_node("Art/Interior").closet_open,"close wardrobe")
	for seat in home.seats:
		p.position = seat.position + Vector2.UP*16
		p.marker.rotation = 0.0
		check(home.target() == seat,"chair %s" % seat.position)
	p.position = Vector2(249,29)
	p.marker.rotation = PI/2
	check(home.target() == home.practice_door and p.test_move(p.global_transform,Vector2(44,0)),"training entrance")
	home.interact()
	for i in 26: await physics_frame
	check(home.practice_door.opened,"training door opens")
	p.set_touch_axis(Vector2.RIGHT,false)
	for i in 120:
		await physics_frame
		if p.position.x >= 322: break
	p.set_touch_axis(Vector2.ZERO,false)
	for i in 3: await physics_frame
	check(p.position.x >= 322 and home.attacks.visible,"walk from hall onto mat")
	home.punch.button_down.emit()
	home.punch.button_up.emit()
	for i in 26: await physics_frame
	check(home.post.hits == 0,"out of range")
	p.position = Art.PRACTICE_BOOK + Vector2.LEFT*21
	check(home.target() not in home.books,"training book out of reach")
	p.set_touch_axis(Vector2.RIGHT,false)
	for i in 20: await physics_frame
	p.set_touch_axis(Vector2.ZERO,false)
	check(p.position.x < Art.PRACTICE_DESK.position.x and p.test_move(p.global_transform,Vector2.RIGHT*10),"training desk solid")
	check(home.target() in home.books and home.target().position == Art.PRACTICE_BOOK,"select training book")
	home.prompt.pressed.emit()
	check(art.book_open[Art.PRACTICE_BOOK] and not art.book_open[Art.BOOK],"practice book independent")
	check(home.hub.get_child(-1).skill_panel != null,"practice book opens skill configuration")
	home.hub.get_child(-1)._close()
	await process_frame
	check(not art.book_open[Art.PRACTICE_BOOK] and not art.book_open[Art.BOOK],"both books closed")
	p.position = Art.POST + Vector2.LEFT*23
	p.marker.rotation = PI/2
	check(p.test_move(p.global_transform,Vector2(23,0)),"solid post")
	home.punch.button_down.emit()
	for i in 32: await physics_frame
	home.punch.button_up.emit()
	check(home.post.hits == 2 and home.post.last_damage > 0,"held punch repeats")
	for i in 26: await physics_frame
	p.marker.rotation = -PI/2
	home.kick.button_down.emit()
	for i in 10: await physics_frame
	check(home.post.hits == 2,"kick misses behind")
	for i in 112: await physics_frame
	p.marker.rotation = PI/2
	var input := InputEventAction.new()
	input.action = &"kick"
	input.pressed = true
	Input.parse_input_event(input)
	for i in 10: await physics_frame
	input.pressed = false
	Input.parse_input_event(input)
	check(home.post.hits == 3 and home.post.remaining > 0 and home.post.health > 0,"keyboard kick and feedback")
	home.kick.button_down.emit()
	for i in 5: await physics_frame
	check(home.post.hits == 3,"kick cooldown")
	p.position = Vector2(249,29)
	await process_frame
	await process_frame
	check(not home.attacks.visible,"training controls hidden in hall")
	p.body.equip_binding(&"wrist")
	var hook = p.hook_sources[1]
	p.position = hook.position + Vector2.DOWN*13
	p.marker.rotation = PI
	home.interact()
	check(hook.attached_to(p),"working hook")
	home.interact()
	check(not hook.attached_to(p),"release hook")
	home.overview.button_pressed = true
	check(home.view.zoom.x * Art.SIZE.x <= root.get_visible_rect().size.x,"overview width")
	home.back.pressed.emit()
	await scene_changed
	check(current_scene.has_node("Menu/Actions/Start"),"return to title")
	unload_current_scene()
	await process_frame
	await process_frame
	print("RESIDENCE ",checks," checks ",failures," failures")
	quit(int(failures>0))