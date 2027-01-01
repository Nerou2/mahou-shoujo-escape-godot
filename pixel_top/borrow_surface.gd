extends Node2D

const Height := preload("res://items/item.gd").Height
enum { NONE, EDGE, ROUGH, PAD, LIP, WATER }

# Kind, height mask, outward normal, width as a fraction of the prop, floor depth.
# Map furniture is axis-aligned. Each covered level has the same XY edge.
const FACES := {
	"workbench": [EDGE, Height.MEDIUM, -1, .21, 0.0],
	"wash-sink": [WATER, Height.LOW, 1, .82, 17.0],
	"packing-bench": [ROUGH, Height.MEDIUM, 1, .65, 0.0],
	"salvage": [ROUGH, Height.LOW | Height.MEDIUM, 1, .46, 0.0],
	"parts-bins": [LIP, Height.MEDIUM | Height.HIGH, 1, .83, 0.0],
	"return-cage": [LIP, Height.MEDIUM, -1, .82, 0.0],
	"pallet": [PAD, Height.LOW, 1, .91, 18.0],
	"conveyor": [PAD, Height.LOW | Height.MEDIUM, 1, .84, 0.0],
	"robot-jig": [ROUGH, Height.MEDIUM, -1, .62, 0.0],
	"sewing-bench": [PAD, Height.MEDIUM, -1, 1.0, 0.0],
	"motor-stand": [PAD, Height.LOW, -1, .82, 0.0],
	"test-platform": [PAD, Height.LOW, 1, .78, 18.0],
	"prototype": [EDGE, Height.MEDIUM, -1, .16, 0.0],
	"file-rack": [LIP, Height.LOW | Height.MEDIUM | Height.HIGH, 1, .9, 0.0],
	"monitor-console": [PAD, Height.MEDIUM, 1, 1.0, 0.0],
}

# The same part can reach several surfaces. Only the best bonus per action applies.
static func bonus(actor, item, contacts: int, wet := false) -> Vector2i:
	var result := Vector2i.ZERO
	if contacts & (1 << ROUGH): result.x = 3
	elif contacts & (1 << EDGE): result.x = 2
	if contacts & (1 << LIP) and item.trait_of("catch_edge"): result.y = 3
	elif contacts & (1 << PAD) and not wet: result.y = 2
	if result.x and (not item.trait_of("abrades") or not actor.body.allows_active(item,item.Method.STRUGGLE)):
		result.x = 0
	# The bonus changes the fit threshold itself. Other restrictions still apply.
	if result.y and (not item.trait_of("slip_track") or item.hook_assisted or item.action_dexterity(result.y)==0 or not actor.body.allows_active(item,item.Method.SLIP,0,false)):
		result.y = 0
	return result

var kind: int
var heights: int
var normal: int
var strip: Rect2
var water_rows: Array[Rect2] = []
var fixture_id: String

func setup(prop, floor_node: Node2D) -> void:
	fixture_id = prop.kind
	var spec: Array = FACES[prop.kind]
	kind = spec[0]
	heights = spec[1]
	normal = spec[2]
	var width: float = prop.extent.x * spec[3]
	var x := -width * .5
	if kind == EDGE:
		x = prop.extent.x * .5 - width if prop.kind == "workbench" else -prop.extent.x * .5
	strip = Rect2(x, prop.extent.y * .5 * normal, width, spec[4])
	if kind == WATER:
		# The same stepped silhouette drives the wet footprint and the pixel art.
		var widths := [Vector2(.32,.59),Vector2(.15,.68),Vector2(.08,.85),Vector2(.03,.96),
			Vector2(0,1),Vector2(.11,.95),Vector2(.18,.78),Vector2(.27,.53)]
		var row_height := strip.size.y / widths.size()
		for i in widths.size():
			var ends:Vector2 = widths[i]*width
			water_rows.append(Rect2(ends.x, i*row_height, ends.y-ends.x, row_height))
	if strip.size.y > 0:
		# A ground patch belongs behind actors even when its fixture is drawn in front.
		floor_node.add_child(self)
		global_position = prop.global_position
	else:
		prop.add_child(self)

func description() -> String:
	if kind == WATER: return "地面积水"
	if strip.size.y > 0.0: return "防滑地垫"
	var level: String = {
		Height.LOW:"低位", Height.MEDIUM:"中位", Height.HIGH:"高位",
		Height.LOW | Height.MEDIUM:"低、中位", Height.MEDIUM | Height.HIGH:"中、高位",
		Height.LOW | Height.MEDIUM | Height.HIGH:"低、中、高位"
	}[heights]
	return tr(["","%s硬棱","%s粗面","%s防滑边","%s挡边"][kind]) % tr(level)

func covers_corner(local: Vector2, height: int) -> bool:
	if (heights & height) == 0 or not is_equal_approx(local.y, strip.position.y): return false
	if kind == PAD: return local.x >= strip.position.x and local.x <= strip.end.x
	return fixture_id == "prototype" and local.x > 0

func touches(prop, actor, part: StringName) -> bool:
	var local := to_local(actor.global_position)
	if (local.y - strip.position.y) * normal < 0.0: return false
	var point := local.clamp(strip.position, strip.end)
	var ground := strip.size.y > 0
	if kind == WATER:
		var closest := INF
		var offset := local - strip.position
		for row in water_rows:
			var near := offset.clamp(row.position, row.end)
			var distance := near.distance_squared_to(offset)
			if distance < closest:
				closest = distance
				point = strip.position + near
	var delta := point - local
	if ground:
		# A reachable spot beyond the footprint is not under the player.
		if actor.on_stool or (actor.step.active and actor.posture == actor.Posture.STANDING): return false
		if delta.length() > actor.marker.radius_toward(actor.posture, delta): return false
	var at := to_global(point)
	return actor.environment_contact(part, at, heights, ground) and prop.clear_to(actor, at)

const INK := Color("182635")
const STEEL := Color("728da0")
const GLINT := Color("d2e2df")
const AMBER := Color("ffbb5a")
const RUBBER := Color("204246")
const TREAD := Color("54998e")
const RIM := Color("93d6bf")

func _draw() -> void:
	var width := strip.size.x
	draw_set_transform(strip.position, 0.0, Vector2(1, normal if normal else 1))
	if kind == WATER:
		_draw_water(width)
	elif strip.size.y > 0:
		_draw_mat(width, strip.size.y)
	elif kind == PAD:
		draw_rect(Rect2(0,-2,width,3.5), INK)
		draw_rect(Rect2(.5,-1.5,width-1,2.5), RUBBER)
		for i in range(2, int(width)-2, 3):
			draw_line(Vector2(i,-1.1), Vector2(i-1,.4), TREAD, 1)
		draw_rect(Rect2(1,.5,width-2,.5), RIM)
		for x in [.5, width-2]:
			draw_rect(Rect2(x,-1.5,1.5,2.5), STEEL)
			draw_rect(Rect2(x,-1.5,1.5,.5), GLINT)
	elif kind == LIP:
		draw_rect(Rect2(-.5,-1.5,width+1,3.5), INK)
		draw_rect(Rect2(0,-1,width,2), STEEL)
		draw_rect(Rect2(0,0,width,.5), GLINT)
		for x in [0.5,width-3.0]:
			draw_rect(Rect2(x,-1.5,2.5,3.5), INK)
			draw_rect(Rect2(x+.5,-1,1.5,2.5), AMBER)
	elif kind == ROUGH:
		draw_rect(Rect2(0,-2,width,3), INK)
		draw_rect(Rect2(.5,-1.5,width-1,2), STEEL)
		for x in range(1, int(width)-2, 2):
			draw_rect(Rect2(x,-.5,1,2), INK)
			draw_rect(Rect2(x,0,1,1), AMBER)
			draw_rect(Rect2(x,-1,.5,.5), GLINT)
	elif kind == EDGE:
		draw_rect(Rect2(0,-2.5,width,4), INK)
		draw_rect(Rect2(.5,-2,width-1,2.5), STEEL)
		draw_rect(Rect2(.5,0,width-1,.5), GLINT)
		for x in range(2, int(width)-1, 3):
			draw_line(Vector2(x,-1.8),Vector2(x-1,-.2), INK, 1)
		draw_rect(Rect2(0,.5,width,.5), AMBER)
		if fixture_id == "prototype":
			var x := -2.0 * strip.position.x
			draw_rect(Rect2(x-6,-1,5,2), RUBBER)
			draw_rect(Rect2(x-2,-5,2,5), RUBBER)
			draw_rect(Rect2(x-5,0,3,.5), TREAD)
			draw_rect(Rect2(x-1.5,-4,.5,4), TREAD)

func _draw_mat(width: float, depth: float) -> void:
	draw_rect(Rect2(0,-.5,width,depth+.5), INK)
	draw_rect(Rect2(.5,0,width-1,depth-.5), TREAD)
	draw_rect(Rect2(1,.5,width-2,depth-1.5), RUBBER)
	for x in range(3, int(width)-2, 4):
		for y in range(2, int(depth)-3, 4):
			draw_line(Vector2(x,y), Vector2(x-1,y+1.5), INK, 1)
			draw_line(Vector2(x+.5,y), Vector2(x-.5,y+1.5), TREAD, .5)
	for x in [1.5, width-3]:
		draw_rect(Rect2(x,depth-3,1.5,1.5), STEEL)
		draw_rect(Rect2(x,depth-3,1.5,.5), GLINT)
	draw_rect(Rect2(4,depth-1,width-8,.5), RIM)

func _draw_water(width: float) -> void:
	for row in water_rows:
		draw_rect(row, Color("30597599"))
		draw_rect(row.grow_individual(-.7,0,-.7,0), Color("5ca4ba77"))
	for i in [2,4,6,7]:
		var row := water_rows[i]
		draw_rect(Rect2(row.position.x+.7,row.end.y-.5,2,.5), RIM)
		draw_rect(Rect2(row.end.x-3,row.position.y,2.5,.5), GLINT)
	var x := width * .45
	draw_rect(Rect2(x-2,-1,4,3), INK)
	draw_rect(Rect2(x-1.5,-1,3,2), STEEL)
	draw_rect(Rect2(x-.5,1,1,4), RIM)
	draw_rect(Rect2(x,5,.5,2), GLINT)
	for i in [2,5]:
		draw_rect(Rect2(x-i,7-i*.5,2*i,.5), Color("91d3e5"))
		draw_rect(Rect2(x-i,7+i*.5,2*i,.5), Color("b0e9e8"))
		for side in [-1,1]:
			draw_rect(Rect2(x+i*side,6.5,.5,1.5), RIM)
