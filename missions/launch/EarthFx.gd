class_name EarthFx
extends RefCounted
## Effects for the Earth launch: generated textures (nothing is downloaded),
## particle builders and the lathed meshes. Owner: E.

const FLAME_SHADER := preload("res://missions/launch/flame.gdshader")
const HAZE_SHADER := preload("res://missions/launch/heat_haze.gdshader")
const PUFF_PX := 96

static var _cache := {}


## A seamless grey noise texture, built at once (no threaded NoiseTexture2D, so
## the first frame and captures have it).
static func noise_texture(seed_value := 7, frequency := 0.035) -> ImageTexture:
	var key := "noise|%d|%.3f" % [seed_value, frequency]
	if not _cache.has(key):
		var n := FastNoiseLite.new()
		n.seed = seed_value
		n.frequency = frequency
		n.fractal_octaves = 4
		var img := n.get_seamless_image(256, 256)
		img.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## A soft, lumpy puff: white with a noisy round alpha.
static func puff_texture() -> ImageTexture:
	if not _cache.has("puff"):
		var n := FastNoiseLite.new()
		n.seed = 11
		n.frequency = 0.045
		n.fractal_octaves = 4
		var img := Image.create_empty(PUFF_PX, PUFF_PX, false, Image.FORMAT_RGBA8)
		for y in PUFF_PX:
			for x in PUFF_PX:
				var p := Vector2(x, y) / (PUFF_PX - 1) * 2.0 - Vector2.ONE
				var lump := n.get_noise_2d(x, y)
				var r := p.length() + lump * 0.42
				var a := 1.0 - smoothstep(0.35, 0.98, r)
				var shade := clampf(0.9 + lump * 0.35, 0.0, 1.0)
				img.set_pixel(x, y, Color(shade, shade, shade, a * (1.0 - smoothstep(0.86, 1.0, p.length()))))
		img.generate_mipmaps()
		_cache["puff"] = ImageTexture.create_from_image(img)
	return _cache["puff"]


## A dome-shaped normal map with bumps, so a flat billboard is lit like a ball
## of smoke (bright towards the sun or the flame, dark on the far side).
static func puff_normal() -> ImageTexture:
	if not _cache.has("puff_n"):
		var n := FastNoiseLite.new()
		n.seed = 23
		n.frequency = 0.06
		var img := Image.create_empty(PUFF_PX, PUFF_PX, false, Image.FORMAT_RGBA8)
		for y in PUFF_PX:
			for x in PUFF_PX:
				var p := Vector2(x, y) / (PUFF_PX - 1) * 2.0 - Vector2.ONE
				p = p.limit_length(0.98)
				var bump := Vector2(n.get_noise_2d(x, y), n.get_noise_2d(x + 300, y)) * 0.6
				var v := Vector3(p.x + bump.x, -p.y + bump.y, sqrt(maxf(1.0 - p.length_squared(), 0.05)))
				v = v.normalized()
				img.set_pixel(x, y, Color(v.x * 0.5 + 0.5, v.y * 0.5 + 0.5, v.z * 0.5 + 0.5))
		img.generate_mipmaps()
		_cache["puff_n"] = ImageTexture.create_from_image(img)
	return _cache["puff_n"]


## Lit billboard material for smoke and steam; colour and alpha come from the
## particle's colour ramp.
static func smoke_material() -> StandardMaterial3D:
	if not _cache.has("smoke"):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.particles_anim_h_frames = 1
		m.particles_anim_v_frames = 1
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = puff_texture()
		m.normal_enabled = true
		m.normal_texture = puff_normal()
		m.normal_scale = 1.0
		m.roughness = 1.0
		m.metallic_specular = 0.0
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 2.5
		m.backlight_enabled = true
		m.backlight = Color(0.35, 0.3, 0.3)
		_cache["smoke"] = m
	return _cache["smoke"]


## Additive glowing billboard material for the flame core.
static func glow_material() -> StandardMaterial3D:
	if not _cache.has("glow"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.particles_anim_h_frames = 1
		m.particles_anim_v_frames = 1
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = puff_texture()
		m.disable_fog = true
		_cache["glow"] = m
	return _cache["glow"]


## A GPUParticles3D of soft billboards. opts: amount, life, direction, spread,
## flatness, speed (Vector2 min, max), gravity, damping (Vector2), size
## (metres across), grow (Vector2: scale at birth and death), colors
## (Array[Color] over the life), offsets (matching 0..1), box (emission half
## extents), turbulence (noise strength), glow (additive), local.
static func particles(opts: Dictionary) -> GPUParticles3D:
	var proc := ParticleProcessMaterial.new()
	proc.direction = opts.get("direction", Vector3.UP)
	proc.spread = opts.get("spread", 15.0)
	proc.flatness = opts.get("flatness", 0.0)
	var speed: Vector2 = opts.get("speed", Vector2(1.0, 2.0))
	proc.initial_velocity_min = speed.x
	proc.initial_velocity_max = speed.y
	proc.gravity = opts.get("gravity", Vector3.ZERO)
	var damping: Vector2 = opts.get("damping", Vector2.ZERO)
	proc.damping_min = damping.x
	proc.damping_max = damping.y
	proc.angle_min = -180.0
	proc.angle_max = 180.0
	proc.angular_velocity_min = -14.0
	proc.angular_velocity_max = 14.0
	proc.scale_min = 0.75
	proc.scale_max = 1.25
	var box: Vector3 = opts.get("box", Vector3.ZERO)
	if box != Vector3.ZERO:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = box
	var grow: Vector2 = opts.get("grow", Vector2(0.5, 1.5))
	var curve := Curve.new()
	curve.max_value = maxf(maxf(grow.x, grow.y), 1.0)
	curve.add_point(Vector2(0.0, grow.x))
	curve.add_point(Vector2(0.35, lerpf(grow.x, grow.y, 0.62)))
	curve.add_point(Vector2(1.0, grow.y))
	var curve_tex := CurveTexture.new()
	curve_tex.curve = curve
	proc.scale_curve = curve_tex
	var ramp := Gradient.new()
	var colors: Array = opts.get("colors", [Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0)])
	var offsets: Array = opts.get("offsets", [])
	var packed_offsets := PackedFloat32Array()
	var packed_colors := PackedColorArray()
	for i in colors.size():
		packed_offsets.append(offsets[i] if i < offsets.size() else float(i) / (colors.size() - 1))
		packed_colors.append(colors[i])
	ramp.offsets = packed_offsets
	ramp.colors = packed_colors
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	ramp_tex.use_hdr = true
	proc.color_ramp = ramp_tex
	var turbulence: float = opts.get("turbulence", 0.0)
	if turbulence > 0.0:
		proc.turbulence_enabled = true
		proc.turbulence_noise_strength = turbulence
		proc.turbulence_noise_scale = 4.0
		proc.turbulence_influence_min = 0.03
		proc.turbulence_influence_max = 0.12

	var p := GPUParticles3D.new()
	p.process_material = proc
	p.amount = opts.get("amount", 32)
	p.lifetime = opts.get("life", 2.0)
	p.local_coords = opts.get("local", false)
	p.fixed_fps = 60
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * float(opts.get("size", 1.0))
	quad.material = glow_material() if opts.get("glow", false) else smoke_material()
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-200, -100, -200), Vector3(400, 500, 400))
	p.emitting = false
	return p


## A shell of revolution from `profile` points (x = radius, y = height), smooth
## shaded, front faces and normals outwards, UV.y running 0..1 from the first
## point to the last. It has no end caps.
static func lathe(profile: PackedVector2Array, segments := 32) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := profile.size()
	for i in rings:
		var prev := profile[maxi(i - 1, 0)]
		var next := profile[mini(i + 1, rings - 1)]
		var tangent := next - prev
		var n := Vector2(tangent.y, -tangent.x).normalized()
		if tangent.y < 0.0:
			n = -n
		for s in segments + 1:
			var a := TAU * s / segments
			st.set_normal(Vector3(cos(a) * n.x, n.y, sin(a) * n.x))
			st.set_uv(Vector2(float(s) / segments, float(i) / (rings - 1)))
			st.add_vertex(Vector3(cos(a) * profile[i].x, profile[i].y, sin(a) * profile[i].x))
	var row := segments + 1
	for i in rings - 1:
		var up := profile[i + 1].y >= profile[i].y
		for s in segments:
			var a := i * row + s
			var b := a + row
			# Godot's front faces are clockwise, so the order follows the way up.
			for k: int in ([a, a + 1, b, a + 1, b + 1, b] if up else [a, b, a + 1, a + 1, b, b + 1]):
				st.add_index(k)
	return st.commit()


## The exhaust plume mesh hanging below y = 0: `radius` at the nozzle, swelling,
## then tapering to a point `length` below.
static func plume(radius: float, length: float) -> MeshInstance3D:
	var profile := PackedVector2Array()
	for i in 13:
		var s := i / 12.0
		var r := radius * (1.0 + 1.1 * sin(PI * minf(s * 1.15, 1.0))) * (1.0 - s * s * s)
		profile.append(Vector2(maxf(r, 0.02), -length * s))
	var mi := MeshInstance3D.new()
	mi.mesh = lathe(profile, 24)
	var mat := ShaderMaterial.new()
	mat.shader = FLAME_SHADER
	mat.set_shader_parameter("noise", noise_texture(5, 0.05))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func haze(size: Vector2) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = HAZE_SHADER
	mat.set_shader_parameter("noise", noise_texture(9, 0.015))
	mat.render_priority = -10
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
