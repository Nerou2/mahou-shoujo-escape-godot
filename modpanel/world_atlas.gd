extends RefCounted

const LAYERS := ["interact","box","door","vent","item","enemy","player"]
const INK := Color("#0b1420")
const LIGHT := Color("#f2f6fc")
const AQUA := Color("#63f2d4")
const RED := Color("#ff8877")
const FONT_SIZE := 14
var scene_id := 0
var tool := "browse"
var selected := ""
var data := {}
var filters := {}
var area := Rect2()
var destination := Vector2.INF
var _marks: Array[Dictionary] = []
var _labels: Array[Dictionary] = []
var _title_rects: Array[Rect2] = []
var _room_names := {}
var _tag_ids := {}

func configure(catalog: Dictionary, options: Dictionary, choice: String, mode: String, id: int) -> void:
	if id != scene_id or filters != options:
		_marks.clear()
		_labels.clear()
		_tag_ids.clear()
	data = catalog
	filters = options.duplicate()
	selected = choice
	tool = mode
	scene_id = id

func rectangle(view, start: Vector2, finish: Vector2) -> Rect2:
	var a: Vector2 = view.unproject(start)
	var b: Vector2 = view.unproject(finish.clamp(Vector2.ZERO,view.size))
	return Rect2(a,b-a).abs().intersection(view.stage.get_node("RoomSight").memory.bounds)

func hits(view, pixel: Vector2) -> Array:
	var matches := {}
	var by_id: Dictionary = data.get("by_id",{})
	for label in _labels:
		if label.rect.has_point(pixel) and by_id.has(label.id): matches[label.id] = -1.0
	for mark in _marks:
		if not by_id.has(mark.id) or matches.has(mark.id): continue
		var distance: float = pixel.distance_squared_to(mark.pos)
		if distance > 81.0 and mark.rect.has_area() and mark.rect.has_point(pixel): distance = 100.0
		for i in range(1,mark.path.size()):
			var closest := Geometry2D.get_closest_point_to_segment(pixel,mark.path[i-1],mark.path[i])
			var d := pixel.distance_squared_to(closest)
			if d <= 16.0: distance = minf(distance,84.0 + d)
		if distance <= 100.0: matches[mark.id] = distance
	var ids := matches.keys()
	ids.sort_custom(func(a,b): return matches[a] < matches[b] if matches[a]!=matches[b] else a < b)
	return ids

func describe(view, pixel: Vector2) -> String:
	var at: Vector2 = view.unproject(pixel)
	var room: String = view.stage.get_node("Floor").location_at(at)
	var known: bool = view.stage.get_node("RoomSight").memory.knows(at)
	var text := "%s    X %.1f    Y %.1f" % [room if room else "地图外",at.x,at.y]
	if room: text += "    已探索" if known else "    未探索"
	var ids := hits(view,pixel)
	if not ids.is_empty():
		var row: Dictionary = data.by_id[ids[0]]
		text += "    " + row.name
		if ids.size()>1: text += " 等 %d 项" % ids.size()
		elif row.state: text += " · " + row.state
	return text

func _screen(view, bounds: Rect2) -> Rect2:
	return Rect2(view.project(bounds.position),bounds.size * view._scale)

func _terrain(view, memory) -> void:
	var gap := 100.0
	while gap * view._scale < 42: gap *= 2
	var step: float = gap * view._scale
	var color := Color("#19293a")
	var x: float = fposmod(view._offset.x,step)
	var y: float = fposmod(view._offset.y,step)
	while x < view.size.x:
		view.draw_line(Vector2(x,0),Vector2(x,view.size.y),color)
		x += step
	while y < view.size.y:
		view.draw_line(Vector2(0,y),Vector2(view.size.x,y),color)
		y += step
	for room in data.get("rooms",[]): view._area(room.bounds,room.color)
	if filters.get("survey",true): _survey(view,memory)
	for wall in view.stage.get_node("Floor").walls: view._area(wall,Color("#92a9bc"))

# 每个屏幕像素行只采样一次原版探索记录，合并相同的相邻行。
func _survey(view, memory) -> void:
	var rect := _screen(view,memory.bounds)
	var visible := rect.intersection(Rect2(Vector2.ZERO,view.size))
	if not visible.has_area() or memory._rows.is_empty(): return
	var sx: float = rect.size.x / memory.image.get_width()
	var sy: float = memory._rows.size() / rect.size.y
	var start := roundi(visible.position.y)
	var end := roundi(visible.end.y)
	var spans := PackedInt32Array()
	for y in range(start,end + 1):
		var row: PackedInt32Array = memory._rows[clampi(floori((y+.5-rect.position.y)*sy),0,memory._rows.size()-1)] if y < end else PackedInt32Array()
		if row == spans: continue
		for i in range(0,spans.size(),2):
			var left := roundf(rect.position.x+sx*spans[i])
			var right := roundf(rect.position.x+sx*spans[i+1])
			if right > left: view.draw_rect(Rect2(left,start,right-left,y-start),Color("#44d7b646"))
		spans = row
		start = y

func _visible(row: Dictionary) -> bool:
	if not filters.get(row.category,true): return false
	var facility: String = filters.get("facility","")
	return row.category!="interact" or facility.is_empty() or row.facility==facility

func _color(row: Dictionary) -> Color:
	match row.get("code",""):
		"spent","open","empty": return Color("#9db3bf")
		"locked": return RED
	return row.color

func _symbol(view, row: Dictionary, p: Vector2, r: float) -> void:
	var c := _color(row)
	match row.category:
		"player","item","vent":
			view.draw_circle(p,r+1.2,INK,true,-1,true)
			view.draw_circle(p,r,c,true,-1,true)
			if row.category=="player":
				view.draw_circle(p,r*.4,INK,true,-1,true)
				view.draw_line(p,p+Vector2.UP.rotated(view.stage.player.marker.global_rotation)*(r+6),LIGHT,1.6,true)
			elif row.category=="vent":
				for dy in [-1,1]:
					view.draw_line(p+Vector2(-.65*r,dy),p+Vector2(.65*r,dy),INK,1)
		"enemy","interact":
			var poly := PackedVector2Array([p+Vector2(0,-r-1),p+Vector2(r+1,0),p+Vector2(0,r+1),p+Vector2(-r-1,0)])
			if row.category=="enemy": poly = PackedVector2Array([p+Vector2(0,-r-1),p+Vector2(r+1,r),p+Vector2(-r-1,r)])
			view.draw_colored_polygon(poly,c)
			poly.append(poly[0])
			view.draw_polyline(poly,INK,1.1,true)
		"door","box":
			var half := Vector2(r,r*.65 if row.category=="door" else r)
			var rect := Rect2(p-half,half*2)
			view.draw_rect(rect,c)
			view.draw_rect(rect,INK,false,1.2)
			if row.category=="box": view.draw_line(p+Vector2(-r,-1),p+Vector2(r,-1),INK,1)
			if row.get("code")=="locked": view.draw_line(p-Vector2(0,half.y*.65),p+Vector2(0,half.y*.65),INK,1.5)

func _label(view, text: String, anchor: Vector2, tint: Color, id := "", required := false) -> void:
	var font: Font = view.get_theme_default_font()
	var room := id.is_empty()
	var fs := FONT_SIZE if required or room else 13
	var size := Vector2(ceilf(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)+10,fs+7)
	var space := Rect2(Vector2.ZERO,view.size).grow(-2)
	if size.x > space.size.x: return
	var best := Rect2()
	var score := INF
	var dx := size.x*.5 + 10
	var dy := size.y*.5 + 9
	var offsets := [Vector2(0,-dy),Vector2(0,dy),Vector2(dx,0),Vector2(-dx,0),Vector2(dx,dy),Vector2(-dx,dy),Vector2(dx,-dy),Vector2(-dx,-dy)]
	if room: offsets.push_front(Vector2.ZERO)
	for offset: Vector2 in offsets:
		var top := (anchor+offset-size*.5).round().clamp(space.position,space.end-size)
		var rect := Rect2(top,size)
		var gap := anchor.distance_squared_to(rect.get_center()) * .001
		if gap >= score: continue
		for title in _title_rects:
			if title.intersects(rect): gap += 1000
		if gap >= score: continue
		for busy in view._occupied:
			if busy.intersects(rect): gap += 10
			if gap >= score: break
		if gap >= score: continue
		best = rect
		score = gap
		if gap < 1.0: break
	if not best.has_area() or score >= 1000 or (not required and score >= 10): return
	_title_rects.append(best.grow(1))
	if room: _room_names[text] = best
	if not room: _labels.append({"rect":best,"id":id})
	if not room: view.draw_line(anchor,best.get_center(),Color(tint,.64),1.0,true)
	view.draw_rect(best,Color(INK,.9))
	if required and not room: view.draw_rect(best,tint,false,1.0)
	var baseline := roundf(best.get_center().y+(font.get_ascent(fs)-font.get_descent(fs))*.5)
	view.draw_string(font,Vector2(best.position.x,baseline),text,HORIZONTAL_ALIGNMENT_CENTER,best.size.x,fs,tint)

func _names(view, visible: Rect2, selected_mark: Dictionary) -> void:
	for tag in view._hook_tags:
		_title_rects.append(tag.rect)
		if _tag_ids.has(tag.ref): _labels.append({"rect":tag.rect,"id":_tag_ids[tag.ref]})
	for tag in view._vent_tags:
		_title_rects.append(tag.rect)
		if _tag_ids.has(tag.entry.vent): _labels.append({"rect":tag.rect,"id":_tag_ids[tag.entry.vent]})
	if selected_mark and visible.has_point(selected_mark.pos):
		var row: Dictionary = data.by_id[selected]
		_label(view,row.name,selected_mark.pos,AQUA,selected,true)
	# 同一房间常由数个区块拼成，只在可见面积最大的一块上标注一次。
	var rooms := {}
	for room in data.get("rooms",[]):
		var rect := _screen(view,room.bounds).intersection(visible)
		if rect.size.y < 10 or rect.size.x < 12: continue
		if not rooms.has(room.name) or rooms[room.name].get_area() < rect.get_area(): rooms[room.name] = rect
	for name in rooms:
		if name!="环廊": _label(view,name,rooms[name].get_center(),LIGHT,"",true)
	if rooms.has("环廊"): _label(view,"环廊",rooms["环廊"].get_center(),LIGHT,"",true)
	if view.zoom < 1.6 and filters.get("facility","")=="": return
	for mark in _marks:
		var row: Dictionary = data.by_id[mark.id]
		if mark.id==selected or row.category!="interact" or not visible.has_point(mark.pos): continue
		_label(view,row.facility if row.facility else row.name,mark.pos,LIGHT,mark.id)

func _highlight(view, mark: Dictionary, active: bool) -> void:
	var color := AQUA if active else LIGHT
	view.draw_circle(mark.pos,12,INK,false,4.5,true)
	view.draw_circle(mark.pos,12,color,false,2.3,true)
	if mark.rect.has_area() and mark.rect.size.length()>24:
		view.draw_rect(mark.rect.grow(1),color,false,1.5)

func _preview(view) -> void:
	if tool in ["reveal","erase"]:
		var bounds := _screen(view,view.stage.get_node("RoomSight").memory.bounds)
		view.draw_rect(bounds,Color(LIGHT,.6),false,1.0)
		var selection := rectangle(view,view._source,view._cursor) if view._dragging else area
		if selection.has_area():
			var rect := _screen(view,selection)
			var color := AQUA if tool=="reveal" else RED
			view.draw_rect(rect,Color(color,.26))
			view.draw_rect(rect,color,false,2)
	elif tool=="move":
		var pos: Vector2 = view.project(destination) if destination.is_finite() else view._cursor
		if not destination.is_finite() and not Rect2(Vector2.ZERO,view.size).has_point(view.get_local_mouse_position()): return
		if data.get("by_id",{}).has(selected):
			view.draw_dashed_line(view.project(data.by_id[selected].pos),pos,AQUA,1.5,5,true)
		view.draw_circle(pos,10,INK,false,4.5,true)
		view.draw_circle(pos,10,LIGHT,false,2,true)
		for axis: Vector2 in [Vector2.RIGHT,Vector2.DOWN]:
			view.draw_line(pos-axis*16,pos+axis*16,LIGHT,1.5)

func draw(view) -> void:
	_marks.clear()
	_labels.clear()
	_title_rects.clear()
	_room_names.clear()
	_tag_ids.clear()
	var visible := Rect2(Vector2.ZERO,view.size)
	_terrain(view,view.stage.get_node("RoomSight").memory)
	var buckets := {}
	for key in LAYERS: buckets[key]=[]
	var chosen: Dictionary = data.get("by_id",{}).get(selected,{})
	var partner: String = chosen.get("other_id","")
	var selected_mark := {}
	var other_mark := {}
	var hooks := false
	var routes := {}
	for row in data.get("rows",[]):
		if not _visible(row): continue
		var origin: Vector2 = view.project(row.pos)
		var box := _screen(view,row.bounds)
		var path := PackedVector2Array()
		var is_vent: bool = row.category=="vent"
		if is_vent or row.kind=="hook":
			_tag_ids[row.ref] = row.id
			if not is_vent: hooks = true
		var highlight: bool = row.id==selected or row.id==partner
		if row.path.size()>1:
			for node in row.path: path.append(view.project(node))
			if not routes.has(row.id):
				var color := LIGHT if highlight else Color(_color(row),.75)
				if is_vent:
					routes[row.other_id] = true
					for i in range(1,path.size()):
						view.draw_dashed_line(path[i-1],path[i],color,3.5 if highlight else 1.5,5,true)
				else: view.draw_polyline(path,color,3.5 if highlight else 1.8,true)
		if path.is_empty() and not visible.grow(14).has_point(origin) and not visible.intersects(box): continue
		if box.has_area() and row.category in ["box","door","interact"]:
			view.draw_rect(box,Color(_color(row),.22))
			view.draw_rect(box,Color(_color(row),.65),false,1)
		var pos := origin
		if row.category=="item" and not row.ground: pos += Vector2(5,-5)
		var mark := {"id":row.id,"pos":pos,"rect":box,"path":path}
		_marks.append(mark)
		buckets[row.category].append(mark)
		if row.id==selected: selected_mark = mark
		if row.id==partner: other_mark = mark
	for key in LAYERS:
		for mark in buckets[key]:
			var row: Dictionary = data.by_id[mark.id]
			var radius := minf(8.0,2.6+view.zoom*1.1)
			if key=="player": radius = 8.0
			elif key=="enemy": radius += 1.0
			elif key=="item" and not row.ground: radius *= .8
			_symbol(view,row,mark.pos,radius)
			view._occupied.append(Rect2(mark.pos,Vector2.ZERO).grow(radius+1))
	if other_mark: _highlight(view,other_mark,false)
	if selected_mark:
		_highlight(view,selected_mark,true)
		view._occupied.append(Rect2(selected_mark.pos,Vector2.ZERO).grow(13))
	view._draw_tags(filters.get("vent",true),hooks)
	_names(view,visible,selected_mark)
	_preview(view)
