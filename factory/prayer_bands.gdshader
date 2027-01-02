shader_type canvas_item;
render_mode unshaded;

// Both costumes share these two fastenings on the rear portrait.
uniform bool hide_upper_band = false;
uniform bool hide_wrist_band = false;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

// Quadratic bow tails stay in front of the exposed leather.
float loop_distance(vec2 p, vec2 a, vec2 control, vec2 b) {
	vec2 delta = b - a;
	float t = clamp(dot(p - a, delta) / dot(delta, delta), 0.0, 1.0);
	for (int i=0; i<4; i++) {
		vec2 first = mix(a, control, t);
		vec2 second = mix(control, b, t);
		vec2 slope = second - first;
		t = clamp(t + 0.5 * dot(p - mix(first, second, t), slope) / dot(slope, slope), 0.0, 1.0);
	}
	return length(p - mix(mix(a, control, t), mix(control, b, t), t));
}

#include "res://mods/hypnosis/rear.gdshaderinc"

void fragment() {
#include "res://factory/portrait_guard.gdshaderinc"
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 p = UV / px - vec2(300.0, 1120.0);
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	if (hide_upper_band && p.y > 490.0 && p.y < 712.0) {
		// Continue the tapered leather panels around the central stitched seam.
		float side = p.x - (553.0 - (p.y - 490.0) * 0.029);
		float outside = max(abs(side) - 63.0, 0.0);
		float slope = sign(side) * outside * 0.0012;
		float edge = min(p.x - 136.0 - (p.y - 490.0) * 0.386, 971.0 - p.x - (p.y - 490.0) * 0.467);
		if (edge > 0.0) {
			vec2 travel = vec2(-slope - 0.029, 1.0) * px;
			float source_y = 712.0 + 0.125 * (p.y - 712.0);
			vec4 backing = textureGrad(TEXTURE, UV + travel * (source_y - p.y), dx, dy);
			float start = abs(side) < 74.0 ? 478.0 : 490.0;
			vec4 top = textureGrad(TEXTURE, UV + travel * (start - p.y), dx, dy);
			if (abs(side) > 106.0 && abs(side) < 160.0) top = backing;
			backing = mix(top, backing, smoothstep(490.0,681.0,p.y));
			if (p.y < 585.0 && p.x > 405.0 && p.x < 725.0) {
				float left = loop_distance(p,vec2(424.0,485.0),vec2(397.0,542.0),vec2(451.0,551.0));
				left = min(left,loop_distance(p,vec2(451.0,551.0),vec2(489.0,558.0),vec2(505.0,485.0)));
				float right = loop_distance(p,vec2(617.0,485.0),vec2(625.0,595.0),vec2(679.0,571.0));
				right = min(right,loop_distance(p,vec2(679.0,571.0),vec2(721.0,558.0),vec2(695.0,485.0)));
				float d = min(left,right);
				backing.rgb *= 0.53 + 0.47 * smoothstep(4.0,11.0,d);
				vec3 silk = vec3(0.99,0.95,0.94) - vec3(0.34,0.37,0.33)*smoothstep(1.0,5.0,d);
				backing.rgb = mix(backing.rgb, silk, 1.0 - smoothstep(4.5,6.3,d));
			}
			backing *= tint;
			float blend = min(smoothstep(0.0, 4.0, edge), smoothstep(0.0, 9.0, min(p.y - 490.0, 712.0 - p.y)));
			COLOR = mix(COLOR, backing, blend);
		}
	}
	if (hide_wrist_band && p.y > 149.0 && p.y < 259.0 && p.x > 397.0 && p.x < 724.0) {
		float x = p.x - 553.0;
		float rim = 231.0 + 0.00057 * x * x;
		float w = 140.0 + (p.y-150.0)*0.16;
		float edge = w - abs(x);
		float sy = 145.0 - (p.y - 155.0) * 0.63;
		vec2 sample_uv = vec2(852.0 + x * (137.0/w), 1120.0 + sy) * px;
		vec4 cuff = textureGrad(TEXTURE, sample_uv, dx, dy);
		vec4 seam = textureGrad(TEXTURE, UV, dx, dy);
		if (abs(x) < 79.0) {
			seam = textureGrad(TEXTURE, UV + vec2(0.0, 254.0 - p.y) * px, dx, dy);
		}
		vec4 backing = mix(cuff, seam, smoothstep(rim - 1.0, rim + 2.0, p.y));
		if (abs(x) > 65.0 && abs(x) < 140.0) {
			float piping = 1.0 - smoothstep(2.0, 4.5, abs(p.y - rim - 4.0));
			backing.rgb = mix(backing.rgb, vec3(0.30,0.27,0.31), piping);
		}
		if (edge < 0.0) {
			vec4 exterior = textureGrad(TEXTURE, UV + vec2(736.0 - p.x, 0.0) * px, dx, dy);
			if (x < 0.0) exterior = textureGrad(TEXTURE, UV + vec2(395.0 - p.x, 0.0) * px, dx, dy);
			backing = mix(backing,exterior,smoothstep(0.0,3.0,-edge));
		}
		float blend = smoothstep(149.0, 158.0, p.y) * smoothstep(398.0,404.0,p.x) * (1.0-smoothstep(720.0,724.0,p.x))
				* (1.0 - smoothstep(rim + 19.0, rim + 25.0, p.y));
		COLOR = mix(COLOR, backing * tint, blend);
	}
	if ((rear_tier > 0 || rear_opacity > 0.)) {
		vec2 portrait_point = UV * vec2(1680.,3224.);
		vec2 offset_uv = rear_shift(portrait_point, UV);
		vec2 gx = dFdx(UV), gy = dFdy(UV);
		if (offset_uv != vec2(0.)) COLOR.rgb = textureGrad(TEXTURE, UV - offset_uv, gx, gy).rgb;
		COLOR = rear_face(COLOR, portrait_point);
	}
}
