extends SceneTree
# Run with a rendering device. Output uses the original atlas sizes, margins and UVs.
const ART := "res://factory/art/"
const OUT := ART+"pearl/"
var panel:=SubViewport.new()
var sprite:=Sprite2D.new()
var mat:=ShaderMaterial.new()
var raw:Dictionary={}
var requested:PackedStringArray
func source(path:String)->Image:
	if not raw.has(path):
		var file:=path if path.begins_with("res://") else ART+path
		var image:=Image.load_from_file(ProjectSettings.globalize_path(file))
		image.convert(Image.FORMAT_RGBA8)
		raw[path]=image
	return raw[path]

func render(input:Image,kind:int,origin:=Vector2.ZERO,red:Image=null,black:Image=null,head:=0.0)->Image:
	panel.size=input.get_size()
	sprite.texture=ImageTexture.create_from_image(input)
	mat.set_shader_parameter("kind",kind)
	mat.set_shader_parameter("dims",Vector2(input.get_size()))
	mat.set_shader_parameter("origin",origin)
	mat.set_shader_parameter("head",head)
	mat.set_shader_parameter("red",ImageTexture.create_from_image(red) if red else sprite.texture)
	mat.set_shader_parameter("black",ImageTexture.create_from_image(black) if black else sprite.texture)
	panel.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	return panel.get_texture().get_image()

func write(file:String,im:Image,original:=false):
	if file.begins_with("portrait_high_heels") or file=="portrait_ankle_shackles.png":
		restore_shoe_glints(im,file=="portrait_ankle_shackles.png")
	elif file=="portrait_rope_legs.png":
		for col in 3: shoe_glints(im,Rect2i(288+662*col,1694,17,15))
	var dir:=ART+"reserve/pearl/" if file.begins_with("reserve/") else OUT
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var dest:=ART+file if original else dir+file.get_file().get_basename()+".png"
	var err:=im.save_png(dest)
	if err!=OK: push_error(dest); quit(1)
	print(dest," ",im.get_size())

func _initialize():
	requested=OS.get_cmdline_user_args()
	run.call_deferred()

func want(file:String)->bool:
	return requested.is_empty() or file.get_file().get_basename() in requested

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var shader:=Shader.new()
	shader.code=FileAccess.get_file_as_string("res://art_source/pearl.gdshader")
	mat.shader=shader
	panel.transparent_bg=true
	root.add_child(panel)
	sprite.centered=false
	sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.material=mat
	panel.add_child(sprite)
	var base:=ImageTexture.create_from_image(source("hero_base.png"))
	mat.set_shader_parameter("cutout",base)
	mat.set_shader_parameter("garment",ImageTexture.create_from_image(straps()))
	for index in 2:
		var name:String=["hero_base.png","hero_unbound.png"][index]
		if want(name):
			mat.set_shader_parameter("cutout",ImageTexture.create_from_image(source(name)))
			write(name,await render(source(name),index))
	mat.set_shader_parameter("cutout",base)
	mat.set_shader_parameter("standing_white",ImageTexture.create_from_image(source("pearl/hero_base.png")))
	for ext in ["","_black","_navy"]:
		var path:String="portrait_legs"+ext+".png"
		if want(path): write(path,await render(source(path),9,Vector2(0,1184),source("portrait_legs.png")))
	if want("portrait_toe_cuffs"):
		# The silver insert uses the last 106 rows of the same registered leg plate.
		write("portrait_toe_cuffs.png",await render(source("portrait_toe_cuffs.png"),9,Vector2(0,2304)))
	await upper()
	for item in [["portrait_rope_front",10],["portrait_rope_legs",11],["portrait_rope_crotch",12],["portrait_ankle_shackles",15],["portrait_spread_feet",16],
		["title_character",17],["portrait_rope_back_japanese",18,428],["portrait_rope_back_straight",18,425],["portrait_rope_back_prayer",18,484],
		["qte/arm_atlas",20],["qte/armbinder_atlas",21],["qte/armbinder_leather",31],["qte/fall_atlas",22],["qte/leg_atlas",23],["qte/raised_feet",24],["qte/recline_atlas",25],["qte/rope_climax_atlas",26],["qte/unbound_atlas",27],
		["garter_back_arms",28],["garter_front_arms",28,1]]:
		var file:String=item[0]+(".webp" if item[1] in [20,21,22,23,25] else ".png")
		if not want(file): continue
		if item[1] in [11,15]: footwear_mask(item[1])
		if item[1]==11:
			mat.set_shader_parameter("spread_reference",ImageTexture.create_from_image(source("portrait_ankle_cuffs.png")))
		if item[1]==17: mat.set_shader_parameter("garment",ImageTexture.create_from_image(cover_mask()))
		if item[1] in [18,20,21,22,23,24,25,26,27,31]: motion_mask(item[2] if item[1]==18 else item[1])
		write(file,await render(source(file),item[1],Vector2.ZERO,null,null,item[2] if item.size()>2 else 0.0))
		raw.erase(file)
	for group in ["portrait_ankle_cuffs","portrait_high_heels"]:
		if not (want(group) or want(group+"_navy")): continue
		footwear_mask(13 if group.ends_with("cuffs") else 14)
		for suffix in [".png","_navy.png"]:
			var name:String=group+suffix
			if want(name):
				write(name,await render(source(name),13 if group.ends_with("cuffs") else 14,Vector2.ZERO,source(group+".png"),source(group+"_navy.png")))
	if want("hero_latex_suit.png"):
		var suit:=source("hero_latex_suit.png")
		mat.set_shader_parameter("cutout",ImageTexture.create_from_image(suit))
		write("hero_latex_suit.png",await render(suit,47))
		mat.set_shader_parameter("cutout",base)
	await reserve()
	print("PEARL_OK")
	quit()

func upper():
	var outputs:Dictionary={}
	var full_mask=mat.get_shader_parameter("garment")
	var harness:=ImageTexture.create_from_image(straps(false))
	var single_mask:=ImageTexture.create_from_image(arm_mask())
	var separate:=ImageTexture.create_from_image(separate_mask())
	for part in [["layers","arms",2,2],["layers","arms",0,3],["layers","arms",1,4],["chest","chest",1,5],["chest","chest",0,6],["layers","belt",0,7],["layers","belt",1,8],["face","collar",0,29]]:

		mat.set_shader_parameter("garment",harness if part[3]==2 else single_mask if part[3] in [3,4] else (separate if part[3] in [6,7] else full_mask))
		var sheet_ref:SpriteFrames=load(ART+"portrait_"+part[0]+".tres")
		var first:AtlasTexture=sheet_ref.get_frame_texture(part[1],part[2])
		var red_piece:=source("portrait_"+part[0]+".png").get_region(Rect2i(first.region))
		var black:AtlasTexture=sheet_ref.get_frame_texture(part[1]+"_black",part[2])
		var black_piece:=source("portrait_"+part[0]+".png").get_region(Rect2i(black.region))
		for i in 3:
			var stem:String="portrait_"+("navy" if i==2 else part[0])
			var sheet:SpriteFrames=load(ART+stem+".tres")
			var frame:AtlasTexture=sheet.get_frame_texture(part[1]+("_black" if i==1 else ""),part[2])
			var name:=stem+".png"
			var piece:=source(name).get_region(Rect2i(frame.region))

			if not want(name): continue
			if not outputs.has(name): outputs[name]=source(name).duplicate()
			var painted:=await render(piece,part[3],frame.margin.position,red_piece,black_piece)
			outputs[name].blit_rect(painted,Rect2i(Vector2i.ZERO,piece.get_size()),Vector2i(frame.region.position))
	mat.set_shader_parameter("garment",full_mask)
	for f in outputs: write(f,outputs[f])

var mask:Image
const AA=3
func poly(pts:Array, ox:=0,oy:=398, c:=Color.WHITE):
	var p:=PackedVector2Array()
	var lo:=99999
	var hi:=0
	for i in range(0,pts.size(),2):
		var v:=Vector2((pts[i]+ox)*AA,(pts[i+1]+oy)*AA)
		p.append(v)
		lo=mini(lo,int(v.y))
		hi=maxi(hi,int(v.y))
	for y in range(lo,hi):
		var xs: Array[float]=[]
		var a:=p[-1]
		for b in p:
			if (a.y>y+.5)!=(b.y>y+.5):
				xs.append(lerpf(a.x,b.x,(y+.5-a.y)/(b.y-a.y)))
			a=b
		xs.sort()
		for k in range(0,xs.size(),2):
			var x1:=roundi(xs[k])
			mask.fill_rect(Rect2i(x1,y,roundi(xs[k+1])-x1,1),c)
func ring(x,y,rx,ry,ix,iy):
	for j in 2:
		var points:=[]
		for k in 80:
			var a:float=k*TAU/80.
			points.append(x+(ix if j else rx)*cos(a))
			points.append(y+(iy if j else ry)*sin(a))
		poly(points,0,398,Color.BLACK if j else Color.WHITE)
func separate_mask()->Image:
	mask=Image.create(662*AA,2410*AA,false,Image.FORMAT_L8)
	poly([63,86,113,88,214,83,222,80,264,80,274,81,362,74,431,72,426,92,408,99,376,105,339,111,331,122,269,121,261,126,216,127,205,123,105,126,80,121,68,113],105,677)
	poly([38,29,45,14,50,14,60,29,92,56,144,79,182,91,206,98,222,109,216,121,190,120,148,109,103,92,71,74,46,53],102,940)
	poly([243,109,256,98,284,91,319,79,356,62,391,46,410,31,417,14,429,37,419,52,401,67,367,84,325,98,292,109,251,121],102,940)
	ring(334,657,23,23,14,15)
	poly([220,125,247,125,247,167,243,190,232,220,224,220,219,199,217,171],102,940)
	mask.resize(662,2410,Image.INTERPOLATE_LANCZOS)
	return mask

func arm_mask()->Image:
	mask=Image.create(662*AA,2410*AA,false,Image.FORMAT_L8)
	# Single horizontal strap, without the diagonal harness, center ring or shoulder straps.
	poly([74,90,90,81,117,70,152,60,191,53,230,48,269,45,322,44,352,44,358,41,402,44,417,49,421,55,450,62,468,69,479,80,470,109,448,98,415,88,400,86,355,83,350,78,306,77,258,78,218,81,189,85,157,91,128,100,104,111,86,122],59,518)
	poly([684,314,715,321,747,323,770,320,799,311,824,303,864,302,889,311,916,316,944,317,973,312,967,329,914,336,830,339,753,338,716,335,691,328],-487,518)
	mask.resize(662,2410,Image.INTERPOLATE_LANCZOS)
	return mask
func straps(chest_band:=true)->Image:
	mask=Image.create(662*AA,2410*AA,false,Image.FORMAT_L8)
	poly([273,28,297,32,325,34,360,30,371,57,363,63,337,67,304,66,273,60])
	poly([189,187,213,142,237,96,247,77,264,68,274,86,253,107,238,139,214,180])
	poly([245,75,264,66,284,96,316,134,336,154,317,173,279,133,263,115])
	poly([340,155,365,114,382,84,392,55,410,60,405,94,383,127,355,170])
	poly([394,58,410,60,426,67,447,96,469,138,483,151,498,181,476,177,461,155,444,128,420,87])
	poly([134,210,157,196,192,184,231,176,263,171,314,167,322,198,272,201,238,206,198,216,144,242])
	poly([356,164,407,165,415,161,461,163,477,169,479,174,511,185,527,193,537,202,530,230,512,222,476,206,458,203,412,201,410,198,354,196])
	ring(339,176,25.5,29,17.8,20.2)
	poly([332,195,348,196,351,209,351,243,349,292,349,344,355,360,342,361,345,334,343,289,339,249,335,222])
	# Keep the removable horizontal strap out of the vertical strap shadow.
	if chest_band:
		poly([161,364,189,366,235,366,295,364,344,361,392,358,399,354,409,354,412,357,472,355,516,351,531,346,528,374,516,385,496,390,407,395,397,397,370,395,270,401,206,401,186,398,170,391])
	else:
		poly([346,339,351,346,357,357,357,397,340,397,340,360,344,351])
	poly([338,396,355,396,359,415,334,415])
	poly([232,440,262,436,285,431,306,424,338,414,337,442,290,443])
	poly([360,415,382,416,401,424,421,430,449,434,405,440,361,442])
	ring(348,427,22,21,13,13.5)
	poly([202,449,210,446,233,464,257,486,293,512,337,539,322,556,286,535,250,510,217,483,206,470])
	poly([357,540,385,514,413,491,444,463,473,433,488,430,482,450,460,476,420,510,371,556])
	poly([120,599,131,570,154,579,190,581,233,576,282,570,326,558,331,582,306,588,249,600,190,607,152,608])
	poly([366,555,397,561,445,570,490,578,516,576,527,570,538,595,510,603,470,604,402,590,365,581])
	ring(346,560,31,31,22,22)
	poly([334,585,357,588,354,641,350,689,345,728,338,764,325,765,328,742,330,697,330,662])
	var legs:=[
	[12,72,68,60,126,54,210,50,213,47,261,46,265,49,329,50,403,56,463,68,455,104,400,93,341,86,267,86,261,89,216,89,211,87,148,90,91,96,54,104,21,115],
	[55,205,88,195,133,188,176,185,219,185,224,183,273,184,317,186,357,190,391,198,432,211,420,245,383,232,339,224,307,222,274,222,266,224,224,223,220,221,144,224,110,228,81,234,68,240],
	[103,339,130,333,179,326,216,323,222,321,260,321,273,325,320,326,359,331,392,336,382,375,359,368,317,363,271,362,258,365,219,364,169,365,134,370,112,377],
	[119,513,141,525,175,535,205,539,216,539,220,536,261,537,264,539,306,535,344,527,372,516,375,547,356,555,326,562,309,570,264,570,249,573,216,572,184,569,148,561,114,547],
	[107,660,122,667,149,671,194,671,226,668,234,666,267,666,319,666,349,664,381,652,378,681,348,691,318,697,268,697,260,700,230,701,201,699,140,698,112,690],
	[161,888,224,888,231,886,263,887,313,888,308,918,264,920,246,922,164,922],
	[154,1090,172,1082,194,1078,220,1076,228,1074,251,1075,285,1077,307,1081,317,1086,321,1105,249,1100,222,1101,196,1101,152,1107],
	[214,1176,220,1169,231,1166,239,1167,249,1164,259,1166,265,1171,267,1182,254,1178,243,1178,238,1179,228,1178,214,1184]]
	for leg in legs: poly(leg,90,1184)
	mask.resize(662,2410,Image.INTERPOLATE_LANCZOS)
	return mask

func cover_mask()->Image:
	mask=Image.create(494*AA,740*AA,false,Image.FORMAT_L8)
	for shape in [
		[238,198,281,194,294,218,279,209,247,214,260,237,280,315,296,279,310,240,319,242,315,261,286,330,277,333,266,290,255,243,244,217],
		[158,292,174,276,198,281,223,290,255,312,278,332,326,321,353,316,346,335,304,343,271,345,242,326,206,308,180,299,199,342,183,348,164,399,163,380,178,328],
		[164,392,173,375,202,352,202,344,229,337,276,328,339,351,320,386,294,363,277,380,258,370,256,357,207,376,203,370,181,384,162,405],
		[215,382,234,375,277,386,321,389,317,420,290,405,270,402,237,404,216,412],
		[165,441,173,428,203,412,221,408,222,429,188,434],
		[220,429,241,427,269,433,307,437,316,442,311,472,298,460,275,450,250,454,224,466],
		[149,466,158,451,196,456,223,479,230,490,255,486,278,495,320,483,321,502,306,510,300,520,277,509,244,517,225,502,203,484,172,470],
		[238,523,269,530,302,531,296,563,279,551,241,556],
		[276,332,286,332,277,548,266,546,272,413]
	]: poly(shape,0,0)
	mask.resize(1536,2304,Image.INTERPOLATE_LANCZOS)
	return mask


# Motion clips have flattened artwork. Trace the hardware on the original UV islands,
# before deformation, so rivets and laces keep their colour throughout the clip.
func motion_mask(kind:int):
	var area:Rect2i
	match kind:
		428,425,484: area=Rect2i(0,0,1076,900)
		20: area=Rect2i(0,0,560,380)
		26: area=Rect2i(2420,0,420,160)
		21: area=Rect2i(0,510,1070,2640)
		24: area=Rect2i(250,990,485,300)
		27: area=Rect2i(420,530,790,340)
		31: area=Rect2i(0,0,576,352)
		22: area=Rect2i(788,0,275,965)
		23: area=Rect2i(0,0,2008,1100)
		25: area=Rect2i(400,0,630,680)
	mask=Image.create(area.size.x*AA,area.size.y*AA,false,Image.FORMAT_L8)
	match kind:
		428:
			trim([0,0,465,0,465,74,291,74,293,104,178,103,151,96,117,85,0,76],1.,310,365)
			trim([127,396,163,364,208,387,232,383,242,413,235,479,209,503,168,497,133,452],1.,310,365)
			trim([306,410,335,375,361,365,380,377,416,371,436,409,413,469,326,485],1.,310,365)
		484:
			trim([0,0,555,0,555,102,265,78,241,82,226,90,211,100,209,109,190,118,145,121,111,104,0,108],1.,240,394)
			trim([233,362,230,273,240,229,257,197,273,157,312,85,334,68,355,76,360,115,375,168,398,267,387,376,318,377,317,314,301,368],1.,240,394)
		425: trim([0,0,400,0,400,165,300,147,261,137,235,138,209,140,189,146,172,154,160,163,71,150,0,144],1.,367,321)
		20: trim([0,0,560,0,560,320,407,307,382,313,368,304,356,300,345,301,328,307,318,304,292,298,280,298,270,300,260,306,252,314,243,327,233,350,0,350])
		26: trim([182,20,238,0,382,0,370,46,235,104,218,98])
		21:
			glove_trim()
			trim([70,0,434,0,421,129,400,210,353,331,346,384,348,405,336,418,334,474,331,515,343,582,337,634,294,704,233,780,196,718,144,617,140,574,165,484,161,413,135,295,95,184],1.,72,1790)
		24:
			trim([0,0,485,0,485,98,391,99,354,114,255,118,207,137,172,151,155,157,144,162,121,169,80,141,0,150])
			trim([186,147,193,145,199,158,225,178,212,182,191,165])
		27: trim([0,0,790,0,790,120,464,110,458,151,431,139,395,135,368,139,346,149,330,140,308,148,287,165,275,135,194,137,116,124,0,120])
		31:
			trim([32,65,56,52,116,47,174,54,204,70,247,107,267,120,302,125,382,53,438,37,509,28,548,42,524,132,512,192,77,192])
			trim([222,0,264,0,239,21,209,61,188,54,177,46])
			trim([310,0,355,0,399,35,372,51])
			trim([35,192,225,192,216,277,224,352,40,352,45,264])
		22: fall_trim()
		23: seated_trim()
		25: recline_trim()
	mask.resize(area.size.x,area.size.y,Image.INTERPOLATE_LANCZOS)
	mat.set_shader_parameter("garment",ImageTexture.create_from_image(mask))
	mat.set_shader_parameter("trim_rect",Vector4(area.position.x,area.position.y,area.size.x,area.size.y))

func trim(pts:Array,scale:=1.0,ox:=0,oy:=0,c:=Color.WHITE):
	var scaled:=[]
	for v in pts: scaled.append(v*scale)
	poly(scaled,ox,oy,c)

func fall_trim():
	# Draw at twice atlas size to follow the narrow leather edges and buckle pins.
	for pts in [
		[100,0,351,0,307,72,294,99,256,103,214,58,197,53,184,45,163,38,141,35,113,34],
		[196,53,222,51,246,108,259,135,222,143,194,75,143,116,102,191,82,210,101,150,134,102],
		[337,64,363,80,389,110,411,133,439,190,450,227,477,253,453,269,419,209,414,178,385,134,362,85,337,125,329,134,305,126,298,119],
		[58,222,52,179,70,168,100,159,129,144,195,124,244,110,302,128,388,157,437,187,448,235,407,204,368,188,297,182,282,198,275,310,250,310,254,201,242,179,213,166,171,164,133,175,100,195],
		[79,304,109,329,149,338,184,336,239,316,250,304,276,306,293,325,344,354,379,366,404,365,436,344,418,377,377,376,344,376,303,362,270,343,246,342,206,355,155,358,106,343,84,336],
		[110,337,144,350,188,391,228,415,255,429,280,428,326,408,380,367,395,370,370,400,340,421,291,445,341,452,368,445,350,471,319,473,260,458,202,462,163,455,130,439,122,417,158,431,200,439,222,436,170,403,128,366],
		[119,438,144,453,166,471,201,490,236,502,259,499,281,505,318,496,354,470,367,449,374,466,361,508,322,549,269,593,253,607,247,635,229,677,223,677,225,609,180,580,141,544,119,506,110,475],
		[13,859,49,791,87,752,124,738,181,731,213,734,248,734,263,741,317,741,365,754,406,783,418,820,421,879,389,846,352,830,309,825,282,829,265,840,225,850,163,872,118,903,87,943,55,925],
		[88,951,93,906,144,863,199,855,246,865,299,883,346,906,384,951,389,1019,361,1020,334,991,287,976,267,978,239,972,218,965,185,966,151,977,122,1007,102,993,126,951,157,934,192,927,264,926,332,937,274,908,224,895,180,889,145,892,109,906],
		[120,1056,162,1094,194,1107,224,1111,275,1110,319,1106,359,1088,352,1126,319,1161,291,1151,272,1146,230,1145,171,1144,143,1130,115,1103],
		[100,1100,121,1151,158,1188,205,1204,256,1211,296,1206,333,1185,354,1145,354,1183,339,1205,311,1228,283,1238,243,1244,219,1241,252,1260,317,1273,340,1265,366,1237,353,1286,305,1309,240,1277,208,1273,169,1259,134,1257,103,1244,76,1213],
		[82,1211,110,1251,145,1288,198,1324,237,1318,300,1298,332,1278,360,1247,352,1289,330,1314,297,1332,252,1345,223,1350,258,1374,288,1382,330,1368,316,1393,295,1416,250,1400,218,1396,189,1395,156,1387,118,1365,106,1331,142,1331,114,1303,87,1271],
		[116,1364,156,1406,193,1433,218,1445,269,1432,314,1405,303,1434,288,1457,270,1491,289,1498,302,1537,297,1558,274,1575,242,1576,212,1565,209,1587,196,1594,179,1584,173,1541,145,1537,115,1523,107,1458,128,1456]
	]: trim(pts,.5)
	for hole in [
		[252,108,267,101,287,103,299,115,293,129,268,131,254,122],
		[244,320,255,310,270,310,280,323,277,337,258,343,244,336],
		[230,609,235,603,247,603,252,609,247,615,233,614],
		[147,515,180,531,223,537,248,535,290,540,326,533,354,506,331,536,284,573,251,593,229,594,196,574,169,549],
		[270,519,308,512,341,492,319,514,298,522],
		[58,864,69,831,100,796,139,775,196,773,225,778,249,777,272,776,316,779,353,792,303,790,256,795,207,807,163,825,113,838,81,861,62,886],
		[118,1209,153,1229,185,1244,140,1221],
		[135,1451,145,1464,181,1473,199,1477,175,1483,149,1475]
	]: trim(hole,.5,0,0,Color.BLACK)

	trim([249,597,296,569,332,537,363,480,368,509,340,548,310,576,251,616],.5)
	trim([283,478,311,470,343,470,322,486,291,497,277,499],.5,0,0,Color.BLACK)
	trim([248,515,319,503,350,469,334,498,317,516,312,526,249,530],.5)
	trim([399,128,432,167,446,205,471,239,469,256,442,231],.5)
	trim([112,1454,155,1468,178,1475,216,1478,263,1494,297,1470,290,1516,155,1515],.5)
	trim([108,1324,145,1330,168,1352,120,1350],.5)
	trim([324,1294,360,1251,358,1273,342,1303,304,1330],.5)

	# Fabric between the choker, pendant and shoulder straps.
	for gap in [
		[167,175,216,193,303,212,319,244,341,259,338,301,288,321,252,367,183,268],
		[373,263,420,249,458,215,507,205,505,277,441,354,389,314,372,313],
		[283,357,326,325,367,320,420,350,435,396,391,461,319,465,279,413]
	]: trim(gap,1.0/7.0,87,0,Color.BLACK)

func glove_trim():
	for pts in [
		[0,0,590,0,590,101,400,104,318,79,264,78,190,88,0,95],
		[113,137,144,112,220,218,267,278,295,278,353,196,410,108,461,109,376,225,326,304,331,331,400,402,379,427,300,355,274,358,209,434,177,418,242,346,238,303,199,246],
		[31,435,65,419,134,418,198,431,247,426,321,419,377,422,434,405,514,397,550,412,547,448,521,509,478,651,472,690,112,690,89,590]
	]: trim(pts,1.,480)
	trim([253,309,275,288,295,289,320,308,319,329,299,348,277,349,252,330],1.0,480,0,Color.BLACK)

func seated_trim():
	# The shaded foot and knee use nearly the same greys as black leather.
	for pts in [
		[820,129,1041,130,1032,264,970,246,921,266,872,296,918,292,961,296,1032,316,1021,360,970,340,1017,370,1017,390,966,365,927,353,892,349,851,355,837,307,859,280,892,254,930,233,884,224,857,224,826,230],
		[860,382,909,378,985,379,1023,392,1013,444,947,426,916,428,877,442],
		[878,458,915,450,960,446,1024,444,1023,518,993,513,953,514,918,518,889,526],
		[504,582,531,568,517,599,517,632,530,669,546,691,575,697,572,710,542,710,515,698,497,678,482,647,483,614],
		[436,610,465,598,451,626,451,656,461,688,478,710,509,728,526,730,540,721,570,731,565,748,533,740,511,747,474,738,443,719,421,685,417,647],
		[344,647,386,625,374,657,378,701,397,739,424,761,465,772,507,765,529,777,564,779,558,809,514,803,474,790,426,795,389,789,355,765,337,740,328,699],
		[242,268,310,270,315,306,334,297,360,299,362,346,351,347,345,320,323,316,346,348,372,354,431,349,390,375,404,421,517,418,518,450,431,454,410,461,409,479,391,479,382,459,278,477,236,476,225,467,288,444,351,428,388,420,376,389,353,377,310,368,267,381,207,430,161,462,155,443,199,399,248,370,293,350,243,330,230,329,216,367,214,318,278,331,315,347,286,307,246,303]
	]: trim(pts,1.25)
	# Trace the collar and shoulder straps where the cloth is also neutral grey.
	for gap in [
		[530,164,613,144,637,160,674,207,694,320,656,330,579,254],
		[672,134,817,92,988,145,988,344,946,344,891,326,741,311,732,207,712,166]
	]: trim(gap,1.0/3.0,205,325,Color.BLACK)
	trim([52,0,164,0,198,36,252,43,301,25,313,0,359,0,408,40,398,92,358,49,356,109,402,97,401,128,281,134,354,180,367,178,400,124,411,134,374,191,338,192,254,146,189,176,267,178,323,201,309,209,252,193,188,192,149,238,138,162,82,51],1.,1530)
	# Keep leather and hardware separate from the fabric visible between straps.
	for gap in [
		[638,27,656,17,680,20,693,34,693,58,685,69,648,69,637,51],
		[330,0,620,0,597,33,565,61,508,85,461,90,407,84,365,69,333,45],
		[193,75,254,41,278,89,231,84],
		[286,48,343,89,328,99,286,95],
		[154,98,214,102,286,119,202,157,171,135],
		[245,234,276,216,317,209,251,245],
		[354,188,596,89,488,201,431,193],
		[526,201,647,86,656,177,599,188],
		[694,83,747,138,787,186,699,181],
		[730,77,803,87,818,156,801,174,771,124],
		[334,309,397,295,353,337,343,323],
		[240,360,283,321,310,306,295,374,284,446,282,512,236,435],
		[335,308,379,301,350,341,338,385,306,457],
		[302,477,330,410,356,380,412,378,346,466],
		[375,348,467,287,483,294,501,294,568,325,677,385,641,402,550,364,470,349],
		[757,365,800,278,820,292,820,368],
		[553,271,785,254,738,330,737,374,709,382,685,344]
	]: trim(gap,0.5,1530,0,Color.BLACK)
	trim([714,187,803,188,801,198,722,218],0.5,1530)

func recline_trim():
	for pts in [
		[552,231,570,207,586,190,596,235,582,271,562,286,564,251],
		[0,382,34,369,71,405,54,430,41,398,16,431,0,440],
		[0,442,66,458,122,475,173,498,185,517,171,523,131,504,70,482,65,529,32,572,0,580],
		[42,382,43,356,85,371,127,400,205,340,171,297,207,297,247,327,227,284,246,277,303,286,358,294,376,376,369,424,348,456,301,479,300,462,322,417,326,383,284,357,264,354,284,394,247,366,220,368,152,421,151,438,192,459,220,489,238,542,244,514,266,507,290,487,292,532,247,575,212,599,213,562,185,511,132,449,109,444,95,417],
		[278,200,304,172,342,181,396,226,461,275,512,325,510,390,489,389,477,345,441,305,389,266,369,261,354,246],
		[333,147,371,117,406,123,448,162,506,195,541,230,548,285,561,266,553,303,530,326,522,279,483,245,441,220,421,217,371,169],
		[404,100,440,74,478,91,502,124,547,130,576,161,596,238,567,282,553,210,527,174,476,153,432,113]
	]: trim(pts)
	for hole in [
		[243,522,255,553,249,566,235,581],
		[246,294,306,299,318,319,323,355,288,336,261,331],
		[335,315,349,313,357,367,341,357],
		[340,390,353,395,349,421,329,450,318,454],
		[123,423,140,406,148,423,130,439,110,430],
		[320,301,337,301,341,314,323,313]
	]: trim(hole,1.0,0,0,Color.BLACK)

	# Expose fabric through the openings of the black harness (3x crop at 560,255).
	for gap in [
		[104,136,165,110,196,113,211,131,250,210,208,178,162,154],
		[259,120,307,117,359,122,414,131,442,145,464,183,477,256,487,300,481,311,436,285,393,264,358,253,315,245,295,189],
		[461,129,478,123,504,130,524,142,538,162,539,175,528,181,505,180,470,167,460,154],
		[514,194,530,198,552,220,570,255,580,287,580,316,567,333,545,327,528,311,522,286],
		[564,169,590,162,607,185,619,241,631,300,639,365,642,404,636,449,624,493,608,532,584,565,555,592,516,620,470,642,418,654,422,647,469,629,513,601,549,567,571,534,593,484,608,424,609,357,599,286,584,230],
		[250,249,265,235,288,234,309,243,322,259,329,291,312,292,279,282],
		[342,310,352,298,387,307,426,327,480,359,492,383,481,442,461,504,437,556,423,478,405,447,385,402],
		[495,324,509,321,526,329,536,342,538,374,517,375,497,362],
		[575,344,587,347,600,374,601,403,584,403,577,394],
		[535,400,548,390,569,398,582,421,578,450,563,500,537,550,496,591,449,618,418,633,454,589,482,537,508,470],
		[107,228,133,267,119,288,101,297],
		[69,145,94,139,131,156,168,183,208,224,137,185],
		[-49,481,8,440,90,384,149,350,181,341,95,426,42,466],
		
		[608,176,616,191,655,310,660,415,643,485,606,555,561,604,499,642,422,669,424,656,484,641,550,601,592,561,625,494,640,422,636,340,626,265],
		[276,66,323,52,454,80,529,100,561,120,489,112,410,88,334,75],
		[390,704,416,667,454,664,494,697,490,717,392,718]
	]: trim(gap,1.0/3.0,160,255,Color.BLACK)
	# Follow the outside edge of the thigh straps.
	for gap in [
		[480,277,493,293,502,313,506,331,507,351,522,351,525,308],
		[27,382,32,379,41,389,38,392,31,391],
		[43,396,61,411,56,422,40,424,42,410],
		[59,390,90,409,105,423,80,414],
		[28,449,55,454,90,468,85,469,43,462],
		[174,505,177,512,184,517,181,519,173,516],
		[391,294,409,313,435,381,424,397,405,320],
		[68,397,78,400,92,414,82,409],
		[522,180,542,190,554,208,565,235,562,262,550,282,546,286,542,248],
		[586,114,629,111,629,196,603,184]
	]: trim(gap,1.0,0,0,Color.BLACK)
	# Black junctions, stud and their metal edging sit over the fabric.
	for bridge in [
		[525,191,552,170,562,170,587,227,601,300,604,357,587,347,577,281,556,222],
		[305,296,331,298,352,347,386,410,389,434,359,381],
		[159,318,221,318,229,329,171,338],
		[435,122,461,120,460,136,469,155,454,150]
	]: trim(bridge,1.0/3.0,160,255)

	# Follow the narrow fabric strip and ring holes separately from the leather.
	for opening in [
		[145,149,177,136,224,126,278,125,350,127,419,140,493,162,562,185,529,189,473,179,386,162,308,150,245,145,204,138],
		[148,177,162,160,183,154,226,156,241,163,224,179,205,185,159,184],
		[570,220,585,207,611,207,653,225,678,249,695,274,699,288,685,298,642,292,599,274,571,251],
		[106,128,175,95,288,86,399,98,519,127,622,163,736,189,717,201,630,192,544,184,443,157,363,132,304,129,242,128,180,135]
	]: trim(opening,0.2,200,255,Color.BLACK)

# Keep the registered patch coordinates and transparency of unreleased plates.
# Masks here mark only the hardware (or the fabric openings on the jacket).
const RESERVE = {
	"拘束衣": [40,0,400],
	"插入式震动棒": [41,226,1080],
	"震动棒": [42,258,1112],
	"震动棒附皮带": [43,74,1112],
	"背祷式单手套": [44,0,0],
	"肛勾": [45,0,0],
	"拉珠": [46,0,0]
}
func reserve():
	for key in RESERVE:
		var file:String="reserve/"+key+".png"
		if not want(file): continue
		var info:Array=RESERVE[key]
		var im:=source("res://art_source/beads_base.png" if info[0]==46 else file)
		mask=Image.create(im.get_width()*AA,im.get_height()*AA,false,Image.FORMAT_L8)
		match info[0]:
			40:
				for shape in [
					[201,195,233,175,263,156,288,146,308,140,310,175,260,181],
					[342,138,380,147,424,164,449,180,411,176,345,174],
					[145,414,141,329,154,286,183,236,214,222,305,210,337,218,365,208,443,204,479,219,502,247,543,308,541,407,492,425,433,427,401,424,368,412,347,406,316,415,250,436,203,435],
					[139,544,187,473,211,497,237,499,327,472,365,467,431,479,480,477,531,544]
				]: trim(shape)
			41:
				trim([74,80,97,81,107,74,115,80,136,81,119,116,106,162,94,120])
			42,43:
				var x:=184 if info[0]==43 else 0
				trim([49,93,51,70,60,52,78,49,109,50,116,65,117,99,99,116,103,132,114,155,115,200,108,276,92,352,86,363,69,363,61,353,49,242,46,183,48,152,63,119,62,112,50,105],1.,x)
				if x: trim([10,89,49,101,96,109,145,109,225,113,261,113,292,110,292,133,235,133,146,139,103,144,47,139,21,130])
			44:
				for shape in [
					[0,0,840,0,840,462,552,461,490,463,432,419,401,417,344,454,307,473,0,476],
					[272,490,327,484,367,523,350,573,312,514],
					[330,475,352,436,409,418,447,421,500,533,541,558,498,598,494,644,510,678,556,692,602,712,637,759,670,726,637,820,585,930,545,1003,578,1031,590,1064,531,1036,498,1058,455,1073,437,1073,443,1094,434,1100,418,1224,404,1100,395,1082,406,1067,348,1056,311,1024,255,1036,211,1051,235,1016,286,993,246,910,217,850,185,777,172,715,201,759,221,724,270,696,346,680,354,636,347,571,358,522,388,458],
					[414,1250,417,1300,431,1375,391,1376,406,1315]
				]: trim(shape,2.)
			45:
				trim([375,0,491,0,499,37,383,46,379,87,396,97,398,116,386,132,400,430,418,454,414,483,400,498,379,592,372,704,356,666,358,599,380,497,361,481,359,457,376,436,363,133,354,117,359,99,366,88,360,48])
				trim([376,463,387,453,400,456,403,469,392,482,378,478],1.,0,0,Color.BLACK)
			46: bead_mask()
		mask.resize(im.get_width(),im.get_height(),Image.INTERPOLATE_LANCZOS)
		mat.set_shader_parameter("garment",ImageTexture.create_from_image(mask))
		var white:=await render(im,info[0],Vector2(info[1],info[2]))
		if info[0]==46:
			crystal_mask()
			var dark:=await render(im,48)
			white=await render(white,48)
			write(file,dark,true)
		write(file,white)
		raw.erase(file)

# Each segment is two controls and an endpoint in the original 799 x 740 plate.
func bead_contour(start:Vector2, segments:Array, color:=Color.WHITE):
	var points:=[start.x,start.y]
	var a:=start
	for i in range(0,segments.size(),6):
		var b:=Vector2(segments[i],segments[i+1])
		var c:=Vector2(segments[i+2],segments[i+3])
		var d:=Vector2(segments[i+4],segments[i+5])
		var steps:=maxi(3,ceili((a.distance_to(b)+b.distance_to(c)+c.distance_to(d))/3.0))
		for j in range(1,steps+1):
			var pt:=a.bezier_interpolate(b,c,d,float(j)/steps)
			points.append_array([pt.x,pt.y])
		a=d
	poly(points,0,0,color)

func bead_mask():
	# Upper opening and the narrow return of the cloth on either side.
	bead_contour(Vector2(285,351),[
		292,304,365,268,399,254, 424,241,452,255,484,271,
		499,279,522,283,529,295, 548,320,549,359,536,383,
		545,375,550,372,555,381, 560,390,549,418,532,427,
		512,438,488,442,466,442, 456,445,445,445,438,439,
		428,448,373,437,353,433, 339,437,328,439,318,435,
		292,437,271,399,263,369, 266,366,267,370,269,365,
		269,356,278,358,281,368, 283,373,287,382,290,385,
		285,372,284,361,285,351])
	# Left and right openings. Follow each fold down to its tapered end.
	bead_contour(Vector2(197,519),[
		196,484,225,472,248,472, 308,473,348,511,353,554,
		354,574,346,587,332,596, 332,605,313,610,295,611,
		322,614,314,630,303,639, 309,646,300,648,305,654,
		312,665,301,681,295,693, 293,710,286,714,282,723,
		283,728,288,732,284,740, 278,740,276,737,275,728,
		257,730,254,723,252,714, 252,696,240,693,231,672,
		225,662,229,660,230,654, 219,641,221,629,235,621,
		244,617,254,614,264,611, 236,609,221,604,220,591,
		213,588,214,576,211,561, 210,547,197,537,197,519])
	bead_contour(Vector2(535,561),[
		535,539,557,518,594,517, 606,528,618,536,634,541,
		635,569,619,581,605,586, 623,586,613,598,599,600,
		592,600,602,607,597,615, 598,627,586,642,568,644,
		558,651,552,651,550,659, 552,667,545,672,545,679,
		534,686,534,712,524,728, 514,729,520,711,524,697,
		527,684,536,673,533,659, 533,657,539,656,540,653,
		539,649,535,643,534,639, 524,633,524,619,530,613,
		533,607,525,603,532,598, 522,586,526,579,537,581,
		535,579,536,574,541,573, 537,569,535,566,535,561])
	# Metal is independent of both the openings and the shadow between them.
	trim([403,424,411,424,409,462,399,462])
	trim([398,537,406,537,406,577,397,577])
	trim([401,624,407,624,410,648,403,648])
	bead_contour(Vector2(357,501),[357,442,446,439,447,500, 448,558,357,562,357,501])
	bead_contour(Vector2(371,604),[370,563,429,560,431,601, 432,644,371,644,371,604])
	bead_contour(Vector2(375,682),[375,630,442,633,442,681, 442,731,375,735,375,682])
	bead_contour(Vector2(382,682),[382,641,434,642,434,681, 434,722,382,724,382,682],Color.BLACK)

# Preserve the actual metal and leather on the flattened footwear plates.
# The open stance shares one registration between cuffs and heels.
func spread_cuffs(y:int):
	trim([241,113,267,112,302,108,326,103,329,157,312,166,277,172,249,172],1.,0,y)
	trim([478,35,495,36,517,31,538,23,554,9,573,70,552,84,525,93,494,96],1.,0,y)
	trim([323,111,420,84,491,57,493,86,378,134,326,143],1.,0,y)

func shoe_trim():
	spread_cuffs(0)
	# Heel, outsole and toe cap. The ribbon crossings are selected by dye.
	trim([297,351,310,379,322,392,337,397,352,396,384,385,398,375,401,363,394,351,391,330,439,379,414,485,306,465])
	trim([452,245,468,230,478,241,489,246,501,248,514,246,527,242,542,232,550,218,557,187,574,246,561,285,469,328])
	trim([561,180,568,115,579,90,582,194,558,194])
	for y in [496,992,1488]:
		trim([248,136,313,135,327,133,356,135,407,136,399,166,355,169,251,170],1.,0,y)
		trim([212,443,236,388,251,378,255,389,265,394,280,396,306,395,320,391,331,386,337,379,340,361,353,377,372,384,389,387,411,385,424,381,430,375,431,362,467,384,455,476,219,477],1.,0,y)
		if y>=992:
			trim([251,307,310,306,319,302,366,296,399,293,426,295,429,308,422,315,366,322,357,327,322,329,316,326,253,329],1.,0,y)

func ankle_trim():
	spread_cuffs(480)
	for y in [992,1232]:
		trim([334,125,384,115,398,155,351,167],1.,0,y)
		for x in [250,325,420]:
			var cy:=150 if x!=420 else 126
			trim([x-5,cy-5,x+5,cy-5,x+5,cy+5,x-5,cy+5],1.,0,y)
	for y in [1744,1936]:
		trim([304,50,331,47,365,51,365,90,306,92],1.,0,y)
	trim([243,1620,265,1616,403,1626,406,1652,248,1658])
	trim([246,2284,285,2286,286,2318,249,2317])
	trim([367,2284,403,2279,403,2311,369,2316])
	trim([300,2292,360,2291,360,2304,300,2304])

func shackle_trim():
	for y in [0,320]:
		trim([231,145,247,145,254,150,279,150,298,148,320,142,324,130,334,133,338,183,319,193,292,198,262,200,231,196],1.,0,y)
		trim([330,144,456,119,480,103,491,149,336,184],1.,0,y)
		trim([468,102,484,89,487,102,498,106,519,104,538,97,552,85,553,71,570,70,583,114,560,138,537,149,511,155,485,153],1.,0,y)
	trim([241,831,253,837,276,838,306,835,321,827,333,827,344,832,373,839,397,840,411,831,410,887,382,891,352,889,329,880,307,886,270,889,245,886])
	trim([247,1148,257,1157,277,1158,307,1155,322,1144,334,1150,350,1157,383,1162,399,1161,408,1154,404,1202,390,1208,355,1206,336,1201,328,1192,306,1203,284,1206,259,1205])

func footwear_mask(kind:int):
	var height:int={11:1984,13:2400,14:1984,15:1280}[kind]
	mask=Image.create(662*AA,height*AA,false,Image.FORMAT_L8)
	match kind:
		11,14: shoe_trim()
		13: ankle_trim()
		15: shackle_trim()
	mask.resize(662,height,Image.INTERPOLATE_LANCZOS)
	mat.set_shader_parameter("garment",ImageTexture.create_from_image(mask))

# The original paper matte cut small holes into glossy shoe highlights. Only
# restore spans bounded on both sides by the shoe, never its outer silhouette.
func shoe_glints(im:Image,area:Rect2i):
	for y in range(area.position.y,area.end.y):
		var left:=area.position.x
		var right:=area.end.x-1
		while left<right and im.get_pixel(left,y).a<.99: left+=1
		while left<right and im.get_pixel(right,y).a<.99: right-=1
		for x in range(left+1,right):
			var c:=im.get_pixel(x,y)
			if c.a<1.0: im.set_pixel(x,y,Color(1.,.986,.99).lerp(Color(c.r,c.g,c.b),c.a))

func restore_shoe_glints(im:Image,shackles:bool):
	var offset:=368 if shackles else 0
	for area in [Rect2i(516,142,22,25),Rect2i(507,253,21,18),Rect2i(336,245,13,29),Rect2i(390,378,17,39)]:
		if shackles and area.end.y>272: continue
		area.position.y+=offset
		shoe_glints(im,area)
	if shackles: return
	for y in [496,992,1488]:
		for area in [Rect2i(269,424,35,27),Rect2i(380,388,16,12),Rect2i(396,407,38,24),Rect2i(288,294,17,15)]:
			area.position.y+=y
			shoe_glints(im,area)

# Only the crystal interiors change. Keep the original outline and metal fittings.
func crystal_mask():
	mask=Image.create(799*AA,740*AA,false,Image.FORMAT_L8)
	bead_contour(Vector2(362,398),[
		362,377,380,362,397,351, 406,346,418,350,424,354,
		441,363,449,381,449,399, 449,422,430,438,409,441,
		410,434,412,425,405,424, 400,424,399,434,399,439,
		378,436,362,416,362,398])
	bead_contour(Vector2(358.5,501),[
		359,478,377,457,402,457, 427,457,446,478,446.5,500,
		446,524,428,542,406,544, 407,537,398,535,397,544,
		375,541,358,522,358.5,501])
	bead_contour(Vector2(371,604),[
		370,587,384,573,400,573, 417,573,430.5,586,430,603,
		430,618,420,630,407,631.5, 407,624,398.5,623,399,632,
		383,631,371,619,371,604])
	mask.resize(799,740,Image.INTERPOLATE_LANCZOS)
	mat.set_shader_parameter("garment",ImageTexture.create_from_image(mask))
