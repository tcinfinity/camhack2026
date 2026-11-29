class_name RunTracks
extends MeshInstance3D
## Ultra graphics: tyre tracks pressed into the dirt behind the DISPLAYED
## rover, one tread ribbon per wheel line, fading out over LENGTH_M. A jump
## breaks them; a lane change leaves a curve. RunDust owns this node (Ultra
## only) and calls follow() every frame. Visual only.
##
## The ribbons sit on the ground under the wheels: the height at each wheel is
## the rover's road height plus the difference in RunTerrain.bump (the same
## bumps and ruts the road mesh is built from), lifted by LIFT_M; the shader
## (run_tracks.gdshader) pulls them towards the camera so they stay on top.

const LENGTH_M := 40.0
const STEP_M := 0.35          # a new sample every this many metres
const HALF_WIDTH_M := 0.17    # half a tyre's width
const JUMP_M := 3.0           # a bigger step between frames breaks the tracks
const LIFT_M := 0.03
const COLOR := Color(0.2, 0.1, 0.06, 0.85)
const SHADER := preload("res://missions/run/run_tracks.gdshader")
const TREAD_PER_M := 3.2      # tread bars per metre (matches run_ground.gdshader)

## Samples, oldest first: {"at": Vector3 centre, "y": [left, right], "gap": bool}
var _samples: Array[Dictionary] = []
var _mesh := ImmediateMesh.new()
var _broken := true            # the next sample starts a new stretch
static var _tread: ImageTexture


func _init() -> void:
	name = "Tracks"
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = _material()


## The rover on screen is at `pos` (on the road surface); `grounded` is false in
## the air (the tracks break there).
func follow(pos: Vector3, grounded: bool) -> void:
	if not grounded:
		_broken = true
		return
	var moved := INF if _samples.is_empty() \
		else Vector2(pos.x, pos.z).distance_to(_xz(_samples[-1]["at"]))
	if moved < STEP_M and not _broken:
		return
	if moved > JUMP_M:
		_broken = true   # placed somewhere new (a restart or a cut), not driven there
	var d := -pos.z
	var w := Tuning.RUN_WHEEL_X
	var mid := RunTerrain.bump(pos.x, d)
	_samples.append({"at": pos, "gap": _broken,
		"y": [pos.y + RunTerrain.bump(pos.x - w, d) - mid + LIFT_M,
			pos.y + RunTerrain.bump(pos.x + w, d) - mid + LIFT_M]})
	_broken = false
	while _samples.size() > 2 and absf(_samples[0]["at"].z - pos.z) > LENGTH_M:
		_samples.pop_front()
	_rebuild(pos)


## Samples kept (tests).
func sample_count() -> int:
	return _samples.size()


## The longest stretch drawn between two samples, in metres (tests).
func longest_segment() -> float:
	var best := 0.0
	for i in _drawn():
		best = maxf(best, _xz(_samples[i]["at"]).distance_to(_xz(_samples[i - 1]["at"])))
	return best


## Indices i whose segment (i - 1 -> i) is drawn: not the first of a stretch.
func _drawn() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(1, _samples.size()):
		if not _samples[i]["gap"]:
			out.append(i)
	return out


func _rebuild(head: Vector3) -> void:
	_mesh.clear_surfaces()
	var drawn := _drawn()
	if drawn.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for wheel in 2:
		var side := -1.0 if wheel == 0 else 1.0
		for i in drawn:
			_quad(_samples[i - 1], _samples[i], wheel, side, head)
	_mesh.surface_end()


func _quad(a: Dictionary, b: Dictionary, wheel: int, side: float, head: Vector3) -> void:
	var w := Tuning.RUN_WHEEL_X * side
	var pa := Vector3(a["at"].x + w, a["y"][wheel], a["at"].z)
	var pb := Vector3(b["at"].x + w, b["y"][wheel], b["at"].z)
	var along := pb - pa
	along.y = 0.0
	if along.length() < 0.001:
		return
	var across := Vector3(-along.z, 0.0, along.x).normalized() * HALF_WIDTH_M
	var fa := _fade(pa, head)
	var fb := _fade(pb, head)
	var va := -pa.z * TREAD_PER_M
	var vb := -pb.z * TREAD_PER_M
	var corners := [[pa - across, 0.0, va, fa], [pa + across, 1.0, va, fa],
		[pb + across, 1.0, vb, fb], [pb - across, 0.0, vb, fb]]
	for k: int in [0, 1, 2, 0, 2, 3]:
		var c: Array = corners[k]
		_mesh.surface_set_color(Color(1, 1, 1, c[3]))
		_mesh.surface_set_uv(Vector2(c[1], c[2]))
		_mesh.surface_set_normal(Vector3.UP)
		_mesh.surface_add_vertex(c[0])


## 1 under the rover, 0 at LENGTH_M behind it.
static func _fade(p: Vector3, head: Vector3) -> float:
	return clampf(1.0 - absf(p.z - head.z) / LENGTH_M, 0.0, 1.0)


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


static func _material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("colour", COLOR)
	mat.set_shader_parameter("tread", _tread_texture())
	return mat


## One tread repeat: soft-edged across (u) and chevron bars along (v), white
## with alpha, tinted by the material colour.
static func _tread_texture() -> ImageTexture:
	if _tread != null:
		return _tread
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var u := (x + 0.5) / 32.0
			var v := (y + 0.5) / 32.0
			var edge := smoothstep(0.0, 0.18, u) * smoothstep(1.0, 0.82, u)
			var chevron := fposmod(v + absf(u - 0.5) * 0.6, 1.0)
			var bar := 1.0 if chevron < 0.45 else 0.45
			img.set_pixel(x, y, Color(1, 1, 1, edge * bar))
	img.generate_mipmaps()
	_tread = ImageTexture.create_from_image(img)
	return _tread
