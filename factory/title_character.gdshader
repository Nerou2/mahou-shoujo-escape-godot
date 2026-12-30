shader_type canvas_item;
uniform sampler2D outfit : source_color, filter_linear_mipmap, repeat_disable;

float density(vec3 ink) {
	return 1.0 - min(min(ink.r, ink.g), ink.b);
}

void fragment() {
	vec3 ink = texture(TEXTURE, UV).rgb;
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	vec2 d = max(TEXTURE_PIXEL_SIZE * 1.6, fwidth(UV));
	// Protect eye, hairpin and metal highlights inside this portrait.
	bool head = length((p - vec2(770.0, 330.0)) / vec2(245.0, 284.0)) < 1.0;
	bool chin = p.y < 655.0 && ink.r - ink.g > 0.055;
	bool torso = p.y > 695.0 && p.y < 1860.0 && abs(p.x - 765.0) < 207.0;
	float amount = density(ink);
	float coverage = 1.0;
	if (!head && !chin && !torso && amount < 0.87) {
		// Estimate the foreground from adjacent strands, then remove the white matte.
		vec3 a = texture(TEXTURE, UV + d).rgb;
		vec3 b = texture(TEXTURE, UV - d).rgb;
		vec3 c = texture(TEXTURE, UV + vec2(d.x, -d.y)).rgb;
		vec3 e = texture(TEXTURE, UV - vec2(d.x, -d.y)).rgb;
		float outer = min(min(density(a), density(b)), min(density(c), density(e)));
		float inner = max(max(density(a), density(b)), max(density(c), density(e)));
		float edge = 1.0 - smoothstep(0.025, 0.12, outer);
		float local = max(0.18, inner * 0.86);
		coverage = smoothstep(0.035, 0.13, amount) * mix(1.0, min(1.0, amount / local), edge);
	}
	// All outfits share the coverage computed from the original dark silhouette.
	ink = texture(outfit, UV).rgb;
	vec3 color = 1.0 - (1.0 - ink) / max(coverage, 0.035);
	COLOR = vec4(clamp(color, vec3(0.0), vec3(1.0)), coverage);
}
