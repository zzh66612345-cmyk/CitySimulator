shader_type spatial;
render_mode diffuse_burley, cull_disabled;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float hash21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f*f*(3.0-2.0*f);
	return mix(mix(hash21(i), hash21(i+vec2(1,0)), u.x),
	           mix(hash21(i+vec2(0,1)), hash21(i+vec2(1,1)), u.x), u.y);
}
void fragment() {
	vec2 p = world_pos.xz;
	float pixel = max(length(dFdx(p)), length(dFdy(p)));
	float large = noise2(p*0.035);
	float medium = noise2(p*0.26) * (1.0-smoothstep(2.0,7.0,pixel));
	float fine = noise2(p*1.3) * (1.0-smoothstep(0.35,1.6,pixel));
	float grain=(noise2(p*6.7)-0.5)*(1.0-smoothstep(0.06,0.36,pixel));
	vec3 base = COLOR.rgb;
	base *= 0.91 + large*0.18 + medium*0.10 + fine*0.12 + grain*0.18;
	float dry = smoothstep(0.64,0.91,large) * smoothstep(10.0,18.0,world_pos.y);
	base = mix(base, base*vec3(1.14,1.04,0.86),dry*0.40);
	ALBEDO = base;
	ROUGHNESS = 0.97;
}
