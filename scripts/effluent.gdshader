shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;
uniform float flow_strength : hint_range(0.0,1.0) = 0.5;
uniform bool chute = false;
uniform float flow_time = 0.0;
void fragment() {
	// UV.x is across the current; UV.y follows the water downstream.
	float u = UV.x;
	float v = UV.y;
	float waves = sin(v*45.0-flow_time*4.0+sin(u*26.0+v*16.0)*1.9);
	float ripples = sin(v*57.0-flow_time*4.8-u*17.0+sin(v*19.0+u*13.0)*1.8);
	float eddy = sin(v*27.0-flow_time*0.9+u*15.0)*sin(u*23.0+v*18.0);
	float warp = 0.055*sin(v*33.0-flow_time*1.2)+0.033*eddy;
	float edges = smoothstep(0.0,0.24,u+warp)*smoothstep(0.0,0.24,1.0-u-warp);
	float fade = (1.0-smoothstep(0.12,1.0,v))*smoothstep(0.0,0.016,v);
	float foam = smoothstep(0.71,1.0,waves*0.65+ripples*0.35)*edges;
	vec3 dirty = mix(vec3(0.32,0.31,0.20),vec3(0.53,0.52,0.36),0.48+0.24*eddy+0.10*waves);
	if (chute) {
		ALPHA=(0.70+0.25*flow_strength)*edges*(1.0-smoothstep(0.87,1.0,v));
		foam = max(foam, smoothstep(0.72,0.97,v)*smoothstep(0.1,0.7,edges)*0.5);
	} else {
		ALPHA=edges*fade*(0.18+0.48*flow_strength)*(0.82+eddy*0.18);
		foam *= (1.0-smoothstep(0.07,0.38,v));
	}
	ALBEDO=mix(dirty,vec3(0.73,0.78,0.65),foam*0.48);
	ROUGHNESS=0.42;
	SPECULAR=0.30;
}
