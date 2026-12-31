extends RefCounted

const Style := preload("res://factory/interface_finish.gd")
const Gold := Color("#ffdf99")

# Fit the entire illustration, including its original background.
static func paint(c: CanvasItem, tex: Texture2D, bounds: Rect2) -> void:
	var ratio := bounds.size / tex.get_size()
	var size := tex.get_size() * minf(ratio.x,ratio.y)
	var area := Rect2(bounds.get_center()-size*.5,size)
	var rim := area.grow(6)
	c.draw_rect(rim.grow(3),Color("#171833"))
	c.draw_rect(rim,Gold,false,1.3,true)
	c.draw_texture_rect(tex,area,false)
	c.draw_rect(area.grow(1),Color("#bc995e"),false,2)
	var length := minf(38,size.x*.16)
	for x in [-1,1]:
		for y in [-1,1]:
			var corner := rim.get_center()+rim.size*Vector2(x,y)*.5
			c.draw_polyline(PackedVector2Array([corner-Vector2(x*length,0),corner,corner-Vector2(0,y*length)]),Gold,3,true)
			Style.spark(c,corner,minf(12,length*.42),Gold)
