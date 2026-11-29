class_name ResourceIcon
extends Control
## Original faceted ore and gem icons, drawn in code so they are crisp from 16 to
## 64 px. `ResourceIcon.make("ice", 24)`; ResourceIcon.paint() draws one inside
## another Control's _draw. Ids: Economy.RESOURCES plus CB-003's "water",
## "propellant" and "echo_shard". Owner: D.

const COLORS := {"iron": Color("c4673b"), "ice": HudStyle.CYAN, "lumenite": HudStyle.GREEN,
		"vantrium": Color("aebbd4"), "areite": Color("e455c8"), "solite": HudStyle.AMBER, "water": Color("4f9dff"), "propellant": Color("ff5f7e"),
		"echo_shard": Color("b48cff")}

## id -> [[shade, [x, y, x, y, ...]], ...] on a 24 x 24 grid. Shade > 0 is lit,
## < 0 in shadow.
const SHAPES := {
	# A chunky, broken lump of ore.
	"iron": [[0.0, [3, 9, 9, 3, 17, 4, 22, 11, 19, 20, 8, 21, 2, 16]],
			[0.35, [3, 9, 9, 3, 17, 4, 12, 11]], [-0.25, [17, 4, 22, 11, 19, 20, 12, 11]],
			[-0.45, [12, 11, 19, 20, 8, 21]]],
	# Two hexagonal crystal points.
	"ice": [[0.0, [8, 22, 5, 9, 11, 1, 16, 9, 14, 22]], [0.55, [8, 22, 5, 9, 11, 1, 10, 10]],
			[-0.2, [11, 1, 16, 9, 14, 22, 10, 10]], [0.25, [15, 22, 16, 13, 20, 9, 22, 15, 20, 22]]],
	# A cluster of three glowing spikes on a base.
	"lumenite": [[-0.1, [2, 10, 7, 8, 10, 19, 5, 20]], [0.0, [8, 19, 9, 6, 13, 1, 16, 7, 15, 19]],
			[0.5, [8, 19, 9, 6, 13, 1, 12, 8]], [-0.2, [14, 19, 18, 9, 22, 8, 20, 20]],
			[-0.45, [3, 19, 21, 19, 18, 23, 6, 23]]],
	# A stack of two milled metal ingots.
	"vantrium": [[0.0, [7, 5, 17, 5, 20, 12, 4, 12]], [0.55, [7, 5, 17, 5, 15, 8, 9, 8]],
			[-0.15, [2, 13, 11, 13, 13, 21, 0, 21]], [-0.35, [13, 13, 22, 13, 24, 21, 15, 21]],
			[0.35, [2, 13, 11, 13, 10, 16, 3, 16]]],
	# A rounded nodule split into bright segments.
	"areite": [[0.0, [8, 2, 16, 2, 22, 8, 22, 16, 16, 22, 8, 22, 2, 16, 2, 8]],
			[0.55, [8, 2, 16, 2, 12, 12]], [0.25, [2, 8, 8, 2, 12, 12, 2, 16]],
			[-0.2, [22, 8, 22, 16, 12, 12]], [-0.4, [12, 12, 22, 16, 16, 22, 8, 22]]],
	# A four-pointed sunstone.
	"solite": [[0.0, [12, 0, 15, 9, 24, 12, 15, 15, 12, 24, 9, 15, 0, 12, 9, 9]],
			[0.65, [12, 0, 12, 12, 9, 9]], [0.4, [0, 12, 9, 9, 12, 12]], [-0.25, [15, 9, 24, 12, 12, 12]],
			[-0.45, [12, 12, 15, 15, 12, 24]], [0.75, [9, 12, 12, 9, 15, 12, 12, 15]]],
	# A droplet.
	"water": [[0.0, [12, 1, 17, 9, 20, 14, 19, 19, 15, 22, 9, 22, 5, 19, 4, 14, 7, 9]],
			[0.5, [12, 1, 7, 9, 4, 14, 7, 15, 9, 10]], [-0.3, [20, 14, 19, 19, 15, 22, 9, 22, 15, 18]]],
	# A pressure canister with a valve.
	"propellant": [[-0.35, [9, 1, 15, 1, 15, 5, 9, 5]], [0.0, [5, 8, 8, 5, 16, 5, 19, 8, 19, 21, 17, 23, 7, 23, 5, 21]],
			[0.45, [7, 8, 10, 8, 10, 21, 7, 21]], [-0.4, [5, 13, 19, 13, 19, 16, 5, 16]]],
	# A splintered shard with a loose fragment.
	"echo_shard": [[0.0, [10, 23, 7, 13, 15, 1, 14, 9, 19, 11]], [0.5, [7, 13, 15, 1, 11, 13]],
			[-0.35, [10, 23, 11, 13, 19, 11]], [0.2, [18, 22, 17, 16, 22, 15]]],
}
const GRID := 24.0

var id := "iron"


static func make(resource: String, size: int) -> ResourceIcon:
	var icon := ResourceIcon.new()
	icon.id = resource
	icon.custom_minimum_size = Vector2(size, size)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


static func color(resource: String) -> Color:
	return COLORS.get(resource, HudStyle.TEXT)


## [[shade, PackedVector2Array in 0..1], ...]
static func facets(resource: String) -> Array:
	var out := []
	for f: Array in SHAPES.get(resource, []):
		var flat: Array = f[1]
		var points := PackedVector2Array()
		for i in range(0, flat.size(), 2):
			points.append(Vector2(flat[i], flat[i + 1]) / GRID)
		out.append([f[0], points])
	return out


static func paint(canvas: CanvasItem, resource: String, rect: Rect2) -> void:
	var base := color(resource)
	for f: Array in facets(resource):
		var shade: float = f[0]
		var fill := base.lightened(shade) if shade >= 0.0 else base.darkened(-shade)
		var points: PackedVector2Array = Transform2D(0.0, rect.size, 0.0, rect.position) * (f[1] as PackedVector2Array)
		canvas.draw_colored_polygon(points, fill)
		points.append(points[0])
		# The polygon itself is not antialiased; a hairline of its colour smooths it.
		canvas.draw_polyline(points, fill, 1.0, true)


func _draw() -> void:
	paint(self, id, Rect2(Vector2.ZERO, size))
