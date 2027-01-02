// Rest-space landmarks keep the iris and the visor on the same moving mesh.
uniform vec4 rear_eyes = vec4(0.0);
uniform vec4 rear_fit = vec4(0.0);
uniform int rear_tier = 0;
uniform float rear_opacity = 0.0;
uniform sampler2D rear_screen : source_color, filter_linear_mipmap, repeat_disable;

uniform vec4 rear_brow_l = vec4(0.);
uniform vec4 rear_brow_r = vec4(0.);

// Move the painted brow and upper lid in rest space. The local UV Jacobian
// carries the displacement across different atlas packing and mobile downsampling.
vec2 rear_shift(vec2 p, vec2 uv) {
	if (rear_tier != 3 || rear_opacity >= 1. || rear_eyes.z <= rear_eyes.x) return vec2(0.);
	vec2 dx = dFdx(p), dy = dFdy(p);
	vec2 tx = dFdx(uv), ty = dFdy(uv);
	vec2 axis = normalize(rear_eyes.zw - rear_eyes.xy);
	vec2 normal = vec2(-axis.y,axis.x);
	bool right = dot(p - (rear_eyes.xy + rear_eyes.zw)*.5, axis) > 0.;
	vec2 eye = right ? rear_eyes.zw : rear_eyes.xy;
	vec2 d = p - eye;
	float w = rear_fit.w;
	if (dot(d,d) > 13000.*w*w) return vec2(0.);
	float lid = (1.-smoothstep(10.,41.,abs(dot(d,axis))/w)) *
			(1.-smoothstep(3.,23.,abs(dot(d,normal)/w+13.)));
	float shift = 5.0 * w * lid;
	vec4 line = right ? rear_brow_r : rear_brow_l;
	if (line.z > line.x) {
		vec2 mid = (line.xy+line.zw)*.5;
		float along = dot(p-mid,axis);
		float half_width = dot(line.zw-line.xy,axis)*.5;
		float slope = dot(line.zw-line.xy,normal) / max(2.*half_width,1.);
		float mask = (1.-smoothstep(half_width,half_width+28.,abs(along))) *
				(1.-smoothstep(6.,44.,abs(dot(p-mid,normal)-4.)));
		shift += clamp(3.-along*slope*.82,-10.,13.)*mask;
	}
	float det = dx.x*dy.y-dx.y*dy.x;
	if (abs(shift) < .01 || abs(det)<.000001) return vec2(0.);
	vec2 delta = ((normal.x*dy.y-normal.y*dy.x)*tx + (dx.x*normal.y-dx.y*normal.x)*ty)/det;
	return shift * delta;
}

vec4 rear_face(vec4 ink, vec2 p) {
	if ((rear_tier == 0 && rear_opacity <= 0.0) || rear_eyes.z <= rear_eyes.x) return ink;
	vec2 mid = (rear_eyes.xy + rear_eyes.zw) * 0.5;
	vec2 rel = p - mid;
	if (abs(rel.y) > 210.0 || abs(rel.x) > 350.0) return ink;
	vec2 axis = normalize(rear_eyes.zw - rear_eyes.xy);
	vec2 up = vec2(-axis.y, axis.x);
	bool right = dot(rel, axis) > 0.0;
	bool near_eye = right == (rear_fit.x > mid.x);
	if (rear_tier > 0) {
		vec2 d = p - (right ? rear_eyes.zw : rear_eyes.xy);
		vec2 local = vec2(dot(d,axis),dot(d,up));
		vec2 q = local / ((near_eye ? vec2(23.,19.) : vec2(14.,17.)) * rear_fit.w);
		float rim = 1.0 - smoothstep(0.86,1.12,length(q));
		float cool = smoothstep(0.025,0.135,ink.b-ink.r) * smoothstep(-0.08,0.015,ink.g-ink.r);
		float light = dot(ink.rgb,vec3(.22,.6,.18));
		vec3 rose = mix(vec3(.37,.12,.63),vec3(1.,.60,.94),smoothstep(.16,.91,light));
		if (rear_tier == 3) {
			float glint = smoothstep(.58,.85,light) * (1.0-smoothstep(.55,.85,length(q)));
			cool = max(cool,glint);
			rose = mix(vec3(.49,.20,.64),vec3(.88,.49,.83),smoothstep(-.8,.6,q.y));
		}
		ink.rgb = mix(ink.rgb,rose,rim * cool * (rear_tier == 1 ? .63 : 1.));
	}
	if (rear_opacity <= 0.0) return ink;
	vec2 lens = vec2(dot(rel,axis)/rear_fit.z,dot(rel,up)/rear_fit.w);
	vec2 ear = rear_fit.xy;
	vec2 joint = mid + (ear.x > mid.x ? 104. : -104.) * rear_fit.z * axis;
	vec2 strap = ear - joint;
	float t = clamp(dot(p-joint,strap)/max(dot(strap,strap),1.),0.,1.);
	float edge = length(p-joint-strap*t)/rear_fit.w;
	float band = (1.-smoothstep(14.,16.,edge)) * (1.-smoothstep(.78,1.,t));
	vec3 strap_color = mix(vec3(.22,.19,.29),vec3(.09,.07,.14),smoothstep(9.,14.,edge));
	ink.rgb = mix(ink.rgb,strap_color,band*rear_opacity);
	if (abs(lens.x) <= 119. && abs(lens.y) <= 62.) {
		// Undo the front plate's 11 degree head angle, preserving readable lettering.
		vec2 uv = (vec2(338.,303.) + mat2(vec2(.962,.187), vec2(-.189,.972)) * lens) / vec2(662.,2410.);
		vec4 shell = textureLod(rear_screen,uv,0.0);
		ink = mix(ink,vec4(shell.rgb,1.),shell.a*rear_opacity);
	}
	return ink;
}
