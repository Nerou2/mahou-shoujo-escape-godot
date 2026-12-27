extends RefCounted

const Access := preload("res://modpanel/access.gd")
const Contact := preload("res://player/body_contact.gd")
const Inventory := preload("res://player/inventory.gd")

static func enabled() -> bool:
	return Access.enabled_for("scene")

# 按未受缚的手臂计算可触范围，沿用角色当前姿势、支撑面和身体轮廓。
static func hand_reaches(actor, point: Vector2, height: int, crouch := false) -> bool:
	if not enabled(): return false
	var offset: Vector2 = actor.marker.global_transform.affine_inverse().basis_xform(point - actor.marker.global_position)
	var reach: float = actor.marker.radius_toward(actor.posture, point - actor.global_position) + actor.HAND_EXTENSION[0]
	if offset.length() > reach and not is_equal_approx(offset.length(),reach): return false
	var heights := Contact.heights(&"hand",actor.posture,0)
	if actor.on_stool and actor.posture == actor.Posture.SITTING:
		heights = Contact.heights(&"hand",actor.Posture.STANDING,0) & ~Contact.HIGH
	else:
		heights = actor.supported_heights(heights)
	if crouch:
		if actor.step.active or height != actor.support_height(): return false
	elif not (heights & height): return false
	return Contact.in_area(&"hand",actor.posture,offset,false)

static func tool_reaches(actor, slot: int, point: Vector2, height: int) -> bool:
	if actor.inventory.can_use_slot(slot) and actor.reaches_height(slot,height,point): return true
	return Inventory.is_hand(slot) and hand_reaches(actor,point,height)
