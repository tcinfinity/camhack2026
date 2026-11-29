// The dark that closes off the edges of the dig map (CB-005 §7).
shader_type canvas_item;

uniform vec4 background : source_color;

void fragment() {
	float r = length((UV - 0.5) * vec2(1.85, 1.95));
	COLOR = vec4(background.rgb, smoothstep(0.55, 1.05, r) * 0.92);
}
