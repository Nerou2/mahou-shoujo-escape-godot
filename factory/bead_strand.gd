extends Node2D

const PULSE := .09
const SOURCE := Vector2(799,740)
const START := Vector2(405,394)
const SIDES := 36
var step_time := .18
var size_plates: Texture2D
var plate_column := 0
var radius_px := 43.
var ring_scale := 1.

func set_grade(level: int) -> void:
	radius_px = {2:31.,3:43.,4:50.}[level]
	ring_scale = {2:.78,3:1.,4:1.14}[level]
	queue_redraw()
var progress := 0.0
var target := 0
var art: Texture2D:
	set(value):
		if art != value:
			art = value
			queue_redraw()
var sway := 0.0
var speed := 0.0

func reset(value: int) -> void:
	target = value
	progress = value
	sway = 0.
	speed = 0.
	queue_redraw()

func advance(delta: float) -> bool:
	var old := progress
	progress = move_toward(progress,target,delta/(PULSE if absf(progress-target)>1. else step_time))
	# A small damped swing travels down the free end after each pull.
	speed += (progress-old)*138.
	var remaining := minf(delta,.12)
	while remaining > 0:
		var dt := minf(remaining,.012)
		speed -= (sway*230. + speed*13.)*dt
		sway += speed*dt
		remaining -= dt
	var moving := progress != target or absf(speed)>.25 or absf(sway)>.1
	if not moving:
		speed = 0.
		sway = 0.
	queue_redraw()
	return moving

func _point(distance: float) -> Vector2:
	# Arc length keeps the spacing constant even as the strand turns.
	var drop := 154.
	var radius := 130.
	var arc := clampf((distance-drop)/radius,0.,PI)
	var pos := START + Vector2(-3.*clampf(distance/105.,0.,1.),0.) + Vector2(radius*(1.-cos(arc)),minf(drop,distance)+radius*sin(arc))
	pos.y -= maxf(0.,distance-drop-PI*radius)
	pos.x += sway*clampf(distance/260.,0.,1.)
	return pos

func _link(a: Vector2,b: Vector2) -> void:
	draw_line(a,b,Color("#281b2c"),8.,true)
	draw_line(a,b,Color("#79707c"),4.,true)
	draw_line(a,b,Color("#ded5d5"),1.4,true)

func _crystal(pos: Vector2,radius: float) -> void:
	draw_circle(pos+Vector2(4,6),radius+1.,Color("#36142a49"),true,-1,true)
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in SIDES:
		var axis := Vector2.from_angle(TAU*i/SIDES)
		vertices.append(pos+axis*radius)
		uv.append((Vector2(405,391)+axis*39.)/SOURCE)
	draw_polygon(vertices,PackedColorArray([Color.WHITE]),uv,art)
	draw_arc(pos,radius,0.,TAU,SIDES,Color("#4c203d"),2.2,true)
	draw_arc(pos,radius-2.,.9,2.25,14,Color("#ffdfef"),1.9,true)

func _ring(center: Vector2, axis: Vector2) -> void:
	var tangent := Vector2(axis.y,-axis.x)
	var edge := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in SIDES+1:
		var dir := Vector2.from_angle(i*TAU/SIDES)
		for j in 2:
			var d := dir*Vector2(26.+6.*j,31.+6.*j)
			edge.append(center+(tangent*d.x+axis*d.y)*ring_scale)
			uv.append((Vector2(408,682)+d)/SOURCE)
	var outline := PackedVector2Array()
	for i in SIDES+1: outline.append(edge[i*2+1])
	draw_polyline(outline,Color("#261e2b"),4.,true)
	for i in SIDES:
		var k := i*2
		draw_polygon(PackedVector2Array([edge[k],edge[k+1],edge[k+3],edge[k+2]]),
			PackedColorArray([Color.WHITE]),PackedVector2Array([uv[k],uv[k+1],uv[k+3],uv[k+2]]),art)

var guiding := false
var strain := 0.
func handle(step: int) -> Vector2:
	return _point((step-1)*105.+90.) if step else Vector2(400,425)

func _original(count: int, opacity: float) -> void:
	if count<=0 or opacity<=0.: return
	var area := Rect2(300,280,210,165 if count==1 else 270)
	if radius_px==43.:
		draw_texture_rect_region(art,area,area,Color(1,1,1,opacity))
	else:
		# Each palette contains the small and large registered crops, in that order.
		var tile := 2*plate_column+int(radius_px>43.)
		draw_texture_rect_region(size_plates,area,Rect2(Vector2(210*tile,0),area.size),Color(1,1,1,opacity))

func _draw() -> void:
	if not art: return
	var whole := floori(progress)
	var phase := progress-whole
	var travel := smoothstep(.04,.94,phase)
	var backing := get_parent().material as ShaderMaterial
	backing.set_shader_parameter("painted_pair",1. if whole>=2 else (smoothstep(.82,1.,travel) if whole==1 else 0.))
	var extension := 105.*travel + 5.*sin(PI*travel)
	var end := START
	var points := PackedVector2Array()
	for i in whole:
		var pos := _point(i*105.+extension)
		if end.distance_to(pos)>1.: _link(end,pos)
		points.append(pos)
		end = pos
	var tip := _point((whole-1)*105.+extension+90.) if whole else Vector2(400,425).lerp(_point(90.),travel)
	if guiding and target<10:
		var dest := handle(target+1)
		var direction := (dest-handle(target)).normalized()
		dest = handle(target)+direction*maxf(102.,dest.distance_to(handle(target)))
		tip += direction*strain*24.
		draw_circle(dest,16.,Color("#251e39bf"))
		draw_arc(dest,16.,0,TAU,24,Color("#ffde9d"),3.,true)
		draw_line(dest-direction*8.,dest+direction*7.,Color.WHITE,4.,true)
		for signum in [-1.,1.]:
			draw_line(dest+direction*7.,dest+direction.orthogonal()*signum*7.,Color.WHITE,3.,true)
		draw_arc(tip,44.,0,TAU,48,Color("#37243fba"),6.,true)
		draw_arc(tip,44.,-PI/2.,-PI/2.+TAU*maxf(.02,strain),48,Color("#ffda88"),6.,true)
	var axis := (tip-end).normalized()
	_link(end if whole else Vector2(400,380),tip-axis*32.*ring_scale)
	for pos in points: _crystal(pos,radius_px)
	var emerge := smoothstep(.44 if whole else .04,.98,travel)
	if emerge>.025: _crystal(START,radius_px*emerge)
	_original(whole,1.-smoothstep(0.,.16,travel))
	_original(whole+1,smoothstep(.82,1.,travel))
	_ring(tip,axis)

