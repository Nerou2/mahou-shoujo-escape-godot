extends Node2D

const Rooms := preload("res://factory/rooms.gd")
const Terms := preload("res://factory/terms.gd")

const Actor := preload("res://player/player.gd")
const Encounter := preload("res://factory/patrol_encounter.gd")
const FloorAccess := preload("res://factory/floor_access.gd")
const Hypno := preload("res://mods/hypnosis/config.gd")
# Only ordinary plates roll through VIBRATION on contact.
enum Kind { BIND, STIMULUS, MARK, ALARM, HEELS, HEAD, VIBRATION, HYPNOSIS }
const COUNT := [20, 30, 40, 50]
const NAMES := ["拘束陷阱", "快感陷阱", "淫纹陷阱", "警报陷阱", "高跟鞋陷阱", "头部拘束陷阱", "震动陷阱", "催眠地板"]
const GRID := 32.0
const HALF := 9.0
const UNROLLED := -1
const FLASH := [Color("#ffbb64"), Color("#f980ac"), Color("#d693ff"), Color("#ff5749"), Color("#ff8568"), Color("#7ad9ff"), Color("#ba98ff"), Color("#ff69ba")]

var rng := RandomNumberGenerator.new()
# Save the layout sequence, but draw each effect at contact, including after a reload.
var contact_rng := RandomNumberGenerator.new()
var revealed: Dictionary[Vector2i, bool] = {}
var actor: Actor
var encounter: Encounter
var sites: Array[Vector2] = []
var hypnosis_cells: Dictionary[Vector2i, bool] = {}
var plates: Dictionary[Vector2i, int] = {}
var spent: Dictionary[Vector2i, bool] = {}
var rearm: Dictionary[Vector2i, float] = {}
var preferred: Array[Vector2] = []
var line_exclusion: Callable
var reserved_cell := Vector2i.MAX
var _pulse := 0.0
var _flash := Node2D.new()
var _flash_kind := Kind.BIND
var _previous: Dictionary[Vector2i, int] = {}

func configure(player: Actor, manager: Encounter, access: FloorAccess) -> void:
	actor = player
	encounter = manager
	process_physics_priority = 2
	# The plates only change on placement and activation. Animate the rim separately.
	add_child(_flash)
	_flash.draw.connect(_draw_flash)
	# A fixed lattice keeps a grounded step to one lookup. A new layout takes
	# different cells, without having to rebuild the static obstacle index.
	var floor_node := get_parent()
	var known := {}
	var outside := ["", Rooms.EXIT]
	for patch: Dictionary in floor_node.patches:
		var area: Rect2 = patch.area.grow(-HALF-1)
		if not area.has_area(): continue
		for at in access.free_points(area, GRID):
			if known.has(at) or at.distance_to(actor.global_position) < 52: continue
			known[at] = true
			var room: String = floor_node.location_at(at)
			if room in outside: continue
			sites.append(at)
	if Terms.rank("ambush"):
		var stage := floor_node.get_parent()
		var hotspots: Array[Vector2] = []
		for door in stage.new_doors: hotspots.append(door.global_position)
		for box in stage.containers:
			hotspots.append(box.to_global(Vector2(box.footprint.get_center().x,box.footprint.end.y+22)))
		for point in sites:
			if floor_node.location_at(point)==Rooms.HALL and _corner(point,access):
				preferred.append(point)
				continue
			for target in hotspots:
				if point.distance_squared_to(target)<=42*42:
					preferred.append(point)
					break
	encounter.alert_changed.connect(_top_up)
	reset_layout()

func _corner(point: Vector2, access: FloorAccess) -> bool:
	for axis in [Vector2.RIGHT,Vector2.LEFT]:
		if not access.contains(point+axis*GRID): continue
		for side in [Vector2.UP,Vector2.DOWN]:
			if access.contains(point+side*GRID) and not access.contains(point+(axis+side)*GRID):
				return true
	return false

func reset_layout() -> void:
	_previous = plates
	plates = {}
	hypnosis_cells.clear()
	spent.clear()
	rearm.clear()
	revealed.clear()
	_pulse = 0.0
	_flash.hide()
	set_process(false)
	_top_up()

func _top_up() -> void:
	var start := plates.size()
	var remaining: int = roundi(COUNT[encounter.alert.tier]*(1.0+Terms.factor("traps"))) - plates.size()
	if remaining <= 0: return
	# Alert changes never rearm a spent plate or put a new one under the player.
	# Keep the source arrays in map order so the RNG state alone can resume a draw.
	var candidates := sites.duplicate()
	var priority := preferred.duplicate()
	for i in remaining:
		if not priority.is_empty() and rng.randf()<0.67 and _place(priority): continue
		if not _place(candidates):
			push_error("No free pressure plate site")
			break
	_select_hypnosis(start)
	queue_redraw()

func _select_hypnosis(start: int) -> void:
	# Sample new placements without consuming the original layout or contact RNG.
	var cells := plates.keys().slice(start)
	var picker := RandomNumberGenerator.new()
	picker.seed = hash(cells)
	var needed := roundi(plates.size() * Hypno.FLOOR_SHARE) - hypnosis_cells.size()
	for i in mini(needed, cells.size()):
		var j := picker.randi_range(i, cells.size() - 1)
		hypnosis_cells[cells[j]] = true
		cells[j] = cells[i]

func restore_hypnosis(world: Dictionary) -> void:
	hypnosis_cells.assign(world.get("hypnosis_cells", {}))
	if not world.has("hypnosis_cells"): _select_hypnosis(0)

func _place(candidates: Array[Vector2]) -> bool:
	while not candidates.is_empty():
		var index := rng.randi_range(0,candidates.size()-1)
		var point := candidates[index]
		candidates[index] = candidates.back()
		candidates.pop_back()
		var key := Vector2i(point/GRID)
		if key == reserved_cell or plates.has(key) or _previous.has(key) or actor.global_position.distance_squared_to(point) < 48*48: continue
		if line_exclusion.is_valid() and line_exclusion.call(point):continue
		if encounter.iron_dock and encounter.iron_dock.global_position.distance_to(point) < encounter.iron_dock.CLEARANCE: continue
		plates[key] = UNROLLED
		return true
	return false

func reveal(sight: Node) -> int:
	var count := 0
	for key in plates:
		if spent.has(key) or revealed.has(key): continue
		if not sight.can_see(Vector2(key) * GRID, true, true): continue
		revealed[key] = true
		count += 1
	if count: queue_redraw()
	return count

# Only the position is fixed. Ignore preset kinds stored by older saves.
func _roll_kind() -> int:
	return contact_rng.randi_range(0, Kind.VIBRATION if actor.has_motors() else Kind.HEAD)

var last_viewer := Vector2.INF

func _inside(at: Vector2, center: Vector2) -> bool:
	var offset := (at-center).abs()
	return maxf(offset.x,offset.y)<=HALF*(1.0+Terms.factor("plate_range"))

func _advance_rearm(delta: float) -> void:
	if rearm.is_empty(): return
	for key in rearm.keys():
		rearm[key]=maxf(0,rearm[key]-delta)
		if rearm[key]>0 or _inside(actor.global_position,Vector2(key)*GRID): continue
		rearm.erase(key)
		spent.erase(key)
		queue_redraw()

func _physics_process(delta: float) -> void:
	_advance_rearm(delta)
	if Terms.rank("hidden") and actor.global_position.distance_squared_to(last_viewer)>16:
		last_viewer=actor.global_position
		queue_redraw()
	if actor.being_escorted or (actor.bed and actor.bed.transferring): return
	if actor.posture == Actor.Posture.STANDING and actor.step.active: return
	_trigger_at(actor.global_position,false)

func decoy_trigger(at: Vector2) -> bool:
	return _trigger_at(at,true)

func _trigger_at(at: Vector2, projection: bool) -> bool:
	var key := Vector2i((at/GRID).round())
	if not plates.has(key) or spent.has(key): return false
	var center := Vector2(key)*GRID
	if not _inside(at,center): return false
	if not projection or not Terms.rank("tamper"):
		spent[key] = true
		if Terms.rank("rearm"): rearm[key]=Terms.factor("rearm")
		revealed.erase(key)
	var kind := Kind.HYPNOSIS if hypnosis_cells.has(key) else _roll_kind()
	_flash.position = center
	_flash.show()
	_flash.queue_redraw()
	_flash_kind = kind
	_pulse = .52
	set_process(true)
	queue_redraw()
	_apply_effect(kind,center,projection)
	after_trigger(center,projection,kind)
	return true

# Only a physical trigger can dispatch patrols or start a chain.
func after_trigger(center: Vector2, projection: bool, primary := UNROLLED, infrared := false) -> void:
	if Terms.rank("signal"):
		encounter.dispatch_nearby(center,preload("res://factory/alarm_gate.gd").RESPONSE_RANGE)
	var extra := UNROLLED
	if Terms.rank("chain") and contact_rng.randf()<Terms.factor("chain"):
		var candidates := _chain_choices(primary)
		if not candidates.is_empty():
			extra = candidates[contact_rng.randi_range(0,candidates.size()-1)]
			_apply_effect(extra,center,projection)
	if Terms.rank("junction") and not infrared and primary!=Kind.ALARM and extra!=Kind.ALARM:
		encounter.dispatch_junction(center)

func _chain_choices(primary: int) -> Array:
	var choices := range(Kind.VIBRATION+1 if actor.has_motors() else Kind.HEAD+1)
	choices.erase(primary)
	if Terms.old_run(): return choices
	var body := actor.body
	if actor.pleasure.permanent_mark or actor.pleasure.mark_left>=encounter.alert.trap.mark:
		choices.erase(Kind.MARK)
	if actor.overdrive_left>=encounter.alert.trap.overdrive: choices.erase(Kind.VIBRATION)
	if body.covered_by_suit(&"nipples"): choices.erase(Kind.STIMULUS)
	if body.wearing_heels or body.fitting_blocked(&"footwear"): choices.erase(Kind.HEELS)
	var mask := body.binding_at(&"eyes")
	var gag := body.binding_at(&"mouth")
	if mask and gag and mask.has_lock and gag.has_lock and mask.level>=maxi(2,encounter.alert.tier+1) and gag.level>=(3 if encounter.alert.tier>=2 else 2):
		choices.erase(Kind.HEAD)
	if body.sealed_suit: choices.erase(Kind.BIND)
	return choices

func _apply_effect(kind: int, center: Vector2, projection: bool) -> void:
	if projection:
		actor.action_reported.emit(tr("替身触发了%s") % tr(NAMES[kind]),&"enemy")
		if kind == Kind.ALARM: encounter.trigger_alarm(center,encounter.alert.trap.alarm)
		return
	var name_text := tr(NAMES[kind])
	var duration := ""
	if kind == Kind.MARK and not actor.pleasure.permanent_mark: duration = tr(" · %d 分钟") % (encounter.alert.trap.mark*(1.0+Terms.factor("mark")) / 60.0)
	if kind == Kind.VIBRATION: duration = tr(" · %d 秒") % encounter.alert.trap.overdrive
	actor.report_action(tr("触发了%s") % name_text + duration, &"enemy", preload("res://factory/art/commands/trap_mark.svg"), name_text + duration)
	encounter.report_device_hit(10.0)
	match kind:
		Kind.ALARM: encounter.trigger_alarm(center, encounter.alert.trap.alarm)
		Kind.MARK: actor.pleasure.apply_mark(encounter.alert.trap.mark*(1.0+Terms.factor("mark")))
		Kind.HEAD: encounter.alert.head_trap(actor.body)
		Kind.HEELS: encounter.alert.fit_trap_gear(actor.body, &"footwear")
		Kind.STIMULUS: encounter.alert.stimulus_trap(actor.body, encounter.rng)
		Kind.VIBRATION: actor.start_overdrive(encounter.alert.trap.overdrive)
		Kind.HYPNOSIS: actor.hypnosis.expose(actor, Hypno.FLOOR_GAIN, &"floor")
		Kind.BIND: encounter.alert.bind_trap(actor.body, encounter.rng)

func _process(delta: float) -> void:
	_pulse = maxf(0.0,_pulse-delta)
	if _pulse <= 0:
		_flash.hide()
		set_process(false)
	else:
		_flash.queue_redraw()

func _draw() -> void:
	var hidden := Terms.rank("hidden")>0
	for key in plates:
		var at := Vector2(key)*GRID
		var used := spent.has(key)
		var panel := Rect2(at-Vector2.ONE*HALF,Vector2.ONE*(HALF*2))
		if revealed.has(key):
			if hypnosis_cells.has(key):
				draw_rect(panel, Color("#301329da"))
				draw_rect(panel, FLASH[Kind.HYPNOSIS], false, 1.0)
				draw_texture_rect(preload("res://mods/hypnosis/spiral.svg"), panel, false)
				continue
			var accent := Color("#ffcb60")
			draw_rect(panel, Color("#321d11da"))
			draw_rect(panel, accent, false, 1.0)
			draw_rect(Rect2(at - Vector2(1.25, 5.5), Vector2(2.5, 7)), accent)
			draw_circle(at + Vector2(0, 4.5), 1.4, accent)
			continue
		# Live plates borrow the floor seams. The stamped cross stays visible after activation.
		var bolt := Vector2.ONE * 0.8
		var bolt_color := Color("#10192380")
		if used:
			draw_rect(panel, Color("#131b2736"))
			draw_rect(panel, Color("#17212d80"), false, 0.5)
			bolt = Vector2.ONE * 1.06
			bolt_color = Color("#283339b0")
		elif hidden:
			var dim := at.distance_squared_to(actor.global_position)>56.0*56.0
			draw_rect(panel, Color("#11192404" if dim else "#11192408"))
			draw_rect(panel, Color("#11192417" if dim else "#1119242e"), false, 0.32)
			bolt = Vector2.ONE * 0.72
			bolt_color = Color("#10192328" if dim else "#10192350")
		else:
			draw_rect(panel, Color("#11192410"))
			draw_rect(panel, Color("#11192460"), false, 0.4)
		for sx in [-1,1]:
			for sy in [-1,1]:
				var p := at+Vector2(sx,sy)*(HALF-1.6)
				draw_rect(Rect2(p - bolt * 0.5, bolt), bolt_color)
		if not used: continue
		for i in range(-1,2):
			var slot := at+Vector2(i*2.3,0)
			draw_line(slot-Vector2(.5,1.6),slot+Vector2(.5,1.6),Color("#17223288"),.74)
		draw_line(panel.position+Vector2(3,3),panel.end-Vector2(3,3),Color("#202531a8"),1.2)
		draw_line(panel.position+Vector2(3,15),panel.end-Vector2(3,15),Color("#202531a8"),1.2)

func _draw_flash() -> void:
	var t := 1.0 - _pulse / .52
	var out := 1.0 - (1.0 - t) * (1.0 - t)
	var tint := Color(FLASH[_flash_kind], 1.0 - smoothstep(0.38, 1.0, t))
	var edge := Vector2.ONE * HALF
	_flash.draw_rect(Rect2(-edge, edge * 2), Color(tint, 0.26 * (1.0 - t)))
	_flash.draw_rect(Rect2(-edge, edge * 2), Color(tint, 1.0 - t), false, 0.9)
	match _flash_kind:
		Kind.ALARM:
			# The noise cue already draws the alarm's expanding waves.
			for side in [-1, 1]:
				for i in 3:
					var d := Vector2(side, 0).rotated((i - 1) * 0.48)
					var p := d * (12.0 + 5.0 * out)
					_flash.draw_line(p, p + d * (5.0 - 3.0 * t), tint, 1.7, true)
		Kind.BIND:
			for i in 4:
				var d := Vector2.from_angle(i * PI / 2.0 + PI / 4.0)
				var p := d * (22.0 - 11.0 * out)
				_flash.draw_polyline(PackedVector2Array([p+d.rotated(-PI/4)*6, p, p+d.rotated(PI/4)*6]), tint, 1.5, true)
		Kind.MARK:
			for i in 6:
				var a := i * PI / 3.0 + t
				var p := Vector2.from_angle(a) * (11.0 + 5.0 * out)
				_flash.draw_arc(Vector2.ZERO, p.length(), a-0.42, a+0.42, 12, tint, 0.85, true)
				_flash.draw_line(p * 0.88, p * 1.2, tint, 1.4, true)
		Kind.HEAD:
			for side in [-1, 1]:
				var p := Vector2(side * (19.0 - 6.0 * out), 0)
				_flash.draw_arc(p + Vector2(0, -2), 3, PI, TAU, 12, tint, 1.6, true)
				_flash.draw_rect(Rect2(p - Vector2(4, 2), Vector2(8, 6)), tint, false, 1.6)
		Kind.VIBRATION:
			for side in [-1, 1]:
				for i in 3:
					var radius := 5.0 + 4.0 * i + 9.0 * out
					var angle := PI if side < 0 else 0.0
					_flash.draw_arc(Vector2.ZERO, radius, angle - 0.8, angle + 0.8, 16, tint, 1.5, true)
		Kind.STIMULUS:
			for i in 12:
				var d := Vector2.from_angle(i * PI / 6.0)
				var p := d * (HALF + out * (11.0 if i % 2 else 5.0))
				_flash.draw_line(p - d * 3, p, tint, 1.4, true)
		Kind.HEELS:
			for side in [-1, 1]:
				for i in 2:
					var p := Vector2(side * 13, 7.0 - 13.0 * out + i * 5)
					_flash.draw_polyline(PackedVector2Array([p + Vector2(-3,3), p, p + Vector2(3,3)]), tint, 1.2, true)
