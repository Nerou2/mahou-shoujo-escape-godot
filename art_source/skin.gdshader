shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Black and pearl have matching registration. Their difference isolates the
// garment without tinting the face, hair, hardware or transparent margins.
uniform sampler2D dark : source_color, filter_nearest, repeat_disable;
uniform bool crystals = false;

float sat(float v) { return clamp(v, 0., 1.); }

vec3 skin_tone(float light) {
	// Lit cheek and neck shadow sampled from the standing unbound portrait.
	vec3 face = vec3(252., 235., 230.) / 255.;
	vec3 neck = vec3(222., 168., 167.) / 255.;
	vec3 color = mix(vec3(.108,.067,.145), vec3(.375,.210,.260), sat((light-.11)/.20));
	color = mix(color, vec3(.708,.447,.464), sat((light-.31)/.205));
	color = mix(color, neck + vec3(.004,.014,.008), sat((light-.515)/.185));
	color = mix(color, face - vec3(.004,.082,.099), sat((light-.70)/.165));
	color = mix(color, face + vec3(.009,.006,.008), sat((light-.865)/.091));
	return mix(color, vec3(1.,.998,.994), sat((light-.956)/.044));
}

void fragment() {
	vec4 pearl = texture(TEXTURE, UV);
	vec3 base = texture(dark, UV).rgb;
	float mask = smoothstep(.010, .200, length(pearl.rgb - base));
	float value = dot(pearl.rgb, vec3(.31,.52,.17));
	float contrast = clamp((base.r - base.g) - .075, -.07, .08);
	float mid = smoothstep(.41,.80,value) * (1.-smoothstep(.90,1.,value));
	vec3 fabric = skin_tone(value) + vec3(.022,-.165,-.155)*contrast*mid;
	vec3 result = mix(pearl.rgb, fabric, mask);
	// A pink crystal picks up light from the backing, but keeps its own hue.
	if (crystals) {
		float pink = smoothstep(.018, .055, base.b-base.g)
			* smoothstep(.40, .54, base.r) * smoothstep(.005, .060, base.r-base.b);
		result = mix(result, mix(base, pearl.rgb, .87), pink * mask);
	}
	COLOR = vec4(result, pearl.a);
}
