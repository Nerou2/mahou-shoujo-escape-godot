extends RefCounted

const MagnetHook := preload("res://factory/magnet_hook.gd")
const Actor := preload("res://player/player.gd")
const Inventory := Actor.Inventory
const Furnishing := preload("res://pixel_top/furnishing.gd")
const Surface := Furnishing.Surface
const LOW := Actor.Item.Height.LOW
const WEDGE_RADIUS := 4.0
const MAT_SIZE := Vector2(22,16)
const WEDGE := &"door_wedge"
const MAT := &"grip_mat"
const MAGNET := &"magnet_hook"
var stage
var fixed_hooks := 0
var placed: Dictionary[Furnishing,Actor.Item] = {}

class Wedge extends "res://pixel_top/stool.gd":
	func interaction_label(_actor, _slot: int, _detail := true) -> String:
		return "收回门楔"

	func detail() -> Array:
		return ["门楔","可推到门口挡门。",picture,"",{"height":LOW}]

class Mat extends "res://pixel_top/furnishing.gd":
	func interaction_label(_actor, _slot: int, _detail := true) -> String:
		return "收回防滑垫"

	func detail() -> Array:
		return ["防滑垫","压住垫面的部位滑脱灵巧 +2。",picture,"",{"height":LOW}]

func _init(factory) -> void:
	stage = factory

func supports(item: Actor.Item) -> bool:
	return item != null and item.supply_id in [WEDGE, MAT, MAGNET]

func use(slot: int) -> bool:
	var actor: Actor = stage.player
	var bag := actor.inventory
	var item := bag.item_at(slot)
	if not supports(item): return false
	if item.supply_id == MAGNET: return MagnetHook.place(stage,slot)
	if not _can_operate(actor,slot): return stage._blocked("用能活动的手或脚放置")
	var wedge := item.supply_id == WEDGE
	var direction := Vector2.UP.rotated(actor.marker.global_rotation)
	var rim := actor.marker.radius_toward(actor.posture,direction)
	var at := actor.global_position + direction * (rim+WEDGE_RADIUS+0.5 if wedge else rim*0.6)
	# The item is gripped at the near edge, not at its centre.
	var contact := actor.global_position + direction * (rim-0.01) if wedge else at
	if not actor.reaches_height(slot, LOW, contact, true):
		return stage._blocked("够不到地面")
	if not _clear_floor(at,wedge): return stage._blocked("这里放不下")
	bag.remove_at(slot)
	_add(item,at)
	actor.report_action(tr("放下了%s") % tr(item.display_name), &"info", item.icon)
	return true

func _can_operate(actor: Actor, slot: int) -> bool:
	var bag := actor.inventory
	if not bag.can_use_slot(slot) or slot in [bag.handle_slot,bag.bell_hand]: return false
	if actor.on_stool or actor.in_jump() or actor.support_height() != LOW or actor.posture_target >= 0: return false
	return slot == Inventory.Slot.FEET or (Inventory.is_hand(slot) and not actor.body.palm_finger_count and not Actor.Body.K9.no_hands(actor.body))

func _clear_floor(at: Vector2, wedge: bool) -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	var actor: Actor = stage.player
	if wedge:
		var circle := CircleShape2D.new()
		circle.radius = WEDGE_RADIUS
		query.shape = circle
	else:
		var rect := RectangleShape2D.new()
		rect.size = MAT_SIZE
		query.shape = rect
		query.exclude = [actor.get_rid()]
		var patch := Rect2(at-MAT_SIZE*0.5,MAT_SIZE)
		for mat in placed:
			if mat is Mat and mat.survey_bounds().intersects(patch): return false
		for source in stage._nearby().water:
			if source.leverage_bounds().intersects(patch): return false
	query.collision_mask = LOW
	query.transform = Transform2D(0,at)
	var space := actor.get_world_2d().direct_space_state
	if not space.intersect_shape(query,1).is_empty(): return false
	return stage.get_node("RoomSight").clear_between(actor.global_position,at,LOW)

func pickup_slot(prop: Furnishing) -> int:
	var actor: Actor = stage.player
	if not placed.has(prop) or stage.get_tree().paused or actor.busy_for_action() or actor.restraint_controls or actor.transfer_destination >= 0: return -1
	var delta := prop.global_position-actor.global_position
	var bounds := prop.survey_bounds()
	var at := actor.global_position.clamp(bounds.position,bounds.end)
	if prop is Wedge:
		at = prop.global_position - delta.normalized()*prop.radius
		# Allow the same ground contact that lets a foot push the wedge into place.
		if delta.length() - prop.radius <= actor.marker.radius_toward(actor.posture,delta)+0.6:
			at = actor.global_position+delta.normalized()*(actor.marker.radius_toward(actor.posture,delta)-0.01)
	if actor.global_position.distance_to(at) > Actor.Footprint.CONTACT_REACH or not prop.clear_to(actor,at): return -1
	for slot in [actor.inventory.selected,Inventory.Slot.LEFT_HAND,Inventory.Slot.RIGHT_HAND,Inventory.Slot.FEET]:
		if not _can_operate(actor,slot) or not actor.can_take_item(slot,placed[prop]): continue
		if actor.reaches_height(slot,LOW,at,true): return slot
	return -1

func recover(prop: Furnishing, slot: int) -> bool:
	if slot < 0 or pickup_slot(prop) != slot: return false
	var item := placed[prop]
	if not stage.player.receive_pickup(item,slot): return false
	_remove(prop)
	stage.player.action_resolved.emit(true)
	return true

func _add(item: Actor.Item, at: Vector2) -> void:
	var prop: Furnishing
	if item.supply_id == WEDGE:
		var wedge := Wedge.new()
		wedge.extent = Vector2.ONE * WEDGE_RADIUS*2
		wedge.sprite = Sprite2D.new()
		wedge.sprite.texture = preload("res://pixel_top/door_wedge.svg")
		wedge.sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		wedge.sprite.scale = wedge.extent/wedge.sprite.texture.get_size()
		wedge.add_child(wedge.sprite)
		wedge.collision_layer = LOW
		wedge.shifted.connect(stage._stool_shifted.bind(wedge))
		stage.stools.append(wedge)
		prop = wedge
	else:
		var mat := Mat.new()
		mat.extent = MAT_SIZE
		mat.collision_layer = 0
		mat.surface = Surface.new()
		mat.surface.kind = Surface.PAD
		mat.surface.heights = LOW
		mat.surface.strip = Rect2(-MAT_SIZE*0.5,MAT_SIZE)
		# A loose mat has no wall-facing side.
		mat.surface.normal = 0
		mat.add_child(mat.surface)
		prop = mat
	prop.kind = item.supply_id
	prop.collision_mask = 0
	prop.position = at
	prop.picture = item.icon
	prop.set_meta(&"temporary_deployment",true)
	prop.add_to_group(&"survey_fixtures")
	item.height = LOW
	placed[prop] = item
	stage.scenery.append(prop)
	stage.add_child(prop)
	stage.move_child(prop,stage.player.get_index())
	for cell in stage._cells_in(prop.survey_bounds().grow(stage.INFO_RANGE)):
		cell.scenery.append(prop)
	if prop is Mat:
		for cell in stage._cells_in(prop.survey_bounds().grow(Actor.Footprint.CONTACT_REACH)):
			cell.surfaces.append(prop)
	else:
		stage.get_node("RoomSight").set_wedge(prop,true)
		stage.get_node("PatrolEncounter")._panel_moved(prop.survey_bounds(),LOW)

func _remove(prop: Furnishing) -> void:
	placed.erase(prop)
	stage.scenery.erase(prop)
	if stage._nearby_target == prop: stage._nearby_target = null
	for cell in stage._cells_in(prop.survey_bounds().grow(stage.INFO_RANGE)):
		cell.scenery.erase(prop)
	if prop is Mat:
		for cell in stage._cells_in(prop.survey_bounds().grow(Actor.Footprint.CONTACT_REACH)):
			cell.surfaces.erase(prop)
	else:
		stage.stools.erase(prop)
		stage.get_node("RoomSight").set_wedge(prop,false)
		stage.get_node("PatrolEncounter")._panel_moved(prop.survey_bounds(),LOW)
	stage.remove_child(prop)
	prop.queue_free()

func clear() -> Array:
	MagnetHook.clear(stage)
	var items := placed.values()
	for prop in placed.keys(): _remove(prop)
	return items

func capture(w: Dictionary, book) -> void:
	w.magnets = MagnetHook.capture(stage)
	w.deployments = []
	for prop in placed:
		w.deployments.append([book.id(placed[prop]),prop.position])

func matches(w: Dictionary, bounds: Rect2) -> bool:
	if not MagnetHook.valid(stage,w.get("magnets",[])): return false
	for row in w.get("deployments",[]):
		if not bounds.has_point(row[1]): return false
	return true

func restore(w: Dictionary, book) -> void:
	clear()
	MagnetHook.restore(stage,w.get("magnets",[]))
	for row in w.get("deployments",[]): _add(book.pool[row[0]],row[1])
