class_name RunDust
extends Node3D
## Dust kicked up behind the rover on screen: two soft plumes off the rear
## wheels, thicker the faster the displayed rover goes and none in the air. It
## follows the DISPLAYED rover (Run calls follow() every frame); the particles
## stay in the world, so they trail behind as it drives on. Visual only.

const COLOR := Color(0.86, 0.64, 0.5, 0.26)
const BEHIND_M := 1.4        # emitters sit this far behind the rover's centre
const FULL_SPEED := 16.0     # m/s at which the plumes are thickest
const PER_WHEEL := 56

var _plumes: Array[CPUParticles3D] = []


func _init() -> void:
	name = "WheelDust"
	for side: float in [-1.0, 1.0]:
		var p := _make_plume()
		p.position = Vector3(side * Tuning.RUN_WHEEL_X, 0.25, BEHIND_M)
		add_child(p)
		_plumes.append(p)


## Moves the emitters to the displayed rover at `pos` (on the road surface)
## going `speed` m/s; `airborne` stops the dust while it jumps.
func follow(pos: Vector3, speed: float, airborne: bool) -> void:
	position = pos
	var k := clampf(speed / FULL_SPEED, 0.0, 1.0)
	for p in _plumes:
		p.emitting = not airborne and speed > 0.5
		p.speed_scale = lerpf(0.6, 1.0, k)
		p.scale_amount_min = lerpf(0.4, 0.9, k)
		p.scale_amount_max = lerpf(0.9, 1.8, k)


func _make_plume() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = PER_WHEEL
	p.lifetime = 0.6
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.25, 0.05, 0.2)
	p.direction = Vector3(0.0, 0.8, -1.0)   # thrown up and carried along a little
	p.spread = 35.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0.6, -0.5, 0.0)   # a little cross-wind
	p.damping_min = 1.0
	p.damping_max = 2.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	quad.material = RunAtmosphere.soft_material(COLOR, false)
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
