shader_type canvas_item;
render_mode unshaded;

uniform bool travelling = false;
uniform float coverage : hint_range(0.0, 1.0) = 0.0;

float star(vec2 p) {
	vec2 v = abs(p);
	return 1.0 - smoothstep(0.93, 1.06, v.x + v.y + 11.0 * v.x * v.y);
}

void fragment() {
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = (UV - 0.5) * size;
	vec2 q = abs(p);
	// A softly curved four-point aperture, sized to reach every corner.
	float radius = length(p);
	float d = (radius + 0.50 * (q.x + q.y)) / (0.5 * length(size) + 0.25 * (size.x + size.y));
	float edge = d - mix(1.08, -0.055, coverage);
	float mask = smoothstep(-0.022,0.004,edge);
	float border = exp(-abs(edge)*49.0);
	vec3 night = mix(vec3(0.054,0.057,0.15), vec3(0.23,0.15,0.37), exp(-3.4*d));
	vec3 gold = vec3(1.0,0.84,0.55);
	vec3 color = night + vec3(0.37,0.31,0.85)*border;
	color = mix(color, gold, 1.0 - smoothstep(0.001,0.0035,abs(edge-0.005)));
	color += vec3(0.43,0.35,0.6)*(1.0-smoothstep(0.0,0.002,abs(edge-0.019)));
	vec2 z = p / min(size.x,size.y);
	float t = smoothstep(0.65,1.0,coverage);
	float a = 0.55 * (1.0-t);
	mat2 turn = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	z = turn*z;
	float r = length(z);
	float orbit = 0.052 + 0.034 * (1.0-t);
	float ring = 1.0-smoothstep(0.0,0.0016,abs(r-orbit));
	float sparks = star((abs(z)-vec2(orbit,0.0))/0.011) + star((abs(z)-vec2(0.0,orbit))/0.011);
	float emblem = star(z/0.045) + 0.44*star(vec2(z.x+z.y,z.y-z.x)/0.024);
	if (!travelling) color += t * (gold*(emblem + sparks + ring*0.52) + vec3(0.45,0.31,0.76)*exp(-36.0*r));
	COLOR = vec4(color,max(mask, t * min(1.0,emblem + sparks + ring)));
}
