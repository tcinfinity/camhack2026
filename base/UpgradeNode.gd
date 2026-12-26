extends Button
## One node of the upgrade graph, drawn in code: a square tile for a building
## tier, a disc for a chassis or module. Its look is its state (see
## UpgradeGraph): owned green, available cyan (glowing when it can be paid for,
## with the price under it), building amber, locked dim with a padlock, hidden a
## "?". An "EARTH" or "STORY" tag marks a gate on the way in.

const TILE := Vector2(60, 56)
const DISC := Vector2(40, 40)
## Building line icons on UpgradeIcon's 24 x 24 grid, same stroke forms.
const BUILDINGS := {
	"command_hab": [[2, 20, 22, 20], [12, 20, 9, 180, 360], [10, 20, 10, 15, 14, 15, 14, 20], [12, 11, 12, 5],
			[12, 4, 1.4]],
	"comms_array": [[9, 9, 7, 45, 225], [4, 4, 14, 14], [9, 9, 15, 3], [15, 3, 1.4], [9, 15, 6, 22],
			[9, 15, 13, 22], [3, 22, 19, 22]],
	"optics_lab": [[4, 21, 20, 21], [6, 21, 6, 14, 18, 14, 18, 21], [12, 14, 6, 180, 360], [13, 10, 20, 3],
			[16, 12, 22, 6]],
	"workshop": [[3, 21, 3, 11], [12, 11, 9, 180, 360], [21, 11, 21, 21], [2, 21, 22, 21],
			[8, 21, 8, 13, 16, 13, 16, 21], [8, 17, 16, 17]],
	"refinery": [[3, 21, 21, 21], [5, 21, 5, 8, 9, 8, 9, 21], [13, 21, 13, 3, 17, 3, 17, 21], [9, 13, 13, 13],
			[17, 16, 21, 16, 21, 21]],
	"water_plant": [[12, 2, 7, 10, 6, 14, 7, 18, 12, 21, 17, 18, 18, 14, 17, 10, 12, 2], [12, 14, 3.5, 90, 180]],
	"sensor_mast": [[12, 22, 12, 4], [7, 22, 12, 12, 17, 22], [12, 4, 1.8], [12, 4, 5, 130, 230],
			[12, 4, 5, -50, 50], [12, 4, 9, 140, 220], [12, 4, 9, -40, 40]],
	"armoury": [[3, 20, 21, 20], [6, 20, 6, 15, 15, 15, 15, 20], [11, 15, 5, 180, 360], [14, 12, 22, 6],
			[3, 12, 7, 12]],
	"return_launcher": [[12, 2, 15, 7, 15, 16, 9, 16, 9, 7, 12, 2], [9, 12, 6, 17, 9, 16], [15, 12, 18, 17, 15, 16],
			[10, 18, 12, 22, 14, 18], [12, 9, 1.5]],
	"defence_grid": [[12, 2, 20, 6, 19, 15, 12, 22, 5, 15, 4, 6, 12, 2], [12, 11, 3], [12, 8, 12, 4]],
	"greenhouse": [[2, 20, 22, 20], [12, 20, 9, 180, 360], [12, 20, 12, 13], [12, 15, 9, 12, 8, 15, 12, 16],
			[12, 14, 15, 11, 16, 14, 12, 15]],
}

var key := ""
var node := {}
var picked := false
var _t := 0.0


func _init(node_key := "", kind := "building") -> void:
	key = node_key
	name = node_key.replace(":", "_")
	focus_mode = Control.FOCUS_NONE  # the tree walks the graph itself
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size = TILE if kind == "building" else DISC
	custom_minimum_size = size
	for slot: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(slot, StyleBoxEmpty.new())


func show_node(data: Dictionary, selected: bool) -> void:
	node = data
	picked = selected
	set_process(node["state"] == "available" and node["affordable"])
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if node.is_empty():
		return
	var state: String = node["state"]
	var item: bool = node["kind"] == "item"
	var edge := Color(1, 1, 1, 0.18)
	var fill := Color(0.04, 0.05, 0.08, 0.95)
	var ink := Color(HudStyle.TEXT, 0.42)
	var width := 1.0
	match state:
		"owned":
			edge = HudStyle.GREEN
			fill = Color(0.06, 0.2, 0.16, 0.96)
			ink = HudStyle.TEXT
			width = 1.5
		"available":
			edge = HudStyle.TEXT
			fill = Color(0.16, 0.15, 0.145, 0.96)
			ink = HudStyle.TEXT
			width = 2.0 if node["affordable"] else 1.0
		"building":
			edge = HudStyle.AMBER
			ink = HudStyle.AMBER
	var box := Rect2(Vector2.ZERO, size)
	if state == "available" and node["affordable"]:
		var pulse := 0.5 + 0.5 * sin(_t * 3.0)
		for i in 3:
			_shape(box.grow(3.0 + i * 2.5), item, Color.TRANSPARENT, Color(HudStyle.TEXT, (0.28 - i * 0.08) * (0.4 + pulse)), 2.5)
	_shape(box, item, fill, edge, width)
	if picked:
		_shape(box.grow(5.0), item, Color(HudStyle.TEXT, 0.1), HudStyle.TEXT, 2.5)
	elif is_hovered():
		_shape(box.grow(3.0), item, Color.TRANSPARENT, Color(HudStyle.TEXT, 0.5), 1.0)

	if state == "hidden":
		var f := HudStyle.font("bold")
		var px := 20 if item else 26
		draw_string(f, Vector2(0, size.y * 0.5 + px * 0.36), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, px, ink)
	elif item:
		_strokes(UpgradeIcon.SHAPES.get(node["id"], []), Rect2(size * 0.5 - Vector2(12, 12), Vector2(24, 24)), ink)
	else:
		_strokes(BUILDINGS.get(node["id"], []), Rect2(Vector2(size.x * 0.5 - 15, 6), Vector2(30, 30)), ink)
		draw_string(HudStyle.font("caps_bold", 12), Vector2(0, size.y - 6), _numeral(),
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color(edge, 1.0) if state != "locked" else ink)

	var corner := Vector2(size.x - 5, 5) if not item else Vector2(size.x - 5, size.y - 5)
	if state == "owned":
		_badge(corner, HudStyle.GREEN)
		draw_polyline(PackedVector2Array([corner + Vector2(-3.5, 0), corner + Vector2(-1, 2.5),
				corner + Vector2(3.5, -2.5)]), Color(0.03, 0.08, 0.06), 1.8, true)
	elif state == "locked":
		_badge(corner, Color(0.16, 0.13, 0.08))
		draw_rect(Rect2(corner + Vector2(-3.5, -1), Vector2(7, 5)), HudStyle.AMBER)
		draw_arc(corner + Vector2(0, -1), 2.4, PI, TAU, 10, HudStyle.AMBER, 1.3, true)
	if node["gate"] != "" and state != "owned":
		_tag(str(node["gate"]).to_upper(), HudStyle.GREEN if node["gate_met"] else HudStyle.AMBER)
	if state == "available" and not item:
		_price(node["cost"])


func _numeral() -> String:
	return preload("res://base/UpgradeGraph.gd").NUMERALS[int(node["tier"]) - 1]


func _shape(box: Rect2, round_one: bool, fill: Color, edge: Color, width: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.draw_center = fill.a > 0.0
	sb.border_color = edge
	sb.set_border_width_all(ceili(width))
	sb.set_corner_radius_all(int(box.size.x * 0.5) if round_one else 0)
	sb.anti_aliasing = true
	draw_style_box(sb, box)


func _strokes(strokes: Array, box: Rect2, ink: Color) -> void:
	var k := box.size.x / 24.0
	for stroke: Array in strokes:
		match stroke.size():
			3:
				draw_arc(box.position + Vector2(stroke[0], stroke[1]) * k, stroke[2] * k, 0.0, TAU, 24, ink, 1.6, true)
			5:
				draw_arc(box.position + Vector2(stroke[0], stroke[1]) * k, stroke[2] * k, deg_to_rad(stroke[3]),
						deg_to_rad(stroke[4]), 18, ink, 1.6, true)
			_:
				var points := PackedVector2Array()
				for i in range(0, stroke.size(), 2):
					points.append(box.position + Vector2(stroke[i], stroke[i + 1]) * k)
				draw_polyline(points, ink, 1.6, true)


func _badge(at: Vector2, color: Color) -> void:
	draw_circle(at, 7.0, color, true, -1.0, true)


func _tag(word: String, color: Color) -> void:
	var f := HudStyle.font("caps_bold", 10)
	var w := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8.0
	var box := Rect2(Vector2((size.x - w) * 0.5, -9), Vector2(w, 13))
	draw_rect(box, Color(0.03, 0.04, 0.07))
	draw_rect(box, Color(color, 0.8), false, 1.0)
	draw_string(f, box.position + Vector2(4, 10), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)


## The price under an available tile: number and resource icon, short ones red.
func _price(cost: Dictionary) -> void:
	var f := HudStyle.font("mono_bold")
	var parts := []
	var total := 0.0
	for r: String in cost:
		var n := str(int(cost[r]))
		var w := f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		parts.append([r, n, w])
		total += w + 13.0 + 4.0
	if parts.is_empty():
		return
	total -= 4.0
	var x := (size.x - total) * 0.5
	var y := size.y + 5.0
	draw_rect(Rect2(x - 4, y, total + 8, 15), Color(0.02, 0.03, 0.06, 0.95))
	for part: Array in parts:
		var have := GameState.echo_shards if part[0] == "echo_shards" else Economy.amount(part[0])
		draw_string(f, Vector2(x, y + 12), part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				HudStyle.TEXT if have >= int(cost[part[0]]) else HudStyle.RED)
		x += part[2] + 1.0
		ResourceIcon.paint(self, "echo_shard" if part[0] == "echo_shards" else part[0], Rect2(x, y + 2, 11, 11))
		x += 12.0 + 4.0
