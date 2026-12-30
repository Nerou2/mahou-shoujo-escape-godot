extends Node2D

const Hook := preload("res://pixel_top/thin_hook.gd")
const Actor := preload("res://player/player.gd")
const Rooms := preload("res://factory/rooms.gd")
const Height := Hook.Height
const Inventory := Actor.Inventory
var anchors: Array[Array] = []
var wall_count := 0

# Sample unobstructed metal strips without consuming any map RNG. Anchor order is
# stable, so a save cannot use a free-form world position to bypass placement.
func install(stage, blocked: Array[Rect2]) -> void:
	var sites := Hook.wall_sites(stage.get_node("Floor"),blocked,Rooms.with("stock"))
	for room in sites:
		var choices: Array = sites[room]
		if choices.is_empty(): continue
		var step := maxi(1, choices.size() / 2)
		for i in range(step / 2, choices.size(), step):
			var point: Vector2 = choices[i][0]
			if anchors.any(func(other): return point.distance_squared_to(other[0]) < 80.0 ** 2): continue
			anchors.append([point, choices[i][1], 7])
	wall_count = anchors.size()
	for cabinet in stage.containers:
		if cabinet.table or cabinet.kind not in ["locker-low","locker-tall","safe"]: continue
		for side in [Vector2.LEFT, Vector2.RIGHT]:
			var normal: Vector2 = (cabinet.global_transform.basis_xform(side)).normalized()
			var at: Vector2 = cabinet.to_global(side * cabinet.solid_bounds.size.x * 0.5) + normal
			anchors.append([at, normal, int(cabinet.collision_layer) & 7])
	queue_redraw()

func _draw() -> void:
	for i in wall_count:
		var site := anchors[i]
		draw_set_transform(site[0],Vector2.DOWN.angle_to(site[1]))
		draw_rect(Rect2(-9,-5,18,6),Color("#202d41"))
		draw_rect(Rect2(-8,-4,16,4),Color("#809eaf"))
		draw_rect(Rect2(-7,-4,14,1),Color("#d2e9ef"))
		for x in [-6,5]: draw_rect(Rect2(x,-3,1,2),Color("#364961"))
		draw_rect(Rect2(-3,-2,6,2),Color("#abead7"))

static func _spot(stage, slot: int) -> Array:
	var actor: Actor = stage.player
	var plates = stage.magnet_plates
	var order := [Height.HIGH,Height.MEDIUM,Height.LOW] if actor.posture == Actor.Posture.STANDING else [Height.MEDIUM,Height.LOW,Height.HIGH]
	if actor.posture in [Actor.Posture.SITTING,Actor.Posture.SUPINE]: order = [Height.LOW,Height.MEDIUM,Height.HIGH]
	if slot == Inventory.Slot.FEET: order = [Height.LOW]
	var best: Array = []
	var distance := INF
	for i in plates.anchors.size():
		var site: Array = plates.anchors[i]
		var at: Vector2 = site[0]
		var normal: Vector2 = site[1]
		var delta := actor.global_position - at
		if delta.dot(normal) < 0 or delta.length_squared() >= distance: continue
		if delta.length_squared() > Actor.Footprint.CONTACT_REACH ** 2: continue
		if not stage.get_node("RoomSight").clear_between(actor.global_position,at + normal): continue
		if actor.hook_sources.any(func(h):return h.global_position.distance_squared_to(at) < 12.0 ** 2): continue
		if stage.deployments.placed.keys().any(func(p):return p.survey_bounds().grow(4).has_point(at)): continue
		for height in order:
			if site[2] & height and actor.reaches_height(slot,height,at):
				best = [i,height,2]
				distance = delta.length_squared()
				break
	return best

static func place(stage, slot: int) -> bool:
	var actor: Actor = stage.player
	var bag := actor.inventory
	var item := bag.item_at(slot)
	if not item or item.supply_id != &"magnet_hook": return false
	var feet := slot == Inventory.Slot.FEET
	if slot in [bag.handle_slot,bag.bell_hand]: return stage._blocked("该栏不可用")
	if feet:
		if actor.body.toe_rank < 1: return stage._blocked("用脚安装需要「足趾灵活」")
		if not bag.can_use_slot(slot,true) or actor.body.covered_by_suit(&"toes"): return stage._blocked("脚趾受限")
	elif not Inventory.is_hand(slot) or not bag.can_use_slot(slot):
		return stage._blocked("请用手拿住磁力钩" if not actor.body.toe_rank else "请用手或脚拿住磁力钩")
	elif actor.body.palm_finger_count or Actor.Body.K9.no_hands(actor.body):
		return stage._blocked("手掌或手指受限")
	if actor.in_jump() or actor.posture_target >= 0: return stage._blocked("先稳住身体")
	var spot := _spot(stage,slot)
	if spot.is_empty(): return stage._blocked("脚够不到低位安装点" if feet else "请靠近墙上钢板或金属柜侧面")
	bag.remove_at(slot)
	_attach(stage,spot)
	actor.report_action("已装上磁力钩 · %s位" % Actor.Item.HEIGHT_NAMES[spot[1]],&"info",item.icon)
	return true

static func _attach(stage,row: Array) -> void:
	var site: Array = stage.magnet_plates.anchors[row[0]]
	var hook: Hook = stage._mount_hook(site[0],site[1],row[1],true)
	hook.set_meta(&"plate",row[0])
	hook.remaining = row[2]
	for cell in stage._cells_in(hook.survey_bounds().grow(stage.INFO_RANGE)): cell.scenery.append(hook)
	hook.broken.connect(_detach.bind(stage,hook),CONNECT_ONE_SHOT)

static func _detach(stage, hook: Hook) -> void:
	hook.release()
	if stage._nearby_target == hook: stage._nearby_target = null
	for cell in stage._cells_in(hook.survey_bounds().grow(stage.INFO_RANGE)): cell.scenery.erase(hook)
	stage.player.hook_sources.erase(hook)
	stage.scenery.erase(hook)
	stage.remove_child(hook)
	hook.queue_free()

static func capture(stage) -> Array:
	var rows := []
	for hook in stage.player.hook_sources:
		if hook.quality == Hook.MAGNETIC:
			rows.append([hook.get_meta(&"plate"),hook.mount_height,int(hook.remaining)])
	return rows

static func restore(stage, rows: Array) -> void:
	for row in rows: _attach(stage,row)

static func clear(stage) -> void:
	for hook in stage.player.hook_sources.duplicate():
		if hook.quality == Hook.MAGNETIC: _detach(stage,hook)

static func valid(stage, rows) -> bool:
	if not rows is Array or rows.size() > 1: return false
	for row in rows:
		if not row is Array or row.size() != 3 or not row[0] is int or not row[1] is int or not row[2] is int: return false
		if row[0] < 0 or row[0] >= stage.magnet_plates.anchors.size(): return false
		if row[1] not in [Height.LOW, Height.MEDIUM, Height.HIGH] or not (stage.magnet_plates.anchors[row[0]][2] & row[1]): return false
		if row[2] not in [1,2]: return false
	return true
