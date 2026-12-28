shader_type spatial;
render_mode diffuse_burley, cull_disabled;
uniform vec4 tint : source_color = vec4(0.45,0.46,0.44,1.0);
uniform float grain_strength = 0.09;
uniform float grain_scale = 4.0;
uniform float surface_roughness = 0.94;
varying vec3 position_world;
varying vec3 normal_world;
void vertex(){
	position_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	normal_world=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
float hash2(vec2 p){
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
void fragment(){
	vec3 n=abs(normal_world);
	vec2 p=n.y>0.55?position_world.xz:(n.x>n.z?position_world.zy:position_world.xy);
	float pixel=max(length(dFdx(p)),length(dFdy(p)));
	float coarse=hash2(floor(p*0.65))-0.5;
	float fine=hash2(floor(p*grain_scale))-0.5;
	float fade=1.0-smoothstep(0.25/grain_scale,1.1/grain_scale,pixel);
	float mottling=(coarse*(1.0-smoothstep(0.5,1.6,pixel))*0.42+fine*fade)*grain_strength;
	ALBEDO=tint.rgb*(1.0+mottling);
	ROUGHNESS=surface_roughness;
}
