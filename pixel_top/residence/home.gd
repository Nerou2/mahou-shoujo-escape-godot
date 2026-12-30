extends Node2D

const Passage := preload("res://factory/scene_passage.gd")
const Art := preload("res://pixel_top/residence/interior.gd")
const Rooms := preload("res://factory/rooms.gd")
const Actor := preload("res://player/player.gd")
const Item := preload("res://items/item.gd")
const Catalog := preload("res://items/catalog.gd")
const Desk := preload("res://pixel_top/residence/desktop_pickup.gd")
const Fixed := preload("res://pixel_top/residence/rack.gd")
const Hook := preload("res://pixel_top/thin_hook.gd")
const Stool := preload("res://pixel_top/stool.gd")
const Keys := preload("res://factory/key_bindings.gd")
const Sticks := preload("res://factory/touch_sticks.gd")
const FontBody := preload("res://factory/art/fonts/body.otf")
const POSES := [&"posture_stand",&"posture_sit",&"posture_lie",&"posture_crouch"]
const HEIGHTS := [Item.Height.LOW,Item.Height.MEDIUM,Item.Height.HIGH]
@onready var player: Actor = $Player
var racks: Array[Fixed] = []
var seats: Array[Stool] = []
var desk := Desk.new()
const Door := preload("res://pixel_top/residence/bedroom_door.gd")
const Combat := preload("res://factory/factory.gd")
var door := Door.new()
var practice_door := Door.new()
var post := preload("res://pixel_top/residence/training_post.gd").new()
var spring := preload("res://pixel_top/residence/astral_spring.gd").new()
var storage := Marker2D.new()
var doorway := Marker2D.new()
var hub := preload("res://pixel_top/residence/home_menus.gd").new()
var attacks := HBoxContainer.new()
var punch := Button.new()
var kick := Button.new()
var wardrobe := Marker2D.new()
var shoe_cabinet := Marker2D.new()
var coat_closet := Marker2D.new()
var books: Array[Node2D] = []
var names := {}
var room := Label.new()
var held := Label.new()
var prompt := Button.new()
var back := Button.new()
var overview := Button.new()
@onready var view: Camera2D = $View
var poses := HBoxContainer.new()
var stick := Sticks.new(Sticks.Mode.MOVE)
var follow_zoom := 1.0
var selected: Node2D
var focus_mark := Node2D.new()

func _ready() -> void:
	for key in Rooms.with("residence"):
		names[Rooms.info(key).residence] = key
	$Floor.texture = $Art.get_texture()
	var obstacles := StaticBody2D.new()
	obstacles.collision_layer = 7
	obstacles.collision_mask = 0
	add_child(obstacles)
	var plants := Art.PLANTS.map(func(p): return Rect2(p-Vector2(6,6),Vector2(12,12)))
	for area: Rect2 in Art.WALLS + Art.SOLIDS + plants:
		var shape := RectangleShape2D.new()
		shape.size = area.size
		var block := CollisionShape2D.new()
		block.shape = shape
		block.position = area.get_center()
		obstacles.add_child(block)
	door.position = Art.DOOR
	door.rotation = PI/2
	practice_door.position = Art.PRACTICE_DOOR
	practice_door.rotation = -PI/2
	for panel in [door,practice_door]:
		panel.collision_layer = 7
		add_child(panel)
	post.position = Art.POST
	add_child(post)
	spring.position = Vector2(Art.LOW_TABLE.get_center().x, (Art.TV.end.y + Art.LOW_TABLE.position.y) * 0.5)
	add_child(spring)
	storage.position = Art.STORAGE.get_center()
	doorway.position = Art.EXIT
	add_child(storage)
	add_child(doorway)
	player.techniques.strike.connect(_strike)
	for point in Art.SEATS:
		var seat := Stool.new()
		seat.position = point
		seat.extent = Vector2(13,13)
		seat.kind = "stool"
		seat.collision_layer = 7
		seat.collision_mask = 0
		add_child(seat)
		seats.append(seat)
	var bed := Actor.Bed.new()
	bed.footprint = Art.BED.size
	bed.position = Art.BED.get_center()
	var fabric := AtlasTexture.new()
	fabric.atlas = $Floor.texture
	fabric.region = Rect2((Art.BED.position-$Floor.position)*2,Art.BED.size*2)
	bed.custom_art = fabric
	bed.collision_layer = 0
	bed.collision_mask = 0
	bed.hide()
	add_child(bed)
	player.bed = bed
	player.corner_sources.append(bed)
	for i in HEIGHTS.size():
		var offset := Vector2(i * Art.STEP,0)
		var hook := Hook.new()
		hook.position = Art.HOOK + offset
		hook.mount_height = HEIGHTS[i]
		hook.configure_quality(50)
		add_child(hook)
		player.hook_sources.append(hook)
		var site := Fixed.new()
		site.position = Art.RACK + offset
		site.rotation = -PI/2
		site.height = HEIGHTS[i]
		add_child(site)
		racks.append(site)
	player.escape.find_installation = _nearest_rack
	wardrobe.position = Vector2(Art.WARDROBE.position.x,Art.WARDROBE.get_center().y)
	add_child(wardrobe)
	coat_closet.position = Vector2(Art.COAT_CLOSET.get_center().x,Art.COAT_CLOSET.position.y)
	add_child(coat_closet)
	shoe_cabinet.position = Vector2(Art.SHOE_CABINET.end.x,Art.SHOE_CABINET.get_center().y)
	add_child(shoe_cabinet)
	for location in $Art/Interior.book_open:
		var book := Marker2D.new()
		book.position = location
		add_child(book)
		books.append(book)
	desk.position = Art.KNIFE
	desk.item = Catalog.make(StringName(Rooms.info(names.bedroom).desk_tool))
	desk.item.reusable = true
	desk.item.height = Item.Height.MEDIUM
	add_child(desk)
	focus_mark.z_index = 5
	focus_mark.draw.connect(_mark)
	add_child(focus_mark)
	_ui()
	var overlay := CanvasLayer.new()
	overlay.layer = 3
	add_child(overlay)
	overlay.add_child(hub)
	hub.visibility_changed.connect(_toggle_panel)
	hub.build_changed.connect(func(build): player.build = build; player.marker.queue_redraw())
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh()
	var tree := get_tree()
	if tree.has_meta(Passage.REPLAY):
		var draft: Dictionary = tree.get_meta(Passage.REPLAY)
		tree.remove_meta(Passage.REPLAY)
		if draft: hub.draft = draft
		hub.depart()

func _toggle_panel() -> void:
	$HUD.visible = not hub.visible
	if hub.visible:
		stick.clear()
		player.techniques.cancel_input()
		process_mode = PROCESS_MODE_DISABLED
	else:
		process_mode = PROCESS_MODE_INHERIT
		var art: Art = $Art/Interior
		if selected in books: art.book_open[selected.position] = false
		art.closet_open = false
		art.coat_open = false
		_refresh_art()

func _refresh_art() -> void:
	$Art/Interior.queue_redraw()
	$Art.render_target_update_mode = SubViewport.UPDATE_ONCE

func _strike(move: Actor.Techniques.Move,direction: Vector2,reach: float,heights: int,damage: int) -> void:
	if Art.TRAINING.has_point(player.position):
		Combat.strike_nearest(player,move,direction,reach,heights,damage)

func _mark() -> void:
	focus_mark.draw_colored_polygon(PackedVector2Array([Vector2(-4,-14),Vector2(4,-14),Vector2(0,-9)]),Color("5a3a55"))
	focus_mark.draw_colored_polygon(PackedVector2Array([Vector2(-3,-14),Vector2(3,-14),Vector2(0,-10)]),Color("ffe591"))

func _nearest_rack() -> Fixed:
	var nearest: Fixed
	for site in racks:
		if site.in_range(player) and (not nearest or _closer(site,nearest)):
			nearest = site
	return nearest

func _closer(a: Node2D,b: Node2D) -> bool:
	return player.position.distance_squared_to(a.position) < player.position.distance_squared_to(b.position)

func target() -> Node2D:
	if player.locked or player.posture_target >= 0 or player.bed.transferring: return null
	var best: Node2D = _nearest_rack()
	for hook in player.hook_sources:
		if hook.attached_to(player): return hook
		if hook.in_contact_range(player) and (not best or _closer(hook,best)): best = hook
	if best: return best
	if door.within_reach(player): return door
	if practice_door.within_reach(player): return practice_door
	if player.position.distance_to(spring.position) <= 24: return spring
	if Art.STORAGE.grow(12).has_point(player.position): return storage
	if absf(player.position.x - Art.EXIT.x) <= 16 and player.position.y >= Art.EXIT.y - 18: return doorway
	for book in books:
		if player.position.distance_to(book.position) <= Actor.Footprint.CONTACT_REACH: return book
	if Art.SHOE_CABINET.grow(14).has_point(player.position) and player.position.x >= Art.SHOE_CABINET.end.x:
		return shoe_cabinet
	if desk.item and player.position.distance_to(desk.position) <= Actor.Footprint.CONTACT_REACH: return desk
	var at := player.position
	var side := Art.WARDROBE.grow(14).has_point(at) and at.x <= wardrobe.position.x
	if Art.COAT_CLOSET.grow(14).has_point(at) and at.y <= coat_closet.position.y:
		if not side or coat_closet.position.y-at.y < wardrobe.position.x-at.x:
			return coat_closet
	if side: return wardrobe
	for seat in seats:
		if player.position.distance_squared_to(seat.position) <= Actor.Footprint.CONTACT_REACH ** 2 and player.can_sit_on(seat): return seat
	return null

func interact() -> void:
	if hub.visible: return
	var obj := target()
	if obj is Door:
		obj.toggle(player)
	elif obj == spring:
		hub.pool()
	elif obj == storage:
		hub.warehouse()
	elif obj == doorway:
		hub.depart()
	elif obj is Hook:
		if obj.can_release(player): obj.release()
		elif obj.can_use(player): obj.attach(player,obj.first_available(player))
	elif obj is Fixed:
		var slot: int = obj.pickup_slot(player)
		if slot >= 0 and not obj.relocates(player,slot): obj.take(player)
	elif obj in books or obj in [wardrobe,coat_closet,shoe_cabinet]:
		var art: Art = $Art/Interior
		if obj == wardrobe: art.closet_open = not art.closet_open
		elif obj == coat_closet: art.coat_open = not art.coat_open
		elif obj == shoe_cabinet: art.shoes_open = not art.shoes_open
		else: art.book_open[obj.position] = not art.book_open[obj.position]
		_refresh_art()
		if obj in books: hub.book()
		elif obj != shoe_cabinet: hub.wardrobe()
	elif obj == desk:
		if desk.pickup_slot(player) >= 0: desk.take(player)
	elif obj is Stool: player.sit_on(obj)
	_refresh()

func _refresh() -> void:
	var zone: String = names.living
	if player.position.x < Art.PARTITION: zone = names.bedroom
	elif Art.TRAINING.has_point(player.position): zone = names.training
	elif Art.MEALS.has_point(player.position): zone = names.dining
	elif Art.FOYER.has_point(player.position): zone = names.foyer
	room.text = "✦   " + tr(zone)
	var carry := ""
	for slot in Actor.PICKUP_ORDER:
		var item := player.inventory.item_at(slot)
		if item: carry = player.inventory.slot_label(slot) + "   " + item.display_name + "   " + item.wear_label()
	held.text = carry
	selected = target()
	focus_mark.visible = selected != null and selected not in books and selected not in [desk,spring,doorway]
	if selected == practice_door and Art.TRAINING.has_point(player.position): focus_mark.visible = false
	if selected:
		focus_mark.position = selected.position
		if selected is Fixed or selected is Hook: focus_mark.position.y += 5
		elif selected == wardrobe: focus_mark.position.x += 7
		elif selected == shoe_cabinet: focus_mark.position.x -= 7
		elif selected == coat_closet: focus_mark.position.y += 8
		elif selected is Door: focus_mark.position = selected.handle_toward(player.position)
	var label := ""
	var active := false
	if selected is Door:
		label = "关门" if selected.opened else "开门"
		active = not selected.is_physics_processing()
	elif selected == spring:
		label = "星轨抽取"
		active = true
	elif selected == storage:
		label = "仓库"
		active = true
	elif selected == doorway:
		label = "出门"
		active = true
	elif selected is Fixed:
		var site := selected as Fixed
		var slot := site.pickup_slot(player)
		active = slot >= 0 and not site.relocates(player,slot)
		label = "固定架 · " + Item.format_heights(site.height)
		if active: label += "    " + site.interaction_label(player,slot)
		elif site.item: label += "    " + site.item.display_name
	elif selected is Hook:
		label = "挂钩 · " + Item.format_heights(selected.mount_height)
		active = selected.can_use(player) or selected.can_release(player)
		if active: label += "    " + selected.interaction_label(player,0)
	elif selected in books:
		label = "魔法书" if Art.TRAINING.has_point(player.position) else "魔法书  ·  技能与法术"
		active = true
	elif selected == shoe_cabinet:
		label = "关上鞋柜" if $Art/Interior.shoes_open else "打开鞋柜"
		active = true
	elif selected == wardrobe or selected == coat_closet:
		label = "更换服装"
		active = true
	elif selected == desk:
		label = desk.item.display_name + "   ∞"
		active = desk.pickup_slot(player) >= 0
	elif selected is Stool:
		label = "坐下"
		active = true
	var training := Art.TRAINING.has_point(player.position)
	if not training and attacks.visible: player.techniques.cancel_input()
	attacks.visible = training
	if training:
		attacks.position = prompt.position + Vector2(146,0)
		punch.disabled = not player.techniques.allowed(Actor.Techniques.Move.PUNCH)
		kick.disabled = not player.techniques.accepts_press(Actor.Techniques.Move.KICK)
	prompt.size.x = 138 if training else 420
	prompt.visible = selected != null
	prompt.disabled = not active
	prompt.text = (Keys.label(&"interact")+("  " if training else "    ") if active else "") + label
	for btn in poses.get_children():
		btn.button_pressed = player.posture == btn.get_index()

func _style(node: Control) -> void:
	node.add_theme_font_override("font",FontBody)
	node.add_theme_font_size_override("font_size",20)
	node.add_theme_color_override("font_color",Color("ffebd6"))
	if node is Button:
		node.focus_mode = Control.FOCUS_NONE
		node.add_theme_color_override("font_disabled_color",Color("efd7df"))
		for state in ["normal","hover","pressed","disabled"]:
			var panel := StyleBoxFlat.new()
			panel.set_corner_radius_all(10)
			panel.set_border_width_all(1)
			panel.bg_color = Color("744968" if state in ["hover","pressed"] else "392c48")
			panel.border_color = Color("f6bc98" if state in ["hover","pressed"] else "715474")
			node.add_theme_stylebox_override(state,panel)

func _ui() -> void:
	var sky := CanvasLayer.new()
	sky.layer = -1
	add_child(sky)
	var shade := ColorRect.new()
	shade.color = Color("221c34")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for top in [true,false]:
		var strip := ColorRect.new()
		strip.color = Color("221c34f8")
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$HUD.add_child(strip)
		strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		if top: strip.offset_bottom = 72
		else: strip.offset_top = -72
	for node in [room,held,back,overview,prompt,poses,attacks,stick]:
		$HUD.add_child(node)
		if node != stick: _style(node)
	room.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	held.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	held.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overview.toggle_mode = true
	overview.toggled.connect(func(_on: bool): _layout())
	back.text = "返回主页"
	back.pressed.connect(_leave)
	prompt.pressed.connect(interact)
	stick.changed.connect(func(axis: Vector2): player.set_touch_axis(axis,stick.sprinting))
	attacks.add_theme_constant_override("separation",8)
	for button in [punch,kick]:
		button.custom_minimum_size = Vector2(133,48)
		_style(button)
		attacks.add_child(button)
	punch.text = Keys.label(&"punch")+"  近身打"
	kick.text = Keys.label(&"kick")+"  飞踢"
	punch.button_down.connect(func(): player.techniques.punch_held = true)
	punch.button_up.connect(func(): player.techniques.punch_held = false)
	kick.button_down.connect(func(): player.techniques.kick_requested = true)
	poses.add_theme_constant_override("separation",8)
	for i in POSES.size():
		var button := Button.new()
		button.text = ["站立","坐下","仰躺","蹲下"][i]
		button.custom_minimum_size = Vector2(84,48)
		button.toggle_mode = true
		button.pressed.connect(player.set_posture.bind(i))
		_style(button)
		poses.add_child(button)

func _layout() -> void:
	var size := get_viewport_rect().size
	var scale_factor := minf((size.x-32)/Art.SIZE.x,(size.y-152)/Art.SIZE.y)
	var wide := overview.button_pressed
	overview.text = "跟随" if wide else "全屋"
	follow_zoom = maxf(maxf(size.x/Art.SIZE.x,size.y/Art.SIZE.y),minf(size.x/260.0,(size.y-144.0)/138.0))
	var zoom := scale_factor if wide else follow_zoom
	view.zoom = Vector2.ONE * zoom
	var margin := ceili(76.0/zoom)
	view.limit_left = -10000 if wide else 0
	view.limit_top = -10000 if wide else -Art.NORTH-margin
	view.limit_right = 10000 if wide else Art.SIZE.x
	view.limit_bottom = 10000 if wide else Art.SIZE.y - Art.NORTH + margin
	view.drag_horizontal_enabled = not wide
	view.drag_vertical_enabled = not wide
	_follow()
	view.align()
	view.reset_smoothing()
	view.force_update_scroll()
	var edge := minf(108.0,(size.x-Art.SIZE.x*scale_factor)*.5) if wide else 22.0
	overview.position = Vector2(size.x-edge-244,12)
	overview.size = Vector2(100,48)
	room.position = Vector2(edge,12)
	room.size = Vector2(260,48)
	held.position = Vector2(size.x*.5-230,12)
	held.size = Vector2(460,48)
	back.position = Vector2(size.x-edge-132,12)
	back.size = Vector2(132,48)
	poses.position = Vector2(edge,size.y-61)
	prompt.position = Vector2(size.x-edge-420,size.y-61)
	prompt.size = Vector2(420,48)

func _leave() -> void:
	Passage.change(get_tree(),ProjectSettings.get_setting("application/run/main_scene"))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		stick.touch(event)
	elif Art.TRAINING.has_point(player.position) and event.is_action("punch") and not event.is_echo():
		player.techniques.punch_held = event.is_action_pressed("punch")
	elif Art.TRAINING.has_point(player.position) and event.is_action_pressed("kick"):
		player.techniques.kick_requested = player.techniques.accepts_press(Actor.Techniques.Move.KICK)
	elif event.is_action_pressed("ui_cancel"):
		_leave()
	elif event.is_action_pressed("interact"):
		interact()
	else:
		for i in POSES.size():
			if event.is_action_pressed(POSES[i]): player.set_posture(i)

func _follow() -> void:
	if overview.button_pressed:
		view.position = Vector2(Art.SIZE)*.5 + $Floor.position
		return
	# Frame the whole mat while keeping the hallway visible from the doorway.
	var size := get_viewport_rect().size
	var weight := smoothstep(262,299,player.position.x)*(1.0-smoothstep(42,88,player.position.y))
	var zoom := lerpf(follow_zoom,maxf(follow_zoom,(size.y-144)/102.0),weight)
	view.zoom = Vector2.ONE * zoom
	view.limit_right = Art.SIZE.x+roundi(weight*(size.x*.5/zoom-56))
	view.limit_top = -Art.NORTH-ceili(76.0/zoom)
	# Keep the desk in view without framing the empty space south of the bedroom.
	var south := lerpf(Art.STUDY.end.y,Art.FOYER.end.y,smoothstep(126,230,player.position.x))
	var half_height := (get_viewport_rect().size.y * .5 - 76.0) / view.zoom.y
	var north := -Art.NORTH * weight
	var at := Vector2(player.position.x,clampf(player.position.y,north+half_height,south-half_height))
	view.position = at.lerp(Art.POST,weight*.85)

func _process(_delta: float) -> void:
	_follow()
	_refresh()