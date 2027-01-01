shader_type canvas_item;

uniform float time = 0.0;
uniform float energy = 0.0;
uniform float star_power = 0.0;
uniform float aspect = 1.7;

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * aspect, UV.y - 0.36);
	vec3 top_color = mix(vec3(0.055, 0.047, 0.086), vec3(0.01, 0.06, 0.10), star_power);
	vec3 low_color = mix(vec3(0.11, 0.07, 0.17), vec3(0.02, 0.17, 0.24), star_power);
	vec3 color = mix(top_color, low_color, smoothstep(0.0, 1.0, UV.y));
	// Spotlights sweeping the stage from above.
	for (int i = 0; i < 5; i++) {
		float f = float(i);
		vec2 o = vec2((f - 2.0) * 0.42, -0.5);
		vec2 d = p - o;
		float angle = atan(d.x, d.y) + sin(time * (0.35 + f * 0.06) + f * 1.9) * 0.38;
		float beam = exp(-angle * angle * 130.0) * smoothstep(1.3, 0.0, length(d));
		vec3 tint = mix(0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + f * 1.25 + 0.6), vec3(0.3, 0.9, 1.0), star_power);
		color += tint * beam * (0.07 + energy * 0.16);
	}
	COLOR = vec4(color, 1.0);
}
