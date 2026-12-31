extends Node2D

const Actor := preload("res://player/player.gd")
const Vaults := preload("res://factory/vaults.gd")
const Rooms := preload("res://factory/rooms.gd")
const Traps := preload("res://factory/floor_traps.gd")
const APPEAR := 25.0 * 60.0
const DURATION := 15.0
const RADIUS := 18.0
# Include the progress arc and its moving tip, not just the contact radius.
const CLEARANCE := RADIUS + 4.0
var _sites: Dictionary[Vector2,String] = {}
var _probe := PhysicsShapeQueryParameters2D.new()
var _check_restore := false
var _next_attempt := APPEAR
var stage
var elapsed := 0.0
var active := false
var glow := ShaderMaterial.new()

func install(world, access: Traps.FloorAccess) -> void:
	stage = world
	hide()
	# Resolve after the actor, patrols and ground traps have advanced.
	process_physics_priority = 10
	world.get_node("Floor").add_child(self)
	# Retain the safe sites, not the full temporary flood map.
	for at: Vector2 in world.traps.sites:
		var room := _room(at)
		if room and access.covers(Rect2(at,Vector2.ZERO).grow(CLEARANCE)):
			_sites[at] = room
	var shape := CircleShape2D.new()
	shape.radius = CLEARANCE
	_probe.shape = shape
	_probe.collision_mask = 7
	_probe.exclude = [world.player.get_rid()]
	var disc := Polygon2D.new()
	var side := RADIUS + 6.0
	disc.polygon = PackedVector2Array([Vector2(-side,-side),Vector2(side,-side),Vector2(side,side),Vector2(-side,side)])
	glow.shader = preload("res://pixel_top/residence/mana_circle.gdshader")
	glow.set_shader_parameter("extent",RADIUS / .86)
	disc.material = glow
	disc.show_behind_parent = true
	add_child(disc)
	world.player.pleasure.climax.connect(_interrupt)

func _room(at: Vector2) -> String:
	var room: String = get_parent().location_at(at)
	if Rooms.info(room).is_empty() or room in Vaults.ROOMS or stage.card_rooms.has(room): return ""
	return room

func _clear(at: Vector2) -> bool:
	# Doors, seats and deployed objects may have moved since map construction.
	_probe.transform = Transform2D(0,at)
	for hit in get_world_2d().direct_space_state.intersect_shape(_probe):
		if hit.collider is StaticBody2D: return false
	return true

func _choose() -> Vector2:
	# Use the reachable placement grid, but roll rooms first so large rooms have no extra weight.
	var choices := {}
	var traps: Traps = stage.traps
	for at: Vector2 in _sites:
		if traps.plates.has(Vector2i(at/Traps.GRID)): continue
		if stage.lines and stage.lines.overlaps(at): continue
		choices.get_or_add(_sites[at],[]).append(at)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([stage.run_seed,"exit_circle"])
	var rooms := choices.values()
	while not rooms.is_empty():
		var points: Array = rooms.pop_at(rng.randi_range(0,rooms.size()-1))
		while not points.is_empty():
			var at: Vector2 = points.pop_at(rng.randi_range(0,points.size()-1))
			if _clear(at): return at
	return Vector2.INF

func accepts(data: Variant) -> bool:
	if not data is Dictionary: return false
	var at: Variant = data.get("at")
	var seconds: Variant = data.get("seconds")
	return at is Vector2 and at in stage.traps.sites and not _room(at).is_empty() and seconds is float and seconds >= 0.0 and seconds < DURATION

func restore(at: Vector2, seconds: float) -> void:
	# Saved furniture and traps have to finish restoring before checking collisions.
	reveal(at,seconds)
	hide()
	_check_restore = true

func reveal(at: Vector2, seconds := 0.0) -> void:
	position = at
	active = true
	stage.traps.reserved_cell = Vector2i(at/Traps.GRID)
	elapsed = seconds
	glow.set_shader_parameter("intensity",1.0 if elapsed else .72)
	show()
	queue_redraw()

func _interrupt(_scale := 0.0) -> void:
	if elapsed == 0.0: return
	elapsed = 0.0
	glow.set_shader_parameter("intensity",.72)
	queue_redraw()

func _physics_process(delta: float) -> void:
	if stage.escaped: return
	var p: Actor = stage.player
	if _check_restore:
		_check_restore = false
		if _sites.has(position) and _clear(position):
			show()
		else:
			active = false
			_interrupt()
			stage.traps.reserved_cell = Vector2i.MAX
	if not active:
		if stage.run_seconds + 0.000001 < _next_attempt: return
		var at := _choose()
		if not at.is_finite():
			_next_attempt = stage.run_seconds + 1.0
			return
		reveal(at)
		p.action_reported.emit("撤离魔法阵浮现",&"info")
		return
	var airborne := p.posture == Actor.Posture.STANDING and p.step.active
	if (p.global_position.distance_squared_to(global_position) > RADIUS*RADIUS or airborne
			or p.being_escorted or p.capture_arm or p.focus_active or p.pleasure.lock_left > 0.0
			or stage.traps.encounter._exposed()):
		_interrupt()
		return
	if not elapsed: glow.set_shader_parameter("intensity",1.0)
	elapsed += delta
	queue_redraw()
	if elapsed + 0.000001 >= DURATION:
		stage._finish_escape(true)

func _draw() -> void:
	if not active: return
	draw_circle(Vector2.ZERO,RADIUS,Color("56349248"))
	if elapsed <= 0.0: return
	draw_arc(Vector2.ZERO,RADIUS+2,0,TAU,80,Color("1d17399c"),2.3)
	var angle := TAU*elapsed/DURATION - PI*.5
	draw_arc(Vector2.ZERO,RADIUS+2,-PI*.5,angle,80,Color("ffe397"),1.4)
	draw_circle(Vector2.from_angle(angle)*(RADIUS+2),1.45,Color("fffad8"))
