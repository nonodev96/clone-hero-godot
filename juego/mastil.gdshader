shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float avance = 0.0;
uniform float star_power = 0.0;
uniform float pulso = 0.0;
varying vec3 lugar;

void vertex() {
	lugar = VERTEX;
}

void fragment() {
	float x = lugar.x;
	float z = lugar.z;
	float lejos = smoothstep(-22.0, -12.0, z);
	vec3 color = mix(vec3(0.05, 0.043, 0.085), vec3(0.02, 0.10, 0.15), star_power);
	// Vetas que se mueven con la canción.
	float veta = sin(x * 9.0 + sin((z - avance) * 0.35) * 1.5) * 0.5 + 0.5;
	color += veta * 0.012;
	color += vec3(0.05, 0.03, 0.10) * pulso * smoothstep(-14.0, 0.0, z);
	// Una cuerda por carril.
	float cuerda = abs(fract(x + 0.5) - 0.5);
	float grosor = fwidth(x) + 0.012;
	color = mix(color, mix(vec3(0.36, 0.33, 0.48), vec3(0.3, 0.75, 0.9), star_power), (1.0 - smoothstep(grosor * 0.5, grosor, cuerda)) * 0.7);
	// Bordes.
	float borde = smoothstep(2.58, 2.62, abs(x));
	color = mix(color, mix(vec3(0.75, 0.71, 0.86), vec3(0.35, 0.9, 1.0), star_power), borde);
	ALBEDO = color;
	ALPHA = lejos * 0.97;
}
