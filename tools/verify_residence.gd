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

func check_mana_circles(home) -> void:
	var p: Actor = home.player
	var initial := p.position
	var affinity := p.build.skill(&"affinity")
	p.build.skills[&"affinity"] = 3
	p.mana_clock = 0.0
	p.mana_stored = 0.0
	p.mana = 30.0
	for i in Engine.physics_ticks_per_second: await physics_frame
	check(is_equal_approx(p.mana,33.0),"rug adds exactly three mana per second even with affinity")
	p.position = Art.RUG + Vector2.UP * (Art.RUG_RADIUS + Actor.RIM_RADIUS + 0.1)
	for i in 6: await physics_frame
	check(is_equal_approx(p.mana,33.0),"rug stops beyond contact")
	p.position += Vector2.DOWN * 0.2
	for i in 6: await physics_frame
	check(p.mana > 33.0,"rim touching rug")
	p.position = Art.RUG + Vector2(24,-24)
	var before := p.mana
	for i in 6: await physics_frame
	check(is_equal_approx(p.mana,before),"diagonal outside round rug")
	before = p.mana
	p.position = Art.POST + Vector2(-31,31)
	for i in Engine.physics_ticks_per_second: await physics_frame
	check(is_equal_approx(p.mana,before+3.0),"square training mat includes corners")
	before = p.mana
	paused = true
	for i in 6: await physics_frame
	paused = false
	check(is_equal_approx(p.mana,before),"game pause stops circle recovery")
	home.release._open()
	for i in 6: await physics_frame
	home.release._close()
	check(p.mana > before,"inspector continues circle recovery")
	before = p.mana
	p.step.begin(Vector2.UP,5.0,0.25,0.3,0.0,false)
	for i in 5: await physics_frame
	check(p.step.active and is_equal_approx(p.mana,before),"no floor bonus mid-jump")
	for i in 20: await physics_frame
	check(not p.step.active and p.mana > before,"bonus resumes on landing")
	p.mana_clock = 0.0
	p.mana = p.mana_limit - 1.0
	for i in Engine.physics_ticks_per_second: await physics_frame
	check(p.mana == p.mana_limit and is_equal_approx(p.mana_stored,2.0),"mat overflow goes to reserve")
	p.mana_stored = p.mana_storage_capacity - 0.1
	for i in 6: await physics_frame
	check(p.mana_stored == p.mana_storage_capacity,"reserve cap")
	p.position = initial
	p.mana_stored = 0.0
	p.mana_clock = 0.0
	if affinity: p.build.skills[&"affinity"] = affinity
	else: p.build.skills.erase(&"affinity")

func check_floor_plan(home) -> void:
	var p: Actor = home.player
	var start := p.position
	var landing := Vector2(155,80)
	var bend := Vector2(155,-28)
	check(home.get_node("Art").size == Art.SIZE * 4,"high resolution floor canvas")
	check(not p.test_move(Transform2D(0,landing),bend-landing),"landing clears divider")
	# Check the middle and both edges of the passage with the player's collision shape.
	for x in [141,148,155]:
		check(not p.test_move(Transform2D(0,Vector2(x,55)),Vector2(0,-77)),"hallway clear at x=%d" % x)
	check(not p.test_move(Transform2D(0,Vector2(327,166)),Vector2(59,0)),"window aisle behind dining chairs")
	check(not p.test_move(Transform2D(0,Vector2(245,98)),Vector2(0,54)),"opening beside sofa")
	check(p.test_move(Transform2D(0,Vector2(346,166)),Vector2(0,-22)),"dining chair still blocks movement")
	for door: Vector2 in Art.ROOM_DOORS:
		var point := Vector2(door.x,bend.y)
		check(not p.test_move(Transform2D(0,bend),point-bend),"corridor reaches spare bedroom")
		check(p.test_move(Transform2D(0,point),door-point),"spare bedroom remains closed")
		p.position = point
		home._refresh()
		check(home.hud.room == home.names.hall,"private corridor location")
	var bath := Vector2(199,-29)
	check(not p.test_move(Transform2D(0,bend),bath-bend),"shared washroom entrance")
	check(not p.test_move(Transform2D(0,bath),Vector2(22,-12)),"washroom junction")
	check(not p.test_move(Transform2D(0,Vector2(221,-41)),Vector2(23,0)),"shower opening")
	p.position = bath
	home._refresh()
	check(home.hud.room == home.names.washroom,"washroom location")
	check(p.test_move(p.global_transform,Vector2(0,14)),"washer collision")
	check(p.test_move(p.global_transform,Vector2(0,-20)),"basin collision")
	var counter := Vector2(380,89)
	check(not p.test_move(Transform2D(0,Vector2(256,89)),Vector2(124,0)),"walk from lounge to kitchen")
	check(not p.test_move(Transform2D(0,counter),Vector2(0,70)),"aisle along kitchen")
	check(p.test_move(Transform2D(0,counter),Vector2(26,0)),"cannot walk into kitchen counter")
	p.position = counter
	home._refresh()
	check(home.hud.room == home.names.kitchen,"kitchen location")
	p.position = Vector2(381,84)
	home._layout()
	check(is_equal_approx(home.view.zoom.x,home.follow_zoom),"kitchen stays outside training camera")
	p.position = start
	home._layout()
	home._refresh()

func run() -> void:
	const Options := preload("res://factory/display_options.gd")
	preload("res://player/escape_progress.gd").profile_prefix = "user://residence_%d_" % Time.get_ticks_usec()
	var settings := Options.settings_path
	Options.settings_path = "user://home-layout-%d.cfg" % Time.get_ticks_usec()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var enter := current_scene.get_node("Menu/Actions/Start") as Button
	check(enter.text == "新游戏" and not current_scene.has_node("Menu/Residence"),"single home entry")
	check(enter.is_visible_in_tree(),"menu entry")
	enter.pressed.emit()
	current_scene.get_node("SaveMenu").rows[1].pressed.emit()
	await scene_changed
	await physics_frame
	await physics_frame
	var home = current_scene
	var p: Actor = home.player
	check_floor_plan(home)
	await check_mana_circles(home)
	var console = home.hud.console
	check(console == home.get_node("Overlay/Location/CommandPanel") and console.portrait.is_visible_in_tree(), "shared command panel and portrait")
	check(console.bag.is_visible_in_tree() and console.spells.actions.is_visible_in_tree() and console.poses.is_visible_in_tree(),"shared action bars")
	console.portrait_flip.pressed.emit()
	check(not console.portrait.figure.visible, "turn resident portrait")
	console.portrait_flip.pressed.emit()
	check(console.auto_fold.button_pressed and console.fold.button_pressed, "auto fold at home")
	check(not console.anatomy.visible and home.sidebar_width < 292, "fold equipment")
	console.fold.button_pressed = false
	check(console.anatomy.visible and home.sidebar_width > 292, "unfold equipment")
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
	check(not p.test_move(Transform2D(0,Vector2(257,152)),Vector2(-78,0)),"window alcove aisle")
	check(p.test_move(Transform2D(0,Vector2(259,192)),Vector2(-30,0)),"shoe cabinet collision")
	check(p.test_move(Transform2D(0,Vector2(161,152)),Vector2(0,26)),"window cabinet collision")
	check(p.test_move(Transform2D(0,Vector2(66,125)),Vector2(0,40)),"study desk collision")
	var bedside := Vector2(Art.BED.end.x+12,Art.BED.get_center().y)
	var book_edge := Art.BOOK + Vector2.UP*17
	var aisle := Vector2(bedside.x,book_edge.y)
	var entry := Vector2(bedside.x,Art.DOOR.y)
	check(not p.test_move(Transform2D(0,bedside),aisle-bedside),"clear bedside to study")
	check(not p.test_move(Transform2D(0,entry),Vector2(Art.PARTITION-17,entry.y)-entry),"clear path to knob")
	check(not p.test_move(Transform2D(0,aisle),book_edge-aisle),"pass behind study chair to book")
	for tool in [home.kit,home.desk]:
		var reach: Vector2 = tool.position + Vector2.UP*15
		check(not p.test_move(Transform2D(0,aisle),reach-aisle),"walk to desk tool")
		p.position = reach
		check(home.target()==tool,"reach tool without hitting chair")
	check(p.test_move(Transform2D(0,book_edge),Vector2.LEFT*12),"desk return is solid")
	var source = home.spring
	check(Art.BAY.has_point(Art.STORAGE.get_center()) and Art.BAY.has_point(source.position),"both services at the window")
	p.position = Vector2(199,48)
	check(home.target() == null and not p.test_move(p.global_transform,Vector2.RIGHT*20),"old pool cleared")
	p.position = Vector2(142,29)
	check(home.target() != home.storage,"old cabinet cleared")
	check(not p.test_move(Transform2D(0,Vector2(200,152)),Vector2(0,26)),"walk over former bench")
	p.position = Vector2(200,152)
	check(not p.test_move(p.global_transform,source.position-p.position),"walk to pool from sofa aisle")
	p.position = source.position
	check(home.target() == source,"window pool center")
	p.position = source.position + Vector2(19.2,-14.4)
	check(home.target() == source,"star pool reach boundary")
	p.position += Vector2.RIGHT
	check(home.target() != source,"outside star pool reach")
	var approach: Vector2 = source.position + Vector2.LEFT*15
	p.position = approach + Vector2.LEFT
	check(home.target() == home.storage,"cabinet side of shared reach")
	p.position = approach
	check(home.target() == source and not p.test_move(p.global_transform,Vector2.RIGHT*26),"walk across window pool")
	home.interact()
	var menu = home.hub.get_child(-1)
	check(menu.view == menu.View.BANNER and not p.can_process() and not home.get_node("Overlay").visible,"pool freezes house")
	menu._back()
	await process_frame
	check(p.can_process() and not home.hub.visible and p.position == approach,"close resumes house")
	p.position = Art.STORAGE.get_center() + Vector2.UP * (Art.STORAGE.size.y/2 + 10)
	check(home.target() == home.storage and p.test_move(p.global_transform,Vector2.DOWN*14),"cabinet contact")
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
	p.position = home.coat_closet.position + Vector2.LEFT * 11
	check(home.target() == home.coat_closet,"reach hanging wardrobe inside bedroom")
	check(p.test_move(p.global_transform,Vector2(16,0)),"hanging wardrobe collision")
	home.interact()
	check(art.coat_open and not art.closet_open,"coat wardrobe opens independently")
	check(home.hub.get_child(-1).get_script() == preload("res://pixel_top/residence/gear_cabinet.gd"),"gear cabinet in bedroom")
	var fabric = home.Options.fabric_style
	home.Options.fabric_style = (fabric + 1) % home.Options.FABRIC_VALUES.size()
	home.hub.get_child(-1)._close()
	await process_frame
	check(not art.coat_open,"close coat wardrobe")
	check(not is_instance_valid(console) and home.hud.console.portrait.is_visible_in_tree(),"refresh shared portrait after wardrobe")
	home.Options.fabric_style = fabric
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
	p.item_to_ground.emit(p.inventory.remove_at(1), true, Vector2.ZERO)
	check(home.desk.item == knife and home.desk.visible, "dropped home tool returns to desk")
	home.interact()
	check(knife.enchanted and home.kit.item.reusable and home.kit.item.supply_id == &"picks","residence tools")
	var pocket := Actor.Inventory.Slot.size()
	check(not p.inventory.can_move_pocket_item(1,pocket),"no desk knife in magic pocket")
	p.inventory.pockets[0] = Catalog.make(&"knife")
	check(not p.inventory.can_move_pocket_item(pocket,1),"reverse swap cannot pocket the desk knife")
	p.inventory.pockets[0] = null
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
		var initial: float = hook.remaining
		for cost in [2.0,20.0,50.0,250.0]:
			check(not hook.spend(p,cost,cost==20.0,cost==50.0) and hook.remaining==initial,"permanent hook %d cost %s"%[i,cost])
		check(hook.condition().ends_with("∞"),"permanent hook label %d"%i)
	check(not home.kit.item.installable and not Catalog.make(&"picks").installable,"picks remain handheld at home and in the factory")
	var changing: Vector2 = home.wardrobe.position + Vector2(-11,-12)
	check(not p.test_move(Transform2D(0,Vector2(Art.RUG.x,changing.y)),Vector2(changing.x-Art.RUG.x,0)),"reach wardrobe past vanity seat")
	p.apply_fitted_posture(Actor.Posture.STANDING,changing)
	home.interact()
	check(home.get_node("Art/Interior").closet_open,"open wardrobe from the aisle")
	check(home.hub.get_child(-1).preview.texture.resource_path.ends_with("/hero_unbound.png"),"wardrobe uses unbound portrait")
	home.hub.get_child(-1)._close()
	await process_frame
	check(not home.get_node("Art/Interior").closet_open,"close wardrobe")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.settings_path))
	Options.settings_path = settings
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
	home.attacks.punch.button_down.emit()
	home.attacks.punch.button_up.emit()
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
	home.attacks.punch.button_down.emit()
	for i in 32: await physics_frame
	home.attacks.punch.button_up.emit()
	check(home.post.hits == 2 and home.post.last_damage > 0,"held punch repeats")
	for i in 26: await physics_frame
	p.marker.rotation = -PI/2
	home.attacks.kick.button_down.emit()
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
	home.attacks.kick.button_down.emit()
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
	check(hook.attached_to(p) and hook.remaining == hook.CAPACITY[hook.quality],"working hook without wear")
	home.interact()
	check(not hook.attached_to(p),"release hook")
	const Binding := Actor.Body.Binding
	for site in [Binding.PLUG_CORE, Binding.BEADS]:
		if site == Binding.PLUG_CORE:
			p.body.equip_binding(&"mouth",Binding.Kind.MOUTH_PLUG,false,true)
			p.marker.rotation = 0.0
		else:
			p.body.equip_beads()
			p.marker.rotation = PI
		p.position = hook.position + Vector2.DOWN*13
		home.interact()
		var aim = home.hud.hook_trial
		check(aim != null and aim.points.has(site) and not p.zipper_hook,"home: align before pulling %s" % site)
		if aim:
			aim._close()
			check(not p.restraint_controls and not hook.attached_to(p),"home: cancelled hook trial")
		p.body.remove_binding(&"mouth" if site == Binding.PLUG_CORE else site)
	for i in 60: await physics_frame
	home.release._open()
	home.release._select(&"wrist")
	var trial = home.hud.get_node("StruggleTrial")
	check(home.release.struggle.is_visible_in_tree() and not home.release.struggle.disabled, "home struggle action available")
	home.release.struggle.pressed.emit()
	await physics_frame
	check(trial.live and p.escape.balance != null, "home struggle opens shared trial")
	if trial.live: trial._close()
	home.release._close()
	await process_frame
	check(home.view.zoom.x+.00001 >= home.follow_zoom, "normal follow camera")
	await check_slots(home)
	var pause = current_scene.get_node("Overlay/Location/PauseMenu")
	check(pause.open_menu(),"pause residence")
	pause.commands.get_child(-1).pressed.emit()
	await scene_changed
	check(current_scene.has_node("Menu/Actions/Start"),"return to title")
	unload_current_scene()
	await create_timer(0.4).timeout
	print("RESIDENCE ",checks," checks ",failures," failures")
	quit(int(failures>0))
func check_slots(home) -> void:
	const Slots := preload("res://factory/save_slots.gd")
	var prior := Slots.Progress.profile_prefix
	Slots.Progress.profile_prefix = "user://home-test-%d-" % Time.get_ticks_usec()
	var p: Actor = home.player
	var origin := p.position
	var pose := p.posture
	var worn: int = p.body._worn.size()
	var knife_held: bool = p.inventory.item_at(1) != null and p.inventory.item_at(1).enchanted
	var door_angle: float = home.practice_door.angle
	var panel = home.hud.console
	panel.apply_opacity(Vector2i(100,20))
	check(panel.shift_home.modulate.a == 1 and panel.top_bar.modulate.a == 1 and panel.side.modulate.a < .21,"home header independent of sidebar")
	check(home.save_button.is_visible_in_tree() and home.load_button.is_visible_in_tree(),"home save controls")
	home.save_button.pressed.emit()
	var pause = home.hud.get_node("PauseMenu")
	check(paused and pause.has_node("SaveMenu"),"save opens directly")
	var menu = pause.get_node("SaveMenu")
	menu.rows[0].pressed.emit()
	check(menu.saved_slot == 1,"save home snapshot")
	menu.back.pressed.emit()
	await process_frame
	check(not paused and not pause.visible,"close restores play")
	var record := Slots.read(1)
	check(record.has("data"),"home save readable")
	if record.has("data"):
		var broken: Dictionary = record.data.duplicate(true)
		broken.actor.values.sage_cooldowns = {p.Talents.CALM.id:false}
		check(not Slots._valid_residence(broken),"reject invalid sage timer at home")
		broken.actor.values.erase("sage_cooldowns")
		check(Slots._valid_residence(broken),"accept legacy home save without sage timers")
		broken.tools = [1,1]
		check(not Slots.write(1,broken) and Slots.same_revision(record,Slots.read(1)),"duplicate tool owner rejected")
		p.position = Art.RUG
		home.load_button.pressed.emit()
		menu = pause.get_node("SaveMenu")
		menu.rows[0].pressed.emit()
		menu.confirm.pressed.emit()
		if paused:
			check(false,"load failed: "+menu.message.text)
			menu.back.pressed.emit()
			Slots.Progress.profile_prefix = prior
			return
		await scene_changed
		await physics_frame
		var restored: Actor = current_scene.player
		check(not paused and restored.position.distance_to(origin)<1 and restored.posture == pose, "home restore position and posture")
		check(restored.body._worn.size() == worn and restored.body.is_worn(&"wrist"),"home restore equipment")
		check(is_equal_approx(current_scene.practice_door.angle,door_angle),"restore training door")
		check(knife_held and restored.inventory.item_at(1) != null and restored.inventory.item_at(1).enchanted and not current_scene.desk.item,"restore enchanted knife without duplication")
		restored.body.remove_binding(&"wrist")
		var rack = current_scene.racks[1]
		restored.apply_fitted_posture(Actor.Posture.STANDING,rack.position+Vector2.DOWN*10)
		restored.marker.rotation = 0.0
		current_scene.interact()
		check(rack.item and rack.item.enchanted and not restored.inventory.item_at(1),"mount knife before saving")
		check(Slots.checkpoint(2,current_scene.State.capture(current_scene),{}),"save mounted knife")
		var mounted := Slots.read(2)
		if mounted.has("data") and Slots.load_run(self,mounted.data,2,mounted):
			await scene_changed
			await physics_frame
			rack = current_scene.racks[1]
			restored = current_scene.player
			check(rack.item and rack.item.enchanted and rack.item.height == rack.height and not restored.inventory.item_at(1) and not current_scene.desk.item,"restore mounted knife without duplication")
			current_scene.interact()
			check(not rack.item and restored.inventory.item_at(1) and restored.inventory.item_at(1).enchanted,"retrieve mounted knife after loading")
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Slots.path(2)))
		else:
			check(false,"load home rack save")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Slots.path(1)))
	Slots.Progress.profile_prefix = prior
