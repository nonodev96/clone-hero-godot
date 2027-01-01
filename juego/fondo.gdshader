shader_type canvas_item;

uniform float tiempo = 0.0;
uniform float energia = 0.0;
uniform float star_power = 0.0;
uniform float proporcion = 1.7;

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * proporcion, UV.y - 0.36);
	vec3 alto = mix(vec3(0.055, 0.047, 0.086), vec3(0.01, 0.06, 0.10), star_power);
	vec3 bajo = mix(vec3(0.11, 0.07, 0.17), vec3(0.02, 0.17, 0.24), star_power);
	vec3 color = mix(alto, bajo, smoothstep(0.0, 1.0, UV.y));
	// Focos que barren el escenario desde arriba.
	for (int i = 0; i < 5; i++) {
		float f = float(i);
		vec2 o = vec2((f - 2.0) * 0.42, -0.5);
		vec2 d = p - o;
		float angulo = atan(d.x, d.y) + sin(tiempo * (0.35 + f * 0.06) + f * 1.9) * 0.38;
		float haz = exp(-angulo * angulo * 130.0) * smoothstep(1.3, 0.0, length(d));
		vec3 tono = mix(0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + f * 1.25 + 0.6), vec3(0.3, 0.9, 1.0), star_power);
		color += tono * haz * (0.07 + energia * 0.16);
	}
	COLOR = vec4(color, 1.0);
}
