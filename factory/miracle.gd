extends Node2D

const Keys := preload("res://factory/key_bindings.gd")
const Face := preload("res://factory/command_face.gd")
const Skills := preload("res://player/skills.gd")
const SkillName: String = Skills.NAMES[&"miracle"]
const Costume := preload("res://factory/art/miracle.png")
const Emblem := preload("res://factory/art/miracle_icon.svg")
const Gold := Color("#ffe098")
const Lilac := Color("#c7a4ff")
const Charge := 0.55
const Beam := 2.0
var stage
var p
var duration: float:
	get: return Skills.MIRACLE_SECONDS[p.body.miracle_rank]
var hud
var button: Button
var portrait: TextureRect
var cut: Control
var trail := PackedVector2Array()
var beam_end := Vector2.ZERO
var charge_display := 0.0
var charge_flash := 0.0
var glow_time := 0.0
var intro := 0.0
var previous_speed := 1.0

func install(world) -> void:
	stage = world
	p = world.player
	world.add_child(self)
	z_index = 6
	p.body.binding_notice.connect(_notice)
	attach_hud()

# Home replaces its overlay when the loadout changes. Keep the running form and its clock.
func attach_hud() -> void:
	hud = stage.get_node("Overlay/Location")
	button = Button.new()
	portrait = TextureRect.new()
	cut = Control.new()
	portrait.texture = Costume
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	cut.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	portrait.hide()
	hud.console.portrait.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.focus_mode = Control.FOCUS_NONE
	Face.skin(button,2,4,Color("#292949"))
	button.get_theme_stylebox("normal").border_color = Gold.darkened(.25)
	button.add_theme_stylebox_override("disabled",Face.Style.box(Color("#292949"),Color("#50506b"),2,0,6))
	button.custom_minimum_size = Vector2(72,Face.CommandHeight)
	hud.input_device.changed.connect(button.queue_redraw)
	button.accessibility_name = SkillName
	button.pressed.connect(activate)
	button.draw.connect(_button_art)
	hud.transformation_button = button
	hud.console.spell_dock.add_child(button)
	button.visibility_changed.connect(hud.console._queue_layout)
	hud.console._queue_layout()
	cut.z_index = 10
	cut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(cut)
	cut.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cut.draw.connect(_intro_art)
	cut.visible = intro > 0
	refresh()

func say(key: String) -> void:
	hud.hero_voice.miracle(key)

func _notice(_point, item, event) -> void:
	match event:
		&"equipped": gain(8 if item.has_lock else 5)
		&"locked": gain(3)
		&"escaped", &"slipped": gain(8)

func gain(amount: int) -> void:
	if p.miracle_time > 0 or p.starlight >= 100 or not p.build.skill(&"miracle") or p.being_escorted: return
	p.starlight = mini(100,p.starlight+amount)
	charge_flash = 1.0
	glow_time = 0
	if p.starlight == 100: say("ready")
	refresh()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and Keys.matches(event,&"miracle") and button.visible and not button.disabled:
		activate()
		get_viewport().set_input_as_handled()

func activate() -> void:
	if not stage.is_processing_unhandled_input() or p.being_escorted or p.restraint_controls or get_tree().paused or p.finale_time > 0: return
	if p.miracle_time > 0:
		if p.body.miracle_rank < 3: return
		p.finale_axis = Vector2.UP.rotated(p.marker.global_rotation)
		p.finale_time = Beam+Charge
		say("finale")
	elif p.starlight >= 100 and p.build.skill(&"miracle"):
		transform_now(false)
	refresh()

func transform_now(first: bool) -> void:
	if p.capture_arm: p.capture_arm.release()
	p.cancel_current_action(true)
	p.starlight = 0
	p.body.miracle_rank = 1 if first else p.build.skill(&"miracle")
	p.miracle_time = duration
	p.clear_pleasure_interrupts()
	p.body.settle_equipment()
	p.stamina = p.stamina_limit
	p.mana = p.mana_limit
	p.exhausted = false
	p.marker.queue_redraw()
	say("awaken" if first else "transform")
	intro = 1.28
	previous_speed = Engine.time_scale
	Engine.time_scale = previous_speed * .28
	cut.show()
	refresh()

func _end_intro() -> void:
	if intro > 0:
		Engine.time_scale = previous_speed
		intro = 0
		cut.hide()

func _exit_tree() -> void:
	_end_intro()

func finish(custody := false, natural := false) -> void:
	if custody: p.starlight = 0
	if p.miracle_time > 0:
		_end_intro()
		end_form(p,hud,custody,natural)
		trail.clear()
		queue_redraw()
	refresh()

static func end_form(actor, display, custody: bool, natural: bool) -> void:
	actor.miracle_time = 0
	actor.finale_time = 0
	actor.body.miracle_rank = 0
	actor.body.settle_equipment()
	if not custody:
		var restored := false
		for item in actor.body._worn.values():
			if item.trait_of("accessory"): continue
			display.binding_audio.on_equipped(item)
			restored = true
		if restored: display.hero_voice.bindings_returned()
		elif natural: display.hero_voice.miracle("fade")
	actor.mana = minf(actor.mana,actor.mana_limit)
	actor.mana_refill_limit = minf(actor.mana_refill_limit,actor.mana_limit)
	actor.marker.queue_redraw()

func _cleanse() -> void:
	var candidates: Array = p.body._worn.keys()
	var remaining := 3
	while remaining > 0 and not candidates.is_empty():
		var slot = candidates.pop_at(p.spell_rng.randi_range(0,candidates.size()-1))
		var item = p.body.binding_at(slot)
		if item and not item.has_lock and not item.trait_of("accessory") and not item.locked_at(slot) and not p.body.covered_for_tools(slot):
			if p.body.remove_binding(slot): remaining -= 1

func _beam(delta: float) -> void:
	var before: float = p.finale_time
	p.finale_time = maxf(0,before-delta)
	var origin: Vector2 = p.marker.global_position
	var axis: Vector2 = p.finale_axis
	var ray := PhysicsRayQueryParameters2D.create(origin,origin+axis*420,1,[p.get_rid()])
	var enemies: Array = [stage.post] if p.body.at_home else stage.get_node("PatrolEncounter").enemies
	var skip := ray.exclude
	for enemy in enemies: skip.append(enemy.get_rid())
	ray.exclude = skip
	beam_end = get_world_2d().direct_space_state.intersect_ray(ray).get("position",ray.to)
	var damage := 20 * (ceili(minf(before,Beam)*5)-ceili(minf(p.finale_time,Beam)*5))
	if damage > 0:
		for enemy in enemies:
			var at: Vector2 = enemy.global_position
			if enemy.health > 0 and (at-origin).dot(axis) >= 0 and (at-origin).dot(axis) <= origin.distance_to(beam_end) and absf((at-origin).cross(axis)) <= 14+enemy.hull_radius:
				if p.body.at_home: enemy.take_hit(damage,false)
				else: enemy.take_hit(damage,false,0.0,enemy.HitSource.AREA)
	if p.finale_time <= 0:
		_cleanse()
		finish()

func refresh() -> void:
	var active: bool = p.miracle_time > 0
	portrait.visible = active and not hud.console.portrait.fixed_outfit
	button.visible = active or p.build.skill(&"miracle") > 0
	button.accessibility_name = "星光终幕" if active and p.body.miracle_rank == 3 else SkillName
	button.disabled = (p.body.miracle_rank < 3 or p.finale_time > 0) if active else p.starlight < 100
	if active or charge_flash <= 0 or p.starlight < charge_display:
		charge_display = p.starlight
		charge_flash = 0
	set_process(button.visible and (not button.disabled or charge_flash > 0 or charge_display != p.starlight))
	button.queue_redraw()

func _physics_process(delta: float) -> void:
	if p.miracle_time <= 0: return
	if intro > 0:
		if intro <= delta / .28: _end_intro()
		else:
			intro -= delta / .28
			cut.queue_redraw()
	if p.finale_time > 0: _beam(delta)
	elif p.miracle_time <= delta:
		finish(false,true)
	else: p.miracle_time -= delta
	if p.miracle_time <= 0: return
	if Engine.get_physics_frames()%3 == 0:
		trail.append(p.marker.global_position)
		if trail.size() > 10: trail.remove_at(0)
	queue_redraw()
	refresh()

func _process(delta: float) -> void:
	if not button.disabled: glow_time += delta
	charge_flash = maxf(0,charge_flash-delta*2.8)
	charge_display = move_toward(charge_display,p.starlight,delta*120)
	button.queue_redraw()
	if button.disabled and charge_flash == 0 and charge_display == p.starlight:
		set_process(false)

func _button_art() -> void:
	var width := button.size.x
	var active: bool = p.miracle_time > 0
	var firing: bool = p.finale_time > 0
	var ready := not button.disabled
	var ratio := charge_display*.01
	var label := SkillName if ready else "星辉"
	var value := str(p.starlight)
	if active:
		ratio = p.finale_time/(Beam+Charge) if firing else p.miracle_time/duration
		label = "终幕" if p.body.miracle_rank == 3 else SkillName
		value = "%.1fs" % (p.finale_time if firing else p.miracle_time)
	var ink := Gold if ready else (Face.Style.Mint if active else Lilac)
	var wave := .5-.5*cos(glow_time*TAU*.48) if ready else 0.0
	var center := Vector2(width * .5,45)
	var pulse := maxf(wave,charge_flash)
	if pulse > 0:
		button.draw_circle(center,23,Color(ink,.11*pulse),true,-1,true)
		Face.Style.spark(button,center + Vector2(17,-15),5*pulse,Color(ink,pulse))
	var edge := 38.0 + 3*pulse - (4 if button.button_pressed else 0)
	button.draw_texture_rect(Emblem,Rect2(center-Vector2.ONE*edge*.5,Vector2.ONE*edge),false)
	var title := tr(label)
	button.draw_string(Face.BodyFont,Vector2(3,86),title,HORIZONTAL_ALIGNMENT_CENTER,width-6,Keys.fit_key(Face.BodyFont,title,width-6,18),Gold if ready else Face.Paper)
	if ready and not hud.input_device.using_touch and not hud.input_device.using_gamepad:
		var key := Keys.label(&"miracle")
		var span := clampf(ceilf(Face.BodyFont.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x)+7,23,width-8)
		var left := floorf((width-span)*.5)
		Face.keycap(button,Rect2(left,3,span,20),Gold)
		button.draw_string(Face.BodyFont,Vector2(left,19),key,HORIZONTAL_ALIGNMENT_CENTER,span,Keys.fit_key(Face.BodyFont,key,span-3,15),Gold)
	elif not ready or active:
		button.draw_string(Face.BodyFont,Vector2(0,19),value,HORIZONTAL_ALIGNMENT_CENTER,width,15,ink)
	var track := Rect2(7,92,width-14,7)
	button.draw_rect(track,Color("#101328"))
	var fill := Rect2(track.position,Vector2(track.size.x*ratio,track.size.y))
	if fill.size.x > 0:
		Face.Night.wash(button,fill,ink.darkened(.27),ink.lightened(.25*pulse))
		button.draw_rect(Rect2(fill.position,Vector2(fill.size.x,2)),Color(Color.WHITE,.24))
		if ready:
			var x := fill.position.x + fmod(glow_time,2.1)*(track.size.x+34)-14
			for side in [-1,1]:
				var shine := Rect2(x,track.position.y,side*12,track.size.y).abs().intersection(fill)
				if shine.has_area():
					var a := .75*(1-absf(shine.position.x-x)/12)
					var b := .75*(1-absf(shine.end.x-x)/12)
					Face.Night.wash(button,shine,Color(Color.WHITE,a),Color(Color.WHITE,b))
	for i in range(1,4):
		button.draw_rect(Rect2(track.position.x + roundf(i*track.size.x*.25)-1,track.position.y,2,track.size.y),Color("#191b34"))
	if charge_flash > 0:
		Face.Style.spark(button,Vector2(fill.end.x,track.get_center().y),8*charge_flash,Color(Color.WHITE,charge_flash))

func _intro_art() -> void:
	var t := 1.28-intro
	var a := smoothstep(0,.17,t)*smoothstep(0,.34,intro)
	var rect := get_viewport_rect()
	var c := rect.get_center()
	var purple := Color("#69419b")
	cut.draw_rect(rect,Color(Color("#f2ebfd"),a))
	var h := rect.size.y
	var w := h*Costume.get_width()/Costume.get_height()
	var r := Rect2(c-Vector2(w,h)*.5+Vector2((1-a)*80,0),Vector2(w,h))
	for side in [-1,1]:
		var edge: float = c.x + (rect.size.x*.5+35)*side
		for i in 3:
			var width := h*(.15-i*.045)
			var slant: float = side*(70+20*i+90*(1-a))
			var band := PackedVector2Array([Vector2(edge,0),Vector2(edge-width*side,0),Vector2(edge-width*side-slant,h),Vector2(edge,h)])
			cut.draw_colored_polygon(band,Color(purple,a*(.12+.12*i)))
			cut.draw_line(band[1],band[2],Color(Gold,a),2,true)
	for i in 4:
		var ring := h*(.36+i*.044)
		cut.draw_arc(c,ring,t+i*PI,t+i*PI+5,140,Color(purple,.32*a),1.5,true)
	if not hud.console.portrait.fixed_outfit: cut.draw_texture_rect(Costume,r,false,Color(1,1,1,a))
	var pos := Vector2(maxf(32,c.x-w*.89),h*.36)
	var font := button.get_theme_default_font()
	var px := int(clampf(w*.106,26,56))
	cut.draw_texture_rect(Emblem,Rect2(pos-Vector2(px,px)*.5,Vector2(px,px)),false,Color(1,1,1,a))
	for i in SkillName.length():
		var where := pos+Vector2(-px*.5,px*(1.65+i*1.19)+18*(1-a))
		cut.draw_string(font,where,SkillName[i],HORIZONTAL_ALIGNMENT_CENTER,px,px,Color(purple,a))
	for i in 32:
		var at := c+Vector2.from_angle(i*2.4+t*.19)*h*(.22+.35*fmod(.3*t+i*.173,1))
		if not rect.grow(-10).has_point(at): continue
		cut.draw_line(at-Vector2.UP*8,at+Vector2.UP*8,Color(1,.96,.68,a),2)
		cut.draw_line(at-Vector2.RIGHT*5,at+Vector2.RIGHT*5,Color(1,1,1,a),2)
	cut.draw_rect(rect,Color(1,.88,1,.56*smoothstep(.22,0,absf(intro-.27))))

func _draw() -> void:
	if p.miracle_time <= 0: return
	var c: Vector2 = p.marker.global_position+Vector2.DOWN*8
	var t := duration-float(p.miracle_time)
	for i in trail.size():
		var at := trail[i]+Vector2(sin(i*3.7),cos(i*2.2))*9
		draw_circle(at,.25+i*.12,Color(Gold,i*.09))
	var radius := 16.0 + 10.0*maxf(0,1.0-t*2)
	draw_set_transform(c,0,Vector2(1,.42))
	draw_arc(Vector2.ZERO,radius,0,TAU,60,Color(Lilac,.8),1,true)
	for i in 5:
		var point := Vector2.from_angle(t*1.5+i*TAU/5)*radius
		draw_line(point,point.rotated(TAU*.4),Color(Gold,.5),.55,true)
		draw_circle(point,1.15,Gold)
	draw_set_transform(Vector2.ZERO)
	c.y -= 8
	if t < .7:
		for i in 10:
			var at := c+Vector2((i-4.5)*2.8,5)
			draw_line(at,at+Vector2.UP*(75+sin(i*6.9)*60),Color(Lilac,(.7-t)*.6),1.4,true)
	if p.finale_time > 0:
		var width := 1.5 if p.finale_time > Beam else 28.0+2.0*sin(t*54)
		var start := c.move_toward(beam_end,12)
		draw_circle(start,width*.46,Color("#ffddff"))
		for i in 4:
			draw_line(start,beam_end,Color([Lilac,Lilac,Color("#ffacd9"),Color.WHITE][i],[.18,.43,.85,1][i]),width*[1.8,1.2,.76,.46][i],true)
