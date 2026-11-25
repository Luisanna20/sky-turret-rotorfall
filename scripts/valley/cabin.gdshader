shader_type spatial;
render_mode unshaded;
uniform sampler2D plate : source_color,filter_linear;
varying vec2 coord;
void vertex(){
	vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float half_height=-world.z*tan(radians(49.)*.5);
	coord=vec2(.5+world.x/(2.*half_height*16./9.),.5+(14.-world.y)/(2.*half_height));
}
void fragment(){ALBEDO=texture(plate,coord).rgb;}
