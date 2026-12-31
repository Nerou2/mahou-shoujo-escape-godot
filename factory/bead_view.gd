extends Control

const Options := preload("res://factory/display_options.gd")
const Binding := preload("res://player/restraint.gd")
const Plain := preload("res://factory/art/beads.png")
const White := preload("res://factory/art/beads_white.png")
const BAR_HEIGHT := 38.0
const ASPECT := .92
const FOOTER := 42.0
const LARGE := 1.7
var detail := Rect2()
var bounds := Rect2()
var grip := Control.new()
var _anchor := Vector2.ONE
var _scale_choice := 0.0
var _drag_id := -2
var _start_point := Vector2.ZERO
var _start_rect := Rect2()
var toggle := Button.new()
var zoom := Button.new()
var picture := TextureRect.new()
var backing := ShaderMaterial.new()
const Motion := preload("res://factory/portrait_motion.gd")
var free_back: Motion
var hook_start := 0.0

func _is_hook() -> bool:
	return gear != null and gear.kind == Binding.Kind.ANAL_HOOK

func _show_free_back() -> void:
	if not free_back:
		free_back = Motion.new()
		picture.add_child(free_back)
	# Hold frame zero of the standard back portrait, clipped to the detail window.
	free_back.set_clip(preload("res://factory/art/qte/unbound_idle.res"),Options.fabric("res://factory/art/qte/unbound_atlas.png"))
	free_back.show()
	picture.texture = null
	_fit_strand()

var readout := Label.new()
const Strand := preload("res://factory/bead_strand.gd")
var strand := Strand.new()
var pulling := false
var closing := false
var linger := 0.0
var opened := true
var enlarged: bool:
	get: return _scale_choice > 1.0 or (_scale_choice == 0 and pulling)
var gear: Binding
var host: Control

func _ready() -> void:
	hide()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in [picture,readout,grip,toggle,zoom]:
		add_child(child)
		child.mouse_filter = Control.MOUSE_FILTER_STOP
	for part: Control in [picture,readout,grip]:
		part.gui_input.connect(_window_input.bind(part))
		part.mouse_force_pass_scroll_events = false
	readout.mouse_default_cursor_shape = Control.CURSOR_MOVE
	readout.tooltip_text = "拖动窗口，双击复位"
	readout.clip_text = true
	grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	grip.tooltip_text = "拖动缩放"
	grip.size = Vector2(40,40)
	grip.draw.connect(_draw_grip)
	hidden.connect(_cancel_drag)
	backing.shader = preload("res://factory/bead_backing.gdshader")
	picture.material = backing
	picture.add_child(strand)
	picture.resized.connect(_fit_strand)
	set_process(false)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	readout.add_theme_font_size_override("font_size",15)
	toggle.pressed.connect(func(): opened = not opened; arrange())
	zoom.pressed.connect(func(): _scale_choice = 0.0 if enlarged else LARGE; arrange())
	for b in [zoom,toggle]:
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size",16)
	zoom.tooltip_text = "缩放特写"

static func bind_strand(image: TextureRect, chain: Strand) -> void:
	image.texture = White if Options.fabric_style == Options.Fabric.PEARL else Options.fabric(Plain.resource_path)
	if chain.art != image.texture:
		# The original sheets pack black and white side by side. Skin has its own column.
		chain.plate_column = int(image.texture == White)
		chain.size_plates = Options.fabric("res://factory/art/bead_sizes.png")
		image.material.set_shader_parameter("plate",Options.fabric("res://factory/art/bead_backing.png"))
		image.material.set_shader_parameter("plate_column",chain.plate_column)
		chain.art = image.texture

func sync(body, portrait: Control) -> void:
	if Options.healthy: return
	host = portrait
	var next: Binding = body.binding_at(Binding.BEADS)
	if not next and gear and gear.durability <= 0 and opened and visible:
		if not closing:
			closing = true
			linger = 1.0 if _is_hook() else .42
			if _is_hook(): _show_free_back()
			else: strand.target = 10
			readout.text = tr("耐久 0%")
			set_process(true)
			queue_redraw()
		return
	closing = false
	if free_back: free_back.hide()
	if next != gear:
		opened = true
		_cancel_drag()
		if next and next.kind == Binding.Kind.BEADS:
			strand.set_grade(next.level)
			strand.step_time = .18
			strand.reset(10 - next.bead_count())
	gear = next
	visible = gear != null and portrait.get_parent() == get_parent()
	if not visible:
		set_process(false)
		return
	strand.visible = not _is_hook()
	picture.clip_contents = _is_hook()
	picture.material = null if _is_hook() else backing
	if _is_hook():
		set_process(false)
		picture.texture = Options.fabric("res://factory/art/anal_hook.png")
		readout.text = tr("肛钩 · %d%%") % ceili(gear.durability)
		arrange()
		return
	strand.target = 10 - gear.bead_count()
	set_process(strand.progress != strand.target)
	bind_strand(picture,strand)
	readout.text = "%s · %d%%" % [tr(gear.display_name),ceili(gear.durability)]
	arrange()

var pointer := -2
var cursor := Vector2.ZERO
var old_open := true

func _cancel_drag() -> void:
	_drag_id = -2
	pointer = -2

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_cancel_drag()

func _draw_grip() -> void:
	grip.draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(34,0),Vector2(0,34)]),Color("#18192dec"))
	for inset in [12,19,26]:
		grip.draw_line(Vector2(5,inset),Vector2(inset,5),Color("#c3c9ef"),2,true)

func _window_input(event: InputEvent, part: Control) -> void:
	if not (event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag): return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION: return
	var at: Vector2 = position + part.position + event.position
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed and _drag_id == -2 and pointer == -2:
			var factor := 1.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.1
			_resize_at(detail.size.x * factor,at,(at-position-detail.position)/detail.size)
		part.accept_event()
		return
	if part == picture and pulling:
		if _drag_id == -2: _grab(event)
		return
	if pointer != -2: return
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
	var id: int = -1 if event is InputEventMouse else event.index
	if _drag_id != -2 and id != _drag_id: return
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		_drag_id = id if event.pressed else -2
		if event.pressed:
			_start_point = at
			_start_rect = Rect2(position+detail.position,detail.size)
			if part == readout and (event.double_click if event is InputEventMouseButton else event.double_tap):
				_drag_id = -2
				_anchor = Vector2.ONE
				_scale_choice = 0.0
				arrange()
	elif _drag_id == id:
		var delta := at - _start_point
		if part == grip:
			var axis := Vector2(1,ASPECT)
			_resize_at(_start_rect.size.x - delta.dot(axis)/axis.length_squared(),_start_rect.end,Vector2.ONE)
		else:
			_move_to(_start_rect.position + delta,detail.size)
	else: return
	part.accept_event()

func _resize_at(width: float, pivot: Vector2, fraction: Vector2) -> void:
	var extent := _extent(width)
	_scale_choice = extent.x / host.size.x
	_move_to(pivot - extent*fraction,extent)

func _extent(width: float) -> Vector2:
	var limit := minf(bounds.size.x,(bounds.size.y-FOOTER)/ASPECT)
	var w := minf(maxf(width,156.0),limit)
	return Vector2(w,w*ASPECT+FOOTER)

func _move_to(origin: Vector2, extent: Vector2) -> void:
	# Store the fraction of free travel so the window stays reachable after a resize.
	var travel := bounds.size - extent
	for axis in 2:
		if travel[axis] > .01:
			_anchor[axis] = clampf((origin[axis]-bounds.position[axis])/travel[axis],0,1)
	arrange()

func _grab(event: InputEvent) -> void:
	if not pulling or closing or not strand.guiding: return
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	var id: int = event.index if touch else -1
	if pointer!=-2 and pointer!=id: return
	if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT: return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if not event.pressed:
			pointer = -2
		elif _is_hook():
			pointer = id
			hook_start = event.position.y
		elif strand.handle(strand.target).distance_to((event.position-strand.position)/strand.scale)<maxf(64.,20./strand.scale.x):
			pointer = id
	elif not (event is InputEventMouseMotion or event is InputEventScreenDrag): return
	cursor = event.position if _is_hook() else (event.position-strand.position)/strand.scale
	picture.accept_event()

func show_pull(action) -> void:
	var active: bool = action.bead_steps>0 and gear!=null and action.target==gear and visible
	if active!=pulling:
		pulling = active
		_cancel_drag()
		strand.guiding = active
		strand.strain = 0.
		strand.queue_redraw()
		if active:
			old_open = opened
			opened = true
		elif not closing:
			opened = old_open
		toggle.disabled = active
		zoom.disabled = active
		arrange()
	if active and _is_hook() and not get_tree().paused:
		var tension := clampf((cursor.y-hook_start)/maxf(1.,picture.size.y*.2),0.,1.) if pointer!=-2 else -1.
		action.drag_bead(get_process_delta_time(),tension)
		strand.strain = action.bead_effort
	elif active and action.bead_chain>0:
		pointer = -2
		strand.guiding = false
		strand.step_time = action.bead_interval()
		strand.strain = action.progress
	elif active and not get_tree().paused and strand.target<10:
		var origin := strand.handle(strand.target)
		var dir := strand.handle(strand.target+1)-origin
		var tension := -1.
		if pointer!=-2:
			tension = ((cursor-origin).dot(dir.normalized())-10.)/minf(55.,dir.length()*.68)
		action.drag_bead(get_process_delta_time(),tension)
		strand.strain = action.bead_effort
		strand.queue_redraw()
	if gear and not closing:
		if not active:
			readout.text = "%s · %d%%" % [tr(gear.display_name),ceili(gear.durability)]
			strand.step_time = .18
		elif action.bead_chain>0:
			readout.text = "失控中…"
		elif action.bead_margin()<0:
			readout.text = tr("还差 %d 点力量") % -action.bead_margin()
		elif _is_hook():
			readout.text = "按住图片向下拉"
		elif action.bead_risk():
			readout.text = "再拉一颗就会失控"
		else:
			readout.text = tr("按住拉环，沿箭头拖动") if pointer==-2 else tr("剩余 %d 颗") % gear.bead_count()
	queue_redraw()

func _fit_strand() -> void:
	if free_back and free_back.visible:
		# Mirror around the crop center without changing the shared portrait.
		var zoom_scale := minf(picture.size.x/1071.,picture.size.y/1262.)
		var basis := Transform2D(Vector2(-zoom_scale,0),Vector2(0,zoom_scale),Vector2.ZERO)
		basis.origin = picture.size*.5 - basis * Vector2(804,1350)
		free_back.transform = basis
	var factor := minf(picture.size.x/799.,picture.size.y/740.)
	strand.scale = Vector2.ONE * maxf(.001,factor)
	strand.position = (picture.size - Vector2(799,740)*factor)*.5

func _process(delta: float) -> void:
	if get_tree().paused: return
	var moving := false if _is_hook() else strand.advance(delta)
	if moving and (not closing or strand.progress < 10): return
	if closing:
		linger -= delta
		if linger > 0 and opened: return
		closing = false
		gear = null
		hide()
	set_process(false)

func arrange() -> void:
	if not visible or not host or not bounds.has_area(): return
	position = host.position + Vector2(0,host.size.y)
	size = Vector2(host.size.x,BAR_HEIGHT)
	toggle.text = "收起" if opened else ("肛钩特写" if _is_hook() else "拉珠特写")
	zoom.text = "−" if enlarged else "+"
	zoom.visible = opened
	readout.visible = opened
	grip.visible = opened
	picture.visible = opened
	picture.mouse_default_cursor_shape = Control.CURSOR_ARROW if pulling else Control.CURSOR_MOVE
	toggle.position = Vector2(4,3)
	toggle.size = Vector2(size.x-52 if opened else size.x-8,32)
	zoom.position = Vector2(size.x-44,3)
	zoom.size = Vector2(40,32)
	queue_redraw()
	if not opened:
		_cancel_drag()
		return
	var ratio := _scale_choice if _scale_choice > 0 else (LARGE if pulling else 1.0)
	detail.size = _extent(host.size.x * ratio)
	detail.position = bounds.position - position + (bounds.size-detail.size)*_anchor
	var w := detail.size.x
	var h := detail.size.y-FOOTER
	grip.position = detail.position
	picture.position = detail.position + Vector2(4,4)
	picture.size = Vector2(w-8,h)
	readout.position = detail.position + Vector2(0,h+12)
	readout.size = Vector2(w,30)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#18192dfc"))
	if not gear or not opened: return
	draw_rect(detail,Color("#18192dfc"))
	draw_rect(detail,Color("#a793c9"),false,1.0)
	draw_set_transform(detail.position)
	if _is_hook() or (pulling and not closing):
		var rail := Rect2(8,detail.size.y-34,detail.size.x-16,6)
		draw_rect(rail,Color("#47405c"))
		rail.size.x *= strand.strain if pulling and not closing else gear.durability / 100.0
		draw_rect(rail,Color("#ffda9c"))
		return
	var step := (detail.size.x-14)/10.0
	for i in 10:
		var rect := Rect2(8+i*step,detail.size.y-34,step-2,6)
		draw_rect(rect,Color("#47405c"))
		rect.size.x *= clampf(gear.durability/10.0-i,0,1)
		draw_rect(rect,Color("#f9b4d4"))

