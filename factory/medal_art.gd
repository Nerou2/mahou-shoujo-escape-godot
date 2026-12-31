extends Control

# Transparent child layer: animation never invalidates the parent artwork or report.

const Gloss := preload("res://factory/medal_gloss.gdshader")
var face := Control.new()
var gloss := ShaderMaterial.new()
var animated := false
var hard := false
var score := 0.0
var diameter := 0.0
var elapsed := 0.0
var tint := Color.WHITE
var power := 0.0
var trails := 0
var sparks := 0

func attach(parent: Control, center: Vector2, span: float) -> void:
	name = "Emblem"
	face.mouse_filter = MOUSE_FILTER_IGNORE
	face.show_behind_parent = true
	add_child(face)
	face.draw.connect(_paint_face)
	gloss.shader = Gloss
	gloss.set_shader_parameter("diameter",span)
	hide()
	mouse_filter = MOUSE_FILTER_IGNORE
	position = center
	diameter = span
	parent.add_child(self)
	visibility_changed.connect(_sync)
	_sync()

func _paint_face() -> void:
	paint(face,Vector2.ZERO,diameter,score)

func show_score(value: float, hardcore: bool, active := true) -> void:
	score = value
	animated = active
	hard = hardcore
	var tier := Progress.MEDALS.find(Progress.medal_tier(score))
	visible = tier>=0
	if tier>=0:
		tint = Color(Stones[tier])
		power = tier*.1 + .2*(1.0-exp(-maxf(0,score-Progress.MEDALS.back())/80.0))
		trails = 1+int(tier>=3)+int(tier>=6)+int(score>=Progress.MEDALS.back()+20)
		sparks = 7+roundi(power*25)
		gloss.set_shader_parameter("phase",tier*.23)
		gloss.set_shader_parameter("intensity",power if hard else 0.0)
		gloss.set_shader_parameter("rank",Progress.MEDAL_IDS[tier])
		face.material = gloss if animated else null
		face.queue_redraw()
		queue_redraw()
	_sync()

func _sync() -> void:
	set_process(hard and score>0 and is_visible_in_tree())

func _process(delta: float) -> void:
	elapsed += delta
	queue_redraw()

func _star(at: Vector2, r: float, tone: Color, a: float) -> void:
	draw_circle(at,r*1.85,Color(tone,a*.09))
	draw_circle(at,r,Color(tone,a*.24))
	Style.spark(self,at,r,Color(tone.lerp(Color.WHITE,.64),a))

func _draw() -> void:
	if not hard or score<=0: return
	var t := elapsed + score*.31
	var gold := Color("#ffe797")
	var scale_px := diameter/170.0
	# Keep the score plate clear. Each comet follows the outer rim.
	for j in trails:
		var sign_dir := 1.0 if j%2==0 else -1.0
		var theta := sign_dir*(t*(.84+.41*power+.11*j)+j*2.4)
		var radius := diameter*(.432+.027*(j%2))
		var tone := tint if j%2==0 else gold
		var tail := (.38+power*.9)*sign_dir
		for k in 16:
			var u := k/16.0
			var a := theta-tail*u
			var point := Vector2.from_angle(a)*radius
			var end := Vector2.from_angle(a-tail/16.0)*radius
			draw_line(point,end,Color(tone,.72*(1.0-u)),maxf(.75,(2.1+power)*scale_px*(1.0-u)),true)
		_star(Vector2.from_angle(theta)*radius,(3.3+power*3.4)*scale_px,tone,.98)
	for i in sparks:
		var age := fposmod(t*(.29+.05*(i%6))+.618034*i,1.0)
		var theta := i*2.39996+.18*sin(t+i)+age*.34
		var ray := Vector2.from_angle(theta)
		var r := .346+.037*(i%2)+age*.124
		var pos := ray*r*diameter
		if absf(pos.x)<diameter*.18 and pos.y>0: continue
		var pulse := sin(age*PI)
		var tone := gold if i%3==0 else tint
		if i%3==0:
			_star(pos,scale_px*(2.7+power*2.6)*pulse,tone,pulse)
		else:
			draw_line(pos,pos-ray*(1.4+power*5)*scale_px,Color(tone,pulse*.88),maxf(1.0,scale_px*1.5),true)

const Style := preload("res://factory/interface_finish.gd")
const Progress := preload("res://player/escape_progress.gd")
const Titles := ["铜星","银辉","翠桂","霜羽","幻蝶","绯焰","日冕","夜之冠","星月之翼"]
const Stones := ["#ffc17c","#a2d2f5","#5be4bc","#67ceff","#eaa2f6","#ff8c82","#ffe37a","#d79cff","#a8f6ff"]
const Plates: Array[Texture2D] = [
	preload("res://factory/art/medals/20.png"),
	preload("res://factory/art/medals/30.png"),
	preload("res://factory/art/medals/40.png"),
	preload("res://factory/art/medals/50.png"),
	preload("res://factory/art/medals/60.png"),
	preload("res://factory/art/medals/70.png"),
	preload("res://factory/art/medals/80.png"),
	preload("res://factory/art/medals/90.png"),
	preload("res://factory/art/medals/100.png"),
]

# Vertical centres of the painted nameplates in source pixels, relative to each sprite centre.
const PlateOffsets: Array[int] = [78,80,95,88,99,107,99,103,91]

# Keep the blank part of the plaque tall enough for a legible score on small badges.
static func _draw_plate(c: CanvasItem, center: Vector2, diameter: float, tier: int) -> Vector2:
	var texture := Plates[tier]
	var size := texture.get_size()
	var y := size.y*.5+PlateOffsets[tier]
	var width := diameter*(1.06 if tier>=6 else 1.0)
	var top := center-Vector2(width,diameter)*.5
	var scale_factor := diameter/size.y
	if scale_factor>=.49:
		c.draw_texture_rect(texture,Rect2(top,Vector2(width,diameter)),false)
		return center+Vector2.DOWN*PlateOffsets[tier]*scale_factor
	var band := 12.0
	var scale_outer := (diameter-band)/(size.y-24)
	var start := (y-12)*scale_outer
	c.draw_texture_rect_region(texture,Rect2(top,Vector2(width,start)),Rect2(0,0,size.x,y-12))
	c.draw_texture_rect_region(texture,Rect2(top.x,top.y+start,width,band),Rect2(0,y-12,size.x,24))
	c.draw_texture_rect_region(texture,Rect2(top.x,top.y+start+band,width,diameter-start-band),Rect2(0,y+12,size.x,size.y-y-12))
	return Vector2(center.x,top.y+start+band*.5)

static func paint(c: CanvasItem, center: Vector2, diameter: float, score: float) -> void:
	var tier := Progress.MEDALS.find(Progress.medal_tier(score))
	if tier<0:
		c.draw_circle(center,diameter*.28,Color("#1a2141"))
		c.draw_arc(center,diameter*.28,0,TAU,64,Style.Highlight,1.5,true)
		Style.spark(c,center,diameter*.16,Style.Gold)
		return
	var base := _draw_plate(c,center,diameter,tier)
	var scale_factor := diameter/Plates[tier].get_height()
	var points := maxi(17,roundi(39*scale_factor))
	var label := Progress.Terms.score_text(score)
	var font := Style.Display
	var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x
	var space := 138.0*scale_factor
	if width>space:
		points = floori(points*space/width)
		width = font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x
	var origin := (base+Vector2(-width*.5,points*.36)).round()
	c.draw_string_outline(font,origin,label,HORIZONTAL_ALIGNMENT_LEFT,-1,points,2,Color("#14112c"))
	c.draw_string(font,origin,label,HORIZONTAL_ALIGNMENT_LEFT,-1,points,Color("#fff0d0"))
