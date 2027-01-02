shader_type canvas_item;
render_mode unshaded;

uniform sampler2D poses : filter_nearest, repeat_disable;
uniform int vertex_count;
uniform vec2 travel;
uniform float motion_frame;

uniform sampler2D leather : source_color, filter_linear_mipmap, repeat_disable;
uniform bool hide_upper_band = false;
uniform bool hide_wrist_band = false;
uniform vec2 back_look = vec2(0.0);
varying vec4 motion_tint;
// Rest-frame coordinates keep the flush attached to the face on either motion sheet.
varying vec2 rest_point;
uniform vec3 cheek_heat = vec3(0.0);

vec3 sample_pose(int vertex, int frame) {
	int index = frame * vertex_count + vertex;
	int width = textureSize(poses, 0).x;
	return texelFetch(poses, ivec2(index % width, index / width), 0).rgb;
}

void vertex() {
	rest_point = VERTEX;
	int first = int(floor(motion_frame));
	int second = int(ceil(motion_frame));
	vec3 pose = mix(sample_pose(VERTEX_ID, first), sample_pose(VERTEX_ID, second), fract(motion_frame));
	VERTEX += (pose.rg * 255.0 - vec2(128.0)) * travel / 127.0;
	COLOR.a *= pose.b;
	motion_tint = COLOR;
}

// Upper and lower lids in the unbound portrait's original pixel coordinates.
vec2 near_lids(float x) {
	float h = x - 700.0;
	return vec2(471.5, 497.5) + h * (vec2(0.24, 0.31) + h * vec2(0.004, 0.003));
}

vec2 iris_offset(vec2 p) {
	if (p.x > 642.0 && p.x < 752.0) {
		// Follow the curved opening at constant relative depth as the iris turns.
		vec2 lids = near_lids(p.x);
		float v = (p.y - lids.x) / (lids.y - lids.x);
		if (v <= 0.0 || v >= 1.0) return vec2(0.0);
		float mask = smoothstep(642.0, 680.0, p.x) * (1.0 - smoothstep(724.0, 752.0, p.x));
		float dx = back_look.x * (back_look.x < 0.0 ? 16.0 : 8.0) * mask * smoothstep(0.0, 0.18, min(v, 1.0 - v));
		vec2 src = near_lids(p.x - dx);
		float dy = 4.6 * back_look.y * mask * 4.0 * v * (1.0 - v);
		return vec2(dx, p.y - mix(src.x, src.y, v) + dy);
	}
	// The far eye is foreshortened and partly covered by the fringe.
	float u = p.x - 0.30 * (p.y - 440.0);
	float mask = smoothstep(546.0, 556.0, u) * (1.0 - smoothstep(562.0, 571.0, u));
	mask *= smoothstep(413.0, 429.0, p.y) * (1.0 - smoothstep(451.0, 466.0, p.y));
	float dy = 5.0 * back_look.y;
	return mask * vec2((back_look.x < 0.0 ? 5.6 : 3.0) * back_look.x + 0.30 * dy, dy);
}

#include "res://mods/hypnosis/rear.gdshaderinc"

void fragment() {
#include "res://factory/portrait_guard.gdshaderinc"
	if (back_look != vec2(0.0)) {
		// Atlas UVs follow the animated face and stay valid on downsampled imports.
		vec2 atlas = vec2(2048.0, 4096.0);
		vec2 p = UV * atlas - vec2(8.0);
		vec2 dx = dFdx(UV);
		vec2 dy = dFdy(UV);
		if (p.x > 530.0 && p.x < 752.0 && p.y > 413.0 && p.y < 524.0) {
			COLOR = motion_tint * textureGrad(TEXTURE, UV - iris_offset(p) / atlas, dx, dy);
		}
	}
	if ((hide_upper_band || hide_wrist_band) && textureSize(leather, 0) == ivec2(576, 352)
		&& texelFetch(leather, ivec2(575, 351), 0).a < 0.1) {
		// Torso and glove are separate atlas islands. Leave filtering margins on both patches.
		vec2 px = UV / TEXTURE_PIXEL_SIZE;
		vec2 patch_size = vec2(textureSize(leather, 0));
		vec2 dx = dFdx(px) / patch_size;
		vec2 dy = dFdy(px) / patch_size;
		vec2 upper = px - vec2(480.0, 880.0);
		vec2 wrist = px - vec2(192.0, 2656.0);
		if (hide_upper_band && upper.x >= 16.0 && upper.x < 560.0 && upper.y >= 16.0 && upper.y < 176.0) {
			COLOR = motion_tint * textureGrad(leather, upper / patch_size, dx, dy);
		} else if (hide_wrist_band && wrist.x >= 16.0 && wrist.x < 240.0 && wrist.y >= 16.0 && wrist.y < 144.0) {
			COLOR = motion_tint * textureGrad(leather, (wrist + vec2(0.0, 192.0)) / patch_size, dx, dy);
		}
	}
	if (cheek_heat.z > 0.0) {
		vec2 face = (rest_point - cheek_heat.xy) / vec2(172.0, 138.0);
		float cheeks = 1.0 - smoothstep(.05, 1.08, dot(face,face));
		float skin = smoothstep(.50,.88,COLOR.r)*smoothstep(.02,.11,COLOR.r-COLOR.b)*smoothstep(.29,.6,COLOR.g);
		float flush = cheeks * skin * (.28+.37*cheek_heat.z);
		COLOR.rgb = mix(COLOR.rgb, vec3(1.0,.32,.46), flush);
		COLOR.rgb += vec3(.062,.015,.012) * cheek_heat.z * COLOR.r * COLOR.a;
	}
	if ((rear_tier > 0 || rear_opacity > 0.)) {
		vec2 portrait_point = rest_point;
		vec2 offset_uv = rear_shift(portrait_point, UV);
		vec2 gx = dFdx(UV), gy = dFdy(UV);
		if (offset_uv != vec2(0.)) COLOR.rgb = textureGrad(TEXTURE, UV - offset_uv, gx, gy).rgb;
		COLOR = rear_face(COLOR, portrait_point);
	}
}
