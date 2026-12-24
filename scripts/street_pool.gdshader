shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float night : hint_range(0.0,1.0)=0.0;
void fragment(){
	float r=length((UV-vec2(0.5))*2.0);
	float strength=pow(max(0.0,1.0-r*r),1.65)*night;
	ALBEDO=vec3(0.77,0.56,0.29);
	ALPHA=strength*0.78;
}
