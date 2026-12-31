extends "res://pixel_top/residence/home_decor.gd"

# Bounds are in world units. The static canvas samples the drawing grid at 2x.
const NORTH := 78
const SIZE := Vector2i(426,230+NORTH)
const TRAINING := Rect2(268,-58,112,105)
const PRACTICE_DOOR := Vector2(264,28.5)
const POST := Vector2(317,-5)
const MAT_HALF_SIZE := 37.0
const RUG := Vector2(68,84)
const RUG_SCALE := 0.64
const RUG_RADIUS := (69 + 10) * RUG_SCALE * 0.5
const PRACTICE_DESK := Rect2(352,-49,20,36)
const PRACTICE_BOOK := Vector2(361,-25)
const PARTITION := 128
const DOOR := Vector2(PARTITION,80.5)
const DINING_EDGE := 265
const WASHROOM := Rect2(164,-NORTH,96,NORTH)
const WASH_FITTINGS := [
	Rect2(174.5,-69.5,49.5,17.5),Rect2(227,-70,2.5,19),Rect2(226.5,-32.5,33.5,3),
	Rect2(174.5,-20.5,46.5,20.5),Rect2(238,-23,21,18.5)]
const KITCHEN := Rect2(368,58,50,121)
const COUNTERS := [Rect2(365.5,58,52.5,19),Rect2(399,77,19,71)]
const TRAINING_RACK := Rect2(360,-10,12,31)
const VANITY := Rect2(72,144,31,18)
const RECORDS := Rect2(133,115,13,31)
const TOTE_RACK := Rect2(301,195,13,20)
const VANITY_STOOL := Vector2(81,136)
const SEATS := [Vector2(36,126),VANITY_STOOL,Vector2(288,112),Vector2(288,144),Vector2(346,112),Vector2(346,144)]
const BED := Rect2(9,12,34,64)
const NIGHTSTAND := Rect2(43,12,13,15)
const DESK := Rect2(8,152,64,27)
const DESK_RETURN := Rect2(8,111,14,41)
const PICKS := Vector2(46,156)
const KNIFE := Vector2(62,156)
const BOOK := Vector2(30,158)
const WARDROBE := Rect2(103,105,21,57)
const COAT_CLOSET := Rect2(104,32,20,31)
const STORAGE := Rect2(149,172,24,15)
const SPRING := Vector2(200,164)
const EXIT := Vector2(278.5,221)
const SHOE_CABINET := Rect2(230,175,14,38)
const HOOK := Vector2(64,12)
const RACK := Vector2(97,12)
const STEP := 10
# The study and window alcove project beyond the south wall.
const MAIN := Rect2(0,0,268,170)
const STUDY := Rect2(0,162,80,25)
const BAY := Rect2(140,162,90,34)
const MEALS := Rect2(DINING_EDGE,58,107,121)
const HALL := Rect2(0,-58,164,58)
const LANDING := Rect2(132,0,32,98)
const ROOM_DOORS := [Vector2(43,-54),Vector2(124,-54)]
const FOYER := Rect2(222,162,100,68)
const WALLS := [
	Rect2(0,-58,164,8),Rect2(0,-50,8,50),Rect2(164,-78,104,8),Rect2(164,-70,8,26),
	Rect2(164,-14,8,14),Rect2(260,-70,8,81),
	Rect2(0,0,132,11),Rect2(164,0,96,11),Rect2(163,28,4,32),Rect2(0,11,8,168),Rect2(124,11,8,52),Rect2(124,98,8,64),
	Rect2(0,179,80,8),Rect2(72,170,8,9),Rect2(72,162,76,8),
	Rect2(140,170,8,18),Rect2(140,188,90,8),Rect2(222,162,8,26),
	Rect2(222,196,8,26),Rect2(222,222,100,8),Rect2(314,187,8,35),
	Rect2(314,179,112,8),
	Rect2(380,50,46,8),Rect2(418,58,8,121),
	Rect2(268,47,112,11),Rect2(260,46,8,35),
	Rect2(268,-58,112,8),Rect2(372,-50,8,97)]
const SOFA := Rect2(164,111,70,27)
const LOW_TABLE := Rect2(182,69,34,20)
const TV := Rect2(164,11,70,17)
const DINING := Rect2(299,98,36,60)
const BUFFET := Rect2(279,58,87,19)
const PLANTS := [Vector2(17,93),Vector2(18,-43),Vector2(305,187)]
const SOLIDS := WASH_FITTINGS + COUNTERS + [TRAINING_RACK,Rect2(76.5,-49.5,21,10),VANITY,RECORDS,TOTE_RACK,STORAGE,PRACTICE_DESK,Rect2(270,-49,13,12),Rect2(360,33,11,12),WARDROBE,COAT_CLOSET,SHOE_CABINET,DESK,SOFA,LOW_TABLE,DINING,TV,BUFFET,NIGHTSTAND,DESK_RETURN]
var closet_open := false
var coat_open := false
var shoes_open := false
var book_open: Dictionary[Vector2,bool] = {BOOK:false, PRACTICE_BOOK:false}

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
	var x = int(area.position.x)
	var y = int(area.position.y)
	var w = int(area.size.x)
	var h = int(area.size.y)
	r(x,y,w,h,"352c47")
	r(x+1,y+1,w-2,h-2,"624158")
	r(x+2,y+1,w-4,h-4,"ac696a")
	r(x+3,y+2,w-6,h-7,"e2997d")
	r(x+4,y+2,w-8,h-8,"ffdcb5")
	r(x+4,y+2,w-8,1,"fff4ce")
	r(x+3,y+h-4,w-6,1,"f4b58e")
	if w>h:
		for u in range(x+9,x+w-8,7):
			r(u,y+4,1,h-12,"f5ba944f")
			if (u-x)%49==9:
				r(u,y+3,1,h-10,"b5787288")
				r(u+1,y+3,1,h-10,"fff3d9")
		r(x+2,y+4,w-4,1,"ffefcd")
		r(x+2,y+h-7,w-4,1,"d08b77")
	else:
		r(x+4,y+2,1,h-8,"fff3c8")
		r(x+w-5,y+2,1,h-7,"d39275")
		for v in range(y+13,y+h-8,39):
			r(x+3,v,w-6,1,"b47166")
			r(x+4,v+1,w-8,1,"fff5d4")

func glass(x,y,w,inside:=1):
	# Section through the sill. The curtain track runs along the room side.
	box(x,y,w,15,INK)
	r(x+1,y+1,w-2,13,"ba886c")
	r(x+2,y+2,w-4,11,"ffdfb5")
	r(x+2,y+4,w-4,7,"647b98")
	r(x+2,y+5,w-4,4,"8fd2e8")
	r(x+2,y+6,w-4,1,"ddfff7")
	r(x+2,y+12,w-4,1,IVORY)
	for i in range(x+2,x+w-2,28):
		r(i,y+4,3,7,"75586a")
		r(i+1,y+4,1,6,"ffe6bf")
	var track = y+7+inside*7
	r(x-4,track,w+8,2,"a5695a")
	r(x-3,track,w+6,1,"ffe3aa")
	for end in [x,x+w]:
		var direction := 1 if end==x else -1
		for i in 6:
			var u = end+(i*3-2)*direction
			var v = track+inside*(2+i%2)+.5
			dot(u+1,v+1,3.3,"8b475f7f")
			dot(u,v,3.1,"994d66")
			dot(u,v,2.5,"ee8a9b")
			dot(u-.5,v-.5,1.6,"ffb4b1")
			r(u-1,v-1,1,1,"fff2cb")
		dot(end-4*direction,track+1,2.5,EDGE)
		dot(end-4*direction,track,1.8,GOLD)

func sconce(x,y):
	box(x-7,y-3,14,6,EDGE)
	box(x-5,y-2,10,6,"ca8b58")
	box(x-9,y+1,18,6,"6c4246")
	box(x-8,y+2,16,4,"ffba6a")
	r(x-6,y+4,12,2,IVORY)
	for i in [-7,6]:r(x+i,y+2,1,4,"ae6349")
	glow(x,y+8,16,"ffba67",.1)

func planks(region: Rect2):
	var start := Vector2i(region.position*2)
	var end := Vector2i(region.end*2)
	for y in range(start.y,end.y,12):
		var x := start.x
		while x < end.x:
			var length := mini(end.x-x,random.randi_range(35,82) if x==start.x else random.randi_range(68,96))
			var h := mini(12,end.y-y)
			var shade = ["e8ad89","e3a580","ecb089","f2bc96","df9e7e","e6a87f"][random.randi_range(0,5)]
			r(x,y,length,h,"ae6c63")
			r(x+.5,y,length-.5,h-.5,shade)
			r(x+.5,y,length-.5,.65,"ffe0b1bb")
			r(x+.5,y+h-1,length-.5,.5,"a6645444")
			if length>23 and h>6:
				for j in 8:
					var u = x+random.randi_range(2,length-21)
					var v = y+random.randi_range(1,h-2)
					var w = random.randi_range(3,20)
					r(u,v,w,.5,"9e5c4f32" if j%2 else "ffddad56")
				if random.randf()<.085:
					var m = Vector2(x+random.randi_range(10,length-10),y+h/2.0)
					draw_set_transform(m,0,Vector2(1,.28))
					draw_arc(Vector2.ZERO,6,0,TAU,20,Color("b7725d78"),1.3)
					dot(0,0,3,"ad5e4e53")
					draw_set_transform(Vector2.ZERO)
			x+=length

func door(x,y,w):
	r(x,y,w,16,INK)
	r(x+2,y+2,w-4,12,"b16e55")
	r(x+3,y+3,w-6,3,"ffcd98")
	r(x+3,y+7,w-6,2,"e8a16e")
	for u in [x-2,x+w-4]:
		r(u,y-1,6,20,INK)
		r(u+1,y,4,17,"ffdeb1")
	if w == 64:
		r(x+w-17,y+10,5,8,INK)
		r(x+w-24,y+15,11,3,GOLD)

func shell():
	planks(HALL)
	planks(TRAINING)
	planks(MAIN)
	planks(STUDY)
	planks(BAY)
	planks(FOYER)
	r(530,94,306,264,"c79c89")
	for y in range(116,358,32):
		for x in range(530,836,32):
			var w=mini(32,836-x)
			var h=mini(32,358-y)
			r(x+1,y+1,w-2,h-2,"f2d6b2" if (x+y)%64==38 else "ffe3c1")
			r(x+1,y+1,w-2,1,IVORY)
			r(x,y,3,3,EDGE)
	r(527,116,3,242,EDGE)
	r(528,116,1,242,GOLD)
	r(530,356,98,2,GOLD)
	r(328,-140,192,140,"73909d")
	for y in range(-140,0,20):
		for x in range(328,520,20):
			var tile = mini(20,520-x)
			r(x+.5,y+.5,tile-.5,19.5,"b9d6d5" if (x+y)%40==8 else "c7dcda")
			r(x+1,y+1,tile-1,1,"dcf2e9")
			r(x,y,2,2,"7596ac")
	for area in WALLS:
		var rect: Rect2 = Rect2(area.position*2,area.size*2)
		draw_rect(rect.grow(6),Color("592c4316"))
		draw_rect(rect.grow(3),Color("592c4326"))
		wall(rect)
	for y in [0,19]: r(264,y,64,2,"b27465")
	door(525,442,64)
	glass(26,359,104,-1)
	glass(305,377,132,-1)
	draw_set_transform(Vector2(15,158),PI/2)
	glass(0,0,104,-1)
	draw_set_transform(Vector2.ZERO)

func hall():
	# The doors face the same landing as the playable bedroom. Both stay shut.
	box(38,-77,273,55,"7b505c")
	box(40,-75,269,51,"efc59d")
	box(42,-73,265,47,"4d677e")
	box(44,-71,261,43,"7599a0")
	for i in range(49,303,10):
		for y in [-69,-31]: r(i,y,6,1,"f8daaf")
	for y in range(-73,-22,5):
		for x in [35,309]: r(x,y,5,2,"ffdaaa")
	for x in range(54,302,22):
		for d in [-1,1]:
			edge([x-10,-50],[x,-50+d*7],"a9c5bc",1)
			edge([x,-50+d*7],[x+10,-50],"a9c5bc",1)
		dot(x,-50,2,"f0cca1")
		dot(x,-50,1,"9c7772")
	for i in 2:
		var u = int(ROOM_DOORS[i].x*2)
		draw_set_transform(ROOM_DOORS[i]*2,0)
		door(-35,-8,70)
		for d in [-1,1]:
			dot(-23,d*6,5,INK)
			dot(-23,d*6,4,"be6b41")
			dot(-23,d*6-1,3,GOLD)
			dot(-24,d*6-2,1.4,IVORY)
		for x in [-30,26]:
			box(x,-7,4,14,"603e50")
			r(x+1,-6,1,11,GOLD)
		draw_set_transform(Vector2.ZERO)
		var mat = "c7718b" if i==0 else "816aaa"
		box(u-25,-99,50,23,"55374d")
		box(u-24,-98,48,21,"ffddad")
		box(u-22,-96,44,17,mat)
		if i==0:
			for j in 6:
				var v = Vector2(u,-87)+Vector2.from_angle(j*PI/3)*4
				dot(v.x,v.y,3.3,"ffead5")
			dot(u,-87,3.1,"f5aa50")
		else:
			dot(u,-87,7,"ffdeb1")
			dot(u+3,-89,5.5,mat)
			star(u+4,-90,3,"fcf9ce")
		sneakers(u+38,-89,"c87a8f" if i==0 else "677fac")
	draw_set_transform(Vector2(15,-89),PI/2)
	glass(0,0,71,-1)
	draw_set_transform(Vector2.ZERO)
	# A face-up snapshot on the shallow console.
	wood(153,-99,42,20)
	flowers(161,-92)
	draw_set_transform(Vector2(177,-90),.21,Vector2.ONE*.8)
	photo(-6,-7,0)
	draw_set_transform(Vector2.ZERO)
	phone(185,-98)
	sconce(172,-105)
	# Keep the timber screen above the edge of the living room rug.
	box(326,56,8,64,INK)
	r(327,56,6,62,"c87866")
	r(328,56,4,60,"ffe0af")
	for y in [60,115]:
		r(326,y,8,3,"874f49")
		r(327,y,6,2,GOLD)

func washroom():
	# Twin sinks and a laundry machine serve the dry side of the bathroom.
	wood(349,-139,99,35)
	for x in [373,423]:
		box(x-20,-135,40,25,"647683")
		box(x-19,-134,38,23,"fffceb")
		box(x-15,-131,30,17,"b8cdd0")
		box(x-13,-129,26,14,"e3f3ee")
		dot(x,-120,2,"5b7281")
		dot(x,-120,1,"9fbbba")
		box(x-3,-137,6,10,"435071")
		r(x-2,-136,4,8,"a4bfc9")
		r(x-1,-136,1,8,"ffffee")
		for u in [-7,7]:
			dot(x+u,-133,2,"726478")
			dot(x+u,-134,1.5,"edadaf" if u>0 else "91bed4")
	for i in 3: jar(399,-131+i*9,PALETTE[i])
	box(349,-98,95,29,"679296")
	box(351,-96,91,25,"acd4c9")
	for y in [-93,-91,-77,-75]: r(353,y,87,1,"edfae2")
	# Wall-mounted shower, drain and a frosted partition with a walk-in gap.
	for i in 5:
		for j in 5:
			var x = 457+i*12
			var y = -138+j*12
			r(x,y,11,11,["70a9b5","8fc4c9","a4d0cb"][(i+j*2)%3])
	r(455,-81,63,2,"d8e9db")
	box(504,-93,10,10,"53687d")
	for i in 3:r(505+i*3,-92,1,8,"a1b4be")
	box(477,-140,10,13,INK)
	r(480,-138,4,17,"eee9d8")
	# The supply pipe enters the back of the overhead shower.
	dot(482,-120,10,"475a70")
	dot(482,-120,9,"b3ced5")
	dot(482,-120,7.5,"7898af")
	draw_arc(Vector2(482,-120),6.5,PI,PI*1.59,10,Color("def9fb"),1.5)
	box(479,-140,6,21,"475a70")
	r(480,-139,4,19,"d4e5df")
	r(480,-139,1,17,"ffffff")
	dot(482,-120,3.5,"617e90")
	dot(482,-120,2.5,"e2f8ff")
	for i in 2: jar(501+10*i,-132,PALETTE[i])
	r(454,-140,5,38,"39768e")
	r(455,-139,2,36,"dfffff")
	r(460,-139,12,36,"baf5ff55")
	edge([459,-114],[472,-136],"e9ffefb0",2)
	edge([459,-104],[472,-126],"e9ffefb0")
	# Rear hinges face the south wall. Controls and lid grip face the aisle.
	shadow(349,-41,42,40)
	box(349,-41,42,40,"48425e")
	box(350,-40,40,38,"9cb2c0")
	box(351,-40,38,36,"fdfbf1")
	box(352,-39,36,6,"526580")
	r(354,-37,9,2,"293750")
	for x in [355,358,360]: r(x,-37,1,2,"97fbe7")
	for x in [367,370,373,376]: r(x,-37,2,1.5,"daeff4")
	dot(384,-36,2,"9bede2")
	dot(384,-36,1,"607ea3")
	box(352,-32,36,27,"647c94")
	box(353,-31,34,25,"bed8da")
	box(355,-27,30,19,"495d77")
	box(356,-26,28,17,"32475e")
	box(357,-25,26,15,"466a82")
	for p in [[363,-18,"85b5bd"],[374,-20,"7289ae"],[379,-15,"bb92ae"],[369,-15,"93aecc"]]:
		box(p[0]-4,p[1]-4,8,7,p[2])
		edge([p[0]-3,p[1]],[p[0],p[1]-2],"dafffa99")
	for i in [0,3,12]:
		edge([358+i,-12],[370+i,-24],"e6fffe65",2 if i==0 else 1)
	r(356,-27,28,1,"e2faff")
	box(362,-31,16,4,"8098a7")
	r(364,-30,12,2,"46556b")
	r(364,-28,12,1,"f1ffff")
	for x in [355,378]:
		box(x,-7,7,4,"768394")
		r(x+1,-6,5,1,"f8feef")
	wood(392,-41,50,40)
	# Slatted basket with folded towels, detergent and cap.
	box(394,-39,29,32,"965b4c")
	box(395,-38,27,29,"e5b181")
	box(396,-37,25,27,"88504e")
	for i in 3:
		var y := -36+i*8
		box(397,y,23,9,["df99ac","a9ddd8","ffd691"][i])
		r(398,y,20,1,"fffffaa0")
		r(400,y+1,1,6,IVORY)
		r(402,y+1,.5,6,IVORY)
		r(398,y+6,21,1,"89586880")
		r(411,y+7,5,1,IVORY)
	for i in 6:r(396+i*4,-10,2,2,"ffdbac")
	box(425,-36,13,17,INK)
	box(426,-35,11,15,"79cace")
	box(428,-26,7,4,"3e757f")
	dot(431,-31,4.1,IVORY)
	dot(431,-31,3,"489eac")
	jar(431,-12,"d795c0")
	# A separate WC bay, open on the left.
	r(453,-65,67,6,"4e596f")
	r(454,-64,66,3,"e4f1eb")
	box(503,-46,15,37,"59677d")
	box(504,-45,13,35,"d7e7ed")
	box(505,-44,10,32,"fffef0")
	dot(510,-28,3,"8ba4b5")
	dot(510,-28,2,"edf6f7")
	r(510,-30,1,4,"8ba4b5")
	for layer in [[14,"637a94"],[13,"d2e0e7"],[12,"fffefa"],[9,"9eb7c2"],[8,"dfeded"],[5,"a4d1e1"]]:
		var radius = layer[0]
		dot(486,-28,radius,layer[1])
		box(486,-28-radius,roundi(1.33*radius),2*radius,layer[1])
	for y in [-38,-21]: r(500,y,3,3,"95a6b6")
	r(478,-34,4,1,"ffffff")
	r(343,-88,2,60,"9bc4cd")
	r(341,-88,2,60,"fffdf1")
	r(331,-88,3,59,"808297")
	for y in [-85,-34]: r(330,y,16,2,"d3e5df")
	glass(351,-155,88)

func kitchen():
	# The counter turns at the window, leaving the outside of the dining table clear.
	wood(731,116,105,38)
	wood(798,151,38,145)
	r(735,120,97,29,"e3b698")
	r(802,146,30,143,"e3b698")
	# The bread basket rests on the fridge, behind the door handles.
	box(733,117,48,37,INK)
	box(734,118,46,34,"8497af")
	box(735,119,44,30,"c5d8e3")
	for x in range(740,776,3): r(x,120,1,4,"6a859e")
	r(757,149,1,5,"596680")
	for x in [742,762]: box(x,152,11,3,"47576b")
	box(739,126,25,19,"956552")
	box(740,127,23,17,"d79c65")
	box(742,129,19,13,"996147")
	for x in range(742,762,4): r(x,142,2,2,"ffe4aa")
	for y in [132,138]:
		box(743,y-3,16,6,"e89e52")
		for x in [746,750,754]: edge([x,y+1],[x+2,y-2],"ffe2a1",1.5)
	jar(771,137,"eca9ad")
	# Sink and drying rack.
	box(800,158,34,49,"735469")
	box(801,159,32,47,"edf1db")
	box(803,161,27,44,"6e96a3")
	box(805,164,23,39,"90b9bf")
	dot(814,182,3,"547488")
	dot(814,182,1.4,"d2e0d9")
	box(820,178,15,7,INK)
	r(821,179,12,5,"becdd0")
	r(822,179,11,1,IVORY)
	# Hob and a saucepan with its handle turned inward.
	box(801,232,32,54,"45374a")
	box(803,234,28,50,"514e63")
	for y in [247,271]:
		dot(817,y,11,"211f39")
		dot(817,y,9,"79829a")
		dot(817,y,7,"37354b")
		dot(817,y,5,"1f1b2a")
	box(815,222,4,18,INK)
	dot(817,247,12,INK)
	dot(817,247,11,"cf7173")
	dot(817,247,9,"ffe4bd")
	dot(817,247,7,"df914f")
	for i in 6:
		var v = Vector2.from_angle(float(i))*4
		dot(817+v.x,247+v.y,2,IVORY if i%2 else "80ae63")
	for i in 3: fruit(807+9*i,215,PALETTE[i*2])
	flowers(815,135)
	# Woven anti-slip mat.
	box(763,173,29,103,"87615c")
	box(764,174,27,101,"ce8377")
	for y in range(177,275,6):r(765,y,25,1,"ffd19c")
	draw_set_transform(Vector2(850,161),PI/2)
	glass(0,0,111)
	draw_set_transform(Vector2.ZERO)
	glass(668,359,78,-1)

func entry_and_bay():
	totes()
	# The chest opens toward the living room.
	storage()
	# Entrance runner, paired slippers and a shallow shoe cabinet.
	box(516,371,82,67,"b26e68")
	box(519,374,76,61,"ffd299")
	box(521,376,72,57,"cd816c")
	for y in [378,429]:r(524,y,66,1,"f8c385")
	for x in range(525,588,4): r(x,383,1,42,"8b504438")
	# Two paw prints in the woven doormat.
	for s in [-1,1]:
		draw_set_transform(Vector2(557+s*12,404+s*5),s*.24)
		for i in [-1,0,1]: dot(i*3,4-abs(i),3.5,"ffe09f")
		for i in [-6,-2,2,6]: dot(i,-7+abs(i)*.6,1.8,"ffe09f")
		draw_set_transform(Vector2.ZERO)
	sneakers(501,388,"d9959c")
	sneakers(501,411,"708cad")
	wood(460,350,28,76)
	for i in 3:
		var y := 353+i*24
		if shoes_open:
			box(464,y+2,21,18,"654252")
			for j in 2:
				var v := y+4+j*8
				box(466,v,16,7,"ffead0")
				box(467,v,10,6,["7d87aa","c96374","72ab9b"][i])
				r(472,v+1,1,4,IVORY)
				r(474,v+1,1,4,IVORY)
		else:
			r(482,y,4,22,"b16b56")
			r(483,y,2,21,"f5bd8a")
			r(485,y+7,3,8,INK)
			r(486,y+8,2,6,GOLD)
	if not shoes_open:
		# A key dish, mail and a sprig on the console top.
		flowers(472,362)
		box(465,379,15,20,"c47a69")
		box(466,378,13,19,"fff2e3")
		r(467,381,3,4,"e0a194")
		r(473,387,1,7,"bc7c6a")
		r(475,387,1,5,"bc7c6a")
		dot(473,411,8,"945954")
		dot(473,410,7,"fff5bc")
		dot(473,410,6,"8fb6a9")
		draw_arc(Vector2(471,407),2.5,0,TAU,12,Color(INK),1.5)
		edge([472,409],[476,414],"6a4954",2)
		r(473,413,2,2,GOLD)

func hanging_closet():
	draw_set_transform(Vector2(COAT_CLOSET.position.x,COAT_CLOSET.end.y)*2,-PI/2)
	wood(0,0,62,40)
	for i in 2:
		var x := 2+i*29
		pillow(x,2,28,35,"905466","ffe2ba")
		if coat_open:
			r(x+2,4,24,31,"614854")
			r(x+2,18,24,2,"efc289")
			for j in 3:
				var u := x+6+j*7
				var shade = ["8cb8c8","e7a6b9","bc9cd6"][(i+j)%3]
				box(u-3,6,7,27,INK)
				box(u-2,7,5,25,shade)
				r(u-1,8,1,21,"ffffff78")
				dot(u,19,3.5,EDGE)
				dot(u,19,2.5,IVORY)
				dot(u,19,1.5,INK)
				r(u,18,4,1,"f9bf75")
		else:
			box(x+4,6,20,27,"deb081")
			box(x+5,7,18,25,"ffebc7")
			r(x+8,1,12,4,INK)
			r(x+9,2,10,2,GOLD)

	if not coat_open:
		# Folded linen with an embroidered hem.
		pillow(7,9,17,20,"b76c7a","f8bbbb")
		pillow(9,7,16,19,"bb758d","ffe2d6")
		r(11,20,12,2,"e695ac")
		r(11,23,12,1,"e695ac")
		ribbon(44,18,"d87f9b")
	draw_set_transform(Vector2.ZERO)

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
	var x := int(point.x*2)
	var y := int(point.y*2)
	# The mounts sit on a timber rail. Stud count follows the low-to-high order.
	var width := 4*STEP+24
	box(x-12,y-19,width,18,"572f4670")
	box(x-12,y-21,width,16,"653349")
	box(x-11,y-20,width-2,14,"b56f58")
	box(x-10,y-19,width-4,10,"efa978")
	r(x-9,y-19,width-6,1,"ffe2a2")
	r(x-10,y-10,width-4,1,"cb8768")
	for u in [x-11,x+width-17]:
		box(u,y-20,4,14,"975443")
		r(u+1,y-19,2,11,GOLD)
		r(u+1,y-18,1,6,IVORY)
	for i in 3:
		var u := x+i*STEP*2
		box(u-7,y-18,14,12,"885053")
		box(u-6,y-17,12,10,"533f50")
		for j in i+1:
			var pin := u+4*j-2*i
			dot(pin,y-14,1.6,GOLD)
			dot(pin-.4,y-14.4,.7,IVORY)
		if rack:
			# Two facing padded jaws with a brass thumb screw.
			box(u-9,y-10,18,8,"57364a")
			box(u-8,y-9,16,6,"b68669")
			r(u-6,y-7,12,2,"66495b")
			for side in [-1,1]:
				var k: int = u+side*5
				box(k-3,y-6,7,12,SHADOW)
				box(k-3,y-8,6,11,"392d45")
				box(k-2,y-7,4,9,"779097")
				r(k-2,y-7,3,2,"e3eee3")
				r(k-1-2*side,y-3,2,5,"a85959")
				r(k-1,y-5,1,6,"adbdb9")
			r(u+8,y-6,3,2,GOLD)
			box(u+10,y-8,2,6,EDGE)
			r(u+10,y-7,1,4,IVORY)
		else:
			box(u-5,y-11,10,10,"713e40")
			box(u-4,y-10,8,9,"d38649")
			r(u-3,y-9,6,2,"ffe4a1")
			r(u-2,y-8,4,8,GOLD)
			r(u-1,y-8,1,6,IVORY)

func duvet():
	for col in 66:
		var x := 1+col
		var crease := sin(.27*col)+.6*sin(.64*col)
		var top := 30+floori(1.5*sin(.105*col)+crease*.6)
		var end := 121+floori(1.2*crease)
		var fold := top+10+floori(1.4*sin(.18*col))
		var side := mini(col,65-col)
		r(x,top-1,1,end-top+4,"653e65")
		r(x,top,1,end-top,"8f70a9")
		if side<1: continue
		r(x,top,1,end-top-2,"b89add" if side>3 else "9f7ebe")
		r(x,fold,1,end-fold-8,"d9bef3" if side>5 else "c1a3dd")
		if side==4:r(x,fold,1,end-fold-6,"efdaff")
		r(x,fold,1,3,"73488360")
		r(x,top,1,fold-top,"e6aeb9")
		r(x,top+1,1,fold-top-4,"fff2df")
		r(x,top+1,1,1,"fffef4")
		r(x,fold-4,1,1,"f7b8ae")
		r(x,end-5,1,1,"e7caf8")
		if col%4<2:r(x,end-3,1,.5,"ffecd9")
	for i in 4:
		for j in 4:
			var x := 10+(i%3)*4+j*14
			var y := 48+i*15+j%2*3
			if x>57 or (i==1 and j==3): continue
			edge([x+1,y+1],[x+4,y+3],"7fa2a4",1.6)
			edge([x+3,y+2],[x+5,y],"689797",1.4)
			for d in 5:
				var petal = Vector2.from_angle(d*TAU/5)*2.0
				dot(x+petal.x,y+petal.y,1.6,"fff2d5" if (i+j)%2 else "f792a6")
			dot(x,y,1.5,"ffba54")
	for t in [[3,60,7,4],[4,79,10,-4],[9,117,6,-9],[21,118,3,-7],[41,118,-4,-10],[58,118,-6,-7],[64,97,-7,-4],[64,46,-6,5]]:
		var p := Vector2(t[0],t[1])
		var q := p+Vector2(t[2],t[3])
		draw_colored_polygon([p,p+Vector2(2,2),q],Color("8562a18a"))
		draw_line(p-Vector2(0,1),q,Color("f9e9ffb0"),1)

func bedroom():
	draw_set_transform(RUG*2,0,Vector2.ONE*RUG_SCALE)
	star_rug(0,0)
	draw_set_transform(Vector2.ZERO)
	# Low-pile bedside runner and two rows of short fringe.
	for y in [62,122]:
		for x in range(92,122,3):
			r(x,y,1.5,4,"ecc499")
	box(90,65,34,58,"b57b69")
	box(91,66,32,56,"fff0cc")
	box(93,68,28,52,"d79594")
	box(94,69,26,50,"ffe2be")
	for y in range(72,118,4):
		r(95,y,24,1,"ecb998")
	for x in [97,116]:
		r(x,70,1,48,"fff9da")
	sleep_corner()
	study()
	vanity()
	rail(HOOK,false)
	rail(RACK,true)
	hanging_closet()
	wardrobe()

func sleep_corner():
	var origin := BED.position*2
	wood(origin.x,origin.y,BED.size.x*2,BED.size.y*2)
	draw_set_transform(origin)
	pillow(3,5,62,119,"cda7be","ffece4")
	pillow(8,8,52,22,"c99292","fff1df")
	for x in [12,55]: r(x,11,1,14,"e8b7b2")
	draw_set_transform(origin+Vector2(42,23),.11)
	pillow(-13,-8,27,16,"ac7193","fca8ba")
	ribbon(0,0,"d85d84")
	draw_set_transform(origin+Vector2(16,23),-.42,Vector2.ONE*.91)
	rabbit(0,0)
	draw_set_transform(origin)
	duvet()
	draw_set_transform(origin+Vector2(51,61),-.26)
	phone(-4,-8)
	draw_set_transform(origin)
	# A folded knitted throw across the foot of the bed.
	box(1,94,66,20,"79557185")
	box(1,92,66,19,"915875")
	box(2,93,64,16,"cf7b92")
	r(3,94,62,13,"ef9fa7")
	for x in range(4,64,4):
		r(x,109,2,3+x%3,"ffe2ce")
		r(x,94,2,13,"ffdcb751")
	for y in [95,105]: r(3,y,62,1,IVORY)
	for x in range(7,64,9):
		edge([x-4,99],[x,102],"bd697e",1.5)
		edge([x,102],[x+4,99],"fff0ce",1.5)
	draw_set_transform(Vector2.ZERO)
	wood(NIGHTSTAND.position.x*2,NIGHTSTAND.position.y*2,26,30)
	lamp(98,36)
	box(93,46,12,4,EDGE)
	r(94,47,10,1,GOLD)
	sconce(51,16)
	draw_set_transform(Vector2(99,111),.11,Vector2.ONE*.87)
	sneakers(0,0,"ec92a2")
	draw_set_transform(Vector2.ZERO)

func wardrobe():
	var a := WARDROBE.position * 2
	wood(a.x,a.y,WARDROBE.size.x*2,WARDROBE.size.y*2)
	for i in 3:
		var y := int(a.y)+3+i*36
		r(208,y,4,34,"884e48")
		r(209,y,2,33,"ecb687")
		box(205,y+9,4,14,INK)
		r(206,y+10,2,11,GOLD)
		if closet_open:
			box(211,y,35,34,EDGE)
			r(212,y+1,33,32,"6d4959")
			for k in 2:
				var shade = ["e393b2","ad99d2","98d1c1","f6c281"][(i+k)%4]
				var v := y+2+k*15
				box(214,v+1,29,14,"402d49")
				box(215,v,27,14,shade)
				for side in [-1,1]:
					var u = 228+side*10
					edge([u,v+2],[u-side*2,v+11],"73395661",2)
					edge([u+1,v+2],[u-side*2+1,v+11],"ffefdeb0")
				draw_arc(Vector2(228,v),4,0,PI,10,Color(IVORY),1.5)
				if k==0: star(233,v+7,2,IVORY)
				else: r(218,v+10,20,1,IVORY)
	if closet_open: return
	for x in [214,243]:
		r(x,214,1,104,"a465545e")
		r(x+1,214,1,104,"ffe3ac")
	plant(229,230,.78)
	for n in 2:
		draw_set_transform(Vector2(224+10*n,264-5*n),-1.76+n*.4)
		photo(-6,-7,2-n)
	draw_set_transform(Vector2.ZERO)
	book(217,298,20,"be7688",-.19)
	book(221,293,18,"66939f",.09)

func study():
	# One continuous worktop, with the tools at the near edge.
	wood(16,222,28,86)
	wood(16,304,128,54)
	r(18,300,24,9,"f3bd8e")
	r(18,302,24,1,"ffdea6")
	upright_books(21,227)
	# A loose cable trails onto the wood beside the folded set.
	draw_polyline(PackedVector2Array([Vector2(29,268),Vector2(22,265),Vector2(19,269),Vector2(19,288),Vector2(24,294),Vector2(32,294)]),Color(EDGE),1)
	r(31,293,5,2,INK)
	r(36,293,2,1,GOLD)
	folded_headphones(Vector2(31,277))
	lamp(30,337)
	draw_set_transform(Vector2(28,311),-1.66,Vector2.ONE*.82)
	notebook(-12,-8)
	draw_set_transform(Vector2.ZERO)
	box(78,306,60,22,"805565")
	box(79,307,58,20,"765c70")
	for x in range(81,136,4):
		for y in [308,325]: r(x,y,2,.5,"edb28a")
	r(108,308,1,17,"54405c")
	# Laptop, screen hinged along the window side.
	box(49,331,48,22,INK)
	box(50,332,46,20,"d58099")
	r(51,333,44,17,"ffc6d1")
	box(67,333,13,5,"b86b87")
	r(68,334,11,3,"f9aec6")
	box(54,339,38,11,"925477")
	for i in 3:
		for j in 10:
			r(55+3.6*j,340+3*i,3,2.2,"ffc4c4" if j==0 or j==9 else "ffece0")
	box(48,349,50,6,INK)
	r(50,350,46,2,"8dd9e9")
	r(52,350,18,1,"dfffff")
	box(101,337,6,9,EDGE)
	box(102,337,4,7,IVORY)
	r(103,341,1,2,"cb7790")
	plant(129,342,.65,1)
	grimoire(BOOK,PI)

func storage():
	draw_set_transform(STORAGE.end*2,PI)
	var lid := Rect2i(Vector2i.ZERO,STORAGE.size*2)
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
	draw_set_transform(Vector2.ZERO)

func living():
	record_console()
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
		box(336+n,65+n,124-2*n,180-2*n,["60858c","fff0c9","529493","78b2ac"][i])
	for x in range(338,460,6):
		r(x,61,2,5,IVORY)
		r(x,244,2,5,IVORY)
	for x in [350,446]:
		for y in range(88,217,12):
			edge([x,y-6],[x-4,y],"dfedc298")
			edge([x-4,y],[x,y+6],"dfedc298")
			edge([x,y-6],[x+4,y],"dfedc298")
			edge([x+4,y],[x,y+6],"dfedc298")
			dot(x,y,1.4,"ffedb6")
	for x in range(357,441,4):r(x,80,1,141,"34627716")
	wood(364,138,68,40)
	book(373,153,21,"ba6b90",.13)
	cup(416,164)
	plant(411,150,.48)
	shadow(328,222,140,54)
	box(328,222,140,54,INK)
	box(329,223,138,52,"be715d")
	for i in 3:
		var x := 341+i*38
		box(x,223,38,40,"a85e54")
		pillow(x,223,38,38,"d88063","ffbf88")
		r(x+3,250,32,7,"b8644936")
		r(x+2,255,34,3,"9d503653")
	for x in [328,454]:
		pillow(x,222,14,54,"b15c56","f59e74")
		r(x+4,228,1,35,"ffe2ac")
		r(x+10,230,1,31,"ac5d4966")
	# Continuous upholstered back and two loose cushions tucked into the corners.
	pillow(337,257,122,19,"aa5150","ed8c65")
	r(344,261,108,1,"ffcb90")
	for x in [379,417]:
		r(x,259,1,13,"b05b4d")
		r(x+1,260,1,11,"ffd3a3")
	for side in [-1,1]:
		draw_set_transform(Vector2(398+side*43,246),side*.19)
		box(-10,-8,24,23,"63384854")
		pillow(-11,-11,23,23,"418585","81c5bb" if side==1 else "f7c9a2")
		if side==1:
			for i in range(-7,8,4):
				r(i,-8,1,16,"e8fff2af")
				r(-8,i,16,1,"e8fff2af")
		else:
			for i in 6:
				var v = Vector2.from_angle(i*TAU/6)*4.4
				dot(v.x,v.y,2.8,"ee8982")
			dot(0,0,3,"fff1ae")
		draw_set_transform(Vector2.ZERO)
	plush_cat(400,239)
	# Two controllers, a console dock, and a remote beside the magazines.
	box(393,148,10,20,"705070")
	r(394,149,8,17,"3c354b")
	dot(398,153,2,"e99481")
	for i in 3: r(395,158+2*i,6,1,"c4adbc")
	r(391,45,17,6,INK)
	r(392,46,3,4,"ea6d73")
	r(404,46,3,4,"70bcc3")
	for u in [362,422]:
		box(u,46,14,6,INK)
		box(u+1,46,12,4,"b6d1db" if u==362 else "ebb0bc")
		r(u+3,47,3,1,INK)
		r(u+4,46,1,3,INK)
		dot(u+10,48,1,INK)
	draw_set_transform(Vector2(383,165),.13,Vector2.ONE*.72)
	notebook(-13,-9)
	draw_set_transform(Vector2.ZERO)
	cup(375,147,"f698a7")
	for x in [346,449]:sconce(x,16)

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
	dot(634,256,13,INK)
	dot(634,256,11,IVORY)
	# Breakfast bar, jars, tea tray and a small toaster.
	jar(588,128,"e08b73")
	jar(651,130,"7aa38a")
	box(708,121,20,25,INK)
	box(709,122,18,22,"be7165")
	box(710,122,16,18,"fcad89")
	for u in [713,720]:
		box(u,124,5,14,INK)
		r(u+1,126,3,10,"ffc480")
	r(713,142,8,1.5,IVORY)
	for x in [604,719]:sconce(x,110)
	# Mismatched place settings for four.
	for i in 4:
		var x := 611 + i%2*46
		var y := 224 if i<2 else 288
		var side := -1 if i%2==0 else 1
		var shade = ["db7994","7a98c0","a683b9","69aea5"][i]
		# Local north points towards the centre of the table.
		draw_set_transform(Vector2(x,y),-side*PI/2)
		box(-15,-12,30,24,"96546962")
		box(-15,-13,30,24,shade)
		box(-14,-12,28,22,"f9eed6")
		for u in [-13,12]:r(u,-11,1,20,shade)
		dot(0,0,9,"b99e92")
		dot(0,-1,9,IVORY)
		dot(0,-1,7,shade)
		dot(0,-1,6,IVORY)
		pastry(0,-2,i)
		r(-11,-5,1,12,"786877")
		for k in [-1,0,1]:r(-11+k,-8,.5,4,"968c88")
		r(10,-8,1.5,15,"736880")
		r(9,-7,1,7,"aaa2a3")
		r(10,0,1,7,"cb8057")
		cup(19,-4,shade)
		draw_set_transform(Vector2.ZERO)
	fruit(633,251,"ef6a69")
	fruit(640,257,"f2b142")
	fruit(630,260,"acd467")
	flowers(634,301)

func vanity():
	var a := VANITY.position*2
	wood(a.x,a.y,VANITY.size.x*2,VANITY.size.y*2)
	draw_set_transform(a)
	# Only the back edge and the hinges of the upright mirror show from above.
	box(8,24,46,10,"a16468")
	box(9,25,44,8,"ffdbbb")
	box(10,27,42,6,INK)
	r(11,28,40,2,"8bc1d0")
	r(12,28,12,1,"efffff")
	r(29,28,7,1,"efffff")
	r(11,30,40,2,GOLD)
	for x in [10,52]:
		dot(x,29,3,EDGE)
		dot(x,29,2,GOLD)
		dot(x-.5,28.5,1,IVORY)
	for x in range(16,49,5):
		dot(x,26,1.4,"fff5cd")
		glow(x,25,5,"ffcf82",.13)
	box(18,4,26,18,"ce8c8c")
	box(19,5,24,16,"ffdecb")
	box(29,10,13,10,"774459")
	box(30,11,11,8,"ffdea4")
	for j in 6:
		r(31+j%3*3,12+floor(j/3)*3,2.5,2.5,["985362","ee8a92","bc7496","f8c4c4","bc654d","9e6b4a"][j])
	for y in [9,17]:
		dot(23,y,4.8,"8e5363")
		dot(23,y,4.1,"ffdfac")
		dot(23,y,3.3,"aedbec" if y==17 else "ea8388")
	edge([21,18],[24,15],"fffeff")
	edge([30,6],[40,8],"a46552",1.5)
	flowers(10,15)
	jar(51,16,"c177ac")
	draw_set_transform(Vector2.ZERO)

func record_console():
	var a := RECORDS.position*2
	wood(a.x,a.y,26,62)
	box(a.x+2,a.y+4,22,26,INK)
	box(a.x+3,a.y+5,20,24,"c87d62")
	var p := a + Vector2(12,16)
	for i in [[9,INK],[7,"615575"],[6,"39334e"],[4,"252339"],[3,"f2a0a0"],[1,IVORY]]:
		dot(p.x,p.y,i[0],i[1])
	draw_arc(p,6.5,3.3,4.6,8,Color("a3b7ce"),1)
	dot(a.x+21,a.y+25,2,INK)
	edge([a.x+21,a.y+25],[a.x+17,a.y+14],IVORY,1)
	# Vinyl peeking out from a pair of flat sleeves.
	draw_set_transform(a+Vector2(13,45),.12)
	box(-10,-11,20,21,"945567")
	r(-9,-10,18,19,"f3b767")
	draw_set_transform(a+Vector2(13,46),-.12)
	for layer in [[9,INK],[7,"514762"],[6,"242239"],[3,"e38391"],[1,IVORY]]:
		dot(0,4,layer[0],layer[1])
	draw_arc(Vector2(0,4),7,.4,1.4,8,Color("9fadc7"),1)
	r(-10,-11,20,15,INK)
	r(-9,-10,18,13,"6277a2")
	dot(2,-5,4,"ffbe7e")
	r(-9,-4,18,7,"a5d5d4")
	for j in 3: r(-3+j,-3+j*2,10-j*3,1,"fff2c0")
	draw_set_transform(Vector2.ZERO)

func totes():
	var at := TOTE_RACK.position*2
	wood(at.x,at.y,26,40)
	for i in 2:
		draw_set_transform(at+Vector2(13,11+i*18),-.09 if i else .11)
		box(-11,-6,22,13,INK)
		box(-10,-5,20,11,["91b8ba","f9dda5"][i])
		box(-9,-4,18,9,EDGE)
		box(-8,-3,16,7,"58364a")
		r(-7,-2,8,5,["f5c290","97c7cc"][i])
		r(-5,-2,1,5,IVORY)
		r(-2,-2,1,5,IVORY)
		dot(5,0,3,IVORY)
		dot(5,0,2,"ca6383")
		for side in [-1,1]:
			var loop := PackedVector2Array([Vector2(-5,5*side),Vector2(-4,8*side),Vector2(4,8*side),Vector2(5,5*side)])
			draw_polyline(loop,Color(INK),2.5)
			draw_polyline(loop,Color("ca8969"),1)
			for x in [-5,5]: dot(x,5*side,1,GOLD)
	draw_set_transform(Vector2.ZERO)

func training():
	for row in 4:
		for col in 4:
			var x := int(POST.x*2)+(col-2)*int(MAT_HALF_SIZE)
			var y := int(POST.y*2)+(row-2)*int(MAT_HALF_SIZE)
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
	# Only the rolled edges show above the rim of the basket.
	box(540,-98,26,24,INK)
	box(541,-97,24,22,"e9ba86")
	box(542,-96,22,20,"764755")
	for i in 4:
		var center := Vector2(547.5+11*(i%2),-91+10*(i/2))
		dot(center.x,center.y,5.5,INK)
		dot(center.x,center.y,4.5,["8dcfca","ef997e","dfadcf","8cb6e6"][i])
		var curl := PackedVector2Array()
		for j in 23:
			curl.append(center+Vector2.from_angle(i+j*.42)*(.45+j*.16))
		draw_polyline(curl,Color("564465"),1)
		draw_arc(center,4,3.5,4.9,8,Color(IVORY),1)
	glass(599,-115,96)
	plant(730,78,.68)
	var corner = TRAINING_RACK.position*2
	wood(corner.x,corner.y,24,62)
	for i in 3:
		var y = corner.y+8+i*13
		r(724,y,16,3,"524968")
		r(724,y+.5,16,1,IVORY)
		for u in [730,732,734]: r(u,y,1,3,"887886")
		for x in [724,735]:
			box(x-1,y-2,7,7,"623e4f")
			box(x,y-4,5,11,INK)
			box(x+1,y-3,3,8,PALETTE[i])
			r(x+1,y-3,1,6,IVORY)
			r(x+1,y+3,3,1,"33274466")
	jar(729,30,"82d7ce")
	jar(738,30,"e79293")
	var desk := Rect2i(PRACTICE_DESK.position*2,PRACTICE_DESK.size*2)
	wood(desk.position.x,desk.position.y,desk.size.x,desk.size.y)
	lamp(desk.end.x-15,desk.position.y+16)
	grimoire(PRACTICE_BOOK,PI/2)

func _draw():
	random.seed = 4613
	shell()
	washroom()
	kitchen()
	training()
	bedroom()
	living()
	dining()
	entry_and_bay()
	for i in PLANTS.size():
		var at: Vector2 = PLANTS[i]*2
		plant(at.x,at.y,1,i%3)
	for at in SEATS:
		var p = at*2
		if at == VANITY_STOOL:
			dot(p.x+1,p.y+3,13,SHADOW)
			for layer in [[13,INK],[12,"ce836c"],[11,"ffc883"],[10,"b6587e"],[9,"f59bb2"],[7,"ffbfd0"]]:
				dot(p.x,p.y,layer[0],layer[1])
			for i in 8:
				var q: Vector2 = p+Vector2.from_angle(i*PI/4)*7
				dot(q.x,q.y,.9,"df869d")
			dot(p.x,p.y,2,"d26f88")
			dot(p.x,p.y-1,1.5,IVORY)
			continue
		var study_chair := not MEALS.has_point(at)
		shadow(p.x-13,p.y-13,26,26)
		pillow(p.x-13,p.y-13,26,26,"995f66","e7ab80")
		pillow(p.x-11,p.y-11,22,22,"bb8491" if study_chair else "5a8b82","ffc6d2" if study_chair else "9ed0ba")
		# The back rail curves around the outer edge of each seat.
		var angle := 0.0 if study_chair else (-PI/2 if at.x < DINING.get_center().x else PI/2)
		draw_set_transform(p,angle)
		for u in [-6,6]:
			for v in [-5,5]:
				dot(u,v,1.2,"66355844")
				r(u-1,v-1,1.5,.7,"fff5d1da")
		for side in [-1,1]:
			box(side*11-2,-12,4,8,INK)
			r(side*11-1,-10,2,5,GOLD)
		for j in range(-13,14):
			var y := -16+floori(j*j/38.0)
			r(j,y,1,6,INK)
			if abs(j)<13:
				r(j,y+1,1,4,"df959c" if study_chair else "c57854")
				r(j,y+1,1,1,"ffe1a3")
				r(j,y+4,1,1,"925253")
		draw_set_transform(Vector2.ZERO)
	hall()
