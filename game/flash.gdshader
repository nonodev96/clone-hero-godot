shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, cull_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float phase = 1.0;

void vertex() {
	// Always facing the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float halo = exp(-pow((r - phase * 0.85) * 7.0, 2.0));
	float core = exp(-r * r * 9.0) * (1.0 - phase);
	float rays = pow(abs(sin(atan(p.y, p.x) * 4.0)), 6.0) * exp(-r * 3.0) * (1.0 - phase);
	float life = (1.0 - phase) * smoothstep(1.0, 0.8, r);
	ALBEDO = (color.rgb * (halo + rays) + vec3(1.0) * core) * life;
}
