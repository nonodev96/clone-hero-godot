shader_type canvas_item;
// Enlarges the background. A touch of noise, below one color step, hides the bands that
// dark gradients would show.

void fragment() {
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	COLOR = vec4(texture(TEXTURE, UV).rgb + (noise - 0.5) / 255.0, 1.0);
}
