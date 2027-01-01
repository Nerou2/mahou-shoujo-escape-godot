extends Node2D

const Marker := preload("res://player/marker.gd")
const Style := preload("res://factory/interface_finish.gd")
const FontBody := preload("res://factory/art/fonts/body.otf")
const OUT := ["正在出门", "正在前往地下工厂", "正在想办法输给杂兵", "正在被绑得严严实实"]
const RESCUE := ["正在作为肉货被严密紧缚放置高潮", "正在被严密打包", "正在被装箱", "正在运输", "正在被路过的前辈顺手解救", "被送回了家"]
const RETURN := ["正在逃出地下工厂", "正在偷摸找地方解开身上的拘束具", "正在整理仪容仪表", "正在坐公交车回家"]
const TELEPORT := ["正在传送"]
const GOLD := Color("ffe1a5")
var lines: Array
var progress := 0.0

func play(captions: Array) -> void:
	lines = captions
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tween := create_tween()
	tween.tween_method(_advance,0.0,1.0,maxf(3.0,lines.size()*1.55))
	tween.tween_interval(0.28)
	await tween.finished

func _advance(value: float) -> void:
	progress = value
	queue_redraw()

func _draw() -> void:
	var size := get_viewport_rect().size
	var t := progress * lines.size()
	var phase := mini(int(t),lines.size()-1)
	var width := minf(640,size.x * 0.62)
	var left := (size-Vector2(width,-28))*0.5
	var at := left + Vector2.RIGHT*width*progress
	for i in 32:
		var spark := Vector2(sin(i*1.773)*width*.68,cos(i*3.35)*148-27)
		if absf(spark.y) < 110 and absf(spark.x) < width*.54: continue
		Style.spark(self,left+Vector2.RIGHT*width*.5+spark,2.5+sin(i+t*5)*1.7,Color("cfbaffb0"))
	draw_line(left,left+Vector2.RIGHT*width,Color("64547c"),6)
	draw_line(left,at,Color("f9cb8c"),5)
	for i in lines.size()+1:
		var p := left + Vector2.RIGHT*width*i/lines.size()
		draw_circle(p,9,Color("291f44"))
		Style.spark(self,p,11,GOLD if i<=t else Color("9984b7"))
	draw_circle(at,14,Color("ffdc8030"))
	Style.spark(self,at,12,Color.WHITE)
	var caption := tr(lines[phase])
	draw_string(FontBody,left+Vector2(-80,66),caption,HORIZONTAL_ALIGNMENT_CENTER,width+160,preload("res://factory/key_bindings.gd").fit_key(FontBody,caption,width+160,30),GOLD)
	for j in 3:
		draw_circle(left+Vector2(width*.5+(j-1)*17,95),3.0,Color(GOLD,0.5+0.45*sin(t*8-j)))
	var step := t*3.0
	var frame: int = [0,3,0,6][int(step*4)%4] if progress < 1.0 else 0
	var feet := at + Vector2(0,-15)
	draw_set_transform(feet,0,Vector2(1,.18))
	draw_circle(Vector2.ZERO,34,Color("0e0c2666"))
	Marker.draw_actor(self,Marker.Actor.Posture.STANDING,PI/2 if progress < 1.0 else PI,
			feet-Vector2(0,61+5*absf(sin(step*TAU))),3.0,frame)
