shader_type canvas_item;
render_mode unshaded;

// Motor start, recovery, HUD heartbeat and accumulated positive changes.
uniform vec4 impulse;

void fragment() {
	vec2 inset = min(UV, 1.0 - UV) * max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y) / SCREEN_PIXEL_SIZE;
	float edge = min(inset.x, inset.y);
	float depth = .038 + COLOR.a * .105 + .018 * impulse.z;
	vec2 glow = 1.0 - smoothstep(vec2(0.0), vec2(depth), inset);
	float corner = glow.x * glow.y;
	float rim = glow.x + glow.y - corner;
	float highlight = 1.0 - smoothstep(0.0, depth * .25, edge);
	// Short inward wave on activation. The longer release recedes toward the edges.
	float wave = impulse.x * (1.0 - smoothstep(0.0, .036, abs(edge - .16 * (1.0 - impulse.x))));
	float release = impulse.y * (1.0 - smoothstep(0.0, .046, abs(edge - .12 * impulse.y)));
	// A short wash climbs both sides on a gain, never across the controls.
	float height = 1.0 - UV.y;
	float crest = impulse.w * (1.0-smoothstep(.0,.31,abs(height-.18-.64*(1.0-impulse.w))));
	float wash = crest*glow.x + .23*impulse.w*glow.y;
	float alpha = .23*wash + COLOR.a * (.42 * rim + .11 * corner + .07 * highlight) + .18 * wave + .10 * release;
	vec3 tint = mix(COLOR.rgb,vec3(1.0,.9,.96),.30*highlight+.18*corner+.30*wave+.19*wash);
	COLOR = vec4(tint, min(alpha,.58));
}
