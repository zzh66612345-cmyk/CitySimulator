shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 line_color : source_color = vec4(0.8,0.92,0.77,0.70);
void fragment() {
	vec2 d=min(UV,vec2(1.0)-UV);
	vec2 w=max(fwidth(UV),vec2(0.0001));
	vec2 edge=1.0-smoothstep(w*0.35,w*1.0,d);
	float fade=1.0-smoothstep(0.13,0.42,max(w.x,w.y));
	ALBEDO=mix(line_color.rgb,COLOR.rgb,step(0.01,COLOR.a)*0.95);
	ALPHA=max((0.035+max(edge.x,edge.y)*line_color.a)*fade,COLOR.a*0.52*fade);
}
