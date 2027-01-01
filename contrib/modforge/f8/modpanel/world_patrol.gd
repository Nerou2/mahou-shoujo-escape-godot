extends RefCounted

const Mode := preload("res://modpanel/availability.gd")
const Patrol := preload("res://factory/patrol.gd")

static func visible_unit(unit) -> bool:
	return is_instance_valid(unit) and not unit.is_queued_for_deletion() and not unit.defeated_hidden()

static func reject(stage, unit, at: Vector2) -> String:
	if not Mode.allows_tools() or not is_instance_valid(stage) or stage.is_queued_for_deletion() or stage.escaped:
		return "当前对局已结束。"
	var encounter = stage.get_node("PatrolEncounter")
	if not visible_unit(unit) or unit not in encounter.enemies: return "该敌人已离开地图。"
	if unit.kind == Patrol.Kind.TURRET: return "固定炮台不能移动。"
	if unit.health <= 0: return "停机中的敌人不能移动。"
	if unit == encounter._carrier or unit.mode == Patrol.Mode.ESCORT: return "请等押送结束后再移动。"
	var floor_node = stage.get_node("Floor")
	if not at.is_finite() or not Rect2(floor_node.view_bounds()).has_point(at) or floor_node.location_at(at) in ["", "东侧出口", "出口"]:
		return "请在房间或走廊内选择落点。"
	var radius: float = unit.hull_radius + unit.safe_margin
	if at.distance_to(stage.player.global_position) < radius + 10.0: return "落点太靠近角色。"
	for other in encounter.enemies:
		if visible_unit(other) and other != unit and at.distance_to(other.global_position) < radius + other.hull_radius + 1.0:
			return "落点已有敌人。"
	for door in stage.new_doors:
		if is_instance_valid(door) and door.survey_bounds().abs().grow(radius).has_point(at):
			return "请避开门槛。"
	for group in [stage.containers, stage.scenery]:
		for obj in group:
			if is_instance_valid(obj) and obj is CollisionObject2D and obj.collision_layer and obj.survey_bounds().abs().grow(radius).has_point(at):
				return "落点有家具或障碍物。"
	if stage.bed.bounds.grow(radius).has_point(stage.bed.to_local(at)) or not encounter.grid_for(unit).can_stand(at):
		return "墙壁或障碍物挡住了落点。"
	return ""

static func relocate(stage, unit, at: Vector2) -> String:
	var error := reject(stage, unit, at)
	if not error.is_empty(): return error
	# 清掉旧坐标处未完成的攻击和寻路，保留本局巡逻路线、增援身份及控制模式。
	unit.disengage()
	unit.pickup_target = null
	unit.pickup_elapsed = 0.0
	unit.global_position = at
	unit.velocity = Vector2.ZERO
	unit._leave_route()
	unit._distance = unit._return_offset(unit._route.get_closest_offset(unit.position - unit._start))
	unit._travel_frame = -2
	unit._blocked_time = 0.0
	unit._travel_origin = at
	unit._pursuit_goal = Vector2.INF
	unit._detour_left = 0.0
	unit.visible = unit.sight.can_see(at, false, true)
	unit._sync_beam()
	unit.queue_redraw()
	unit.status_changed.emit()
	return "已移动%s至 %s    %.1f, %.1f" % [unit.title, stage.get_node("Floor").location_at(at), at.x, at.y]
