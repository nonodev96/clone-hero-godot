shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float scroll_offset = 0.0;
uniform float star_power = 0.0;
uniform float beat = 0.0;
varying vec3 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	float x = place.x;
	float z = place.z;
	float fade = smoothstep(-22.0, -12.0, z);
	vec3 color = mix(vec3(0.05, 0.043, 0.085), vec3(0.02, 0.10, 0.15), star_power);
	// Wood grain that moves with the song.
	float grain = sin(x * 9.0 + sin((z - scroll_offset) * 0.35) * 1.5) * 0.5 + 0.5;
	color += grain * 0.012;
	color += vec3(0.05, 0.03, 0.10) * beat * smoothstep(-14.0, 0.0, z);
	// One string per lane.
	float string_line = abs(fract(x + 0.5) - 0.5);
	float thickness = fwidth(x) + 0.012;
	color = mix(color, mix(vec3(0.36, 0.33, 0.48), vec3(0.3, 0.75, 0.9), star_power), (1.0 - smoothstep(thickness * 0.5, thickness, string_line)) * 0.7);
	// Edges.
	float border = smoothstep(2.58, 2.62, abs(x));
	color = mix(color, mix(vec3(0.75, 0.71, 0.86), vec3(0.35, 0.9, 1.0), star_power), border);
	ALBEDO = color;
	ALPHA = fade * 0.97;
}
