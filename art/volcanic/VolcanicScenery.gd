class_name VolcanicScenery
extends Node3D
## The volcanic world beside a road along -Z (CB-005): lava rivers, erupting
## cones, ember rain and heat haze. Add stretches with add_range() as the road
## grows, prune() what is behind, and call update() with the camera each frame.
## Everything is pure scenery, off the road, and the same for the same metres.
##
## The ground itself is the caller's mesh with VolcanicLook.ground_material();
## the sky and light are VolcanicLook.dress(env). `height` is the ground,
## func(x, distance) -> float.
##
## Graphics quality (LavaFX): embers on every level (GraphicsQuality scales
## their count); heat shimmer from High up; lights by the rivers near the camera
## from Medium up (more on High and Ultra); Ultra adds big sparks rising off the
## rivers and grey ash drifting down. Far beyond the road, VolcanicHorizon's
## ranges and erupting volcanoes close the view.

## Nothing here comes closer than this to the road centre line.
const ROAD_CLEAR_M := 7.5
const RIVER_ROW_M := 1.5
const RIVER_LIFT := 0.2
## River lights per side, per quality, every RIVER_LIGHT_M along the rivers
## from just behind the camera.
const RIVER_LIGHTS: Array[int] = [0, 2, 3, 5]
const RIVER_LIGHT_M := 16.0

var preset_name: String
var _preset: Dictionary
var _height: Callable
var _embers: CPUParticles3D
var _haze: MeshInstance3D
var _sparks: CPUParticles3D   # Ultra
var _ash: CPUParticles3D      # Ultra
var _lights: Node3D           # LavaLights by the rivers, placed by update()
var _far: VolcanicHorizon
var _cones: Array = []   # {d, node}


func _init(name_: String = "cinder", height: Callable = func(_x: float, _d: float) -> float:
		return 0.0) -> void:
	preset_name = name_
	_preset = VolcanicLook.preset(name_)
	_height = height
	_embers = _make_embers()
	add_child(_embers)
	_haze = _make_haze()
	add_child(_haze)
	_sparks = _make_sparks()
	add_child(_sparks)
	_ash = _make_ash()
	add_child(_ash)
	_lights = Node3D.new()
	_lights.name = "RiverLights"
	add_child(_lights)
	_far = VolcanicHorizon.new(name_)
	add_child(_far)
	apply_quality()


func _enter_tree() -> void:
	if not GameState.camera_tier_changed.is_connected(_on_look):
		GameState.camera_tier_changed.connect(_on_look)
	apply_quality()


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_on_look):
		GameState.camera_tier_changed.disconnect(_on_look)


## Children that are not road stretches (embers, haze, sparks, ash, the river
## lights and the far horizon).
func fixed_children() -> int:
	return 6


## Shows what the graphics quality draws (see the class notes); safe to repeat.
func apply_quality() -> void:
	var ultra := LavaFX.at_least(GraphicsSettings.ULTRA)
	_haze.visible = LavaFX.at_least(GraphicsSettings.HIGH)
	_sparks.visible = ultra
	_ash.visible = ultra
	if is_inside_tree():   # world-space particles need a place to start from
		_sparks.emitting = ultra
		_ash.emitting = ultra
	var want := RIVER_LIGHTS[LavaFX.quality()] * 2
	while _lights.get_child_count() < want:
		_lights.add_child(LavaLight.new(LavaFX.LIGHT, 4.5, 13.0, GraphicsSettings.MEDIUM))
	while _lights.get_child_count() > want:
		var last := _lights.get_child(_lights.get_child_count() - 1)
		_lights.remove_child(last)
		last.free()


func _on_look(_tier: int) -> void:
	apply_quality()


## Signed x of the river on `side` (-1 left, 1 right) at `d` metres.
static func river_x(name_: String, side: int, d: float) -> float:
	var base := float(VolcanicLook.preset(name_)["river_x_m"])
	var phase := 0.0 if side < 0 else 2.4
	return side * (base + 1.5 * sin(d * 0.043 + phase) + 0.8 * sin(d * 0.11 + phase * 2.0))


## The cones whose centre lies in [from, to): [{d, x, radius, height, seed}].
static func cones(name_: String, from: float, to: float) -> Array:
	var every := float(VolcanicLook.preset(name_)["cone_every_m"])
	var out := []
	var rng := RandomNumberGenerator.new()
	for i in range(floori(from / every), floori(to / every) + 1):
		rng.seed = 7919 * i + 13
		var d := (i + rng.randf_range(0.15, 0.85)) * every
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var x := side * rng.randf_range(29.0, 40.0)
		var radius := rng.randf_range(13.0, 17.0)
		if d >= from and d < to:
			out.append({"d": d, "x": x, "radius": radius,
				"height": radius * rng.randf_range(1.0, 1.45), "seed": i * 31 + 5})
	return out


## Where a cone's lobbed bombs come down, in the cone's space: round its foot,
## never as near the road as ROAD_CLEAR_M.
static func landings(c: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(c["seed"]) + 101
	var away := signf(float(c["x"]))
	for i in 3:
		var a := rng.randf_range(-PI, PI)
		var r := float(c["radius"]) * rng.randf_range(1.15, 1.5)
		var at := Vector3(cos(a) * r, 1.6, sin(a) * r)
		# one that would come down by the road is thrown to the far side instead
		if (float(c["x"]) + at.x) * away < ROAD_CLEAR_M + 3.0:
			at.x = -at.x
		out.append(at)
	return out


func add_range(from: float, to: float) -> void:
	var stretch := Node3D.new()
	stretch.set_meta("to", to)
	var width := float(_preset["river_width_m"])
	var mat := VolcanicLook.lava_material(preset_name, width)
	for side: int in [-1, 1]:
		var river := MeshInstance3D.new()
		river.mesh = _river(side, from, to, width)
		river.material_override = mat
		river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stretch.add_child(river)
	for c: Dictionary in cones(preset_name, from, to):
		var cone := VolcanicCone.new(c["radius"], c["height"], preset_name, c["seed"])
		cone.position = Vector3(c["x"], _height.call(c["x"], c["d"]) - 1.5, -float(c["d"]))
		stretch.add_child(cone)
		var lobbed := CraterBombs.new(cone.crater(), landings(c), preset_name, c["seed"])
		cone.add_child(lobbed)
		_cones.append({"d": c["d"], "node": cone})
	add_child(stretch)


## Frees stretches that end before `before` metres.
func prune(before: float) -> void:
	for child in get_children():
		if child.get_meta("to", INF) < before:
			_cones = _cones.filter(func(c: Dictionary) -> bool:
				return c["node"].get_parent() != child)
			child.queue_free()


## The crater (world space, scenery at the origin) of the first cone well ahead
## of `distance`: where an eruption throws from. Past the last cone, a point
## where one would be.
func crater_ahead(distance: float, at_least := 25.0) -> Vector3:
	var best := {}
	for c: Dictionary in _cones:
		if c["d"] >= distance + at_least and (best.is_empty() or c["d"] < best["d"]):
			best = c
	if best.is_empty():
		return Vector3(-36.0, _height.call(-36.0, distance + 80.0) + 20.0, -(distance + 80.0))
	var cone: VolcanicCone = best["node"]
	return cone.position + cone.crater()


## Embers, haze, sparks, ash and the horizon travel with the camera; the river
## lights keep to fixed spots along the rivers near it.
func update(camera: Camera3D) -> void:
	var forward := -camera.global_transform.basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	var at := camera.global_position
	_embers.position = at + forward * 22.0 + Vector3(0.0, 4.0, 0.0)
	_haze.position = at + forward * 55.0 + Vector3(0.0, -2.5, 0.0)
	_haze.rotation.y = atan2(-forward.x, -forward.z)
	_sparks.position = at + forward * 26.0 + Vector3(0.0, -3.0, 0.0)
	_ash.position = at + forward * 18.0 + Vector3(0.0, 6.0, 0.0)
	var d := -at.z
	_far.follow(at, _height.call(0.0, d))
	var first := floorf(d / RIVER_LIGHT_M) - 1.0
	for i in _lights.get_child_count():
		var side := -1 if i % 2 == 0 else 1
		var ld := (first + float(i >> 1)) * RIVER_LIGHT_M + (RIVER_LIGHT_M * 0.5 if side > 0 else 0.0)
		var x := river_x(preset_name, side, ld)
		(_lights.get_child(i) as Node3D).position = Vector3(x, _height.call(x, ld) + 1.6, -ld)


func _river(side: int, from: float, to: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 4
	var rows := maxi(ceili((to - from) / RIVER_ROW_M), 1)
	for r in rows:
		var d0 := from + (to - from) * r / rows
		var d1 := from + (to - from) * (r + 1) / rows
		for c in columns:
			var u0 := float(c) / columns
			var u1 := float(c + 1) / columns
			for v: Vector2 in [Vector2(u0, d0), Vector2(u0, d1), Vector2(u1, d1),
					Vector2(u0, d0), Vector2(u1, d1), Vector2(u1, d0)]:
				var x := river_x(preset_name, side, v.y) + (v.x - 0.5) * width
				st.set_uv(v)
				st.add_vertex(Vector3(x, _height.call(x, v.y) + RIVER_LIFT, -v.y))
	return st.commit()


func _make_embers() -> CPUParticles3D:
	var embers := CPUParticles3D.new()
	embers.amount = int(_preset["ember_amount"])
	embers.lifetime = 5.0
	embers.preprocess = 5.0
	embers.local_coords = false
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(20.0, 5.0, 24.0)
	embers.direction = Vector3(0.5, -1.0, 0.2)
	embers.spread = 35.0
	embers.gravity = Vector3(0.0, -0.15, 0.0)
	embers.initial_velocity_min = 0.4
	embers.initial_velocity_max = 1.8
	embers.scale_amount_min = 0.4
	embers.scale_amount_max = 1.3
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.075)
	quad.material = VolcanicCone.glow_material(Color.WHITE, 1.1)
	embers.mesh = quad
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	ramp.colors = PackedColorArray([Color("ffd27a"), VolcanicLook.colour(_preset["lava"]["warm"]),
		Color(0.7, 0.12, 0.04, 0.0)])
	embers.color_ramp = ramp
	(quad.material as StandardMaterial3D).vertex_color_use_as_albedo = true
	return embers


## Ultra: big bright sparks rising off the lava and drifting on the wind.
func _make_sparks() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "BigSparks"
	p.amount = 70
	p.lifetime = 3.5
	p.preprocess = 3.5
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(30.0, 0.5, 30.0)
	p.direction = Vector3(0.3, 1.0, 0.0)
	p.spread = 25.0
	p.gravity = Vector3(0.6, 0.4, 0.0)
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.6, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.7, 0.3, 0.0), Color("ffc060"), Color("ff5a12"),
		Color(0.6, 0.1, 0.03, 0.0)])
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	var mat := VolcanicCone.glow_material(Color.WHITE, 0.55)
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	p.mesh = quad
	return p


## Ultra: grey ash flakes drifting down through the air.
func _make_ash() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "AshFall"
	p.amount = 160
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(24.0, 4.0, 22.0)
	p.direction = Vector3(0.6, -1.0, 0.2)
	p.spread = 30.0
	p.gravity = Vector3(0.0, -0.25, 0.0)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.4
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.85, 1.0])
	ramp.colors = PackedColorArray([Color(0.5, 0.42, 0.4, 0.0), Color(0.5, 0.42, 0.4, 0.55),
		Color(0.4, 0.33, 0.32, 0.55), Color(0.4, 0.33, 0.32, 0.0)])
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.07)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = LavaFX.soft_texture()
	mat.render_priority = VolcanicCone.UNDER_VEIL
	quad.material = mat
	p.mesh = quad
	return p


func _make_haze() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(120.0, 9.0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://art/volcanic/heat_haze.gdshader")
	mat.set_shader_parameter("strength", float(_preset["haze"]))
	mat.render_priority = -100   # before smoke and markers, so they draw over it
	var haze := MeshInstance3D.new()
	haze.mesh = quad
	haze.material_override = mat
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return haze
