extends Node2D

const Patrol := preload("res://factory/patrol.gd")
const Art := preload("res://factory/iron_art.gd")
const CLEARANCE := 32.0
const Ink := Color("#101925")
const Standby := Color("#73e7e7")
const Amber := Color("#ffbb54")
var _plate := PackedVector2Array([Vector2(-23,2),Vector2(-18,-3),Vector2(18,-3),Vector2(23,2),
	Vector2(23,15),Vector2(18,20),Vector2(-18,20),Vector2(-23,15),Vector2(-23,2)])

# The dock paints the sleeping unit. Its hull only blocks movement until dispatch.
var chassis: StaticBody2D
var circuit: PackedVector2Array
var _pulse := 0.0
var _release := 0.0
@onready var sight = $"../../Sight"

# Only accept a saved berth on a generated main-aisle circuit. A new berth
# must clear existing hazards, including those restored from pre-dock saves.
func place(stage, posts: Array, mounts: PackedVector2Array) -> void:
	var floor_map = stage.get_node("Floor")
	var plan: Dictionary = floor_map.active_plan
	var obstacles := mounts.duplicate()
	for site in stage.mana_springs + stage.crevices:
		obstacles.append(site.global_position)
	for door in plan.doors:
		obstacles.append(floor_map.world(door[0],door[1]))
	for path: Array in plan.branches.values():
		obstacles.append(floor_map.world(path.back().x,path.back().y))
	var covers: Array[Rect2] = []
	for box in plan.cover:
		covers.append(Rect2(floor_map.world(box[0],box[1]),Vector2(box[2],box[3])*floor_map.PLAN_SCALE))
	var saved: Vector2 = stage.resume_data.get("shift",{}).get("iron_dock",Vector2.INF)
	var world: Dictionary = stage.resume_data.get("world",{})
	var occupied := PackedVector2Array()
	for key in world.get("traps",stage.traps.plates):
		occupied.append(Vector2(key)*stage.traps.GRID)
	if not stage.resume_data.is_empty() and not saved.is_finite():
		occupied.append(stage.resume_data.actor.position)
		for row in stage.resume_data.shift.units: occupied.append(row.position)
		for at in world.get("stools",[]): occupied.append(at)
		for row in world.get("deployments",[]): occupied.append(row[1])
	if stage.lines:
		for line in stage.lines.devices: covers.append(line.strip)
	var best := -INF
	for post in posts:
		var points: PackedVector2Array = post.points
		if post.kind != Patrol.Kind.BOX or points.size() != 4: continue
		var a := points[0].lerp(points[3],.5)
		var b := points[1].lerp(points[2],.5)
		var side := a.direction_to(b).orthogonal()
		for fraction in [.5,.32,.68]:
			for offset in [18,-18]:
				var point: Vector2 = a.lerp(b,fraction) + side*offset
				if point == saved:
					position = point
					circuit = points
					return
				var gap := minf(a.distance_to(point),b.distance_to(point))
				for at in occupied:
					var distance := at.distance_to(point)
					if distance < CLEARANCE: gap = minf(gap,distance)
				for at in obstacles: gap = minf(gap,at.distance_to(point))
				for rect in covers: gap = minf(gap,point.distance_to(point.clamp(rect.position,rect.end)))
				if gap <= best: continue
				best = gap
				position = point
				circuit = points
				if gap >= 72 and not saved.is_finite(): return

func _ready() -> void:
	name = "IronDock"
	process_physics_priority = 3
	visible = false
	chassis = StaticBody2D.new()
	chassis.name = "ParkedIron"
	chassis.collision_mask = 0
	chassis.input_pickable = false
	var hull := CircleShape2D.new()
	hull.radius = Patrol.BOX_RADIUS
	var shape := CollisionShape2D.new()
	shape.shape = hull
	chassis.add_child(shape)
	add_child(chassis)

func dispatch(boss: Patrol) -> void:
	boss.assign_circuit(circuit,0)
	boss.global_position = global_position
	boss.rotation = global_position.angle_to_point(boss.actor.global_position)
	boss.visible = sight.can_see(global_position,false,true)
	_release = .55

func vacate() -> Rect2:
	chassis.collision_layer = 0
	remove_child(chassis)
	chassis.queue_free()
	chassis = null
	queue_redraw()
	return Rect2(global_position-Vector2(20,21),Vector2(40,39))

func _physics_process(delta: float) -> void:
	visible = sight.can_see(global_position,false,true)
	if not chassis and _release<=0: return
	_release = maxf(0,_release-delta)
	if visible:
		_pulse = fposmod(_pulse+delta*2.7,TAU)
		queue_redraw()

func _draw() -> void:
	draw_colored_polygon(_plate,Color("#283643"))
	draw_polyline(_plate,Ink,1.8)
	var light := Standby.lerp(Color.WHITE,.22+.2*sin(_pulse)) if chassis else (Amber if _release>0 else Color("#495960"))
	for side in [-1,1]:
		var x: int = 20*side
		draw_rect(Rect2(x-2,2,4,13),Ink)
		draw_rect(Rect2(x-1,3,2,8),Color("#60778a"))
		draw_rect(Rect2(x-1,12,2,2),light)
		for i in 3:
			var start := Vector2(side*(9+i*3),18)
			draw_line(start,start+Vector2(side*1.5,-2.5),Color("#c49850"),1.45)
		draw_rect(Rect2(8*side-4,7,8,7),Ink)
	if chassis:
		var extent := Vector2.ONE*Art.Tile*Art.Scale
		draw_texture_rect(Art.icon(),Rect2(-extent*.5,extent),false,Color("#a3b8cd"))
		var core := Vector2(0,4) if Art.Options.iron_triad else Vector2(-1,-1)
		draw_circle(core,3.5,Ink)
		draw_circle(core,5.5+sin(_pulse),Color(light,.14))
		draw_circle(core,2.4,light)
		draw_circle(core,1,Color.WHITE)
	elif _release>0:
		var t := _release/.55
		draw_arc(Vector2(0,8),30-18*t,0,TAU,32,Color(Amber,.75*t),1.25)
