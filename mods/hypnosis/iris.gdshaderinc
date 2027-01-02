// Local portrait coordinates stay registered across atlas frames and pose warps.
uniform int hypnosis_tier = 0;
uniform vec4 iris_centres = vec4(0.);
varying vec2 face_point;

vec3 iris_colour(vec3 ink) {
	if (hypnosis_tier == 0 || eye_profile < 0 || face_point.y < 250. || face_point.y > 350.) return ink;
	vec2 centre = face_point.x < 332. ? iris_centres.xy : iris_centres.zw;
	vec2 offset = face_point - centre;
	float rim = 1. - smoothstep(.85, 1.1, length(offset / vec2(20., 18.)));
	// Isolate the cool iris from warm skin, sclera and lashes.
	float pigment = smoothstep(.018, .095, ink.b - ink.r);
	float light = dot(ink, vec3(.22,.6,.18));
	vec3 rose = mix(vec3(.37,.12,.63), vec3(1.,.60,.94), smoothstep(.16,.91,light));
	if (hypnosis_tier == 3) {
		vec2 centre_delta = face_point.x < 332. ? vec2(1.,-3.) : vec2(-3.,-2.);
		float glint = (1. - smoothstep(8.,11.,length(offset - centre_delta))) * smoothstep(.30,.52,light);
		return mix(ink, mix(vec3(.49,.20,.64),vec3(.88,.49,.83),smoothstep(-12.,10.,offset.y)), rim * max(pigment,glint));
	}
	return mix(ink, rose, rim * pigment * (hypnosis_tier == 1 ? .63 : 1.));
}
