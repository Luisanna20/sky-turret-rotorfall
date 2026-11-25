shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D mirror : source_color, filter_linear, repeat_disable;
uniform sampler2D panorama : source_color, filter_linear, repeat_disable;
uniform vec2 projection_scale;
uniform float reference_height;
uniform float seconds;
varying vec3 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	// Register the painted shallows and their reflections to the same world points as the bank.
	vec2 uv = .5 + projection_scale * vec2(point.x, reference_height - point.y) / -point.z;
	uv.x = 1. - abs(mod(uv.x, 2.) - 1.);
	float open_water = smoothstep(0., .48, UV.y);
	float swell = sin(point.x * .39 + point.z * .73 + seconds * 1.3);
	float phase = point.z * 4.7 + swell * 2. + point.x * .21 - seconds * 2.5;
	float ripple = sin(phase) * (1. - smoothstep(.8, 3.14, fwidth(phase)));
	vec2 distortion = open_water * vec2(.0014 * swell + .0007 * ripple, .0006 * ripple);
	vec3 lake = texture(panorama, uv + distortion).rgb;
	vec2 mirror_uv = vec2(SCREEN_UV.x, 1. - SCREEN_UV.y);
	vec3 reflection = texture(mirror, mirror_uv + distortion).rgb;
	ALBEDO = mix(lake, reflection, .23 * open_water);
}
