extends Node2D

# Shared paint primitives. Coordinates use the two-unit drafting grid.
const INK := "432e49"
const EDGE := "895463"
const IVORY := "fff5dd"
const GOLD := "ffce75"
const SHADOW := "48224248"
const PALETTE := ["df788f","5e9ba2","f5b861","967bc2","6c84af","b85577","a6be91"]
var random := RandomNumberGenerator.new()

func r(x,y,w,h,c):
	draw_rect(Rect2(x,y,w,h),Color(c))

func box(x,y,w,h,c):
	var k = min(2,floor(min(w,h)*0.25))
	r(x+k,y,w-k*2,h,c)
	if k:
		r(x,y+k,k,h-k*2,c)
		r(x+w-k,y+k,k,h-k*2,c)
	if k==2:
		for xx in [x+1,x+w-2]:
			r(xx,y+1,1,1,c)
			r(xx,y+h-2,1,1,c)

func dot(x,y,d,c):
	draw_circle(Vector2(x,y),d,Color(c))

func edge(a,b,c,width=1.0):
	draw_line(Vector2(a[0],a[1]),Vector2(b[0],b[1]),Color(c),width)

func glow(x,y,size,c,power):
	for j in range(10,0,-1):
		var color := Color(c)
		color.a = power * (1.0 - float(j)/12.0)
		dot(x,y,size*j/10.0,color)

func shadow(x,y,w,h):
	for i in [7,5,3,1]:
		box(x+3-i,y+5-i,w+2*i,h+2*i,"41244913")
	box(x+1,y+3,w,h,"48283c57")
	box(x-1,y+1,w+2,h+1,"48283c34")

func wood(x,y,w,h):
	shadow(x,y,w,h)
	box(x,y,w,h,INK)
	box(x+1,y+1,w-2,h-2,"975463")
	box(x+1,y+1,w-2,h-5,"ce8771")
	box(x+2,y+1,w-4,h-6,"f8c599")
	box(x+3,y+2,w-6,h-8,"f9d2a2")
	r(x+3,y+1,w-6,1.5,"fff2ce")
	r(x+3,y+h-5,w-6,1,"f2ac7b")
	r(x+2,y+h-3,w-4,1,"c47962")
	for i in range(4,int(h)-6,3):
		var span = int(w)-13
		var left = (i*23+int(x))%span
		r(x+4+left,y+i,min(span-left+2,9+i%15),0.5,"b4635554")
		r(x+4+left,y+i+0.5,min(span-left,7+i%12),0.5,"fff7ce98")
	for u in [x+2,x+w-4]:
		for v in [y+3,y+h-7]: r(u,v,1.5,1.5,"af6358")

func pillow(x,y,w,h,c,lit):
	var base = Color(lit)
	box(x,y,w,h,INK)
	box(x+1,y+1,w-2,h-2,c)
	box(x+2,y+1,w-4,h-4,base.darkened(.08))
	box(x+3,y+1.5,w-6,h-6,base)
	r(x+5,y+2,w-10,1,"fff4da97")
	r(x+6,y+h-3,w-12,.5,"fff2de65")
	for dir in [-1,1]:
		var u = x+3 if dir==1 else x+w-3
		for v in [y+3,y+h-4]:
			var step = 1 if v==y+3 else -1
			edge([u,v],[u+dir*3,v+step*2],"703d642f")
			edge([u+dir*2,v],[u+dir*4,v+step*1.5],"fff9ed97")

func star(x,y,s,c):
	var points := PackedVector2Array()
	for i in 8:
		points.append(Vector2(x,y)+Vector2.from_angle(i*TAU/8)*(s if i%2==0 else s*.37))
	draw_colored_polygon(points,Color(c))

func book(x,y,w,c,angle):
	draw_set_transform(Vector2(x+w*.5,y+6),angle)
	var u = -floor(w*.5)
	box(u+1,-5,w,13,SHADOW)
	box(u,-6,w,13,INK)
	r(u+1,4,w-2,2,"fae4ba")
	box(u,-6,w,11,c)
	r(u+1,-5,1,9,"ffffff90")
	r(u+3,-5,1,9,"5f335ba0")
	star(0,-1,3,"fff4be")
	r(u+w-4,-6,1,12,"71344f")
	r(u+4,5,2,3,"da506e")
	draw_set_transform(Vector2.ZERO)

func plant(x,y,n=1,variant=0):
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*n)
	dot(2,4,15,SHADOW)
	dot(1,2,12,INK)
	dot(0,0,12,"f6c59f")
	dot(0,0,10,"734250")
	match variant:
		0: succulent(x*.3)
		1: fern()
		2: flowering_pot()
	draw_set_transform(Vector2.ZERO)

func fern():
	for i in 8:
		var d := Vector2.from_angle(i*TAU/8+.33)
		var length := 20-i%3*3
		draw_line(Vector2.ZERO,d*length,Color("335e5b"),2)
		for j in 5:
			var root := d*(2+j*2.8)
			for side in [-1,1]:
				var tip: Vector2 = root+d*4+d.orthogonal()*side*(6-j*.85)
				draw_line(root,tip,Color("274752"),3.7)
				draw_line(root,tip-d*.4,Color("579364" if side==1 else "8cbb72"),2.4)
		draw_line(d*2,d*length,Color("bad88d"),.75)

func flowering_pot():
	for i in 12:
		var direction := Vector2.from_angle(i*TAU/12)
		var pos := direction*(10+i%3)
		dot(pos.x,pos.y,6,"304758")
		dot(pos.x-.5,pos.y-1,5,"54957c" if i%2 else "47827c")
		draw_line(direction*6,pos*1.32,Color("b5dc86"),1)
	for i in 6:
		var pos := Vector2.from_angle(i*2.4)*sqrt(i)*4.8
		dot(pos.x,pos.y+1,5,"723f5a")
		for j in 5:
			var v := pos+Vector2.from_angle(j*TAU/5)*2.9
			dot(v.x,v.y,2.4,"ffabb2" if i%2 else "fff9e6")
		dot(pos.x,pos.y,2.3,"ffc077")

func succulent(turn: float):
	for layer in 2:
		for i in 9:
			var a = i*TAU/9 + layer*.42 + turn
			var start = Vector2.from_angle(a)
			var d = 16 + (i*7%5) - layer*7
			var t = start*d
			var side = start.orthogonal()*(5.0-layer)
			var q = t*.62
			var verts = PackedVector2Array([Vector2.ZERO, t*.26+side*.82,q+side,t,q-side,t*.24-side*.8])
			draw_colored_polygon(verts,Color("273d51"))
			draw_colored_polygon([start, q+side*.82,t*.91,q-side*.82],Color(["397e74","498d72","559262","71b977","87c576"][(i*2)%3+layer*2]))
			draw_colored_polygon([start,q+side*.78,t*.88],Color("c5ee913f"))
			draw_line(start*2,t*.75,Color("d8ed99aa"),1)
	dot(0,0,3,"437664")
	dot(-.5,-1,2,"d0ed8d")

func flowers(x,y):
	dot(x+1,y+2,8,SHADOW)
	dot(x,y,7,"413954")
	dot(x,y,6,"7fbdb9")
	for i in 7:
		var v := Vector2.from_angle(i*2.4)*(6.0 if i else 0.0)
		var p := Vector2(x,y)+v
		draw_line(p,p+v.rotated(.42)*.72,Color("3c765e"),3.5)
		dot(p.x,p.y,3.2,"81465e")
		dot(p.x,p.y-.6,2.8,["ffebc5","ff99a7","ffcb86"][i%3])
		dot(p.x-.6,p.y-1.5,1.3,"fff5de")
		dot(p.x+.5,p.y,1.1,"e68d56")

func lamp(x,y):
	dot(x+1,y+3,11,SHADOW)
	for j in [[10,INK],[9,"cf8156"],[8,"ffe58a"],[6,"fff7d1"]]: dot(x,y,j[0],j[1])
	for i in 12:
		var d = Vector2.from_angle(i*TAU/12)
		draw_line(Vector2(x,y)+d*4,Vector2(x,y)+d*8,Color("e9a06399"),1)
	dot(x,y,4,"fffdec")
	glow(x,y,38,"ffbf5b",.085)
	glow(x,y,14,"fff5bd",.21)

func cup(x,y,c=IVORY):
	dot(x+2,y+2,6,SHADOW)
	box(x+2,y-2,6,5,INK)
	box(x+2,y-1,5,3,c)
	r(x+4,y,2,1,EDGE)
	dot(x,y,5.5,EDGE)
	dot(x,y,5,c)
	dot(x,y-.5,3.8,IVORY)
	dot(x,y-.5,3,"783f41")
	r(x-1.5,y-2,2,1,"ffbf84")

func photo(x,y,index: int):
	r(x+1,y+1,12,14,SHADOW)
	r(x,y,12,14,"fff9e6")
	var scene := index%4
	r(x+1,y+1,10,10,["95bcdc","e3a0b6","7587af","6dabb2"][scene])
	match scene:
		0:
			dot(x+4,y+4,2,"fff3b3")
			draw_colored_polygon([Vector2(x+1,y+9),Vector2(x+7,y+5),Vector2(x+11,y+8),Vector2(x+11,y+11),Vector2(x+1,y+11)],Color("705889"))
		1:
			for u in [x+4,x+8]:
				dot(u,y+5,2.5,"734e78" if u==x+4 else "9a5e47")
				dot(u,y+6,1.7,"ffe8bf")
				box(u-2,y+8,4,3,"985785" if u==x+4 else "ffdf9e")
		2:
			dot(x+7,y+4,2.1,"ffe1a6")
			dot(x+8,y+3,1.7,"7587af")
			for j in 5:
				var h := (j*3)%4+2
				r(x+1+j*2,y+11-h,2,h,"544668")
				r(x+1+j*2,y+12-h,1,.6,GOLD)
		3:
			r(x+1,y+7,10,4,"ffdf99")
			r(x+4,y+4,1,6,"533b57")
			r(x+2,y+3,5,2,"79cf83")
			r(x+7,y+7,3,.5,IVORY)
	r(x+3,y+12,6,.5,"b78072")

func notebook(x,y):
	box(x+1,y+2,25,17,SHADOW)
	box(x,y,25,17,"915567")
	for i in [1,13]:
		r(x+i,y+1,11,15,"fff4d6")
		r(x+i+1,y+3,7,2,"f39b9e" if i==1 else "86c8bf")
		for j in 4: r(x+i+1,y+7+j*2,8-j%3*2,.6,"997895")
	for i in 4: r(x+11,y+3+i*3,3,1,INK)
	edge([x+20,y+18],[x+27,y+5],INK,2)
	edge([x+20,y+17],[x+26,y+6],"ffd68a",1)

func folded_headphones(at: Vector2):
	# Both cups swivel into the headband. One cushion is facing up.
	draw_set_transform(at,-.68)
	var band := Vector2(0,-2)
	for layer in [[Vector2(1,2),SHADOW,5],[Vector2.ZERO,INK,4],[Vector2.ZERO,"bc6286",2.5]]:
		draw_arc(band+layer[0],10,.17,PI-.17,22,Color(layer[1]),layer[2])
	draw_arc(band,10.5,.72,2.52,18,Color("ffd7c8"),1)
	for i in [-1,1]:
		var u = 10*i
		box(u-2,-6,4,8,INK)
		r(u-1,-5,2,6,GOLD)
		edge([u,-4],[i*5,-2],INK,3)
		edge([u,-4],[i*5,-2],"ffa4bb",1)
	for n in 2:
		var p := Vector2(-5,-2) if n==0 else Vector2(5,-6)
		dot(p.x+.5,p.y+1,6,SHADOW)
		dot(p.x,p.y,5.8,INK)
		dot(p.x,p.y,4.8,"9d789f" if n==0 else "ef92ac")
		dot(p.x,p.y,3.2,"574467" if n==0 else "ffbdd3")
		draw_arc(p,4.2,3.3,5.0,10,Color(IVORY),1)
		if n==1: star(p.x,p.y,2,IVORY)
	draw_set_transform(Vector2.ZERO)

func upright_books(x: int,y: int):
	# The spines face the aisle, only the cut pages and cover edges show.
	box(x-1,y-1,19,32,"7d4c5d")
	var v := y
	for i in 7:
		var depth: int = [15,17,14,14,16,15,17][i]
		var thickness := 5 if i in [0,4] else 4
		var cover: String = PALETTE[i]
		r(x,v,depth,thickness,cover)
		r(x+1,v+.75,depth-2,thickness-1.5,"ffedca" if i%2==0 else "fff9ec")
		r(x+1,v+2,depth-3,.5,"dabf9d")
		r(x+depth-2,v+1,1,thickness-2,"cfa98c")
		r(x+depth-1,v,1,thickness,cover)
		v+=thickness
	for end in [y-1,v]: r(x-1,end,19,1.5,INK)
	r(x+9,y+8,1,4,"e77481")

func rabbit(x,y):
	dot(x+1,y+3,10,SHADOW)
	for i in [-1,1]:
		var u = x+4*i
		box(u-3,y-13,6,12,EDGE)
		box(u-2,y-12,4,11,IVORY)
		r(u-.8,y-11,1.6,7,"ff9aa1")
		dot(x+6*i,y+7,3.5,EDGE)
		dot(x+6*i,y+6.5,2.8,IVORY)
	dot(x,y,8.5,EDGE)
	dot(x,y,7.5,"ffdbca")
	dot(x,y-1,6.5,"fff6e7")
	for i in [-1,1]:
		dot(x+2*i,y+7,2.4,"d45b80")
	for v in range(-5,5,2): r(x,y+v,.7,1,"eacaba")
	dot(x,y+7,1.4,GOLD)

func ribbon(x,y,c):
	for d in [-1,1]:
		draw_colored_polygon([Vector2(x,y),Vector2(x+6*d,y-4),Vector2(x+7*d,y+3),Vector2(x+d,y+2)],Color("995276"))
		draw_colored_polygon([Vector2(x,y),Vector2(x+5*d,y-3),Vector2(x+6*d,y+2)],Color(c))
		edge([x+d,y+2],[x+3*d,y+6],"b26485",2)
	dot(x,y,2,"fff0cc")
	dot(x,y,1.2,GOLD)

func sneakers(x,y,c):
	for i in 2:
		var k = x+i*9
		box(k-4,y-8,9,18,INK)
		box(k-3,y-7,7,16,"fff1ca")
		box(k-3,y-5,7,13,c)
		box(k-2,y+1,5,6,"614461")
		for j in 3:r(k-2,y-4+j*2,4,.8,"fff6df")

func jar(x,y,c):
	dot(x+1,y+2,4.5,"44334b50")
	dot(x,y,4.6,INK)
	dot(x,y,3.8,c)
	dot(x,y,2.4,"7f788b")
	dot(x,y,1.9,IVORY)
	r(x-1,y-1,5,1.5,"fff9dc")
	r(x-3,y-2,1,2,"ffffff90")

func pastry(x,y,flavor):
	match flavor:
		0:
			for i in 3:
				var u = x+(i-1)*3
				var v = y+abs(i-1)*2
				dot(u,v,3.3,"934e42")
				dot(u,v-.5,2.8,"eca349")
				r(u-1,v-2,2,1,IVORY)
		1:
			dot(x,y,5,"aa554a")
			dot(x,y-.4,4.5,"fa89a5")
			dot(x,y,2,"974551")
			dot(x,y,1.4,IVORY)
			for d in 7:
				var v = Vector2.from_angle(d*TAU/7)*3
				r(x+v.x-.5,y+v.y-.5,1,1,GOLD if d%2 else IVORY)
		2:
			box(x-4,y-5,9,10,"935439")
			box(x-3,y-4,7,7,"ffbe65")
			r(x-1,y-2,4,3,"ffe6a8")
		3:
			dot(x,y,5.5,"a3c8ac")
			for d in 6:
				var v = Vector2.from_angle(d*TAU/6)*3
				dot(x+v.x,y+v.y,2.1,"c56b43" if d%2 else "589868")
			dot(x,y,3,IVORY)
			dot(x,y,2,"f29c37")

func fruit(x,y,c):
	dot(x+.5,y+.5,4.5,"8e4648")
	dot(x,y-.5,4,c)
	dot(x-1.5,y-1.5,1,"fff2ba")
	edge([x,y-3],[x+3,y-5],"47805d",2.5)

func phone(x,y):
	box(x,y,9,15,INK)
	r(x+1,y+1,7,12,"8c749d")
	r(x+1,y+1,7,6,"64a3b3")
	r(x+3,y+3,4,1,"fff1b4")
	for i in 3:r(x+2+i*2,y+10,1,1,IVORY)
	r(x+4,y+13,2,.6,IVORY)

func plush_cat(x,y):
	draw_set_transform(Vector2(x,y),.08)
	dot(1,2,13,SHADOW)
	draw_arc(Vector2(-1,1),10,-2.1,1.8,22,Color("995664"),5)
	draw_arc(Vector2(-1,1),10,-2.1,1.8,22,Color("eea767"),3)
	dot(-1,-1,10,EDGE)
	dot(-1,-2,9,"fff1cb")
	dot(1,-5,6,"ed9f64")
	for k in [0,3,6]:
		r(k-4,-10+abs(k-3)*.5,1.5,3,"bd6d53")
	for d in [-1,1]:
		var u = -5+5*d
		draw_colored_polygon([Vector2(u,-6),Vector2(u+2*d,3),Vector2(u-5*d,1)],Color("a15e62"))
		draw_colored_polygon([Vector2(u,-4),Vector2(u+d,1),Vector2(u-3*d,0)],Color("ed9169"))
	dot(-5,4,7,EDGE)
	dot(-5,3,6.5,"fff1cc")
	dot(-7,.5,3.6,"ee955e")
	for u in [-8,-3]:
		r(u,3,2,.9,INK)
		dot(u,9,2.2,"fcdeb8")
	dot(-5,5,1,"bb5e61")
	draw_set_transform(Vector2.ZERO)
