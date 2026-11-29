extends RefCounted
## The set for the base-arrival beat: the hub's diorama as a new game has it
## (the hab, the dish, empty pads) and the lander that brought it all down.

const World := preload("res://base/BaseWorld.gd")
const K := preload("res://art/base/BaseKit.gd")
const LANDER_AT := Vector2(7.0, -23.0)  # Blender x, y: clear of every plot


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "BaseSet"
	var world := World.new()
	world.name = "Base"
	for id: String in Buildings.ids():
		world.set_building(id, int(Buildings.info(id).get("start_tier", 0)), false)
	root.add_child(world)
	root.add_child(_lander())
	return root


## Four splayed legs, a foil-gold descent stage, the cabin and the engine bell.
static func _lander() -> Node3D:
	var n := Node3D.new()
	n.name = "Lander"
	n.position = K.at(LANDER_AT.x, LANDER_AT.y, BaseTerrain.new().height(LANDER_AT.x, LANDER_AT.y))
	n.rotation.y = 0.5
	K.box(n, 0, 0, 2.0, 3.6, 3.6, 1.6, "yellow", 0.0, 0.25)
	K.cyl(n, 0, 0, 0.9, 0.9, 0.8, "dark", 0.4)
	K.cyl(n, 0, 0, 3.8, 1.5, 2.0, "hull", 1.1)
	K.dome(n, 0, 0, 4.8, 1.1, "hull2", 0.7)
	K.box(n, 0, -1.4, 3.9, 0.9, 0.2, 0.5, "window", 0.0, 0.02)
	K.rod(n, Vector3(0, 0, 5.5), Vector3(0, 0, 6.6), 0.05, "hull2")
	K.ball(n, 0, 0, 6.7, 0.12, "red")
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			K.rod(n, Vector3(x * 1.6, y * 1.6, 2.2), Vector3(x * 3.0, y * 3.0, 0.15), 0.13, "hull2")
			K.rod(n, Vector3(x * 1.7, y * 1.7, 1.4), Vector3(x * 2.6, y * 2.6, 0.75), 0.07, "hull2")
			K.cyl(n, x * 3.0, y * 3.0, 0.08, 0.55, 0.16, "dark")
	return n
