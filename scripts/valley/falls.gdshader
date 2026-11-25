shader_type spatial;
render_mode unshaded,cull_disabled,depth_prepass_alpha;
uniform float seconds;
void fragment(){
	float strands=sin(UV.x*59.+sin(UV.y*11.-seconds*2.)*1.5);
	float streak=sin(UV.y*51.-seconds*13.+UV.x*24.);
	float width=.43+.055*strands+.035*streak;
	ALBEDO=mix(vec3(.66,.75,.77),vec3(.98,.97,.91),.5+.5*strands);
	ALPHA=(1.-smoothstep(width-.16,width,abs(UV.x-.5)))*(.33+.15*streak);
}
