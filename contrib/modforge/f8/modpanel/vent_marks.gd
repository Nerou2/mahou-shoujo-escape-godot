extends RefCounted

const Mode := preload("res://modpanel/availability.gd")
const Vent := preload("res://factory/wall_vent.gd")
const TINT := Color("#82eeff")
const INK := Color("#0a1c2a")

static var _stage_id := 0

static func bind(stage, value: bool) -> void:
	_stage_id = stage.get_instance_id() if value and Mode.allows_panel() and is_instance_valid(stage) else 0

static func enabled(stage) -> bool:
	return _stage_id != 0 and Mode.allows_panel() and is_instance_valid(stage) and stage.get_instance_id() == _stage_id and stage.is_inside_tree() and not stage.is_queued_for_deletion()

static func _valid(vent) -> bool:
	return is_instance_valid(vent) and vent is Vent and vent.is_inside_tree() and not vent.is_queued_for_deletion()

static func _room(vent: Vent) -> String:
	return vent.room if not vent.room.is_empty() else "未知区域"

static func discover_all(stage) -> int:
	if not Mode.allows_panel() or not is_instance_valid(stage) or not stage.is_inside_tree() or stage.is_queued_for_deletion(): return 0
	var count := 0
	# 存档按原生数组中相邻的两端记录线路，与地图上的配对编号无关。
	for pair in (stage.ducts.size() >> 1):
		var start: Vent = stage.ducts[pair * 2]
		var end: Vent = stage.ducts[pair * 2 + 1]
		if not _valid(start) or not _valid(end) or start.other != end or end.other != start: continue
		stage.remember_duct(pair)
		count += 1
	return count

static func entries(stage, panel_view := false) -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	if panel_view:
		if not Mode.allows_panel() or not is_instance_valid(stage) or not stage.is_inside_tree() or stage.is_queued_for_deletion(): return marks
	elif not enabled(stage): return marks
	# 每对只取一个端点参与排序。编号由实际坐标决定，与房名、发现顺序和节点编号无关。
	var pairs: Array[Vent] = []
	for vent in stage.ducts:
		if not _valid(vent) or not _valid(vent.other): continue
		var other: Vent = vent.other
		if other == vent or other.other != vent or other not in stage.ducts: continue
		if vent in pairs or other in pairs: continue
		pairs.append(vent if vent.global_position < other.global_position else other)
	pairs.sort_custom(func(a: Vent, b: Vent): return a.global_position < b.global_position)
	for i in pairs.size():
		for vent: Vent in [pairs[i], pairs[i].other]:
			marks.append({"id":i + 1, "position":vent.global_position, "room":_room(vent),
				"target":_room(vent.other), "vent":vent, "other":vent.other})
	return marks

static func tip(entry: Dictionary) -> String:
	if not _valid(entry.get("vent")) or not _valid(entry.get("other")): return ""
	return "管道 %d　%s（%s） → %s（%s）" % [entry.id, entry.room,
		"格栅已开" if entry.vent.opened else "格栅关闭", entry.target,
		"格栅已开" if entry.other.opened else "格栅关闭"]
