shader_type canvas_item;
#include "res://factory/standing_motion.gdshaderinc"

uniform sampler2D patches : source_color, PLATE_FILTER, repeat_disable;
uniform int rope_grade = 2;
uniform bool taped = false;
uniform float tape_top;
uniform float waist;
uniform vec4 eyes;
uniform vec2 head_shift;
uniform float crown;
varying vec4 tint;

const vec2 canvas = vec2(1076.0, 1612.0);
const vec2 atlas = vec2(1920.0, 1152.0);

void vertex() {
	// Register the same Cubism track to each plate's eyes, shoulders and waist.
	vec2 eye = (eyes.xy + eyes.zw) * 0.5;
	float y = VERTEX.y;
	float v = y < waist ? mix(0.16, 0.57, clamp((y - eye.y) / (waist - eye.y), 0.0, 1.0))
			: mix(0.57, 0.88, (y - waist) / (canvas.y - waist));
	vec2 delta = standing_shift(vec2(UV.x, v)) * 0.64;
	// Rotate the face as a unit. Keep the hands, tape and knots on the torso mesh.
	vec2 axis = VERTEX - eye;
	vec2 head = head_shift + vec2(-axis.y, axis.x) * (0.013 * suit_pose.x);
	delta = mix(head, delta, smoothstep(eye.y + 78.0, eye.y + 266.0, y));
	// The prayer plate ends across the crown. Curve that mesh edge above the fringe.
	float u = (VERTEX.x - 535.0) / 126.0;
	delta.y -= crown * max(0.0, 1.0 - u * u) * (1.0 - smoothstep(0.0, 168.0, y));
	delta.y *= 1.0 - smoothstep(canvas.y - 120.0, canvas.y, y);
	VERTEX += delta + hook_follow(y);
	tint = COLOR;
}

float iris(vec2 offset, float tilt, vec2 radius) {
	offset.y -= tilt * offset.x;
	return 1.0 - smoothstep(0.38, 1.0, length(offset / radius));
}

#include "res://mods/hypnosis/rear.gdshaderinc"

void fragment() {
#include "res://factory/portrait_guard.gdshaderinc"
	vec2 p = UV * canvas;
	float tilt = (eyes.w - eyes.y) / (eyes.z - eyes.x);
	float tracking = iris(p - eyes.xy, tilt, vec2(21.0, 15.0)) + iris(p - eyes.zw, tilt, vec2(28.0, 16.0));
	vec2 dx = dFdx(p) / atlas;
	vec2 dy = dFdy(p) / atlas;
	vec4 art = SAMPLE_PLATE(TEXTURE, UV - tracking * look * vec2(4.8, 2.4) / canvas, dFdx(UV), dFdy(UV));
	// Two dye columns over the original red. Each tape patch includes its own
	// repainted wrist edge, but the tape itself stays silver in all grades.
	float x = p.x - 192.0;
	if (x >= 0.0 && x < 640.0 && textureSize(patches, 0) == ivec2(atlas) && CLEAR_MARGIN(patches)) {
		if (rope_grade != 3 && p.y >= 432.0 && p.y < 1584.0) {
			vec2 dye_uv = vec2(x + (rope_grade == 4 ? 640.0 : 0.0), p.y - 432.0);
			vec4 dye = SAMPLE_PLATE(patches, dye_uv / atlas, dx, dy);
			art.rgb = mix(art.rgb, dye.rgb, dye.a);
		}
		if (taped && p.y >= tape_top && p.y < tape_top + 384.0) {
			vec2 tape_uv = vec2(x + 1280.0, p.y - tape_top + float(rope_grade - 2) * 384.0);
			vec4 tape = SAMPLE_PLATE(patches, tape_uv / atlas, dx, dy);
			art.rgb = mix(art.rgb, tape.rgb, tape.a);
			art.a = max(art.a, tape.a);
		}
	}
	COLOR = tint * art;
	if ((rear_tier > 0 || rear_opacity > 0.)) {
		vec2 portrait_point = UV * canvas;
		vec2 offset_uv = rear_shift(portrait_point, UV);
		vec2 gx = dFdx(UV), gy = dFdy(UV);
		if (offset_uv != vec2(0.)) COLOR.rgb = textureGrad(TEXTURE, UV - offset_uv, gx, gy).rgb;
		COLOR = rear_face(COLOR, portrait_point);
	}
}
