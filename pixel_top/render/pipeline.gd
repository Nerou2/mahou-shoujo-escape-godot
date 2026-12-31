extends CanvasLayer
# Isolate the world canvas. UI, minimap and inspector remain at the native window resolution.
const Terms := preload("res://factory/terms.gd")
const Settings := preload("res://factory/display_options.gd")
const Playfield := preload("res://factory/playfield.gd")
const Resolve := preload("res://pixel_top/render/resolve.gdshader")
const Relief := preload("res://pixel_top/render/relief.gd")
const Bolt := preload("res://factory/magic_bolt.gd")
const Capsule := preload("res://factory/capsule_flight.gd")
const Patrol := preload("res://factory/patrol.gd")
const COMBAT_LIGHTS := 2
const MAX_LIGHTS := 12
const SPELL_LIGHTS := 2
const JITTER := [Vector2(-.25,.125),Vector2(.25,-.125),Vector2(.125,.25),Vector2(-.125,-.25)]
var stage: Node2D
var scene: SubViewport
var relief: SubViewport
var geometry: Relief
var history: Array[SubViewport] = []
var output := TextureRect.new()
var shader := ShaderMaterial.new()
var previous := Transform2D.IDENTITY
var last_time := 0
var last_actor := Vector2.ZERO
var frame := 0
var compact := false
var old_mask: int
var old_layer: int
var bolts: Array[Bolt] = []
var capsules: Array[Capsule] = []
var fixture_region := Rect2()
var nearby := PackedInt32Array()
var lamps := PackedVector4Array()
var hues := PackedVector4Array()

func _target(label: String) -> SubViewport:
	var view := SubViewport.new()
	view.name = label
	view.disable_3d = true
	view.gui_disable_input = true
	view.handle_input_locally = false
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	return view

func _ready() -> void:
	stage = get_parent()
	name = "FoundryRender"
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	var main := get_viewport()
	old_mask = main.canvas_cull_mask
	old_layer = stage.visibility_layer
	stage.visibility_layer = 2
	main.set_canvas_cull_mask_bit(1,false)
	output.mouse_filter = Control.MOUSE_FILTER_IGNORE
	output.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	output.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(output)
	shader.shader = Resolve
	shader.set_shader_parameter("steel",preload("res://pixel_top/render/steel_nr.png"))
	shader.set_shader_parameter("warehouse",preload("res://pixel_top/render/warehouse_rgbm.png"))
	apply_quality()
	for i in 2:
		var target := _target("History%d"%i)
		history.append(target)
		var surface := ColorRect.new()
		surface.material = shader
		target.add_child(surface)
		surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	relief = _target("Height")
	geometry = Relief.new()
	relief.add_child(geometry)
	geometry.setup(stage)
	scene = _target("World")
	RenderingServer.viewport_attach_canvas(scene.get_viewport_rid(),stage.get_canvas())
	shader.set_shader_parameter("source",scene.get_texture())
	shader.set_shader_parameter("height_map",relief.get_texture())
	lamps.resize(MAX_LIGHTS + SPELL_LIGHTS + COMBAT_LIGHTS)
	hues.resize(lamps.size())
	for child in stage.get_children(): _watch_shot(child)
	stage.child_entered_tree.connect(_watch_shot)
	RenderingServer.frame_pre_draw.connect(_frame)

func apply_quality() -> void:
	compact = Settings.scene_quality == Settings.Quality.BALANCED
	shader.set_shader_parameter("compact",compact)
	# The previous lighting pass may have the same size but a different exposure.
	frame = 0

func _process(_delta: float) -> void:
	var main := get_viewport()
	geometry.update_view(main.canvas_transform.affine_inverse() * Playfield.render_rect(main.get_visible_rect().size))

func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_frame)
	RenderingServer.viewport_remove_canvas(scene.get_viewport_rid(),stage.get_canvas())
	get_viewport().canvas_cull_mask = old_mask
	stage.visibility_layer = old_layer

# Track live and restored projectiles without traversing the scene every frame.
func _watch_shot(node: Node) -> void:
	if node is Bolt:
		bolts.append(node)
		node.tree_exiting.connect(func(): bolts.erase(node),CONNECT_ONE_SHOT)
	elif node is Capsule:
		capsules.append(node)
		node.tree_exiting.connect(func(): capsules.erase(node),CONNECT_ONE_SHOT)

func _spill(index: int, at: Vector2, strength: float, radius: float, color: Color) -> int:
	if strength < .01 or not stage.get_node("RoomSight").contains_exposed_point(at): return index
	var tint := color.srgb_to_linear()
	lamps[index] = Vector4(at.x,at.y,10.,radius)
	hues[index] = Vector4(tint.r,tint.g,tint.b,strength)
	return index+1

func _action_light(view: Rect2, count: int) -> int:
	var player = stage.player
	var moves = player.techniques
	var origin: Vector2 = player.marker.global_position
	if player.casting:
		var energy: float = player.cast_progress
		if player.casting == player.BOLT:
			var direction: Vector2 = player.bolt_aim
			if direction.is_zero_approx(): direction = Vector2.UP.rotated(player.marker.global_rotation)
			origin += direction*10.
			energy *= .52+.48*player.bolt_charge
		else:
			energy *= .46
		if view.has_point(origin):
			return _spill(count,origin,energy*1.8,23.+energy*28.,stage.spell_fx.TINT[player.casting.effect])
	if moves.swing_left <= 0.: return count
	var kick: bool = moves.swing == moves.Move.KICK
	if not kick and moves.gun_rank:
		var nose := origin+Vector2.UP.rotated(moves.swing_angle)*float(moves.muzzle_offset())
		var heat := pow(moves.swing_left/moves.swing_seconds(),2.)
		if view.has_point(nose):
			return _spill(count,nose,heat*1.65,26.+moves.Firearm.RECOIL[moves.gun_rank],moves.Firearm.TINT[moves.gun_rank])
	elif moves.contact_point.is_finite() and view.has_point(moves.contact_point):
		return _spill(count,moves.contact_point,1.45*(1.-moves.contact_progress()),31. if kick else 23.,moves.HEEL if kick else moves.FIST)
	return count

func _spell_lights(view: Rect2, count: int) -> int:
	var limit := count+SPELL_LIGHTS
	count = _action_light(view,count)
	# Prefer the newest shot when a burst overlaps a fading hit.
	for i in range(bolts.size()-1,-1,-1):
		var shot := bolts[i]
		if not shot.is_visible_in_tree() or not view.has_point(shot.global_position): continue
		var tint := Color("#c49bff")
		var power := 1.6+shot.charge
		var radius := 36.+shot.charge*12.
		if shot.wave:
			tint = Color("#68dfff")
			power *= 1.-shot.windup/Bolt.Moves.WAVE_WINDUP
		elif shot.gun_rank:
			tint = Bolt.Moves.Firearm.TINT[shot.gun_rank]
			power = 1.1 if shot.gun_rank == Bolt.Moves.Firearm.SNIPER else .72
			radius = 22.
		if shot._impact_left > 0.:
			var remaining := shot._impact_left / Bolt.IMPACT_SECONDS
			power *= remaining*remaining*1.9
			radius += 18.*(1.-remaining)
		count = _spill(count,shot.global_position+shot._normal*2.,power,radius,tint)
		if count == limit: return count
	for item in capsules:
		var point := item.global_position
		if not item.landed: point += item._point(item.progress)
		if not view.has_point(point): continue
		var power := 2.1*(1.-item.progress) if item.landed else .55
		count = _spill(count,point,power,54. if item.landed else 20.,Capsule.MINT)
		if count == limit: return count
	var fx = stage.spell_fx
	for f in fx.flashes:
		if not fx.TINT.has(f.effect): continue
		var point: Vector2 = fx.to_global(f.origin)
		if not view.has_point(point): continue
		var power := (2.5 if f.radius>0. else 1.)*pow(1.-f.age/f.duration,2.)
		count = _spill(count,point,power,maxf(32.,f.radius*1.35),fx.TINT[f.effect])
		if count == limit: break
	return count

# Fired rounds can remain visible after the turret itself leaves sight.
func _round_light(gun, view: Rect2, count: int) -> int:
	var pos: Vector2
	var grade: int
	var power := .82
	var radius := 21.
	if not gun._sparks.is_empty():
		var spark: Dictionary = gun._sparks.back()
		pos = spark.at
		grade = spark.grade
		var fade: float = 1.-spark.age/gun.SPARK_TIME
		power = (2.15 if spark.direct else 1.4)*fade*fade
		radius = 37.-9.*fade
	elif not gun.rounds.is_empty():
		var shot: Dictionary = gun.rounds.front()
		if shot.travel < 14.: return count
		pos = gun.global_position+shot.dir*shot.travel
		grade = gun._shot_grade(shot)
	else:
		return count
	if not view.has_point(pos) or not gun.sight.can_see(pos,false,true): return count
	var tone: Color = gun.tracer_color(grade).srgb_to_linear()
	lamps[count] = Vector4(pos.x,pos.y,9.,radius)
	hues[count] = Vector4(tone.r,tone.g,tone.b,power)
	return count+1

# Read the same timers as the enemy sprites. Pauses and interrupted attacks
# stop the lighting with the animation, including on the frame of defeat.
func _combat_lights(view: Rect2, count: int) -> int:
	var first := count
	for unit in stage.get_node("PatrolEncounter").enemies:
		if count-first == COMBAT_LIGHTS: break
		if unit.kind == Patrol.Kind.TURRET:
			count = _round_light(unit,view,count)
			if count-first == COMBAT_LIGHTS: break
		if not view.has_point(unit.global_position) or not unit.is_visible_in_tree(): continue
		var pos: Vector2 = unit.global_position
		var tint := Vector3(1.,.095,.028)
		var power := 0.
		var reach := 33.
		if unit._flash_left > 0.:
			var broken: bool = unit.health <= 0
			var fade: float = unit._flash_left / (Patrol.SHUTDOWN_FLASH if broken else Patrol.HIT_FLASH)
			tint = Vector3(1.,.48,.11)
			power = fade * (2.55 if broken else 1.38)
			reach = 32.+(1.-fade)*28. if broken else 28.
			if not broken: pos -= unit._impact_axis*5.
		elif unit.health > 0 and unit.down_left <= 0.:
			var move = unit.special
			var drone: bool = unit.kind == Patrol.Kind.DRONE
			if not drone: tint = Vector3(1.,.32,.055)
			if unit._strike_left > 0.:
				power = 1.6*unit._strike_left/Patrol.STRIKE_FX
				pos += unit._strike_axis*9.
			elif move.phase == move.Phase.AIM:
				power = .26+1.14*smoothstep(0.,1.,1.-move.left/move.duration)
				pos += move.axis*10.
			elif not unit.iron and move.phase == move.Phase.HOOK:
				pos += move.axis*maxf(move.travel,10.)
				power = 1.5-.8*smoothstep(10.,38.,move.travel)
				reach = 24.
			elif not unit.iron and move.phase == move.Phase.PULL:
				pos = unit.actor.global_position.move_toward(pos,7.)
				power = .46+1.68*smoothstep(move.PULL_TIME-.2,move.PULL_TIME,move.left)
				reach = 30.
			elif move.phase == move.Phase.DASH:
				power = 1.38
				pos += move.axis*8.
			elif move.phase == move.Phase.MELEE:
				power = move.windup(drone)*1.15
				pos += unit.global_transform.x*8.
			elif unit.iron:
				var fx = unit._art
				var windup: bool = unit.MOVES.has(unit.act)
				if not windup and fx.remaining <= 0.: continue
				var action: int = unit.act if windup else fx.action
				var pulse: bool = action == unit.Act.PULSE
				var tone: Color = (fx.Violet if pulse else fx.Amber).srgb_to_linear()
				tint = Vector3(tone.r,tone.g,tone.b)
				power = 1.55*smoothstep(0.,1.,1.-unit.left/unit.windup_time()) if windup else 2.*fx.remaining/fx.Duration
				reach = 62. if pulse else 48.
				if not pulse:
					var axis: Vector2 = unit.aim if windup else fx.direction
					pos += axis.normalized()*13.
			elif unit.kind == Patrol.Kind.TURRET:
				if unit._recoil_time > 0.:
					pos += unit._launch_dir*14.
					power = 2.4*pow(unit._recoil_time/unit.RECOIL_TIME,2.)
				elif unit.warning_left > 0.:
					pos += unit._direction()*12.
					tint = Vector3(1.,.06,.025)
					power = smoothstep(0.,1.,1.-unit.warning_left/unit.WARNING)
		if power <= .001 or not stage.get_node("RoomSight").contains_exposed_point(unit.global_position): continue
		if pos != unit.global_position and not stage.get_node("RoomSight").contains_exposed_point(pos): continue
		lamps[count] = Vector4(pos.x,pos.y,11.,reach)
		hues[count] = Vector4(tint.x,tint.y,tint.z,power)
		count += 1
	return count

func _lights(view: Rect2) -> void:
	var area := view.grow(60)
	var count := 0
	var limit := 8 if compact else MAX_LIGHTS
	var sight = stage.get_node("RoomSight")
	for spring in stage.mana_springs:
		if spring.remaining <= 0.0 or not area.has_point(spring.position) or not spring.is_visible_in_tree(): continue
		if not sight.contains_exposed_point(spring.position): continue
		lamps[count] = Vector4(spring.position.x,spring.position.y,15,62)
		hues[count] = Vector4(.04,.48,1.0,1.24)
		count += 1
		if count == limit: break
	# Equipment first, then wall lights, then light spilling in from outside the camera.
	var fixtures = stage.get_node("Floor").lamps
	# Fixed lights never move after dress(). Refresh candidates only when the
	# camera leaves this margin, while keeping the per-frame priority exact.
	if not fixture_region.encloses(area):
		fixture_region = area.grow(64.)
		nearby.clear()
		for i in fixtures.emitters.size():
			var light: Vector4 = fixtures.emitters[i]
			if fixture_region.has_point(Vector2(light.x,light.y)): nearby.append(i)
	for priority in 3:
		if count == limit: break
		for i in nearby:
			var entry: Vector4 = fixtures.emitters[i]
			var pos := Vector2(entry.x,entry.y)
			if not area.has_point(pos): continue
			var rank := 2
			if view.has_point(pos): rank = 0 if i >= fixtures.wall_count else 1
			if rank != priority: continue
			lamps[count] = Vector4(entry.x,entry.y,absf(entry.z),entry.w)
			hues[count] = Vector4(1.0,.36,.085,1.42) if entry.z<0. else Vector4(.06,.68,1.0,1.14)
			count += 1
			if count == limit: break
	# Reserve separate slots so firing cannot make a wall lamp blink out.
	shader.set_shader_parameter("fixture_count",count)
	count = _spell_lights(area,count)
	shader.set_shader_parameter("lamp_count",_combat_lights(view,count))
	shader.set_shader_parameter("lights",lamps)
	shader.set_shader_parameter("hues",hues)

func _frame() -> void:
	var main := get_viewport()
	var area := Playfield.render_rect(main.get_visible_rect().size)
	var scale := main.get_final_transform().get_scale()
	var pixels := (area.size * scale).round().max(Vector2(16,16))
	var factor := minf(1.,(800. if compact else 1440.)/pixels.y)
	var size := Vector2i((pixels * factor).round())
	if scene.size != size:
		scene.size = size
		relief.size = size / 2
		for target in history: target.size = size
		frame = 0
	output.size = area.size
	var camera := main.canvas_transform
	var world := camera.affine_inverse() * area
	var matrix := camera.scaled(Vector2(size)/area.size)
	var actor: Vector2 = stage.player.global_position
	var velocity := matrix.origin - previous.origin
	var valid := frame>0 and velocity.length()<64. and previous.x.is_equal_approx(matrix.x) and actor.distance_to(last_actor)<32.
	var now := Time.get_ticks_usec()
	var dt := (now-last_time)*.000001
	last_time = now
	valid = valid and dt < .12 and not get_tree().paused
	# Stationary nearest-neighbour sprites must stay on the same texels.
	var jitter: Vector2 = JITTER[frame%4]*smoothstep(.15,1.5,velocity.length()) if valid else Vector2.ZERO
	shader.set_shader_parameter("shutter",minf(.40,.004/maxf(get_process_delta_time(),.001)))
	var sample_matrix := matrix
	sample_matrix.origin += jitter
	RenderingServer.viewport_set_canvas_transform(scene.get_viewport_rid(),stage.get_canvas(),sample_matrix)
	relief.canvas_transform = matrix.scaled(Vector2(relief.size)/Vector2(size))
	_lights(world)
	shader.set_shader_parameter("world_rect",Vector4(world.position.x,world.position.y,world.size.x,world.size.y))
	shader.set_shader_parameter("actor",actor)
	shader.set_shader_parameter("actor_delta",actor-last_actor)
	shader.set_shader_parameter("pan",velocity)
	shader.set_shader_parameter("jitter",jitter)
	shader.set_shader_parameter("valid",valid)
	shader.set_shader_parameter("low_visibility",stage.player.body.trait_of("blinded") > 0 or Terms.rank("dark")>0)
	var write := frame%2
	history[1-write].render_target_update_mode = SubViewport.UPDATE_DISABLED
	history[write].render_target_update_mode = SubViewport.UPDATE_ALWAYS
	shader.set_shader_parameter("last_frame",history[1-write].get_texture())
	output.texture = history[write].get_texture()
	previous = matrix
	last_actor = actor
	frame += 1
