class_name LavaRock
extends Node3D
## A knobbly rock with glowing cracks, shedding sparks: lava bombs and the final
## fight's boulders. Spin the node to roll it.

const SHADER := preload("res://art/volcanic/lava_rock.gdshader")

var sparks: CPUParticles3D


func _init(radius := 0.8, seed_value := 1) -> void:
	var stone := MeshInstance3D.new()
	stone.mesh = mesh_for(radius, seed_value)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("scale", 1.45 / radius)
	stone.material_override = mat
	add_child(stone)
	sparks = LavaSpray.drops(18, 0.55, 0.6, 2.6, 180.0, radius * 0.08)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = radius * 0.9
	add_child(sparks)


## A sphere knocked out of shape, flat-faced.
static func mesh_for(radius: float, seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.1 / radius
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 18
	ball.rings = 10
	var arrays := ball.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in indices:
		var v := verts[i]
		st.add_vertex(v * (1.0 + noise.get_noise_3dv(v) * 0.55))
	st.generate_normals()
	return st.commit()
