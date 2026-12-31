extends SceneTree
const Options=preload("res://factory/display_options.gd")
const Upper=preload("res://factory/upper_rope.gd")
const Layers=preload("res://factory/art/portrait_layers.tres")
const Face="res://art_source/pearl_insert_face.png"
const Base="res://factory/art/hero_base.png"
func _initialize():
	run.call_deferred()
# Export the 208 px overlay at the portrait layer's original offset.
func run():
	var args=OS.get_cmdline_user_args()
	if args.is_empty():
		print("Pass an output directory and optionally a waist grade (2-4).")
		quit(1)
		return
	var grade=clampi(int(args[1]),2,4) if args.size()>1 else 2
	var dual=args.size()>2 and args[2] in ["dual","plain"]
	var plain=dual and args[2]=="plain"
	var out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var plates=SubViewport.new()
	plates.transparent_bg=true
	plates.size=Vector2i(624,416)
	plates.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(plates)
	var screen=SubViewport.new()
	screen.size=Vector2i(1320,920)
	screen.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(screen)
	var bg=ColorRect.new()
	bg.size=screen.size
	bg.color=Color("171b29")
	screen.add_child(bg)
	# The source render lives outside the exported game.
	var face=Image.load_from_file(ProjectSettings.globalize_path(Face))
	if not face or face.get_size()!=Vector2i(512,512):
		push_error("Render the Pearl face with build_pearl_insert.py first.")
		quit(1)
		return
	face.fix_alpha_edges()
	face.generate_mipmaps()
	var face_texture=ImageTexture.create_from_image(face)
	var shader=Shader.new()
	shader.code=CODE
	for i in 6:
		Options.pearl=i<3
		var mode=i%3
		var sheet=preload("res://factory/art/portrait_navy.tres") if grade==4 else Layers
		var gear=Upper.crotch_frame(grade) if mode==1 else sheet.get_frame_texture(&"belt_black" if grade==3 else &"belt",0)
		var mat=ShaderMaterial.new()
		mat.shader=shader
		mat.set_shader_parameter("base_tex",Options.fabric(Base))
		mat.set_shader_parameter("insert_tex",face_texture)
		mat.set_shader_parameter("strap",Options.fabric(gear.atlas.resource_path))
		mat.set_shader_parameter("at",gear.region.position-gear.margin.position)
		mat.set_shader_parameter("mode",mode)
		if dual:
			mat.set_shader_parameter("paired",true)
			mat.set_shader_parameter("plain",plain)
			mat.set_shader_parameter("wand",preload("res://factory/art/wand_plain.png") if plain else preload("res://factory/art/wand_strapped.png"))
		var pic=ColorRect.new()
		pic.size=Vector2(424,396)
		pic.position=Vector2(8+440*mode,54+460*floori(i/3.0))
		pic.material=mat
		screen.add_child(pic)
		var patch=ColorRect.new()
		patch.material=mat.duplicate()
		patch.material.set_shader_parameter("plate",true)
		patch.size=Vector2(208,208)
		patch.position=Vector2(208*mode,208*floori(i/3.0))
		plates.add_child(patch)
		var l=Label.new()
		l.position=pic.position+Vector2(4,-41)
		l.text=("白色" if i<3 else "黑色")+"     /     "+[("无腿环" if plain else "带腿环") if dual else "单独佩戴","股绳","股间皮带"][mode]+("   Lv."+str(grade) if mode>0 else "")
		l.add_theme_font_size_override("font_size",22)
		screen.add_child(l)
	await process_frame
	await RenderingServer.frame_post_draw
	if dual:
		var err=screen.get_texture().get_image().save_png(out.path_join(args[2]+str(grade)+".png"))
		quit(err)
		return
	var atlas=plates.get_texture().get_image()
	for i in 6:
		var mode=i%3
		var name=("pearl" if i<3 else "black")+"_"+["solo","rope","belt"][mode]
		if mode: name+="_"+str(grade)
		var patch=atlas.get_region(Rect2i(208*mode,208*floori(i/3.0),208,208))
		assert(patch.get_pixel(0,0).a==0.0 and patch.get_pixel(104,96).a>0.99)
		assert(patch.save_png(out.path_join(name+".png"))==OK)
	assert(screen.get_texture().get_image().save_png(out.path_join("preview"+str(grade)+".png"))==OK)
	quit()
const CODE="""shader_type canvas_item;
render_mode blend_disabled;
uniform sampler2D base_tex : source_color, filter_linear;
uniform sampler2D strap : source_color, filter_linear;
uniform sampler2D insert_tex : source_color, filter_linear_mipmap, repeat_disable;
#include "res://factory/motor_light.gdshaderinc"
uniform bool paired=false;
uniform bool plain=false;
uniform sampler2D wand : source_color, filter_linear, repeat_disable;
uniform vec2 at;
uniform int mode;
uniform bool plate=false;
vec4 gear(vec2 p){
	return texture(strap,(p+at)/vec2(textureSize(strap,0)));
}
float bell(float x){
	return exp(-x*x);
}
vec4 paint(vec2 p){
	vec4 c=texture(base_tex,p/vec2(662.,2410.));
	vec2 q=p-vec2(226.,1080.);
	// Continue the fabric fold beneath the shorter rim, over the base art's hair gap.
	float seam=abs(q.x-105.5);
	float fill=(1.-smoothstep(7.,17.,seam-.24*max(128.-q.y,0.)))*smoothstep(78.,85.,q.y)*(1.-smoothstep(140.,156.,q.y));
	vec3 fabric=texture(base_tex,vec2(p.x,1226.+.20*(q.y-109.))/vec2(662.,2410.)).rgb;
	c.rgb=mix(c.rgb,fabric*(1.-.35*bell(seam/4.)*(1.-smoothstep(109.,148.,q.y))),fill);
	vec3 cloth=c.rgb;
	// The face is seen from the raised end. Keep the mark on the motor light.
	const float shell_scale=1.15;
	vec2 r=(q-vec2(104.5,97.))/shell_scale;
	vec2 uv=vec2(r.x/86.,r.y/73.)+vec2(.5,358./512.);
	float depth=r.y+30.-.018*r.x*r.x;
	vec4 face=textureLod(insert_tex,uv,1.65);
	float rim=textureLod(insert_tex,(uv-vec2(.5,.60))*.951+vec2(.5,.60),1.9).a;
	float contact=textureLod(insert_tex,uv-vec2(.006,.024),4.6).a;
	float ambient=textureLod(insert_tex,uv-vec2(.006,.03),5.2).a;
	c.rgb*=1.-.25*ambient*smoothstep(-10.,3.,depth)-.53*contact*smoothstep(-4.,1.,depth);
	c.rgb=mix(c.rgb,vec3(.08,.058,.092),rim*.92*smoothstep(-1.6,.1,depth));
	// Keep the pearl ribbon visible against the studio highlight at sprite size.
	float enamel=1.-smoothstep(.91,.986,face.r);
	face.rgb*=1.-vec3(.26,.16,.04)*enamel*bell((r.y+3.)/11.);
	face.rgb*=.84+.14*bell((r.x+6.)/14.)-.16*smoothstep(2.,11.,r.y);
	face.rgb*=.55+.45*smoothstep(0.,9.,depth);
	c.rgb=mix(c.rgb,face.rgb,face.a*smoothstep(0.,1.8,depth));
	if(mode>0){
		bool rope=mode==1;
		float y=p.y;
		// Project both edges along the straight run between the anchors.
		float t=clamp((y-1072.)/116.,0.,1.);
		float x=mix(335.,330.,t);
		float w=mix(rope?.97:1.12,rope?.47:.54,t);
		float u=(p.x-x)/w;
		float h=abs(u);
		// Only the last few texels roll under the cap. The projected edges stay straight.
		float arc=y+.015*u*u;
		float wrap=smoothstep(1181.,1191.,arc);
		float rim=bell((arc-1182.8)/2.1);
		float fade=1.-smoothstep(1189.,1191.,arc);
		float f=smoothstep(1073.,1083.,y);
		float shade=.29*smoothstep(1160.,1185.,y)+.71*wrap;
		vec4 b=gear(vec2(p.x,min(y,1102.)));
		if(y>1073.){
			float travel=y-1082.+wrap*(6.+.013*u*u);
			float pitch=mod(travel,15.);
			float sy=rope?1084.+pitch:1096.+6.*sin((y-1094.)*.089);
			vec4 strip=gear(vec2(334.8+u,sy));
			if(rope && pitch<5.){
				strip=mix(gear(vec2(334.8+u,sy+15.)),strip,smoothstep(0.,5.,pitch));
			}
			float twist=cos(6.283185*(travel/7.5-u*.068));
			float edge=1.-smoothstep(11.7,13.0,h+(rope?.33*twist:0.));
			strip.a*=edge*fade;
			strip.rgb*=1.-.57*shade-.24*wrap;
			strip.rgb+=vec3(.21,.17,.14)*rim*(rope?.64+.26*twist:.77-.024*u);
			strip.rgb*=1.-smoothstep(9.5,13.,h)*.36;
			if(rope){
				float fiber=sin(5.1*u-2.6*travel+.55*twist);
				strip.rgb*=1.+(.082*twist+.026*fiber-.19*bell(u/1.25))*t;
				strip.rgb+=vec3(.035,.028,.017)*bell((u+5.)/2.8)*(1.-shade);
			}else{
				float bevel=bell((h-9.65)/.88);
				float glint=bell((u+4.6)/4.7);
				strip.rgb*=1.-.28*bell((h-8.1)/.8)-.11*smoothstep(2.,10.,u);
				strip.rgb+=vec3(.96,.87,.83)*(.085*bevel+.037*glint)*(1.-shade);
			}
			b=mix(b,strip,f);
			float d=max(0.,abs(p.x-x-.75)-w*11.55);
			float under=bell((arc-1190.)/3.6)*(1.-smoothstep(10.,18.,h));
			c.rgb*=1.-.54*under;
			float occlusion=.34*exp(-d*.69)+.12*exp(-d*.19);
			c.rgb*=1.-f*fade*occlusion;
			c.rgb+=vec3(.047,.036,.08)*bell((d-3.)/1.9)*bell((y-1179.)/22.);
		}
		c.rgb=mix(c.rgb,b.rgb,b.a);
	}
	// The front folds obscure the rear of the shell, including any strap.
	float rise=max(19.-r.y,0.);
	float opening=(.0185*rise*rise-.65)*shell_scale;
	float axis=104.5+smoothstep(96.,126.,q.y);
	float slope=.037*rise;
	float inset=(opening-abs(q.x-axis))*inversesqrt(1.+slope*slope);
	float fold=smoothstep(-24.,-16.,r.y);
	float shade=.32*(1.-smoothstep(0.,4.5,inset))+.51*smoothstep(96.,108.,q.y);
	c.rgb*=1.-fold*shade*smoothstep(-2.,0.,inset);
	float lip=.26*bell((inset+.2)/1.1)+.20*bell(inset/3.5);
	cloth*=1.-fold*lip*(1.-smoothstep(106.,123.,q.y));
	c.rgb=mix(c.rgb,cloth,fold*(1.-smoothstep(-.45,.85,inset)));
	if(paired){
		vec2 pos=p-vec2(plain?66.:74.,1112.);
		vec4 tool=texture(wand,pos/vec2(344.,448.));
		tool.rgb=motor_light(tool.rgb,pos-vec2(264.5,188.),.92);
		float shadow=texture(wand,(pos-vec2(1.5,3.))/vec2(344.,448.)).a;
		c.rgb=mix(c.rgb*(1.-.24*shadow),tool.rgb,tool.a);
		c.rgb=mix(vec3(.115,.127,.19),c.rgb,max(tool.a,c.a));
		c.a=1.;
	}
	if(plate){
		vec2 edge=abs(q-vec2(104.,104.));
		c.a=1.-smoothstep(75.,103.,max(edge.x,edge.y));
		if(mode>0)c.a=max(c.a,(1.-smoothstep(14.,28.,edge.x))*smoothstep(0.,10.,q.y)*(1.-smoothstep(144.,172.,q.y)));
	}
	return c;
}
void fragment(){
	vec2 p=plate?vec2(226.,1080.)+UV*208.:vec2(330.,1158.)+(UV-.5)*vec2(265.,247.5);
	if(paired)p=vec2(274.,1284.)+(UV-.5)*vec2(535.,500.);
	vec2 r=vec2(paired?.315:plate?.25:.15625);
	COLOR=.25*(paint(p+r)+paint(p-r)+paint(p+vec2(r.x,-r.x))+paint(p+vec2(-r.x,r.x)));
}"""
