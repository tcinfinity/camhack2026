class_name ArtKit
extends RefCounted
## Building blocks for models that look right at camera Mk IV (CB-001 §2, CONTRACTS
## §9): clean rounded shapes, smooth shading and real materials (roughness,
## metal, emission, rim light). Lower tiers only degrade the image.
##
## Meshes are cached by their parameters, so many instances share one mesh.

## CB-001 §2 palette.
const ROVER := Color("c7ccd6")
const LUMENITE := Color("66e0eb")
const IMPACT := Color("ff6a5c")
const BOULDER := Color("3b2b27")
## Glowing Lumenite as actually rendered: deeper than LUMENITE at modest emission,
## because brighter emission washes to white under the Mk IV ACES grade.
const CRYSTAL := Color("2fc4d6")
const CRYSTAL_GLOW := 1.1

static var _meshes := {}


## A box with rounded edges and corners of `radius`, smooth normals.
static func rounded_box(size: Vector3, radius: float, subdivide := 6) -> Mesh:
	var key := "rbox|%s|%.3f|%d" % [size, radius, subdivide]
	if _meshes.has(key):
		return _meshes[key]
	var box := BoxMesh.new()
	box.size = size
	box.subdivide_width = subdivide
	box.subdivide_height = subdivide
	box.subdivide_depth = subdivide
	var arrays := box.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var half := size * 0.5
	var r := minf(radius, minf(half.x, minf(half.y, half.z)))
	var inner := half - Vector3.ONE * r
	for i in verts.size():
		var v := verts[i]
		var core := v.clamp(-inner, inner)
		var dir := v - core
		if dir.length_squared() < 0.000001:
			continue
		dir = dir.normalized()
		verts[i] = core + dir * r
		normals[i] = dir
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = mesh
	return mesh


## A smooth sphere (enough segments to read round at native resolution).
static func sphere(radius: float, height: float, segments := 24) -> Mesh:
	var key := "sphere|%.3f|%.3f|%d" % [radius, height, segments]
	if not _meshes.has(key):
		var s := SphereMesh.new()
		s.radius = radius
		s.height = height
		s.radial_segments = segments
		s.rings = segments / 2
		_meshes[key] = s
	return _meshes[key]


static func cylinder(radius: float, height: float, segments := 20) -> Mesh:
	var key := "cyl|%.3f|%.3f|%d" % [radius, height, segments]
	if not _meshes.has(key):
		var c := CylinderMesh.new()
		c.top_radius = radius
		c.bottom_radius = radius
		c.height = height
		c.radial_segments = segments
		c.rings = 1
		_meshes[key] = c
	return _meshes[key]


## A cone or tapered cylinder (drill bits, nozzles): `bottom` radius to `top`.
static func cone(bottom: float, top: float, height: float, segments := 16) -> Mesh:
	var key := "cone|%.3f|%.3f|%.3f|%d" % [bottom, top, height, segments]
	if not _meshes.has(key):
		var c := CylinderMesh.new()
		c.top_radius = top
		c.bottom_radius = bottom
		c.height = height
		c.radial_segments = segments
		c.rings = 1
		_meshes[key] = c
	return _meshes[key]


## A physically based material. `rim` (0..1) adds a light-coloured edge glow,
## which keeps back-lit shapes readable with the low sun in front of the camera.
static func material(color: Color, roughness := 0.8, metallic := 0.0, emission := 0.0,
		rim := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if rim > 0.0:
		m.rim_enabled = true
		m.rim = rim
		m.rim_tint = 0.25   # mostly the light's (warm sun) colour
	return m


## A MeshInstance3D of `mesh` with `material`, smooth-shaded as authored.
static func part(mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	return mi
