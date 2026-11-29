class_name BaseKit
extends RefCounted
## Shapes and materials for the base diorama (CB-003 §1.1), ported from
## tools/blender/base_scene.py. Positions and sizes are written in Blender's
## axes (x right, y away from the camera, z up) so the two stay in step; at()
## converts. Owner: WS-1.

const HULL_SHADER := preload("res://art/base/dust_hull.gdshader")
## name -> [colour, roughness, metallic, dust, seams per metre]
const HULLS := {
	"hull": ["c7ccd6", 0.4, 0.15, 0.55, 0.62],
	"hull2": ["9ea4af", 0.5, 0.3, 0.55, 0.9],
	"panel": ["24457f", 0.18, 0.5, 0.25, 0.9],
	"yellow": ["d8a93a", 0.45, 0.2, 0.35, 0.0],
	"concrete": ["8c6a5a", 0.9, 0.0, 0.8, 0.3],
	"scaffold": ["bfb39a", 0.5, 0.5, 0.3, 0.0],
	"rock": ["4a2416", 0.95, 0.0, 0.45, 0.0],
	"dark": ["2b2a30", 0.6, 0.0, 0.25, 0.0],
}
## name -> [colour, emission energy]
const LIGHTS := {
	"window": ["ffc46b", 2.4],
	"amber": ["ffc46b", 3.5],
	"red": ["ff3b30", 4.0],
	"cyan": ["6fe3e8", 2.6],
	"holo": ["6fe3e8", 1.3],
	"crystal": ["49cfdd", 1.4],
	"plants": ["8cf5b5", 1.5],
}

static var _materials := {}


## Blender axes -> Godot.
static func at(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, z, -y)


static func mat(name: String) -> Material:
	if _materials.has(name):
		return _materials[name]
	var m: Material
	if HULLS.has(name):
		var h: Array = HULLS[name]
		var s := ShaderMaterial.new()
		s.shader = HULL_SHADER
		s.set_shader_parameter("albedo", Color(h[0]))
		s.set_shader_parameter("roughness", h[1])
		s.set_shader_parameter("metallic", h[2])
		s.set_shader_parameter("dust_amount", h[3])
		s.set_shader_parameter("seam_scale", h[4])
		m = s
	elif name == "glass":
		var g := ArtKit.material(Color(0.62, 0.95, 0.76, 0.34), 0.08, 0.2, 0.25)
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m = g
	else:
		var l: Array = LIGHTS[name]
		m = ArtKit.material(Color(l[0]), 0.3, 0.0, l[1])
	_materials[name] = m
	return m


static func add(to: Node3D, mesh: Mesh, material: String, pos: Vector3) -> MeshInstance3D:
	var mi := ArtKit.part(mesh, mat(material), pos)
	to.add_child(mi)
	return mi


## A box of size (sx, sy, sz) centred on (x, y, z), turned `yaw` about the up axis.
static func box(to: Node3D, x: float, y: float, z: float, sx: float, sy: float, sz: float,
		material: String, yaw := 0.0, bevel := 0.06) -> MeshInstance3D:
	var mi := add(to, ArtKit.rounded_box(Vector3(sx, sz, sy), bevel, 2), material, at(x, y, z))
	mi.rotation.y = yaw
	return mi


## An upright cylinder (or cone, with `top` radius) centred on (x, y, z).
static func cyl(to: Node3D, x: float, y: float, z: float, r: float, height: float,
		material: String, top := -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0.0 else top
	c.height = height
	c.radial_segments = 32
	c.rings = 1
	return add(to, c, material, at(x, y, z))


## A sphere of radius r scaled by (sx, sy, sz).
static func ball(to: Node3D, x: float, y: float, z: float, r: float, material: String,
		sx := 1.0, sy := 1.0, sz := 1.0) -> MeshInstance3D:
	var mi := add(to, ArtKit.sphere(r, r * 2.0, 32), material, at(x, y, z))
	mi.scale = Vector3(sx, sz, sy)
	return mi


## The top half of a sphere, flattened by `squash`, sitting on height z.
static func dome(to: Node3D, x: float, y: float, z: float, r: float, material: String,
		squash := 1.0) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r
	s.is_hemisphere = true
	s.radial_segments = 40
	s.rings = 14
	var mi := add(to, s, material, at(x, y, z))
	mi.scale.y = squash
	return mi


## A round bar from a to b (Blender axes).
static func rod(to: Node3D, a: Vector3, b: Vector3, r: float, material: String) -> MeshInstance3D:
	var from := at(a.x, a.y, a.z)
	var d := at(b.x, b.y, b.z) - from
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = d.length()
	c.radial_segments = 8
	c.rings = 1
	var mi := add(to, c, material, from + d * 0.5)
	mi.quaternion = Quaternion(Vector3.UP, d.normalized())
	return mi
