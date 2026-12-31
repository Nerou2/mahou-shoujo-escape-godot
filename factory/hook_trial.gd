extends Control

const Keys := preload("res://factory/key_bindings.gd")

const Feet := preload("res://factory/raised_feet.gd")
const BeadView := preload("res://factory/bead_view.gd")
const Portrait := preload("res://factory/portrait_panel.gd")
const BuildMode := preload("res://factory/build_mode.gd")
static var reveal_hook := false
const FontFace := preload("res://factory/art/fonts/body.otf")
const FIELD := Vector2(1100, 620)
const LIFT_RANGE := 60.0
const MID_HOOK_Y := 309.0
const ZIP_REST_Y := MID_HOOK_Y + 24.0
var pin := Vector2(FIELD.x * 0.5, MID_HOOK_Y)
const GOLD := Color("#ffda90")
const MINT := Color("#8ff2dc")
const PAPER := Color("#ebeeff")
const INK := Color("#101624")
const EDGE := Color("#586686")
const Motion := preload("res://factory/portrait_motion.gd")
# Pixel coordinates on the trimmed prayer portrait, with the arm buckle below the wrist.
const PrayerAnchors := {
	&"shoulder_left": Vector2(642,1050), &"shoulder_right": Vector2(1055,1100),
	&"armbinder_upper_band": Vector2(836,1696),
	&"armbinder_wrist_band": Vector2(850,1320),
}
const HookClip := preload("res://factory/art/qte/armbinder_hook.res")
# Shared source paths belong to the immutable hook clip. Phase and gain are per trial.
static var _head_path: PackedVector2Array
static var _shoulder_path: PackedVector2Array
static var _hip_path: PackedVector2Array
var _frame := 0.0
var _bend_materials: Array[ShaderMaterial] = []
var _contact_y := 0.0
const Hook := preload("res://pixel_top/thin_hook.gd")

class Contact:
	var slot: StringName
	var zipper: bool
	var base_radius: float
	var radius: float
	var anchor: Vector2
	var path: PackedVector2Array
	var aim := Vector2.ZERO
	var previous := Vector2.ZERO
	var enabled := false
	var armed := false

	func hit(pin: Vector2, start: Vector2, end: Vector2) -> bool:
		if not enabled: return false
		if not zipper:
			return Geometry2D.get_closest_point_to_segment(pin, start, end).distance_to(pin) <= radius
		if absf(end.x - pin.x) > radius:
			armed = false
		elif end.y <= pin.y - radius:
			armed = true
		return armed and end.y >= pin.y and start.y < pin.y

var actor
var hook
var hud
var reference_item
var reference_slot := &"armbinder"
var back: bool
var points: Dictionary[StringName, Contact] = {}
const Monitor := preload("res://factory/trial_monitor.gd")
var monitor := Monitor.new()
var world_copy: BackBufferCopy:
	get: return monitor.world_copy
var _area: Rect2
var _reveal: Rect2
var _exit: Rect2
var _motion_scale := 1.0
var field: Control
var hook_symbol: Control
var portrait: Portrait
var leather: TextureRect
var feet: Feet
var strand: BeadView.Strand
var _model: Control
var marks: Control
var x := 0.0
var _entry_pose: Vector2
var _moved := false
var _steer := 0.0
var lift := 0.0
var hop := 0.0
var hop_dx := 0.0
var bob := 0.0
var finished := false
var _feed_index: int
var _held := {}
var _released_mask := 0
var _stick_released := false
var _stride_phase := 0.0
var _stride_weight := 0.0
var _speed := 0.0
var _hopping := false
var _cooldown := 0.0
var _controls: Array[Rect2] = []
var _keys: Array[StyleBoxFlat] = []

func begin(player, source) -> bool:
	if player.get_tree().paused or player.locked or player.restraint_controls or player.escape.target \
			or player.posture_target >= 0 or player.recovery_stage() < player.Recovery.CRAWL:
		return false
	reference_slot = source.first_available(player)
	if reference_slot == &"" or source.direct_latch(player,reference_slot): return false
	actor = player
	hud = actor.get_node("../Overlay/Location")
	if reference_slot == Hook.Binding.BEADS:
		back = true
		strand = BeadView.Strand.new()
	elif reference_slot in Hook.Binding.FOOT_HOOKS:
		feet = Feet.new()
	elif reference_slot in actor.body.SHOULDERS or actor.body.binding_at(reference_slot).kind == Hook.Binding.Kind.REINFORCEMENT_BELT:
		back = actor.marker.to_local(source.interaction_point()).y >= 0.0
		# Keep the rear sleeve animation registered to its zipper, even when locked.
		if back and actor.body.is_worn(&"armbinder") and not actor.body.prayer_pose(): reference_slot = &"armbinder"
	else:
		back = actor.body.binding_at(reference_slot).hook_target(reference_slot).back
	reference_item = actor.body.binding_at(reference_slot)
	hook = source
	if source.mount_height == source.Height.HIGH: pin.y = MID_HOOK_Y - LIFT_RANGE
	elif source.mount_height == source.Height.LOW: pin.y = MID_HOOK_Y + LIFT_RANGE
	_place_entry(actor.global_position - source.interaction_point(), source.inward)
	if not feet:
		lift = 1.0 if actor.body.wearing_heels else (0.0 if actor.posture == actor.Posture.STANDING else -1.0)
	_entry_pose = Vector2(x,lift)
	hud.hook_trial = self
	hud.set_restraint_controls(true)
	hud.door_prompt.hide()
	monitor.watch(hud)
	hud.add_child(self)
	_release_controls()
	hud.move_child(self, hud.event_log.get_index())
	_feed_index = hud.action_feed.get_index()
	hud.move_child(hud.action_feed, get_index())
	actor.external_qte_release = _release_controls
	actor.actions_interrupted.connect(_close)
	actor.body.equipment_changed.connect(_refresh_portrait)
	return true

func _place_entry(offset: Vector2, inward: Vector2) -> void:
	# Project onto the wall as seen from the room. Facing and approach speed do not move the hook.
	var tangent := Vector2(inward.y, -inward.x)
	var lateral := clampf(offset.dot(tangent) / 16.0, -1.0, 1.0)
	var middle := FIELD.x * 0.5
	pin.x = middle - lateral * (70.0 if feet else 114.0)
	x = middle + lateral * (102.0 if feet else 210.0)

func _refresh_portrait() -> void:
	if finished: return
	if reference_slot in Hook.Binding.FACE_HOOKS and not actor.body.face_hook_exposed(reference_slot):
		_close()
		return
	if actor.body.binding_at(reference_slot) != reference_item or actor.body.covered_by_suit(reference_slot) or (
			reference_slot in Hook.Binding.ARM_HOOKS and (actor.body.covered_for_tools(reference_slot) or actor.body.cuffed_wrist(reference_item))):
		_close()
		return
	if strand:
		if not actor.body.beads_accessible(): _close()
		return
	if feet:
		feet.show_equipment(actor.body)
	elif portrait:
		var rope: Portrait.UpperRope
		if back and reference_slot in Hook.Binding.ARM_HOOKS and not actor.body.upper_rope:
			rope = Portrait.UpperRope.new(0, Portrait.UpperRope.Back.STRAIGHT, reference_item.level, false, false, false)
		portrait.show_equipment(actor.body, rope)
		portrait.show_facing(actor.body, reference_slot, Portrait.Facing.BACK if back else Portrait.Facing.FRONT)
	var motion: Motion = feet if feet else (portrait.armbinder_motion if portrait else null)
	var local := Transform2D.IDENTITY
	var prayer := portrait != null and portrait.prayer_back != null and portrait.prayer_back.visible
	if motion:
		_motion_scale = motion.scale.x
	else:
		_bend_materials.clear()
		if prayer:
			var source := portrait.prayer_back.texture.get_size()
			var scale_factor := minf(portrait.size.x / source.x, portrait.size.y / source.y)
			local = Transform2D(0.0, Vector2.ONE * scale_factor, 0.0, (portrait.size - source * scale_factor) * 0.5)
		elif leather:
			var ratio := leather.size / leather.texture.get_size()
			local = Transform2D(Vector2.LEFT * ratio.x, Vector2.DOWN * ratio.y, Vector2.RIGHT * leather.size.x)
		else:
			var layer := portrait.figure
			if back: layer = portrait.rope_back if portrait.upper_rope else portrait.suit_back
			local = layer.get_transform() * layer.surface.get_transform()
			if back:
				_bend_materials.append(layer.surface.material)
			else:
				_bend_materials.append_array(portrait.front_materials)
		_motion_scale = local.x.length()
		_contact_y = reference_item.hook_target(reference_slot, back).anchor.y
	for slot: StringName in Hook.SLOTS:
		if (feet != null) != (slot in Hook.Binding.FOOT_HOOKS): continue
		var item = actor.body.binding_at(slot)
		if Hook.Plus.is_plus(reference_item):
			if slot != reference_slot: continue
		elif Hook.Plus.is_plus(item): continue
		if slot in Hook.Binding.FACE_HOOKS and not actor.body.face_hook_exposed(slot):
			points.erase(slot)
			continue
		if slot in Hook.Binding.ARM_HOOKS and (actor.body.covered_for_tools(slot) or actor.body.cuffed_wrist(item)):
			points.erase(slot)
			continue
		var spec: Dictionary = item.hook_target(slot, back) if item else {}
		if spec.is_empty() or spec.back != back or actor.body.covered_by_suit(slot):
			points.erase(slot)
			continue
		if points.has(slot): continue
		var anchors: Array = spec.get("anchors", [spec.anchor])
		for i in anchors.size():
			var contact := Contact.new()
			contact.slot = slot
			contact.zipper = item.trait_of("zipper") > 0
			contact.base_radius = spec.radius
			var anchor: Vector2 = anchors[i]
			if not motion:
				contact.anchor = local * (PrayerAnchors.get(slot, anchor) if prayer else anchor)
			else:
				contact.path = motion.track_anchor(anchor)
				contact.anchor = motion.transform * anchor
			points[slot if i == 0 else StringName("%s_%d" % [slot,i])] = contact

func _sync_conditions() -> bool:
	if strand:
		var step: int = 10 - reference_item.bead_count()
		if not points.has(reference_slot) or strand.target != step:
			strand.reset(step)
			var ring := Contact.new()
			ring.slot = reference_slot
			ring.base_radius = 22.0 * strand.ring_scale
			ring.anchor = strand.transform * strand.handle(step)
			points[reference_slot] = ring
	var hopping: bool = actor.uses_standing_hop()
	if hopping != _hopping:
		_hopping = hopping
		_steer = 0.0
		hop = 0.0
		_cooldown = 0.0
		_stride_weight = 0.0
	if Hook.Plus.is_plus(reference_item):
		# Move the trial target independently of the map's 1/12 crawl penalty.
		_speed = actor.base_move_speed() * actor.travel_factor
	else:
		_speed = actor.movement_speed(not _hopping and not actor.uses_scoot(), actor.base_move_speed())
	var active := false
	for slot: StringName in points:
		var contact := points[slot]
		contact.enabled = hook.available(actor, contact.slot)
		active = active or contact.enabled
		if not contact.enabled: contact.armed = false
		var bonus := 0.0 if contact.zipper else 0.5 * clampi(actor.dexterity_at(contact.slot), 0, 20)
		contact.radius = (contact.base_radius + bonus) * _motion_scale
	return active

func _ready() -> void:
	clip_contents = true
	field = Control.new()
	field.size = FIELD
	field.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(field)
	field.draw.connect(_draw_field)
	if _shoulder_path.is_empty():
		_head_path = Motion.clip_path(HookClip, Vector2(755, 320))
		_shoulder_path = Motion.clip_path(HookClip, Vector2(755, 652))
		_hip_path = Motion.clip_path(HookClip, Vector2(755, 1720))
	if strand:
		var focus := TextureRect.new()
		focus.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		focus.mouse_filter = MOUSE_FILTER_IGNORE
		_motion_scale = 0.5
		focus.size = strand.SOURCE * _motion_scale
		strand.set_grade(reference_item.level)
		strand.scale = Vector2.ONE * _motion_scale
		var backing := ShaderMaterial.new()
		backing.shader = preload("res://factory/bead_backing.gdshader")
		backing.set_shader_parameter("soft_edges",true)
		focus.material = backing
		focus.add_child(strand)
		BeadView.bind_strand(focus,strand)
		_model = focus
	elif feet:
		_model = Control.new()
		_model.mouse_filter = MOUSE_FILTER_IGNORE
		_model.add_child(feet)
		feet.scale = Vector2.ONE * 0.32
	elif back and reference_slot in Hook.Binding.ARM_HOOKS and reference_item.family == Hook.Binding.Family.LEATHER:
		leather = TextureRect.new()
		leather.texture = preload("res://factory/art/title_character.png")
		leather.flip_h = true
		leather.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		leather.mouse_filter = MOUSE_FILTER_IGNORE
		leather.size = Vector2(444,666)
		var matte := ShaderMaterial.new()
		matte.shader = preload("res://factory/title_character.gdshader")
		matte.set_shader_parameter("outfit", Portrait.StandingLayer.Options.fabric(leather.texture.resource_path))
		leather.material = matte
		_model = leather
	else:
		portrait = Portrait.new()
		portrait.geometry_only = true
		portrait.armbinder_clip = HookClip
		portrait.framed = false
		portrait.size = Vector2(530, 1050)
		if reference_slot in Hook.Binding.FACE_HOOKS: portrait.size.y = 1650
		elif back and (reference_item.upper_rope or reference_slot in Hook.Binding.ARM_HOOKS): portrait.size.y = 650
		elif back and (reference_item.trait_of("sleeve") or actor.body.prayer_pose()): portrait.size.y = 470
		_model = portrait
	if Portrait.StandingLayer.Options.healthy: _model.hide()
	field.add_child(_model)
	_refresh_portrait()
	_model.set_process(false)
	hook_symbol = Control.new()
	hook_symbol.mouse_filter = MOUSE_FILTER_IGNORE
	hook_symbol.size = FIELD
	field.add_child(hook_symbol)
	hook_symbol.draw.connect(_draw_hook)
	marks = Control.new()
	marks.mouse_filter = MOUSE_FILTER_IGNORE
	marks.size = FIELD
	field.add_child(marks)
	marks.draw.connect(_draw_marks)
	_order_hook()
	_sync_conditions()
	for held in [false,true]:
		var style := StyleBoxFlat.new()
		style.bg_color = GOLD if held else Color("#283952")
		style.border_color = Color("#ffedc4") if held else Color("#536885")
		style.set_corner_radius_all(9)
		style.set_border_width_all(1)
		style.shadow_size = 1 if held else 3
		style.shadow_offset = Vector2(0, 2)
		_keys.append(style)
	for pos in [142, 264, 610, 732]:
		_controls.append(Rect2(pos, 542, 110, 62))
	add_child(monitor)
	hud.resized.connect(_layout)
	hud.console.map_header.resized.connect(_layout)
	hud.console.dock.item_rect_changed.connect(_layout)
	_layout()
	_pose(0.0)

func _layout() -> void:
	if finished: return
	var dock: Control = hud.console.dock
	position = Vector2(0, hud.console.map_header.size.y)
	size = Vector2(dock.size.x, hud.size.y - position.y)
	if size.x <= 0 or size.y <= 0: return
	# Keep the anchor and hit tests in portrait coordinates on every aspect ratio.
	var zoom := minf(size.x / 900.0, size.y / FIELD.y)
	field.scale = Vector2.ONE * zoom
	hud.event_log.play_inset = 68.0 * zoom
	# Leave the right side clear for the pin and the lower edge for touch controls.
	hud.action_feed.play_corner = Vector2(366, position.y + size.y - 95.0 * zoom)
	field.position = Vector2((size.x - FIELD.x * zoom) * 0.5, size.y - FIELD.y * zoom)
	_area = Rect2(-field.position / zoom, size / zoom)
	if feet:
		var old_y := pin.y
		pin.y = _area.position.y + (232.0 if hook.mount_height == Hook.Height.LOW else 195.0)
		# Resizing moves the whole trial. Do not sweep a hit through the pin.
		for contact: Contact in points.values():
			contact.aim.y += pin.y - old_y
	_exit = Rect2(_area.end.x - 74, _area.position.y, 74, 68)
	_reveal = Rect2(_exit.position + Vector2(-250, 10), Vector2(150,48))
	monitor.position = (Vector2(16, 85) * zoom).round()
	monitor.fit(hud, Vector2(192,142) * zoom)
	field.queue_redraw()
	marks.queue_redraw()

func _label(canvas: Control, at: Vector2, text: String, width: float, px: int, color: Color = PAPER, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var label := tr(text)
	var span := FontFace.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	if span > width: px = maxi(12,floori(px * (width-2) / span))
	canvas.draw_string(FontFace, at, label, align, width, px, color)

func _draw_field() -> void:
	Monitor.draw_bay(field, _area, _area.position.y + 68.0, 525.0)

static func hook_in_front(back: bool) -> bool:
	return not back or (BuildMode.allows_tools() and reveal_hook)

func _order_hook() -> void:
	# Only change the draw order. Keep the same contact point and motion.
	field.move_child(hook_symbol, 1 if hook_in_front(back) or actor.build.skill(&"eye")>=1 else 0)
	marks.queue_redraw()

func _toggle_reveal() -> void:
	if BuildMode.allows_tools() and back:
		reveal_hook = not reveal_hook
		_order_hook()

func _draw_hook() -> void:
	var base := pin + Vector2(-7,6)
	for i in range(5,0,-1):
		hook_symbol.draw_circle(base,14+i*5,Color(GOLD,0.035),true,-1,true)
	for side in [-1,1]:
		var tab := base + Vector2(14*side,0)
		hook_symbol.draw_rect(Rect2(tab-Vector2(5,6),Vector2(10,12)),INK)
		hook_symbol.draw_circle(tab,2,EDGE,true,-1,true)
		hook_symbol.draw_line(tab+Vector2(-1,0),tab+Vector2(1,0),PAPER,1)
	hook_symbol.draw_circle(base + Vector2(0,3), 12, Color(INK,0.55), true, -1, true)
	hook_symbol.draw_circle(base, 11, INK, true, -1, true)
	hook_symbol.draw_arc(base, 10, 0, TAU, 32, EDGE, 2, true)
	hook_symbol.draw_arc(base, 10, PI, 1.65*PI, 16, PAPER, 1.4, true)
	var path := PackedVector2Array([base, base+Vector2(0,5), pin+Vector2(-5,13), pin+Vector2(-2,13), pin+Vector2(0,11), pin])
	hook_symbol.draw_polyline(path, INK, 6, true)
	hook_symbol.draw_polyline(path, Color("#bb8055"), 4, true)
	hook_symbol.draw_polyline(path, hook.wear_color(), 2, true)
	hook_symbol.draw_circle(pin, 3, GOLD, true, -1, true)
	hook_symbol.draw_circle(pin, 1.6, Color.WHITE, true, -1, true)

func _draw_marks() -> void:
	var origin := _area.position
	Monitor.draw_rails(marks, _area, origin.y + 68.0, 525.0)
	marks.draw_rect(Rect2(origin+Vector2(16,22),Vector2(3,24)), GOLD)
	_label(marks, origin+Vector2(31,43), ("后颈拉链" if back else "前颈拉链") if reference_slot in Hook.Binding.SUIT_ZIPS else "使用挂钩", 218, 24, GOLD)
	var gauge := Vector2(_reveal.position.x - 194 if back and BuildMode.allows_tools() else _exit.position.x - 278, origin.y+29)
	var caption_hook: String = "低位断钩底座" if hook.remaining <= 0 and Hook.Plus.is_plus(reference_item) else hook.condition()
	_label(marks, gauge, caption_hook, 185, 16, hook.wear_color())
	var ratio: float = hook.remaining / Hook.CAPACITY[hook.quality]
	for i in 10:
		var at := gauge + Vector2(i*17,10)
		marks.draw_rect(Rect2(at,Vector2(15,5)),EDGE)
		marks.draw_rect(Rect2(at,Vector2(15*clampf(ratio*10-i,0,1),5)),hook.wear_color())
	var touch: bool = hud.input_device.using_touch
	if BuildMode.allows_tools() and back:
		marks.draw_rect(_reveal, Color("#20494b") if reveal_hook else Color("#242e4a"))
		marks.draw_rect(_reveal, MINT if reveal_hook else EDGE, false, 1)
		var caption := ("✓  " if reveal_hook else "") + tr("显示挂钩") + ("" if touch else "  " + Keys.label(&"reveal"))
		_label(marks, _reveal.position+Vector2(0,31), caption, _reveal.size.x, 18, MINT if reveal_hook else PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_label(marks, _exit.position+Vector2(-78,41), "足部" if feet else ("背面" if back else "正面"), 74, 18, Color("#b6bfdc"))
	var center := _exit.get_center()
	for d in [Vector2(10,10),Vector2(10,-10)]:
		marks.draw_line(center-d, center+d, PAPER, 2.5, true)
	for slot: StringName in points:
		var contact := points[slot]
		var at := contact.aim
		var r := contact.radius
		marks.draw_arc(at, r, 0, TAU, 32, Color(INK, 0.92), 3.5, true)
		if contact.enabled:
			var tint := MINT if contact.armed else GOLD
			var near := 0.0
			if hook_symbol.get_index() > _model.get_index():
				near = 1.0 - smoothstep(r, r + 54.0, at.distance_to(pin))
			marks.draw_circle(at, r, Color(tint, 0.12 + near*0.2), true, -1, true)
			marks.draw_arc(at, r, 0, TAU, 32, tint, 1.8, true)
			for side in [-1,1]:
				var edge := at + Vector2(side * (r + 3.0),0)
				var tip := edge + Vector2(side * (4.0 + near*3.0),0)
				marks.draw_line(edge, tip, INK, 3.5, true)
				marks.draw_line(edge, tip, tint, 1.8, true)
			if contact.armed:
				var tip := at + Vector2(0, r + 10)
				var arrow := PackedVector2Array([tip + Vector2(-6,-5), tip, tip + Vector2(6,-5)])
				marks.draw_polyline(arrow, INK, 5.0, true)
				marks.draw_polyline(arrow, MINT, 2.5, true)
		else:
			for i in 4:
				var angle := i * PI / 2.0
				marks.draw_arc(at, r, angle, angle + PI/3.0, 8, Color("#bbc3d4"), 1.3, true)
	# The scale shows posture only, independent of the hidden hook.
	var axis := Vector2(_area.end.x - 24, 365)
	marks.draw_rect(Rect2(axis-Vector2(9,72),Vector2(18,144)),Color(INK,0.75))
	for tick in range(-4,5):
		var at := axis + Vector2(0,tick*15)
		var w := 6 if tick % 4 == 0 else 3
		marks.draw_line(at-Vector2(w,0),at+Vector2(w,0),EDGE,2)
	var cursor := axis - Vector2(0,lift*60)
	marks.draw_colored_polygon(PackedVector2Array([cursor+Vector2(-7,0),cursor+Vector2(0,-5),cursor+Vector2(7,0),cursor+Vector2(0,5)]),MINT)
	var labels := ["←","→","↑","↓"]
	if not touch:
		for i in labels.size(): labels[i] = Keys.label(Keys.Movement[i]) + "  " + labels[i]
	for i in _controls.size():
		var r := _controls[i]
		var held := _down(i)
		if held: r.position.y += 2
		marks.draw_style_box(_keys[int(held)], r)
		if _released_mask & (1 << i):
			preload("res://factory/qte_instrument.gd").released(marks,r,0.0)
		_label(marks, r.position + Vector2(0,38), labels[i], r.size.x, 21, INK if held else PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	for i in 2:
		_label(marks, Vector2(_controls[i*2+1].end.x+16,580), ["蹦跳" if _hopping else "移动","抬腿 / 放低" if feet else "起身 / 蹲下"][i], 160, 18, Color("#c5cce5"))

func _release_controls() -> bool:
	if finished: return false
	var mask := 0
	for i in 4:
		if _down(i): mask |= 1 << i
	var stick := not _stick_released and not Input.get_connected_joypads().is_empty() and not _stick_direction().is_zero_approx()
	if mask == 0 and not stick: return false
	_released_mask |= mask
	_stick_released = _stick_released or stick
	marks.queue_redraw()
	return true

func _down(i: int) -> bool:
	return not (_released_mask & (1 << i)) and _raw_down(i)

func _stick_direction() -> Vector2:
	return Input.get_vector("move_west","move_east","move_north","move_south")

func _raw_down(i: int) -> bool:
	return _held.values().has(i) or Input.is_action_pressed(Keys.Movement[i])

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_held.clear()
		_released_mask = 0
		_stick_released = false

func _refresh_releases() -> void:
	if not _released_mask: return
	for i in 4:
		if _released_mask & (1 << i) and not _raw_down(i):
			_released_mask &= ~(1 << i)
			marks.queue_redraw()

func _press_at(index: int, local: Vector2) -> void:
	var previous: int = _held.get(index, -1)
	for i in _controls.size():
		if _controls[i].has_point(local):
			_held[index] = i
			return
	if index >= 0 and previous >= 0 and _controls[previous].grow(14.0).has_point(local):
		return
	# Keep tracking this press between buttons until release or cancellation.
	_held[index] = -1

func _input(event: InputEvent) -> void:
	# The clock remains a normal GUI button. Don't consume its pointer events.
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		var clock: Button = hud.event_log.toggle
		if clock.is_visible_in_tree() and clock.get_global_rect().has_point(event.position):
			if not event.pressed:
				_held.erase(event.index if event is InputEventScreenTouch else -1)
				_refresh_releases()
			return
	get_viewport().set_input_as_handled()
	if finished: return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		_close()
	elif event is InputEventScreenDrag and event.index in _held:
		_press_at(event.index, field.get_global_transform_with_canvas().affine_inverse() * event.position)
	elif event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		var index: int = event.index if event is InputEventScreenTouch else -1
		var local: Vector2 = field.get_global_transform_with_canvas().affine_inverse() * event.position
		if not event.pressed or event.canceled:
			_held.erase(index)
			_refresh_releases()
		elif _exit.has_point(local):
			_close()
		elif _reveal.has_point(local):
			_toggle_reveal()
		elif _area.has_point(local):
			_press_at(index, local)
	elif event is InputEventKey and not event.pressed:
		_refresh_releases()
	elif event is InputEventKey and event.pressed:
		if not event.echo and Keys.matches(event, &"reveal"): _toggle_reveal()
		if actor.recovery_stage() < actor.Recovery.CRAWL: return
		if Keys.matches(event, &"posture_stand"): lift = 0.0
		if Keys.matches(event, &"posture_crouch"): lift = -1.0

func _process(delta: float) -> void:
	if finished: return
	_refresh_releases()
	var direction := float(_down(1)) - float(_down(0))
	var vertical := float(_down(2)) - float(_down(3))
	if not Input.get_connected_joypads().is_empty():
		var stick := _stick_direction()
		if _stick_released:
			_stick_released = not stick.is_zero_approx()
			stick = Vector2.ZERO
		if direction == 0.0: direction = stick.x
		if vertical == 0.0: vertical = -stick.y
	advance(minf(delta,0.05), direction, vertical)

func advance(dt: float, direction: float, vertical: float) -> void:
	if finished: return
	if actor.locked or not is_instance_valid(hook) or hook.is_queued_for_deletion() \
			or actor.body.binding_at(reference_slot) != reference_item or actor.body.covered_by_suit(reference_slot) or not _sync_conditions():
		_close()
		return
	if actor.recovery_stage() < actor.Recovery.CRAWL:
		direction = 0.0
		vertical = 0.0
	elif _hopping and actor.recovery_stage() < actor.Recovery.ACTIVE:
		direction = 0.0
	var start := Vector2(x, lift)
	lift = clampf(lift + vertical * dt * 1.65, -1.0, 1.0)
	# Vertical alignment never changes the map posture or turns a scoot into a jump.
	var scooting: bool = actor.posture in [actor.Posture.SITTING, actor.Posture.SUPINE]
	var movement: Dictionary = actor.POSTURE_MOVEMENT[actor.posture]
	var pace := _speed * 4.0 * (float(movement.move) if scooting else 1.0 + minf(lift,0.0)*0.5)
	if actor.exhausted and not _hopping: pace *= actor.RECOVERY_PACE
	if _hopping:
		var duration: float = 0.22 / actor.HOP_SPEED_FACTOR
		_cooldown -= dt
		if hop <= 0.0 and _cooldown <= 0.00001 and not is_zero_approx(direction):
			hop = 1.0
			actor.action_reported.emit("你跳了起来", &"hop")
			# A full crouch allows short hops even with a narrow zipper target.
			var stride := minf(actor.hop_distance() * 2.0, 38.0 * actor.travel_factor)
			hop_dx = direction * lerpf(stride, minf(stride, points[reference_slot].radius*1.8), maxf(0.0,-lift))
			_cooldown = maxf(duration, absf(hop_dx)/pace)
		if hop > 0.0:
			var step := minf(hop, dt/duration)
			x += hop_dx * step
			hop -= step
			if is_zero_approx(hop):
				hop = 0.0
				actor.land_in_place()
				if finished: return
		bob = 56.0 * hop * (1.0 - hop)
	else:
		# Let each step settle on release, without delaying horizontal input.
		# Short taps nudge the target. Release and direction reversals stop immediately.
		if direction * _steer <= 0.0: _steer = 0.0
		_steer = move_toward(_steer, signf(direction), dt * 7.0)
		var travel := direction * pace * dt * lerpf(0.42, 1.0, absf(_steer))
		var next_x := clampf(x + travel, 180.0, 920.0)
		var distance := absf(next_x - x)
		x = next_x
		_stride_phase = fmod(_stride_phase + distance * TAU / 134.0, TAU)
		_stride_weight = move_toward(_stride_weight, absf(direction) if distance > 0 else 0.0, dt * 8.0)
		bob = sin(_stride_phase) * 2.5 * smoothstep(0.0, 1.0, _stride_weight)
	x = clampf(x, 180.0, 920.0)
	actor.restraint_moving = hop > 0.0 or start != Vector2(x,lift)
	if not _hopping and x != start.x and (scooting or lift < 0.0) and not actor.recovering_scoot():
		var drain: float = movement.drain if scooting else actor.POSTURE_MOVEMENT[actor.Posture.CROUCHING].drain * -lift
		actor.spend_stamina(actor.move_cost_factor * drain * absf(x - start.x) / pace, true)
		if finished: return
	_pose(dt)
	# A centered entry can overlap the tip. Idle sway alone must not catch it.
	if not _moved:
		if Vector2(x,lift) == _entry_pose: return
		_moved = true
	for slot: StringName in points:
		var contact := points[slot]
		if contact.hit(pin, contact.previous, contact.aim):
			_success(contact)
			return

func _layer_sway(dt: float, gain: float) -> Vector2:
	_frame = fmod(_frame + dt * float(HookClip.get_meta(&"fps")), _shoulder_path.size() - 1)
	# Match the rear sleeve's screen travel regardless of source image resolution.
	if strand: return Motion.sample_path(_hip_path, _frame, gain) * 0.2
	var shoulder := Motion.sample_path(_shoulder_path, _frame, gain)
	var head := Motion.sample_path(_head_path, _frame, gain) - shoulder
	var hips := Motion.sample_path(_hip_path, _frame, gain) - shoulder
	var scale_to_art := 0.2 / _motion_scale
	var bend := Vector4(head.x * scale_to_art, head.y * scale_to_art, hips.x * scale_to_art, _contact_y)
	for mat in _bend_materials:
		mat.set_shader_parameter(&"hook_bend", bend)
	return shoulder * 0.2

func _has_shoulder() -> bool:
	for slot in actor.body.SHOULDERS:
		if points.has(slot) and points[slot].enabled: return true
	return false

func _pose(dt: float) -> void:
	var motion: Motion = feet if feet else (portrait.armbinder_motion if portrait else null)
	var gain := 1.0 + clampf((actor.pleasure.value - 50.0) / 50.0, 0.0, 1.0)
	var sway := Vector2.ZERO
	if motion:
		motion.set_lateral_gain(gain)
		motion.advance_loop(dt)
	else:
		sway = _layer_sway(dt, gain)
	var reference := points[reference_slot]
	var rest_y := ZIP_REST_Y
	if feet or strand:
		rest_y = pin.y
	elif not reference.zipper:
		# Allow both shoulders to cross the pin within the same vertical travel.
		rest_y = pin.y - (0.0 if hook.mount_height == Hook.Height.HIGH else 36.0)
	elif hook.mount_height == Hook.Height.HIGH and reference.enabled:
		# Extend only the upward stroke so shoulders stay aligned at rest.
		rest_y -= maxf(lift, 0.0) * LIFT_RANGE
	elif reference_item.trait_of("sleeve") and hook.mount_height == Hook.Height.LOW and not reference.enabled:
		rest_y += LIFT_RANGE
	# Keep the upper band below the mid hook while lining up a shoulder sideways.
	if reference_item.trait_of("sleeve") and hook.mount_height == Hook.Height.MEDIUM and reference.enabled and points.has(Hook.Binding.JACKET_UPPER):
		rest_y += 8.0
	var center := Feet.center * feet.scale if feet else Vector2(_model.size.x * 0.5, reference.anchor.y)
	var fit_targets: bool = Hook.Plus.is_plus(reference_item) or reference_item.trait_of("jacket") > 0 or (back and actor.body.prayer_pose())
	for point: Contact in points.values():
		if not point.enabled: continue
		if point.slot in Hook.Binding.FACE_HOOKS or point.slot in Hook.Binding.ARM_HOOKS or point.slot in Hook.Binding.LEG_HOOKS or point.slot == &"armbinder_wrist_band" or (
				point.slot == Hook.Binding.JACKET_UPPER and not reference.enabled and not _has_shoulder()):
			fit_targets = true
			break
	if fit_targets:
		# Keep every enabled buckle within the vertical stroke.
		var low := INF
		var high := -INF
		for point: Contact in points.values():
			if point.enabled:
				low = minf(low,point.anchor.y)
				high = maxf(high,point.anchor.y)
		if is_finite(low):
			center.y = (low + high) * 0.5
			rest_y = pin.y - lift * (high - low) * 0.5
	_model.position = Vector2(x, rest_y - lift * LIFT_RANGE - bob) - center + sway
	for slot: StringName in points:
		var contact := points[slot]
		contact.previous = contact.aim
		var offset := motion.scale * motion.anchor_delta(contact.path) if motion else Vector2.ZERO
		contact.aim = _model.get_transform() * (contact.anchor + offset)
		# A new point has no previous motion to sweep across the hook.
		if contact.previous == Vector2.ZERO: contact.previous = contact.aim
	marks.queue_redraw()

func _success(contact: Contact) -> void:
	if not hook.attach(actor,contact.slot):
		_close()
		return
	hud.ui_sounds.result(true)
	hud.hero_voice.moment(&"hooked")
	_close()
	if contact.slot in Hook.Binding.HOOK_PULL_SITES:
		# Aligning the ring must not start the pull on the map.
		actor.suppress_held_direction()
		actor.action_reported.emit(hook.latch_hint(), &"release")

func _close() -> void:
	if finished: return
	finished = true
	actor.external_qte_release = Callable()
	_held.clear()
	hide()
	set_process_input(false)
	monitor.stop()
	hud.event_log.play_inset = 0.0
	hud.action_feed.play_corner = Vector2.ZERO
	hud.move_child(hud.action_feed, _feed_index)
	hud.hook_trial = null
	hud.set_restraint_controls(false)
	queue_free()
