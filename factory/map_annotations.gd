extends Node2D

# Coordinates are fixed observations, never live positions of hidden objects.
const Plan := preload("res://search_floor.gd")
const Field := preload("res://factory/playfield.gd")
const Terms := preload("res://factory/terms.gd")
const Item := preload("res://items/item.gd")
const Access := preload("res://factory/access_door.gd")
const Patrol := preload("res://factory/patrol.gd")
const Wheel := preload("res://factory/marker_wheel.gd")
const Face := preload("res://factory/art/fonts/body.otf")
enum Type { POINT, TURRET, ARM, WIRE, LASER, CARD, ITEM, EXPLORE, ENTRY }
const NAMES := ["普通标记","炮塔","机械臂","绊线","红外线","房间卡","重要物品","待探索"]
const COLORS := [Color("#69e9d6"),Color("#ff7676"),Color("#ff9663"),Color("#ffdb65"),
	Color("#ff535e"),Color("#71c5ff"),Color("#ffbf45"),Color("#d9a2ff"),Color("#9de4ff")]
const INK := Color("#10172c")

class Pin extends Node2D:
	var category: int
	var span := PackedVector2Array()
	var item: Resource
	var door: Node2D
	var locked := false
	var room := ""
	var born := 0
	func label() -> String:
		if door: return {"东侧出口":"东侧大门","出口":"基地大门"}.get(room,room)
		return NAMES[category]

var stage
var sight
var places
var pins: Array[Pin] = []
var entrances: Dictionary[Node2D,Pin] = {}
var wheel := Wheel.new()
var highlighted: Pin
var flash_until := 0
var _flash_pending := false

func install(world) -> void:
	stage = world
	places = world.landmarks
	sight = world.get_node("Sight")
	places.notes = self
	world.ui.add_child(self)
	world.ui.move_child(self,0)
	world.ui.add_child(wheel)
	wheel.setup(self)
	stage.player.inventory.received.connect(_received)
	stage.get_node("PatrolEncounter").enemy_disabled.connect(_disabled)
	if stage.lines: stage.lines.removed.connect(_line_removed)
	for arm in stage.capture_arms:
		arm.destroyed.connect(_destroyed.bind(Type.ARM,arm.global_position))

static func plan(point: Vector2) -> Vector2:
	return (point-Plan.OFFSET)/Plan.PLAN_SCALE

func _register(pin: Pin) -> void:
	add_child(pin)
	places.sites[pin] = plan(pin.position)
	places.changed.emit()

func _remember(door: Node2D, locked: bool) -> Pin:
	var entry := entrances.get(door) as Pin
	if not entry:
		entry = Pin.new()
		entry.door = door
		entry.category = Type.ENTRY
		entry.position = door.global_position
		entry.room = door.get_meta(&"room")
		entry.locked = locked
		entrances[door] = entry
		_register(entry)
	elif locked != entry.locked:
		entry.locked = locked
		places.changed.emit()
	return entry

func scan_doors() -> void:
	if Terms.rank("map") or stage.escaped: return
	var player = stage.player
	var eye: Vector2 = player.global_position
	for door in stage._local_openables():
		if not door.has_meta(&"room"): continue
		var local: Vector2 = door.to_local(eye)
		var face: Vector2 = door.to_global(Vector2(clampf(local.x,-20,20),signf(local.y)*4))
		var handle: Vector2 = door.handle_toward(eye)
		var near := false
		for point: Vector2 in [face,handle]:
			if eye.distance_to(point) <= stage.INFO_RANGE and sight.can_see(point,false,true):
				near = true
				break
		var locked: bool = door.has_lock
		if door is Access:
			for reader in [door.front,door.back]:
				if reader.in_front(player) and sight.can_see(reader.global_position,false,true):
					near = true
			locked = not door.opened and not door.free_passage and not door.automatic_at(eye)
		if near: _remember(door,locked)

func card_entry(card: Resource) -> Pin:
	if not card or Terms.rank("map"): return null
	for door in entrances:
		if door is Access and card.has_key(door.access_code):
			return entrances[door]
	return null

func locate(card: Resource) -> void:
	var entry := card_entry(card)
	if not entry: return
	stage.open_map()
	if not stage.overview.visible: return
	if places.tracked != entry: places.toggle_tracking(entry)
	stage.overview._focus_point(places.sites[entry])

func _received(item: Resource, _slot: int) -> void:
	for pin in pins.duplicate():
		if pin.item == item: remove_pin(pin)
	var entry := card_entry(item)
	if entry:
		_flash_pending = true
		highlighted = entry
		flash_until = Time.get_ticks_msec()+3500
		places.changed.emit()

func flash_on_open() -> void:
	if not _flash_pending: return
	_flash_pending = false
	flash_until = Time.get_ticks_msec()+2500
	var map = stage.overview
	var pulse: Tween = map.create_tween()
	pulse.tween_method(func(_t: float): map._marks.queue_redraw(),0.0,1.0,2.55)

func _disabled(unit: Node2D) -> void:
	if unit.kind == Patrol.Kind.TURRET and sight.can_see(unit.global_position,false,true):
		_destroyed(Type.TURRET,unit.global_position)

func _destroyed(category: int, point: Vector2) -> void:
	for pin in pins.duplicate():
		if pin.category == category and pin.position.distance_to(point)<1:
			remove_pin(pin)

func _line_removed(strip: Rect2) -> void:
	for pin in pins.duplicate():
		if pin.span.size()==2 and strip.grow(1).has_point(pin.span[0]) and strip.grow(1).has_point(pin.span[1]): remove_pin(pin)

func remove_pin(pin: Pin) -> void:
	if not pins.has(pin): return
	pins.erase(pin)
	places._forget(pin)
	pin.queue_free()
	queue_redraw()

func put(point: Vector2, category: int, span := PackedVector2Array(), item: Resource = null, restoring := false) -> Pin:
	var pin := Pin.new()
	pin.position = point
	pin.category = category
	pin.span = span
	pin.item = item
	if not restoring: pin.born = Time.get_ticks_msec()
	pins.append(pin)
	_register(pin)
	queue_redraw()
	return pin

func _pin_visible(pin: Pin) -> bool:
	return pin.category == Type.POINT or sight.can_see(pin.position,false,true)

func _existing(at: Vector2) -> Pin:
	var canvas: Transform2D = stage.get_canvas_transform()
	for pin in pins:
		if (canvas*pin.position).distance_to(at)<=14 and _pin_visible(pin):
			return pin
	return null

# Only keep the connected visible portion around the point clicked.
func _portion(device, point: Vector2) -> PackedVector2Array:
	var result := PackedVector2Array()
	for end: Vector2 in [device.strip.position,device.strip.end]:
		var steps := maxi(1,ceili(point.distance_to(end)))
		var last := point
		for i in range(1,steps+1):
			var sample := point.lerp(end,float(i)/steps)
			if not sight.can_see(sample,false,true): break
			last = sample
		result.append(last)
	return result

func candidate(screen: Vector2, on_map: bool) -> Dictionary:
	if Terms.rank("map") or stage.escaped: return {}
	var point: Vector2
	var original: Pin
	if on_map:
		var map = stage.overview
		var local: Vector2 = map.get_global_transform_with_canvas().affine_inverse()*screen
		if local.y < map.BarHeight or local.y >= map.size.y-map.BarHeight: return {}
		var site = map._site_at(local,19 if map.device.using_touch else 13)
		if site is Pin and not site.door and site!=map._edge_site: original = site
		var coords: Vector2 = map._geometry.transform.affine_inverse()*local
		if not original and not map._known(coords): return {}
		point = Plan.world(coords.x,coords.y)
	else:
		if not Field.rect(get_viewport_rect().size).has_point(screen) or screen.y<Field.HEADER: return {}
		original = _existing(screen)
		point = stage.get_canvas_transform().affine_inverse()*screen
	if original: return {"point":original.position,"type":original.category,"original":original}
	if on_map: return {"point":point,"type":Type.POINT}
	var q = stage.perception
	var index: int = q.tag_at(screen)
	if index < 0: index = q.scene_at(point)
	if index >= 0:
		var entry: Dictionary = q.findings[index]
		var key = entry.key
		var anchor: Vector2 = q.anchor_for(entry)
		if anchor.is_finite() and sight.can_see(anchor,false,true):
			if key is Patrol and key.visible and key.kind==Patrol.Kind.TURRET and key.health>0:
				return {"point":anchor,"type":Type.TURRET}
			if key is Item:
				return {"point":anchor,"type":Type.CARD if key.key_group()==&"card" else Type.ITEM,"item":key}
	if not sight.can_see(point,false,true):
		if not sight.room.memory.bounds.has_point(point): return {}
		return {"point":point,"type":Type.POINT}
	for arm in stage.capture_arms:
		if arm.visible and arm.hp>0 and arm.global_position.distance_to(point)<=9 and sight.can_see(arm.global_position,false,true):
			return {"point":arm.global_position,"type":Type.ARM}
	if stage.lines:
		for device in stage.lines.devices:
			var hit: Vector2 = device.nearest(point)
			if device.spent or point.distance_to(hit)>5 or not sight.can_see(hit,false,true): continue
			if not device.scanned and stage.lines.focus!=device and not stage.lines.active(device): continue
			if not sight.can_see(device.strip.get_center(),device.scanned,true): continue
			return {"point":hit,"type":Type.LASER if device.kind else Type.WIRE,"span":_portion(device,hit)}
	return {"point":point,"type":Type.POINT}

func apply_pick(data: Dictionary, choice: int, erase: bool) -> void:
	if data.has("original") and not is_instance_valid(data.original): return
	var old := data.get("original") as Pin
	if old and not pins.has(old): return
	if erase:
		if old: remove_pin(old)
		return
	if old:
		if choice!=old.category:
			old.category = choice
			old.item = null
			old.span.clear()
			old.born = Time.get_ticks_msec()
			places.changed.emit()
		return
	var automatic: bool = choice==data.type
	var segment: PackedVector2Array = data.get("span",PackedVector2Array()) if automatic else PackedVector2Array()
	var pin := put(data.point,choice,segment,data.get("item") if automatic else null)
	if pin and stage.overview.visible: stage.overview._ping(false,pin)

func capture(book) -> Dictionary:
	var saved := {"pins":[],"doors":[]}
	for pin in pins:
		saved.pins.append([pin.position,pin.category,pin.span,book.ids.get(pin.item,0)])
	for door in entrances:
		saved.doors.append([door.global_position,entrances[door].locked])
	return saved

func restore(book, data: Variant) -> void:
	if not data is Dictionary: return
	var bounds: Rect2 = sight.room.memory.bounds
	var entries = data.get("doors",[])
	if entries is Array:
		for door in stage.door_names:
			if not door.has_meta(&"room"): continue
			for row in entries:
				if row is Array and row.size()==2 and row[0] is Vector2 and row[1] is bool and door.global_position.is_equal_approx(row[0]):
					_remember(door,row[1])
					break
	var rows = data.get("pins",[])
	if not rows is Array: return
	for row in rows:
		if not row is Array or row.size()!=4 or not row[0] is Vector2 or not bounds.has_point(row[0]): continue
		if not row[1] is int or row[1]<0 or row[1]>=Type.ENTRY or not row[2] is PackedVector2Array: continue
		if row[2].size()!=0 and (row[2].size()!=2 or not bounds.has_point(row[2][0]) or not bounds.has_point(row[2][1])): continue
		var id = row[3]
		if not id is int or id<0 or id>=book.pool.size(): continue
		put(row[0],row[1],row[2],book.pool[id],true)

func _notification(what: int) -> void:
	if what==NOTIFICATION_PAUSED: hide()
	elif what==NOTIFICATION_UNPAUSED: show()

func _process(_delta: float) -> void:
	if highlighted and Time.get_ticks_msec()<flash_until:
		stage.minimap._marks.queue_redraw()
	elif not _flash_pending and highlighted:
		highlighted = null
		stage.minimap._marks.queue_redraw()
	if not pins.is_empty(): queue_redraw()

func _draw() -> void:
	if not stage or not stage.minimap.visible or get_tree().paused: return
	var canvas: Transform2D = stage.get_canvas_transform()
	var area := Field.rect(get_viewport_rect().size).grow_individual(-12,-Field.HEADER-12,-12,-12)
	var mouse := get_viewport().get_mouse_position()
	for pin in pins:
		var pos: Vector2 = canvas*pin.position
		if not area.has_point(pos) or not _pin_visible(pin): continue
		var age := (Time.get_ticks_msec()-pin.born)/500.0
		if age < 1.0: draw_arc(pos,12+age*22,0,TAU,36,Color(COLORS[pin.category],1-age),2,true)
		icon(self,pos,pin,1.0+.35*maxf(0,1-age),.8)
		if pos.distance_to(mouse)<14 and not wheel.active:
			var label := tr(pin.label())
			draw_string_outline(Face,pos+Vector2(14,5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,16,4,INK)
			draw_string(Face,pos+Vector2(14,5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color.WHITE)

static func icon(canvas: CanvasItem, pos: Vector2, pin: Pin, scale: float, alpha := 1.0) -> void:
	glyph(canvas,pos,pin.category,scale,alpha,pin.locked)

static func glyph(c: CanvasItem, at: Vector2, kind: int, scale: float, alpha := 1.0, locked := false) -> void:
	var color := Color(COLORS[kind],alpha)
	c.draw_set_transform(at.round(),0,Vector2.ONE*scale)
	c.draw_circle(Vector2.ZERO,10,Color(INK,alpha),true,-1,true)
	match kind:
		Type.POINT:
			c.draw_colored_polygon(PackedVector2Array([Vector2(0,-7),Vector2(6,0),Vector2(0,7),Vector2(-6,0)]),color)
		Type.TURRET:
			c.draw_circle(Vector2(0,1),4,color)
			c.draw_line(Vector2.ZERO,Vector2(6,-6),color,3,true)
			c.draw_line(Vector2(-6,6),Vector2(6,6),color,2,true)
		Type.ARM:
			c.draw_polyline(PackedVector2Array([Vector2(-6,6),Vector2(-3,-5),Vector2(5,0)]),color,2.5,true)
			c.draw_arc(Vector2(5,3),3,PI*.85,TAU,12,color,2,true)
		Type.WIRE:
			c.draw_dashed_line(Vector2(-7,0),Vector2(7,0),color,2,3)
			for x in [-6,6]: c.draw_line(Vector2(x,-4),Vector2(x,4),color,2)
		Type.LASER:
			for y in [-4,0,4]: c.draw_line(Vector2(-6,y),Vector2(6,y),color,2)
		Type.CARD:
			c.draw_rect(Rect2(-7,-5,14,10),color)
			c.draw_rect(Rect2(-7,-3,14,2),INK)
		Type.ITEM:
			var star := PackedVector2Array()
			for i in 10: star.append(Vector2.UP.rotated(i*PI/5)*(7 if i%2==0 else 3.5))
			c.draw_colored_polygon(star,color)
		Type.EXPLORE:
			c.draw_string(Face,Vector2(-7,6),"?",HORIZONTAL_ALIGNMENT_CENTER,14,16,color)
		Type.ENTRY:
			if locked:
				c.draw_arc(Vector2(0,-2),4,PI,TAU,14,color,2,true)
				c.draw_rect(Rect2(-5,-2,10,8),color)
			else:
				c.draw_rect(Rect2(-4,-6,8,12),color,false,2)
				c.draw_circle(Vector2(1,0),1.4,color)
	c.draw_set_transform(Vector2.ZERO)
