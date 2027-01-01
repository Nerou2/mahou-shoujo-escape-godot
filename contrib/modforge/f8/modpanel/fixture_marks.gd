extends RefCounted

const Mode := preload("res://modpanel/availability.gd")
const Sites := preload("res://factory/map_landmarks.gd")
const Catalog := preload("res://modpanel/map_catalog.gd")
const Door := preload("res://factory/openable.gd")
const Reader := preload("res://factory/card_reader.gd")
const REFRESH_MS := 250

static var _owner := 0
static var _until := 0
static var _known_count := 0
static var _cache: Array[Dictionary] = []

static func invalidate(stage) -> void:
	if not is_instance_valid(stage) or stage.get_instance_id() == _owner:
		_cache = []
		_owner = 0
		_until = 0

static func entries(stage, refresh := false) -> Array[Dictionary]:
	if not Mode.allows_panel() or not is_instance_valid(stage) or not stage is Node: return []
	if not stage.is_inside_tree() or not stage.is_node_ready() or stage.is_queued_for_deletion(): return []
	if not stage.has_method("_relocate_player") or not stage.has_node("Player/BodyParts"): return []
	var tree: SceneTree = stage.get_tree()
	if stage != tree.current_scene: return []
	var panel = tree.root.get_node_or_null("ModPanel")
	if not panel or not panel.module("world"): return []
	var now := Time.get_ticks_msec()
	var count: int = stage.perception.known.size()
	if not refresh and stage.get_instance_id() == _owner and count == _known_count and now < _until:
		return _cache
	# 大小地图共享一批补充标记，不查找物品、敌人或未发现的家具。
	var marks: Array[Dictionary] = []
	_fixtures(stage,marks)
	_hazards(stage,marks)
	_owner = stage.get_instance_id()
	_known_count = count
	_until = now + REFRESH_MS
	_cache = marks
	return marks

static func _mark(ref, position: Vector2, label: String, kind: String, state: String, code := "active") -> Dictionary:
	return {"id":kind+":"+str(ref.get_instance_id()), "position":position, "ref":ref, "label":label,
		"kind":kind, "tip":label + (" · "+state if state else ""), "code":code, "path":PackedVector2Array()}

static func _fixtures(stage, marks: Array[Dictionary]) -> void:
	var catalog := Catalog.new()
	for obj in stage.perception.known:
		if typeof(obj)!=TYPE_OBJECT or not is_instance_valid(obj) or not obj is Node2D or obj.is_queued_for_deletion(): continue
		if not obj.is_in_group(&"survey_fixtures") or not stage.is_ancestor_of(obj): continue
		# 原生地图已标注箱柜、墙缝、通风口与尚可使用的挂钩和魔力漩涡。
		if stage.landmarks.sites.has(obj) and Sites.kind(obj) != Sites.Kind.NONE: continue
		var pos: Vector2 = obj.global_position
		if obj == stage.bed:
			marks.append(_mark(obj,(obj.global_transform*obj.bounds).get_center(),"单人床","bed","转移中" if obj.transferring else "休息设施"))
		elif obj is Catalog.Stool:
			var occupied: bool = stage.player.on_stool and stage.player.seat == obj
			marks.append(_mark(obj,pos,"凳子","stool","正在使用" if occupied else "空闲"))
		elif obj is Sites.Spring and obj.remaining <= 0:
			marks.append(_mark(obj,pos,obj.title(),"spring","已耗尽","empty"))
		elif obj is Sites.Hook and obj.remaining <= 0:
			var height := str(Catalog.Item.HEIGHT_NAMES.get(obj.mount_height,"?"))
			marks.append(_mark(obj,pos,"细挂钩","hook",height+"位 · 已断裂","spent"))
		elif obj is Door and obj in stage.new_doors:
			var label: String = stage.new_doors[obj]
			if obj == stage.cell_gate: label += " · 牢门"
			var status := catalog._door_state(obj)
			if stage.lines and stage.lines.locks.has(obj): status += " · 临时封锁"
			if obj is Catalog.Access and obj in stage.alarm_gates:
				var scanner = stage.alarm_gates[obj]
				if scanner._scanned:
					status += " · 安检警报 +%d\n%s" % [scanner.penalty,scanner.summary()]
			marks.append(_mark(obj,pos,label,"access" if obj is Catalog.Access else "door",status,catalog._door_code(obj)))
		elif obj is Reader:
			var room := str(obj.get_parent().get_meta(&"room",""))
			marks.append(_mark(obj,pos,room+"读卡器","reader",""))
		elif obj is Catalog.Furnishing or (obj is Sites.Fixture and not obj.searchable):
			var detail: Array = stage.describe_fixture(obj,false)
			if detail.size()>=2: marks.append(_mark(obj,pos,detail[0],obj.kind,detail[1]))

static func _hazards(stage, marks: Array[Dictionary]) -> void:
	for arm in stage.capture_arms:
		if not is_instance_valid(arm) or arm.is_queued_for_deletion() or not arm.scanned: continue
		var broken: bool = arm.hp<=0 or arm.phase==arm.Phase.BROKEN
		var state: String = "已损坏" if broken else ["待机","瞄准","伸出","抓取","收回","冷却"][arm.phase]
		marks.append(_mark(arm,arm.global_position,"机械臂","arm",state+" · 生命 %.1f" % arm.hp,"spent" if broken else "active"))
	var traps = stage.traps
	if traps:
		for cell in traps.revealed:
			if not traps.plates.has(cell) or traps.spent.has(cell): continue
			var row := _mark(traps,Vector2(cell)*traps.GRID,"地板陷阱","plate","待触发 · 效果随机")
			row.id += ":%d:%d" % [cell.x,cell.y]
			marks.append(row)
	if not stage.lines: return
	for device in stage.lines.devices:
		if not device.scanned: continue
		var state := "已失效" if device.spent else ("检测中" if stage.lines.active(device) else "间歇中")
		if device.cooldown>0: state = "冷却 %.1f 秒" % device.cooldown
		state = ["低位","低位","中位","高位"][device.kind]+" · "+state
		var row := _mark(device,device.strip.get_center(),device.title,"infrared" if device.kind else "line",state,"spent" if device.spent else "active")
		row.path = PackedVector2Array([device.strip.position,device.strip.end])
		marks.append(row)
