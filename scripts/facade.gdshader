shader_type spatial;
varying vec3 local_pos;
varying vec3 local_normal;
varying vec4 tint;
void vertex(){
	local_pos = VERTEX;
	local_normal = NORMAL;
	tint = COLOR;
}
void fragment(){
	vec2 p = abs(local_normal.x)>0.5 ? vec2(local_pos.z,local_pos.y) : vec2(local_pos.x,local_pos.y);
	vec2 cell = fract((p+0.5)*vec2(8.0,24.0));
	float win = step(0.17,cell.x)*step(cell.x,0.83)*step(0.23,cell.y)*step(cell.y,0.76);
	if(abs(local_normal.y)>0.5){win=0.0;}
	vec3 wall = tint.rgb;
	vec3 glass = mix(vec3(0.16,0.25,0.30),vec3(0.37,0.50,0.55),step(0.5,fract(sin(dot(floor((p+0.5)*vec2(8.0,24.0)),vec2(12.9898,78.233)))*43758.54)));
	ALBEDO = mix(wall,glass,win);
	ROUGHNESS = mix(0.84,0.28,win);
}
