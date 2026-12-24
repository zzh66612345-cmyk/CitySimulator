shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 line_color : source_color = vec4(0.80,0.92,0.77,0.70);
void fragment() {
	vec2 d = min(UV,vec2(1.0)-UV);
	vec2 w = max(fwidth(UV),vec2(0.0001));
	vec2 edge = 1.0-smoothstep(w*0.35,w*1.0,d);
	float alpha = max(edge.x,edge.y);
	float fade = 1.0-smoothstep(0.13,0.42,max(w.x,w.y));
	ALBEDO = line_color.rgb;
	ALPHA = (0.035+alpha*line_color.a)*fade;
}
