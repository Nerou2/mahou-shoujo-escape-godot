extends Control

signal finished
const Style := preload("res://factory/interface_finish.gd")
const Tape := preload("res://factory/art/star_tape.svg")
const Gold := Color("#ffdb84")
const Tints := [Color("#66d6ff"),Color("#ca96ff"),Gold]
const Center := Vector2(720,450)
const Hero := Vector2(965,414)
const Night := preload("res://factory/night_ui.gd")
const Film := preload("res://factory/star_film.gd")
var film := Film.new()
var sky_plane := ColorRect.new()
var horizon := ShaderMaterial.new()
const Roll := preload("res://factory/audio/star_roll.wav")
const Jackpot := preload("res://factory/audio/star_gold.wav")
const Win := preload("res://factory/audio/star_win.wav")
const Ivory := Color("#fff9da")
# 150 BPM, one reel stop per eighth note.
const First := 1.6
const Step := .2
const Solo := 2.4
const Pitches := [1.,1.12246,1.18921,1.33484,1.49831,1.68179,1.7818,2.,2.24492,2.37841]
var impact := 0.0
var awards := []
var feature := 0
var spotlight := 0
var next_chime := 0
var highlights := []
var feedback := AudioStreamPlayer.new()
var lens := ShaderMaterial.new()
var bloom := ColorRect.new()
var clock := 0.0
var elapsed := 0.0
var grade := 0
var banner := true
var showcase := false:
	set(value):
		showcase = value
		sky_plane.visible = showcase or grade>0
var halo := GradientTexture2D.new()
var sky := GradientTexture2D.new()
var stars := PackedVector3Array()
var sound := AudioStreamPlayer.new()
var chime := AudioStreamPlayer.new()

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	sky_plane.mouse_filter = MOUSE_FILTER_IGNORE
	sky_plane.show_behind_parent = true
	add_child(sky_plane)
	sky_plane.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	horizon.shader = preload("res://factory/star_sky.gdshader")
	sky_plane.material = horizon
	sky_plane.hide()
	bloom.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bloom)
	bloom.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	lens.shader = preload("res://factory/star_lens.gdshader")
	bloom.material = lens
	texture_filter = TEXTURE_FILTER_LINEAR
	halo.gradient = Gradient.new()
	halo.gradient.offsets = PackedFloat32Array([0,.14,.45,1])
	halo.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.68),Color(1,1,1,.19),Color(1,1,1,0)])
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(.5,.5)
	halo.fill_to = Vector2(1,.5)
	halo.width = 256
	halo.height = 256
	sky.gradient = Gradient.new()
	sky.gradient.colors = PackedColorArray([Color("#090f26"), Color("#24224d"), Color("#070e20")])
	sky.gradient.offsets = PackedFloat32Array([0,.54,1])
	sky.fill_to = Vector2(0,1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2875
	var grain := PackedByteArray()
	grain.resize(256*256)
	for i in grain.size(): grain[i] = rng.randi() & 255
	horizon.set_shader_parameter("grain", ImageTexture.create_from_image(Image.create_from_data(256,256,false,Image.FORMAT_L8,grain)))
	for i in 340:
		stars.append(Vector3(rng.randf_range(-420,1860),rng.randf_range(-180,1080),rng.randf_range(.5,2)))
	sound.bus = preload("res://factory/audio_mix.gd").route(&"Interface")
	add_child(sound)
	chime.bus = sound.bus
	chime.stream = preload("res://factory/audio/star_stop.wav")
	chime.max_polyphony = 2
	add_child(chime)
	feedback.bus = sound.bus
	feedback.volume_db = -14
	feedback.stream = preload("res://factory/audio/ui_success.wav")
	add_child(feedback)

static func stop_at(index: int) -> float:
	return First+Step*index

static func fitted_size(font: Font, text: String, points: int, width: float) -> int:
	var extent := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x
	if extent <= width: return points
	var size := maxi(14,floori(points*width/extent))
	while size > 14 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > width:
		size -= 1
	return size

func play(prizes: Array) -> void:
	feedback.stop()
	sky_plane.show()
	awards = prizes
	feature = 0
	highlights.clear()
	for i in awards.size():
		if awards[i].stars>awards[feature].stars: feature = i
		if awards[i].stars==5:
			var award: Dictionary = awards[i]
			award.label_size = fitted_size(Style.Display,award.label,79,485)
			award.category_size = fitted_size(Style.Display,award.category,30,485)
			highlights.append(award)
	grade = awards[feature].stars
	impact = 2.0 if awards.size()==1 else 4.0
	spotlight = 0
	next_chime = 0
	elapsed = 0.0
	sound.stream = Roll
	sound.play()

func end() -> void:
	if not grade: return
	grade = 0
	sky_plane.hide()
	sound.stop()
	chime.stop()
	feedback.play()
	queue_redraw()
	finished.emit()

func _process(delta: float) -> void:
	clock += delta
	if grade:
		var previous := elapsed
		elapsed += delta
		var end_time := impact+(Solo*highlights.size() if grade==5 else 1.0)
		if elapsed>=end_time:
			end()
		elif elapsed>=impact:
			var index := floori((elapsed-impact)/Solo)
			if previous<impact or index!=spotlight:
				spotlight = index
				sound.stream = Jackpot if grade==5 else Win
				sound.play()
		elif next_chime<awards.size() and elapsed>=stop_at(next_chime):
			# After a slow frame sound only the last visible stop.
			while next_chime+1<awards.size() and elapsed>=stop_at(next_chime+1):
				next_chime += 1
			chime.pitch_scale = Pitches[next_chime]
			chime.play()
			next_chime += 1
	queue_redraw()

func glow(at: Vector2, radius: Vector2, tone: Color) -> void:
	draw_texture_rect(halo,Rect2(at-radius,radius*2),false,tone)

func _orbit(at: Vector2, scale_by: float, angle: float, ink: Color) -> void:
	draw_set_transform((size*.5-Center)+at,angle,Vector2.ONE*scale_by)
	for r in [212,234,292,300,339]:
		draw_arc(Vector2.ZERO,r,0,TAU,164,Color(ink,.4 if r==292 else .22),1.35,true)
	for i in 12:
		var a := TAU*i/12
		var p := Vector2.from_angle(a)
		draw_arc(Vector2.ZERO,314,a+.05,a+.47,24,Color(ink,.61),1.6,true)
		draw_line(p*282,p*349,Color(ink,.43),1.4,true)
		Style.spark(self,p*314,11 if i%3 else 21,ink)
		draw_circle(p*314,4,Color.WHITE)
		draw_line(p*291,Vector2.from_angle(a+TAU/3)*291,Color(ink,.2),1.0,true)
	for i in 120:
		var p := Vector2.from_angle(TAU*i/120)
		draw_line(p*295,p*(308 if i%5 else 320),Color(ink,.58),1,true)
	draw_set_transform(size*.5-Center,0)

func _cassette(at: Vector2, angle: float, zoom: float, phase: float, flip := 1.0) -> void:
	draw_set_transform(size*.5-Center+at,angle,Vector2(flip,1)*zoom)
	draw_texture_rect(Tape,Rect2(-276,-171,552,342),false)
	for x in [-128,128]:
		var c := Vector2(x,-23)
		draw_circle(c,46,Color("#191735"),true,-1,true)
		for i in 8:
			var a := phase+TAU*i/8
			draw_arc(c,37,a+.05,a+.74,20,Gold,8,true)
			draw_arc(c,36,a+.05,a+.74,20,Color("#fffad6"),2,true)
			draw_line(c+Vector2.from_angle(a)*15,c+Vector2.from_angle(a)*32,Color("#ffd989"),3,true)
		draw_circle(c,21,Gold,false,2,true)
		Style.spark(self,c,15,Color.WHITE)
		glow(c,Vector2(85,85),Color("#ffcd7344"))
	_glints()

func _glints() -> void:
	for p in [Vector2(-246,-161),Vector2(213,-110),Vector2(235,144),Vector2(-50,138)]:
		var r := 12+9*sin(p.x+clock*3)
		Style.spark(self,p,r,Color.WHITE)
		glow(p,Vector2.ONE*r*4,Color("#fffda7a1"))
	draw_set_transform(size*.5-Center,0)

func _draw() -> void:
	if showcase:
		# Reuse the reveal sky after the dive, at a slower drift.
		horizon.set_shader_parameter("logical_size",size)
		horizon.set_shader_parameter("seconds",7.0+clock*.11)
		horizon.set_shader_parameter("gilded",0.)
		var edge := (size.x-Center.x*2)*.5
		draw_rect(Rect2(0,0,edge+50,size.y),Color("#0c102ee8"))
		Night.wash(self,Rect2(edge+50,0,680,size.y),Color("#0c102ee8"),Color("#0c102e66"))
		Night.wash(self,Rect2(edge+730,0,300,size.y),Color("#0c102e66"),Color("#0c102e00"))
		Night.wash(self,Rect2(0,0,size.x,(size.y-900)*.5+180),Color("#080c24fa"),Color("#080c2400"),true)
		Night.wash(self,Rect2(0,(size.y-900)*.5+570,size.x,(size.y-900)*.5+330),Color("#090e2600"),Color("#090e26ff"),true)
	elif grade:
		horizon.set_shader_parameter("logical_size",size)
		horizon.set_shader_parameter("seconds",elapsed)
		horizon.set_shader_parameter("gilded",smoothstep(impact-.37,impact+.2,elapsed) if grade==5 else 0.)
		Film.skyline(self,elapsed,grade==5 and elapsed>=impact)
	else:
		draw_texture_rect(sky,Rect2(Vector2.ZERO,size),false)
	draw_set_transform(size*.5-Center,0)
	var at := Hero if banner else Center
	var hit := elapsed-impact-spotlight*Solo
	var tint := Color("#aba6ff")
	if grade:
		at = Center
		if hit>=0.: tint = Tints[grade-3]
		elif grade==5 and hit>-.24: tint = Gold
		if grade==5 and hit>=0: at.x -= 279*smoothstep(.18,.72,hit)
	bloom.visible = grade>0 or banner
	lens.set_shader_parameter("logical_size",size)
	lens.set_shader_parameter("origin",at-Center)
	lens.set_shader_parameter("tint",tint)
	lens.set_shader_parameter("seconds",clock)
	lens.set_shader_parameter("flight",smoothstep(.15,.78,elapsed))
	lens.set_shader_parameter("burst",hit)
	lens.set_shader_parameter("projecting",float(grade<5 or hit<0.))
	lens.set_shader_parameter("idle",float(grade==0))
	if not grade and not showcase:
		glow(at,Vector2(890,660),Color("#6141daaa"))
		glow(at-Vector2(112,64),Vector2(655,450),Color("#438ee884"))
	for i in stars.size():
		var s := stars[i]
		var p := Vector2(s.x,s.y+8*sin(clock*.36+s.x))
		var ink := Color(Gold if i%4==0 else Color.WHITE, (.56+.42*sin(clock*1.6+s.x))*s.z*.46)
		if i%11 == 0: Style.spark(self,p,s.z*4.5,ink)
		else: draw_circle(p,s.z,ink)
	if grade:
		if hit<0.: _spin(tint)
		else: _ritual(at,tint,hit)
	elif showcase:
		_orbit(Vector2(1022,420),.97,clock*.027,Gold)
	elif banner:
		_orbit(at,1.0,clock*.038,Gold)
		glow(at,Vector2(450,362),Color("#ffbb6099"))
		for i in 3:
			draw_set_transform(size*.5-Center+at,-.32+i*.24,Vector2(1,.34+i*.08))
			draw_arc(Vector2.ZERO,403+i*43,0,TAU,196,Color("#cfdcfc66"),1.6,true)
			var p := Vector2.from_angle(clock*.46+i*2.6)*(403+i*43)
			glow(p,Vector2(44,100),Gold)
		draw_set_transform(size*.5-Center,0)
		_cassette(at+Vector2(0,sin(clock*1.35)*8),-.21+.023*sin(clock),.94,clock*.54)
	else:
		_orbit(Center,1.25,clock*.025,Color("#999ffd"))
		draw_rect(Rect2(Center-size*.5,size),Color("#0a1026c1"))

func _cracks(t: float, ink: Color) -> void:
	for i in 11:
		var tip := Center
		var dir := Vector2.from_angle(i*TAU/11+stars[i].z*.27)
		for j in 13:
			var s := stars[i*13+j]
			var phase := clampf(t*1.65-j*.065-i*.023,0,1)
			if phase<=0: break
			var p := tip+dir.rotated(.56*sin(s.x))*s.z*51
			var w := (5-j*.26)*minf(1,phase*8)
			draw_line(tip,p,Color(ink,.18),w*5,true)
			draw_line(tip,p,ink,w*1.5,true)
			draw_line(tip,p,Color.WHITE,w*.5,true)
			if j%3==1:
				var end := tip + dir.rotated(s.z-.5)*51
				draw_line(tip,end,ink,1.8,true)
				draw_line(end,end+dir*34,ink,1,true)
			tip = p

func _crystals(at: Vector2, hit: float, ink: Color) -> void:
	for i in 82:
		var s := stars[i]
		var d := Vector2.from_angle(s.y+hit*.14)
		var dist := (1.-exp(-hit*4.1))*(220+s.z*168+fposmod(s.x,300.))
		var p := at+d*(dist+hit*15)
		var tilt := i+hit*(1.0+s.z)
		var axis := Vector2.from_angle(tilt)
		var length := (7.+s.z*7.)*(1.+exp(-hit*3.)*2)
		var dx := axis.orthogonal()*length*(.08+.29*absf(sin(tilt*1.4)))
		var dy := axis*length
		var fade := minf(1.,hit*4)*(.52+.46*sin(s.x+hit*4))
		draw_colored_polygon(PackedVector2Array([p-dy,p+dx,p+dy]),Color(ink,fade))
		draw_colored_polygon(PackedVector2Array([p-dy,p-dx,p+dy]),Color(Color.WHITE,fade*.85))
		if i%3==0: Style.spark(self,p+dy,length*.51,Color.WHITE)

func _fountain(t: float, tint: Color, count: int) -> void:
	# Deterministic ballistic paths keep the spectacle independent of the loot RNG.
	for i in count:
		var seed_point := stars[i]
		var age := t-fposmod(seed_point.y,.82)
		if age<=0.: continue
		var side := -1. if i%2==0 else 1.
		var vx := 130.+fposmod(seed_point.x,678. if grade==5 else 267.)
		var vy := 771.+seed_point.z*356.
		var p := Center+Vector2(side*(725.-vx*age),438.-vy*age+530.*age*age)
		if p.y< -120. or p.y>size.y+70.:continue
		var theta := seed_point.x+age*seed_point.z*7.
		var h := 5.+seed_point.z*5.
		var a := Vector2.from_angle(theta)
		var w := maxf(.14,absf(sin(theta*1.3)))
		var dx := a*(w*h*.43)
		var dy := a.orthogonal()*h
		var color: Color = tint if i%3 else Film.Palette[i%Film.Palette.size()]
		if i%7:
			draw_colored_polygon(PackedVector2Array([p-dx-dy,p+dx-dy,p+dx+dy,p-dx+dy]),color.lerp(Color.WHITE,.47*w))
		else:
			draw_set_transform(size*.5-Center+p,theta*.34,Vector2(w,1))
			draw_circle(Vector2(3,3),h*1.65,Color("#a44d2b"),true,-1,true)
			draw_circle(Vector2.ZERO,h*1.65,Gold,true,-1,true)
			draw_circle(Vector2.ZERO,h*1.31,Color("#e59838"),true,-1,true)
			Style.spark(self,Vector2.ZERO,h*1.36,Color.WHITE)
			draw_set_transform(size*.5-Center,0)

func _rockets(hit: float) -> void:
	for i in 6:
		var t := hit-.24-i*.235
		if t<-.21 or t>1.: continue
		var p := Vector2([186,1224,770,349,1071,104][i],[204,163,104,657,703,341][i])
		var ink: Color = Film.Palette[i%Film.Palette.size()] if i%2 else Gold
		if t<0.:
			var tip := p-Vector2(0,t*1850)
			draw_line(tip,tip+Vector2(0,120),ink,3,true)
			Style.spark(self,tip,17,Ivory)
			continue
		var radius := (1.-exp(-4.*t))*213.
		var fade := 1.-smoothstep(.12,1.,t)
		glow(p,Vector2.ONE*220,Color(ink,fade*.36))
		for j in 31:
			var d := Vector2.from_angle(TAU*j/31.)*(.61+stars[j].z*.22)
			var end := p+d*radius+Vector2(0,68*t*t)
			draw_line(end,end-d*radius*.31,Color(ink,fade),2.5*fade,true)
			Style.spark(self,end,8.5*fade,Color(Ivory,fade))

func _spin(tint: Color) -> void:
	var enter := smoothstep(.06,.67,elapsed)
	var hit := elapsed-impact
	_orbit(Center,1.+enter*.08,elapsed*.25,Color(Gold,.59))
	if elapsed<.67:
		var dive := pow(enter,2.)
		var angle := -.21-.74*dive
		var zoom := .94+6.55*dive
		var focus := Vector2(128,23).rotated(angle)*zoom
		_cassette(Hero.lerp(Center+focus,enter),angle,zoom,clock+enter*13.)
		draw_rect(Rect2(Center-size*.5,size),Color("#11102a",.66*smoothstep(.38,.60,elapsed)))
	if elapsed<1.33:
		var pulse := exp(-absf(elapsed-.62)*7.)
		glow(Center,Vector2(1100,515)*pulse,Color("#d4fcff",pulse))
		for i in 97:
			var d := Vector2.from_angle(i*2.4+elapsed*.5)
			var r := fposmod(elapsed*1.7+stars[i].x,1.)*900.
			draw_line(Center+d*r,Center+d*(r+182),Color(Ivory,pulse),stars[i].z,true)
	film.draw(self,elapsed)
	if grade==5 and hit>-.24:
		var charge := (hit+.24)/.24
		draw_rect(Rect2(Center-size*.5,size),Color("#11061d",.59*charge))
		_cracks(charge,Gold)
		glow(Center,Vector2(1200,140)*charge,Color(Gold,.91))
		Style.spark(self,Center,charge*183.,Ivory)

func _ritual(at: Vector2, tint: Color, hit: float) -> void:
	var spread := 1.-pow(1.-clampf(hit/.89,0,1),4.)
	if grade!=5:
		film.draw(self,elapsed)
		_fountain(hit,tint,112)
		return
	_orbit(at,.42+spread*.66,spread*.88+clock*.11,tint)
	_orbit(at,.42+spread*.87,-spread*.55-clock*.056,Color(tint,.51))
	glow(at,Vector2.ONE*(438+135*spread),Color(tint,.60))
	_rockets(hit)
	_fountain(hit,tint,165)
	for i in 120:
		var s := stars[i]
		var d := Vector2.from_angle(s.x+.55)
		var f := fposmod(s.y*.08+elapsed*(.38+.43*s.z),1)
		var rad := (spread*.32+f*.84)*925
		draw_line(at+d*rad,at+d*(rad+12+f*145),Color(tint,.16+.58*f),s.z,true)
		if i%4==0: Style.spark(self,at+d*rad,5+s.z*6,tint)
	var pulse := exp(-hit*3)
	glow(at,Vector2(1250,40+205*pulse),Color(tint,.65))
	_crystals(at,hit,tint)
	var flip := smoothstep(.03,.68,hit)
	var scale_x := .055+.945*absf(cos(PI*flip))
	var angle := -.18+.065*sin(hit*2.2)
	var zoom := .08+.86*spread
	if highlights[spotlight].get("skin",false):
		preload("res://factory/skin_card.gd").paint(self,highlights[spotlight].icon,Rect2(at-Vector2(220,302),Vector2(440,516)))
	elif highlights[spotlight].card:
		var card: Texture2D = highlights[spotlight].icon
		draw_set_transform(size*.5-Center+at,angle,Vector2(scale_x,1)*zoom)
		draw_texture_rect(card,Rect2(-276,-171,552,342),false)
		_glints()
	else:
		_cassette(at,angle,zoom,clock*2.8,scale_x)
	var shine := smoothstep(.55,1.29,hit)
	if shine>0 and shine<1:
		var p := at+Vector2(shine-.5,0.)*486
		glow(p,Vector2(51,265),Color("#ffefad",sin(shine*PI)*.65))
		Style.spark(self,p+Vector2(0,-116),26,Color.WHITE)
	_spotlight(at,hit)
	for i in grade:
		var p := at+Vector2((i-(grade-1)*.5)*67,248)
		var light := clampf((hit-i*.108)*7,0,1)
		if light < .02: continue
		glow(p,Vector2.ONE*(62*light),Color("#2a1439",.94))
		Style.spark(self,p,34*light,Gold)
		Style.spark(self,p,23*light,Color.WHITE)
	draw_rect(Rect2(Center-size*.5,size),Color(Ivory,.71*exp(-hit*7)))

func _spotlight(at: Vector2, hit: float) -> void:
	var show_name := smoothstep(.52,.94,hit)
	var label: String = highlights[spotlight].label
	var category: String = highlights[spotlight].category
	var x := at.x+421+111*(1.-show_name)
	for shift in [152,344]:
		glow(Vector2(x+shift,451),Vector2(600,424),Color("#0d1026",.91*show_name))
	var ink := Color(Gold,show_name)
	var width := 485.
	draw_line(Vector2(x,392),Vector2(x+width,392),ink,1.3,true)
	draw_line(Vector2(x,540),Vector2(x+width,540),ink,1.3,true)
	Style.spark(self,Vector2(x+width,392),10,ink)
	draw_string(Style.Display,Vector2(x,363),category,HORIZONTAL_ALIGNMENT_LEFT,width,highlights[spotlight].category_size,ink)
	draw_string_outline(Style.Display,Vector2(x,498),label,HORIZONTAL_ALIGNMENT_LEFT,width,highlights[spotlight].label_size,6,Color("#190f2b",.67*show_name))
	draw_string(Style.Display,Vector2(x,498),label,HORIZONTAL_ALIGNMENT_LEFT,width,highlights[spotlight].label_size,Color(Color.WHITE,show_name))
	if highlights.size()>1:
		draw_string(Style.Display,Vector2(x,597),"%02d   /   %02d" % [spotlight+1,highlights.size()],HORIZONTAL_ALIGNMENT_LEFT,width,30,ink)
