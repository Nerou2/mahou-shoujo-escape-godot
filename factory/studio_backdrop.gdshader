shader_type canvas_item;
render_mode unshaded;
uniform bool cabinet = false;
uniform vec2 dimensions = vec2(540.,340.);
void fragment(){
	vec2 p = UV;
	vec2 d = (p-vec2(.47,.40))*vec2(1.1,1.);
	vec3 rgb=mix(vec3(.107,.143,.174),vec3(.23,.31,.34),exp(-4.7*dot(d,d)));
	vec2 xy=(UV-.5)*dimensions;
	vec2 grid=abs(fract(xy/24.+.5)-.5);
	float dotmark=1.-smoothstep(.015,.051,length(grid));
	rgb+=vec3(.11)*dotmark;
	vec2 ring=(UV-vec2(.5,.61))*vec2(1.0,2.55);
	float rim=abs(length(ring)-.35);
	rgb+=vec3(.12,.14,.13)*(1.-smoothstep(.0008,.0038,rim));
	float shadow=exp(-dot((UV-vec2(.52,.66))*vec2(5.1,15.),(UV-vec2(.52,.66))*vec2(5.1,15.)));
	if (cabinet) {
		rgb=mix(vec3(.94,.78,.63),vec3(1.,.96,.84),exp(-6.*dot(d,d)));
		rgb-=vec3(.09,.16,.18)*(dotmark+.6*(1.-smoothstep(.001,.005,rim)));
	}
	COLOR=vec4(rgb*(1.-.30*shadow),1.);
}
