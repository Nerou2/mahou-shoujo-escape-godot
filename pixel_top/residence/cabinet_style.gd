extends RefCounted

const Style := preload("res://factory/interface_finish.gd")
const Night := preload("res://factory/night_ui.gd")
const Ink := Color("#603c44")
const Muted := Color("#895952")
const Active := Color("#227069")
const Brass := Color("#ba733e")
const Gold := Color("#ffe6a4")
const Cream := Color("#fff6df")
const Edge := Color("#cc9071")
const Shade := Color("#42233593")

static func frame(panel: Panel, split: int, top: int, bottom: int) -> void:
	var outer := Style.box(Color("#e9a579"),Ink,0,0,15)
	outer.set_border_width_all(3)
	outer.shadow_color = Color("#32192d77")
	outer.shadow_size = 13
	outer.shadow_offset.y = 9
	panel.add_theme_stylebox_override("panel",outer)
	panel.draw.connect(_paint.bind(panel,split,top,bottom))

static func _paint(p: Panel, split: int, top: int, bottom: int) -> void:
	var rect := Rect2(Vector2.ZERO,p.size)
	p.draw_style_box(Style.box(Color("#f8c599"),Color("#fff1ca"),0,0,11),rect.grow(-5))
	# Keep these grain strokes stable when a window is scaled or regains focus.
	for i in range(8,int(p.size.y)-7,5):
		var x := 14+(i*139)%240
		while x<p.size.x-32:
			var width := minf(p.size.x-14-x,72+abs(sin(i+x))*149)
			var line := PackedVector2Array()
			for j in 20: line.append(Vector2(x+width*j/19.0,i+1.9*sin(.37*j+.3*i)+.6*sin(.9*j+i)))
			p.draw_polyline(line,Color("#a85b4327") if i%3 else Color("#fffadf82"),1.3,true)
			x += int(width)+25+i%69
	for x in [10,p.size.x-10,split]:
		p.draw_line(Vector2(x,14),Vector2(x,p.size.y-14),Color("#c6785d"),2,true)
		p.draw_line(Vector2(x+2,14),Vector2(x+2,p.size.y-14),Color("#ffe7bb"),2,true)
	var mirror := Rect2(20,20,split-38,bottom-9)
	var trim := Style.box(Color("#fce4ce"),Muted,0,0,28)
	trim.set_border_width_all(2)
	p.draw_style_box(trim,mirror)
	p.draw_style_box(Style.box(Color("#fcebdc"),Brass,0,0,23),mirror.grow(-6))
	var center := mirror.get_center()
	var radius := mirror.size.x*.46
	for i in 6:
		p.draw_circle(center,radius*(1.0-.09*i),Color("#f9b8ab20"),true,-1,true)
	Night.orbit(p,center,radius,Brass)
	for i in 18:
		var t := Vector2(mirror.position.x+26+(i*103)%int(mirror.size.x-52),mirror.position.y+25+(i*47)%int(mirror.size.y-50))
		Style.spark(p,t,3+i%5,Color("#fffdfa"))
	var inner := Rect2(split+12,top,p.size.x-split-30,bottom-top)
	p.draw_style_box(Style.box(Color("#a55c4f"),Muted,0,0,12),inner.grow(2))
	p.draw_style_box(Style.box(Cream,Color("#ffd8ad"),0,0,10),inner)
	for y in [14,p.size.y-14]:
		for x in [14,split+1,p.size.x-14]:
			var at := Vector2(x,y)
			p.draw_circle(at,6,Muted,true,-1,true)
			p.draw_circle(at,4,Gold,true,-1,true)
			p.draw_line(at-Vector2(2,-2),at+Vector2(2,-2),Brass,1.5,true)

static func button(b: Button, primary := false) -> void:
	var colors := ["#fff3db","#fffbee","#f5b783","#ecdac9"] if not primary else ["#9c4b49","#af5b54","#753d43","#d9b698"]
	for i in 4:
		var skin := Style.box(Color(colors[i]),Muted if i!=3 else Edge,6,5,9)
		skin.border_width_bottom = 3 if i!=2 else 1
		skin.shadow_color = Color("#7e384626")
		skin.shadow_offset.y = 2
		skin.shadow_size = 1
		b.add_theme_stylebox_override(["normal","hover","pressed","disabled"][i],skin)
	for key in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,Cream if primary else Ink)
	for key in ["icon_normal_color","icon_hover_color","icon_pressed_color","icon_hover_pressed_color","icon_focus_color"]:
		b.add_theme_color_override(key,Ink)
	b.add_theme_color_override("font_disabled_color",Color("#946656"))
	b.add_theme_color_override("icon_disabled_color",Color("#9167529c"))
	var focus := Style.box(Color.TRANSPARENT,Brass,0,0,10)
	focus.draw_center = false
	focus.set_expand_margin_all(2)
	b.add_theme_stylebox_override("focus",focus)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
