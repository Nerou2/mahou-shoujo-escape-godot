extends RefCounted

const Mode := preload("res://modpanel/availability.gd")

static func _live(node) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion()

static func discover_all(stage) -> int:
	if not Mode.allows_tools() or not _live(stage) or stage.get_tree().current_scene != stage: return 0
	if not stage.has_node("PatrolEncounter"): return 0
	var count := 0
	# 仅记录原生感知的发现状态，压板效果仍在踩中时抽取。
	var plates = stage.traps
	if _live(plates):
		var changed := false
		for cell in plates.plates:
			if plates.spent.has(cell): continue
			count += 1
			if plates.revealed.has(cell): continue
			plates.revealed[cell] = true
			changed = true
		if changed: plates.queue_redraw()
	if _live(stage.lines):
		for device in stage.lines.devices:
			if not is_instance_valid(device) or device.spent: continue
			count += 1
			device.scanned = true
	for arm in stage.capture_arms:
		if not _live(arm) or arm.hp <= 0 or arm.phase == arm.Phase.BROKEN: continue
		count += 1
		if arm.scanned: continue
		arm.scanned = true
		arm.queue_redraw()
	for door in stage.alarm_gates:
		var gate = stage.alarm_gates[door]
		if not _live(door) or not _live(gate) or gate.door != door: continue
		count += 1
		gate._scanned = true
	return count
