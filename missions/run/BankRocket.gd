class_name BankRocket
extends Node3D
## The uplink pad's cargo rocket: the asteroid field's detailed rocket, small,
## on a lit stand beside the road. launch() lights it: a flash, dust and smoke
## off the ground, a plume with a smoke trail, and its glow on the terrain as it
## accelerates up and away ahead of the rover. Looks only. step() drives it.
## Graphics quality: particle counts at every level, real lights from Medium.

const ROCKET_ART := preload("res://art/rocket_detailed.gd")
const SCALE := 0.8
const STAND_TOP := 0.42
const LIFT_ACCEL := 3.8        # m/s^2 up
const AHEAD_ACCEL := 17.0      # m/s^2 along the road: the rover must not catch it
const TILT := 0.5              # most it leans into the climb, radians
const IGNITE_S := 0.25         # on the stand with engines lit, before it moves
const FLASH_S := 0.45
const PARTICLES: Array[float] = [0.4, 0.65, 1.0, 1.4]   # by quality
const FIRE := Color(1.0, 0.55, 0.2)

var flying := false

var _age := 0.0
var _craft := Node3D.new()     # what leaves the stand
var _art: Node3D
var _trail: CPUParticles3D
var _fire: CPUParticles3D
var _flash: MeshInstance3D
var _blaze: Array[MeshInstance3D] = []   # the white-hot glow at the engines
var _light: OmniLight3D
var _pad_light: OmniLight3D


func _init() -> void:
	var concrete := ArtKit.material(Color("6b625c"), 0.95)
	var steel := ArtKit.material(Color("8d929e"), 0.45, 0.6)
	var green := ArtKit.material(RunCargoArt.BEACON, 0.6, 0.0, 1.8)
	add_child(ArtKit.part(ArtKit.cylinder(1.7, 0.3, 32), concrete, Vector3(0.0, 0.0, 0.0)))
	add_child(ArtKit.part(ArtKit.cylinder(0.75, 0.3, 24), steel, Vector3(0.0, 0.24, 0.0)))
	for i in 8:   # pad lights round the rim
		var a := TAU * i / 8.0
		add_child(ArtKit.part(ArtKit.sphere(0.09, 0.18, 8), green,
			Vector3(cos(a) * 1.52, 0.19, sin(a) * 1.52)))
	# a service gantry on the far side from the road
	add_child(ArtKit.part(ArtKit.rounded_box(Vector3(0.16, 3.0, 0.16), 0.03), steel,
		Vector3(1.0, 1.6, 0.0)))
	for y: float in [1.2, 2.5]:
		add_child(ArtKit.part(ArtKit.rounded_box(Vector3(0.75, 0.08, 0.08), 0.02), steel,
			Vector3(0.65, y, 0.0)))
	add_child(ArtKit.part(ArtKit.sphere(0.1, 0.2, 8), green, Vector3(1.0, 3.15, 0.0)))
	_craft.position.y = STAND_TOP + 0.14 * SCALE
	add_child(_craft)
	_art = ROCKET_ART.new()
	_art.scale = Vector3.ONE * SCALE
	_craft.add_child(_art)


func _ready() -> void:
	if GraphicsSettings.level() >= GraphicsSettings.MEDIUM:
		_pad_light = _omni(Color(RunCargoArt.BEACON), 1.2, 4.0)
		_pad_light.position = Vector3(-0.6, 0.9, 0.9)
		add_child(_pad_light)


## Height of the rocket above its stand.
func altitude() -> float:
	return _craft.position.y - (STAND_TOP + 0.14 * SCALE)


func launch() -> void:
	if flying:
		return
	flying = true
	var many: float = PARTICLES[GraphicsSettings.level()]
	_art.flame = 1.0
	for plume: MeshInstance3D in _art.plumes:
		plume.visible = false   # its own blobs replace the field's additive ones
	for glow: MeshInstance3D in _art._glows + [_art._halo]:
		glow.visible = false
	for glow: Array in [[1.9, Color(1.0, 0.95, 0.8, 1.0), -0.25], [4.6, Color(1.0, 0.5, 0.15, 0.6), -0.7]]:
		var blaze: MeshInstance3D = ROCKET_ART._billboard(glow[0], glow[1])
		var mat := blaze.material_override as StandardMaterial3D
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.render_priority = 2   # over the exhaust and smoke
		blaze.position.y = glow[2]
		_craft.add_child(blaze)
		_blaze.append(blaze)
	_flash = ROCKET_ART._billboard(9.0, Color(1.0, 0.82, 0.5, 1.0))
	(_flash.material_override as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_flash.position = Vector3(0.0, 0.7, 0.0)
	add_child(_flash)
	# the exhaust, left behind in the world as the rocket goes
	_fire = _particles(roundi(120 * many), 0.34, 1.05, [Color(1.0, 0.92, 0.65, 0.95),
		Color(FIRE, 0.8), Color(0.5, 0.15, 0.05, 0.0)], true)
	_fire.direction = Vector3.DOWN
	_fire.spread = 9.0
	_fire.initial_velocity_min = 5.0
	_fire.initial_velocity_max = 8.0
	_craft.add_child(_fire)
	_trail = _particles(roundi(320 * many), 2.2, 1.35, [Color(1.0, 0.75, 0.5, 0.3),
		Color(0.9, 0.8, 0.72, 0.32), Color(0.75, 0.6, 0.52, 0.0)], false)
	_trail.direction = Vector3.DOWN
	_trail.spread = 14.0
	_trail.initial_velocity_min = 1.0
	_trail.initial_velocity_max = 3.0
	_trail.position.y = -0.5
	_craft.add_child(_trail)
	# smoke and dust thrown flat along the ground
	for kick: Array in [[Color(0.93, 0.86, 0.8, 0.55), 90, 7.0, 1.6, 2.4],
			[Color(0.68, 0.32, 0.16, 0.7), 120, 11.0, 1.3, 1.9]]:
		var c: Color = kick[0]
		var ring := _particles(roundi(kick[1] * many), kick[4], kick[3],
			[c, Color(c, c.a * 0.7), Color(c, 0.0)], false)
		ring.one_shot = true
		ring.explosiveness = 0.75
		ring.direction = Vector3.RIGHT
		ring.spread = 180.0
		ring.flatness = 0.92
		ring.initial_velocity_min = kick[2] * 0.4
		ring.initial_velocity_max = kick[2]
		ring.damping_min = 3.0
		ring.damping_max = 6.0
		ring.gravity = Vector3(0.0, 0.5, 0.0)
		ring.position.y = 0.3
		add_child(ring)
	if GraphicsSettings.level() >= GraphicsSettings.MEDIUM:
		_light = _omni(FIRE, 9.0, 16.0)
		_light.position.y = -0.6
		_craft.add_child(_light)


## Once per frame. False once there is nothing left to see.
func step(dt: float) -> bool:
	if not flying:
		return true
	_age += dt
	var t := maxf(_age - IGNITE_S, 0.0)
	_craft.position = Vector3(0.0, STAND_TOP + 0.14 * SCALE + 0.5 * LIFT_ACCEL * t * t,
		-0.5 * AHEAD_ACCEL * t * t)
	# nose along the flight path (it starts upright)
	_craft.rotation.x = -minf(TILT, t * 0.3)
	var flash := clampf(1.0 - _age / FLASH_S, 0.0, 1.0)
	_flash.visible = flash > 0.0
	_flash.scale = Vector3.ONE * (0.5 + 0.8 * (1.0 - flash))
	(_flash.material_override as StandardMaterial3D).albedo_color.a = flash
	for i in _blaze.size():
		_blaze[i].scale = Vector3.ONE * (1.0 + 0.18 * sin(_age * (61.0 + 23.0 * i)))
	if _light != null:
		var flicker := 1.0 + 0.12 * sin(_age * 53.0) + 0.08 * sin(_age * 89.0)
		_light.light_energy = (9.0 + 14.0 * flash) * flicker \
			* clampf(1.0 - (_age - 2.0) * 0.5, 0.25, 1.0)
	return _age < Tuning.RUN_BANK_ROCKET_S


static func _omni(colour: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = colour
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	return light


## Soft round puffs in world space; `ramp` is their colour over their life.
static func _particles(amount: int, lifetime: float, size: float, ramp: Array,
		hot: bool) -> CPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.particles_anim_h_frames = 1
	mat.particles_anim_v_frames = 1
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = EarthFx.puff_texture()
	mat.disable_fog = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = mat
	var p := CPUParticles3D.new()
	p.mesh = quad
	p.amount = maxi(amount, 4)
	p.lifetime = lifetime
	p.local_coords = false
	p.gravity = Vector3.ZERO
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.4 if hot else 2.8))
	p.scale_amount_curve = grow
	p.scale_amount_min = 0.75
	p.scale_amount_max = 1.25
	var colours := Gradient.new()
	colours.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	colours.colors = PackedColorArray(ramp)
	p.color_ramp = colours
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
