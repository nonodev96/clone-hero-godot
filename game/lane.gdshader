shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// Beat lines and sustains. Sustains being played are opaque and end at the frets.

varying float fade;

void vertex() {
	float origin = MODEL_MATRIX[3].z;
	float depth = max(MODEL_MATRIX[2].z, 0.001);
	float near = COLOR.a > 0.99 ? 0.0 : 1.5;
	float z = clamp(origin + VERTEX.z * depth, -22.0, near);
	VERTEX.z = (z - origin) / depth;
	fade = smoothstep(-22.0, -16.5, z);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * fade;
}
