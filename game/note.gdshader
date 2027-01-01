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
	ROUGHNESS = 0.28;
	// Gloss: a soft edge and the reflection of a light panel above the stage.
	vec3 mirrored = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float panel = smoothstep(0.50, 0.62, mirrored.y) * smoothstep(0.86, 0.74, mirrored.y);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = COLOR.rgb * 0.12 + vec3(0.9, 0.95, 1.0) * (panel * 0.28 + edge * 0.18) * (0.25 + 0.75 * max(COLOR.r, max(COLOR.g, COLOR.b)));
}
