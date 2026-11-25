shader_type canvas_item;
render_mode unshaded;
uniform sampler2D panorama : source_color, filter_linear, repeat_disable;
uniform float cloud_time;

float band(float x, float a, float b, float feather) {
	return smoothstep(a,a+feather,x)*(1.0-smoothstep(b-feather,b,x));
}

void fragment() {
	vec2 uv=UV;
	float t=cloud_time;
	float lake=band(uv.y,.689,.842,.012);
	float phase=uv.y*310.+3.*sin(uv.x*15.+t*.42);
	uv.x+=lake*(.0016*sin(phase+t*1.5)+.0006*sin(phase*1.7-t));
	uv.y+=lake*.0009*sin(phase*.62-t*1.2);
	float sky=1.-smoothstep(.28,.36,uv.y);
	uv.x+=sky*.008*sin(t*.068)*sin(uv.x*3.14159);
	float grass=smoothstep(.94,.98,uv.y);
	uv.x+=grass*.0006*sin(uv.x*74.-t*2.)*sin(uv.y*140.);
	vec3 col=texture(panorama,uv).rgb;
	// The stream bends slightly to the left as it falls over the rock face.
	float axis=mix(.841,.832,smoothstep(.427,.60,uv.y));
	float spray=band(uv.y,.426,.628,.014)*(1.-smoothstep(.002,.012,abs(uv.x-axis)));
	float foam=smoothstep(.48,.76,dot(col,vec3(.27,.58,.15)));
	col+=vec3(.058)*spray*foam*sin(uv.y*280.-t*8.+sin(uv.x*1500.));
	COLOR=vec4(col,1.);
}
