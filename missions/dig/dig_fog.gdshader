// The dig map's fog (CB-005 §7), over a map of `grid` tiles with `margin` tiles round
// it. `steps` is Sonar.distance_to_unmapped: per tile, steps to unmapped ground (0 =
// unmapped). Mapped tiles fade towards it; unmapped ones beside mapped ground haze.
shader_type canvas_item;

uniform sampler2D steps : filter_nearest, repeat_disable;
uniform vec2 grid = vec2(20.0, 14.0);
uniform float margin = 2.0;
uniform vec4 background : source_color;
uniform vec4 haze : source_color;

float at(vec2 tile) {
	if (tile.x < 0.0 || tile.y < 0.0 || tile.x >= grid.x || tile.y >= grid.y) {
		return 0.0;
	}
	return floor(texture(steps, (tile + 0.5) / grid).r * 255.0 + 0.5);
}

bool mapped_within(vec2 tile, int reach) {
	for (int y = -reach; y <= reach; y++) {
		for (int x = -reach; x <= reach; x++) {
			if (abs(x) + abs(y) <= reach && at(tile + vec2(float(x), float(y))) > 0.0) {
				return true;
			}
		}
	}
	return false;
}

void fragment() {
	vec2 tile = floor(UV * (grid + 2.0 * margin) - margin);
	float d = at(tile);
	if (d > 0.0) {
		// Tile opacity 0.55 / 0.8 / 1.0 at one, two and three or more steps.
		float opacity = d < 1.5 ? 0.55 : (d < 2.5 ? 0.8 : 1.0);
		COLOR = vec4(background.rgb, 1.0 - opacity);
	} else if (mapped_within(tile, 1)) {
		COLOR = vec4(haze.rgb, 0.45);
	} else if (mapped_within(tile, 2)) {
		COLOR = vec4(haze.rgb, 0.18);
	} else {
		COLOR = vec4(0.0);
	}
}
