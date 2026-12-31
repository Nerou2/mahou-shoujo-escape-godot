extends Control

# Short-lived image of the interrupted action. No live button or input region.
const Actor := preload("res://player/player.gd")
const Face := preload("res://factory/command_face.gd")
const Style := Face.Style
const Strip := preload("res://factory/action_strip.gd")
const Rose := Color("#ff83a9")
const Coral := Color("#ff9384")
const Soft := Color("#c1cce4")
const Duration := .76
var cause := Actor.Disruption.ACTION
var left := 0.0
var caption := ""
var glyph: Texture2D
var fraction := -1.0
var tint := Coral
var snap := AudioStreamPlayer.new()
var plate := Style.box(Color("#191425f4"),Color("#a0576d"),0,0,8)

func _init() -> void:
	name = "BreakFeedback"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 4
	snap.bus = preload("res://factory/audio_mix.gd").route(&"Interface")
	snap.stream = preload("res://factory/audio/field/release.wav")
	snap.volume_db = -12
	add_child(snap)
	clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and visible and not can_process():
		clear()

func clear() -> void:
	if snap.playing: snap.stop()
	left = 0.0
	glyph = null
	hide()
	set_process(false)

func _start(reason: Actor.Disruption) -> void:
	cause = reason
	tint = Coral
	if reason == Actor.Disruption.CANCEL: tint = Soft
	if reason in [Actor.Disruption.MOTOR,Actor.Disruption.MOTOR_RELEASE,Actor.Disruption.RELEASE]: tint = Rose
	plate.border_color = Color(tint,.65)
	if reason != Actor.Disruption.CANCEL and is_inside_tree():
		snap.pitch_scale = .90 if reason == Actor.Disruption.ACTION else 1.19
		snap.play()
	left = Duration
	modulate.a = 1.0
	show()
	set_process(true)
	queue_redraw()

func broken(strip: Strip, reason: Actor.Disruption) -> void:
	position = strip.position
	size = strip.size
	caption = tr(strip.title)
	glyph = strip.glyph
	fraction = strip.fraction
	_start(reason)

func disrupted(at: Vector2, reason: Actor.Disruption) -> void:
	caption = ""
	glyph = null
	fraction = -1.0
	size = Vector2(186,38)
	position = (at-size*.5).round()
	_start(reason)

func _process(delta: float) -> void:
	left -= delta
	modulate.a = smoothstep(0.0,Duration*.42,left)
	if left <= 0.0:
		clear()
		return
	queue_redraw()

func _draw() -> void:
	var t := 1.0-left/Duration
	var manual := cause == Actor.Disruption.CANCEL
	var motor := cause in [Actor.Disruption.MOTOR,Actor.Disruption.MOTOR_RELEASE]
	var shake := (1.0-smoothstep(.0,.40,t))*(0.0 if manual else (5.0 if motor else 3.0))
	var exit := smoothstep(.58,1.0,t)
	draw_set_transform(Vector2(sin(t*64.0)*shake, -exit*8.0),0.0)
	draw_style_box(plate,Rect2(Vector2.ZERO,size))
	var middle := size*.5
	if caption.is_empty():
		# A forced release drops held inputs only. The trial itself continues.
		_wave(middle-Vector2(55,0),-1,t)
		_wave(middle+Vector2(55,0),1,t)
		draw_string(Face.BodyFont,Vector2(0,middle.y+7),tr("震动干扰" if motor else "松手了"),HORIZONTAL_ALIGNMENT_CENTER,size.x,19,tint)
		return
	var x := 14.0
	if glyph:
		draw_texture_rect(glyph,Rect2(11,11,34,34),false,Color(1.0,.86,.9,.92))
		x = 54
	var y := 27.0 if fraction >= 0 else 35.0
	var label := tr("已取消" if manual else ("震动打断" if motor else "已中断"))
	var gap := size.x-110
	var available := gap-x-(30 if motor else 17)
	var points := preload("res://factory/key_bindings.gd").fit_key(Face.BodyFont,caption,available,19)
	draw_string(Face.BodyFont,Vector2(x,y),caption,HORIZONTAL_ALIGNMENT_LEFT,available,points,Style.Paper)
	if motor: _wave(Vector2(gap,y-7),-1,t)
	var label_size := preload("res://factory/key_bindings.gd").fit_key(Face.BodyFont,label,95,18)
	draw_string(Face.BodyFont,Vector2(gap,y),label,HORIZONTAL_ALIGNMENT_RIGHT,95,label_size,tint)
	if fraction < 0: return
	var end := size.x-15.0
	var hit := lerpf(x,end,clampf(fraction,0,1))
	var cut := smoothstep(.0,.38,t)
	draw_line(Vector2(x,40),Vector2(end,40),Color("#44364b"),4.0)
	var pull := lerpf(hit,x,smoothstep(.05,.95,t) if manual else .34*exit)
	draw_line(Vector2(x,40),Vector2(pull,40),tint,4.0)
	if manual: return
	# Break at the last paid progress, independent of the next action's clock.
	for side: int in [-1,1]:
		var at := Vector2(hit+side*(2+3*cut),40)
		draw_line(at+Vector2(-2,6),at+Vector2(2,-6),Style.Paper,2.1,true)
		for i in 4:
			var d := Vector2(side*(7+4*i),-12+6*i)
			draw_line(at+d*cut,at+d*(cut+.27),Color(tint,1.0-cut),2.0,true)

func _wave(at: Vector2, side: int, t: float) -> void:
	for i in 6:
		var h := 2.0+8.0*absf(sin(t*28-i*1.1))*(1.0-t)
		var p := at+Vector2(side*i*4,0)
		draw_line(p-Vector2(0,h),p+Vector2(0,h),tint,2.0,true)
