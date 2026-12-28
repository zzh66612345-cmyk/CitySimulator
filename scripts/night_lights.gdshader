shader_type spatial;
render_mode cull_disabled, unshaded;
uniform vec4 off_color : source_color = vec4(0.28,0.42,0.48,1.0);
uniform vec4 on_color : source_color = vec4(1.0,0.79,0.42,1.0);
uniform float night : hint_range(0.0,1.0) = 0.0;
varying float powered;
void vertex() {
	powered = INSTANCE_CUSTOM.r;
}
void fragment() {
	float glow = clamp(powered * night,0.0,1.0);
	ALBEDO = mix(off_color.rgb*(1.0-night*0.72),on_color.rgb,glow*0.72);
	EMISSION = on_color.rgb * glow * 0.9;
	ROUGHNESS = 0.65;
}
