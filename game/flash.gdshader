shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, cull_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float phase = 1.0;
uniform float strength = 1.0;

void vertex() {
	// Always facing the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float left = 1.0 - phase;
	// A shock wave that opens quickly, a white-hot core and rays that spin as they fade.
	float halo = exp(-pow((r - sqrt(phase) * 0.8) * 9.0, 2.0)) * 1.8 * left;
	float core = exp(-r * r * 14.0) * left * 2.2;
	float rays = pow(abs(sin(atan(p.y, p.x) * 4.0 + phase * 1.5)), 8.0) * exp(-r * 2.4) * left * 1.8;
	float glow = exp(-r * r * 5.0) * left;
	float life = left * smoothstep(1.0, 0.75, r);
	ALBEDO = (color.rgb * (halo + rays + glow) + vec3(1.0) * core) * life * strength;
}
