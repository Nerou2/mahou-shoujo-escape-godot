extends Control

# Draw under the HUD at the current marker, including when the camera moves.
const Actor := preload("res://player/player.gd")
const Heart := preload("res://factory/art/commands/sensitivity_heart.svg")
const Mark := preload("res://factory/art/commands/trap_mark.svg")
const Pink := Color("#ff90b9")
const Lilac := Color("#d6a6ff")
const Mint := Color("#8feede")
enum Cue { HIGH, MOTOR, MARK, RECOVERY }
const Duration := [.79,.46,1.0,1.22]
var actor: Actor
var remaining := [0.0,0.0,0.0,0.0]
var rise := 0.0
var pressure := 0.0
var _side := 1.0
var landing := 0.0
var _weight := 1.0
const SETTLE := .38

func _init(player: Actor) -> void:
	actor = player
	actor.toppled.connect(_on_topple)
	name = "PleasureEcho"
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = PROCESS_MODE_PAUSABLE
	set_process(false)

func play(cue: Cue) -> void:
	remaining[cue] = Duration[cue]
	set_process(true)
	queue_redraw()

func accumulate(portion: float) -> void:
	# Many sub-point ticks can arrive before a single draw. Use a bounded envelope.
	pressure = minf(1.0,pressure+portion*8)
	if rise <= .04 or (rise < .24 and portion > .025):
		_side *= -1.0
		rise = .72
	set_process(true)

func _on_topple(origin: Actor.Posture, _sounded: bool) -> void:
	_weight = 1.0 if origin == Actor.Posture.STANDING else .64
	landing = SETTLE + Actor.impact_delay(origin)
	set_process(true)

func reset(keep_landing := false) -> void:
	remaining.fill(0.0)
	rise = 0.0
	pressure = 0.0
	if not keep_landing: landing = 0.0
	set_process(landing > 0.0)
	queue_redraw()

func _process(delta: float) -> void:
	landing = maxf(0.0,landing-delta)
	rise = maxf(0.0,rise-delta)
	pressure = maxf(0.0,pressure-delta*.92)
	var active := landing > 0.0 or rise > 0.0
	for i in remaining.size():
		remaining[i] = maxf(0.0,remaining[i]-delta)
		active = active or remaining[i] > 0.0
	set_process(active)
	queue_redraw()

func _draw() -> void:
	if not is_processing() or not actor.marker.is_visible_in_tree(): return
	var pose := get_global_transform_with_canvas().affine_inverse() * actor.get_global_transform_with_canvas()
	var rim: float = actor.marker.jump_guide_radius()*pose.x.length()
	draw_set_transform(pose.origin)
	if landing > 0.0 and landing < SETTLE:
		_contact(rim,1.0-landing/SETTLE)
	if rise > 0 and remaining[Cue.HIGH] == 0 and actor.pleasure.lock_left == 0:
		_flutter(pose.origin,rim,1.0-rise/.72)
	for i in remaining.size():
		if remaining[i] <= 0: continue
		var t: float = 1.0-remaining[i]/Duration[i]
		var fade := smoothstep(0.0,.11,t)*(1.0-smoothstep(.49,1.0,t))
		match i:
			Cue.HIGH:
				for j in 2:
					var point := Vector2(-.50-j*.22,-.86+j*.15)*(rim+4+34*t)
					var w := (12.0-j*4.0)*(.86+.25*sin(PI*t))
					draw_texture_rect(Heart,Rect2(point-Vector2(w,w*.88),Vector2(2*w,1.76*w)),false,Color(Color.WHITE,fade))
			Cue.MOTOR:
				var interrupted := actor.vibration_pause_left > 0
				for side: int in [-1,1]:
					for j in 5:
						var x := side*(rim+6+j*4+4*sin(PI*t))
						var h := 3+absf(sin(4*PI*t-j*.91))*(15 if interrupted else 8)
						var start := Vector2(x,-h)
						var end := Vector2(x,h)
						draw_line(start,end,Color("#361a42",fade*.69),4.0,true)
						draw_line(start,end,Color(Pink.lerp(Color.WHITE,j*.2),fade),2.2,true)
			Cue.MARK:
				var y := -rim-27+20*t
				draw_texture_rect(Mark,Rect2(-16,y-16,32,32),false,Color(Color.WHITE,fade))
			Cue.RECOVERY:
				var rank := actor.pleasure.tolerance_level
				var ink := Mint if rank else Lilac
				for side: int in [-1,1]:
					for j in 3:
						var w := 5.0+3.0*j
						var p := Vector2(side*(rim*(.63+.17*j)+14*t),-rim*(.82-.12*j)-31*t)
						var glow := Color(ink,fade*.88)
						draw_circle(p,w,Color(ink,fade*.18),true,-1,true)
						draw_circle(p-Vector2.ONE*w*.32,w*.23,glow,true,-1,true)
				for j in rank:
					var p := Vector2((j-(rank-1)*.5)*11,-rim-8-21*t)
					draw_line(p,p+Vector2(-4,9),Color(ink,fade),3,true)

func _flutter(origin: Vector2, rim: float, t: float) -> void:
	var ratio := actor.pleasure.value/actor.pleasure.maximum
	# Keep the motion inside the gap between floating value columns on either side.
	var at := Vector2(_side*(rim*.47+sin(t*5.8)*6),-rim*.85-48*t)
	var fade := sin(PI*t)*minf(1.0,.29+pressure+.3*ratio)
	var w := 5.0+4.0*ratio+4.5*pressure
	draw_set_transform(origin+at,_side*(.14+.19*sin(6*t)))
	draw_circle(Vector2.ZERO,w*1.38,Color(Pink,fade*.16),true,-1,true)
	draw_texture_rect(Heart,Rect2(-w,-w*.88,w*2,w*1.76),false,Color(1,.88,.9,fade))
	draw_set_transform(origin)

func _contact(rim: float, t: float) -> void:
	var tint := Color("#f3c7bc") if actor.pleasure.lock_left > 0.0 else Color("#d8dfef")
	var ground := rim*.55
	var fade := (1.0-t)*(1.0-t)
	# Flattened dust dragged along the floor, followed by the lighter flecks.
	for side: int in [-1,1]:
		for j in 7:
			var travel := (1.0-pow(1.0-t,3.0))*(19.0+float((j*23)%41))*_weight
			var x := side*(rim*.65+travel)
			var y := ground+float((j*7)%9)-_weight*sin(t*PI)*(6+float((j*13)%24))
			var at := Vector2(x,y)
			var length := 3.0+(12.0 if j<3 else 5.0)*fade
			draw_line(at,at+Vector2(side*length,(-4 if j>3 else 0)*fade),Color(tint,fade*.88),2.4,true)
			if j < 3:
				draw_circle(at,3+10*t,Color(tint,fade*.3),true,-1,true)
