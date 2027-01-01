shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, cull_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float fase = 1.0;

void vertex() {
	// Siempre de cara a la cámara.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float anillo = exp(-pow((r - fase * 0.85) * 7.0, 2.0));
	float nucleo = exp(-r * r * 9.0) * (1.0 - fase);
	float rayos = pow(abs(sin(atan(p.y, p.x) * 4.0)), 6.0) * exp(-r * 3.0) * (1.0 - fase);
	float vida = (1.0 - fase) * smoothstep(1.0, 0.8, r);
	ALBEDO = (color.rgb * (anillo + rayos) + vec3(1.0) * nucleo) * vida;
}
