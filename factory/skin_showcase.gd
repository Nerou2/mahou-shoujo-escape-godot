extends RefCounted

# Illustration and controls share the same goldwork. No reward logic lives here.
const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Gold := Night.Gold
const Ivory := Color("#fff5cf")
const Center := Vector2(1022,420)
const Plate := Rect2(800,151,444,538)

static func _diamond(c: CanvasItem, at: Vector2, radius: Vector2, ink: Color) -> void:
	var r := Vector2(radius.x,0)
	var d := Vector2(0,radius.y)
	c.draw_polyline(PackedVector2Array([at-r,at-d,at+r,at+d,at-r]),ink,1.4,true)

static func backdrop(c: Control, paged: bool) -> void:
	# A suspended star and two fine chains above the name.
	for i in 3:
		var x := 545+i*43
		var h: int = [69,113,52][i]
		var end := Vector2(x,112+h)
		c.draw_line(Vector2(x,112),end,Color(Gold,.54),1,true)
		c.draw_circle(end-Vector2(0,19),2,Gold)
		Style.spark(c,end,12 if i==1 else 7,Ivory)
		if i==1: _diamond(c,end,Vector2(14,24),Gold)
	Night.line(c,Vector2(105,171),Vector2(468,171),Gold)
	Style.spark(c,Vector2(126,171),10,Ivory)
	Style.spark(c,Vector2(145,171),4,Ivory)
	c.draw_line(Vector2(310,325),Vector2(310,349),Color(Gold,.64),1.5,true)
	Night.wash(c,Rect2(100,415,548,1),Color(Gold,.65),Color(Gold,.05))
	Style.spark(c,Vector2(100,415),5,Gold)
	for sign_x in [-1,1]:
		c.draw_set_transform(Center+Vector2(41*sign_x,7),sign_x*.145)
		var back := Rect2(-210,-246,420,492)
		c.draw_rect(back,Color("#171c40"))
		Night.wash(c,back,Color("#755cb1a0"),Color("#393d86a0"),true)
		for inset in [1,7,14]:
			c.draw_rect(back.grow(-inset),Color(Gold,.88 if inset==7 else .54),false,1.3,true)
		for side in [-1,1]:
			var at := Vector2(sign_x*183,side*219)
			_diamond(c,at,Vector2(12,12),Gold)
			Style.spark(c,at,9,Ivory)
			c.draw_arc(at,26,0,TAU,48,Color(Gold,.55),1,true)
		for j in range(-4,5):
			var p := Vector2(185*sign_x,45*j)
			_diamond(c,p,Vector2(8,22),Color(Gold,.52))
			Style.spark(c,p,5,Gold)
		c.draw_set_transform(Vector2.ZERO,0)
	if not paged: return
	for sign_x in [-1,1]:
		Night.line(c,Vector2(1022+63*sign_x,716),Vector2(1022+168*sign_x,716),Gold)
	var plaque := PackedVector2Array([Vector2(959,716),Vector2(975,700),Vector2(1069,700),Vector2(1085,716),Vector2(1069,732),Vector2(975,732),Vector2(959,716)])
	c.draw_colored_polygon(plaque,Night.Ink)
	c.draw_polyline(plaque,Gold,1.4,true)

static func paint(c: Control, art: Texture2D) -> void:
	var bounds := Rect2(Vector2.ZERO,c.size)
	c.draw_rect(bounds.grow(9),Color("#141833"))
	Night.wash(c,bounds,Color("#574d87"),Color("#181936"),true)
	c.draw_rect(bounds.grow(6),Gold,false,2,true)
	if art:
		var fit := c.size/art.get_size()
		var dim := art.get_size()*minf(fit.x,fit.y)
		c.draw_texture_rect(art,Rect2((c.size-dim)*.5,dim),false)
	else:
		# The pool stays open when only non-featured rewards remain.
		var at := bounds.get_center()
		c.draw_rect(bounds.grow(-12),Color(Gold,.7),false,1.4,true)
		_diamond(c,at,Vector2(191,242),Color(Gold,.4))
		_diamond(c,at,Vector2(177,230),Gold)
		for r in [87,145,177]: Night.orbit(c,at,r,Gold)
		for i in 8:
			var angle := TAU*i/8
			c.draw_set_transform(at,angle)
			_diamond(c,Vector2(106,0),Vector2(59,17),Color(Gold,.78))
			Style.spark(c,Vector2(145,0),11,Ivory)
		c.draw_set_transform(Vector2.ZERO,0)
		Style.spark(c,at,91,Gold)
		Style.spark(c,at,58,Ivory)
		for side in [-1,1]:
			Style.spark(c,at+Vector2(0,211*side),15,Gold)
	for sx in [-1,1]:
		for sy in [-1,1]:
			var corner := bounds.get_center()+(bounds.size*.5+Vector2(6,6))*Vector2(sx,sy)
			c.draw_set_transform(corner,0,Vector2(-sx,-sy))
			for j in 2:
				var axis := Vector2(j,1-j)
				var perp := Vector2(1-j,j)
				c.draw_colored_polygon(PackedVector2Array([Vector2.ZERO,axis*70,axis*27+perp*5,perp*10]),Gold)
				c.draw_line(axis*15-perp*6,axis*83-perp*6,Color(Gold,.85),1,true)
				Style.spark(c,axis*59-perp*6,5,Ivory)
			_diamond(c,Vector2.ZERO,Vector2(15,15),Gold)
			Style.spark(c,Vector2.ZERO,16,Ivory)
			c.draw_set_transform(Vector2.ZERO,0)

static func thumbnail(b: Button, tex: Texture2D) -> void:
	var active := b.button_pressed
	var area := Rect2(Vector2.ZERO,b.size)
	var rim := Gold if active else (Ivory if b.is_hovered() else Night.Rim)
	b.draw_rect(area.grow(2),Color("#16192f"))
	var size := tex.get_size()
	var side := minf(size.x,size.y*area.size.aspect())
	var crop := Vector2(side,side/area.size.aspect())
	b.draw_texture_rect_region(tex,area,Rect2((size-crop)*Vector2(.5,0),crop))
	if not active and not b.is_hovered(): b.draw_rect(area,Color("#13143548"))
	b.draw_rect(area.grow(1),rim,false,2,true)
	if active:
		b.draw_rect(area.grow(5),Gold,false,1,true)
		var pin := Vector2(b.size.x*.5,b.size.y+4)
		_diamond(b,pin,Vector2(10,10),Gold)
		b.draw_circle(pin,8,Night.Ink)
		Style.spark(b,pin,10,Ivory)

static func arrow(b: Button, step: int) -> void:
	var at := b.size*.5
	var high := b.has_focus() or b.is_hovered()
	var ink := Ivory if high else Gold
	b.draw_circle(at,28,Color("#43376af5" if high else "#171733df"),true,-1,true)
	b.draw_circle(at,27,ink,false,1.3,true)
	_diamond(b,at,Vector2(34,34),Color(ink,.58))
	b.draw_polyline(PackedVector2Array([at+Vector2(-4*step,-10),at+Vector2(6*step,0),at+Vector2(-4*step,10)]),ink,3,true)

static func ticket(b: Button, ten: bool) -> void:
	var r := Rect2(Vector2.ZERO,b.size)
	var ink := Night.Ink if ten else Gold
	var top := Color("#fff3c8") if ten else Color("#514b82")
	var base := Color("#eeb267") if ten else Color("#242346")
	if b.is_pressed(): top = base
	elif b.is_hovered(): base = base.lightened(.25)
	Night.wash(b,r,top,base,true)
	b.draw_rect(r,Gold if ten else Night.Violet,false,2,true)
	b.draw_rect(r.grow(-5),Color(ink,.45),false,1,true)
	for edge in [0,b.size.y]:
		var at := Vector2(163,edge)
		b.draw_circle(at,6,Night.Ink,true,-1,true)
		Style.spark(b,at,4,Gold)
	for x in [14,b.size.x-14]:
		Style.spark(b,Vector2(x,b.size.y*.5),6,ink)
		for y in [5,b.size.y-5]:
			Style.spark(b,Vector2(x,y),4,ink)

