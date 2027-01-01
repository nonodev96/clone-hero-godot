shader_type spatial;
render_mode cull_back;
// Notes are placed once and the whole group slides towards the frets, so everything that
// depends on the distance is worked out here instead of every frame in the script.

void vertex() {
	float z = MODEL_MATRIX[3].z;
	// From 0 at the far end to 1 up close: notes grow in instead of popping up.
	VERTEX *= smoothstep(-22.0, -15.8, z) * step(z, 1.6);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.45;
}
