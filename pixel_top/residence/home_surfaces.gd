extends StaticBody2D

const Actor := preload("res://player/player.gd")
const Art := preload("res://pixel_top/residence/interior.gd")
const Surface := preload("res://pixel_top/borrow_surface.gd")
const Height := Surface.Height
const LOW_MID := Height.LOW | Height.MEDIUM
const FULL := LOW_MID | Height.HIGH

class Face:
	var bounds: Rect2
	var heights: int
	var kind: int
	var point: Vector2

	func _init(area: Rect2, levels: int, effect: int) -> void:
		bounds = area
		heights = levels
		kind = effect

var _actor: Actor
var _faces: Array[Face] = []
var _near: Array[Face] = []
var _origin := Vector2.INF
var _ray: PhysicsRayQueryParameters2D

func _init(actor: Actor) -> void:
	_actor = actor
	_ray = PhysicsRayQueryParameters2D.create(Vector2.ZERO,Vector2.ZERO,Height.LOW,[actor.get_rid()])
	for wall: Rect2 in Art.WALLS:
		_faces.append(Face.new(wall,FULL,Surface.PAD))
	_faces.append(Face.new(Art.SOFA,LOW_MID,Surface.PAD))
	_faces.append(Face.new(Art.LOW_TABLE,Height.LOW,Surface.EDGE))
	for table: Rect2 in Art.COUNTERS + [Art.DESK,Art.DESK_RETURN,Art.PRACTICE_DESK,Art.VANITY,Art.DINING,Art.BUFFET]:
		_faces.append(Face.new(table,Height.MEDIUM,Surface.EDGE))
	for cabinet: Rect2 in [Art.WARDROBE,Art.COAT_CLOSET,Art.RECORDS,Art.SHOE_CABINET,Art.STORAGE,Art.NIGHTSTAND]:
		var levels := FULL if cabinet in [Art.WARDROBE,Art.COAT_CLOSET,Art.RECORDS] else LOW_MID
		for x in [cabinet.position.x,cabinet.end.x]:
			for y in [cabinet.position.y,cabinet.end.y]:
				_faces.append(Face.new(Rect2(x,y,0,0),levels,Surface.EDGE))

func has_surface_nearby() -> bool:
	# Only the nearest points on fixed geometry survive a pose, turn or equipment change.
	var at := _actor.global_position
	if at != _origin:
		_origin = at
		_near.clear()
		for face in _faces:
			face.point = at.clamp(face.bounds.position,face.bounds.end)
			if at.distance_squared_to(face.point) <= Actor.Footprint.CONTACT_REACH ** 2:
				_near.append(face)
	return not _near.is_empty()

func surface_bonus(part: StringName, item: Actor.Body.Binding) -> Vector2i:
	if not item or not has_surface_nearby(): return Vector2i.ZERO
	var contacts := 0
	_ray.from = _origin
	for face in _near:
		if contacts & (1 << face.kind): continue
		if not _actor.environment_contact(part,face.point,face.heights): continue
		# All furniture shares this body. Stop just before the contact instead of
		# excluding the body, so a nearer cabinet or a moving door still blocks it.
		_ray.to = face.point.move_toward(_origin,0.01)
		if get_world_2d().direct_space_state.intersect_ray(_ray).is_empty():
			contacts |= 1 << face.kind
	return Surface.bonus(_actor,item,contacts)

func has_water_nearby() -> bool:
	return false

func water_contact(_part: StringName) -> bool:
	return false
