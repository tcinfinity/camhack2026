class_name RunDust
extends Node3D
## Dust kicked up behind the rover on screen: two soft plumes off the rear
## wheels, thicker the faster the displayed rover goes and none in the air. It
## follows the DISPLAYED rover (Run calls follow() every frame); the particles
## stay in the world, so they trail behind as it drives on. Visual only.
##
## Graphics quality (GraphicsSettings): the plumes are thinner below High. Ultra
## adds a slow billowing cloud that hangs over the track behind the rover, clods
## of dirt thrown off the wheels (falling at Mars gravity) and tyre tracks
## pressed into the dirt (RunTracks).

const COLOR := Color(0.86, 0.64, 0.5, 0.26)
const BEHIND_M := 1.4        # emitters sit this far behind the rover's centre
const FULL_SPEED := 16.0     # m/s at which the plumes are thickest
const PER_WHEEL := 56
## Ultra: the lingering track dust.
const BILLOW_COLOR := Color(0.88, 0.66, 0.52, 0.16)
const BILLOWS := 48
## Ultra: dirt clods thrown off each rear wheel.
const CLOD_COLOR := Color("7a4128")
const CLODS_PER_WHEEL := 22
const MARS_G := 3.71

var _plumes: Array[CPUParticles3D] = []
var _billow: CPUParticles3D        # Ultra only
var _clods: Array[CPUParticles3D] = []   # Ultra only
var _tracks: RunTracks             # Ultra only


func _init() -> void:
	name = "WheelDust"
	for side: float in [-1.0, 1.0]:
		var p := _make_plume()
		p.position = Vector3(side * Tuning.RUN_WHEEL_X, 0.25, BEHIND_M)
		p.set_meta(GraphicsQuality.MANAGED, true)   # apply_quality scales them
		add_child(p)
		_plumes.append(p)


func _enter_tree() -> void:
	GameState.camera_tier_changed.connect(_on_look_changed)
	apply_quality()


func _exit_tree() -> void:
	GameState.camera_tier_changed.disconnect(_on_look_changed)


func _on_look_changed(_tier: int) -> void:
	apply_quality()


## Plume density and the Ultra layers for the graphics quality; safe to repeat.
func apply_quality() -> void:
	var amount := maxi(4, roundi(PER_WHEEL * GraphicsSettings.particle_share()))
	for p in _plumes:
		if p.amount != amount:
			p.amount = amount
	var ultra := GraphicsSettings.level() == GraphicsSettings.ULTRA
	if ultra and _billow == null:
		_billow = _make_billow()
		add_child(_billow)
		for side: float in [-1.0, 1.0]:
			var c := _make_clods()
			c.position = Vector3(side * Tuning.RUN_WHEEL_X, 0.2, BEHIND_M * 0.6)
			add_child(c)
			_clods.append(c)
		# The tracks stay put in the world while this node moves with the rover.
		_tracks = RunTracks.new()
		_tracks.top_level = true
		add_child(_tracks)
	elif not ultra and _billow != null:
		_billow.queue_free()
		_billow = null
		for c in _clods:
			c.queue_free()
		_clods.clear()
		_tracks.queue_free()
		_tracks = null


## Moves the emitters to the displayed rover at `pos` (on the road surface)
## going `speed` m/s; `airborne` stops the dust while it jumps.
func follow(pos: Vector3, speed: float, airborne: bool) -> void:
	position = pos
	var k := clampf(speed / FULL_SPEED, 0.0, 1.0)
	var on := not airborne and speed > 0.5
	for p in _plumes:
		p.emitting = on
		p.speed_scale = lerpf(0.6, 1.0, k)
		p.scale_amount_min = lerpf(0.4, 0.9, k)
		p.scale_amount_max = lerpf(0.9, 1.8, k)
	if _billow != null:
		_billow.emitting = on and speed > 2.0
		_billow.scale_amount_min = lerpf(0.6, 1.2, k)
		_billow.scale_amount_max = lerpf(1.2, 2.4, k)
	for c in _clods:
		c.emitting = on and speed > 3.0
		c.initial_velocity_min = lerpf(1.0, 2.2, k)
		c.initial_velocity_max = lerpf(2.0, 4.2, k)
	if _tracks != null:
		_tracks.follow(pos, not airborne)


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


## Ultra: big soft puffs left hanging over the track, growing and drifting off
## on the wind for a couple of seconds, lit by the low sun.
func _make_billow() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Billow"
	p.set_meta(GraphicsQuality.MANAGED, true)
	p.amount = BILLOWS
	p.lifetime = 2.4
	p.local_coords = false
	p.position = Vector3(0.0, 0.5, BEHIND_M + 0.4)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(Tuning.RUN_WHEEL_X + 0.4, 0.15, 0.3)
	p.direction = Vector3(0.2, 1.0, 0.3)
	p.spread = 50.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0.9, 0.15, 0.2)   # drifts off on the cross-wind, rising a little
	p.damping_min = 0.5
	p.damping_max = 1.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(1.0, 1.6))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.12, Color(1, 1, 1, 1.0))
	fade.add_point(0.5, Color(1, 1, 1, 0.6))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	var mat := RunAtmosphere.soft_material(BILLOW_COLOR, true)
	mat.proximity_fade_enabled = true   # no hard line where a puff meets the ground
	mat.proximity_fade_distance = 0.6
	mat.backlight_enabled = true        # glows when the low sun is behind it
	mat.backlight = Color(0.55, 0.38, 0.28)
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Ultra: small dark lumps of dirt flicked up and back off a rear wheel.
func _make_clods() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Clods"
	p.set_meta(GraphicsQuality.MANAGED, true)
	p.amount = CLODS_PER_WHEEL
	p.lifetime = 1.1
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.2, 0.05, 0.15)
	p.direction = Vector3(0.0, 1.0, 0.7)   # up and back, behind the wheel
	p.spread = 30.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0.0, -MARS_G, 0.0)
	p.particle_flag_rotate_y = true
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.9
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.75, Color(1, 1, 1, 1))
	p.color_ramp = fade
	var lump := BoxMesh.new()
	lump.size = Vector3(0.05, 0.035, 0.045)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = CLOD_COLOR
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	lump.material = mat
	p.mesh = lump
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
