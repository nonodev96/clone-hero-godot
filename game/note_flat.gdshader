shader_type spatial;
render_mode unshaded, cull_back;
// Same as note.gdshader, without lighting.

void vertex() {
	float z = MODEL_MATRIX[3].z;
	VERTEX *= smoothstep(-22.0, -15.8, z) * step(z, 1.6);
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
