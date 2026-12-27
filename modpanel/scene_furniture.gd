extends RefCounted

const Actors := preload("res://modpanel/scene_actors.gd")
const Furnishing := preload("res://pixel_top/furnishing.gd")
const Stool := preload("res://pixel_top/stool.gd")
const Art := preload("res://pixel_top/scene_art.gd")
const Fixture := preload("res://search_fixture.gd")
const Turret := preload("res://factory/restraint_turret.gd")
const TITLES := {
	"stool":"圆凳", "bed":"单人床", "service":"检修盖", "cart":"货物推车", "monitor-console":"监控台", "turret":"固定炮台",
	"workbench":"工具台", "sewing-bench":"缝纫台", "sorting-table":"整理桌", "reader-desk":"阅图桌", "robot-jig":"装配台",
	"motor-stand":"电机试台", "prototype":"样机台", "test-platform":"测试平台", "scale":"台秤", "salvage":"旧零件台",
	"packing-bench":"包装台", "tea-table":"茶几"
}
const ACTORS := ["bed","stool","turret"]

static func extent(stage, kind: String) -> Vector2:
	var floor_map = stage.get_node("Floor")
	match kind:
		"bed": return Vector2(48,22.5)
		"turret": return Vector2(16,16)
		"service": return floor_map.SERVICE_SIZE
		"sorting-table": return Vector2(32,20)*floor_map.PLAN_SCALE
		"tea-table": return Vector2(24,16)*floor_map.PLAN_SCALE
		"cart": return Fixture.SOLIDS.cart * 40.0 * stage.FIXTURE_SCALE
	var sizes: Array = floor_map.active_plan.furniture_sizes[kind]
	return Vector2(sizes[0],sizes[1])*floor_map.PLAN_SCALE

static func bounds(d: Dictionary) -> Rect2:
	return Rect2(d.a - d.size*0.5,d.size)

static func pin(d: Dictionary) -> Vector2:
	return d.a + d.normal * (absf(d.normal.dot(d.size))*0.5+0.5)

static func validate(rt, d: Dictionary, restoring: bool) -> String:
	var stage = rt.stage
	var floor_map = rt._floor()
	var encounter = stage.get_node("PatrolEncounter")
	d.size = extent(stage,d.kind)
	if d.kind == "cart":
		d.normal = Vector2.from_angle(d.angle).round()
	elif d.kind == "turret":
		d.radius = Turret.RANGE[encounter.alert.tier]
	var area := bounds(d)
	var margin := area.grow(2)
	if rt._door(margin) and not (restoring and d.kind=="stool"): return "请避开门口和门扇。"
	for p in [area.position,area.end,Vector2(area.end.x,area.position.y),Vector2(area.position.x,area.end.y),d.a]:
		if floor_map.location_at(p) in ["","出口","东侧出口"]: return "请把整个设施放在房间或环廊内。"
	for wall in floor_map.walls:
		if area.intersects(wall): return "设施占地与墙体重叠。"
	var prior: Dictionary = rt._entries.get(d.id,{})
	var old := Rect2()
	if not prior.is_empty(): old = bounds(prior)
	for other in stage.scene_solids:
		if other == old: continue
		if area.intersects(other): return "设施占地与已有家具重叠。"
	for prop in stage.scenery:
		if prop is Furnishing and prop.kind=="service" and prop.get_meta(&"scene_id",0)!=d.id and area.intersects(prop.survey_bounds()): return "请避开检修盖。"
	if not restoring:
		if area.grow(10).has_point(stage.player.position) or area.grow(10).has_point(stage.scene_origin): return "请避开角色和初始位置。"
		for unit in encounter.units:
			if is_instance_valid(unit) and area.grow(10).has_point(unit.global_position): return "请避开巡逻人员。"
		for drop in stage.get_node("GroundItems").get_children():
			if drop.item and margin.has_point(drop.position): return "请先移开地面物品。"
		if not old.has_point(d.a) and not rt._walkable(d.a): return "请选择可到达的空地。"
	for group in [stage.crevices, stage.ducts, stage.player.hook_sources, stage.mana_springs, stage.capture_arms, encounter.turrets]:
		for obj in group:
			if d.id and obj.get_meta(&"scene_id",0)==d.id: continue
			if area.grow(10).has_point(obj.global_position): return "请避开附近的设施。"
	if not restoring:
		for key in stage.traps.plates:
			if area.grow(9).has_point(Vector2(key)*32): return "请避开地板压板。"
		if stage.lines:
			for device in stage.lines.devices:
				if device.strip.grow(2).intersects(area,true): return "请避开绊线和红外线。"
	if d.kind=="cart" and d.enabled:
		var at := pin(d)
		var approach: Vector2 = at + d.normal*15
		if rt._door(Rect2(at,approach-at).abs().grow(6)) or rt._occupied(at,d.id,18) or (not old.has_point(approach) and not rt._walkable(approach)): return "低位挂钩前方需要空地，请更换方向。"
	if not restoring and d.kind not in ["service","stool"]:
		var open := 0
		for normal in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var pos: Vector2 = d.a+normal*(absf(normal.dot(d.size))*0.5+14)
			if not old.has_point(pos) and rt._walkable(pos): open += 1
		if open<2 and old != area: return "请为设施留出接近和绕行空间。"
		if old != area and d.kind not in ["bed","turret"]:
			# 与当前可达区域比较，防止大件家具封住唯一通道。角色可以翻越床面。
			var test: Array[Rect2] = stage.scene_solids.duplicate()
			if prior: test.erase(old)
			test.append_array(floor_map.walls)
			test.append(area)
			var reachable = rt.Access.new(floor_map,test,stage.scene_origin,stage.player.RIM_RADIUS)
			for exit in stage.get_node("Doors").get_children():
				for delta in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
					var point: Vector2 = exit.global_position+delta*16
					if not margin.grow(10).has_point(point) and rt._walkable(point) and not reachable.contains(point):
						return "这里会堵住通往房门的路线，请给通道留出空隙。"
			if rt._walkable(stage.player.position) and not reachable.contains(stage.player.position): return "请为角色保留通行空间。"
	return ""

static func spawn(rt, d: Dictionary) -> Node:
	var stage = rt.stage
	var node
	if d.kind in ["bed","turret"]:
		node = Actors.spawn(stage,d)
	elif d.kind == "cart":
		node = Fixture.new()
		node.prepare("cart",false)
		node.position = d.a
		node.scale = Vector2.ONE*stage.FIXTURE_SCALE
		node.overhead = true
		node.picture = Art.texture("cart.png")
		stage.add_child(node)
		if d.enabled:
			var hook = stage._mount_hook(pin(d),d.normal,1)
			hook.set_meta(&"scene_id",d.id)
			hook.quality = 1
			hook.remaining = d.value
			node.set_meta(&"scene_hook",hook)
			for cell in stage._cells_in(hook.survey_bounds().grow(stage.INFO_RANGE)): cell.scenery.append(hook)
	else:
		node = Stool.new() if d.kind=="stool" else Furnishing.new()
		node.kind = d.kind
		node.extent = d.size
		node.position = d.a
		node.collision_mask = 0
		node.collision_layer = 0 if d.kind=="service" else Furnishing.height_range(d.kind)
		node.add_to_group(&"survey_fixtures")
		if d.kind=="service":
			node.picture = rt._floor().service_art
		else:
			node.picture = Art.texture("furniture/"+d.kind+(".svg" if d.kind in ["sorting-table","monitor-console"] else ".png"))
		var sprite := Sprite2D.new()
		sprite.texture = node.picture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = d.size/node.picture.get_size()
		node.add_child(sprite)
		if d.kind=="stool":
			node.sprite = sprite
			stage.stools.append(node)
			node.shifted.connect(stage._stool_shifted.bind(node))
			node.shifted.connect(rt._seat_shifted.bind(node,d.id))
		elif d.kind!="service":
			var shape := RectangleShape2D.new()
			shape.size = d.size
			var body := CollisionShape2D.new()
			body.shape = shape
			node.add_child(body)
		else: node.z_index = 0
		stage.add_child(node)
		stage.move_child(node,stage.player.get_index())
	node.set_meta(&"scene_id",d.id)
	if d.kind not in ["bed","turret"]:
		stage.scenery.append(node)
		for cell in stage._cells_in(bounds(d).grow(stage.INFO_RANGE)): cell.scenery.append(node)
		for cell in stage._cells_in(bounds(d).grow(stage.player.Footprint.CONTACT_REACH)):
			if d.kind in Furnishing.TABLES: cell.corners.append(node)
			if d.kind=="service": cell.screws.append(node)
	if d.kind!="service": stage.scene_solids.append(bounds(d))
	return node

static func erase(rt, node, d: Dictionary) -> void:
	var stage = rt.stage
	if d.kind!="service": stage.scene_solids.erase(bounds(d))
	if d.kind in ["bed","turret"]:
		Actors.erase(stage,node)
		return
	if d.kind=="stool": stage.stools.erase(node)
	if node.has_meta(&"scene_hook"):
		var hook = node.get_meta(&"scene_hook")
		hook.release()
		stage.scenery.erase(hook)
		stage.player.hook_sources.erase(hook)
		for cell in stage._cells_in(hook.survey_bounds().grow(stage.INFO_RANGE)): cell.scenery.erase(hook)
		rt._discard(hook)
	for cell in stage._cells_in(bounds(d).grow(stage.INFO_RANGE)):
		cell.scenery.erase(node)
		if d.kind in Furnishing.TABLES: cell.corners.erase(node)
		if d.kind=="service": cell.screws.erase(node)
	stage.scenery.erase(node)
	rt._discard(node)
