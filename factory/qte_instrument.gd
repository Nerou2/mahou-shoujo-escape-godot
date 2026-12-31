extends RefCounted

const Style := preload("res://factory/interface_finish.gd")
const Gear := preload("res://factory/gear_marks.gd")
const Binding := preload("res://player/restraint.gd")
const Line := Color("#445774")
const Active := Color("#87f1db")
const Inlay := Color("#8999c9")

static func plate(c: Control, box: Rect2, cut: float, fill: Color, rim: Color) -> void:
	var x := box.position.x
	var y := box.position.y
	var r := box.end.x
	var b := box.end.y
	var path := PackedVector2Array([Vector2(x+cut,y),Vector2(r-cut,y),Vector2(r,y+cut),Vector2(r,b-cut),
		Vector2(r-cut,b),Vector2(x+cut,b),Vector2(x,b-cut),Vector2(x,y+cut)])
	c.draw_colored_polygon(path,fill)
	path.append(path[0])
	c.draw_polyline(path,rim,1.2,true)

static func tab(c: Button, slip: bool) -> void:
	var active := c.button_pressed and not c.disabled
	var ink := Color("#8b97af") if c.disabled else (Active if active else Style.Paper)
	var mid := Vector2(23,roundf(c.size.y * .5))
	for side in [-1,1]:
		var d := Vector2(0,side) if slip else Vector2(side,0)
		var p := mid + (Vector2(5*side,0) if slip else Vector2.ZERO)
		c.draw_line(p+d*(-8 if slip else 2),p+d*10,ink,2,true)
		var tip := p+d*10
		var tail := tip-d*5
		c.draw_polyline(PackedVector2Array([tail+d.orthogonal()*4,tip,tail-d.orthogonal()*4]),ink,2,true)
	if active:
		var at := Vector2(c.size.x*.5,c.size.y-1)
		c.draw_line(at-Vector2(at.x-6,0),at+Vector2(at.x-6,0),Active,2)
		Style.spark(c,at,7,Active)

static func target(c: Control, binding: Binding) -> void:
	if not binding: return
	var mid := (c.size * 0.5).round()
	var center := mid - Vector2(0, 7 if binding.level else 0)
	c.draw_circle(center,25,Color("#151d33"),true,-1,true)
	c.draw_arc(center,25,-PI*1.32,PI*.32,64,Color(Style.Gold,.63),1.4,true)
	for s in [-1,1]: Style.spark(c,center+Vector2(26*s,0),5,Style.Gold)
	c.draw_texture_rect(Gear.texture(Gear.ByKind.get(binding.kind, Gear.Mark.BELT)), Rect2(center - Vector2(21,21), Vector2(42,42)), false)
	if not binding.level: return
	Gear.diamonds(c,mid + Vector2(0,21),binding.level)

static func finish_flag(c: Control) -> void:
	var at := Vector2(5, roundf(c.size.y * 0.5) - 10)
	c.draw_line(at, at + Vector2(0,21), Style.Gold, 2, true)
	for row in 3:
		for col in 4:
			var tint := Style.Gold if (col + row) % 2 == 0 else Style.GoldWash
			c.draw_rect(Rect2(at + Vector2(1 + 4*col, 4*row), Vector2(4,4)), tint)

static func action(c: Button, symbol: StringName) -> void:
	var at := (c.size * 0.5).round()
	var ink := Style.Quiet if c.disabled else (Style.Gold if c.is_hovered() or c.has_focus() else Style.Print)
	match symbol:
		&"help":
			c.draw_arc(at, 11, 0, TAU, 36, ink, 1.7, true)
			c.draw_string(c.get_theme_default_font(), at + Vector2(-10,6), "?", HORIZONTAL_ALIGNMENT_CENTER, 20, 17, ink)
		&"pause":
			for x in [-6, 2]:
				c.draw_rect(Rect2(at + Vector2(x,-8), Vector2(4,16)), ink)
		&"close":
			for s in [-1, 1]:
				c.draw_line(at + Vector2(-7,-7*s), at + Vector2(7,7*s), ink, 2.5, true)

static func face(c: Control, y: float, height: float) -> void:
	var well := Rect2(0,y-height*.5,c.size.x,height)
	plate(c,well,9,Color("#10192d"),Color("#3b4c6b"))
	var mid := well.get_center()
	for i in [-1,1]:
		var edge := Vector2(mid.x+i*well.size.x*.5,y)
		c.draw_line(edge+Vector2(0,-16),edge+Vector2(0,16),Inlay,2)
		for j in [-1,1]:
			var p := edge+Vector2(-i*13,j*(height*.5-12))
			c.draw_line(p,p+Vector2(-i*22,0),Color(Inlay,.45))
			c.draw_circle(p,1.8,Inlay,true,-1,true)
	c.draw_arc(mid,height*.39,0,TAU,72,Color(Inlay,.15),1,true)
	c.draw_arc(mid,height*.43,0,TAU,72,Color(Inlay,.22),1,true)

static func key_origin(width: float, top: float, side: int) -> Vector2:
	return Vector2(width * (0.26 if side == 0 else 0.74), top)

static func touch_side(board: Control, point: Vector2) -> int:
	var local := board.get_global_transform_with_canvas().affine_inverse() * point
	for side in 2:
		var origin := key_origin(board.size.x,board.size.y-55,side)
		if Rect2(origin-Vector2(58,14),Vector2(116,60)).has_point(local): return side
	return -1

# The button has sprung back but the original key must be lifted before another press.
static func released(c: Control, key: Rect2, recoil: float) -> void:
	var tint := Color("#ff88ac")
	var cap := key.grow(1.0)
	plate(c,cap,9,Color(tint,.09+.25*recoil),tint)
	var y := key.position.y-7.0-sin(PI*recoil)*8
	for side: int in [-1,1]:
		var at := Vector2(key.get_center().x+side*key.size.x*.34,y)
		c.draw_polyline(PackedVector2Array([at+Vector2(-5,4),at,at+Vector2(5,4)]),tint,2.2,true)

static func keycap(c: Control, center: Vector2, label: String, active: bool, down: bool, release := false) -> void:
	var ink := Style.Gold if release else (Active if active else Inlay)
	var pos := center + Vector2(0,16 + (3 if down else 0))
	var key := Rect2(pos-Vector2(55,26),Vector2(110,52))
	plate(c,Rect2(key.position+Vector2(0,1 if down else 4),key.size),10,Color("#0c1422"),Color(ink,.43))
	var fill := Style.GoldWash if release else (Color("#245555") if active else Color("#212c45"))
	plate(c,key,10,fill.lightened(.12) if down else fill,ink)
	c.draw_line(key.position + Vector2(12,3),Vector2(key.end.x-12,key.position.y+3),Color(ink,.4))
	if active or down:
		var d := Vector2(-1 if center.x < c.size.x*.5 else 1,0)
		c.draw_line(pos+Vector2(-18,25),pos+Vector2(18,25),ink,2)
		Style.spark(c,pos+Vector2(0,25),5,ink)
		for k in 2:
			var tip := pos+d*(72+k*10+(3 if down else 0))
			var step := d
			if release:
				tip = pos+d*72 + Vector2(0,3-k*10)
				step = Vector2.UP
			c.draw_polyline(PackedVector2Array([tip-step*8+step.orthogonal()*9,tip,tip-step*8-step.orthogonal()*9]),Color(ink,1.0-k*.56),2.5,true)
	var font := c.get_theme_default_font()
	var points := preload("res://factory/key_bindings.gd").fit_key(font,label,96,24)
	c.draw_string(font,pos+Vector2(-49,roundf(points*.375)),label,HORIZONTAL_ALIGNMENT_CENTER,98,points,Style.Paper if active or down else Style.Quiet)

static func pulse(c: Control, at: Vector2, remaining: float) -> void:
	var travel := 1.0 - remaining * remaining
	var radius := 12.0 + 25.0 * travel
	c.draw_arc(at,radius,0,TAU,40,Color(Active,remaining),1.8,true)
	for i in 4:
		var dir := Vector2.from_angle(PI*(i+.5)*.5)
		Style.spark(c,at+dir*(radius+9),remaining*6,Color(Style.Gold,remaining))

static func shuttle(c: Control, x: float, y: float, ink: Color) -> void:
	var center := Vector2(x,y)
	var face := PackedVector2Array()
	for p in [Vector2(-10,-13),Vector2(-6,-18),Vector2(6,-18),Vector2(10,-13),Vector2(10,13),Vector2(5,18),Vector2(-6,18),Vector2(-10,13)]:
		face.append(center+p)
	c.draw_colored_polygon(face,Color("#273541"))
	for i in face.size():
		c.draw_line(face[i],face[(i+1)%face.size()],ink if i<4 else ink.darkened(.4),2,true)
	for k in [-6,0,6]:
		c.draw_line(center+Vector2(-5,k),center+Vector2(5,k),ink,2,true)
	c.draw_colored_polygon(PackedVector2Array([center+Vector2(-3,21),center+Vector2(3,21),center+Vector2(0,24)]),ink)

static func dial(c: Control, center: Vector2, radius: float, value: float, tint: Color) -> void:
	c.draw_arc(center,radius,0,TAU,48,Line,2,true)
	if value>0:
		c.draw_arc(center,radius,-PI/2,-PI/2+TAU*minf(value,1.0),48,tint,3,true)
	c.draw_circle(center,2,tint,true,-1,true)
