shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, cull_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float phase = 1.0;
uniform float strength = 1.0;

void fragment() {
	// A column of light that rises from the fret and narrows as it fades.
	float left = 1.0 - phase;
	float x = abs(UV.x - 0.5) * 2.0;
	float width = mix(0.25, 0.9, left);
	float beam = exp(-pow(x / width * 2.0, 2.0));
	float core = exp(-pow(x / width * 6.0, 2.0));
	float height = pow(UV.y, 1.6) * smoothstep(1.0, 0.94, UV.y);
	ALBEDO = (color.rgb * beam + vec3(0.8) * core) * height * left * left * 1.1 * strength;
}
