shader_type canvas_item;
render_mode unshaded;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

float line(float x, float width) {
	return 1.0 - smoothstep(width, width + 0.021, abs(x));
}

float gleam(vec2 pos, float size) {
	vec2 p = abs(pos) / size;
	return 1.0 - smoothstep(0.88, 1.08, p.x + p.y + p.x * p.y * 14.0);
}

float wave(float phase, float width) {
	return smoothstep(1.0 - width, 1.0, cos(phase));
}

void fragment() {
	// Keep the luminous edges on the apartment's half-unit pixel grid.
	vec2 p = (floor(local * 2.0) + 0.5) / 32.5;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME;
	float beat = 0.5 + 0.5 * sin(t * 2.7);
	float radius = 0.81 + 0.016 * beat;
	float u = r / radius;
	float curl = a + 4.6 * log(0.25 + u) - t * 1.42;
	float current = curl * 3.0 + 0.46 * sin(a * 2.0 + r * 6.0 + t * 1.6);
	float tail = 1.0 - smoothstep(0.68, 1.13, u);
	float band = wave(current, 1.65);
	float foam = wave(current - 0.67, 0.13);
	float filament = wave(current + 1.1 + 0.38 * sin(7.0 * a - t * 3.0), 0.038);
	vec3 turquoise = vec3(0.08, 0.93, 1.0);
	vec3 lilac = vec3(0.86, 0.39, 1.0);
	vec3 ice = vec3(0.73, 1.0, 1.0);
	vec3 gold = vec3(1.0, 0.86, 0.51);
	vec3 tint = mix(turquoise, lilac, smoothstep(-0.75, 0.92, sin(curl - 0.45)));
	vec3 col = mix(vec3(0.045, 0.055, 0.26), vec3(0.2, 0.11, 0.6), u);
	col += vec3(0.015, 0.16, 0.58) * band;
	col += tint * (0.58 * band + foam * 0.74 + filament * 0.48) * tail;
	col += tint * (0.28 + 0.35 * band) * exp(-13.0 * abs(u - 0.94));
	col += ice * line(u - 0.97, 0.003) * wave(2.0 * a - t * 1.8, 1.35);
	col += vec3(0.16, 0.68, 1.0) * exp(-5.1 * r) * (0.7 + beat);
	col *= 0.28 + 0.72 * smoothstep(0.04, 0.31, u);
	float halo = exp(-4.6 * max(0.0, u - 0.91));
	float opacity = max(1.0 - smoothstep(0.91, 1.06, u), halo * 0.78);
	col = mix(col, vec3(0.13, 0.09, 0.4), smoothstep(1.0, 1.21, u));
	opacity = max(opacity, 0.72 * (1.0 - smoothstep(1.04, 1.3, r)));

	// An independent counter-rotating dial with four gold bezels.
	float dial = a + t * 0.28;
	float gap = smoothstep(0.06, 0.23, abs(sin(dial * 2.0)));
	float rim = line(r - 1.042, 0.011) * gap;
	float ticks = line(r - 0.975, 0.024) * wave(32.0 * dial, 0.36) * gap;
	float arc = line(r - 0.91, 0.004) * smoothstep(0.1, 0.6, cos(dial * 4.0));
	vec2 q = abs(vec2(cos(dial), sin(dial))) * r;
	vec2 socket = vec2(max(q.x, q.y) - 1.02, min(q.x, q.y));
	float gem = line(abs(socket.x) + socket.y * 1.35 - 0.118, 0.022);
	float metal = max(gem, max(arc, max(rim * 0.86, ticks)));
	col = mix(col, gold, metal);
	opacity = max(opacity, metal);
	float light = gleam(socket, 0.105);
	// Glints follow the floor ring into the vortex.
	for (int i = 0; i < 12; i++) {
		float seed = float(i) * 2.39996;
		float age = fract(0.35 * t + seed);
		float angle = seed + t * 0.55 + 2.2 * age * age;
		vec2 mote = vec2(cos(angle), sin(angle)) * mix(1.18, 0.32, age * age);
		float pulse = sin(PI * age);
		light += gleam(p - mote, 0.05 + 0.11 * pulse * pulse) * pulse;
	}
	// Comet heads sweep inward on the same spiral as the gas.
	for (int i = 0; i < 3; i++) {
		float f = fract(float(i) * 0.37 + t * 0.45);
		float d = 0.99 - 0.84 * f;
		float angle = t * 1.42 - 4.6 * log(0.25 + d) + float(i) * TAU / 3.0;
		vec2 point = p - vec2(cos(angle), sin(angle)) * d * radius;
		light += gleam(point, 0.11) * sin(PI * f);
	}
	light += gleam(p, 0.33 + 0.052 * beat);
	light += gleam(vec2(p.x + p.y, p.x - p.y), 0.19);
	col += light * vec3(1.4, 1.15, 0.95);
	float fade = 1.0 - smoothstep(1.18, 1.36, r);
	COLOR = vec4(col, max(opacity, min(light, 1.0)) * fade);
}
