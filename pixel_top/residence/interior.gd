extends Node2D

# Measured in world units. The one-shot viewport paints at two pixels per unit.
const NORTH := 58
const SIZE := Vector2i(380,230+NORTH)
const TRAINING := Rect2(268,-NORTH,112,105)
const PRACTICE_DOOR := Vector2(264,28.5)
const POST := Vector2(317,-5)
const PRACTICE_DESK := Rect2(352,-49,20,36)
const PRACTICE_BOOK := Vector2(361,-25)
const PARTITION := 128
const DOOR := Vector2(PARTITION,80.5)
const DINING_EDGE := 265
const SEATS := [Vector2(37,140),Vector2(288,112),Vector2(288,144),Vector2(346,112),Vector2(346,144)]
const BED := Rect2(16,39,34,53)
const DESK := Rect2(12,155,54,23)
const KNIFE := Vector2(55,159)
const BOOK := Vector2(23,161)
const WARDROBE := Rect2(103,104,21,53)
const COAT_CLOSET := Rect2(72,142,31,20)
const STORAGE := Rect2(135,12,26,19)
const EXIT := Vector2(278.5,221)
const SHOE_CABINET := Rect2(230,175,14,38)
const HOOK := Vector2(41,12)
const RACK := Vector2(85,12)
const STEP := 14
# The study and window alcove project beyond the south wall.
const MAIN := Rect2(0,0,268,170)
const STUDY := Rect2(0,162,80,25)
const BAY := Rect2(140,162,90,34)
const MEALS := Rect2(DINING_EDGE,58,107,121)
const FOYER := Rect2(222,162,100,68)
const WALLS := [
	Rect2(0,0,268,11),Rect2(0,11,8,168),Rect2(124,11,8,52),Rect2(124,98,8,64),
	Rect2(0,179,80,8),Rect2(72,170,8,9),Rect2(72,162,76,8),
	Rect2(140,170,8,18),Rect2(140,188,90,8),Rect2(222,162,8,26),
	Rect2(222,196,8,26),Rect2(222,222,100,8),Rect2(314,187,8,35),
	Rect2(314,179,66,8),Rect2(372,58,8,121),Rect2(268,47,112,11),Rect2(260,46,8,35),
	Rect2(260,-NORTH,120,8),Rect2(260,-50,8,61),Rect2(372,-50,8,97)]
const SOFA := Rect2(164,111,70,27)
const LOW_TABLE := Rect2(182,69,34,20)
const TV := Rect2(164,11,70,17)
const DINING := Rect2(299,98,36,60)
const BUFFET := Rect2(279,58,87,19)
const BENCH := Rect2(157,172,56,16)
const PLANTS := [Vector2(18,113),Vector2(113,46),Vector2(151,159),Vector2(360,168),Vector2(243,124),Vector2(305,187)]
const SOLIDS := [STORAGE,PRACTICE_DESK,Rect2(270,-49,13,12),Rect2(360,33,11,12),WARDROBE,COAT_CLOSET,SHOE_CABINET,DESK,SOFA,LOW_TABLE,DINING,TV,BUFFET,BENCH,Rect2(16,22,15,15)]
const INK := "433044"
const EDGE := "815361"
const IVORY := "fff4de"
const GOLD := "ffcc73"
const SHADOW := "5d354d32"
var closet_open := false
var coat_open := false
var shoes_open := false
var book_open: Dictionary[Vector2,bool] = {BOOK:false, PRACTICE_BOOK:false}
var random := RandomNumberGenerator.new()

func r(x,y,w,h,c):
	draw_rect(Rect2(x,y,w,h),Color(c))

func box(x,y,w,h,c):
	r(x+2,y,w-4,h,c)
	r(x+1,y+1,w-2,h-2,c)
	r(x,y+2,w,h-4,c)

func dot(x,y,d,c):
	draw_circle(Vector2(x,y),d,Color(c))

func shadow(x,y,w,h):
	for i in 4: box(x+2-i,y+4-i,w+2*i,h+2*i,"512b4521")

func wood(x,y,w,h):
	shadow(x,y,w,h)
	box(x,y,w,h,INK)
	box(x+2,y+2,w-4,h-4,EDGE)
	box(x+3,y+3,w-6,h-7,"cf8970")
	box(x+4,y+4,w-8,h-9,"ffd5a6")
	r(x+4,y+3,w-8,2,IVORY)
	for i in range(y+10,y+h-6,8):
		r(x+4,i,w-8,1,"edb789")
		r(x+5,i+1,w-10,1,"ffe5b9")
	for u in [x+3,x+w-5]:
		for v in [y+3,y+h-6]:r(u,v,2,2,"97635c")

func book(x,y,w,c):
	r(x+1,y+1,w,11,EDGE)
	r(x,y,w,11,c)
	r(x+1,y+1,2,8,"ffffff62")
	r(x+5,y+2,w-8,3,IVORY)
	r(x+2,y+9,w-2,1,IVORY)

func plant(x,y,n=1):
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*n)
	dot(2,4,14,SHADOW)
	dot(0,0,13,INK)
	dot(0,0,11,"efbb87")
	dot(0,0,9,EDGE)
	for i in 9:
		var a = i*TAU/9
		var p = Vector2.from_angle(a)*(10+i%3*2)
		var q = p.round()
		dot(q.x,q.y,6,"30485a")
		dot(q.x,q.y-1,5,["4e9789","80b76f","559765"][i%3])
		draw_line(p*.43,p*1.32,Color("abd783"),1.5)
		r(q.x-3,q.y-4,3,2,"cfe797")
	dot(0,0,6,"356160")
	dot(-1,-2,4,"83c278")
	r(-3,-4,3,2,"daee97")
	draw_set_transform(Vector2.ZERO)

func star(x,y,s,c):
	for i in range(-s,s+1):
		var w := maxi(0,roundi(s*.48)-absi(i))
		r(x-w,y+i,2*w+1,1,c)
	r(x-s,y,2*s+1,1,c)

func lamp(x,y):
	dot(x+2,y+3,11,SHADOW)
	dot(x,y,10,INK)
	dot(x,y,9,GOLD)
	dot(x,y,7,"fff5b4")
	dot(x,y,4,"fffced")
	for j in range(34,0,-3):dot(x,y,j,"ffe0840a")

func cup(x,y):
	dot(x+2,y+2,6,SHADOW)
	box(x+2,y-2,6,5,EDGE)
	dot(x,y,6,EDGE)
	dot(x,y,5,IVORY)
	dot(x,y,4,"92513f")
	r(x-2,y-2,3,1,"ffca91")

func star_rug(x,y):
	for i in 28:
		var p = Vector2(x,y)+Vector2.from_angle(i*TAU/28)*69
		dot(p.x+1,p.y+3,10,"b67575")
		dot(p.x,p.y,10,IVORY)
	dot(x,y,71,"e39db2")
	dot(x,y,67,IVORY)
	dot(x,y,64,"d590ab")
	dot(x,y,62,"f4b8c3")
	for i in 16:
		var p=Vector2(x,y)+Vector2.from_angle(i*TAU/16)*53
		star(round(p.x),round(p.y),5,"fff5da")
	dot(x,y,40,"e9a7b9")
	dot(x,y,37,"ffdbd2")
	star(x,y,20,"fff6e2")

func wall(area: Rect2):
	var rect = area.grow(-1)
	draw_rect(area,Color("35293f"))
	draw_rect(rect,Color("745065"))
	draw_rect(rect.grow(-2),Color("af7881"))
	draw_rect(rect.grow(-4),Color("ffdab8"))
	r(rect.position.x+3,rect.position.y+2,rect.size.x-6,2,IVORY)

func door(x,y,w):
	r(x,y,w,16,INK)
	r(x+2,y+2,w-4,12,"b16e55")
	r(x+3,y+3,w-6,3,"ffcd98")
	r(x+3,y+7,w-6,2,"e8a16e")
	for u in [x-2,x+w-4]:
		r(u,y-1,6,20,INK)
		r(u+1,y,4,17,"ffdeb1")
	if w == 46:
		dot(x+w-13,y+15,5,INK)
		dot(x+w-13,y+15,4,GOLD)
		dot(x+w-14,y+14,2,IVORY)
	else:
		r(x+w-17,y+10,5,8,INK)
		r(x+w-24,y+15,11,3,GOLD)

func planks(region: Rect2):
	var start := Vector2i(region.position*2)
	var end := Vector2i(region.end*2)
	for y in range(start.y,end.y,16):
		var x := start.x
		while x < end.x:
			var length := mini(end.x-x, random.randi_range(53,105) if x == start.x else 105)
			var h := mini(16,end.y-y)
			r(x,y,length,h,"b87466")
			r(x,y,length-1,h-1,["edb788","e6a782","efba8e","ecaf82","ebb188"][random.randi_range(0,4)])
			r(x,y,length-1,1,"ffdcab")
			if length > 24 and h >= 8:
				for k in 4:r(x+random.randi_range(2,length-21),y+random.randi_range(2,h-2),random.randi_range(3,20),1,"a45e5830")
			x += length

func glass(x,y,w):
	r(x,y,w,14,INK)
	r(x+1,y+2,w-2,10,"719bbd")
	r(x+2,y+4,w-4,6,"afe7ef")
	r(x+2,y+5,w-4,2,"eeffff")
	for i in range(x+2,x+w,32):r(i,y+1,2,12,IVORY)
	for u in [x-3,x+w-13]:
		for i in 4:box(u+i*4,y-3+i%2*3,5,21,["b7759d","f4a6b6","ffded3","db859d"][i])

func shell():
	planks(TRAINING)
	planks(MAIN)
	planks(STUDY)
	planks(BAY)
	planks(FOYER)
	r(530,94,230,264,"c79c89")
	for y in range(116,358,32):
		for x in range(530,744,32):
			var w=mini(32,744-x)
			var h=mini(32,358-y)
			r(x+1,y+1,w-2,h-2,"f2d6b2" if (x+y)%64==38 else "ffe3c1")
			r(x+1,y+1,w-2,1,IVORY)
			r(x,y,3,3,EDGE)
	r(527,116,3,242,EDGE)
	r(528,116,1,242,GOLD)
	r(530,356,98,2,GOLD)
	for area in WALLS:
		var rect: Rect2 = Rect2(area.position*2,area.size*2)
		draw_rect(rect.grow(6),Color("592c4316"))
		draw_rect(rect.grow(3),Color("592c4326"))
		wall(rect)
	door(477,3,46)
	door(525,442,64)
	glass(26,359,104)
	glass(305,377,132)
	for side in [0,1]:
		draw_set_transform(Vector2(15 if side == 0 else 759,138+side*44),PI/2)
		glass(0,0,104)
	draw_set_transform(Vector2.ZERO)

func entry_and_bay():
	# Cushioned reading bench beneath the living room window.
	wood(314,344,112,32)
	pillow(316,345,108,24,"a78388","f9cdc2")
	pillow(321,348,22,17,"6e91a0","a6e5d9")
	pillow(396,348,22,17,"bc8367","ffeda9")
	book(363,351,17,"7c729b")
	for x in [318,355,392]:
		draw_colored_polygon([Vector2(x,376),Vector2(x+32,376),Vector2(x+67,285),Vector2(x+35,285)],Color("fff6b720"))
	# Entrance runner, paired slippers and a shallow shoe cabinet.
	box(516,371,82,67,"b26e68")
	box(519,374,76,61,"ffd299")
	box(521,376,72,57,"cd816c")
	for x in range(527,592,12):
		star(x,383,3,"ffe7b7")
		star(x,426,3,"ffe7b7")
	for i in 3:
		for j in 4:
			r(527+j*17,394+i*10,9,2,"ebaa87")
	for x in [604,615]:
		box(x,413,10,20,EDGE)
		box(x+1,414,8,17,"ffcfad")
		box(x,413,10,10,"818caa")
		r(x+2,419,6,2,IVORY)
	wood(460,350,28,76)
	for i in 3:
		var y := 353+i*24
		box(462,y,24,22,"965951")
		box(463,y+1,22,20,"f5c795")
		if shoes_open:
			box(464,y+2,21,18,"654252")
			for j in 2:
				var v := y+4+j*8
				box(466,v,16,7,"ffead0")
				box(467,v,10,6,["7d87aa","c96374","72ab9b"][i])
				r(472,v+1,1,4,IVORY)
				r(474,v+1,1,4,IVORY)
		else:
			for k in 4:r(466+k*4,y+4,2,14,"d69972")
			r(484,y+7,3,8,INK)
			r(485,y+8,2,6,GOLD)

func hanging_closet():
	wood(144,284,62,40)
	for i in 2:
		var x := 146+i*29
		pillow(x,286,28,35,"905466","ffe2ba")
		if coat_open:
			r(x+2,288,24,31,"614854")
			r(x+3,291,22,2,"efc289")
			for j in 3:
				var u := x+3+j*7
				r(u+3,290,1,6,IVORY)
				box(u,295,7,21-j*2,["8cb8c8","e7a6b9","bc9cd6"][(i+j)%3])
				r(u+1,298,1,13-j*2,IVORY)
		else:
			box(x+4,290,20,27,"deb081")
			box(x+5,291,18,25,"ffebc7")
			r(x+8,285,12,4,INK)
			r(x+9,286,10,2,GOLD)

func grimoire(at: Vector2, rotation_angle := 0.0):
	draw_set_transform(at*2,rotation_angle)
	for radius in [20,16,13]:dot(0,0,radius,"e3b0ff32")
	if book_open[at]:
		box(-18,-11,36,24,INK)
		box(-17,-10,34,22,"9067bf")
		for i in [-16,1]:
			box(i,-11,15,21,IVORY)
			r(i+1,7,13,2,"e4b87f")
		draw_arc(Vector2(-9,-1),5,0,TAU,16,Color("9f75b2"),1)
		star(-9,-1,4,"b765b3")
		for i in 5:r(3,-7+3*i,10-i%2*3,1,"a6889b")
		r(0,2,2,14,"c94676")
	else:
		box(-11,-13,22,26,INK)
		box(-10,-12,20,24,"fbd488")
		box(-10,-12,20,22,"7852ad")
		r(-8,-11,1,20,"f5c693")
		draw_arc(Vector2(1,-1),6,0,TAU,20,Color("e9bc83"),1)
		star(1,-1,5,"fff3ac")
		r(5,9,3,7,"b83b70")
	star(-14,-10,3,"faffe6")
	star(12,-15,3,"fffac3")
	draw_set_transform(Vector2.ZERO)

func rail(point: Vector2,rack: bool):
	var x:=int(point.x*2)
	box(x-12,2,80,20,INK)
	box(x-10,4,76,16,"9c6171")
	for i in 3:
		var u = x+i*STEP*2
		r(u-9,5,18,14,"634962")
		for j in i+1:r(u-7,7+j*4,14,2,IVORY)
		if rack:
			box(u-9,18,18,10,INK)
			r(u-7,19,14,6,"98b9c7")
			r(u-5,21,10,3,INK)
		else:r(u-2,17,4,10,GOLD)

func pillow(x,y,w,h,c,lit):
	box(x,y,w,h,INK)
	box(x+2,y+2,w-4,h-4,c)
	box(x+3,y+2,w-6,h-6,lit)
	r(x+5,y+3,w-10,1,"fff8ed96")
	r(x+3,y+5,2,2,c)
	r(x+w-5,y+h-6,3,2,c)

func bedroom():
	draw_set_transform(Vector2(154,162),0,Vector2.ONE*.64)
	star_rug(0,0)
	draw_set_transform(Vector2.ZERO)
	wood(32,78,68,106)
	pillow(35,82,62,98,"cda7be","ffece4")
	pillow(42,86,47,20,"e9c5cd","fff9f1")
	pillow(61,97,26,14,"c189a6","ffb6c1")
	star(74,104,4,"fff2af")
	pillow(34,109,64,70,"9472ab","bb9ada")
	for x in range(40,95,11):
		r(x,113,2,60,"e1bfde")
		r(x+3,113,1,60,"e1bfde")
	for y in range(122,172,11):
		r(37,y,58,2,"e1bfde")
		r(37,y+4,58,1,"e1bfde")
	pillow(32,109,68,12,"d697ad","ffe0ce")
	pillow(33,156,66,17,"ac6fa4","f1acbd")
	for i in 6:star(39+i*11,164,3,IVORY)
	wood(32,44,30,30)
	lamp(47,58)
	rail(HOOK,false)
	rail(RACK,true)
	# Full-height sliding wardrobe against the east partition. Handles face west.
	wood(206,208,42,106)
	for i in 3:
		var y=211+i*34
		box(208,y,36,32,EDGE)
		box(210,y+2,32,28,"ffe7cb")
		r(209,y+4,2,24,"a86464")
		r(207,y+10,3,12,GOLD)
		if closet_open:
			r(210,y+2,32,28,"6d4959")
			for k in 3:
				var shade = ["e393b2","ad99d2","98d1c1","f6c281"][(i+k)%4]
				box(213,y+4+k*8,24,8,shade)
				r(217,y+5+k*8,15,1,IVORY)
	plant(224,228,.64)
	book(220,285,17,"be7688")
	book(224,280,16,"66939f")
	# The desk faces the window end of the south wall, keyboard towards the chair.
	wood(24,310,108,46)
	lamp(36,344)
	box(69,322,28,26,INK)
	box(71,323,24,21,"d4d0e4")
	r(73,340,20,5,"616286")
	for i in 3:
		for j in 6:r(74+j*3,330+i*3,2,2,"625772")
	r(80,325,7,4,"9388b1")
	plant(119,346,.52)
	grimoire(BOOK)
	hanging_closet()

func storage():
	var lid := Rect2i(STORAGE.position*2,STORAGE.size*2)
	var x := lid.position.x
	var y := lid.position.y
	var w := lid.size.x
	var h := lid.size.y
	var mid := x + w/2
	wood(x,y,w,h)
	# The lid occupies the footprint. Hinges meet the wall, latch faces the aisle.
	box(x+2,y+2,w-4,h-6,"904f63")
	box(x+3,y+3,w-6,h-9,"e29390")
	r(x+5,y+3,w-10,2,"ffcdab")
	for v in range(y+10,y+h-7,7):
		r(x+4,v,w-8,1,"c8797c")
		r(x+4,v+1,w-8,1,"eea193")
	for u in [x+7,lid.end.x-12]:
		r(u,y+2,5,h-7,EDGE)
		r(u+1,y+2,3,h-8,GOLD)
		r(u+1,y+4,1,h-12,IVORY)
		box(u-1,y+1,7,5,INK)
		r(u,y+2,5,2,GOLD)
		r(u+2,lid.end.y-10,1,2,EDGE)
	var cy := y + (h-4)/2
	dot(mid,cy,10,EDGE)
	dot(mid,cy,9,GOLD)
	dot(mid,cy,8,"694b79")
	star(mid,cy,7,GOLD)
	star(mid,cy,4,IVORY)
	box(mid-6,lid.end.y-7,12,7,INK)
	r(mid-4,lid.end.y-6,8,4,GOLD)
	r(mid-4,lid.end.y-6,8,1,IVORY)
	r(mid-1,lid.end.y-4,2,3,EDGE)

func living():
	storage()
	# TV's slim lit edge faces south, toward the open front of the sofa.
	wood(328,22,140,34)
	box(382,30,32,17,INK)
	r(385,32,26,12,"847388")
	box(353,34,90,11,INK)
	r(355,35,86,5,"434159")
	r(356,41,84,2,"99d4e5")
	r(434,42,4,1,"fff9db")
	for x in [337,447]:
		box(x,29,12,19,INK)
		box(x+1,30,10,13,"615771")
		r(x+2,30,8,1,"aaa1af")
		for u in range(x+3,x+10,2):r(u,34,1,6,"433d56")
		r(x+2,44,8,2,"847388")
		r(x+8,45,2,1,"c5f8de")
	for i in [0,1,2,3]:
		var n=i*4
		box(317+n,65+n,162-2*n,180-2*n,["60858c","fff0c9","529493","78b2ac"][i])
	for x in range(322,478,6):
		r(x,61,2,5,IVORY)
		r(x,244,2,5,IVORY)
	for y in range(85,235,13):
		for x in range(338,470,13):star(x,y,2,"b8ddd0")
	wood(364,138,68,40)
	book(373,153,21,"ba6b90")
	cup(416,164)
	plant(411,150,.48)
	shadow(328,222,140,54)
	pillow(328,222,140,54,"b56659","ef9673")
	for i in 3:
		pillow(341+i*38,223,38,35,"d27c67","ffc795")
		pillow(341+i*38,254,38,19,"ce765d","ffb681")
	for x in [328,454]:pillow(x,222,14,54,"c77667","ffbf92")
	for x in [345,433]:
		pillow(x,234,18,19,"5a888d","94c3b5")
		star(x+9,243,4,IVORY)
	pillow(393,240,22,13,"db9b8a",IVORY)

func dining():
	wood(558,116,174,38)
	plant(577,134,.75)
	box(601,121,38,25,INK)
	box(603,123,34,21,"748c9a")
	r(607,124,26,9,"374055")
	cup(620,137)
	for x in [666,693]:
		dot(x,135,11,EDGE)
		dot(x,134,10,IVORY)
		dot(x,134,7,"e8ad90")
		dot(x,134,6,"fce3b9")
	wood(598,196,72,120)
	r(623,198,22,115,"bc677d")
	for x in [625,642]:r(x,198,1,115,"ffe4b2")
	for x in [611,657]:
		for y in [224,288]:
			dot(x+1,y+2,9,"cf9879")
			dot(x,y,9,INK)
			dot(x,y,8,IVORY)
			dot(x,y,6,"aac8be")
			dot(x,y,5,IVORY)
			r(x-2,y-15,5,1,INK)
			r(x-5,y-15,4,3,"8b9394")
			r(x-5,y+12,10,1,EDGE)
	cup(657,257)
	dot(634,256,13,INK)
	dot(634,256,11,IVORY)
	for p in [Vector2(630,253),Vector2(638,254),Vector2(632,261)]:
		dot(p.x,p.y,5,"be544f")
		dot(p.x,p.y-1,4,GOLD)
		r(p.x,p.y-5,4,2,"457869")

func training():
	for row in 4:
		for col in 4:
			var x := int(POST.x*2)-74+col*37
			var y := int(POST.y*2)-74+row*37
			box(x,y,37,37,"46394c")
			box(x+1,y+1,35,35,["4d677e","536e85"][(row+col)%2])
			r(x+2,y+1,33,1,"7993a8")
			r(x+2,y+35,33,1,"33465c")
	for radius in [51,54,72]:
		draw_arc(POST*2,radius,0,TAU,64,Color("efd2a1" if radius==51 else "92bfcd"),1.4)
	for i in 8:
		var dir := Vector2.from_angle(i*TAU/8)
		var p := POST*2+dir*64
		star(roundi(p.x),roundi(p.y),5 if i%2==0 else 3,"fff0bc")
	for i in 3:
		var x := 540+i*8
		box(x,-97,9,24,INK)
		box(x+1,-96,7,21,["8dcfca","ef997e","dfadcf"][i])
		r(x+2,-95,2,18,IVORY)
		r(x+1,-86,7,4,EDGE)
	glass(599,-115,96)
	for i in 3:
		var a := Vector2(590+i*32,-100)
		var d := Vector2(18,65)
		draw_colored_polygon([a,a+Vector2(25,0),a+Vector2(25,0)+d,a+d],Color("ffebbd23"))
	plant(730,78,.68)
	var desk := Rect2i(PRACTICE_DESK.position*2,PRACTICE_DESK.size*2)
	wood(desk.position.x,desk.position.y,desk.size.x,desk.size.y)
	lamp(desk.end.x-15,desk.position.y+16)
	grimoire(PRACTICE_BOOK,PI/2)

func _draw():
	random.seed = 4613
	shell()
	training()
	bedroom()
	living()
	dining()
	entry_and_bay()
	for at in PLANTS:plant(at.x*2,at.y*2)
	for at in SEATS:
		var p = at*2
		var study_chair := not MEALS.has_point(at)
		shadow(p.x-13,p.y-13,26,26)
		pillow(p.x-13,p.y-13,26,26,"995f66","e7ab80")
		pillow(p.x-11,p.y-11,22,22,"bb8491" if study_chair else "5a8b82","ffc6d2" if study_chair else "9ed0ba")
		# Each backrest follows the outside edge, opposite the tabletop.
		if study_chair:
			box(p.x-13,p.y-15,26,6,INK)
			r(p.x-10,p.y-14,20,3,"de9993")
		else:
			var outer = p.x-15 if at.x < DINING.get_center().x else p.x+9
			box(outer,p.y-13,6,26,INK)
			r(outer+1,p.y-11,3,22,"cc876b")
			r(outer+1,p.y-10,1,19,"ffd9a7")
	for y in [142,177,212]:
		for i in 2:
			var a := Vector2(16,y) if i==0 else Vector2(744,y+44)
			var beam := Vector2(102 if i==0 else -102,42)
			draw_colored_polygon([a,a+beam,a+beam+Vector2(0,28),a+Vector2(0,28)],Color("fff6b738"))
