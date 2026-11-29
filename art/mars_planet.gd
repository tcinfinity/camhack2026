class_name MarsPlanet
extends Node3D
## Mars as seen at the end of the asteroid field. A unit sphere scaled to its
## radius; `approach(0..1)` grows it from a distant disc to its arrival size.
## For a match cut: centre END_POS, radius END_RADIUS (launch-world metres,
## about 22 degrees across from the chase camera), Sun upper left.

const END_POS := Vector3(62.0, 40.0, -290.0)
const START_RADIUS := 4.0
const END_RADIUS := 58.0
const SPIN_Y := 2.1   # the face turned to us
const SURFACE := preload("res://art/mars_planet.gdshader")
const HALO := preload("res://art/mars_halo.gdshader")


func _init() -> void:
	add_child(_shell(1.0, SURFACE))
	add_child(_shell(1.07, HALO))
	rotation = Vector3(0.35, SPIN_Y, 0.18)
	position = END_POS
	approach(0.0)


func approach(p: float) -> void:
	# slow at first, then it fills the view
	var k := pow(clampf(p, 0.0, 1.0), 1.6)
	scale = Vector3.ONE * lerpf(START_RADIUS, END_RADIUS, k)


func _shell(radius: float, shader: Shader) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 96
	sphere.rings = 48
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
