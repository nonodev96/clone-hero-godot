shader_type canvas_item;

uniform float time = 0.0;
uniform float energy = 0.0;
uniform float star_power = 0.0;
uniform float aspect = 1.7;
// Same order as Settings.CHOICES.background: spotlights, aurora, stars and plain.
uniform int scene = 0;
uniform float light = 1.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * aspect, UV.y - 0.36);
	vec3 top_color = mix(vec3(0.055, 0.047, 0.086), vec3(0.01, 0.06, 0.10), star_power);
	vec3 low_color = mix(vec3(0.11, 0.07, 0.17), vec3(0.02, 0.17, 0.24), star_power);
	vec3 color = mix(top_color, low_color, smoothstep(0.0, 1.0, UV.y));
	if (scene == 0) {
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
	} else if (scene == 1) {
		// Curtains of light that wave slowly.
		for (int i = 0; i < 3; i++) {
			float f = float(i);
			float wave = sin(p.x * (2.2 + f * 0.7) + time * (0.22 + f * 0.07) + f * 2.0) * 0.10 + sin(p.x * 5.3 - time * 0.3 + f) * 0.03;
			float y = UV.y - 0.20 - f * 0.11 - wave;
			float curtain = y > 0.0 ? exp(-y * 16.0) : exp(y * 5.0);
			float folds = 0.65 + 0.35 * sin(p.x * 21.0 + sin(time * 0.6 + f) * 3.0 + f * 4.0);
			vec3 tint = mix(mix(vec3(0.10, 0.85, 0.55), vec3(0.55, 0.20, 0.95), f * 0.5), vec3(0.2, 0.8, 1.0), star_power);
			color += tint * curtain * folds * (0.13 + energy * 0.10);
		}
	} else if (scene == 2) {
		// Stars coming from the vanishing point, in three layers.
		for (int i = 0; i < 3; i++) {
			float depth = fract(float(i) / 3.0 + time * 0.035);
			vec2 q = (p + vec2(0.0, 0.2)) * mix(16.0, 2.0, depth) + float(i) * 17.3;
			vec2 cell = floor(q);
			vec2 inside = fract(q) - 0.5 - (vec2(hash(cell), hash(cell + 9.1)) - 0.5) * 0.6;
			float size = mix(0.10, 0.03, depth);
			float star = smoothstep(size, 0.0, length(inside)) * step(0.55, hash(cell + 3.7));
			color += mix(vec3(0.8, 0.85, 1.0), vec3(0.4, 0.95, 1.0), star_power) * star * sin(depth * 3.1416) * (0.8 + energy * 0.6);
		}
	}
	COLOR = vec4(color * light, 1.0);
}
