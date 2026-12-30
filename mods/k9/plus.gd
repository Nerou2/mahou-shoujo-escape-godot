extends RefCounted

const C = preload("res://mods/k9/catalog.gd")
const FLOOR := 1.0
const HOOK_COST := 2.0
const FRONT := &"armbinder"
const HIND := &"thigh_root"

static func is_plus(item) -> bool:
	return item != null and item.k9_spec == C.PLUS

# No extra save flag: patrol tightening can put both tracks above the floor.
static func ready(item) -> bool:
	return is_plus(item) and minf(item.durability,item.slip_durability) <= FLOOR

static func protect(item) -> void:
	if not is_plus(item): return
	item.max_durability = maxf(FLOOR,item.max_durability)
	item.slip_max_durability = maxf(FLOOR,item.slip_max_durability)
	item.durability = maxf(FLOOR,item.durability)
	item.slip_durability = maxf(FLOOR,item.slip_durability)

static func target(slot: StringName) -> Dictionary:
	if slot == FRONT:
		return {"profile": &"forearm", "back": false, "anchor": Vector2(348,841), "radius": 20.0}
	if slot == HIND:
		return {"profile": &"thigh", "back": false, "anchor": Vector2(331,1255), "radius": 20.0}
	return {}

static func has_live_low(actor) -> bool:
	for hook in actor.hook_sources:
		if is_instance_valid(hook) and hook.mount_height == hook.Height.LOW and hook.remaining > 0.0: return true
	return false

static func hint(actor, slot: StringName, item) -> String:
	if not ready(item):
		return "挣扎或滑脱降至 1 点，再用推车低位钩" + ("（需解锁）" if item.has_lock else "")
	if item.has_lock: return "已松开 · 先解锁，再用推车低位钩"
	var facing := "面向" if slot == FRONT else "背对"
	return "已松开 · 坐、蹲或爬行，" + facing + ("推车低位钩" if has_live_low(actor) else "推车断钩底座")

static func can_finish(hook, actor, slot: StringName) -> bool:
	if hook.mount_height != hook.Height.LOW or slot not in [FRONT,HIND]: return false
	var item = actor.body.effective_binding_at(slot)
	if not ready(item) or item.has_lock or actor.body.covered_for_tools(slot): return false
	if actor.k9_prone or actor.locked or actor.posture_target >= 0 or actor.capture_arm: return false
	if actor.posture not in [actor.Posture.SITTING,actor.Posture.CROUCHING,actor.Posture.SUPINE]: return false
	if hook._attached or actor.zipper_hook or hook._busy(actor): return false
	if (actor.global_position - hook.global_position).dot(hook.inward) < 0.0: return false
	var point: Vector2 = hook.interaction_point()
	if actor.global_position.distance_squared_to(point) > actor.Footprint.CONTACT_REACH ** 2: return false
	var local: Vector2 = actor.marker.to_local(point)
	if absf(local.y) < absf(local.x) or is_zero_approx(local.y): return false
	if (local.y < 0.0) != (slot == FRONT): return false
	# A broken base can catch a loose paw only when all low hooks have snapped.
	return hook.remaining > 0.0 or not has_live_low(actor)

static func candidate(hook, actor) -> StringName:
	if hook.mount_height == hook.Height.LOW:
		for slot in [FRONT,HIND]:
			if can_finish(hook,actor,slot): return slot
	return &""

static func finish(hook, actor, slot: StringName) -> bool:
	if not can_finish(hook,actor,slot): return false
	var item = actor.body.binding_at(slot)
	if not actor.body._remove_binding(slot,&"removed"): return false
	var brief: String = item.display_name + "脱落"
	actor.report_action("借低位挂钩卸下了" + item.display_name, &"open", item, brief)
	if not hook.spend(actor,HOOK_COST):
		hook._show_feedback(hook.Feedback.Cue.CATCH,actor.global_position)
	return true
