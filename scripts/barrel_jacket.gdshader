shader_type spatial;
varying vec3 local;
uniform float heat;
void vertex() {
	local = VERTEX;
}
void fragment() {
	float row = (atan(local.z,local.x)/6.2831853+0.5)*6.0;
	vec2 cell = fract(vec2(row,local.y/7.0+0.5*mod(floor(row),2.0)))-0.5;
	float bore = smoothstep(0.21,0.35,length(cell*vec2(1.0,1.25)));
	ALBEDO = mix(vec3(.07,.09,.095),mix(vec3(.29,.32,.32),vec3(.46,.30,.23),heat*heat),bore);
	ROUGHNESS = 0.55;
}
