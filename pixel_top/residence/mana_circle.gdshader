shader_type canvas_item;
render_mode unshaded;

uniform float extent = 25.28;
uniform float intensity = 0.0;
uniform bool square_mat = false;
varying vec2 local;

void vertex() {
	local = VERTEX;
}

float stroke(float d, float width) {
	return 1.0 - smoothstep(width, width + 0.014, abs(d));
}

// Mirror one sector of a regular polygon around its apothem.
vec2 sector(float radius, float angle, float sides) {
	float arc = TAU / sides;
	float a = mod(angle + arc * 0.5, arc) - 0.5 * arc;
	return radius * vec2(cos(a), sin(a));
}

float spark(vec2 q) {
	vec2 t = abs(q);
	return 1.0 - smoothstep(0.045, 0.065, t.x + t.y + 92.0 * t.x * t.y);
}

void fragment() {
	vec2 p = (floor(local * 2.0) + 0.5) * 0.5 / extent;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME;
	float pulse = 0.5 + 0.5 * sin(2.6 * t);
	float outer = square_mat ? 0.96 : 0.86;
	float edge = square_mat ? max(abs(p.x), abs(p.y)) : r;
	float halo = exp(-19.0 * abs(r - outer));
	float lines = stroke(r - outer, 0.006) + 0.7 * stroke(r - outer + 0.062, 0.002);
	if (square_mat) {
		float frame = stroke(edge - 0.978, 0.005);
		lines += frame * (0.25 + smoothstep(0.53, 0.95, min(abs(p.x),abs(p.y))));
		halo += 0.62 * exp(-21.0 * abs(edge - 0.97));
	}

	float spin = a + PI * 0.5 - 0.16 * t;
	vec2 tip = sector(r, spin, 5.0);
	float size = outer - 0.12;
	// The two arms of one star point meet at 36 degrees.
	float ray = abs(tip.y) * 0.95106 + (tip.x - size) * 0.30902;
	float star = stroke(ray, 0.006) * (1.0 - smoothstep(size, size + 0.02, r));
	float inner = stroke(r - size * 0.38, 0.006);
	float jewels = spark(tip - vec2(size, 0.0));
	vec2 bead = sector(r, a + 0.22 * t, 10.0);
	float diamond = abs(bead.x - outer + 0.029) + abs(bead.y) * 1.45;
	lines += stroke(diamond - 0.046, 0.006) + inner;
	float wave = pow(max(0.0, cos(3.0 * a + 2.3 * t)), 8.0);
	float light = max(star, lines) * (0.72 + 0.28 * wave) + jewels;
	float dust = 0.0;
	for (int i = 0; i < 8; i++) {
		float n = float(i);
		float phase = fract(t * 0.43 + 0.618 * n);
		vec2 q = vec2(cos(2.4*n),sin(2.4*n)) * (outer - 0.07 - 0.18*sin(n*3.5));
		q.y -= phase * 0.24;
		dust += spark((p - q) * 1.25) * sin(phase * PI);
	}
	vec3 tint = square_mat ? vec3(0.10,0.74,1.0) : vec3(0.43,0.12,0.96);
	vec3 core = square_mat ? vec3(0.74,1.0,1.0) : vec3(1.0,0.98,0.80);
	float aura = halo * (0.36 + 0.22 * wave) + exp(-42.0 * abs(ray)) * 0.35;
	if (!square_mat) {
		aura += 0.58 * exp(-27.0 * abs(ray)) + 0.38 * halo;
	}
	float lit = intensity * (0.88 + 0.12 * pulse);
	float glow = aura * (0.28 + 0.72 * lit);
	float shine = light * (0.24 + 0.76 * lit) + dust * lit;
	vec3 ink = mix(tint,core,smoothstep(0.10, 0.78, shine));
	COLOR = vec4(ink, min(1.0,glow + shine));
}
