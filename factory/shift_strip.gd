extends Control

const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const FontBody := preload("res://factory/art/fonts/body.otf")
const Tones := [Color("#87e3cb"), Color("#ffdb8e"), Color("#ffa576"), Color("#ff829a")]
var text := ""
var _alert := ""
var _value := ""
var _visit := ""
var _visit_title := ""
var _progress := ""
var _debug := false
var _urgent := false
var _suspended := false
var _hand := Vector2.UP
var _stage := 0
var _fraction := 0.0
var _pulse := 0.0
var _opening: Tween

func pulse_open() -> void:
	if _opening: _opening.kill()
	_opening = create_tween()
	_opening.tween_method(func(t: float):
		_pulse = t
		queue_redraw(),1.0,0.0,.68).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _init() -> void:
	mouse_filter = MOUSE_FILTER_PASS
	focus_mode = FOCUS_ALL
	for event in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		event.connect(queue_redraw)
	custom_minimum_size = Vector2(364, 52)

func display(encounter, debug: bool, found: int, total: int) -> void:
	var alert = encounter.alert
	_stage = alert.tier
	_debug = debug
	_alert = "警戒" if debug else alert.NAMES[_stage]
	_value = str(alert.value)
	var seconds: int = encounter.inspection_seconds
	_hand = Vector2.UP.rotated(-TAU * (seconds % 60) / 60.0) if seconds > 0 else Vector2.UP
	_urgent = not debug and seconds <= 30
	_visit_title = "模式" if debug else ("巡逻" if seconds > 0 else "状态")
	_suspended = seconds != encounter.HUNT_ACTIVE and encounter.security.active(encounter.Security.Command.INSPECTION)
	if encounter.field.unit:
		_visit_title = "状态"
		_visit = encounter.assignment_label(encounter.field.unit)
		_urgent = false
	elif encounter.field.fighting:
		_visit_title = "状态"
		_visit = "战斗中"
	elif seconds == encounter.HUNT_ACTIVE:
		_visit = "警戒中"
	elif _suspended:
		_visit_title = "巡逻暂停"
		_hand = Vector2.UP.rotated(-TAU * (ceili(encounter.security.remaining) % 60) / 60.0)
		_visit = "%02d:%02d" % [floori(ceili(encounter.security.remaining)/60.0),ceili(encounter.security.remaining)%60]
		_urgent = false
	elif debug:
		_visit = "调试模式"
	elif seconds == encounter.FITTING_ACTIVE:
		_visit = "收押中"
	elif seconds == encounter.INSPECTION_ACTIVE:
		_visit = encounter.assignment_label()
	elif seconds > 0:
		_visit = "%02d:%02d" % [floori(seconds/60.0),seconds%60]
	else:
		_visit = "等待巡逻"
	_fraction = float(found)/maxi(total,1)
	_progress = "%d / %d" % [found,total]
	_refresh_text()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready(): _refresh_text()

func _refresh_text() -> void:
	text = tr("%s  %s · %s  %s · 已开箱  %s") % [tr(_alert), _value, tr(_visit_title), tr(_visit), _progress]
	accessibility_name = text
	queue_redraw()

func _draw() -> void:
	var column := size.x / 3.0
	var middle := floorf(size.y * .5)
	var expanded := has_focus() or get_viewport().gui_get_hovered_control() == self
	var tone: Color = Tones[_stage]
	var clock := Color("#ffb47c") if _urgent else Style.Highlight
	for i in 3:
		draw_rect(Rect2(roundf(i * column), middle - 15, 1, 30), Style.Rim)
		var signal_color: Color = [tone,clock,Style.Mint][i]
		var intensity := .24 if i == 1 and _urgent else .08
		Night.wash(self,Rect2(i*column+1,0,column-2,size.y),Color(signal_color,0),Color(signal_color,intensity),true)
		if i==2:
			var rail := Rect2(column*2+6,size.y-4,column-12,3)
			draw_rect(rail,Style.Rim)
			rail.size.x *= _fraction
			draw_rect(rail,Style.Gold if _fraction==1.0 else Style.Mint)
			if _pulse>0:
				draw_rect(Rect2(2*column+1,0,column-2,size.y),Color(Style.Mint,.2*_pulse))
				Style.spark(self,rail.end-Vector2(0,3),6*_pulse,Style.Paper)
		var show_label := expanded or (i == 1 and _suspended)
		var value: String = [_value, tr(_visit), _progress][i]
		var title := tr([_alert, _visit_title, "已开箱"][i]) if show_label else ""
		var points := 20
		while points > 13 and FontBody.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > column - 44:
			points -= 1
		var span := FontBody.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		if show_label: span = maxf(span,FontBody.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x)
		var offset := minf((span+10.0)*.5, column*.5-16.0)
		var origin := Vector2(roundf((i + .5) * column - offset), middle)
		draw_set_transform(origin)
		match i:
			0:
				for bar in 4:
					var h := 7 + bar * 5
					draw_rect(Rect2(-11 + bar * 6, 11 - h, 4, h), tone if bar <= _stage else Style.Rim)
			1:
				if _debug:
					Style.draw_key(self, Vector2(-7, 4), 6, -.56, clock)
				else:
					var center := Vector2(0, 2)
					draw_circle(center, 10, clock, false, 1.8, true)
					draw_rect(Rect2(-4, -13, 8, 2), clock)
					draw_line(Vector2(7, -6), Vector2(10, -9), clock, 2, true)
					draw_line(center - _hand*2, center + _hand*7,clock,2,true)
					draw_circle(center,1.9,clock,true,-1,true)
			2:
				draw_rect(Rect2(-11, -8, 22, 17), Style.Mint, false, 2)
				if _pulse>0:
					draw_line(Vector2(-11,-4),Vector2(11,-4-8*_pulse),Style.Paper,2,true)
				else:
					draw_rect(Rect2(-11, -3, 22, 2), Style.Mint)
				draw_rect(Rect2(-3, -4, 6, 6), Style.Mint)
				draw_rect(Rect2(-7, 5, 14, 1), Style.Mint.darkened(.45))
		if show_label:
			draw_string(FontBody, Vector2(22, -4), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Style.Quiet)
		var tint := tone if i == 0 else (clock if i == 1 and _urgent else Style.Print)
		if i==2: tint = tint.lerp(Style.Mint,_pulse)
		draw_string(FontBody, Vector2(22, 18 if show_label else roundf(points*.35)), value, HORIZONTAL_ALIGNMENT_LEFT, -1, points, tint)
		draw_set_transform(Vector2.ZERO)
