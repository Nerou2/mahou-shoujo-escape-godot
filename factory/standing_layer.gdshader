shader_type canvas_item;
#include "res://factory/standing_motion.gdshaderinc"
#include "res://mods/hypnosis/iris.gdshaderinc"

// Gaze profiles start with the unbound and neutral faces.
const int SECOND_TIER_EYES = 2;

float lid_weight(vec2 p, vec2 center, float tilt) {
	vec2 offset = p - center;
	float across = 1.0 - smoothstep(31.0, 48.0, abs(offset.x));
	float along = 1.0 - smoothstep(13.0, 37.0, abs(offset.y - tilt * offset.x));
	return across * along;
}

// The unwrapped rope plates share attachment points at (204,787) and (499,774).
// Move the single-ring atlas samples, leaving the mesh aligned to the torso.
#ifdef WAND_LAYER
#include "res://factory/motor_light.gdshaderinc"
uniform float wand_light = 0.0;
uniform vec2 wand_wave = vec2(0.0);

#include "res://factory/motor_wave.gdshaderinc"
uniform int thigh_bands = 0;
uniform int thigh_ropes = 0;
varying vec2 wand_pos;
#endif
#ifdef RING_LAYER
uniform bool pendant_only = false;
uniform float bell_angle = 0.0;
#endif
#ifdef COLLAR_LAYER
uniform bool over_straps = false;
uniform float bell_angle = 0.0;
uniform vec2 shock_state = vec2(-1.0, 0.0);
#endif
uniform bool rope_rings = false;
uniform float ring_light = -1.0;
// Never compile either accessory mask into the body or face layers.
#ifdef WAIST_LAYER
uniform bool waist_y_only = false;
#endif
#ifdef TRIM_HARNESS
varying vec2 harness_pos;
#endif
#ifdef GARTER_LAYER
uniform int garter_pose = 0;
#endif

void vertex() {
#ifdef WAND_LAYER
	wand_pos = VERTEX - vec2(120.,1080.);
#endif
	vec2 p = VERTEX;
	face_point = p;
#ifdef TRIM_HARNESS
	harness_pos = p;
#endif
#ifdef GARTER_LAYER
	// Keep the buckle on the same leg when the hand silhouette changes.
	if (garter_pose == 1) p.x = 214.0 + (p.x - 214.0) * 1.024;
	if (garter_pose == 2) p.x = 73.0 + (p.x - 73.0) * 1.178;
#endif
	if (rope_rings) {
		vec2 shift = p.x < 331.0 ? vec2(-9.0, 18.0) : vec2(2.0, 17.0);
		UV += shift * TEXTURE_PIXEL_SIZE;
	}
	#ifdef RING_LAYER
	bool left = p.x < 331.0;
	if (pendant_only) p += left ? vec2(8.,11.) : vec2(-6.,9.);
	if (bell_angle != 0.0) {
		vec2 pivot = left ? vec2(194.,812.) : vec2(506.,801.);
		if (pendant_only) pivot = left ? vec2(202.,833.) : vec2(498.,818.);
		float a = bell_angle * (left ? 1.0 : 0.85) * smoothstep(pivot.y-5.,pivot.y+19.,p.y);
		vec2 d = p - pivot;
		p = pivot + vec2(d.x*cos(a)-d.y*sin(a),d.x*sin(a)+d.y*cos(a));
	}
#endif
	#ifdef COLLAR_LAYER
	// Pin the strap and the outside of the feathered patch to the neckline.
	vec2 d = p - vec2(333.0, 468.0);
	float weight = smoothstep(0.0, 11.0, d.y) * (1.0 - smoothstep(40.0, 51.0, d.y))
		* (1.0 - smoothstep(18.0, 36.0, abs(d.x)));
	float a = shock_state.x < 0.0 ? bell_angle * 0.52 * weight : 0.0;
	p += vec2(d.x*cos(a)-d.y*sin(a), d.x*sin(a)+d.y*cos(a)) - d;
#endif
	VERTEX = standing_position(p);
	if (eye_profile == SECOND_TIER_EYES) {
		VERTEX.y -= 7.0 * lid_weight(p, vec2(273.0, 298.0), 0.17)
			+ 5.0 * lid_weight(p, vec2(400.0, 320.0), 0.24);
	}
}

#ifdef INSERT_LAYER
#include "res://factory/motor_light.gdshaderinc"
uniform float insert_light = 0.0;
uniform bool upper_band = false;
uniform bool garter = false;
#endif

#include "res://mods/hypnosis/rear.gdshaderinc"

void fragment() {
#include "res://factory/portrait_guard.gdshaderinc"
	COLOR.rgb = iris_colour(COLOR.rgb);
#ifdef SUIT_SHELL
	// Only the neck-to-ankle garment fades. The face and shoes are separate layers.
	float row = UV.y / TEXTURE_PIXEL_SIZE.y;
	COLOR.a *= smoothstep(401.0, 430.0, row) * (1.0 - smoothstep(2128.0, 2152.0, row));
#endif
#ifdef COLLAR_LAYER
	if (shock_state.x >= 0.) {
		// Sample the supplied faceplate directly. Only the lamps follow the live tier.
		vec2 px = UV / TEXTURE_PIXEL_SIZE;
		bool black = px.x > 870. && px.x < 1760.;
		float center = px.x < 870. ? 509.5 : (black ? 1401. : 2285.);
		float pitch = px.x < 870. ? 36. : 35.;
		float row = clamp(round((px.y - 188.) / pitch), -1., 1.);
		vec2 dist = abs(px - vec2(center, 188. + row * pitch));
		float lamp = 1. - smoothstep(0., 4., max(dist.x - (black ? 26. : 30.), dist.y - 10.));
		vec3 light = mix(vec3(.19,.23,.28), vec3(.38,.98,1.), step(2. - row,shock_state.x));
		COLOR.rgb = mix(COLOR.rgb,light,lamp);
		float face = 1. - smoothstep(91., 105., max(abs(px.x - center + 60.) * .58, abs(px.y - 186.)));
		if (shock_state.x == 0.) COLOR.rgb *= 1. - .48 * face;
		COLOR.rgb = mix(COLOR.rgb, vec3(1.,.93,.68), shock_state.y * .74 * face);
	} else if (over_straps) {
		// Keep the choker and pendant, but let the shoulder straps meet their ring.
		vec2 collar_px = UV / TEXTURE_PIXEL_SIZE;
		float edge = min(collar_px.y - 45., length(collar_px - vec2(71.,65.)) - 21.);
		COLOR.a *= 1. - smoothstep(0., 2., edge);
	}
#endif
#ifdef RING_LAYER
	if (pendant_only) {
		vec2 px = UV / TEXTURE_PIXEL_SIZE;
		vec2 hook = px.x < 192.0 ? vec2(40.,110.) : vec2(350.,97.);
		COLOR.a *= smoothstep(-2.,0., px.y - hook.y)
			* (1. - smoothstep(3.,5.,abs(px.x - hook.x)) * (1. - smoothstep(5.,10.,px.y - hook.y)));
	}
#endif
#ifdef INSERT_LAYER
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	COLOR.rgb = motor_light(COLOR.rgb, pixel - vec2(104.5,97.0), insert_light);
	// Fade the backing cloth before the upper thigh plate, including its knot.
	if (garter) {
		// The single-leg strap sits higher than the paired belts, beside the tip.
		float side = 89.0 + (pixel.y - 105.0) * 0.24;
		float fade = smoothstep(102.0, 112.0, pixel.y);
		COLOR.a *= mix(1.0, smoothstep(side - 5.0, side, pixel.x), fade);
		float end = 142.0 - smoothstep(6.0, 32.0, abs(pixel.x - 104.5)) * 20.0;
		COLOR.a *= 1.0 - smoothstep(end, end + 5.0, pixel.y);
	} else if (upper_band) {
		float hem = 145.0 - min(30.0, abs(pixel.x - 104.5) * 0.46);
		COLOR.a *= 1.0 - smoothstep(hem, hem + 7.0, pixel.y);
	}
#endif
#ifdef WAND_LAYER
	// Both versions share the switch in texture space, even when their margins differ.
	COLOR.rgb = motor_light(COLOR.rgb, UV / TEXTURE_PIXEL_SIZE - vec2(264.5,188.0), wand_light);
	// Keep the arcs behind the head and under the existing strap masks.
	vec2 head = UV / TEXTURE_PIXEL_SIZE - vec2(266.0,79.0);
	if (wand_wave.y > 0.0 && abs(head.y) < 60.0) {
		vec4 arc = pulse_arcs(head, wand_wave);
		float extra = arc.a * (1.0 - COLOR.a);
		COLOR.rgb = mix(COLOR.rgb, arc.rgb, extra / max(COLOR.a + extra, 0.0001));
		COLOR.a += extra;
	}
	// Leg plates already include the fabric. Reveal only their fastenings.
	for (int i=0;i<2;i++) {
		if ((thigh_bands & (1<<i))==0) continue;
		float u=wand_pos.x;
		float dx=abs(u-214.);
		float top=i==0 ? 153. : 289.;
		float bottom=i==0 ? 191. : 327.;
		if ((thigh_ropes & (1<<i))!=0) {
			top=(i==0 ? 157. : 294.)-dx*.36;
			bottom=(i==0 ? 182. : 318.)-dx*.11;
			if(dx<15.) {top=i==0 ? 151. : 285.;bottom=i==0 ? 190. : 331.;}
		} else if (abs(u-209.-float(i)*9.)<27.) {
			top-=3.;
			bottom+=1.;
		}
		float dist=max(top-wand_pos.y,wand_pos.y-bottom);
		COLOR.a*=smoothstep(-.5,1.,dist);
		COLOR.rgb*=mix(.76,1.,smoothstep(1.,7.,dist));
	}
#endif
#ifdef TRIM_HARNESS
	// End the lower strap inside the opaque silver band, in neutral portrait space.
	float flank = abs(harness_pos.x - 332.0);
	float hem = 1028.0 - 0.56 * max(flank - 110.0, 0.0) - 3.1 * max(flank - 177.0, 0.0);
	COLOR.a *= 1.0 - smoothstep(hem - 1.0, hem + 1.0, harness_pos.y);
#endif
#ifdef GARTER_LAYER
	if (garter_pose != 0) {
		vec2 px = UV / TEXTURE_PIXEL_SIZE;
		vec4 bounds = garter_pose == 2 ? vec4(487.0,1163.0,663.0,1213.0) : vec4(474.0,1175.0,723.0,1265.0);
		vec2 edge = min(px - bounds.xy, bounds.zw - px);
		float feather = smoothstep(0.0, 5.0, min(edge.x, edge.y));
		// Exclude the light background at the silhouette without dimming the buckle.
		feather *= mix(1.0 - smoothstep(0.38, 0.7, COLOR.b), 1.0, smoothstep(6.0, 33.0, edge.x));
		if (garter_pose == 2) {
			// Let the belt disappear behind the curved edge of the hand.
			float dy = max(0.0, 1195.0 - px.y);
			float hand = 651.0 + .019 * dy * dy;
			feather *= 1.0 - smoothstep(hand - .8, hand + .8, px.x);
		}
		COLOR.a *= feather;
	}
#endif
#ifdef WAIST_LAYER
	if (waist_y_only) {
		// Follow the two lower strands up the flanks in each 662 px dye frame.
		vec2 px = UV / TEXTURE_PIXEL_SIZE;
		float dx = abs(mod(px.x, 662.0) - 333.0);
		float edge = 269.0 - 0.42 * dx - 0.98 * max(dx - 94.0, 0.0);
		COLOR.a *= smoothstep(edge - 2.0, edge + 1.0, px.y);
	}
#endif
	// Only the pink enamel and its spill change.
	if (ring_light >= 0.0) {
		float tint = smoothstep(0.035, 0.18, COLOR.b - COLOR.g);
		vec3 metal = vec3(0.41, 0.37, 0.48) * (0.5 + COLOR.g);
		COLOR.rgb = mix(COLOR.rgb, mix(metal, COLOR.rgb + vec3(0.12,0.035,0.12),ring_light), tint);
	}
	if (suit_rear && (rear_tier > 0 || rear_opacity > 0.)) {
		vec2 portrait_point = face_point;
		vec2 offset_uv = rear_shift(portrait_point, UV);
		vec2 gx = dFdx(UV), gy = dFdy(UV);
		if (offset_uv != vec2(0.)) COLOR.rgb = textureGrad(TEXTURE, UV - offset_uv, gx, gy).rgb;
		COLOR = rear_face(COLOR, portrait_point);
	}
}
