class_name LavaRock
extends Node3D
## A knobbly rock with glowing cracks, shedding sparks: lava bombs and the final
## fight's boulders. Spin the node to roll it. A soft glow haloes it, and from
## `light_from` quality up (LavaFX; -1 never) it lights what is round it.

const SHADER := preload("res://art/volcanic/lava_rock.gdshader")

var sparks: CPUParticles3D
var light: LavaLight          # null without one
var halo: MeshInstance3D


func _init(radius := 0.8, seed_value := 1, light_from := -1) -> void:
	var stone := MeshInstance3D.new()
	stone.mesh = mesh_for(radius, seed_value)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("scale", 1.45 / radius)
	stone.material_override = LavaFX.track(mat)
	add_child(stone)
	sparks = LavaSpray.drops(34, 0.6, 1.2, 4.0, 180.0, radius * 0.035)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = radius * 0.9
	add_child(sparks)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 4.2
	quad.material = LavaFX.halo_material(Color(1.0, 0.45, 0.12, 0.55), 1.0, 120.0)
	halo = MeshInstance3D.new()
	halo.mesh = quad
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	if light_from >= 0:
		light = LavaLight.new(LavaFX.LIGHT, 3.0, radius * 9.0, light_from)
		add_child(light)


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
