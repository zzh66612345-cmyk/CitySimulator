shader_type spatial;
render_mode diffuse_burley;
uniform bool show_grid = true;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float grid_line(vec2 p, float step_size, float thickness) {
	vec2 cell = p / step_size;
	vec2 derivative = max(fwidth(cell), vec2(0.00001));
	vec2 dist = abs(fract(cell + 0.5) - 0.5);
	vec2 coverage = 1.0 - smoothstep(derivative * thickness, derivative * (thickness + 0.7), dist);
	float fade = 1.0 - smoothstep(0.10, 0.30, max(derivative.x, derivative.y));
	return max(coverage.x, coverage.y) * fade;
}
void fragment() {
	vec3 base = COLOR.rgb;
	if (show_grid && world_pos.y > 9.55) {
		float small = grid_line(world_pos.xz, 20.0, 0.42) * 0.28;
		float medium = grid_line(world_pos.xz, 100.0, 0.65) * 0.42;
		float large = grid_line(world_pos.xz, 500.0, 0.85) * 0.54;
		base = mix(base, vec3(0.77, 0.87, 0.72), max(small, max(medium, large)));
	}
	ALBEDO = base;
	ROUGHNESS = 0.95;
}
