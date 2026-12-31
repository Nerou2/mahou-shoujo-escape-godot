shader_type canvas_item;
render_mode unshaded;

uniform sampler2D behind : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 heat;

void fragment() {
	// Sample the room underneath only. Text, moving portrait and timing input stay sharp.
	vec2 p = UV*2.0-1.0;
	float sides = smoothstep(.22,.99,abs(p.x));
	float veil = smoothstep(.13, .85, 1.0-length(p*vec2(.72,.84)));
	float pressure = heat.x + heat.y*.45;
	float blur = 1.55 + 1.45*veil + 1.65*pressure;
	vec3 room = textureLod(behind, SCREEN_UV, blur).rgb;
	vec3 dark = vec3(.074,.039,.095);
	vec3 blush = mix(vec3(.37,.084,.193),vec3(.87,.25,.38),pressure*.82);
	float warm = .16 + .54*veil + .27*sides + .13*heat.y;
	vec3 color = mix(dark, blush, warm*.62) + room*(.29+.24*sides);
	float rim = 1.0 - smoothstep(.68,1.0,abs(p.x));
	float bottom = 1.0 - smoothstep(.83,1.0,UV.y);
	COLOR = vec4(color,COLOR.a * (.40 + rim*.52)*(.46+.54*bottom));
}
