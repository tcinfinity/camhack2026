class_name BaseArt
extends RefCounted
## The base's buildings, one node per state (CB-003 §1.1): empty plot, scaffold
## with the cyan hologram, tier 1-3. Built in code; to swap in detailed meshes,
## return a loaded scene from building() for that id and tier. Owner: WS-1.

const K := preload("res://art/base/BaseKit.gd")
## id -> [plot centre (Blender x, y), footprint w, d, height of the finished look]
const PLOTS := {
	"command_hab": [Vector2(0, 6), 10.0, 7.0, 6.5],
	"comms_array": [Vector2(-11, 14), 5.0, 5.0, 7.0],
	"water_plant": [Vector2(-22, 9), 7.0, 6.0, 6.0],
	"return_launcher": [Vector2(-25, 23), 7.0, 7.0, 17.0],
	"optics_lab": [Vector2(12, 12), 7.0, 7.0, 6.5],
	"sensor_mast": [Vector2(21, 16), 3.5, 3.5, 19.0],
	"workshop": [Vector2(-16, -6), 10.0, 7.5, 4.5],
	"refinery": [Vector2(-6, -11), 8.0, 4.5, 6.5],
	"greenhouse": [Vector2(4, -10), 7.5, 7.5, 3.6],
	"armoury": [Vector2(14, -6), 8.8, 7.4, 6.0],
	"defence_grid": [Vector2(-29, -5), 6.0, 6.0, 3.0],
}


const GHOST := preload("res://art/base/holo_ghost.gdshader")

static var _ghost: ShaderMaterial


## The finished building at `tier` (1-3), standing on `plot` (its own by default).
static func building(id: String, tier: int, plot := "") -> Node3D:
	var n := _root(id, plot)
	match id:
		"command_hab": _hab(n, tier)
		"comms_array": _comms(n, tier)
		"water_plant": _water(n, tier)
		"return_launcher": _launcher(n, tier)
		"optics_lab": _optics(n, tier)
		"sensor_mast": _mast(n, tier)
		"workshop": _workshop(n, tier)
		"refinery": _refinery(n, tier)
		"greenhouse": _greenhouse(n)
		"armoury": _armoury(n, tier)
		"defence_grid": _defence(n, tier, PLOTS[plot if plot != "" else id][0])
	return n


## A bare concrete pad ringed with marker lights.
static func empty_plot(id: String) -> Node3D:
	var n := _root(id)
	var r := minf(PLOTS[id][1], PLOTS[id][2]) * 0.6
	K.cyl(n, 0, 0, 0.03, r, 0.06, "concrete")
	for i in 12:
		var a := TAU * i / 12.0
		K.ball(n, r * cos(a), r * sin(a), 0.15, 0.1, "amber")
	return n


## Under construction: slab, scaffolding, tower crane and the cyan outline of the
## finished building. `bare` skips the slab and finished section (an upgrade
## scaffolds the building that is already there).
static func scaffold(id: String, bare := false, plot := "") -> Node3D:
	var n := _root(id, plot)
	var w: float = PLOTS[id][1]
	var d: float = PLOTS[id][2]
	var h: float = minf(PLOTS[id][3], 9.0)
	var x := w * 0.5
	var y := d * 0.5
	if not bare:
		K.box(n, 0, 0, 0.2, w + 0.2, d - 0.4, 0.4, "concrete")
		K.box(n, -x + 1.1, 0, 1.6, 2.2, d - 0.4, 2.4, "hull2")
		K.box(n, -x + 1.1, -y + 0.15, 1.2, 1.2, 0.1, 1.6, "dark")
	var top := h - 0.6
	for gx: float in [-x, -x * 0.5, 0.0, x * 0.5, x]:
		for gy: float in [-y, 0.0, y]:
			K.rod(n, Vector3(gx, gy, 0.4), Vector3(gx, gy, top), 0.06, "scaffold")
	for level in 3:
		var z := top * (level + 1) / 3.0
		for gy: float in [-y, 0.0, y]:
			K.rod(n, Vector3(-x, gy, z), Vector3(x, gy, z), 0.05, "scaffold")
		for gx: float in [-x, 0.0, x]:
			K.rod(n, Vector3(gx, -y, z), Vector3(gx, y, z), 0.05, "scaffold")
		K.rod(n, Vector3(-x * 0.5 + level * x * 0.5, -y, z - top / 3.0), Vector3(level * x * 0.5, -y, z), 0.04, "scaffold")
	var holo := Node3D.new()
	holo.name = "Hologram"
	n.add_child(holo)
	var e := x + 0.2
	var f := y + 0.2
	for corner: Vector2 in [Vector2(-e, -f), Vector2(e, -f), Vector2(-e, f), Vector2(e, f)]:
		K.rod(holo, Vector3(corner.x, corner.y, 0.4), Vector3(corner.x, corner.y, h), 0.045, "holo")
	for gy: float in [-f, f]:
		K.rod(holo, Vector3(-e, gy, h), Vector3(e, gy, h), 0.045, "holo")
	for gx: float in [-e, e]:
		K.rod(holo, Vector3(gx, -f, h), Vector3(gx, f, h), 0.045, "holo")
		K.rod(holo, Vector3(gx, 0, h), Vector3(gx * 0.62, 0, h + 1.2), 0.045, "holo")
	K.rod(holo, Vector3(-e * 0.62, 0, h + 1.2), Vector3(e * 0.62, 0, h + 1.2), 0.045, "holo")
	_crane(n, x + 2.1, 2.0, h + 7.0, w + 4.0)
	return n


## What `tier` of `id` would look like on `plot`: the scaffolding and the
## building inside it, as one shimmering hologram.
static func preview(id: String, tier: int, plot: String) -> Node3D:
	var n := Node3D.new()
	n.name = "Preview"
	n.add_child(scaffold(id, true, plot))
	var model := building(id, tier, plot)
	model.scale = Vector3.ONE * 1.02  # clear of the standing building's faces
	n.add_child(model)
	if _ghost == null:
		_ghost = ShaderMaterial.new()
		_ghost.shader = GHOST
	for mesh: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _ghost
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## The lit outline round a plot that is pointed at.
static func highlight(plot: String) -> Node3D:
	var n := _root("Highlight", plot)
	var x: float = PLOTS[plot][1] * 0.5 + 0.5
	var y: float = PLOTS[plot][2] * 0.5 + 0.5
	for gx: float in [-x, x]:
		for gy: float in [-y, y]:  # corner brackets, a post at each
			var corner := Vector3(gx, gy, 0.15)
			K.rod(n, corner, corner - Vector3(signf(gx) * x * 0.5, 0, 0), 0.14, "cyan")
			K.rod(n, corner, corner - Vector3(0, signf(gy) * y * 0.5, 0), 0.14, "cyan")
			K.rod(n, corner, corner + Vector3(0, 0, 1.4), 0.08, "cyan")
	return n


static func _root(id: String, plot := "") -> Node3D:
	var n := Node3D.new()
	n.name = id
	var p: Vector2 = PLOTS[plot if plot != "" else id][0]
	n.position = K.at(p.x, p.y, 0.0)
	return n


static func _crane(n: Node3D, x: float, y: float, top: float, reach: float) -> void:
	K.rod(n, Vector3(x, y, 0), Vector3(x, y, top), 0.22, "yellow")
	K.rod(n, Vector3(x + 3.5, y, top), Vector3(x - reach + 3.5, y, top), 0.16, "yellow")
	K.rod(n, Vector3(x, y, top + 1.6), Vector3(x - reach + 3.5, y, top), 0.04, "scaffold")
	K.rod(n, Vector3(x, y, top + 1.6), Vector3(x + 3.5, y, top), 0.04, "scaffold")
	K.box(n, x + 3.5, y, top - 0.4, 1.4, 1.0, 0.8, "concrete")
	K.rod(n, Vector3(x - 6.5, y, top), Vector3(x - 6.5, y, top - 4.8), 0.025, "dark")
	K.box(n, x - 6.5, y, top - 5.2, 2.2, 0.4, 0.7, "hull2")
	K.ball(n, x, y, top + 0.35, 0.12, "red")


static func _hab(n: Node3D, tier: int) -> void:
	K.cyl(n, 0, -2, 0.02, 9.0, 0.08, "concrete")
	var barrel := K.cyl(n, 0, 0, 1.6, 3.2, 9.0, "hull")
	barrel.rotation.z = PI * 0.5
	K.dome(n, 0, 0, 2.4, 4.2, "hull", 0.85)
	K.box(n, 0, -3.3, 0.9, 1.6, 0.4, 1.8, "dark")
	K.box(n, 0, -3.45, 1.85, 1.4, 0.1, 0.1, "amber")
	var windows := 1 + tier
	for i in range(-windows, windows + 1):
		if i != 0:
			K.box(n, i * 1.1, -3.25, 1.8, 0.6, 0.1, 0.35, "window", 0.0, 0.02)
	if tier >= 2:
		for x: float in [-6.8, 6.8]:
			K.ball(n, x, 0, 1.2, 1.9, "hull", 1.2, 1.0, 0.75)
	K.rod(n, Vector3(0, 0, 5.9), Vector3(0, 0, 8.4), 0.05, "hull2")
	K.ball(n, 0, 0, 8.5, 0.12, "red")
	if tier >= 3:  # an observation deck on top, lit all round
		K.cyl(n, 0, 0, 6.4, 1.9, 1.1, "hull2")
		K.cyl(n, 0, 0, 6.5, 1.95, 0.3, "window")
		K.dome(n, 0, 0, 6.95, 1.9, "hull", 0.7)
		K.rod(n, Vector3(0, 0, 8.0), Vector3(0, 0, 11.0), 0.07, "hull2")
		K.ball(n, 0, 0, 11.1, 0.18, "red")


static func _dish(n: Node3D, x: float, y: float, z: float, r: float) -> void:
	for a: float in [0.0, 2.1, 4.2]:
		K.rod(n, Vector3(x + r * 0.6 * cos(a), y + r * 0.6 * sin(a), 0), Vector3(x, y, z - 0.4), 0.12, "hull2")
	var dish := K.ball(n, x, y, z, r, "hull", 1.0, 1.0, 0.28)
	dish.rotation_degrees = Vector3(50, 20, 0)


static func _comms(n: Node3D, tier: int) -> void:
	var r: float = [1.8, 2.6, 3.1][tier - 1]
	_dish(n, 0, 0, 4.6, r)
	K.rod(n, Vector3(0, 0, 4.6), Vector3(0.6, 1.6, 6.0), 0.06, "hull2")
	K.ball(n, 0.6, 1.6, 6.0, 0.18, "cyan")
	if tier >= 2:  # laser comms, up into the sky
		K.rod(n, Vector3(0.6, 1.6, 6.0), Vector3(21, 106, 120), 0.07, "cyan")
	if tier >= 3:  # relay uplink: a second dish and a mast
		_dish(n, 4.0, 1.0, 2.8, 1.4)
		K.rod(n, Vector3(-3.4, 1.0, 0), Vector3(-3.4, 1.0, 11.0), 0.1, "hull2")
		for z: float in [7.0, 9.0, 11.0]:
			K.box(n, -3.4, 1.0, z, 1.4, 0.12, 0.12, "cyan")


static func _tank(n: Node3D, x: float, y: float, height: float, r: float) -> void:
	K.cyl(n, x, y, height * 0.5, r, height, "hull")
	K.dome(n, x, y, height, r, "hull", 0.45)
	K.box(n, x, y - r, height * 0.5, 0.2, 0.08, height * 0.7, "dark")


static func _water(n: Node3D, tier: int) -> void:
	_tank(n, -2.0, -1.0, 5.0, 1.6)
	if tier >= 2:
		_tank(n, 1.5, -0.5, 4.0, 1.4)
		_tank(n, -0.5, 2.5, 3.5, 1.2)
		K.rod(n, Vector3(-2, -1, 2), Vector3(1.5, -0.5, 2), 0.18, "hull2")
	K.rod(n, Vector3(1.5, -0.5, 1.4), Vector3(6, -2, 1.4), 0.18, "hull2")
	if tier >= 3:  # coolant loop: a tall tank, radiator fins and cyan lines
		_tank(n, -4.8, 1.2, 7.4, 1.2)
		for i in 5:
			K.box(n, 0.4 + i * 0.75, -3.4, 1.3, 0.12, 1.6, 2.4, "panel")
		K.rod(n, Vector3(-4.8, 1.2, 6.0), Vector3(-2, -1, 5.4), 0.12, "cyan")


static func _launcher(n: Node3D, tier: int) -> void:
	K.cyl(n, 0, 0, 0.25, 5.0, 0.5, "concrete")
	var r: float = [0.9, 1.15, 1.35][tier - 1]
	var length: float = [13.0, 14.5, 16.0][tier - 1]
	var nose := 0.5 + length + 1.2
	K.cyl(n, 0, 0, 0.5 + length * 0.5, r, length, "hull")
	K.cyl(n, 0, 0, nose, r, 2.4, "red" if tier >= 3 else "hull", 0.0)
	K.cyl(n, 0, 0, 9.0, r + 0.02, 0.5, "red")
	for a: float in [0.0, 2.1, 4.2]:
		K.cyl(n, r * cos(a), r * sin(a), 1.6, 0.5, 2.0, "hull2", 0.05)
	if tier >= 2:  # strap-on boosters
		for x: float in [-1.0, 1.0]:
			K.cyl(n, x * (r + 0.5), -0.4, 4.0, 0.5, 7.0, "hull2")
			K.cyl(n, x * (r + 0.5), -0.4, 8.0, 0.5, 1.0, "hull", 0.0)
	var sides: Array = [-2.2, 2.6] if tier >= 3 else [-2.2]
	for x: float in sides:
		for z in range(0, 15, 3):
			K.rod(n, Vector3(x, -1, z), Vector3(x, -1, z + 3), 0.1, "scaffold")
			K.rod(n, Vector3(x, 1, z), Vector3(x, 1, z + 3), 0.1, "scaffold")
			K.rod(n, Vector3(x, -1, z), Vector3(x, 1, z + 3), 0.06, "scaffold")
		K.rod(n, Vector3(x, 0, 11), Vector3(signf(x) * r, 0, 11), 0.12, "scaffold")
		K.ball(n, x, 0, 15.3, 0.15, "red")


static func _optics(n: Node3D, tier: int) -> void:
	K.cyl(n, 0, 0, 1.2, 3.2, 2.4, "hull2")
	K.dome(n, 0, 0, 2.4, 3.0, "hull", 0.9)
	var slot := K.box(n, 0, -2.6, 4.0, 0.8, 1.0, 3.4, "dark")
	slot.rotation_degrees.x = -30
	var reach: float = [1.0, 1.35, 1.7][tier - 1]
	K.rod(n, Vector3(0, -1, 3.6), Vector3(reach, -1 - 3.5 * reach, 3.6 + 2.9 * reach), 0.35 * reach, "hull")
	if tier >= 2:
		K.cyl(n, 4.4, -1.0, 0.8, 1.6, 1.6, "hull2")
		K.dome(n, 4.4, -1.0, 1.6, 1.5, "hull")
	if tier >= 3:  # a tall second dome with a lit gallery
		K.cyl(n, -4.4, 0.0, 2.6, 1.7, 5.2, "hull2")
		K.cyl(n, -4.4, 0.0, 4.6, 1.75, 0.3, "window")
		K.dome(n, -4.4, 0.0, 5.2, 1.7, "hull")


static func _mast(n: Node3D, tier: int) -> void:
	var top: float = [9.0, 18.0, 24.0][tier - 1]
	for z in range(0, int(top), 3):
		for k in 3:
			var a := k * TAU / 3.0
			var b := (k + 1) * TAU / 3.0
			var low := 1.2 - z * 0.9 / top
			var high := 1.2 - (z + 3) * 0.9 / top
			var from := Vector3(low * cos(a), low * sin(a), z)
			K.rod(n, from, Vector3(high * cos(a), high * sin(a), z + 3), 0.07, "hull2")
			K.rod(n, from, Vector3(high * cos(b), high * sin(b), z + 3), 0.035, "hull2")
	K.ball(n, 0, 0, top + 0.4, 1.0, "hull", 1.0, 1.0, 0.4)
	K.cyl(n, 0, 0, top - 0.2, 0.6, 0.8, "hull2")
	K.ball(n, 0, 0, top + 1.1, 0.12, "red")
	if tier >= 2:  # ground radar
		_dish(n, 2.8, -1.0, 2.2, 1.2)
	if tier >= 3:  # triangulation arms with cyan tips
		for a: float in [0.0, 2.1, 4.2]:
			var tip := Vector3(3.2 * cos(a), 3.2 * sin(a), 17.0)
			K.rod(n, Vector3(0, 0, 16), tip, 0.08, "hull2")
			K.ball(n, tip.x, tip.y, tip.z, 0.25, "cyan")


static func _hangar(n: Node3D, x: float, y: float, r: float, width: float) -> void:
	var roof := K.cyl(n, x, y, 0.0, r, width, "hull")
	roof.rotation.z = PI * 0.5
	K.box(n, x, y - r - 0.02, 1.4, width * 0.47, 0.5, 2.8, "dark", 0.0, 0.02)
	K.box(n, x, y - r - 0.3, 2.95, width * 0.47, 0.1, 0.12, "amber", 0.0, 0.0)


## A parked rover; `scale` makes the Hauler and Pathfinder bigger.
static func rover(n: Node3D, x: float, y: float, yaw: float, size := 1.0) -> void:
	var r := Node3D.new()
	r.position = K.at(x, y, 0.0)
	r.rotation.y = yaw
	r.scale = Vector3.ONE * size
	n.add_child(r)
	K.box(r, 0, 0, 0.75, 1.4, 2.2, 0.55, "hull")
	K.box(r, 0, -0.1, 1.15, 1.7, 1.9, 0.06, "panel", 0.0, 0.01)
	K.rod(r, Vector3(0, 0.8, 1.0), Vector3(0, 0.8, 1.7), 0.05, "hull2")
	K.box(r, 0, 0.8, 1.8, 0.5, 0.25, 0.22, "hull")
	for dx: float in [-0.85, 0.85]:
		for dy: float in [-0.8, 0.0, 0.8]:
			var wheel := K.cyl(r, dx, dy, 0.35, 0.35, 0.3, "dark")
			wheel.rotation.z = PI * 0.5
	K.box(r, 0, -1.11, 0.8, 0.5, 0.04, 0.12, "red", 0.0, 0.0)


static func _workshop(n: Node3D, tier: int) -> void:
	_hangar(n, 0, 0, 3.6, 9.0)
	var top: float = [8.5, 9.5, 11.0][tier - 1]
	K.rod(n, Vector3(4.5, 3, 0), Vector3(4.5, 3, top), 0.18, "yellow")
	K.rod(n, Vector3(4.5, 3, top), Vector3(-3, 3, top), 0.15, "yellow")
	K.rod(n, Vector3(-3, 3, top), Vector3(-3, 3, top - 2), 0.03, "dark")
	K.box(n, -3, 3, top - 2.2, 0.6, 0.6, 0.4, "hull2")
	rover(n, -4.5, -4.5, 0.3)
	if tier >= 2:  # second bay and the Hauler
		_hangar(n, -7.4, 1.0, 2.6, 5.0)
		rover(n, -8.5, -4.0, -0.2, 1.4)
	if tier >= 3:  # gantry arch and the Pathfinder
		for x: float in [-4.6, 4.6]:
			K.rod(n, Vector3(x, -4.6, 0), Vector3(x, -4.6, 5.6), 0.16, "yellow")
		K.rod(n, Vector3(-4.6, -4.6, 5.6), Vector3(4.6, -4.6, 5.6), 0.16, "yellow")
		K.box(n, 0, -4.6, 5.3, 3.0, 0.15, 0.25, "amber")
		rover(n, 0.5, -6.0, 0.0, 1.2)


static func _refinery(n: Node3D, tier: int) -> void:
	K.box(n, 0, 0, 1.4, 5.0, 3.4, 2.8, "hull2", 0.0, 0.08)
	K.box(n, 3.4, 0, 1.0, 2.2, 2.6, 2.0, "hull")
	K.cyl(n, -1.4, 0.6, 3.8, 0.45, 5.0, "hull")
	K.cyl(n, 0.2, 0.6, 3.3, 0.4, 4.0, "hull")
	K.rod(n, Vector3(3.4, 0, 2.0), Vector3(6.2, 2, 4.2), 0.35, "hull2")
	K.ball(n, 6.4, 2.1, 4.3, 0.6 + 0.15 * tier, "crystal", 1.0, 1.0, 0.7)
	if tier >= 2:  # third stack and a silo
		K.cyl(n, -2.4, 0.0, 4.6, 0.4, 6.6, "hull")
		_tank(n, -4.2, 0.4, 4.4, 1.3)
	if tier >= 3:  # second conveyor and a glowing hopper
		K.rod(n, Vector3(1.0, 0.6, 2.8), Vector3(2.4, 2.4, 6.4), 0.3, "hull2")
		K.cyl(n, 2.4, 2.4, 6.9, 0.5, 1.0, "crystal", 1.1)


static func _greenhouse(n: Node3D) -> void:
	K.cyl(n, 0, 0, 0.25, 3.8, 0.5, "hull2")
	K.dome(n, 0, 0, 0.5, 3.5, "glass", 0.8)
	for p: Vector2 in [Vector2(-1, -0.5), Vector2(1, 0.5), Vector2(0.2, -1.5), Vector2(-1.2, 1), Vector2(1.6, -1)]:
		K.ball(n, p.x, p.y, 0.9, 0.55, "plants", 1.0, 1.0, 0.6)


static func _turret(n: Node3D, x: float, y: float, z: float) -> void:
	K.cyl(n, x, y, z + 0.35, 0.75, 0.7, "hull2")
	K.dome(n, x, y, z + 0.7, 0.65, "hull")
	K.rod(n, Vector3(x, y, z + 0.95), Vector3(x + 0.4, y - 1.6, z + 1.2), 0.12, "dark")
	K.ball(n, x, y, z + 1.4, 0.1, "red")


static func _armoury(n: Node3D, tier: int) -> void:
	K.box(n, 0, 0, 0.2, 9.0, 7.0, 0.4, "concrete")
	K.box(n, 0, 0, 1.9, 7.6, 5.4, 3.0, "hull2", 0.0, 0.35)
	K.box(n, -1.4, -2.75, 1.5, 2.6, 0.15, 2.2, "dark", 0.0, 0.02)
	K.box(n, -1.4, -2.85, 2.75, 2.8, 0.1, 0.14, "red", 0.0, 0.0)
	K.box(n, 2.2, -2.75, 1.9, 1.8, 0.1, 0.35, "window", 0.0, 0.02)
	K.cyl(n, 2.0, 0.0, 3.8, 1.2, 0.8, "hull")
	K.rod(n, Vector3(2.0, 0, 4.0), Vector3(4.0, -3.2, 4.7), 0.24, "dark")  # rover cannon on test
	if tier >= 2:
		_turret(n, -2.8, -1.6, 3.4)
		_turret(n, -2.8, 1.8, 3.4)
	if tier >= 3:  # the Tachyon lance
		K.cyl(n, -0.4, 1.0, 5.4, 0.8, 4.0, "hull", 0.35)
		for z: float in [4.6, 5.8, 7.0]:
			K.cyl(n, -0.4, 1.0, z, 1.0, 0.15, "cyan")
		K.rod(n, Vector3(-0.4, 1, 7.4), Vector3(-0.4, 1, 10.4), 0.14, "hull2")
		K.ball(n, -0.4, 1.0, 10.6, 0.45, "cyan")


## Turrets round the perimeter, two more per tier, and a control post on the plot.
static func _defence(n: Node3D, tier: int, at: Vector2) -> void:
	K.cyl(n, 0, 0, 0.03, 3.0, 0.06, "concrete")
	_turret(n, 0, 0, 0.0)
	var posts := [Vector2(-33, -17), Vector2(-13, -16), Vector2(19, -11), Vector2(35, 7), Vector2(-23, 21), Vector2(15, 23)]
	for i in tier * 2:
		_turret(n, posts[i].x - at.x, posts[i].y - at.y, 0.0)  # fixed round the base
