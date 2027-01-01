shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float scroll_offset = 0.0;
uniform float star_power = 0.0;
uniform float beat = 0.0;
uniform float miss = 0.0;
// Light of each lane, from left to right: 0 off, about 0.3 with the fret down, 1 on a hit.
uniform float lane_light[5];
uniform vec4 lane_color[5] : source_color;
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
	// The lane lights up from the fret towards the far end.
	int lane = int(clamp(floor(x + 2.5), 0.0, 4.0));
	float lit = lane_light[lane];
	float across = 1.0 - abs(fract(x + 0.5) - 0.5) * 2.0;
	float reach = smoothstep(-5.0 - 13.0 * lit, 0.5, z);
	color += lane_color[lane].rgb * lit * reach * (0.30 + 0.35 * (1.0 - across));
	// One string per lane.
	float string_line = abs(fract(x + 0.5) - 0.5);
	float thickness = fwidth(x) + 0.012;
	color = mix(color, mix(vec3(0.36, 0.33, 0.48), vec3(0.3, 0.75, 0.9), star_power), (1.0 - smoothstep(thickness * 0.5, thickness, string_line)) * 0.7);
	// Edges.
	float border = smoothstep(2.58, 2.62, abs(x));
	color = mix(color, mix(vec3(0.75, 0.71, 0.86), vec3(0.35, 0.9, 1.0), star_power), border);
	color = mix(color, vec3(1.0, 0.12, 0.15), miss * max(border, smoothstep(1.2, 2.6, abs(x)) * 0.45) * smoothstep(-16.0, 0.0, z));
	ALBEDO = color;
	ALPHA = fade * 0.97;
}
