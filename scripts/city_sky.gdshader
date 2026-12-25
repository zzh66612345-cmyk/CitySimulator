shader_type sky;
uniform vec4 zenith : source_color = vec4(0.22,0.47,0.72,1.0);
uniform vec4 horizon : source_color = vec4(0.72,0.84,0.92,1.0);
uniform vec3 sun_direction = vec3(0.4,0.7,0.2);
uniform float daylight = 1.0;
uniform float cloud_offset = 0.0;
uniform float weather = 0.0;
float hash2(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){
	vec2 i=floor(p), f=fract(p);f=f*f*(3.0-2.0*f);
	return mix(mix(hash2(i),hash2(i+vec2(1,0)),f.x),mix(hash2(i+vec2(0,1)),hash2(i+vec2(1,1)),f.x),f.y);
}
void sky(){
	vec3 dir=normalize(EYEDIR);
	float y=max(0.0,dir.y);
	vec3 col=mix(horizon.rgb,zenith.rgb,pow(y,0.55));
	float disc=pow(max(0.0,dot(dir,normalize(sun_direction))),600.0);
	col+=vec3(1.0,0.75,0.40)*disc*daylight*1.2;
	if(dir.y>0.015){
		vec2 uv=dir.xz/(dir.y+0.24)*2.2+vec2(cloud_offset,cloud_offset*0.32);
		float n=noise2(uv)*0.58+noise2(uv*2.2)*0.27+noise2(uv*4.7)*0.15;
		float cloud=smoothstep(0.57-weather*0.23,0.76-weather*0.12,n)*smoothstep(0.01,0.19,y);
		col=mix(col,mix(vec3(0.19,0.23,0.34),mix(vec3(0.93,0.95,0.97),vec3(0.46,0.54,0.59),weather),daylight),cloud*0.82);
		float stars=step(0.997,hash2(floor(dir.xz/(dir.y+0.4)*440.0)))*pow(1.0-daylight,3.0)*smoothstep(0.12,0.5,y);
		col+=vec3(stars*0.45);
	}
	if(dir.y<0.0){col=mix(horizon.rgb,vec3(0.10,0.19,0.24)*max(0.25,daylight),smoothstep(0.0,0.42,-dir.y));}
	COLOR=col;
}
