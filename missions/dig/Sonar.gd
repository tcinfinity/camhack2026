class_name Sonar
extends RefCounted
## A DigState's sonar (CB-005 §4, CONTRACTS §15): the only thing that maps tiles at a
## distance, and the fog the view draws from it. Owner: C.

## Cells mapped for the first time, on the rover's layer.
signal cells_mapped(layer: int, cells: Array[Vector2i])

const FOG_STEPS := 3

var _state: WeakRef  # the DigState that owns this; weak, or neither is freed


func _init(state: DigState) -> void:
	_state = weakref(state)


## Maps every tile within `radius` tiles of `origin` on the current layer and
## returns the newly mapped ones.
func ping(origin: Vector2i, radius: int) -> Array[Vector2i]:
	var state: DigState = _state.get_ref()
	var bitmap := state.mapped(state.layer)
	var area := Rect2i(Vector2i.ZERO, state.size(state.layer))
	var found: Array[Vector2i] = []
	for y in range(origin.y - radius, origin.y + radius + 1):
		for x in range(origin.x - radius, origin.x + radius + 1):
			var p := Vector2i(x, y)
			if area.has_point(p) and Vector2(p - origin).length() <= radius + 0.01 and not bitmap.get_bitv(p):
				bitmap.set_bitv(p, true)
				found.append(p)
	if not found.is_empty():
		cells_mapped.emit(state.layer, found)
	return found


## One R8 pixel per tile: 4-way steps to the nearest unmapped tile, 0 for an unmapped
## one, at most FOG_STEPS. The layer's edge does not count as unmapped.
func distance_to_unmapped(layer: int) -> Image:
	var state: DigState = _state.get_ref()
	var dims := state.size(layer)
	var bitmap := state.mapped(layer)
	var image := Image.create_empty(dims.x, dims.y, false, Image.FORMAT_R8)
	var steps := {}  # cell -> distance
	var front: Array[Vector2i] = []
	for y in dims.y:
		for x in dims.x:
			if not bitmap.get_bit(x, y):
				steps[Vector2i(x, y)] = 0
				front.append(Vector2i(x, y))
	for distance in range(1, FOG_STEPS):
		var next: Array[Vector2i] = []
		for p in front:
			for d in DigState.DIRS:
				var n: Vector2i = p + d
				if Rect2i(Vector2i.ZERO, dims).has_point(n) and not steps.has(n):
					steps[n] = distance
					next.append(n)
		front = next
	for y in dims.y:
		for x in dims.x:
			image.set_pixel(x, y, Color8(steps.get(Vector2i(x, y), FOG_STEPS), 0, 0))
	return image
