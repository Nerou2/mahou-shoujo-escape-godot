shader_type canvas_item;
render_mode unshaded;

// Project the window frames onto the same grid as the furniture.
float sunlight(vec2 p, float width, float depth) {
	float v = p.y/depth;
	float u = (p.x - p.y*0.32) / width + 0.5;
	float band = abs(fract(u * 3.0) - 0.5);
	float penumbra = 0.035 + 0.15 * clamp(v, 0.0, 1.0);
	float panes = 1.0 - smoothstep(0.45-penumbra, 0.45+penumbra, band);
	float falloff = (1.0-smoothstep(0.0, 1.0, v)) * smoothstep(-0.045,0.0,v);
	float frame = 1.0 - smoothstep(0.46,0.55,abs(u-0.5));
	return frame * falloff * (0.12 + 0.88*panes);
}

float pool(vec2 p, vec2 center, vec2 scale) {
	vec2 d = (p-center)/scale;
	return max(0.0, 1.0-dot(d,d));
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	vec2 p = (floor(UV/TEXTURE_PIXEL_SIZE) + 0.5) * 0.25 - vec2(0.0,78.0);
	float sun = sunlight(vec2(105.0-p.y,p.x-7.0),44.0,95.0);
	sun += sunlight(vec2(p.x-36.0,179.0-p.y),46.0,72.0);
	sun += sunlight(vec2(p.x-184.0,188.0-p.y),59.0,100.0);
	sun += sunlight(vec2(-22.0-p.y,p.x-7.0),32.0,89.0);
	sun += sunlight(p-vec2(203.0,-70.0),54.0,75.0);
	sun += sunlight(p-vec2(321.0,-50.0),39.0,72.0);
	sun += sunlight(vec2(p.x-351.0,179.0-p.y),40.0,98.0);
	sun += sunlight(vec2(p.y-107.0,418.0-p.x),46.0,96.0);
	float warm = pool(p,vec2(49.0,19.0),vec2(36.0,34.0));
	warm += pool(p,vec2(15.0,169.0),vec2(42.0,33.0));
	warm += pool(p,vec2(363.0,-40.0),vec2(35.0,39.0));
	warm += pool(p,vec2(87.0,-44.0),vec2(33.0,32.0));
	float sky = pool(p,vec2(199.0,48.0),vec2(67.0,60.0));
	float focus = pool(p,vec2(68.0,84.0),vec2(70.0,67.0));
	focus += pool(p,vec2(316.0,123.0),vec2(60.0,68.0));
	focus += pool(p,vec2(318.0,-5.0),vec2(54.0,56.0));
	vec3 shade = texel.rgb * vec3(0.86,0.845,0.925) + vec3(0.015,0.003,0.037);
	shade += texel.rgb * (focus*0.13 + sky * vec3(0.09,0.15,0.19));
	shade += warm*warm * vec3(0.22,0.145,0.024);
	sun = min(sun, 1.0);
	shade += (vec3(0.165,0.135,0.07) + texel.rgb * 0.12) * sun;
	shade -= max(vec3(0.0), shade - vec3(0.88)) * 0.61;
	// Sunlit dust drifts independently of the camera.
	vec2 grain = floor(p*2.0)*0.5 + vec2(0.6*sin(TIME),TIME*1.75);
	vec2 cell = floor(grain/12.0);
	float seed = fract(sin(dot(cell,vec2(12.9,76.7)))*4829.0);
	vec2 mote = fract(grain/12.0) - vec2(0.16+seed*.68,0.5+0.27*sin(seed*20.0));
	float pulse = 0.5+0.5*sin(TIME*2.1+seed*28.0);
	shade += vec3(1.0,0.93,0.65)*sun*pulse*(1.0-smoothstep(0.016,0.067,length(mote)));
	COLOR = vec4(shade,texel.a);
}
