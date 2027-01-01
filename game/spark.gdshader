shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, shadows_disabled;
// Each spark is written once, when it is born, and its flight is worked out here. The
// instance transform carries data: x axis = (size, birth, 0), y axis = velocity.

uniform float clock = 0.0;
const float LIFE = 0.5;
const float GRAVITY = 16.0;

void vertex() {
	float age = clock - MODEL_MATRIX[0].y;
	float left = clamp(1.0 - age / LIFE, 0.0, 1.0) * step(0.0, age);
	vec3 center = MODEL_MATRIX[3].xyz + MODEL_MATRIX[1].xyz * age;
	center.y -= 0.5 * GRAVITY * age * age;
	VERTEX = (VIEW_MATRIX * vec4(center, 1.0)).xyz + VERTEX * MODEL_MATRIX[0].x * sqrt(left);
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
