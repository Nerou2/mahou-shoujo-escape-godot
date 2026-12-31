extends "res://factory/iron_skill_fx.gd"

const Atlas := preload("res://factory/art/skins/iron_base.png")
const Girl := preload("res://factory/art/patrol_iron.png")
const Triad := preload("res://factory/art/patrol_iron_triad.png")
const Options := preload("res://factory/display_options.gd")
const TurretIcon := preload("res://factory/art/restraint_turret.svg")
const Tile := 128
const Scale := .4
const Ink := Color("#111725")
# Each attack yaw has a matching torso and pair of sockets in bake_iron.cjs.
const YawStep := PI/24
var deploy_site := Vector2.INF
var turn := 0
var shoulder_axis := Vector2.RIGHT
var chest_axis := Vector2(0,.225)
static var _icon := AtlasTexture.new()
var portrait: AtlasTexture:
	get: return icon()

static func active_sheet() -> Texture2D:
	if Options.iron_triad: return Triad
	return Girl if Options.iron_skin == Options.Skins.IRON else Atlas

static func icon() -> AtlasTexture:
	var sheet := active_sheet()
	if _icon.atlas != sheet:
		_icon.atlas = sheet
		_icon.region = Rect2(0,0,Tile,Tile)
		_icon.filter_clip = true
	return _icon

# All joints and attack targets share the same screen-aligned space.
func _part(u, frame: int, pos: Vector2, angle: float, side: int, tint: Color) -> void:
	u.draw_set_transform(pos.rotated(-u.global_rotation),angle-u.global_rotation,Vector2(side*Scale,Scale))
	u.draw_texture_rect_region(active_sheet(),Rect2(-Tile/2,-Tile/2,Tile,Tile),Rect2(frame%6*Tile,floori(frame/6.0)*Tile,Tile,Tile),tint)
	u.draw_set_transform(Vector2.ZERO,-u.global_rotation)

func _turn_to_target(u, wind: float) -> void:
	var facing: Vector2 = u.aim
	var amount := smoothstep(0,.46,wind)
	match u.act:
		u.Act.DEPLOY, u.Act.RETRACT: amount = 1
		u.Act.FREE:
			amount = 1-smoothstep(.24,1,1-remaining/Duration)
			facing = point-origin if action in [u.Act.BREACH,u.Act.HOLD] else direction
			if action==u.Act.PULSE: amount = 0
		u.Act.PULSE: amount = 0
		u.Act.HOLD:
			facing = u.actor.global_position-u.global_position
			amount = 1
		u.Act.CHARGE: amount = 1
		u.Act.BREACH:
			facing = u.panel.global_position-u.global_position
			amount = smoothstep(0,.22,4-u.left)
	if u.special.phase != u.special.Phase.IDLE:
		facing = u.special.axis
		amount = 1
	turn = roundi(atan2(-facing.x,facing.y)*amount/YawStep) if not facing.is_zero_approx() else 0
	var yaw := turn*YawStep
	var incline := sin(deg_to_rad(13+30*absf(sin(yaw))))
	shoulder_axis = Vector2(cos(yaw),sin(yaw)*incline)
	chest_axis = Vector2(-sin(yaw),cos(yaw)*incline)

func _link(u, a: Vector2, b: Vector2, tint: Color) -> void:
	var axis := b-a
	var length := axis.length()
	if length<.6: return
	var dir := axis/length
	var normal := dir.orthogonal()
	u.draw_line(a,b,Ink,5.2)
	u.draw_line(a,b,Color("#7992aa")*tint,3.7)
	u.draw_line(a+normal*.55,b+normal*.55,Color("#d9e9f1")*tint,1.05)
	if length<6: return
	var sleeve := a+dir*minf(10,length*.62)
	u.draw_line(a,sleeve,Ink,6.5)
	u.draw_line(a,sleeve,Color("#405672")*tint,5)
	u.draw_line(a+normal,sleeve+normal,Color("#849fb5")*tint,1.2)
	for d in [0,2]:
		var collar: Vector2 = sleeve-dir*d
		u.draw_line(collar-normal*2.9,collar+normal*2.9,Ink,1.6)
	u.draw_line(sleeve-normal*2.35,sleeve+normal*2.35,Amber*tint,.9)

func _arm(u, side: int, center: Vector2, stride: float, slump: float, wind: float, tint: Color) -> void:
	var socket := center+shoulder_axis*side*13.6+Vector2(0,-2+stride*side*.65+slump*3)
	var wrist := socket+Vector2(side*(1.6+slump*2),10+stride*side)
	var angle := side*(-.08+slump*.75)
	var closed := false
	var stretch := 0.0
	var target := Vector2.ZERO
	var returning: bool = u.act==u.Act.FREE and remaining>0
	var pose: int = action if returning else u.act
	var hold := 1-smoothstep(.09,1,1-remaining/Duration) if returning else 1.0
	var forward: Vector2 = direction if returning else u.aim
	var basis := -side
	match pose:
		u.Act.DEPLOY, u.Act.RETRACT:
			var grip := smoothstep(.03,.48,wind) if pose==u.Act.DEPLOY else 1.0-smoothstep(.08,.9,wind)
			wrist = wrist.lerp(shoulder_axis*side*8-chest_axis*6+Vector2(0,10),grip)
			angle += side*.58*grip
			closed = grip>.52
		u.Act.HOLD:
			target = point-u.global_position if returning else u.actor.global_position-u.global_position
			stretch = 1
			closed = true
		u.Act.HAMMER:
			wrist += Vector2(side*3,-22)*smoothstep(0,.62,wind)*(1-smoothstep(.81,.99,wind))*hold
			closed = true
		u.Act.CLAW,u.Act.LEAD,u.Act.JAB:
			target = forward
			stretch = 0.0 if pose==u.Act.JAB and side<0 else smoothstep(.66,.96,wind)
			wrist += Vector2(side*3,-6)*smoothstep(0,.55,wind)*hold
			closed = wind>.955
		u.Act.BREACH:
			target = point-u.global_position if returning else u.panel.global_position-u.global_position
			stretch = 1 if returning else smoothstep(0,.22,4-u.left)
			closed = sin(u.left*24)*side>0
		u.Act.SWEEP:
			# Unfold outwards, then scissor through the cone in the last third.
			target = forward.rotated(basis*sweep_angle(wind))*(u.SWEEP_RADIUS-2)
			stretch = smoothstep(.02,.53,wind)
			closed = wind>.88
		u.Act.PULSE:
			wrist += Vector2(side*7,-13)*wind*hold
			angle = -side*wind*hold*1.88
		u.Act.WINDUP, u.Act.CHARGE:
			target = forward*23
			stretch = smoothstep(0,.72,wind) if pose==u.Act.WINDUP else 1.0
			closed = true
	stretch *= hold
	if stretch>0:
		var dir := target.normalized()
		var reach := target-dir*9
		if pose!=u.Act.SWEEP:
			var lateral := dir.rotated(-PI/2)
			reach += lateral*side*6
		if pose==u.Act.BREACH: reach += dir*sin(u.left*24)*side*3
		wrist = wrist.lerp(reach,stretch)
		if pose==u.Act.SWEEP:
			var start := Vector2.DOWN.angle_to(forward.rotated(basis*1.65))
			angle += (angle_difference(angle,start)+basis*(sweep_angle(wind)-1.65))*stretch
		else:
			angle = lerp_angle(angle,Vector2.DOWN.angle_to(dir),stretch)
	var bend := (Vector2(side*4,2)).lerp(shoulder_axis*side*6+Vector2.DOWN*1.5,stretch)
	if pose==u.Act.SWEEP: bend += target.normalized().rotated(basis*.8)*stretch*7
	var elbow := socket.lerp(wrist,.48)+bend
	_link(u,socket,elbow,tint)
	_link(u,elbow,wrist,tint)
	u.draw_circle(elbow,3.25,Ink)
	u.draw_circle(elbow,2.45,Color("#657e93")*tint)
	u.draw_circle(elbow,1.8,Ink)
	u.draw_circle(elbow,1.08,Amber*tint)
	if turn==0:
		_part(u,2,socket,slump*side*.24,side,tint)
	else:
		var mirror := signi(turn)
		var frame := 6+(absi(turn)-1)*3+(1 if side*mirror<0 else 2)
		_part(u,frame,socket,0,mirror,tint)
	_part(u,4 if closed and hold>.37 else 3,wrist,angle,side,tint)
	if pose==u.Act.PULSE:
		var jet := wrist+Vector2.DOWN.rotated(angle)*8
		if wind>.4 and not returning:
			var bolt := PackedVector2Array([center])
			for i in range(1,7):
				bolt.append(center.lerp(jet,i/7.0)+Vector2.UP*sin(i*11+floorf(wind*14)*5)*2)
			bolt.append(jet)
			u.draw_polyline(bolt,Color(Violet,.35*wind),2.3)
			u.draw_polyline(bolt,Color("#f4eaff",wind),.65)
		u.draw_circle(jet,4,Color(Violet,wind*hold*.45))
		u.draw_circle(jet,1.9*wind*hold,Hot)
	elif pose in [u.Act.CLAW,u.Act.LEAD,u.Act.JAB] and stretch>.1:
		var back := Vector2.UP.rotated(angle)
		u.draw_line(wrist,wrist+back*11,Color(Danger,.52*stretch),1.2)
	elif pose==u.Act.BREACH and not returning and stretch>.93:
		_sparks(u,target+target.normalized().orthogonal()*side*5,fposmod(u.left*4+side*.25,1),Amber,6,13)

const OrbOffsets := [Vector2(-46,-33),Vector2(0,-58),Vector2(46,-33)]
const OrbLight := [Color("#ffca32"),Color("#48deff"),Color("#ae62ff")]

func _orbs(u, center: Vector2, tint: Color, slump: float, brace: float) -> void:
	# Keep the arc facing the camera through a turn, independent of claw reach.
	for i in OrbOffsets.size():
		var phase: float = u._drive_phase*.6+i*TAU/3
		var offset: Vector2 = OrbOffsets[i]*Scale
		if i!=1 and (u.act==u.Act.HAMMER or (u.act==u.Act.FREE and remaining>0 and action==u.Act.HAMMER)):
			offset += Vector2((i-1)*5,-8)*smoothstep(0,.62,brace)
		offset += Vector2(cos(phase)*.55,sin(phase)*1.1)*(1-slump)
		var pos := Vector2(center.x*.55,minf(center.y,0))+offset
		u.draw_circle(pos,6.4,Color(OrbLight[i],(.18+.06*cos(phase))*(1-slump)))
		_part(u,78+i+(3 if cos(phase)>0 else 0),pos,0,1,tint)

func paint(u) -> void:
	u.draw_set_transform(Vector2.ZERO,-u.global_rotation)
	var wind := clampf(1-u.left/u.windup_time(),0,1)
	if u.act==u.Act.FREE and remaining>0: wind = 1
	_turn_to_target(u,wind)
	warning(u,wind)
	var broken: bool = u.health<=0
	var slump: float = 1.0 if broken else u._tilt
	var stride: float = sin(u._drive_phase)*u._drive
	var hit := clampf(u._flash_left/u.HIT_FLASH,0,1)
	var tint := Color.WHITE.lerp(Color("#677389"),slump*.85)*(1+hit*.85)
	var center := Vector2(0,-5+slump*5+absf(stride)-hit*1.6)
	if Options.iron_triad: center.y += 3*(1-slump)
	var brace := 0.0
	match u.act:
		u.Act.DEPLOY, u.Act.RETRACT:
			brace = smoothstep(.0,.48,wind) if u.act==u.Act.DEPLOY else 1.0-smoothstep(.08,.9,wind)
			center.y += 2.5*brace
		u.Act.SWEEP,u.Act.CLAW,u.Act.JAB,u.Act.LEAD:
			brace = smoothstep(0,.52,wind)
			center += u.aim.normalized()*(5*smoothstep(.63,.96,wind)-2.2*brace)
		u.Act.WINDUP:
			brace = wind
			center -= u.aim*wind*3
		u.Act.CHARGE: center += u.aim*3
		u.Act.PULSE,u.Act.HAMMER: brace = wind
		u.Act.FREE:
			if remaining>0:
				brace = remaining/Duration
				if action in [u.Act.SWEEP,u.Act.CLAW,u.Act.JAB,u.Act.LEAD,u.Act.CHARGE]:
					center += direction.normalized()*3*brace*cos((1-brace)*PI*1.5)
	center.y += brace*1.35
	u.draw_set_transform(Vector2(0,11).rotated(-u.global_rotation),-u.global_rotation,Vector2(1,.42))
	u.draw_circle(Vector2.ZERO,17,Color("#080e1a85"))
	for s in [-1,1]:
		var stance := 6.4 if Options.iron_triad else 5.0
		_part(u,5,Vector2(s*(stance+brace*1.4),11-stride*s*2.8),s*slump*.3,s,tint)
	var near := signi(turn) if absi(turn)>=2 and absi(turn)<=22 else 0
	for s in [-1,1]:
		if s!=near: _arm(u,s,center,stride,slump,wind,tint)
	if turn==0:
		_part(u,1,center,slump*.18,1,tint)
	else:
		_part(u,6+(absi(turn)-1)*3,center,0,signi(turn),tint)
	if near!=0: _arm(u,near,center,stride,slump,wind,tint)
	if Options.iron_triad: _orbs(u,center,tint,slump,brace)
	var core := center+chest_axis*7.45
	if broken:
		u.draw_circle(core,3.5,Ink)
		return
	var heat := Violet if u.act==u.Act.PULSE or (remaining>0 and action==u.Act.PULSE) else Amber
	if heat == Amber and u.phase >= 2: heat = Color("#ff6839") if u.phase==2 else Color("#ff3737")
	if u.phase>=2 or u.overheat>0:
		for s in [-1,1]:
			var vent: Vector2 = center+shoulder_axis*s*12
			for i in 3:
				var d := Vector2(-1+i*2,0)
				u.draw_line(vent+d,vent+d+Vector2(.8,-2.8),heat,1.1)
				if u.phase==3 or u.overheat>0:
					var t := fposmod((u._drive_phase+u.overheat)*.8+i*.31,1)
					u.draw_circle(vent+d+Vector2(s*t*4,-t*13),1+t*2,Color("#ddefff",.55*(1-t)))
	if u.overheat>0:
		u.draw_arc(core,5,0,TAU,24,Color.WHITE,1.4)
		u.draw_circle(core,4,Color("#ff4a14"))
	var power: float = .21+.12*sin(u._drive_phase) if u.act==u.Act.FREE else wind
	if absi(turn)<9 and u.act in [u.Act.SWEEP,u.Act.CLAW,u.Act.JAB,u.Act.LEAD,u.Act.PULSE,u.Act.WINDUP]:
		for i in 3:
			var a := i*TAU/3+wind*4
			u.draw_arc(core,5.6,a,a+wind*1.84+.02,12,Color(heat,.9),.85)
		power = wind+.19*sin(wind*23)
	if u.fault>0: power = .45+.4*sin(u.fault*32)
	if absi(turn)<12:
		var facing_scale := 1-.42*smoothstep(6,12,absi(turn))
		u.draw_circle(core,(5+power*3)*facing_scale,Color(heat,.1+power*.14))
		u.draw_circle(core,(1.7+power)*facing_scale,heat)
		u.draw_circle(core,(1+power*.6)*facing_scale,Color.WHITE)
	for i in u.upgrade: u.draw_rect(Rect2(center+Vector2(-7+i*4,10),Vector2(3,1.4)),Amber)
	if u.fault>0:
		var at := core
		for i in 6:
			var f := fposmod((u.left+u.fault)*5+i*.37,1)
			var ray := Vector2.from_angle(i*2.4+floorf((u.left+u.fault)*5))
			u.draw_line(at+ray*(13-f*10),at+ray*(17-f*10),Color(Amber,f),1)
	impact(u)
	if u.shield_left>0: draw_shield(u)
	if u.act in [u.Act.DEPLOY, u.Act.RETRACT]: _deploy(u,wind)

func status_y() -> int:
	return -40 if Options.iron_triad else -28

func _deploy(u, wind: float) -> void:
	var placing: bool = u.act==u.Act.DEPLOY
	var fill := wind if placing else 1.0-wind
	var tint := Amber if placing else Color("#76ecff")
	var center: Vector2 = deploy_site-u.global_position
	if placing:
		# Keep the progress bar above the sparks when deploying toward the top of the screen.
		var top := minf(status_y()-12,center.y-20)
		u.draw_rect(Rect2(-17,top,34,11),Ink)
		u.draw_texture_rect(TurretIcon,Rect2(-16,top+.5,10,10),false)
		u.draw_rect(Rect2(-4,top+4,19,3),Color("#445261"))
		u.draw_rect(Rect2(-4,top+4,19*fill,3),tint)
		u.draw_rect(Rect2(-4+19*fill,top+3.5,.7,4),Hot)
	if not center.is_finite(): return
	var radius := 15.0+4.0*(1.0-fill)
	for side in [-1,1]:
		var pad := center+Vector2(side*9,0)
		u.draw_line(pad, pad+Vector2(side*6,0), Color(tint,.45), 2.4)
		if placing:
			_sparks(u,pad,fposmod(wind*6+.21*side,1.0),Amber,4,5)
	if not placing:
		u.draw_arc(center,radius+wind*5,0,TAU,40,Color(tint,(1.0-wind)*.52),.85,true)
