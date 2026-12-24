shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float night : hint_range(0.0,1.0)=0.0;
void fragment(){
	float r=length((UV-vec2(0.5))*2.0);
	float strength=pow(max(0.0,1.0-r*r),2.1)*night;
	ALBEDO=vec3(0.64,0.42,0.18);
	ALPHA=strength*0.48;
}
