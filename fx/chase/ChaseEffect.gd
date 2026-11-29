class_name ChaseEffect
extends Node3D
## Base of the one-shot chase effects (CB-004). Spawn one with the subclass's
## spawn(); it plays itself and frees itself. set_progress() poses it by hand.
## Connect `shake` to a ChaseShake for the camera.
##
## Graphics quality (GraphicsSettings): from Medium up an effect can light the
## ground round it (_add_light); on Ultra that light casts shadows while the
## effect also flashes the screen. Subclasses draw more or fewer parts by
## quality (by_quality).
##
## Fairness (GlitchFX's guards, from the FeedView's `glitch`): with a hazard
## about to arrive, in a warning banner's last second, in a blackout or with
## the "glitches" flag off there is no screen flash or shake and the clouds
## are thin. Without a `glitch` only the blackout and the flag apply.

signal shake(strength: float)   # 0..1, once, at the start
signal finished

const FLASH_S := 0.25
const THIN := 0.35              # cloud opacity while guarded

var duration := 1.0
var glitch: GlitchFX
var _time := 0.0
var _flash_peak := 0.0          # 0 = no screen flash
var _shake := 0.0
var _flash: ColorRect
var _guarded := false
var _started := false
var _light: OmniLight3D         # Medium and up, see _add_light


func advance(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_time = minf(_time + delta, duration)
	_update()
	if not _started:
		_started = true
		if not _guarded and _shake > 0.0:
			shake.emit(_shake)
	if _time >= duration:
		finished.emit()
		queue_free()


## Poses the effect at `p` (0..1) and stops it playing by itself.
func set_progress(p: float) -> void:
	set_process(false)
	_time = clampf(p, 0.0, 1.0) * duration
	_update()


func progress() -> float:
	return _time / duration


func flash_strength() -> float:
	return _flash.color.a if _flash != null else 0.0


func is_fair() -> bool:
	if glitch != null:
		return glitch.can_glitch()
	return GameState.flag("glitches") and not Link.is_blackout()


func _process(delta: float) -> void:
	advance(delta)


## Subclasses pose their parts here; `t` is in seconds.
func _pose(_t: float) -> void:
	pass


func _update() -> void:
	_guarded = _guarded or not is_fair()   # once cut, it stays cut
	_pose(_time)
	if _flash_peak <= 0.0:
		return
	if _flash == null:
		# A canvas layer inside the feed's viewport: over the 3D, under the HUD.
		var layer := CanvasLayer.new()
		add_child(layer)
		_flash = ColorRect.new()
		_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
		_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_flash)
	var left := 0.0 if _guarded else maxf(1.0 - _time / FLASH_S, 0.0)
	_flash.color = Color(1.0, 0.93, 0.8, _flash_peak * left)


## Opacity factor for clouds and fireballs.
func _density() -> float:
	return THIN if _guarded else 1.0


## The entry of `per_quality` (Low, Medium, High, Ultra) for the graphics quality.
static func by_quality(per_quality: Array) -> Variant:
	return per_quality[clampi(GraphicsSettings.level(), 0, per_quality.size() - 1)]


## From Medium up: a light at the effect, `range_m` across; pose it with
## _set_light(). Nothing on Low.
func _add_light(color: Color, range_m: float, at := Vector3.ZERO) -> void:
	if GraphicsSettings.level() < GraphicsSettings.MEDIUM:
		return
	_light = OmniLight3D.new()
	_light.name = "Light"
	_light.light_color = color
	_light.omni_range = range_m
	_light.omni_attenuation = 1.4
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	_light.set_meta(GraphicsQuality.MANAGED, true)   # shadows are set here
	_light.position = at
	add_child(_light)


## The light's strength now (0 hides it). On Ultra it casts shadows while the
## effect flashes the screen (one per volley: they are costly).
func _set_light(energy: float) -> void:
	if _light == null:
		return
	_light.light_energy = maxf(energy, 0.0)
	_light.visible = energy > 0.01
	var ultra := GraphicsSettings.level() == GraphicsSettings.ULTRA
	var shadow := _light.visible and _flash_peak > 0.0 and ultra
	if _light.shadow_enabled != shadow:
		_light.shadow_enabled = shadow


## An unshaded, see-through part with its own material.
static func glow(mesh: Mesh, color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	var mi := ArtKit.part(mesh, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func set_alpha(part: MeshInstance3D, alpha: float) -> void:
	var mat := part.material_override as StandardMaterial3D
	mat.albedo_color.a = clampf(alpha, 0.0, 1.0)
	part.visible = alpha > 0.005


## A ball with few faces, for dust and fire.
static func puff() -> Mesh:
	return ArtKit.sphere(1.0, 2.0, 8)


static func flat_ring(inner: float) -> Mesh:
	var torus := TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 4
	return torus


## `count` pieces thrown up and out: {node, vel, spin}. Pose with fly().
func _throw(count: int, size: Vector3, color: Color, speed: float, seed_: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var box := BoxMesh.new()
	box.size = size
	var out: Array[Dictionary] = []
	for i in count:
		var node := glow(box, color)
		node.scale = Vector3.ONE * rng.randf_range(0.5, 1.5)
		add_child(node)
		var angle := TAU * (i + rng.randf()) / count
		var vel := Vector3(cos(angle), 0.0, sin(angle)) * speed * rng.randf_range(0.3, 1.0)
		vel.y = speed * rng.randf_range(0.4, 1.2)
		out.append({"node": node, "vel": vel, "spin": Vector3(rng.randf(), rng.randf(), rng.randf()) * 9.0})
	return out


static func fly(pieces: Array[Dictionary], from: Vector3, t: float, gravity: float, alpha: float) -> void:
	for piece: Dictionary in pieces:
		var node: MeshInstance3D = piece["node"]
		var vel: Vector3 = piece["vel"]
		var pos := from + vel * t + Vector3.DOWN * gravity * t * t * 0.5
		if pos.y < 0.05:   # landed: stays where it came down
			var down := (vel.y + sqrt(vel.y * vel.y + 2.0 * gravity * from.y)) / gravity
			pos = Vector3(from.x + vel.x * down, 0.05, from.z + vel.z * down)
		else:
			node.rotation = (piece["spin"] as Vector3) * t
		node.position = pos
		set_alpha(node, alpha)
