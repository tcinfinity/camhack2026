extends Node3D
## A glowing lava crack across one lane (about 2.6 m wide, 2 m deep along the
## road) with a few glowing shards sticking up so it reads from far away. The
## lava flows in it (white-hot down the middle on the lit tiers), its rocky lip
## glows red, and the road round it is lit by a soft glow. By graphics quality
## (LavaFX): embers lifting off it (Medium up), a light and heat shimmer above
## it (High up).

const LAVA := Color("ff8a3d")
const RIM := Color("2a120b")
const WIDTH := 2.6
const ZIGS := 6

var _embers: CPUParticles3D
var _shimmer: MeshInstance3D
var _light: LavaLight


func _ready() -> void:
	# lifted clear of the road's bumps and ruts (about ±8 cm)
	var glow := LavaFX.ground_glow(Vector2(WIDTH + 2.4, 3.6), Color(1.0, 0.38, 0.1, 0.6), 1.0)
	glow.position.y = 0.07
	add_child(glow)
	var rim := ShaderMaterial.new()
	rim.shader = preload("res://art/volcanic/crack_rim.gdshader")
	rim.set_shader_parameter("rock", RIM)
	add_child(_strip(LavaFX.track(rim), 2.0, 0.09))
	var lava := VolcanicLook.lava_material("cinder", 1.0, 0.45)
	lava.set_shader_parameter("crust_amount", -1.5)   # mostly open: it must read from afar
	add_child(_strip(lava, 1.0, 0.1))
	var shard := PrismMesh.new()
	shard.size = Vector3(0.3, 0.55, 0.3)
	var hot := LavaFX.glow_material(LAVA, 0.6)
	for i in 3:
		var piece := ArtKit.part(shard, hot, Vector3(-0.8 + 0.8 * i, 0.25, 0.15 * (i - 1)))
		piece.rotation.z = 0.3 * (i - 1)
		add_child(piece)
	_embers = LavaSpray.drops(14, 1.2, 0.4, 1.6, 25.0, 0.035)
	_embers.name = "Embers"
	_embers.gravity = Vector3(0.0, 0.6, 0.0)
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_embers.emission_box_extents = Vector3(WIDTH * 0.45, 0.05, 0.4)
	_embers.position.y = 0.15
	add_child(_embers)
	var quad := QuadMesh.new()
	quad.size = Vector2(WIDTH + 0.4, 1.4)
	var haze := ShaderMaterial.new()
	haze.shader = preload("res://art/volcanic/heat_haze.gdshader")
	haze.set_shader_parameter("strength", 0.0022)
	haze.render_priority = -100
	_shimmer = MeshInstance3D.new()
	_shimmer.mesh = quad
	_shimmer.material_override = haze
	_shimmer.position = Vector3(0.0, 0.8, 0.0)
	_shimmer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shimmer)
	_light = LavaLight.new(LavaFX.LIGHT, 2.6, 6.5, GraphicsSettings.HIGH)
	_light.position.y = 0.9
	add_child(_light)
	GameState.camera_tier_changed.connect(_on_look)
	_on_look(GameState.camera_tier)


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_on_look):
		GameState.camera_tier_changed.disconnect(_on_look)


func _on_look(_tier: int) -> void:
	var embers := LavaFX.at_least(GraphicsSettings.MEDIUM)
	_embers.visible = embers
	_embers.emitting = embers
	_shimmer.visible = LavaFX.at_least(GraphicsSettings.HIGH)


## Zig-zag band across the lane, `depth` metres deep along the road. UV.x runs
## 0..1 across the band, UV.y metres along it (the lava shader's layout).
func _strip(mat: Material, depth: float, lift: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in ZIGS:
		var x0 := -WIDTH * 0.5 + WIDTH * i / ZIGS
		var x1 := x0 + WIDTH / ZIGS
		var z0 := 0.35 if i % 2 == 0 else -0.35
		var z1 := -z0
		var a := [Vector3(x0, lift, z0 - depth * 0.5), Vector2(0.0, x0 + WIDTH * 0.5)]
		var b := [Vector3(x1, lift, z1 - depth * 0.5), Vector2(0.0, x1 + WIDTH * 0.5)]
		var c := [Vector3(x1, lift, z1 + depth * 0.5), Vector2(1.0, x1 + WIDTH * 0.5)]
		var d := [Vector3(x0, lift, z0 + depth * 0.5), Vector2(1.0, x0 + WIDTH * 0.5)]
		for v: Array in [a, b, c, a, c, d]:
			st.set_uv(v[1])
			st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
