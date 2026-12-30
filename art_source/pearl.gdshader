shader_type canvas_item;
render_mode unshaded,blend_disabled;

uniform sampler2D cutout : source_color, filter_nearest, repeat_disable;
vec4 fabric_sample(vec2 p) {return texture(cutout,p/vec2(662.,2410.));}
const vec2 canvas = vec2(662.,2410.);
float value(vec3 rgb) { return dot(rgb,vec3(.33,.50,.17)); }
float sat(float x) {return clamp(x,0.,1.);}
float square(float x){return x*x;}
float gauss(float d){return exp(-d*d);}
float satin(vec2 p, vec2 at, vec2 radius, float tilt, float bend) {
	vec2 q=p-at;
	float dy = q.y/radius.y;
	return exp(-square((q.x-tilt*q.y-bend*dy*dy)/radius.x)-dy*dy);
}
float gate(float a, float b, float y, float feather) {
	return smoothstep(a-feather,a+feather,y)*(1.-smoothstep(b-feather,b+feather,y));
}
float cloth(vec2 p,vec3 c) {
	if (p.y<444.0 || p.y>2408.0 || p.x<75. || p.x>574.) return 0.;
	float y=p.y;
	float coverage=1.;
	if(y<474.){
		float boundary=451.8-.0022*square(p.x-318.);
		coverage=smoothstep(boundary-1.0,boundary+1.0,y);
		if(c.r-c.g>.16) return 0.;
		if(y<455. && (p.x<268. || p.x>380.)) return 0.;
	}
	float hair=smoothstep(.008,.069,c.b-c.r);
	if(y>1220. && (y>1280. || (p.x>112. && p.x<540.))) hair=0.;
	if(y<650.) hair=max(hair,smoothstep(.032,.078,c.b-c.g));
	if(y>625. && p.x>185. && p.x<505. && y<802. && c.r>.69) hair=0.;
	if(y<475. && (p.x<270. || p.x>375.)) hair=max(hair,smoothstep(.0,.04,c.b-c.r));
	if (p.x>302. && p.x<352. && y>1159. && y<1194. && c.r>.63 && c.g-c.b>.06) return 0.;
	return coverage*(1.-hair);
}
// Sample both the soft roll of the fabric and its smaller folds.
float neighbor(vec2 p, float v) {
	vec4 t=fabric_sample(p);
	return mix(v,value(t.rgb),t.a*cloth(p,t.rgb));
}
float surround(vec2 p,vec2 step_px,float v){
	vec2 opposite=step_px*vec2(1.,-1.);
	return (neighbor(p+step_px,v)+neighbor(p-step_px,v)+neighbor(p+opposite,v)+neighbor(p-opposite,v))*.25;
}
float reflective(vec2 p) {
	float y=p.y;
	float light=0.;
	if (y<610.){
		light+=.58*satin(p,vec2(147.,524.),vec2(3.,24.),-.26,4.);
		light+=.4*satin(p,vec2(153.,515.),vec2(1.,7.),-.48,1.);
		light+=.46*satin(p,vec2(528.,506.),vec2(3.1,19.),.5,-4.);
		light+=.35*satin(p.yx,vec2(484.,389.),vec2(1.2,15.),-.17,2.);
		light+=.47*satin(p.yx,vec2(456.,308.),vec2(1.0,21.),.055,-1.);
	}
	if(y>600. && y<1090.){
		light+=.30*satin(p,vec2(242.,681.),vec2(5.,21.),-.34,2.);
		light+=.35*satin(p,vec2(455.,669.),vec2(4.,26.),.28,-3.);
		light+=.36*satin(p,vec2(211.,895.),vec2(2.,22.),-.21,-2.);
		light+=.24*satin(p,vec2(466.,890.),vec2(1.6,14.),-.12,1.);
		light+=.40*satin(p,vec2(522.,997.),vec2(3.,24.),.34,-2.);
	}
	if(y>1070. && y<1750.){
		light+=.70*satin(p,vec2(228.,1281.),vec2(3.8,56.),.15,-.55);
		light+=.52*satin(p,vec2(237.,1348.),vec2(1.65,15.),.15,.0);
		light+=.60*satin(p,vec2(442.,1293.),vec2(4.,60.),-.153,-.8);
		light+=.52*satin(p,vec2(432.,1363.),vec2(1.9,17.),-.155,.0);
		light+=.36*satin(p,vec2(292.,1603.),vec2(3.7,21.),.07,-1.);
		light+=.35*satin(p,vec2(382.,1610.),vec2(4.,19.),-.08,-1.);
	}
	if(y>1670.){
		light+=.22*satin(p,vec2(283.,1850.),vec2(7.,86.),-.035,.9);
		light+=.42*satin(p,vec2(416.,1815.),vec2(5.,80.),-.04,-3.);
		light+=.18*satin(p,vec2(389.,2016.),vec2(3.,76.),-.092,-.4);
		light+=.48*satin(p,vec2(282.,2305.),vec2(3.5,19.),-.17,1.);
		light+=.41*satin(p,vec2(371.,2290.),vec2(3.,21.),.14,-1.);
	}
	return light;
}
vec3 pearl(vec2 p,vec3 c) {
	float y=p.y;
	float v=value(c);
	float detail = v-surround(p,vec2(1.,2.),v);
	float fold = v-surround(p,vec2(3.,6.),v);
	float lower = smoothstep(1580.,1800.,y);
	float level = max(0.,v-.071);
	float light = 1.-exp(-level*(3.80+lower*1.83));
	vec3 base=mix(vec3(.405,.357,.485),vec3(1.034,1.036,1.06),light);
	float warm = smoothstep(.018,.133,c.r-c.g) * (1.-smoothstep(.69,.90,v));
	base += vec3(.063,-.043,-.064)*warm;
	base += vec3(.26,-.6,-.5)*max(c.r-c.g-.114,0.);
	base += vec3(.071,.006,-.018)*lower*smoothstep(.125,.35,v);
	float fabric = gate(441.,517.,y,26.)+gate(1045.,1142.,y,50.)*.48+gate(2110.,2170.,y,30.)*.3;
	base = mix(base,vec3(.955,.945,.995),.34*fabric*smoothstep(.10,.26,v));
	float strokes = clamp(.28*detail+.38*fold,-.056,.07);
	base += strokes*vec3(.89,.96,1.0);
	float sheen = reflective(p);
	sheen+= smoothstep(.698,.867,v)*.57;
	sheen+= smoothstep(.031,.092,detail)*.24;
	float outer = fabric_sample(p+vec2(-6.,1.)).a;
	float inner = fabric_sample(p+vec2(5.,1.)).a;
	base += vec3(.052,.058,.047)*(1.-min(outer,inner))*smoothstep(.14,.3,v);
	base=mix(base,vec3(1.,.995,1.),sat(sheen)*smoothstep(.14,.305,v));
	// Replace the old black dye in shadows with a soft mauve occlusion ramp.
	float lower_body = smoothstep(960.,1135.,p.y);
	float contact = lower_body * (1.-smoothstep(22.,60.,abs(p.x-332.)));
	float shade = 1.-smoothstep(.11,.317,v);
	vec3 ink = vec3(.405,.318,.451) + vec3(.025,.028,.022)*lower_body;
	float roll = 1.-exp(-5.6*v);
	vec3 soft = mix(ink,vec3(.971,.913,.952),roll);
	soft += vec3(.034,.027,.029)*contact*smoothstep(.025,.09,v);
	soft += vec3(.9,.76,.78)*clamp(strokes,-.023,.026);
	soft += vec3(.024,-.007,-.018)*warm;
	float rolloff=mix(.25,1.,smoothstep(1020.,1135.,y));
	return mix(mix(vec3(.14,.10,.19),base,smoothstep(.035,.146,v)),soft,shade*rolloff);
}
float matte(vec2 q) {
	vec4 t=fabric_sample(q);
	if (q.y<1255.) return t.a*(1.-smoothstep(.024,.119,t.b-t.r));

	return t.a;
}
// Follow the antialiased coverage on each side of the silhouette.
float outline(vec2 p){
	float a=matte(p);
	float m=2.*(matte(p-vec2(1.,0.))+matte(p+vec2(1.,0.))+matte(p-vec2(0.,1.))+matte(p+vec2(0.,1.)));
	m+=matte(p-vec2(1.,1.))+matte(p+vec2(1.,1.))+matte(p-vec2(1.,-1.))+matte(p+vec2(1.,-1.));
	float n=matte(p-vec2(2.,0.))+matte(p+vec2(2.,0.))+matte(p-vec2(0.,2.))+matte(p+vec2(0.,2.));
	float edge=smoothstep(.018,.236,1.-(m+n+2.*a)/18.);

	return edge;
}
uniform sampler2D garment : filter_nearest,repeat_disable;

uniform sampler2D red : source_color,filter_nearest,repeat_disable;
uniform sampler2D black : source_color,filter_nearest,repeat_disable;
float leather(vec2 p){
	return texture(garment,p/canvas).r;
}
float occlusion(vec2 p,float d) {
	vec2 center=p-vec2(.10,.55)*d;
	vec2 step_px=vec2(d,.36*d);
	vec2 opposite=step_px*vec2(1.,-1.);
	return (leather(center+step_px)+leather(center-step_px)+leather(center+opposite)+leather(center-opposite)+leather(center+vec2(0.,d))+leather(center-vec2(0.,d))+2.*leather(center))*.125;
}

uniform vec2 origin;
uniform sampler2D standing_white : source_color, filter_nearest, repeat_disable;
uniform sampler2D spread_reference : source_color, filter_nearest, repeat_disable;
uniform int kind;
uniform float head;
uniform vec2 dims;

float dye(vec3 c) {
	return max(smoothstep(.035,.088,c.r-max(c.g,c.b)-.10),smoothstep(.022,.064,c.b-c.r));
}
vec3 silk(vec3 c,float foot){
	float v=value(c);
	float light=1.-exp(-max(.0,v-.056)*(3.78+1.7*foot));
	vec3 tint=mix(vec3(.426,.364,.49),vec3(1.04,1.035,1.065),light);
	tint+=vec3(.059,-.044,-.063)*smoothstep(.014,.128,c.r-c.g)*(1.-smoothstep(.71,.9,v));
	tint+=vec3(.069,.006,-.018)*foot*smoothstep(.12,.34,v);
	return mix(vec3(.45,.36,.504)+vec3(.33,.321,.27)*smoothstep(.025,.231,v),tint,smoothstep(.032,.19,v));
}
// Spread knees are packed at several offsets. Use portrait height for the
// thigh-to-calf ramp, and only borrow standing highlights on registered cloth.
vec3 spread_silk(vec2 p,vec3 c){
	float calf=smoothstep(1580.,1768.,p.y);
	vec3 tone=silk(c-vec3(.015*(1.-calf)),calf);
	if(p.y>=1550.) return tone;
	vec4 original=fabric_sample(p);
	float match_weight=original.a*(1.-smoothstep(1508.,1550.,p.y))
		*(1.-smoothstep(.006,.077,length(c-original.rgb)));
	vec3 registered=texture(standing_white,p/canvas).rgb+.72*(c-original.rgb);
	return mix(tone,registered,match_weight);
}
// On pale cloth the painted black shadow under the knot ends in a straight
// line. Follow the dyed strands instead, with a slightly wider shadow below.
float knee_contact(vec2 at, bool below){
	float shade=0.;
	for(int i=1;i<=15;i++){
		vec2 q=at+vec2(0.,below ? -float(i) : float(i));
		vec3 a=texture(red,q/dims).rgb;
		vec3 b=texture(red,(q+vec2(1324.,0.))/dims).rgb;
		shade+=smoothstep(.01,.08,distance(a,b))*exp(-float(i)*.22);
	}
	return shade*(below ? .037 : .023);
}
float cloth_tone(vec3 c){
	float warm=c.r-c.g;
	return (1.-smoothstep(.012,.072,c.b-c.r))*(1.-smoothstep(.086,.165,c.g-c.b))*(1.-smoothstep(.14,.245,warm-.47*(c.b-c.g)));
}
// The motion atlases pack hardware and fabric on one island. Use the hand
// traced silhouettes for neutral parts and follow the source dye at the seams.
uniform vec4 trim_rect;
float trim_at(vec2 xy) {
	vec2 q=(xy-trim_rect.xy)/trim_rect.zw;
	if(any(lessThan(q,vec2(0.))) || any(greaterThanEqual(q,vec2(1.)))) return 0.;
	return texture(garment,q).r;
}
float red_dye(vec3 c){
	return smoothstep(.262,.417,(c.r-max(c.b,c.g)-.025)/(.12+c.r));
}
vec3 motion_silk(vec3 c,float foot){
	float l=value(c);
	float light=1.-exp(-max(0.,l-.044)*(3.58+1.36*foot));
	vec3 white=mix(vec3(.406,.327,.454),vec3(1.054,1.027,1.052),light);
	float warm=smoothstep(.008,.159,c.r-c.g)*(1.-smoothstep(.58,.91,l));
	white+=vec3(.066,-.041,-.064)*warm;
	white+=vec3(.035,.003,-.009)*foot*smoothstep(.12,.32,l);
	return white;
}
// Sample either side of the painted strand to approximate transmission. The
// backing belongs to this same plate, so its alpha must remain unchanged.
vec3 rose_crystal(vec3 src, vec3 left, vec3 right, vec2 q, float phase){
	float r=length(q);
	float z=sqrt(max(0.,1.-r*r));
	float angle=atan(q.y,q.x+.00001);
	float bend=q.x*(.6-.78*z)+.042*q.y;
	vec3 through=mix(left,right,smoothstep(-.16,.16,bend));
	float shine=value(src);
	float ripple=.023*sin(angle*5.+phase)+.009*sin(11.*angle+phase);
	float cord=q.x-.039*sin(2.7*q.y+phase)*z;
	vec3 blush=mix(vec3(.86,.23,.51),vec3(1.,.81,.9),sat(.52+q.y*.51+.24*shine));
	float clear_core=1.-smoothstep(.34,.86,r);
	float transmission=z*(.41+.31*clear_core);
	vec3 filter_colour=mix(vec3(1.,.72,.86),vec3(1.06,.825,1.),clear_core);
	// Keep a rose reflection over dark cloth without obscuring the thread.
	vec3 bounce=vec3(.23,.066,.113)*(1.-smoothstep(.28,.60,value(through)));
	vec3 colour=mix(blush,through*filter_colour+bounce,transmission);
	// Refracted core and the narrow reflection from the thread.
	float thread=gauss(cord/.092)*(.27+.21*pow(abs(q.y),3.));
	colour=mix(colour,vec3(.48,.08,.23),thread);
	colour+=gauss((cord-.042)/.024)*vec3(.098,.079,.088);
	colour+=vec3(.077,.05,.065)*gauss((r-.27)/.47);
	float band=length(q+vec2(.055,-.083));
	float spark=smoothstep(.10,.64,dot(q,vec2(-.64,.77)));
	colour-=vec3(.09,.22,.14)*gauss((r-.835-ripple)/.116);
	colour+=vec3(.19,.31,.23)*gauss((band-.60-ripple)/.105)*spark;
	colour+=vec3(.12,.31,.25)*gauss((r-.923)/.04)*(.56+.44*cos(3.*angle-phase));
	colour=mix(colour,vec3(.55,.145,.32),smoothstep(.933,1.025,r)*.73);
	// Irregular planes at the edge of the cabochon and reflected window light.
	float plane=cos(9.*angle+phase+1.8*sin(3.*angle));
	colour+=vec3(.061,.105,.077)*plane*smoothstep(.35,.68,r)*(1.-smoothstep(.78,.96,r));
	float arc=gauss((r-.76-ripple)/.025)*smoothstep(.24,.62,cos(4.*angle+phase));
	colour+=vec3(.1,.17,.15)*arc;
	colour+=vec3(.17,.22,.23)*smoothstep(.26,.69,shine);
	colour=mix(colour,vec3(1.,.995,1.),smoothstep(.61,.88,shine));
	float glint=gauss(length((q-vec2(.16,-.49))*vec2(6.9,10.)));
	glint+=gauss(length((q-vec2(-.4,.59))*vec2(13.,18.)));
	glint+=gauss(length((q-vec2(-.5,.53))*vec2(22.,20.)));
	glint+=.82*gauss(length((q-vec2(.51,-.55))*vec2(24.,25.)));
	return mix(colour,vec3(1.,1.,1.),sat(glint*1.32));
}
void fragment(){
	vec4 src=texture(TEXTURE,UV);
	vec3 c=src.rgb;
	float v=value(c);
	vec2 xy=floor(UV*dims)+.5;
	vec2 p=xy+origin;
	float w=cloth_tone(c);
	vec3 result=silk(c,0.);
	if(kind==0 || kind==1){
		w=cloth(p,c);
		if (kind==1 && p.x>282. && p.x<389. && p.y>431. && p.y<457.) w=(1.-smoothstep(.30,.52,c.r))*(1.-smoothstep(.01,.06,c.b-c.r));
		if (p.y>640. && v<.355) w=mix(w,src.a,1.-smoothstep(.032,.114,c.b-c.r));
		result=pearl(p,c);
		if(p.y>470.) result=mix(result,vec3(.493,.412,.539),outline(p));
		if(kind==1 && p.y>944. && p.y<1350. && abs(p.x-330.)<172.) w*=1.-smoothstep(.15,.28,c.r-c.g);
	}else if(kind>=2 && kind<=8){
		vec4 r=texture(red,UV);
		vec4 b=texture(black,UV);
		vec3 ref=r.rgb;
		float coverage=leather(p);
		float pigment=smoothstep(.036,.159,r.r-b.r);
		float metal=0.;
		if(kind==2) { // full harness
			metal=coverage;
		}
		if(kind==3 || kind==4){
			metal=coverage;
			if(p.y>710. && kind==3) metal=0.;
			float trim=max(metal,pigment);
			if(p.y>710. && kind==3) trim=0.;
			src.a*=max(trim,smoothstep(.025,.39,occlusion(p,4.)+occlusion(p,9.))*.48);
			if(p.y>710. && kind==3) src.a=0.;
		}
		if(kind==5 || kind==6) metal=coverage;
		if(kind==7) metal=coverage;
		if(kind==8) metal=coverage*step(979.,p.y)*step(304.,p.x)*step(p.x,359.);
		float keep=max(pigment,metal);
		if(kind==2 && p.y>609. && p.y<836.) keep=metal;
		if(kind==5 && p.y<797.) keep=metal;
		if(kind==6) keep=metal;
		if(kind==7){
			keep=max(coverage,smoothstep(.10,.31,r.r-b.r));
			src.a*=max(keep,smoothstep(.025,.39,occlusion(p,4.)+occlusion(p,9.))*.48);
		}
		if(kind==8 && p.y<996.) keep=pigment;
		if(kind==8 && p.y<985.) src.a*=smoothstep(973.,985.,p.y);
		if(kind==2 && p.y<495. && abs(p.x-320.)<41.) keep=pigment;
		if(kind==2 && p.y<475. && abs(p.x-320.)<62.) src.a*=smoothstep(456.,475.,p.y);
		w=(1.-keep)*(1.-smoothstep(.018,.069,ref.b-ref.r));
		result=pearl(p,ref);
		vec3 mauve=mix(vec3(.432,.34,.477),vec3(.966,.884,.938),1.-exp(-5.7*value(ref)));
		result=mix(result,mauve,1.-smoothstep(.10,.277,value(ref)));
		float ao=.165*occlusion(p,2.)+.095*occlusion(p,4.)+.058*occlusion(p,6.)+.041*occlusion(p,9.);
		if(kind==7 || kind==8) ao*=.35;
		if(kind==6) {
			float lip=1.-smoothstep(0.,10.,abs(p.y-(762.-.047*(p.x-230.))));
			result=mix(result,vec3(.843,.703,.767),.5*lip);
		}
		result=mix(result,vec3(.22,.13,.25),ao);
	}else if(kind==9){
		vec4 r=texture(red,UV);
		float keep=leather(p);
		w=(1.-keep)*cloth(p,r.rgb);
		vec4 base=fabric_sample(p);
		result=pearl(p,r.rgb);
		float rim=smoothstep(.0,.94,1.-min(texture(red,UV-vec2(1.5,0.)/canvas).a,texture(red,UV+vec2(1.5,0.)/canvas).a));
		result=mix(result,vec3(.54,.467,.599),rim*.71);
		float ao=.31*occlusion(p,2.)+.14*occlusion(p,5.)+.074*occlusion(p,11.)+.114*occlusion(p,3.3)+.098*occlusion(p,7.1)+.068*occlusion(p,9.);
		result=mix(result,vec3(.255,.156,.278),ao);
		if(length(base.rgb-r.rgb)<.013 && ao<.003){
			result=mix(pearl(p,base.rgb),vec3(.493,.412,.539),outline(p));
			w=cloth(p,base.rgb);
		}
	}else if(kind==10 || kind==11 || kind==12){
		const float span=662.;
		int col=int(xy.x/span)%3;
		vec2 at=xy-vec2(float(col)*span,0.);
		vec3 a=texture(red,at/dims).rgb;
		vec3 b=texture(red,(at+vec2(span,0.))/dims).rgb;
		vec3 d=texture(red,(at+vec2(span*2.,0.))/dims).rgb;
		float strap=smoothstep(.011,.075,max(distance(a,b),distance(a,d)));
		p.x=mod(xy.x,662.);
		p.y=kind==10?mod(xy.y,544.)+400.:(kind==11?xy.y+1168.:xy.y+784.);
		float foot=kind==11?smoothstep(390.,610.,xy.y):0.;
		result=silk(c,foot);
		w=(1.-strap)*(1.-smoothstep(.016,.085,c.b-c.r));
		if(kind!=11 || xy.y<1242.){
			vec4 base=fabric_sample(p);
			if(length(base.rgb-c)<.01){
				result=mix(pearl(p,c),vec3(.493,.412,.539),outline(p)*step(470.,p.y));
				w=cloth(p,c);
			}
		}
		if(kind==11 && xy.y<1242.){
			// Preserve registration where the new plate feathers into the original.
			vec3 original=fabric_sample(p).rgb;
			vec3 white=texture(standing_white,p/canvas).rgb;
			float blend=smoothstep(.006,.08,length(original-c));
			result=mix(white+(.72*(c-original)),result,blend);
			if(length(c-original)<.003) w=1.;
			if(xy.y<19. || (xy.y>=160. && xy.y<166.)) {result=white; w=1.;}
		}
		if(kind==11 && xy.y>=1280. && xy.y<1664.) {
			bool below=xy.y>=1456.;
			p.y=below ? xy.y-1456.+1560. : xy.y-1280.+1456.;
			result=spread_silk(p,c);
			if(below) w=cloth_tone(c)*(1.-strap);
		}
		if(kind==11 && p.y>1468. && p.y<1584. && strap<1.){
			bool spread=xy.y>=1280.;
			vec4 ref=spread ? texture(spread_reference,vec2(p.x,p.y-1456.)/vec2(662.,2400.)) : fabric_sample(p);
			vec3 clean=spread ? spread_silk(p,ref.rgb) : texture(standing_white,p/canvas).rgb;
			float mask=smoothstep(1468.,1490.,p.y)*(1.-smoothstep(1570.,1584.,p.y));
			mask*=smoothstep(184.,221.,p.x)*(1.-smoothstep(453.,497.,p.x))*ref.a;
			float contact=knee_contact(at,p.y>1530.);
			result=mix(result,clean-contact*vec3(.88,1.,.9),mask);
		}
		if(kind==11 && xy.y>=1672.){
			// The three rope grades use the same closed shoe at rows 768..887.
			vec2 shoe=vec2(p.x,xy.y-1672.+768.);
			w=(1.-strap)*(1.-texture(garment,shoe/vec2(662.,1984.)).r)*cloth_tone(c)*(1.-red_dye(c));
		}
		if(p.y<454. && c.r-c.g>.155) w=0.;
	}else if(kind==13 || kind==14){
		vec3 r=texture(red,UV).rgb;
		vec3 b=texture(black,UV).rgb;

		w=(1.-smoothstep(.013,.08,distance(r,b)))*cloth_tone(r)*(1.-texture(garment,UV).r);
		if(kind==14) w*=1.-red_dye(r);
		result=silk(c,1.);
		if(kind==13){
			float row=xy.y;
			if(row<312.) result=spread_silk(vec2(xy.x,1456.+row),c);
			else if(row>=992. && row<1472.) result=spread_silk(vec2(xy.x,1560.+mod(row-992.,240.)),c);
			else if(row>=1744. && row<2128.) result=spread_silk(vec2(xy.x,1456.+mod(row-1744.,192.)),c);
		}
	}else if(kind==15){
		w=cloth_tone(c)*(1.-texture(garment,UV).r);
		if(xy.y>=320. && xy.y<640.) w*=1.-red_dye(c);
		result=silk(c,1.);
		if(xy.y>=640.){
			// Closed shackle plates start and end on the unmodified shin.
			vec2 calf=vec2(xy.x,1888.+mod(xy.y,320.));
			float band_mix=gate(2057.5,2157.5,calf.y,7.5);
			result=mix(texture(standing_white,calf/canvas).rgb,result,band_mix);
			w=mix(1.,w,band_mix);
		}
	}else if(kind==16){
		result=silk(c,1.);
		w=1.-smoothstep(.023,.081,c.b-c.r);
	}else if(kind==17){
		// The cover retains the source's white background for the runtime matte.
		float belts=texture(garment,UV).r;
		float protect=max(belts,1.-smoothstep(.002,.039,c.r-c.b));
		float shadow=1.-smoothstep(.122,.24,v);
		w=(1.-smoothstep(.006,.074,c.b-c.r))*(1.-smoothstep(.84,.99,v))*smoothstep(616.,664.,xy.y);
		if (xy.y<1760.) w*=1.-max(belts*shadow,protect*(1.-smoothstep(.021,.089,c.r-c.b)));
		// Cool shadow along the cover's lower fold shares the leather hue.
		// Follow the strap to the clasp, preserving the original dark outline.
		if (xy.x>360. && xy.x<542. && xy.y>1060. && xy.y<1224.) {
			float seam=525.-.12*(xy.y-1140.)-8.*smoothstep(1180.,1212.,xy.y);
			float fold=(1.-smoothstep(seam-2.,seam+1.,xy.x))*smoothstep(1060.,1110.,xy.y);
			fold*=smoothstep(360.,381.,xy.x)*smoothstep(.079,.166,v)*(1.-smoothstep(.47,.72,v));
			float outside=value(texture(TEXTURE,UV+vec2(-1.,1.)/dims).rgb);
			w=max(w,fold*(1.-smoothstep(.54,.88,outside)));
		}
		if (xy.y>1535. && (xy.x<712. || xy.x>991.)) w=max(w,(1.-smoothstep(.006,.069,c.b-c.r))*(1.-smoothstep(.78,.96,v))*smoothstep(1535.,1685.,xy.y));
	}else if(kind==18){
		w=smoothstep(head-36.,head-19.,xy.y)*(1.-trim_at(xy));
		w*=1.-max(smoothstep(.006,.061,c.b-c.r),red_dye(c));
		result=motion_silk(c,0.);
	}else if((kind>=20 && kind<=23) || kind==25 || kind==31){
		float cover=trim_at(xy);
		float hair=smoothstep(.005,.065,c.b-c.r);
		float dye=red_dye(c);
		float foot=0.;
		w=1.;
		if(kind==20){
			w=max(step(294.,xy.y)*step(xy.x,750.),step(790.,xy.x)*step(xy.x,1078.)*step(xy.y,400.));
			if(xy.y<355. && xy.x<430.) w*=smoothstep(294.,297.,xy.y);
			dye=smoothstep(.234,.378,(c.r-max(c.b,c.g)-.017)/(.12+c.r));
		}else if(kind==31){
			w=1.;
		}else if(kind==21){
			w=step(xy.x,1220.)*step(542.,xy.y)*step(xy.y,3140.);
			if(xy.y<613.) w*=smoothstep(.008,.055,c.r-c.b);
			if(xy.y>1200.) dye=0.;
			if(xy.y>=2310. && xy.x>575.) w=0.;
		}else if(kind==22){
			w=step(791.,xy.x)*step(xy.x,1060.)*step(xy.y,961.);
			if(xy.y>105.) hair=0.;
			foot=smoothstep(565.,855.,xy.y);
			if(xy.y>755.) dye=0.;
			if(xy.y>219. && xy.y<308. && xy.x>915.)
				dye=max(dye,smoothstep(.125,.265,(c.r-max(c.b,c.g)-.017)/(.12+c.r)));
		}else if(kind==23){
			w=step(xy.y,1140.);
			if(xy.x<653. && xy.y<351.) w=0.;
			dye=0.;
			if(xy.x>1040. && xy.x<1380. && xy.y>650.){
				foot=1.;
				hair=0.;
			}else{
				float neutral=1.-smoothstep(.006,.031,c.r-c.b);
				if(xy.x>380. && xy.x<535. && xy.y>370. && xy.y<445.) neutral*=smoothstep(426.,430.,xy.y-.20*max(0.,xy.x-487.));
				if(xy.x<660. && xy.y<615.) cover=max(neutral,cover*(1.-smoothstep(.023,.074,c.r-c.b)));
				if(xy.x>1020. && xy.y<650.) cover=max(cover,neutral*(1.-smoothstep(.026,.075,c.r-c.g))*.22);
			}
		}else{
			// The far shoulder is a separate island above the face and left of the buckle.
			float shoulder=gate(351.,429.,xy.x,3.)*gate(346.,424.,xy.y,3.);
			shoulder*=1.-smoothstep(418.,423.,xy.y-.72*(xy.x-420.));
			shoulder*=1.-smoothstep(426.,429.,xy.x+.034*(xy.y-349.));
			cover*=1.-shoulder;
			w=max(shoulder,step(432.,xy.x))*step(xy.x,1028.);
		}
		w*=1.-max(hair,max(dye,cover));
		result=motion_silk(c,foot);
	}else if(kind==24){
		if(xy.x<720. && xy.y<1080.) w=0.;
		else{
			float cord=smoothstep(.016,.063,c.g-c.b-.16*(c.r-c.g));
			w=1.-max(trim_at(xy),max(cord,smoothstep(.01,.07,c.b-c.r)));
			result=motion_silk(c,0.);
		}
	}else if(kind==26){
		w=step(1370.,xy.x)*step(xy.x,3240.)*(1.-max(trim_at(xy),max(smoothstep(.205,.329,(c.r-max(c.b,c.g)-.02)/(.12+c.r)),smoothstep(.012,.078,c.b-c.r))));
		result=motion_silk(c,smoothstep(836.,1040.,xy.y));
	}else if(kind==27){
		w=step(643.,xy.y)*step(xy.y,2360.)*(1.-max(trim_at(xy),smoothstep(.0,.04,c.b-c.r)));
		result=motion_silk(c,0.);
	}else if(kind==28){
		// Blend the original compression shading into the live white fabric.
		vec2 g=xy-vec2(460.,1150.);
		float dx=g.x-153.;
		float top=38.+(dx<0. ? .0025 : .0019)*dx*dx;
		float bottom=68.+(dx<0. ? .00255 : .00118)*dx*dx;
		if (head>0.) {
			float buckle=smoothstep(69.,77.,g.x)*(1.-smoothstep(114.,120.,g.x));
			top=mix(22.+.00035*dx*dx+.062*max(0.,g.x-155.),20.8,buckle);
			bottom=mix(42.+.00085*dx*dx+.105*max(0.,g.x-141.),47.,buckle);
		} else if(g.x>87. && g.x<147.) {
			top=43.-.16*(g.x-110.);
			bottom=77.-.16*(g.x-110.);
		}
		float mask=smoothstep(top-3.,top+1.,g.y)*(1.-smoothstep(bottom-1.,bottom+3.,g.y));
		float outside=max(top-g.y,g.y-bottom);
		float flank=head>0. ? gate(31.,201.,g.x,1.) : gate(22.,260.,g.x,1.);
		float falloff=1.-smoothstep(1.,17.,outside);
		float margin=head>0. ? min(g.x-31.,201.-g.x) : min(g.x-22.,260.-g.x);
		src.a*=flank*falloff*mix(smoothstep(1.,19.,margin),1.,mask);
		result=pearl(g+vec2(70.,1150.),c);
		result*=1.-.12*exp(-max(0.,outside)*.26);
		w=1.-mask;
	}else if(kind==29){
		w=0.;
		if(p.y>451.) src.a*=max(leather(p),1.-smoothstep(451.,460.,p.y));
	}else if(kind>=40 && kind<=46){
		float protect=texture(garment,UV).r;
		if(kind==40) protect=1.-protect;
		float hair=smoothstep(.006,.062,c.b-c.r);
		w=1.-max(protect,hair);
		result=motion_silk(c,0.);
		if(kind==46){
			// Retain dark metal, but let the fabric colour reach into the ink at the torn edges.
			float hardware=1.-smoothstep(47.,53.,abs(p.x-403.));
			hardware*=smoothstep(439.,452.,p.y);
			hardware=max(hardware,1.-smoothstep(46.,49.,length(p-vec2(406.,395.))));
			float rim=(1.-hardware)*(1.-smoothstep(.19,.52,v));
			result=mix(result,vec3(.83,.73,.79),rim*.28);
			w=mix(w,1.,rim);
		}
		if(kind<=43){
			// Match the standing plate at the feathered margins.
			float edge=1.-smoothstep(.24,.96,src.a);
			vec3 base=texture(standing_white,p/canvas).rgb;
			result=mix(result,base,edge*step(.25,fabric_sample(p).a));
		}
	}else if(kind==48){
		w=texture(garment,UV).r;
		if(w>0.){
			vec4 ball=p.y<450.?vec4(405.9,395.1,44.,46.):(p.y<560.?vec4(402.5,500.4,44.3,44.2):vec4(400.6,602.6,29.6,30.1));
			vec2 q=(p-ball.xy)/ball.zw;
			vec2 uv=vec2(ball.x,ball.y+q.y*ball.w*.38)/dims;
			vec2 offset=vec2((ball.z+3.)/dims.x,0.);
			result=rose_crystal(c,texture(TEXTURE,uv-offset).rgb,texture(TEXTURE,uv+offset).rgb,q,ball.y*.11);
		}
	}else if(kind==47){
		// Blue hem and socks share a feathered seam. Leave the suit and zipper untouched.
		w=smoothstep(2141.,2145.,p.y)*(1.-smoothstep(.018,.132,c.b-c.r));
		result=pearl(p,c);
		// The source has a narrow strip of opaque white matte just inside the alpha edge.
		float edge=max(outline(p),smoothstep(.47,.68,v));
		result=mix(result,vec3(.52,.45,.57),edge);
	}
	COLOR=vec4(mix(c,result,w*step(.001,src.a)),src.a);
}
