extends RefCounted
const Terms := preload("res://factory/terms.gd")
const Gold := Color("#ffcf75")
const Red := Color("#f55c54")
const Cold := Color("#80c9e1")

static func paint(layer, d) -> void:
	var a:Vector2=d.strip.position
	var b:Vector2=d.strip.end
	var axis:=a.direction_to(b)
	var n:=axis.orthogonal()
	var active:bool=layer.active(d)
	var marked:bool=d.scanned or layer.focus==d
	var hidden:=not marked and Terms.rank("hidden")>0
	var warning:bool=d.kind and d.cooldown<=0 and d.clock>6.35 and sin(d.clock*25)>0
	var color:=Red if d.kind else Cold
	if not d.spent:
		if active:
			if d.kind:
				var opacity:=(.19 if hidden else .48)+.055*sin(d.clock*5)
				var fade:=.78 if hidden else .38
				if not marked:opacity*=1.0-fade*smoothstep(2.5+layer.tier,3+layer.tier,d.clock)
				var width:=.36 if hidden else .46
				layer.draw_line(a,b,Color(Red,.94 if marked else opacity),.74 if marked else width,true)
				if marked:layer.draw_line(a,b,Color(Red,.15),2.6,true)
			else:
				layer.draw_line(a+n*.4,b+n*.4,Color("#0917224d"),.32,true)
				var opacity:=.19 if hidden else .22
				var width:=.28 if hidden else .32
				layer.draw_line(a,b,Color(Cold,.9 if marked else opacity),.68 if marked else width,true)
				var phase:=fmod(float(d.clock),3.5)
				if phase<.65:
					var glint:=a.lerp(b,.1+.8*phase/.65)
					layer.draw_line(glint-axis*2.4,glint+axis*2.4,Color("#c0dcfb",.52*sin(PI*phase/.65)),.42,true)
		elif marked:
			layer.draw_dashed_line(a,b,Color("#a0aebbaa"),.52,3)
		for point in [a,b]:
			layer.draw_rect(Rect2(point-Vector2(1.6,1.6),Vector2(3.2,3.2)),Color("#0a152c99"))
			layer.draw_line(point-n*1.4,point+n*1.4,Color("#75869999"),.7)
			if d.kind:
				var light:=.58 if hidden else .76
				layer.draw_circle(point,.96 if warning else .67,Color(Red,1 if warning else (light if active else .09)))
				for j in d.indicated_kind:
					var tick:Vector2=point+n*(2.5+j*1.3)
					var preview := not active and Terms.rank("line_shift")>0
					layer.draw_line(tick-axis,tick+axis,Color(Cold if preview else Gold,.94 if marked else (.68 if preview and not hidden else .27)),.52)
			if marked:
				layer.draw_arc(point,4.1,0,TAU,16,Gold,.68,true)
	if d.pulse>0:
		var t:float=clampf(1-d.pulse/.65,0,1)
		if d.kind and not d.spent:
			layer.draw_line(a,b,Color(Red,1-t),1.35,true)
			layer.draw_line(a,b,Color(Red,.27*(1-t)),5,true)
		elif not d.kind:
			for edge in [a,b]:
				var loose:Vector2=edge.lerp(d.flash_at,1-t*t)
				layer.draw_polyline(PackedVector2Array([edge,edge.lerp(loose,.5)+n*4*sin(PI*t),loose]),Color(Cold,1-t),.7,true)
		layer.draw_arc(d.flash_at,3+t*16,0,TAU,24,Color(color,1-t),1,true)
