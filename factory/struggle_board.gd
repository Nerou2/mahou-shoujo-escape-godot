extends Control

const Style := preload("res://factory/interface_finish.gd")
const Keys := preload("res://factory/key_bindings.gd")
const Round := preload("res://player/balance_struggle.gd")
const BG := Color("#121d2a")
const LINE := Color("#344555")
const DIM := Color("#8496a4")
const METAL := Color("#d3dde0")
const MINT := Color("#79d9c5")
const AMBER := Color("#ebbd80")
const CORAL := Color("#fa9279")
var track_y: float:
	get: return roundf((size.y - 40)*.5)

const Instrument := preload("res://factory/qte_instrument.gd")
var flash := 0.0
var flash_positions := PackedVector2Array()
var round_state: Round
var keys := PackedStringArray(["A", "D"])

func _ready() -> void:
	if Round.Assist.Mode.allows_tools(): add_to_group(Round.Assist.BOARD_GROUP)

func set_controls(touch: bool, pad := false, mouse := false) -> void:
	if touch:
		keys = PackedStringArray(["向左","向右"])
		accessibility_description = "按住亮起的一侧，或向那一侧拖动。两侧都亮时，用双指同时按住。"
	elif pad:
		keys = PackedStringArray(["LT","RT"])
		accessibility_description = "LT / RT 分别控制左右两侧。"
	else:
		var bindings := [Keys.label(&"move_west"),Keys.label(&"move_east")]
		keys = PackedStringArray(["左键","右键"] if mouse else bindings)
		accessibility_description = "%s / %s 或鼠标左右键分别控制左右两侧。" % bindings
	queue_redraw()

func key_origin(side: int) -> Vector2:
	return Instrument.key_origin(size.x, size.y - 55, side)

func _draw() -> void:
	if not round_state:
		return
	Instrument.face(self,track_y,minf(196,size.y - 136))
	_draw_progress()
	var mid := size.x * 0.5
	var pitch := (mid - 20.0) / Round.RAIL_LENGTH
	var rail := Rect2(20,track_y-26,size.x-40,52)
	draw_rect(rail,Color("#202e49"))
	for i in [-1,1]:
		var stem := Vector2(mid,track_y+i*40)
		Style.spark(self,stem,5,Color(Instrument.Inlay,.8))
	for i in range(41):
		var at := rail.position.x+rail.size.x*i/40
		draw_line(Vector2(at,rail.end.y),Vector2(at,rail.end.y-(9 if i%5==0 else 4)),Color("#8592b0"),1)
	for y in [rail.position.y, rail.end.y]:
		draw_line(Vector2(rail.position.x,y),Vector2(rail.end.x,y),LINE,1)
	draw_dashed_line(Vector2(mid,track_y-40),Vector2(mid,track_y+40),DIM,1,3)
	for side in 2:
		if round_state.zones[side].y > 0.0:
			_draw_zone(side, mid, pitch)
	var sliders := round_state.slider_positions()
	var lx := mid - pitch * sliders.x
	var rx := mid + pitch * sliders.y
	_draw_strap(lx, rx)
	for side in 2:
		var x := lx if side == 0 else rx
		var ink := METAL
		if round_state.on_target(side):
			ink = MINT
		elif round_state.held[side] and round_state.phase != Round.Phase.FINISHED:
			ink = AMBER
		Instrument.shuttle(self,x,track_y,ink)
		var playing := round_state.phase != Round.Phase.FINISHED
		Instrument.keycap(self, key_origin(side), keys[side], playing and round_state.zones[side].y > 0.0, playing and round_state.held[side])
	if flash > 0:
		for pos in flash_positions:
			Instrument.pulse(self,pos,flash)

func _draw_progress() -> void:
	var font := get_theme_default_font()
	var percent := preload("res://factory/restraint_meter.gd").format_amount(round_state.quality() * 100.0) + "%"
	draw_string(font,Vector2(0,25),"本轮进度",HORIZONTAL_ALIGNMENT_LEFT,-1,19,Style.Print)
	draw_string(Style.Display,Vector2(0,27),percent,HORIZONTAL_ALIGNMENT_RIGHT,size.x,26,Instrument.Active)
	var start := 122.0 if round_state.full_round_only and round_state.phase != Round.Phase.FINISHED else 98.0
	var width := size.x-start-94
	var y := 23.0
	var scored := round_state.scored_steps()
	for i in range(round_state.ordinary_zones + 1):
		var left := width * round_state.quality_after(i)
		var right := width * round_state.quality_after(i + 1)
		var segment := Rect2(start+left,y-11,right-left-4,11)
		var current := i == scored and round_state.phase != Round.Phase.FINISHED
		draw_rect(segment,Style.PrintedGreen if i < scored else Color("#364362"))
		if current: draw_rect(segment,Instrument.Active,false,1.5)
		elif flash > 0 and i == scored-1:
			draw_rect(segment,Color(Style.Paper,flash*.72))

func score_pulse(ends: Vector2, scoring_side: int) -> void:
	var mid := size.x*.5
	var pitch := (mid-20)/Round.RAIL_LENGTH
	flash_positions.clear()
	for side in 2:
		if scoring_side < 0 or side == scoring_side:
			flash_positions.append(Vector2(mid+(-1 if side==0 else 1)*pitch*ends[side],track_y))
	flash = 1
	queue_redraw()

func _process(delta: float) -> void:
	if flash > 0:
		flash = maxf(flash-delta*2.8,0)
		queue_redraw()

func _draw_zone(side: int, mid: float, pitch: float) -> void:
	var zone := round_state.target_zone(side)
	var direction := -1.0 if side == 0 else 1.0
	var inner := mid + direction * pitch * zone.x
	var outer := mid + direction * pitch * zone.y
	var band := Rect2(minf(inner,outer),track_y-26,absf(outer-inner),52)
	var aligned := round_state.on_target(side)
	var tint := Color("#c4ffe6") if aligned else Instrument.Active
	draw_rect(band.grow(5),Color(tint,.12 if aligned else .055))
	draw_rect(band,Color("#328377") if aligned else Color("#215452"))
	var stripe_x := band.position.x+3
	while stripe_x+4 < band.end.x:
		draw_line(Vector2(stripe_x,band.end.y-3),Vector2(stripe_x+4,band.end.y-10),Color(tint,.6),1,true)
		stripe_x += 8
	draw_rect(Rect2(band.position,Vector2(band.size.x,3)),tint)
	for x in [inner,outer]:
		draw_line(Vector2(x,track_y-30),Vector2(x,track_y+26),tint,1.6)
	var mark := Vector2(band.get_center().x,track_y-34)
	draw_colored_polygon(PackedVector2Array([mark,mark+Vector2(-6,-7),mark+Vector2(6,-7)]),tint)
	if round_state.hold_seconds <= 0.0: return
	var progress := clampf(round_state.dwell / round_state.hold_seconds, 0.0, 1.0)
	var fill_end := lerpf(inner, outer, progress)
	draw_rect(Rect2(band.position.x,track_y+32,band.size.x,6),LINE)
	draw_rect(Rect2(minf(inner,fill_end),track_y+32,absf(fill_end-inner),6),Style.PrintedGreen)

func _draw_strap(lx: float, rx: float) -> void:
	var pull := round_state.pull_fraction
	var taut := smoothstep(0.0, 1.0, maxf(pull.x, pull.y))
	var bow := minf(19.0, (rx - lx) * 0.11) * (1.0 - taut)
	var skew := 0.8 * (pull.x - pull.y)
	var strap := PackedVector2Array()
	for i in 41:
		var t := i / 40.0
		var sag := bow * 4.0 * t * (1.0-t) * (1.0 + skew * (2.0*t-1.0))
		strap.append(Vector2(lerpf(lx,rx,t), track_y + sag))
	draw_polyline(strap,Color("#443632"),lerpf(13,10,taut),true)
	draw_polyline(strap,Color("#ab8467"),lerpf(8,6,taut),true)
	draw_polyline(strap,Color("#d3ac83").lerp(Color("#efd2a2"),taut),1.5,true)
	for i in range(2,39,2):
		draw_line(strap[i]+Vector2(0,2),strap[i].lerp(strap[i+1],0.6)+Vector2(0,2),Color("#71523f"),1)
	draw_set_transform(strap[20],(strap[21]-strap[19]).angle())
	draw_circle(Vector2.ZERO, 11, BG, true, -1, true)
	Instrument.dial(self,Vector2.ZERO,9.5,taut,MINT.lerp(AMBER,taut))
	draw_set_transform(Vector2.ZERO)
