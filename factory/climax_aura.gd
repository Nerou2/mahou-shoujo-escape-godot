extends Control

# All animation here follows the playback clock. No tweens, timers or gameplay RNG.
const Pleasure := preload("res://player/pleasure.gd")
const Heart := preload("res://factory/art/commands/sensitivity_heart.svg")
const Rose := Color("#ff86ae")
const Lilac := Color("#c1a4ff")
const Mint := Color("#88ffe4")
const Pearl := Color("#ffebce")
const Options := preload("res://factory/display_options.gd")
var meter: Pleasure
var field_height := 0.0
var halo := GradientTexture2D.new()
var blur := ColorRect.new()
var heat := 0.0
var release := 0.0
var breathing := 0.0

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	show_behind_parent = true
	texture_filter = TEXTURE_FILTER_LINEAR
	blur.mouse_filter = MOUSE_FILTER_IGNORE
	blur.show_behind_parent = true
	blur.color = Color("#361024b5")
	add_child(blur)
	blur.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	halo.width = 192
	halo.height = 192
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(.5,.5)
	halo.fill_to = Vector2(1,.5)
	halo.gradient = Gradient.new()
	halo.gradient.offsets = PackedFloat32Array([0,.26,.65,1])
	halo.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.78),Color(1,1,1,.22),Color(1,1,1,0)])

func _light(at: Vector2, spread: Vector2, tint: Color) -> void:
	draw_texture_rect(halo, Rect2(at-spread,spread*2), false, tint)

func sample() -> void:
	# Quality can change between two locks in the same room.
	var high := Options.scene_quality == Options.Quality.HIGH
	if high != (blur.material != null):
		blur.color = Color.WHITE if high else Color("#361024b5")
		blur.material = ShaderMaterial.new() if high else null
		if high: blur.material.shader = preload("res://factory/climax_haze.gdshader")
	var t := meter.voice_elapsed
	var waiting := meter.voice == Pleasure.Voice.WAITING
	var quiet := meter.voice == Pleasure.Voice.QUIET
	var forced := meter.voice == Pleasure.Voice.OVERWHELMED
	var age := maxf(0.0,t-meter.voice_stop)
	var strength := (.28 if quiet else (1.0 if forced else .84))
	var excess := clampf((meter.lock_duration-5.0)*.4,0.0,1.0)
	var recover := smoothstep(0.0,1.2,meter.lock_left)
	release = 0.0 if waiting else strength*(1.0-smoothstep(.07,.8,age))
	var effort := .49 if waiting else lerpf(.49,strength,smoothstep(0.0,.25,age))
	breathing = t*.92+.12*sin(t*2.8) + (.0 if waiting else age*(strength-.51)*.65)
	var breath := .5-.5*cos(TAU*breathing)
	heat = clampf((effort+.12*excess)*(.57+.25*breath)+release*.62,0.0,1.0)*recover
	if blur.material: blur.material.set_shader_parameter(&"heat",Vector2(heat,release))
	queue_redraw()

func _draw() -> void:
	if meter == null or meter.lock_left <= 0.0: return
	var t := meter.voice_elapsed
	var center := Vector2(size.x,field_height)*.5
	var span := minf(size.x*.65,field_height)
	_light(center,Vector2(.91,.69)*span,Color("#ff728d",.21+.26*heat))
	_light(center,Vector2(.61,.54)*span,Color("#5b1233",.45))
	# Soft out-of-focus highlights drift on different planes, never over the figure.
	var total := 10 if Options.scene_quality == Options.Quality.CLASSIC else 25
	for i in total:
		var a := i*2.39996
		var side := -1.0 if i%2 else 1.0
		var age := fposmod(i*.739+t*(.102+.06*sin(a)),1.0)
		var fade := sin(age*PI)
		var reach := .16+.76*fposmod(i*.371,1.0)
		var at := Vector2(center.x*(1.0+side*reach)+23*sin(3*age+a),field_height*(1.05-1.16*age))
		var r := span*(.034+.071*fposmod(i*.61,1.0))
		_light(at,Vector2.ONE*r,Color("#ffadc4",(.10+.22*heat)*fade))
		if i%4 == 0:
			draw_circle(at,.39*r,Color("#ffc1c4",.078*fade),true,-1,true)
	if release > .0:
		_light(center,Vector2(.88,.64)*span,Color("#fff0ec",.27*release))
	_draw_hearts(center,span,t)

func _draw_hearts(center: Vector2, span: float, t: float) -> void:
	var intensity := heat+.27*release
	for i in 10:
		var age := fposmod(i*.43+t*(.31+.1*sin(i*3.31)),1.0)
		var fade := sin(age*PI)
		var side := -1.0 if i%2 else 1.0
		var reach := .30+.23*fposmod(i*.73,1.0)+.09*age
		var at := center+Vector2(side*reach+.024*sin(9*age+i),.44-.89*age)*span
		var width := clampf(span*.045,12,34)*(.67+.38*sin(i*3.7)+.24*fade)
		var alpha := fade*clampf((intensity-.065)*1.21,0.0,.86)
		if alpha < .01: continue
		draw_set_transform(at,side*(.33+.19*sin(t*4+i)))
		_light(Vector2.ZERO,Vector2.ONE*width,Color("#ff3b6f",alpha*.34))
		draw_texture_rect(Heart,Rect2(-.5*width,-.44*width,width,.88*width),false,Color(1,.87,.88,alpha))
	draw_set_transform(Vector2.ZERO)
