uniform vec2 field_size = vec2(1.0);
uniform vec4 guards[16];
uniform int guard_count = 0;
uniform vec2 kick = vec2(0.0);
uniform vec2 kick_origin = vec2(0.0);
uniform bool impact_pass = false;
varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

float clear_of_ui(vec2 at) {
	float weight = 1.0;
	for (int i = 0; i < guard_count; i++) {
		vec2 gap = max(guards[i].xy - at, at - guards[i].zw);
		weight = min(weight, smoothstep(0.0, 8.0, max(gap.x, gap.y)));
	}
	return weight;
}

float visibility_at(vec2 at) {
	float weight = clear_of_ui(at);
	vec2 uv = at / field_size;
	vec2 border = min(uv, 1.0 - uv);
	float edge = min(border.x / 0.20, border.y / 0.225);
#ifdef REFRACT
	return weight * (1.0 - 0.38 * smoothstep(0.78, 1.5, edge));
#else
	return weight * (1.0 - smoothstep(0.82, 1.0, edge));
#endif
}

// Several independently opening pores eat into the same membrane.
float membrane(vec2 p, float seed, float split) {
	float lip = 0.78 + 0.083 * sin(10.0 * p.x + seed) + 0.052 * sin(19.0 * p.y - seed)
		+ 0.031 * sin(31.0 * (p.x + p.y));
	vec2 axis = vec2(cos(seed), sin(seed));
	vec2 side = vec2(-axis.y, axis.x);
	float a = length(p - 0.38 * axis) - 1.34 * smoothstep(0.03, 1.0, split);
	float b = length(p + 0.32 * axis + 0.28 * side) - 1.17 * smoothstep(0.14, 0.96, split);
	float c = length(p + 0.24 * axis - 0.40 * side) - 1.22 * smoothstep(0.24, 0.99, split);
	float pores = min(a, min(b, c)) + 0.027 * sin(16.0 * p.y + seed) * sin(12.0 * p.x);
	return max(length(p) - lip, -pores - 0.035);
}

float contour(vec2 p, float kind, float seed, float rupture, float viscosity) {
	float t = p.y * 0.5 + 0.5;
	float bend = sin(t * 6.0 + seed) * 0.085 + sin(t * 12.0 - seed) * 0.035;
	if (kind < 0.5) {
		p.x += 0.035 * sin(6.0 * p.y + seed);
		float tail = 0.43 - 0.27 * smoothstep(0.16, 0.85, rupture);
		p.x *= 1.23 / mix(tail, 1.0, smoothstep(-0.90, 0.53, p.y));
		return length(p) - 0.91;
	}
	if (kind > 6.5) {
		float angle = atan(p.y, p.x + 0.00001);
		float arc = sin(5.0 * angle + seed) + 0.48 * cos(8.0 * angle);
		float ring = abs(length(p) - 0.77 - 0.027 * arc) - 0.054 * (1.0 - rupture);
		return max(ring, 0.18 * (2.7 * rupture - 1.4 - arc));
	}
	if (kind > 3.5 && kind < 4.5) {
		float width = mix(0.30, 0.70, smoothstep(0.0, 0.94, t)) * (1.0 - rupture * (1.0 - t));
		float ends = max(0.0, abs(p.y) - 0.92) / 0.057;
		return length(vec2((p.x + 0.26 * bend) / max(width, 0.035), ends)) - 1.0;
	}
	p.x += bend;
	if (kind < 1.5 || (kind > 4.5 && kind < 5.5)) {
		float width = 0.15 + 0.59 * smoothstep(-1.0, 0.70, p.y);
		width += 0.045 * sin(p.y * 10.0 + seed);
		float jet = length(vec2(p.x / width, p.y)) - 0.98;
		if (kind > 4.5) return abs(jet) - 0.072 * (1.0 - rupture);
		return jet;
	}
	if (kind < 2.5) {
		float bulb = smoothstep(0.12, 0.78, p.y);
		float width = (0.15 + 0.12 * viscosity) * (1.0 - 0.83 * rupture) + 0.46 * bulb;
		width *= 1.0 + 0.1 * sin(11.0 * t + seed);
		float ends = max(0.0, abs(p.y) - 0.72) / 0.26;
		float d = length(vec2(p.x / width, ends)) - 1.0;
		return mix(d, length(p * vec2(1.28, 1.0)) - 0.90, smoothstep(0.65, 1.0, rupture));
	}
	if (kind > 5.5) {
		float d = membrane(p, seed, 0.53);
		float broken = 0.10 * (rupture + sin(9.0 * p.y + seed) * cos(11.0 * p.x) - 0.40);
		return max(abs(d) - 0.052 * (1.0 - rupture), broken);
	}
	return membrane(p, seed, rupture);
}

void fragment() {
#ifdef REFRACT
	if (impact_pass) {
		vec2 offset = kick * SCREEN_PIXEL_SIZE * clear_of_ui(local_pos + kick_origin);
		COLOR = textureLod(background, clamp(SCREEN_UV + offset, vec2(0.0), vec2(1.0)), 0.0);
	} else {
#endif
		vec2 key = floor(UV * 0.5);
		vec2 p = (UV - key * 2.0 - 1.0) * 2.0;
		float viscosity = COLOR.g;
		float d = contour(p, key.x, key.y * 1.73, COLOR.r, viscosity);
		vec2 slope = vec2(dFdx(d), dFdy(d));
		float aa = clamp(length(slope), 0.0001, 0.15);
		vec2 normal = slope / max(length(slope), 0.0001);
		float rim = exp(-abs(d) / max(aa * 1.35, 0.034));
		float shine = pow(max(0.0, dot(normal, vec2(-0.53,-0.848))), 4.0);
		float glint = pow(max(0.0, dot(normal, vec2(0.64,0.768))), 9.0);
		if (key.x < 0.5) {
			shine = pow(max(0.0, dot(normal, vec2(-0.98, -0.199))), 3.0);
			glint *= 0.44;
		}
		float edge = rim * (0.22 + 0.75 * shine + 0.39 * glint);
		float sheen = (0.032 + 0.040 * viscosity) + 0.05 * smoothstep(-0.63, 0.0, d);
		if (key.x > 3.5) {
			sheen = 0.075;
			edge = rim * (0.25 + 0.66 * abs(normal.x));
		}
		float alpha = COLOR.a * visibility_at(local_pos) * (1.0 - smoothstep(-aa, aa, d));
		alpha *= 1.0 - smoothstep(1.03, 1.22, max(abs(p.x), abs(p.y)));
#ifdef REFRACT
		float lens = (1.0 + 0.36 * viscosity) * (0.54 + 2.32 * rim + 1.03 * smoothstep(-0.82,-0.15,d));
		if (key.x > 3.5) lens *= 0.26;
		vec2 offset = normal * lens * SCREEN_PIXEL_SIZE;
		vec3 scene = textureLod(background, clamp(SCREEN_UV - offset, vec2(0.0), vec2(1.0)), 0.0).rgb;
		float shadow = 0.14 * rim * (1.0 - shine);
		COLOR = vec4(mix(scene * (1.0 - shadow), vec3(1.0), min(sheen + edge, 0.98)), alpha);
	}
#else
		COLOR = vec4(vec3(1.0), alpha * min(0.97, sheen * 1.7 + edge));
#endif
}
