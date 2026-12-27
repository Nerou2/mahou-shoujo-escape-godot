extends RefCounted

const Bed := preload("res://factory/bed.gd")
const Stool := preload("res://pixel_top/stool.gd")
const Turret := preload("res://factory/restraint_turret.gd")
const PARKED := &"scene_disabled_hp"

static func spawn(stage, d: Dictionary) -> Node:
	if d.kind == "bed":
		var cot := Bed.new()
		cot.set_meta(&"scene_id",d.id)
		cot.kind = 6
		cot.footprint = stage.bed.footprint
		cot.custom_art = stage.bed.custom_art
		cot.texture_filter = stage.bed.texture_filter
		cot.position = d.a
		if cot.footprint.y > cot.footprint.x: cot.rotation = PI * 0.5
		# 与原生床相同，床沿按角色轮廓的覆盖率判定，不能用实心矩形挡住上床动作。
		cot.collision_layer = 0
		cot.collision_mask = 0
		stage.get_node("Equipment").add_child(cot)
		stage.player.scene_beds.append(cot)
		stage.player.corner_sources.append(cot)
		_refresh_ground(stage,cot)
		return cot
	var e = stage.get_node("PatrolEncounter")
	var mount: Turret = e._mount_turret(d.a,false,d.id)
	e.enemies = e.units + e.turrets
	mount.apply_alert(e.alert.tier)
	var hp := clampi(roundi(float(d.get("hp",Turret.HEALTH))),0,Turret.HEALTH)
	if d.get("enabled",true):
		mount.health = hp if hp else Turret.HEALTH
	else:
		mount.set_meta(PARKED,hp)
		mount.health = 0
	mount._sync_collision()
	mount.queue_redraw()
	e.queue_redraw()
	return mount

static func _refresh_ground(stage, cot: Bed) -> void:
	for ground in stage.get_node("GroundItems").get_children():
		if not ground.item or not ground.settled or not ground._support_height.is_valid(): continue
		if cot.bounds.has_point(cot.to_local(ground.global_position)):
			ground.item.height = ground._support_height.call(ground.global_position)
			ground.queue_redraw()

static func busy(stage, node) -> bool:
	if node is Stool: return stage.player.seat == node
	if node is Bed: return node.on_surface or node.transferring
	return false

static func erase(stage, node) -> void:
	var p = stage.player
	if node is Bed:
		if p.bed == node: p.clear_bed_contact()
		p.corner_sources.erase(node)
		p.scene_beds.erase(node)
		_refresh_ground(stage,node)
	elif node is Turret:
		var e = stage.get_node("PatrolEncounter")
		e.turrets.erase(node)
		e.enemies = e.units + e.turrets
		node.rounds.clear()
		node.health = 0
		node.collision_layer = 0
		node.disengage()
		e.queue_redraw()
	stage.perception.known.erase(node)
	stage.perception.sensed.erase(node)
	node.get_parent().remove_child(node)
	node.queue_free()

static func capture(stage, node, d: Dictionary) -> void:
	var p = stage.player
	if node is Bed:
		d.on_bed = p.bed == node and node.on_surface
		d.transferring = p.bed == node and node.transferring
		if d.transferring:
			d.bed_motion = {"elapsed":node.elapsed,"retreat":node.retreat,"direction":node.travel_direction}
	elif node is Stool:
		d.a = node.global_position
		d.seated = p.seat == node
		d.on_stool = d.seated and p.on_stool
	elif node is Turret:
		d.hp = float(node.get_meta(PARKED,node.health))
		d.enabled = node.health > 0
		d.radius = node.view_distance
		var state := {}
		for key in Turret.SAVE_FIELDS:
			state[key] = node.get(key)
		d.turret_state = state.duplicate(true)

static func restore(stage, node, d: Dictionary) -> void:
	var p = stage.player
	if node is Turret:
		var state = d.get("turret_state")
		if not Turret.valid_snapshot(state,node.encounter.alert.security_stage): return
		if state.health != node.health: return
		for key in Turret.SAVE_FIELDS:
			if state.has(key): node.set(key,state[key])
		node.restore_flight(state)
		node.queue_redraw()
		return
	if p.seat or p.bed.on_surface or p.bed.transferring: return
	if node is Stool:
		if d.get("seated") != true: return
		var sitting: bool = d.get("on_stool") == true
		if sitting:
			if p.posture != p.Posture.SITTING or not p.global_position.is_equal_approx(node.global_position): return
		elif not node.overlaps_body(p.marker): return
		p.attach_seat(node,sitting)
	elif node is Bed:
		var on_top: bool = d.get("on_bed") == true
		var moving: bool = d.get("transferring") == true
		if not moving and not on_top: return
		var cover: float = node.coverage(p.global_position,p.marker.global_rotation,p.posture)
		if moving:
			var motion = d.get("bed_motion")
			if not motion is Dictionary or not motion.get("elapsed") is float or not is_finite(motion.elapsed): return
			if not motion.get("retreat") is Vector2 or motion.retreat.distance_to(p.global_position) > 1.0 or not motion.retreat.is_finite(): return
			if not motion.get("direction") is Vector2 or not motion.direction.is_normalized() or absf(cover-0.5)>0.05: return
			node.retreat = motion.retreat
			node.elapsed = clampf(motion.elapsed,0.0,node.duration(p))
			node.travel_direction = motion.direction
			node.transferring = true
		elif cover < 0.5-Bed.HALF_EPSILON: return
		p.bed = node
		node.on_surface = on_top
	p.inventory.apply_posture(p._held_heights())
