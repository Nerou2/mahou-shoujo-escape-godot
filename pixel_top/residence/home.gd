extends Node2D

const Passage := preload("res://factory/scene_passage.gd")
const StateMenu := preload("res://factory/save_menu.gd")
const State := preload("res://factory/run_state.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Sight := preload("res://factory/sight.gd")
const Art := preload("res://pixel_top/residence/interior.gd")
const ManaCircle := preload("res://pixel_top/residence/mana_circle.gd")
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
const Overlay := preload("res://factory/field_overlay.tscn")
const Outfits := preload("res://pixel_top/residence/outfits.gd")
const Options := Outfits.Options
var shown_outfit := Outfits.selected()
var shown_build: Actor.Talents
var actions := HBoxContainer.new()
const HEIGHTS := [Item.Height.LOW,Item.Height.MEDIUM,Item.Height.HIGH]
@onready var player: Actor = $Player
var spell_fx := preload("res://factory/spell_fx.gd").new()
var racks: Array[Fixed] = []
var seats: Array[Stool] = []
var desk := Desk.new()
var kit := Desk.new()
var shade_mask := ColorRect.new()
const Field := preload("res://factory/playfield.gd")
@onready var hud = $Overlay/Location
@onready var release = $Overlay/Location/BodyInspector
var sidebar_width := 0.0
var dock_height := Field.DOCK
const Door := preload("res://pixel_top/residence/bedroom_door.gd")
const Combat := preload("res://factory/factory.gd")
var door := Door.new()
var practice_door := Door.new()
var post := preload("res://pixel_top/residence/training_post.gd").new()
var spring := preload("res://pixel_top/residence/astral_spring.gd").new()
var storage := Marker2D.new()
var doorway := Marker2D.new()
var hub := preload("res://pixel_top/residence/home_menus.gd").new()
@onready var attacks = $Overlay/Location/TechniqueBar
var wardrobe := Marker2D.new()
var shoe_cabinet := Marker2D.new()
var coat_closet := Marker2D.new()
var books: Array[Node2D] = []
var names := {}
var prompt := Button.new()
var save_button := Button.new()
var load_button := Button.new()
@onready var view: Camera2D = $View
var stick := Sticks.new(Sticks.Mode.MOVE)
var follow_zoom := 1.0
var getting_up := false
var selected: Node2D
var focus_mark := Node2D.new()

func _enter_tree() -> void:
	const Terms := preload("res://factory/terms.gd")
	Terms.install()
	Alert.hardcore_requested = false
	Alert.initial = 0
	var tree := get_tree()
	for pending in [Terms.PENDING,Terms.DRAFT_SEED,State.Slots.Progress.Pool.PENDING]:
		tree.remove_meta(pending)
	if State.Slots.Session.current: State.Slots.Session.current.save_draw = _save_draw
	if tree.has_meta(State.Slots.PENDING):
		var slot := State.Slots.Progress.run_slot(tree.get_meta(State.Slots.PENDING))
		State.Slots.Progress.active_slot = slot
		$Player.build = Actor.Talents.new()

func _ready() -> void:
	player.body.at_home = true
	player.escape.telekinesis = preload("res://factory/telekinesis.gd").new(self)
	add_child(spell_fx)
	spell_fx.bind(player)
	for key in Rooms.with("residence"):
		names[Rooms.info(key).residence] = key
	$Floor.texture = $Art.get_texture()
	add_child(ManaCircle.new(player,Art.RUG,Art.RUG_RADIUS,false))
	add_child(ManaCircle.new(player,Art.POST,Art.MAT_HALF_SIZE,true))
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
	spring.position = Art.SPRING
	add_child(spring)
	storage.position = Art.STORAGE.get_center()
	doorway.position = Art.EXIT
	add_child(storage)
	add_child(doorway)
	player.techniques.strike.connect(_strike)
	player.item_to_ground.connect(_return_tool.unbind(1))
	player.fall_item_dropped.connect(_return_tool)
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
	fabric.region = Rect2((Art.BED.position-$Floor.position)/$Floor.scale,Art.BED.size/$Floor.scale)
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
		hook.unlimited = true
		add_child(hook)
		player.hook_sources.append(hook)
		var site := Fixed.new()
		site.position = Art.RACK + offset
		site.rotation = -PI/2
		site.height = HEIGHTS[i]
		add_child(site)
		racks.append(site)
	player.escape.find_installation = _worksite
	wardrobe.position = Vector2(Art.WARDROBE.position.x,Art.WARDROBE.get_center().y)
	add_child(wardrobe)
	coat_closet.position = Vector2(Art.COAT_CLOSET.position.x,Art.COAT_CLOSET.get_center().y)
	add_child(coat_closet)
	shoe_cabinet.position = Vector2(Art.SHOE_CABINET.end.x,Art.SHOE_CABINET.get_center().y)
	add_child(shoe_cabinet)
	for location in $Art/Interior.book_open:
		var book := Marker2D.new()
		book.position = location
		add_child(book)
		books.append(book)
	_setup_tool(desk,Art.KNIFE,StringName(Rooms.info(names.bedroom).desk_tool))
	_setup_tool(kit,Art.PICKS,&"picks")
	kit.item.display_name = "开锁工具箱"
	desk.item.display_name = "附魔小刀"
	desk.item.enchanted = true
	desk.item.rarity = Item.Rarity.RARE
	focus_mark.z_index = 5
	focus_mark.draw.connect(_mark)
	add_child(focus_mark)
	_ui()
	var overlay := CanvasLayer.new()
	overlay.layer = 3
	add_child(overlay)
	hub.actor = player
	overlay.add_child(hub)
	hub.visibility_changed.connect(_toggle_panel)
	hub.build_changed.connect(func(build):
		player.build = build
		player.magic_proficiency = build.points.z
		player.marker.queue_redraw()
	)
	get_viewport().size_changed.connect(_layout)
	var tree := get_tree()
	if tree.has_meta(State.Slots.PENDING):
		_restore_home(tree.get_meta(State.Slots.PENDING))
		tree.remove_meta(State.Slots.PENDING)
	elif tree.has_meta(Passage.CIRCLE_RETURN):
		var trip: Dictionary = tree.get_meta(Passage.CIRCLE_RETURN)
		tree.remove_meta(Passage.CIRCLE_RETURN)
		player.body.primary_family = trip.family
		trip.actor.position = Art.RUG
		trip.actor.bed = false
		player.k9_prone = trip.prone
		State._restore_actor(player,trip.actor)
		player.body.start_home_motors()
		player.techniques.cancel_input()
		player.finale_time = 0.0
		if player.miracle_time > 0.0:
			player.mana_recovery_tick.connect(_countdown_form)
		player.body.equipment_changed.connect(_check_freed)
		var report := preload("res://factory/escape_report.gd").new()
		overlay.add_child(report)
		report.present_return(trip)
		player.build.progress = trip.profile
	elif tree.has_meta(Passage.rescue_key()):
		var rescue: Dictionary = tree.get_meta(Passage.rescue_key())
		player.body.primary_family = rescue.family
		bed.on_surface = true
		player.marker.rotation = 0.0
		player.apply_fitted_posture(Actor.Posture.SUPINE,bed.position)
		if rescue.has("wear"):
			State.restore_wear(player.body,rescue)
			player.body.settle_equipment()
		if rescue.has("stage"):
			# Only the trip from the factory carries a stage. Re-entry restores the bedroom as left.
			Alert.rescue_uniform(player.body,rescue.stage)
			player.recharge_equipment(true)
			tree.set_meta(Passage.rescue_key(),State.residence_wear(player.body))
		player.body.equipment_changed.connect(_check_freed)
	player.body.binding_notice.connect(_collect_release)
	_layout()
	_refresh()
	if tree.has_meta(Passage.RETURNING_HOME):
		tree.remove_meta(Passage.RETURNING_HOME)
		var error := State.autosave(self)
		if not error.is_empty(): player.action_reported.emit(tr(error),&"blocked")
	if tree.has_meta(Passage.REPLAY):
		var draft: Dictionary = tree.get_meta(Passage.REPLAY)
		tree.remove_meta(Passage.REPLAY)
		if draft: hub.draft = draft
		hub.depart()

func _collect_release(point: StringName, item: Alert.Binding, event: StringName) -> void:
	var entry := State.Slots.Progress.Collection.released(player.body,point,item,event)
	if entry.is_empty(): return
	var profile := player.build.progress
	if entry in profile.cabinet(): return
	if profile.collect_gear(entry):
		player.action_reported.emit(tr("拘束具柜新增　%s") % tr(item.display_name),&"info")
	else:
		player.action_reported.emit(tr("拘束具柜保存失败"),&"blocked")

func _save_draw() -> bool:
	var game: State.Slots.Session = State.Slots.Session.current
	if not State.blocked(self).is_empty(): return false
	var data := State.capture(self)
	if game.number == State.Slots.AUTO: return State.Slots.save_auto(data)
	return State.Slots.checkpoint(game.number,data,game.revision)

# A packed item stays in stock until departure. Save the selection, not a second item.
func capture_home() -> Dictionary:
	var actor := State._actor(player)
	if player.seat:
		actor.seat = seats.find(player.seat)
		actor.on_stool = player.on_stool
	var inv := player.inventory
	var tools := [-1,-1]
	var cells := inv._contents.duplicate()
	for rack in racks: cells.append(rack.item)
	for i in cells.size():
		var item: Item = cells[i]
		if item and item.residence_only: tools[0 if item.enchanted else 1] = i
	var profile := player.build.progress
	var data := {"residence":1,"time":Time.get_datetime_string_from_system(false,true),
		"id":Crypto.new().generate_random_bytes(16).hex_encode(),"debug":false,"room":hud.room,
		"slot":profile.slot,"binding_revision":State.Slots.BINDING_REVISION,
		"primary_family":player.body.primary_family,"actor":actor,"prone":player.k9_prone,
		"cargo":hub.cargo.duplicate(),"tools":tools,"selected":inv.selected,"doors":[door.angle,practice_door.angle]}
	if not profile.profile_id.is_empty(): data.profile_id = profile.profile_id
	return data

func _restore_home(data: Dictionary) -> void:
	get_tree().remove_meta(Passage.rescue_key())
	hub.cargo = data.get("cargo",[]).duplicate()
	var a: Dictionary = data.actor
	player.body.primary_family = data.primary_family
	player.k9_prone = data.prone
	State._restore_actor(player,a)
	State._put(player,State.MOTION,a.motion)
	State._put(player.step,State.STEP,a.step)
	if a.has("bed_move"): State._put(player.bed,State.BED_MOVE,a.bed_move)
	if a.has("seat"): player.attach_seat(seats[a.seat],a.on_stool)
	State.restore_hooks(player,a)
	var inv := player.inventory
	for i in data.tools.size():
		var index: int = data.tools[i]
		if index < 0: continue
		var source := desk if i == 0 else kit
		var tool := source.item
		source.finish_remote_pickup()
		if index < inv._contents.size():
			inv._contents[index] = tool
		else:
			var site := racks[index-inv._contents.size()]
			site.item = tool
			tool.height = site.height
			site.queue_redraw()
	inv.selected = data.selected
	inv.apply_posture(player._held_heights())
	inv.feet_occupancy_changed.emit()
	inv.changed.emit()
	if a.has("transfer"):
		State._put(player,State.TRANSFER,a.transfer)
		player._transfer_outgoing = inv.item_at(player._transfer_source)
		player._transfer_returning = inv.item_at(player.transfer_destination)
	door.set_leaf_state(data.doors[0],false)
	practice_door.set_leaf_state(data.doors[1],false)
	if player.miracle_time > 0: player.mana_recovery_tick.connect(_countdown_form)
	player.body.equipment_changed.connect(_check_freed)

func _countdown_form(delta: float) -> void:
	if player.miracle_time > delta:
		player.miracle_time -= delta
		return
	player.mana_recovery_tick.disconnect(_countdown_form)
	preload("res://factory/miracle.gd").end_form(player,hud,false,true)

func _check_freed() -> void:
	if not player.body.has_bindings(): get_tree().remove_meta(Passage.rescue_key())

func _setup_tool(source: Desk, at: Vector2, key: StringName) -> void:
	source.position = at
	source.item = Catalog.make(key)
	source.item.residence_only = true
	source.item.reusable = true
	source.item.height = Item.Height.MEDIUM
	add_child(source)

func can_control_at(point: Vector2) -> bool:
	if not Field.rect(get_viewport_rect().size).has_point(get_canvas_transform() * point): return false
	var ray := PackedVector2Array([player.global_position, point])
	var bounds := Rect2(player.global_position, point - player.global_position).abs()
	for wall: Rect2 in Art.WALLS:
		if bounds.intersects(wall, true) and not Geometry2D.intersect_polyline_with_polygon(ray, Door.SightShapes.rectangle(wall)).is_empty(): return false
	for panel: Door in [door, practice_door]:
		if not Geometry2D.intersect_polyline_with_polygon(ray, panel.sight_leaf()).is_empty(): return false
	return true

# The three mounts are closer together than their tool icons are wide.
func control_site(screen: Vector2, mounting: bool) -> Node2D:
	var world := get_canvas_transform().affine_inverse() * screen
	var nearest: Node2D
	var distance := 10.0
	for site in racks if mounting else [desk,kit] + racks:
		if not mounting and not site.item: continue
		var center: Vector2 = site.global_position
		if site is Fixed: center.y += 5
		var gap := center.distance_to(world)
		if gap < distance:
			distance = gap
			nearest = site
	return nearest

func _worksite() -> Node2D:
	var rack := _nearest_rack()
	if rack: return rack
	return _near_desk()

func _near_desk() -> Desk:
	var nearest: Desk
	for source: Desk in [desk,kit]:
		if source.item and source._within_reach(player) and (not nearest or _closer(source,nearest)):
			nearest = source
	return nearest

func _toggle_panel() -> void:
	$Overlay.visible = not hub.visible
	$Overlay.process_mode = PROCESS_MODE_DISABLED if hub.visible else PROCESS_MODE_INHERIT
	if hub.visible:
		stick.clear()
		player.techniques.cancel_input()
		process_mode = PROCESS_MODE_DISABLED
	else:
		process_mode = PROCESS_MODE_INHERIT
		if shown_outfit != Outfits.selected() or shown_build != player.build:
			_reload_overlay()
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
	if getting_up: return null
	if player.bed.on_surface and not player.locked and not player.bed.transferring and player.posture_target < 0: return player.bed
	if player.locked or player.posture_target >= 0 or player.bed.transferring: return null
	var best: Node2D = _nearest_rack()
	for hook in player.hook_sources:
		if hook.attached_to(player): return hook
		if hook.in_contact_range(player) and (not best or _closer(hook,best)): best = hook
	if best: return best
	if door.within_reach(player): return door
	if practice_door.within_reach(player): return practice_door
	if Art.STORAGE.grow(12).has_point(player.position): return storage
	if player.position.distance_to(spring.position) <= 24: return spring
	if absf(player.position.x - Art.EXIT.x) <= 16 and player.position.y >= Art.EXIT.y - 18: return doorway
	var tool := _near_desk()
	for book in books:
		if player.position.distance_to(book.position) <= Actor.Footprint.CONTACT_REACH and (not tool or _closer(book,tool)): return book
	if tool: return tool
	if Art.SHOE_CABINET.grow(14).has_point(player.position) and player.position.x >= Art.SHOE_CABINET.end.x:
		return shoe_cabinet
	var at := player.position
	if Art.COAT_CLOSET.grow(14).has_point(at) and at.x <= coat_closet.position.x: return coat_closet
	if Art.WARDROBE.grow(14).has_point(at) and at.x <= wardrobe.position.x: return wardrobe
	for seat in seats:
		if player.position.distance_squared_to(seat.position) <= Actor.Footprint.CONTACT_REACH ** 2 and player.can_sit_on(seat): return seat
	return null

func interact() -> void:
	if hub.visible or release.backdrop.visible or getting_up: return
	var obj := target()
	if obj == player.bed:
		_get_down()
	elif obj is Door:
		obj.toggle(player)
	elif obj == spring:
		hub.pool()
	elif obj == storage:
		hub.warehouse()
	elif obj == doorway:
		hub.depart()
	elif obj is Hook:
		if obj.can_release(player): obj.release()
		else: hud.use_hook(obj)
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
		elif obj == coat_closet: hub.cabinet()
		elif obj == wardrobe: hub.wardrobe()
	elif obj is Desk:
		if obj.pickup_slot(player) >= 0 and not obj.relocates(player,obj.pickup_slot(player)): obj.take(player)
		elif player.body.has_bindings(): release._open()
	elif obj is Stool: player.sit_on(obj)
	_refresh()

func _get_down() -> void:
	getting_up = true
	player.set_restraint_controls(true)
	stick.clear()
	var edge := Vector2(Art.BED.end.x+12,Art.BED.get_center().y)
	var move := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_property(player,"position",edge,0.85)
	await move.finished
	player.bed.on_surface = false
	player.marker.rotation = PI
	player.apply_fitted_posture(Actor.Posture.SITTING,edge)
	player.set_restraint_controls(false)
	getting_up = false

func _return_tool(item: Item, _at_side := false) -> void:
	if not item.residence_only: return
	var source := desk if item.enchanted else kit
	source.item = item
	item.height = Item.Height.MEDIUM
	source.show()
	source.queue_redraw()

func _refresh() -> void:
	var level := player.body.trait_of("blinded")
	shade_mask.visible = level > 0
	if level > 0:
		shade_mask.material.set_shader_parameter("viewer",player.get_global_transform_with_canvas().origin)
		shade_mask.material.set_shader_parameter("radius",get_viewport_rect().size.y*Sight.RADII[level])
		shade_mask.material.set_shader_parameter("darkness",Sight.DARKNESS[level])
	var zone: String = names.living
	if Art.WASHROOM.has_point(player.position): zone = names.washroom
	elif Art.HALL.has_point(player.position) or Art.LANDING.has_point(player.position): zone = names.hall
	elif player.position.x < Art.PARTITION: zone = names.bedroom
	elif Art.KITCHEN.has_point(player.position): zone = names.kitchen
	elif Art.TRAINING.has_point(player.position): zone = names.training
	elif Art.MEALS.has_point(player.position): zone = names.dining
	elif Art.FOYER.has_point(player.position): zone = names.foyer
	hud.room = zone
	hud.console.location.text = tr(zone)
	selected = target()
	focus_mark.visible = selected != null and selected not in books and selected not in [desk,kit,spring,doorway,player.bed]
	if selected == practice_door and Art.TRAINING.has_point(player.position): focus_mark.visible = false
	if selected:
		focus_mark.position = selected.position
		if selected is Fixed or selected is Hook: focus_mark.position.y += 5
		elif selected == wardrobe or selected == coat_closet: focus_mark.position.x += 7
		elif selected == shoe_cabinet: focus_mark.position.x -= 7
		elif selected is Door: focus_mark.position = selected.handle_toward(player.position)
	var label := ""
	var active := false
	if selected == player.bed:
		label = "下床"
		active = true
	elif selected is Door:
		label = "关门" if selected.opened else "开门"
		active = not selected.is_physics_processing()
	elif selected == spring:
		label = "星轨抽取"
		active = true
	elif selected == storage:
		label = "仓库"
		active = true
	elif selected == doorway:
		active = hub.can_depart()
		label = "出门" if active else "先解开拘束具"
	elif selected is Fixed:
		var site := selected as Fixed
		var slot := site.pickup_slot(player)
		active = slot >= 0 and not site.relocates(player,slot)
		label = tr("固定架 · ") + tr(Item.format_heights(site.height))
		if active: label += "    " + tr(site.interaction_label(player,slot))
		elif site.item: label += "    " + tr(site.item.display_name)
	elif selected is Hook:
		active = selected.can_use(player) or selected.can_release(player)
		label = tr(selected.interaction_label(player,0) if active else "挂钩") + " · " + tr(Item.format_heights(selected.mount_height))
	elif selected in books:
		label = "魔法书"
		active = true
	elif selected == shoe_cabinet:
		label = "关上鞋柜" if $Art/Interior.shoes_open else "打开鞋柜"
		active = true
	elif selected == wardrobe or selected == coat_closet:
		label = "拘束具柜" if selected == coat_closet else "换装"
		active = true
	elif selected is Desk:
		var slot: int = selected.pickup_slot(player)
		var take: bool = slot >= 0 and not selected.relocates(player,slot)
		label = ("" if take else tr("使用")) + tr(selected.item.display_name) + "   ∞"
		active = take or player.body.has_bindings()
	elif selected is Stool:
		label = "坐下"
		active = true
	var training := Art.TRAINING.has_point(player.position)
	if not training and attacks.visible: player.techniques.cancel_input()
	attacks.visible = training
	attacks.set_process_input(training)
	prompt.visible = selected != null and not player.restraint_controls
	prompt.position = player.get_global_transform_with_canvas().origin + Vector2(-prompt.size.x*.5,52)
	var area := Field.rect(get_viewport_rect().size)
	prompt.position.x = clampf(prompt.position.x,10,area.end.x-prompt.size.x-10)
	if prompt.position.y + prompt.size.y > hud.console.spell_dock.position.y - 12: prompt.position.y -= 188
	prompt.disabled = not active
	prompt.text = (Keys.label(&"interact")+("  " if training else "    ") if active and not OS.has_feature("mobile") else "") + tr(label)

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
	shade_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade_mask.material = ShaderMaterial.new()
	shade_mask.material.shader = Sight.Mask
	_slot_button(save_button,"存档",true)
	_slot_button(load_button,"读档",false)
	_style(prompt)
	prompt.size = Vector2(224,48)
	prompt.pressed.connect(interact)
	stick.changed.connect(func(axis: Vector2): player.set_touch_axis(axis,stick.sprinting))

	_attach_controls()

func _slot_button(button: Button, caption: String, saving: bool) -> void:
	actions.add_child(button)
	button.flat = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(102,Field.HEADER)
	button.accessibility_name = caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.draw.connect(func():
		var c := (button.size*.5).round()
		button.draw_line(Vector2(0,10),Vector2(0,button.size.y-10),hud.console.Style.Rim)
		StateMenu.draw_tray(button,c-Vector2(29,0),saving)
		button.draw_string(FontBody,c+Vector2(-8,7),tr(caption),HORIZONTAL_ALIGNMENT_LEFT,button.size.x*.5,20,hud.console.Style.Gold if button.is_hovered() else hud.console.Paper)
	)
	button.pressed.connect(func(): hud.get_node("PauseMenu").open_slots(saving))

func _attach_controls() -> void:
	shown_outfit = Outfits.selected()
	if Options.home_skin and Options.Skins.owns(player.build.progress.archive,Options.home_skin):
		hud.console.portrait.set_home_outfit(load(Options.Skins.LIST[Options.home_skin].pose))
		hud.console._equipment_changed()
	shown_build = player.build
	$Overlay.add_child(shade_mask)
	$Overlay.move_child(shade_mask,0)
	shade_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.console.shift_home.add_child(actions)
	hud.event_log.attach(hud.console.map_header,null,hud.console.tab)
	hud.console.run_clock.hide()
	hud.console.bag.throw_button.hide()
	hud.console.bag.manipulate.show()
	hud.add_child(prompt)
	hud.move_child(prompt,0)
	$Overlay.add_child(stick)

func _reload_overlay() -> void:
	# Spell slots and portrait layers are built from the loadout on entry.
	var folded := Field.folded
	for node in [shade_mask,actions,prompt,stick]:
		node.get_parent().remove_child(node)
	$Overlay.free()
	add_child(Overlay.instantiate())
	hud = $Overlay/Location
	release = hud.get_node("BodyInspector")
	attacks = hud.get_node("TechniqueBar")
	_attach_controls()
	hud.console.fold.button_pressed = folded
	_layout()
	_refresh()

func set_field_input_enabled(enabled: bool) -> void:
	if not enabled: stick.clear()

func _fit_camera() -> void:
	_layout()

func _layout() -> void:
	var size := get_viewport_rect().size
	var extent := Field.rect(size).size
	if hud.console.spell_dock.position.y > 0:
		extent.y = minf(extent.y, hud.console.spell_dock.position.y)
	dock_height = size.y - extent.y
	sidebar_width = size.x - extent.x
	follow_zoom = minf(extent.x/222.0,(extent.y-Field.HEADER)/152.0)
	view.limit_left = 0
	view.limit_bottom = Art.SIZE.y-Art.NORTH+ceili(dock_height/follow_zoom)
	view.drag_horizontal_enabled = true
	view.drag_vertical_enabled = true
	_follow()
	view.align()
	view.reset_smoothing()
	view.force_update_scroll()

func leave_residence() -> void:
	var error := State.autosave(self,true)
	if not error.is_empty():
		hud.get_node("PauseMenu").heading.text = tr(error)
		return
	if not hub.can_depart():
		get_tree().set_meta(Passage.rescue_key(),State.residence_wear(player.body))
	var tree := get_tree()
	if await Passage.change(tree,ProjectSettings.get_setting("application/run/main_scene")) == OK:
		tree.paused = false

func _unhandled_input(event: InputEvent) -> void:
	if release.backdrop.visible or getting_up: return
	if player.restraint_controls: return
	if event is InputEventMouseButton and event.is_action_pressed("move_to_pointer"):
		if hud.console.bag.drag_world_item(event.position):
			stick.clear()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		if not get_viewport().gui_is_dragging(): stick.touch(event)
	elif event.is_action_pressed("interact"):
		interact()

func _follow() -> void:
	var bias := Vector2(sidebar_width,dock_height-Field.HEADER)*.5
	# Frame the whole mat while keeping the hallway visible from the doorway.
	var size := get_viewport_rect().size
	var weight := smoothstep(262,299,player.position.x)*(1.0-smoothstep(32,58,player.position.y))
	var zoom := lerpf(follow_zoom,maxf(follow_zoom,(size.y-Field.HEADER-dock_height)/102.0),weight)
	view.zoom = Vector2.ONE * zoom
	view.limit_right = Art.SIZE.x+ceili(sidebar_width/zoom)+roundi(weight*((size.x-sidebar_width)*.5/zoom-56))
	view.limit_top = -Art.NORTH-ceili(Field.HEADER/zoom)
	# Keep the desk in view without framing the empty space south of the bedroom.
	var south := lerpf(Art.STUDY.end.y,Art.FOYER.end.y,smoothstep(126,230,player.position.x))
	var half_height := ((size.y-dock_height-Field.HEADER)*.5) / view.zoom.y
	var north := -Art.NORTH * (1.0-smoothstep(0,65,player.position.y))
	var at := Vector2(player.position.x,clampf(player.position.y,north+half_height,south-half_height))
	view.position = at.lerp(Art.POST,weight*.85) + bias/zoom

func _process(_delta: float) -> void:
	_follow()
	_refresh()
