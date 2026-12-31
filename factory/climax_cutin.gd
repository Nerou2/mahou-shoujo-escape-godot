extends Control

const Pleasure := preload("res://player/pleasure.gd")
const Actor := preload("res://player/player.gd")
const Device := preload("res://factory/input_device.gd")
const Playfield := preload("res://factory/playfield.gd")
const DisplayFont := preload("res://factory/art/fonts/display.otf")
const Clip := preload("res://factory/art/qte/recline_motion.res")
var Atlas: Texture2D:
	get: return preload("res://factory/display_options.gd").fabric("res://factory/art/qte/recline_atlas.webp")
const RopeClip := preload("res://factory/art/qte/rope_climax_motion.res")
var RopeAtlas: Texture2D:
	get: return preload("res://factory/display_options.gd").fabric("res://factory/art/qte/rope_climax_atlas.png")
var figure := preload("res://factory/portrait_motion.gd").new()
var lettering := Label.new()
var meter: Pleasure
var actor: Actor
var device: Device
var prompt := Control.new()
const Style := preload("res://factory/interface_finish.gd")
const Aura := preload("res://factory/climax_aura.gd")
var aura := Aura.new()
var breath := Control.new()
var mouth := Vector2.ZERO
var mouth_path := PackedVector2Array()
var contact := 0.0
var frame := Style.box(Color("#10142bf8"), Color("#817197"), 0, 0, 12)
var keycap := Style.box(Color("#343753"), Color("#bfc4e5"), 0, 0, 6)
var stage := Rect2()
var card := Rect2()
var progress := 0.0
var track := Rect2()

func _init(player: Actor, input_device: Device) -> void:
	actor = player
	meter = actor.pleasure
	device = input_device
	name = "ClimaxCutin"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	aura.meter = meter
	add_child(aura)
	add_child(figure)
	add_child(breath)
	if preload("res://factory/display_options.gd").healthy:
		figure.hide()
		breath.hide()
	breath.mouse_filter = MOUSE_FILTER_IGNORE
	breath.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	breath.draw.connect(_draw_breath)
	add_child(lettering)
	lettering.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lettering.add_theme_font_override("font", DisplayFont)
	lettering.add_theme_color_override("font_color", Color("#fff4ef"))
	lettering.add_theme_color_override("font_outline_color", Color("#782854"))
	lettering.add_theme_color_override("font_shadow_color", Color("#d86c92"))
	lettering.add_theme_constant_override("outline_size", 6)
	lettering.add_theme_constant_override("shadow_offset_x", 2)
	lettering.add_theme_constant_override("shadow_offset_y", 4)
	lettering.add_theme_constant_override("shadow_outline_size", 5)
	lettering.rotation = -0.09
	resized.connect(_layout)
	get_parent().console.spell_dock.item_rect_changed.connect(_layout)
	get_parent().console.dock.resized.connect(_layout)
	actor.toppled.connect(_on_topple)
	meter.value_changed.connect(_on_value)
	meter.changed.connect(_sync)
	add_child(prompt)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.draw.connect(_draw_prompt)
	device.changed.connect(prompt.queue_redraw)
	set_process_input(false)

func _on_topple(origin: Actor.Posture, _sounded: bool) -> void:
	if meter.lock_left > 0.0: contact = Actor.impact_delay(origin)

func _on_value(amount: float) -> void:
	if amount == 0.0: contact = 0.0

func present(words: String) -> void:
	if not visible and meter.lock_left > 0.0: _begin()
	lettering.text = words
	lettering.reset_size()
	_sync()

func _begin() -> void:
	var rope := actor.body.primary_family == Actor.Body.Binding.Family.ROPE
	var clip := RopeClip if rope else Clip
	if figure.mesh != clip:
		figure.set_clip(clip, RopeAtlas if rope else Atlas)
		mouth = Vector2(532,448) if rope else Vector2(852,957)
		mouth_path = figure.track_anchor(mouth)
	lettering.text = ""
	show()
	_layout()

func _layout() -> void:
	if not visible: return
	stage = Playfield.rect(size)
	var spells: Control = get_parent().console.spell_dock
	if spells.position.y > 0.0: stage.size.y = minf(stage.size.y, spells.position.y)
	aura.position = Vector2(0,Playfield.HEADER)
	aura.size = stage.size - aura.position
	stage.size.y -= 96.0
	aura.field_height = stage.end.y-Playfield.HEADER
	prompt.size = Vector2(minf(460.0, stage.size.x - 32.0), 76.0)
	prompt.position = Vector2(stage.get_center().x - prompt.size.x * 0.5, stage.end.y + 6.0).round()
	var area := stage.grow_side(SIDE_TOP,-Playfield.HEADER).grow(-roundf(aura.field_height * .04))
	area.size.y -= 8.0
	figure.fit(area)
	card = Rect2(figure.position, figure.canvas_size * figure.scale)
	var width := minf(stage.size.x*.68,clampf(card.size.x*.58,260,428))
	track = Rect2(stage.get_center().x-width*.5,stage.end.y-14,width,4)
	var points := clampi(roundi(card.size.x * 0.069), 18, 60)
	lettering.add_theme_font_size_override("font_size", points)
	lettering.reset_size()
	_sync()

func _sync() -> void:
	if meter.lock_left <= 0.0 or meter.voice == Pleasure.Voice.IDLE:
		contact = 0.0
		hide()
		set_process_input(false)
		return
	if not visible:
		_begin()
		return
	var waiting := meter.voice == Pleasure.Voice.WAITING
	set_process_input(waiting)
	prompt.visible = waiting or meter.voice_elapsed < meter.voice_stop + 1.0
	if prompt.visible:
		prompt.modulate.a = 1.0 if waiting else 1.0-smoothstep(.73,1.0,meter.voice_elapsed-meter.voice_stop)
		prompt.queue_redraw()
	aura.sample()
	breath.queue_redraw()
	var cheek := Vector2(483,392) if figure.mesh == RopeClip else Vector2(756,982)
	figure.shader_material.set_shader_parameter(&"cheek_heat",Vector3(cheek.x,cheek.y,aura.heat))
	progress = clampf(1.0 - meter.lock_left / meter.lock_duration, 0.0, 1.0)
	# The rope motion has a single recovery. Stretch it across the entire lock.
	var phase := progress
	if figure.mesh != RopeClip:
		var cycles := maxi(1, roundi(meter.lock_duration * figure.fps / figure.last_frame))
		phase = fposmod(progress * cycles, 1.0)
	figure.seek(phase * figure.last_frame)
	var elapsed := meter.lock_duration - meter.lock_left
	modulate.a = smoothstep(0.0, 0.12, elapsed) * smoothstep(0.0, 0.18, meter.lock_left)
	# Leave the pixel landing visible. The prompt keeps its full response window.
	var reveal := smoothstep(contact+.025,contact+.28,elapsed) if contact > 0.0 else 1.0
	aura.modulate.a = reveal
	figure.modulate.a = reveal
	breath.modulate.a = reveal
	figure.position = card.position
	if contact > 0.0 and elapsed < contact+.58:
		var age := maxf(0.0,elapsed-contact)
		var drop := 1.0 - smoothstep(0.0,.20,age)
		var settle := maxf(0.0,age-.20)
		var offset := -.085*drop + .020*exp(-settle*11)*sin(32*settle)*(1.0-drop)
		figure.position.y += offset*card.size.y
	var entrance := smoothstep(0.0, .24, elapsed-meter.voice_stop) if not waiting else 0.0
	var quiet := meter.voice == Pleasure.Voice.QUIET
	lettering.modulate.a = entrance*(1.0-smoothstep(1.25,2.18,elapsed-meter.voice_stop))
	lettering.scale = Vector2.ONE * ((.86 if quiet else 1.0) + .12 * sin(entrance * PI))
	var anchor := Vector2(0.05, 0.78) if figure.mesh == RopeClip else Vector2(0.07, 0.18)
	lettering.position = (card.position + card.size * anchor + Vector2(0.0, 8.0 * (1.0 - entrance))).round()
	queue_redraw()

func _draw_breath() -> void:
	if not visible or mouth_path.is_empty(): return
	var at := figure.transform * (mouth+figure.anchor_delta(mouth_path))
	var rope := figure.mesh == RopeClip
	var size_by := clampf(card.size.y/530.0,.53,1.6)
	var intensity := .12+.58*aura.heat
	var direction := Vector2(-.85,.52) if rope else Vector2(.15,-.99)
	# Slightly stagger the leading condensation and the trailing wisps.
	for i in 6:
		var t := fposmod(aura.breathing-i*.043,1.0)
		var lift := Vector2(-17.0,-34.0)*t*t
		var spread := Vector2(1.34,.88)*(5+27*t)*size_by
		var drift := direction*(9+84*t)+lift+direction.orthogonal()*sin(6*t+i*.93)*8*t
		var p := at+drift*size_by
		var opacity := sin(t*PI)*intensity*.58
		breath.draw_texture_rect(aura.halo,Rect2(p-spread,spread*2),false,Color(1,.93,.95,opacity))

func _input(event: InputEvent) -> void:
	if actor.menu_paused or get_tree().paused or not event.is_pressed() or event.is_echo(): return
	if event is InputEventKey:
		if event.keycode != KEY_SPACE: return
	elif event is InputEventJoypadButton:
		if event.button_index != JOY_BUTTON_A: return
	elif event is InputEventScreenTouch or event is InputEventMouseButton:
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
		var at := get_global_transform_with_canvas().affine_inverse() * Vector2(event.position)
		if not prompt.get_rect().has_point(at) and not stage.grow_side(SIDE_TOP, -Playfield.HEADER).has_point(at): return
	else:
		return
	get_viewport().set_input_as_handled()
	# Ignore the press that caused the interruption while the prompt fades in.
	if meter.voice_elapsed >= 0.12: meter.try_quiet()

func _draw_prompt() -> void:
	var width := prompt.size.x
	var center := width*.5
	var font := get_theme_default_font()
	var waiting := meter.voice == Pleasure.Voice.WAITING
	var forced := meter.voice == Pleasure.Voice.OVERWHELMED
	var inside := meter.in_voice_window() if waiting else meter.voice == Pleasure.Voice.QUIET
	var tint := Aura.Mint if inside else (Aura.Pearl if waiting else Aura.Rose)
	var age := meter.voice_elapsed - meter.voice_stop
	var pulse := 0.0 if waiting else sin(PI*minf(1.0,age/.47))
	frame.border_color = Color(tint,.93 if inside or not waiting else .45)
	prompt.draw_style_box(frame,Rect2(Vector2.ZERO,prompt.size))
	# One moving marker; lock it at the actual input time, including a late miss.
	var y := 38.0 if forced else 21.0
	if waiting:
		var key := tr("轻触") if device.using_touch else ("A" if device.using_gamepad else tr("空格"))
		var action := tr("忍住")
		var label_width := font.get_string_size(action,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x
		var key_width := maxf(36.0,font.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+20)
		var left := center-(key_width+10+label_width)*.5
		keycap.bg_color = Color("#205551") if inside else Color("#303551")
		keycap.border_color = tint
		prompt.draw_style_box(keycap,Rect2(left,y-14,key_width,28))
		prompt.draw_string(font,Vector2(left,y+6),key,HORIZONTAL_ALIGNMENT_CENTER,key_width,18,tint)
		prompt.draw_string(font,Vector2(left+key_width+10,y+7),action,HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color.WHITE)
	else:
		var label := tr("忍不住了") if forced else tr("忍住了" if inside else "没忍住")
		prompt.draw_string(font,Vector2(0,y+8),label,HORIZONTAL_ALIGNMENT_CENTER,width,22,tint)
	for side in [-1,1]:
		var start := Vector2(center+side*(82.0+8*pulse),y)
		for i in 4:
			var h := 2.0+absf(sin(i*1.32+meter.voice_elapsed*8))*5
			var x: float = start.x+i*side*4
			prompt.draw_line(Vector2(x,y-h),Vector2(x,y+h),Color(tint,.7),2)
		prompt.draw_line(start+Vector2(20*side,0),Vector2(center+side*(center-26),y),Color(tint,.37),1.0)
	if forced: return
	var speed := (width - 56.0) / Pleasure.VOICE_TIMEOUT
	var x := 28.0 + speed * (meter.voice_elapsed if waiting else meter.voice_stop)
	var start := 28.0 + speed * meter.voice_window.x
	var span := speed * (meter.voice_window.y - meter.voice_window.x)
	prompt.draw_rect(Rect2(28,49,width-56,10),Color("#343956"))
	prompt.draw_rect(Rect2(28,49,x-28,10),Color(tint,.42))
	for i in 21:
		var h := 6 if i%5==0 else 3
		prompt.draw_rect(Rect2(28+i*(width-56)*.05,59-h,1,h),Color("#ffffff6a"))
	prompt.draw_rect(Rect2(start,44,span,20),Color("#329486") if inside else Color("#255456"))
	prompt.draw_rect(Rect2(start,44,span,20),Aura.Mint,false,1.5)
	for edge in [start,start+span]:
		prompt.draw_rect(Rect2(edge-1,42,2,24),Aura.Mint)
	var at := Vector2(x,54)
	prompt.draw_circle(at,12+12*pulse,Color(tint,.21))
	prompt.draw_line(at-Vector2(0,15),at+Vector2(0,15),Color.WHITE,3)
	prompt.draw_circle(at,7,Style.Ink,true,-1,true)
	prompt.draw_circle(at,5,tint,true,-1,true)
	if pulse>0: prompt.draw_arc(at,8+18*pulse,0,TAU,36,Color(tint,pulse),1.4,true)

func _draw() -> void:
	var start := Vector2(track.position.x,track.get_center().y)
	var end := Vector2(track.end.x,start.y)
	var tip := start.lerp(end,progress)
	var tint := Aura.Rose.lerp(Aura.Lilac,smoothstep(.68,1.0,progress))
	draw_line(start,end,Color("#141229eb"),9)
	draw_line(start,end,Color("#614765"),4)
	draw_line(start,tip,tint,4)
	draw_line(start,tip,Aura.Pearl,1)
	var half := Vector2(10.5,9.2)*(1.0+.19*aura.heat)
	draw_texture_rect(Aura.Heart,Rect2(tip-half,half*2.0),false)
