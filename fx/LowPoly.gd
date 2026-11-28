class_name LowPoly
extends RefCounted
## Helpers for the flat-shaded low-poly look. Owner: A.


## Returns a copy of `mesh` with per-face normals (deindexed), so curved
## primitives such as CylinderMesh and SphereMesh shade as flat facets.
static func flat(mesh: Mesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(mesh, 0)
	st.deindex()
	st.generate_normals()
	return st.commit()


## Matte material in one colour. `emission_energy` > 0 makes it glow.
static func material(color: Color, emission_energy := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission_energy
	return mat


## A MeshInstance3D of `mesh`, flat-shaded, in one colour.
static func part(mesh: Mesh, color: Color, pos := Vector3.ZERO, emission_energy := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = flat(mesh)
	mi.material_override = material(color, emission_energy)
	mi.position = pos
	return mi
