shader_type spatial;
render_mode cull_disabled;
varying vec2 world_xz;
void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}
void fragment() {
	float edge = smoothstep(0.0,0.12,UV.x)*smoothstep(0.0,0.12,1.0-UV.x);
	float a = sin(world_xz.y*0.125 + world_xz.x*0.033 - TIME*0.55);
	float b = sin(world_xz.y*0.288 - world_xz.x*0.18 + TIME*0.43);
	float ripple = a*0.5+b*0.5;
	vec3 shallow=vec3(0.26,0.43,0.39);
	vec3 deep=vec3(0.075,0.27,0.35);
	ALBEDO = mix(shallow,deep,edge) + ripple*0.013;
	ROUGHNESS = mix(0.52,0.31,edge);
	METALLIC = 0.03;
	NORMAL_MAP = vec3(0.5+a*0.025,0.5+b*0.025,1.0);
}
