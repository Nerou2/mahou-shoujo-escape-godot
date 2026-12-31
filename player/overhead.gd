extends RefCounted

# Plan-view layers face south. The marker supplies the world heading and step.
const PALETTE := {
	"#":"271c44", "1":"432e70", "2":"614291", "3":"8562bb",
	"4":"aa89d9", "5":"c59aea", "6":"d6b2ff", "7":"f0d8ff",
	"w":"fffbfa",
	"k":"17162b", "v":"383055", "l":"635384", "m":"b6a0eb",
	"o":"a04e32", "y":"ffb735", "g":"ffea7f",
	"r":"802044", "s":"b72240", "p":"ef384b", "a":"ff8872", "b":"c5bfec"
}
const CROWN := """
........222222222........
......2233445555432......
....22345566666555432....
...2345566666666655432...
..234566665555566655432..
..345665554444455665542..
.#456655443333445566543#.
.#566554334455344556654#.
#45665434566654344566543#
#55654345666543344556654#
#56543456655445555455654#
#56544566554556666545554#
#66545665555666655654565#
#67656655666655666565565#
#76677667766556667667665#
#67w7777w766567777767764#
.#677675665665567776654#.
.#455655565566556566543#.
..#3455646555655465543#..
..#2345435654654554323#..
...#23432355465434332#...
....#232#2345432#323#....
.....##..#23432#..##.....
..........##32#..........
............##..........."""
const CURL := """
...3333...
..355563..
.35...363.
.3.....35.
......354.
....3354..
...354....
...34....."""
const HAIR := """
........#........
........##.......
.....#..#4#......
....#4#..#54#....
....#54###454#...
...#3454344554#..
..#354554456654#.
..#455654455654#.
.#45566554566543#
.#56655454556433#
#465543544554323#
#455434544543323#
#354324434432223#
#343223334322123#
#33221223321112#.
.#3211112211112#.
..#21111111112#..
...###########..."""
const WISP := """
....#......
...#4#.....
...#54#....
..#4454#...
..#45554#..
.#455654#..
.#4566543#.
#35565443#.
#45665343#.
#45554343#.
#35543443#.
.#343233#..
..######..."""
const STAR := """
....o....
...ogo...
ooogwgooo
.oygwgyo.
..oyggo..
..oggyo..
.ogyoyyo.
.oo...oo."""
const HAT := """
.......#######.......
.....##rrrrrrr##.....
...##rsspppppssr##...
..#wrspaaaaapppssr#..
.#wwspaaapppppppssw#.
.#wpappppppppspssrw#.
#wwpppppppsssppssswb#
#wwpsppppsrssppssrwb#
#wwpsspppsssspsssrwb#
#wwrsspppssspsssrrwb#
#bwwrssppppsssssrwwb#
.#wwbrssppppssrrwww#.
.#bwwwrrsssssrbwwwb#.
..#bwwwwrrrrwwwwbb#..
...#bwwwwwwwwwwwb#...
....##bbwwbwwwbb#....
......##bbbbbb##.....
........######......."""
const FOLD := """
.........rrr..
.......rrpsr..
.....rrpapsr..
...rrpaappsr..
..rpaaapppsr..
.rpaappppssr..
rpppppppssr...
pppppppssrr...
ppppssssrr....
pppsssrr......
pssrrr........
.rr..........."""
const POM := """
..##.##..
.#wwwww#.
#wwwwwww#
#wwwwwwb#
.wwwwwbb#
#bwwwbbb#
.#bbbbb#.
..##b##..
....#...."""
const BOOT := """
.kkk.
kvvvk
kvllk
kllvk
kvvvk
kmymk
kvvlk
kvllk
kvvvk
.kkk."""
const SLEEVE := """
..kkk.
.kvlvk
kvlvvk
kvlvvk
kvvvvk
kvvvk.
kmlmk.
kyyyk.
kvvlk.
kvlvk.
.kkk.."""
const DRESS := """
...###########...
..#w76777776w7#..
.#w75667676657w#.
#576546656645675#
#654355444553456#
.##7ww77777ww7##.
...###########..."""
const PEARL := {"k":"49366d","v":"c6b9e7","l":"fffafa","m":"9373ce"}
const ICE := {"2":"514984","3":"736fba","4":"98b4eb","5":"cde3ff"}

# These tiny layers are shared by both scenes. Only their transforms animate.
static var crown := paint(CROWN)
static var curl := paint(CURL)
static var star := paint(STAR)
static var cap := paint(HAT)
static var fold := paint(FOLD)
static var pom := paint(POM)
static var dress := paint(DRESS)
static var hair := [paint(HAIR),paint(HAIR,ICE)]
static var tips := [paint(WISP),paint(WISP,ICE)]
static var boots := [paint(BOOT),paint(BOOT,PEARL)]
static var sleeves := [paint(SLEEVE),paint(SLEEVE,PEARL)]

static func paint(pattern: String, palette := {}) -> Texture2D:
	var inks := PALETTE.merged(palette,true)
	var lines := pattern.replace("\r","").split("\n",false)
	var pixels := Image.create_empty(lines[0].length(), lines.size(), false, Image.FORMAT_RGBA8)
	for y in lines.size():
		for x in lines[y].length():
			var mark := lines[y][x]
			if mark != ".": pixels.set_pixel(x,y,Color(inks[mark]))
	return ImageTexture.create_from_image(pixels)

var clock := 0.0
var trail := 0.0
var follow := 0.0
var initialized := false
var wave := 0.0
var walk_phase := 0.0
var landing_left := 0.0

func tick(delta: float, heading: float, stride: float, landing: float) -> bool:
	walk_phase = stride
	landing_left = landing
	var previous := clock
	clock = fmod(clock+delta,8.0)
	if not initialized:
		initialized = true
		trail = heading
		follow = heading
	var old := trail
	trail = lerp_angle(trail,heading,1.0-exp(-delta*11.0))
	follow = lerp_angle(follow,heading,1.0-exp(-delta*19.0))
	if absf(angle_difference(trail,heading)) < .01:
		trail = heading
		follow = heading
	if old == trail and int(previous*16)==int(clock*16): return false
	wave = sin(TAU*clock/2.66)
	return true

func draw(canvas: Node2D, base: Transform2D, heading: float, stride: int, row: int, hide_legs: bool, jumping: bool, pr4: bool, pearl: bool, miracle: bool, hat: bool) -> void:
	var swing := 0 if jumping or not stride else (1 if stride==3 else -1)
	var fabric := int(miracle or pearl)
	var tint := int(pr4 or miracle)
	var body := base*Transform2D(heading+PI,Vector2.ZERO)
	canvas.draw_set_transform_matrix(body)
	for side: int in [-1,1]:
		var step := 0 if row & 2 else swing*side
		if not hide_legs:
			var foot := 3 if row & 2 else 4
			canvas.draw_texture(boots[fabric],Vector2(foot*side-2,6+step*3-2*int(jumping)))
		if not (row & 1):
			var hand := Vector2((12+int(jumping))*side,-3-step*3-3*int(jumping)+wave*.65)
			canvas.draw_texture_rect(sleeves[fabric],Rect2(hand-Vector2(3,0),Vector2(-6*side,11)),false)
	if miracle: canvas.draw_texture(dress,Vector2(-8,7))
	var sway := .09*wave+.09*swing
	var lag := clampf(angle_difference(heading,trail),-.95,.95)
	var flow := body*Transform2D(lag+sway,Vector2.ZERO)
	canvas.draw_set_transform_matrix(flow)
	canvas.draw_texture(hair[tint],Vector2(-8,-21-int(jumping)))
	for side: float in [-1.0,1.0]:
		canvas.draw_set_transform_matrix(flow*Transform2D(.4*side+.07*sin(clock*4+side),Vector2(side*5,-3)))
		canvas.draw_texture_rect(tips[tint],Rect2(-5,-13,11*side,13),false)
	# Turn the fringe ahead of the feet and tilt it very slightly while idle.
	var nod := .75*wave-.65*absf(swing)
	var lean := clampf(angle_difference(follow,heading),-.23,.23)
	var head := body*Transform2D(lean+.058*wave,Vector2(0,nod))
	canvas.draw_set_transform_matrix(head)
	canvas.draw_texture(crown,Vector2(-12,-12))
	if hat: _draw_cap(canvas,head,lag,jumping)
	else:
		canvas.draw_set_transform_matrix(head*Transform2D(.15*wave,Vector2(0,-2)))
		canvas.draw_texture(curl,Vector2(-3,-6))
	canvas.draw_set_transform_matrix(head)
	canvas.draw_texture(star,Vector2(-14,1))

func _draw_cap(canvas: Node2D, head: Transform2D, lag: float, jumping: bool) -> void:
	canvas.draw_texture(cap,Vector2(-10,-10))
	# The brim stays on the head. Only the folded tip follows the turn.
	var step := sin(PI*walk_phase)
	var rebound := sin(TAU*(1.0-landing_left))*landing_left if not jumping else 0.0
	var tilt := .52*lag + .14*step + .04*wave + (.25 if jumping else -.32*rebound)
	var tip := head*Transform2D(tilt,Vector2(0,-2))
	canvas.draw_set_transform_matrix(tip)
	canvas.draw_texture(fold,Vector2(-1,-10))
	var end := tip*Vector2(10,-9+absf(step)-rebound)
	canvas.draw_set_transform_matrix(Transform2D(head.x,head.y,end))
	canvas.draw_texture(pom,Vector2(-4,-4))
