extends RefCounted

# Front view, in a 120 by 300 frame. Hands use the actor's left and right.
const Pins := {
	&"eyes":Vector2(60,20), &"mouth":Vector2(60,28), &"muzzle":Vector2(60,30), &"plug_core":Vector2(60,28), &"neck":Vector2(60,40),
	&"shoulder_left":Vector2(86,53), &"shoulder_right":Vector2(34,53),
	&"armbinder":Vector2(86,81), &"armbinder_upper_band":Vector2(90,71),
	&"armbinder_wrist_band":Vector2(102,137), &"mid_upper_arm":Vector2(90,73),
	&"above_elbow":Vector2(94,91), &"below_elbow":Vector2(97,107),
	&"mid_forearm":Vector2(100,121), &"wrist":Vector2(103,137), &"wrist_rope":Vector2(103,134),
	&"palm":Vector2(105,146), &"fingers":Vector2(107,156), &"tape_left":Vector2(105,145),
	&"tape_right":Vector2(15,145), &"tape_together":Vector2(103,150),
	&"chastity_front":Vector2(60,144), &"chastity_back":Vector2(59,138),
	&"suit":Vector2(60,53), &"suit_back":Vector2(60,45),
	&"thigh_root":Vector2(74,153), &"mid_thigh":Vector2(74,176), &"above_knee":Vector2(74,197),
	&"below_knee":Vector2(74,220), &"mid_calf":Vector2(74,243), &"ankle":Vector2(74,276),
	&"sole":Vector2(77,290), &"toes":Vector2(85,294), &"footwear":Vector2(74,285),
	&"nipples":Vector2(73,72), &"nipples_outer":Vector2(73,72), &"anus":Vector2(59,138),
	&"anus_inner":Vector2(59,138), &"wand":Vector2(60,144), &"vagina_outer":Vector2(60,144), &"vagina_inner":Vector2(60,144),
}

static func pin(slot: StringName, item: Variant) -> Vector2:
	if slot in [&"egg_1",&"egg_2",&"egg_3"] and item:
		slot = item.egg_site
	return Pins.get(slot,Vector2(60,140))

static func outline(c: Control, area: Rect2, ink := Color("#718eac"), fill := Color("#263b53")) -> Transform2D:
	var zoom := minf(area.size.x / 120.0,area.size.y / 300.0)
	var origin := (area.get_center() - Vector2(60,150) * zoom).round()
	var frame := Transform2D(0, origin).scaled_local(Vector2.ONE * zoom)
	for i in range(31):
		var start := frame * Vector2(0,10*i)
		c.draw_line(start,start + Vector2(8 if i%5==0 else 3,0),Color(ink,.56))
		if i%5==0: c.draw_dashed_line(start,start + Vector2(120*zoom,0),Color(ink,.2),1,3)
	c.draw_dashed_line(area.get_center()-Vector2(0,area.size.y*.5),area.get_center()+Vector2(0,area.size.y*.5),Color(ink,.43),1,4)
	for piece in [
		[60,3,70,6,74,16,72,27,65,35,55,35,48,27,46,16,50,6],
		[54,38,66,38,68,43,83,48,81,74,74,100,78,110,60,116,42,110,46,100,39,74,37,48,52,43],
		[41,114,60,120,79,114,84,135,60,147,36,135],
	]:
		_plate(c,frame, piece, fill, ink)
	for direction in [-1,1]:
		var half := frame.translated_local(Vector2(60,0)).scaled_local(Vector2(direction,1))
		for piece in [
			[26,49,34,55,39,94,29,96,24,73],
			[30,100,40,99,47,133,39,135,32,115],
			[39,139,47,137,52,150,49,159,43,156,39,145],
			[2,150,24,139,27,160,21,202,9,202,4,175],
			[9,206,21,206,22,213,8,213],
			[8,217,21,217,24,235,19,274,10,274,6,237],
			[10,278,19,278,27,290,27,296,9,296,7,290],
		]:
			_plate(c,half,piece,fill,ink)
	return frame

static func _plate(c: Control, frame: Transform2D, coords: Array, fill: Color, edge: Color) -> void:
	var vertices := PackedVector2Array()
	for i in range(0,coords.size(),2):
		vertices.append(frame * Vector2(coords[i],coords[i+1]))
	c.draw_colored_polygon(vertices,fill)
	vertices.append(vertices[0])
	c.draw_polyline(vertices,edge,1.2,true)

static func mark(c: Control, point: Vector2, color: Color) -> void:
	c.draw_circle(point,11,Color(color,.17),true,-1,true)
	c.draw_circle(point,7,Color("#0e1727"),true,-1,true)
	c.draw_arc(point,7,0,TAU,26,color,1.6,true)
	c.draw_circle(point,3,color,true,-1,true)
