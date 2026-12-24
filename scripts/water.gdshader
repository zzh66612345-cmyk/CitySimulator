shader_type spatial;
render_mode cull_disabled;
void fragment() {
	float wave = sin(UV.y*48.0 + UV.x*63.0 + TIME*0.65)*0.5+0.5;
	float ripples = sin(UV.y*81.0 - UV.x*30.0 - TIME*0.38)*0.5+0.5;
	float edge = smoothstep(0.0,0.15,UV.x)*smoothstep(0.0,0.15,1.0-UV.x);
	ALBEDO = mix(vec3(0.18,0.33,0.29),vec3(0.065,0.22,0.32),edge) + (wave*ripples)*0.022;
	ROUGHNESS = 0.26;
	METALLIC = 0.05;
	NORMAL_MAP = vec3(0.5+0.035*(wave-0.5),0.5+0.04*(ripples-0.5),1.0);
}
