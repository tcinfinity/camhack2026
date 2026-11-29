extends Node3D
## A glowing lava bomb thrown by the volcano (about 1.6 m across): a knobbly rock
## split by white-hot cracks in a halo of glow, drawing a bright streak behind
## it along its flight. It works out its own velocity, whoever moves it; when it
## is not moving the streak trails up behind it, as if falling. By graphics
## quality (LavaFX): sparks shed behind it and a light on the ground and the
## rover beneath it (Medium up), a short smoke trail (Ultra). Fog-free: Earth
## tracks it through the haze (RunSky).

const LAVA := Color("ff8a3d")
const RADIUS := 0.8
const STREAK_WIDTH := 1.5
const STREAK_S := 0.6             # the streak is this much of its flight long ...
const STREAK_MIN_M := 5.0
const STREAK_MAX_M := 18.0
const STILL_DIR := Vector3(-0.45, -1.0, 0.25)   # ... trailing this way when still
const STILL_SPEED := 18.0
const SPARK_RAMP := preload("res://art/volcanic/bomb_spark_ramp.tres")
const SMOKE_RAMP := preload("res://art/volcanic/bomb_smoke_ramp.tres")

var _streak: MeshInstance3D
var _sparks: CPUParticles3D
var _smoke: CPUParticles3D
var _light: LavaLight
var _last := Vector3.INF
var _vel := Vector3.ZERO


func _ready() -> void:
	var rock := MeshInstance3D.new()
	rock.name = "Rock"
	rock.mesh = LavaRock.mesh_for(RADIUS, 7)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://art/volcanic/lava_bomb.gdshader")
	mat.set_shader_parameter("scale", 1.45 / RADIUS)
	mat.set_shader_parameter("crack_width", 0.25)
	rock.material_override = LavaFX.track(mat)
	add_child(rock)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * RADIUS * 6.0
	quad.material = LavaFX.halo_material(Color(1.0, 0.5, 0.16, 0.85), 1.2)
	_part(quad, "Halo")
	var strip := QuadMesh.new()
	strip.size = Vector2.ONE
	strip.center_offset = Vector3(0.0, -0.5, 0.0)   # head at the origin, tail along -Y
	var streak_mat := ShaderMaterial.new()
	streak_mat.shader = preload("res://art/volcanic/lava_streak.gdshader")
	strip.material = LavaFX.track(streak_mat)
	_streak = _part(strip, "Streak")
	_streak.top_level = true
	_sparks = LavaSpray.drops(40, 0.7, 0.4, 2.2, 180.0, 0.06)
	_sparks.name = "Sparks"
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = RADIUS * 0.9
	((_sparks.mesh as SphereMesh).material as StandardMaterial3D).disable_fog = true
	_sparks.color_ramp = SPARK_RAMP   # they burn out orange, never black against the sky
	add_child(_sparks)
	_smoke = LavaSpray.smoke(1.4)
	_smoke.name = "Smoke"
	_smoke.lifetime = 0.8
	_smoke.color_ramp = SMOKE_RAMP
	((_smoke.mesh as QuadMesh).material as StandardMaterial3D).disable_fog = true
	add_child(_smoke)
	_light = LavaLight.new(LavaFX.LIGHT, 4.0, 12.0, GraphicsSettings.MEDIUM)
	add_child(_light)
	GameState.camera_tier_changed.connect(_on_look)
	_on_look(GameState.camera_tier)
	_process(0.0)


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_on_look):
		GameState.camera_tier_changed.disconnect(_on_look)


func _on_look(_tier: int) -> void:
	var sparks := LavaFX.at_least(GraphicsSettings.MEDIUM)
	_sparks.visible = sparks
	_sparks.emitting = sparks
	var smoke := LavaFX.at_least(GraphicsSettings.ULTRA)
	_smoke.visible = smoke
	_smoke.emitting = smoke


## Lays the streak back along the way it is going, turned to the camera.
func _process(delta: float) -> void:
	var at := global_position
	if _last != Vector3.INF and delta > 0.0:
		_vel = _vel.lerp((at - _last) / delta, clampf(delta * 12.0, 0.0, 1.0))
	_last = at
	var speed := _vel.length()
	var dir := _vel / speed if speed >= 1.0 else STILL_DIR.normalized()
	if speed < 1.0:
		speed = STILL_SPEED
	var grow := global_transform.basis.x.length()
	var length := clampf(speed * STREAK_S, STREAK_MIN_M, STREAK_MAX_M) * grow
	var to_camera := Vector3.BACK
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		to_camera = camera.global_position - at
	var side := dir.cross(to_camera)
	if side.length_squared() < 0.0001:
		side = dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT)
	side = side.normalized()
	var facing := side.cross(dir).normalized()
	_streak.global_transform = Transform3D(Basis(side * STREAK_WIDTH * grow, dir * length, facing), at)


func _part(mesh: Mesh, part_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi
