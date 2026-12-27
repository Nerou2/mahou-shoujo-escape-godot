extends Control

const Slip := preload("res://player/slip_practice.gd")
const Palette := preload("res://factory/struggle_board.gd")
const Instrument := preload("res://factory/qte_instrument.gd")
const LIMB_TRAVEL := 6.0
var guide_travel: float:
	get: return clampf(roundf((size.y-142)*.37),60,94)
var trial: Slip
var keys := PackedStringArray(["A","D"])

func _ready() -> void:
	if Slip.Assist.Mode.allows_tools(): add_to_group(Slip.Assist.BOARD_GROUP)

var rail_y: float:
	get: return roundf((size.y-80)*.5)

func key_origin(side: int) -> Vector2:
	return Instrument.key_origin(size.x, size.y - 55, side)

func _draw() -> void:
	if not trial:
		return
	Instrument.face(self,rail_y,2*minf(rail_y-4,guide_travel+32))
	var mid := size.x * 0.5
	var finished := trial.finished()
	var cue := trial.lead
	var aiming := trial.phase in [Slip.Phase.READY, Slip.Phase.PUSH, Slip.Phase.RECOIL] and not trial.reset_required and not finished
	var tint := Palette.MINT
	var tightening := trial.last_grade == Slip.Grade.TIGHTEN
	var binding := trial.binding
	for side in 2:
		var sign_ := -1.0 if side == 0 else 1.0
		var x := mid + sign_*20.0
		var displacement := trial.pose if side==0 else -trial.pose
		var y := rail_y-displacement*LIMB_TRAVEL
		var marker_y := rail_y-displacement*guide_travel
		var marker := key_origin(side).x
		for i in range(-5,6):
			var tick_y := rail_y+i*guide_travel*.2
			draw_line(Vector2(marker+sign_*8,tick_y),Vector2(marker+sign_*(15 if i%5==0 else 11),tick_y),Color("#8592b0"),1)
		_draw_limb(x,y,side)
		draw_dashed_line(Vector2(x+sign_*20,y),Vector2(marker,marker_y),Color("#8592b0"),1,3)
		_draw_guide(marker,rail_y,marker_y,side==cue and aiming,tint)
		if side == cue and trial.phase in [Slip.Phase.LIFT, Slip.Phase.RECOIL, Slip.Phase.RESET]:
			var rest_y := rail_y + sign_ * trial.return_to * guide_travel
			draw_dashed_line(Vector2(marker,marker_y),Vector2(marker,rest_y),Palette.METAL,1,2)
			draw_line(Vector2(marker-6,rest_y),Vector2(marker+6,rest_y),Palette.METAL,2)
		if aiming and side == cue:
			var zone := trial.green_zone()
			var direction := signf(displacement - clampf(displacement, zone.x, zone.y))
			if direction != 0.0:
				var tip := Vector2(marker+sign_*23,marker_y+direction*5)
				draw_polyline(PackedVector2Array([tip+Vector2(-4,-direction*5),tip,tip+Vector2(4,-direction*5)]),tint,2,true)
		var release: bool = trial.held[side] and (trial.phase == Slip.Phase.LIFT or trial.reset_required)
		Instrument.keycap(self,key_origin(side),keys[side],aiming and side == cue,trial.held[side],release)
	var ratio := trial.displayed_durability / binding.initial_for(Slip.Binding.Method.SLIP)
	var slide := clampf(1.0 - ratio / Slip.Binding.FITTED_RATIO, -1.0, 1.0)
	var belt_y := rail_y + 46.0 * slide
	_draw_belt(mid,belt_y,trial.pose * LIMB_TRAVEL / 6.0,Palette.CORAL if tightening else tint)
	if trial.feedback > 0.0:
		if trial.last_grade == Slip.Grade.GRAZE:
			var ink := Palette.AMBER
			ink.a = trial.feedback
			draw_line(Vector2(mid-54,belt_y),Vector2(mid-47,belt_y),ink,2)
			draw_line(Vector2(mid+47,belt_y),Vector2(mid+54,belt_y),ink,2)
			return
		if trial.last_grade == Slip.Grade.CLEAN:
			Instrument.pulse(self,Vector2(mid,belt_y),trial.feedback)
		var drift := -1.0 if tightening else 1.0
		var ink := Palette.MINT if drift > 0.0 else Palette.CORAL
		ink.a = absf(trial.feedback)
		for side in [-1.0, 1.0]:
			var tip := Vector2(mid+side*49.0,belt_y+drift*(6.0-3.0*ink.a))
			draw_polyline(PackedVector2Array([tip+Vector2(-3,-drift*3),tip,tip+Vector2(3,-drift*3)]),ink,1.7,true)

func _draw_limb(x: float, y: float, side: int) -> void:
	var fill := Color("#627b82") if side==0 else Color("#798797")
	for layer in 2:
		var radius := 20.0-layer*2.0
		var color := Palette.LINE.darkened(0.45) if layer==0 else fill
		draw_rect(Rect2(x-radius,y-44,2*radius,88),color)
		draw_circle(Vector2(x,y-44),radius,color,true,-1,true)
		draw_circle(Vector2(x,y+44),radius,color,true,-1,true)
	for j in range(-4,5):
		var stitch_y := y + j*11.0
		draw_line(Vector2(x-12,stitch_y+2),Vector2(x+12,stitch_y-2),fill.lightened(.15),1.4,true)
	draw_line(Vector2(x-12,y-42),Vector2(x-12,y+42),fill.lightened(.32),1.4,true)
	draw_line(Vector2(x-15,y),Vector2(x+15,y),Palette.METAL,2,true)

func _draw_belt(mid: float, y: float, tilt: float, tint: Color) -> void:
	var left := Vector2(mid-43,y-tilt)
	var right := Vector2(mid+43,y+tilt)
	draw_line(left,right,Color("#47372f"),15,true)
	draw_line(left,right,Color("#af8362").lerp(Color("#d8b78a"),maxf(0.0,trial.feedback)),10,true)
	for j in range(1,14):
		var p:=left.lerp(right,j/15.0)
		draw_line(p+Vector2(0,3),p+Vector2(3,3),Color("#654c42"),1)
	draw_set_transform(Vector2(mid,y),(right-left).angle())
	draw_rect(Rect2(-7,-6,14,12),Palette.BG)
	draw_rect(Rect2(-7,-6,14,12),Palette.METAL.lerp(tint,absf(trial.feedback)),false,2)
	draw_line(Vector2(-3,0),Vector2(5,0),Palette.METAL,1.5)
	draw_set_transform(Vector2.ZERO)

func _draw_guide(x: float, y: float, marker_y: float, active: bool, tint: Color) -> void:
	draw_line(Vector2(x,y-guide_travel-5),Vector2(x,y+guide_travel+5),Color("#8592b0"),3)
	draw_line(Vector2(x-7,y),Vector2(x+7,y),Palette.DIM,1)
	var marker_color := Palette.DIM
	if active:
		var margin := trial.safe_zone()
		var padding := Rect2(x-10,y-margin.y*guide_travel,20,(margin.y-margin.x)*guide_travel)
		draw_line(Vector2(x,y),Vector2(x,y-guide_travel),Palette.CORAL.darkened(0.3),4)
		draw_rect(padding,Palette.AMBER)
		var zone := trial.green_zone()
		var band := Rect2(x-13,y-zone.y*guide_travel,26,(zone.y-zone.x)*guide_travel)
		var aligned := marker_y >= band.position.y and marker_y <= band.end.y
		draw_rect(band.grow(5),Color(tint,.16 if aligned else .06))
		draw_rect(band,Color("#328377") if aligned else Color("#215452"))
		draw_rect(band,Instrument.Active,false,1.5)
		marker_color = Instrument.Active if aligned else Palette.AMBER
	draw_circle(Vector2(x,marker_y),7,Palette.BG,true,-1,true)
	draw_arc(Vector2(x,marker_y),6,0,TAU,24,marker_color,2,true)
	draw_circle(Vector2(x,marker_y),2,marker_color,true,-1,true)
	if active and trial.dwell > 0.0 and trial.hold_seconds > 0.0:
		var fraction := clampf(trial.dwell / trial.hold_seconds, 0.0, 1.0)
		var ring := Vector2(x + (-27 if x < size.x*0.5 else 27),marker_y)
		draw_arc(ring,9,-PI/2,TAU-PI/2,32,Palette.LINE,2.5,true)
		draw_arc(ring,9,-PI/2,TAU*fraction-PI/2,32,Palette.MINT,2.5,true)
