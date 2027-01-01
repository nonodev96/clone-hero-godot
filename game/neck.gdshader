shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float scroll_offset = 0.0;
uniform float star_power = 0.0;
uniform float beat = 0.0;
uniform float miss = 0.0;
// Light of each lane, from left to right: 0 off, about 0.3 with the fret down, 1 on a hit.
uniform float lane_light[5];
uniform vec4 lane_color[5] : source_color;
// Same order as Settings.CHOICES.neck: night, wood, carbon and grid.
uniform int style = 0;
uniform float opacity = 0.95;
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
	float along = z - scroll_offset;
	if (style == 0) {
		color += grain * 0.012;
	} else if (style == 1) {
		// Planks with long veins.
		float plank = floor(x * 1.2 + 0.5);
		float vein = sin(x * 38.0 + sin(along * 0.5 + plank * 2.1) * 2.5 + sin(along * 1.7 + plank) * 0.6) * 0.5 + 0.5;
		vec3 wood = mix(vec3(0.085, 0.032, 0.014), vec3(0.20, 0.085, 0.035), vein * 0.6 + 0.2 * sin(plank * 4.0) + 0.2);
		color = mix(wood, wood * vec3(0.3, 0.9, 1.5), star_power);
	} else if (style == 2) {
		// Weave that blurs into its average when it gets too fine to see.
		vec2 cell = vec2(x, along) * 7.0;
		float weave = mod(floor(cell.x) + floor(cell.y), 2.0) < 0.5 ? fract(cell.x) : fract(cell.y);
		color += mix(0.045, weave * 0.09, smoothstep(0.5, 0.1, fwidth(cell.y)));
	} else {
		float line = abs(fract(along * 0.5) - 0.5) * 2.0;
		float soft = fwidth(along) + 0.03;
		color = mix(vec3(0.015, 0.01, 0.04), vec3(0.0, 0.05, 0.09), star_power);
		color += mix(vec3(0.55, 0.08, 0.6), vec3(0.1, 0.6, 0.8), star_power) * (1.0 - smoothstep(0.0, soft * 2.0, line)) * 0.6;
	}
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
	ALPHA = fade * mix(opacity, 1.0, border);
}
