extends Node2D

const Actor := preload("res://player/player.gd")
const Spell := Actor.Spell
const Effect := Spell.Effect
const Openable := preload("res://factory/openable.gd")
const ManaSpring := preload("res://factory/mana_spring.gd")
enum Cue { TRANSFER = -4, REVEALED, DEPLETED, FIZZLE }
const WARNING_SECONDS := 3
# Flashes know only their effect. Spells that share one share its colour.
static var TINT := _tints()

static func _tints() -> Dictionary:
	var tints := {}
	for spell in Actor.Talents.SPELLS: tints[spell.effect] = spell.tint
	tints.make_read_only()
	return tints

class Flash:
	var origin: Vector2
	var effect: int
	var travel: Vector2
	var radius: float
	var age := 0.0
	var duration := 0.6

var actor: Actor
var fixture: Openable
var spring: ManaSpring
var flashes: Array[Flash] = []

func bind(caster: Actor) -> void:
	actor = caster
	z_index = 4
	actor.spell_cast.connect(_on_cast)
	actor.visibility_spell_changed.connect(_on_visibility)
	set_process(false)

func set_spring(next: ManaSpring) -> void:
	if spring and spring.remaining == 0.0:
		flash(Cue.DEPLETED, spring.global_position)
	spring = next
	set_process(true)
	queue_redraw()

func _on_visibility(active: bool) -> void:
	if active:
		set_process(true)
	else:
		flash(Cue.REVEALED, actor.global_position)

func sync_cast() -> void:
	fixture = actor.casting_fixture() as Openable
	set_process(true)
	queue_redraw()

func _on_cast(spell: Spell, result: Spell.Result, _method: Spell.Method) -> void:
	if result == Spell.Result.STARTED:
		sync_cast()
		return
	# Invisibility can skip every subsequent idle frame. Clear the last chant now.
	if not actor.casting: queue_redraw()
	if result == Spell.Result.FAILED:
		flash(Cue.FIZZLE, actor.global_position)
	elif result == Spell.Result.SUCCESS and spell.effect not in [Effect.BOLT, Effect.BURST, Effect.DAZZLE]:
		var point := actor.global_position
		if spell.effect == Effect.UNLOCK and is_instance_valid(fixture):
			point = fixture.handle_toward(point)
		flash(spell.effect, point)

func flash(effect: int, point: Vector2, radius := 0.0) -> Flash:
	var f := Flash.new()
	f.origin = to_local(point)
	f.effect = effect
	f.radius = radius
	if effect == Effect.DAZZLE: f.duration = 0.5
	if effect == Effect.BURST: f.duration = 0.4
	if effect == Cue.FIZZLE: f.duration = 0.28
	if effect in [Cue.DEPLETED, Cue.REVEALED]: f.duration = 0.42
	flashes.append(f)
	set_process(true)
	queue_redraw()
	return f

func transfer(from: Vector2, to: Vector2) -> void:
	var f := flash(Cue.TRANSFER, from)
	f.travel = to_local(to) - f.origin
	f.duration = clampf(0.19 + f.travel.length() / 650.0, 0.20, 0.46)

func _process(delta: float) -> void:
	if flashes.is_empty() and not actor.casting and not spring and actor.invisible_left > WARNING_SECONDS:
		return
	for i in range(flashes.size() - 1, -1, -1):
		var f := flashes[i]
		f.age += delta
		if f.age >= f.duration: flashes.remove_at(i)
	queue_redraw()
	if flashes.is_empty() and not actor.casting and not spring and actor.invisible_left <= 0.0:
		set_process(false)

func _draw() -> void:
	if spring:
		_mana_stream(to_local(spring.global_position), to_local(actor.global_position), spring.phase)
	if actor.invisible_left > 0 and actor.invisible_left <= WARNING_SECONDS:
		draw_set_transform(to_local(actor.global_position))
		_cloak_warning(actor.invisible_left)
	if actor.casting:
		draw_set_transform(to_local(actor.global_position))
		_chant(actor.casting.effect, actor.cast_progress, actor.bolt_charge)
		if actor.casting == Actor.BOLT:
			var facing := actor.bolt_aim if not actor.bolt_aim.is_zero_approx() else Vector2.UP.rotated(actor.marker.global_rotation)
			_charge_orb(facing*12.,actor.cast_progress,actor.bolt_charge)
		if actor.casting == Actor.BOLT and not actor.bolt_aim.is_zero_approx() and not actor.capture_arm:
			var dir := actor.bolt_aim
			var tip := dir*28.0
			draw_line(dir*15.0,tip,TINT[Effect.BOLT],1.2,true)
			for side in [-1,1]:
				draw_line(tip,tip-dir*5.0+dir.orthogonal()*3.0*side,Color.WHITE,1.3,true)
	for f in flashes:
		draw_set_transform(f.origin)
		var t := f.age / f.duration
		match f.effect:
			Cue.TRANSFER: _transfer(f.travel, t)
			Cue.REVEALED, Cue.DEPLETED: _dissolve(t, f.effect == Cue.DEPLETED)
			_: _release(f.effect, t, f.radius)

func _spark(at: Vector2, r: float, tint: Color) -> void:
	if r < 0.05: return
	var x := Vector2.RIGHT * r * 0.75
	var y := Vector2.DOWN * r
	draw_colored_polygon(PackedVector2Array([at-y, at+x*0.25, at+y, at-x*0.25]), tint)
	draw_colored_polygon(PackedVector2Array([at-x, at-y*0.22, at+x, at+y*0.22]), tint)

func _transfer(travel: Vector2, t: float) -> void:
	var progress := smoothstep(0.0, 0.81, t)
	var lift := minf(10.0, travel.length() * 0.16)
	var head := travel * progress + Vector2.UP * sin(progress * PI) * lift
	var previous := head
	for i in range(1, 9):
		var u := smoothstep(0.0, 0.81, t - 0.023 * i)
		var p := travel * u + Vector2.UP * sin(u * PI) * lift
		var weight := 1.0 - i / 9.0
		draw_line(previous, p, Color(0.67, 0.55, 1.0, weight), 2.0 * weight, true)
		previous = p
	var fade := 1.0 - smoothstep(0.81, 1.0, t)
	draw_circle(head, 3.1, Color(0.58, 0.40, 1.0, fade * 0.44), true, -1, true)
	_spark(head, 3.2 * fade, Color.WHITE)
	if t > 0.72:
		draw_arc(travel, 2.0 + 21.0 * (t - 0.72), 0, TAU, 28, Color(0.85, 0.74, 1.0, fade), 0.8, true)

func _mana_stream(source: Vector2, target: Vector2, phase: float) -> void:
	# Curve around the sprite even when the player stands directly over the wisp.
	var towards := source - target
	var side := towards.normalized() if towards.length_squared() > 1.0 else Vector2.RIGHT
	var end := target + side * 7.0
	var bend := side.orthogonal() * (7.0 + sin(phase * 2.0))
	var control := source.lerp(end, 0.5) + bend
	if towards.length() < 10.0:
		control += side * 10.0
	var ribbon := PackedVector2Array()
	for i in 17:
		var t := i / 16.0
		ribbon.append(source.lerp(control, t).lerp(control.lerp(end, t), t))
	draw_polyline(ribbon, Color("#4778ff62"), 2.5, true)
	draw_polyline(ribbon, Color("#88eaffba"), 0.55, true)
	for i in 3:
		var t := fposmod(phase * (5.0 / TAU) + i / 3.0, 1.0)
		var p := source.lerp(control, t).lerp(control.lerp(end, t), t)
		draw_circle(p, 1.5, Color("#67ccff77"), true, -1, true)
		_spark(p, 1.25 + 0.4 * sin(t * PI), Color("#eeffff"))
	_spark(end, 2.2 + 0.55 * sin(phase * 15.0), Color("#a8fbff"))

func _cloak_warning(seconds: float) -> void:
	# Each shard lasts a second. Keep the facing arrow and the character clear.
	for i in 3:
		var fraction := clampf(seconds - i, 0.0, 1.0)
		if fraction == 0.0: continue
		var p := Vector2(4.4 * (i - 1), -15.5)
		var size := Vector2(1.55, 2.25) * (0.7 + 0.3 * fraction)
		var diamond := PackedVector2Array([p - Vector2(0, size.y), p + Vector2(size.x, 0),
			p + Vector2(0, size.y), p - Vector2(size.x, 0)])
		draw_colored_polygon(diamond, Color("#132538"))
		draw_polyline(PackedVector2Array([diamond[0],diamond[1],diamond[2],diamond[3],diamond[0]]), Color("#94e5ff"), 0.55, true)
		_spark(p, 1.7 * fraction, Color.WHITE)

func _dissolve(t: float, depleted: bool) -> void:
	var fade := 1.0 - smoothstep(0.25, 1.0, t)
	var tint := Color(Color("#9cefff"), fade)
	var radius := 10.0 * (1.0 - t) if depleted else 8.0 + 7.0 * t
	for i in 7:
		var angle := TAU * i / 7.0 + t * 0.9
		var p := Vector2.from_angle(angle) * radius
		draw_arc(Vector2.ZERO, radius, angle - 0.44, angle - 0.1, 8, Color(tint, 0.66 * fade), 0.65, true)
		_spark(p, 1.9 * fade, tint)
	if depleted:
		_spark(Vector2.ZERO, 5.5 * sin(PI * t), Color(Color.WHITE, fade))

func _charge_orb(point: Vector2, progress: float, charge: float) -> void:
	if progress <= .01: return
	var energy := (.36+.64*charge)*progress
	var r := 2.2+3.*energy
	var tint: Color = TINT[Effect.BOLT]
	draw_circle(point,r*1.65,Color(tint,.23*energy))
	for i in 4:
		var angle := PI*.5*i+charge*TAU
		var at := point+Vector2.from_angle(angle)*(r+2.)
		draw_arc(point,r+2.,angle+.18,angle+1.1,12,Color(tint,energy),.7,true)
		_spark(at,1.6*energy,Color.WHITE)
	draw_circle(point,r*energy,Color(tint,progress),true,-1,true)
	draw_circle(point,r*energy*.62,Color("#fff8ff"),true,-1,true)

# An open center leaves the player and the targeting arrow readable.
func _seal(radius: float, spin: float, count: int, tint: Color) -> void:
	var step := TAU/count
	for i in count:
		var a := step*i+spin
		var d := Vector2.from_angle(a)
		var center := d*radius
		var along := d*2.1
		var across := d.orthogonal()*1.15
		draw_arc(Vector2.ZERO,radius,a+.12,a+step-.12,12,Color(tint,.65*tint.a),.55,true)
		draw_colored_polygon(PackedVector2Array([center+along,center+across,center-along,center-across]),tint)
		draw_line(center-along*1.7,center-along,Color(Color.WHITE,tint.a),.55,true)

func _chant(effect: int, progress: float, charge: float) -> void:
	var tint := Color(TINT[effect], 0.58 + 0.4 * progress)
	var r := 12.0 - progress * 2.0
	var spin := progress * PI + charge * TAU
	_seal(r+4.2,-spin*.42,6,Color(tint,.28+.56*progress))
	draw_arc(Vector2.ZERO, r+2.5,-PI/2,TAU*progress-PI/2,64,Color(tint,0.9),0.65,true)
	for i in 9:
		var phase := fposmod(i*0.37 + progress*2.0 + charge,1.0)
		var d := Vector2.from_angle(i*TAU/9.0 - spin*0.35)
		var p := d*(r+7.0*(1.0-phase))
		draw_line(p,p+d*1.5,Color(tint,sin(phase*PI)*0.85),0.7,true)
	for i in 3:
		var a := spin + i * TAU / 3.0
		draw_arc(Vector2.ZERO, r, a, a + 1.34, 20, Color("#24203c99"), 1.0, true)
		draw_arc(Vector2.ZERO, r, a, a + 1.34, 20, tint, 0.48, true)
		_spark(Vector2.from_angle(a + 1.58) * r, 1.0 + progress * 0.6, tint)

func _release(effect: int, t: float, radius: float) -> void:
	var out := 1.0 - pow(1.0 - t, 3.0)
	var alpha := 1.0 - smoothstep(0.30, 1.0, t)
	var tint := Color(TINT.get(effect, Color("#d6abc4")), alpha)
	var core := Color(Color.WHITE, alpha)
	match effect:
		Effect.DAZZLE:
			# A single bright pulse, then a corona that settles on the actual hit radius.
			var front := radius * (1.0 - pow(1.0 - minf(t*2.8,1.0),3.0))
			var flare := 1.0-smoothstep(0.04,0.6,t)
			_seal(14.+out*9.,-.48*out,8,Color(tint,alpha))
			draw_circle(Vector2.ZERO,front,Color(tint,0.18*flare))
			draw_arc(Vector2.ZERO,front,0,TAU,96,Color(tint,0.16*alpha),4.0,true)
			draw_arc(Vector2.ZERO,front,0,TAU,96,tint,0.96,true)
			draw_arc(Vector2.ZERO,front*0.95,0,TAU,96,Color(core,flare),0.46,true)
			for i in 16:
				var a := TAU*i/16.0
				var d := Vector2.from_angle(a)
				var point := d * front
				var edge := d.orthogonal() * (0.45 + 1.4*flare)
				if front > 0.01 and flare > 0.01:
					var root := point * (0.28+0.46*out)
					draw_colored_polygon(PackedVector2Array([root-edge,point,root+edge]),Color(tint,flare*0.85))
				draw_arc(Vector2.ZERO,front*0.84,a+0.04+t*0.22,a+0.29+t*0.22,12,Color(tint,0.65*alpha),0.52,true)
				_spark(point*0.89, (3.6 if i%4==0 else 1.7)*alpha,core)
			_spark(Vector2.ZERO, 12.0*flare,Color(tint,flare*0.7))
		Effect.BURST:
			var front := radius * (1.0 - pow(1.0 - minf(t*2.1,1.0),3.0))
			var heat := (1.0-t)*(1.0-t)
			# Two counter-rotating triangles break apart inside the blast radius.
			for side in [-1,1]:
				var corners := PackedVector2Array()
				for i in 4:
					var a: float = i*TAU/3.+side*(PI/6.+.55*t)
					corners.append(Vector2.from_angle(a)*radius*(.42+.48*out))
				draw_polyline(corners,Color("#ab65ff",.38*alpha),2.4,true)
				draw_polyline(corners,Color("#ffeaff",alpha),.58,true)
			draw_circle(Vector2.ZERO,front,Color("#7033df",heat*0.24))
			draw_circle(Vector2.ZERO,radius*0.28*heat,Color("#f2ddff",heat))
			for i in 12:
				var a := i * TAU/12.0
				var dir := Vector2.from_angle(a)
				var extent := front * (0.58 + 0.1*(i*7%5))
				var end := dir * extent
				var wing := dir.orthogonal()*2.4*heat
				if extent > 0.01:
					draw_colored_polygon(PackedVector2Array([end*0.36-wing,end,end*0.36+wing]),Color("#eaaaff",alpha))
				draw_line(end*0.62,end,core,0.65,true)
				draw_arc(Vector2.ZERO,front,a+0.03+t*0.3,a+0.47+t*0.3,12,tint,0.65+heat*2.0,true)
				draw_arc(Vector2.ZERO,front*0.76,a-t*0.42,a+0.3-t*0.42,10,Color("#ffbcea",alpha),0.8,true)
				_spark(end,1.9*alpha,core)
		Effect.PERCEPTION:
			for i in 24:
				var d := Vector2.from_angle(i*TAU/24.)
				var r := 8.+39.*t
				draw_line(d*r,d*(r-(4. if i%3==0 else 1.55)),Color(tint,alpha*.68),.5,true)
			for i in 4:
				var a := i*PI/2 + out*0.8
				var r := 8.0 + 39.0*t
				draw_arc(Vector2.ZERO,r,a,a+0.62,18,Color(tint,0.22*alpha),3.8,true)
				draw_line(Vector2.from_angle(a)*(r-2.5),Vector2.from_angle(a)*(r+1.5),core,0.72,true)
			draw_arc(Vector2.ZERO, 8.0 + 39.0 * t, 0, TAU, 90, tint, 0.6, true)
			var p := Vector2(0, -13.0 - out * 2.0)
			for side in [-1, 1]:
				draw_polyline(PackedVector2Array([p-Vector2(6,0),p+Vector2(-3,side*2.2),p+Vector2(0,side*3),p+Vector2(3,side*2.2),p+Vector2(6,0)]), tint, 0.7, true)
			draw_circle(p, 1.6, core)
		Effect.UNLOCK:
			_seal(14.+out*3.,out*.72,5,tint)
			for i in 4:
				var angle := i*PI/2+out*PI/2
				draw_arc(Vector2.ZERO,8.5+3.0*out,angle,angle+1.1,16,tint,0.65,true)
				_spark(Vector2.from_angle(angle)*(8.5+3.0*out),1.8*alpha,core)
			var p := Vector2(0, -7.0 - out * 5.0)
			draw_arc(p + Vector2(0, -1.8 - 2.1 * out), 2.3, PI, TAU, 16, tint, 0.9, true)
			draw_line(p + Vector2(-2.3, -4), p, tint, 0.9, true)
			draw_rect(Rect2(p - Vector2(3.6, 1.5), Vector2(7.2, 5)), tint)
			draw_circle(p + Vector2.DOWN, 0.95, Color("#432e61", alpha))
			_spark(p + Vector2(5.0, -4.0), 2.0, core)
		Effect.MUSCLE:
			for side in [-1,1]:
				var a: float = side*PI*.5
				draw_arc(Vector2.ZERO,10.+5.*out,a-1.2,a+1.2,24,Color(tint,alpha*.48),1.8,true)
			for i in 8:
				var p := Vector2.from_angle(i*TAU/8)*Vector2(11,5)
				var h := fposmod(i*0.37+t,1.0)
				draw_line(p-Vector2.DOWN*h*14.0,p-Vector2.DOWN*h*19.0,Color(tint,sin(PI*h)*alpha),0.9,true)
			for i in 2:
				var p := Vector2(0, -7.0 - 9.0 * out - i * 3.2)
				draw_polyline(PackedVector2Array([p+Vector2(-4,2),p,p+Vector2(4,2)]),tint,1.35,true)
		Effect.BLADE:
			for i in 3:
				var a := -2.48+i*.91
				var dir := Vector2.from_angle(a)
				var hilt := dir*(10.+out*2.)
				var length := 12.*sin(PI*clampf((t-.06*i)/.88,0.,1.))
				if length < .2: continue
				var edge := dir.orthogonal()
				var point := hilt+dir*length
				draw_colored_polygon(PackedVector2Array([hilt-edge*1.45,point,hilt+edge*1.45]),tint)
				draw_line(hilt,point,core,.66,true)
				draw_line(hilt-edge*2.5,hilt+edge*2.5,core,.92,true)
				_spark(point,1.8*alpha,core)
			for i in 3:
				var p := Vector2((i - 1) * 5, 2 - i * 2)
				var d := Vector2(6, -11)
				var cut := smoothstep(i*0.07,0.46+i*0.07,t)
				if cut <= t*0.5+0.001: continue
				var tip := p + d * (2.0 * cut - 1.0)
				draw_line(p-d*(1.0-t),tip,Color("#916aff",0.27*alpha),3.0,true)
				var edge := d.orthogonal().normalized() * 0.7
				draw_colored_polygon(PackedVector2Array([p-d*(1.0-t),tip-edge,tip+edge]), tint)
				_spark(tip, 1.6, core)
		Effect.CALM:
			_seal(13.+sin(t*PI)*5.,out*.56,6,Color(tint,.6*alpha))
			for i in 2:
				var ripple := smoothstep(i*0.18,1.0,t)
				draw_arc(Vector2.ZERO,7.0+ripple*15.0,0,TAU,60,Color(tint,0.68*sin(PI*ripple)),0.7,true)
			for i in 6:
				var a := TAU * i / 6 + out * 0.45
				var p := Vector2.from_angle(a) * (7.0 + out * 5.0)
				draw_arc(p, 3.5 * out, a - 1.95, a + 1.95, 24, tint, 0.6, true)
				_spark(p, 1.5, core)
		Effect.TELEPORT, Effect.BLINK:
			for side in [-1,1]:
				var x: float = side*(6.+10.*out)
				draw_line(Vector2(x,-19.*alpha),Vector2(x,13.*alpha),Color(tint,.3*alpha),2.8,true)
				_spark(Vector2(x,-12.+t*19.),3.*alpha,core)
			for i in 10:
				var p := Vector2.from_angle(i*TAU/10)*Vector2(12,5)
				var h := (1.0-out)*(15.0+i%3*4)
				draw_line(p-Vector2.DOWN*h,p-Vector2.DOWN*(h+6.0*alpha),Color(tint,0.65*alpha),0.76,true)
			for i in 3:
				var a := TAU * i / 3.0 + out * PI
				var r := 4.0 + 12.0 * out
				draw_arc(Vector2.ZERO, r, a, a + 1.55, 24, tint, 1.0, true)
				draw_arc(Vector2.ZERO, r * 0.78, -a, -a + 1.2, 24, Color(Color("#c6a9ff"), alpha), 0.7, true)
				_spark(Vector2.from_angle(a) * r, 2.7 * alpha, core)
		Effect.INVISIBLE, Effect.DECOY:
			for side in [-1,1]:
				var drift := out if effect == Effect.DECOY else 1.0-out
				var center := Vector2(side*10.0*drift,0)
				for j in 3:
					var p := center+Vector2(side*8.,j*6.-6.)
					_spark(p,alpha*(1.3+drift),core)
				draw_arc(center,7.5,-PI/2*side,PI/2*side,22,Color(tint,alpha*0.7),0.8,true)
				for j in 5:
					var y := -6.0 + j*3.0
					var x: float = side*(6.5-absf(y)*0.55)
					draw_line(center+Vector2(x,y),center+Vector2(x-side*5.0*drift,y),Color(tint,alpha*0.48),0.75,true)
			for i in 10:
				var d := Vector2.from_angle(TAU * i / 10.0)
				var p := d * (8 + out * 5) - Vector2.DOWN * (i % 3) * 3 * out
				if effect == Effect.INVISIBLE:
					draw_line(p, p + Vector2.DOWN * 5.0 * (1.0 - t), tint, 0.65, true)
				_spark(p, (1.7 if i % 2 else 2.4) * (1.0 - t), tint)
		_:
			for i in 6:
				var p := Vector2.from_angle(i * TAU / 6.0) * (11.0 - out * 4.0)
				draw_line(p, p * 0.8, tint, 0.65, true)
