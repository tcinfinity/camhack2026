class_name MarsEntry
extends Node
## The way into the landing: the entry cutscene (the capsule behind its heat
## shield, plasma, Mars coming up, into the dust), then a "prepare for landing"
## beat over the nose camera before the controls go live. Emits prepare when
## the nose camera should show underneath, and done when the player has
## control. ENTER skips the cutscene. Owner: E.

signal prepare
signal done

const DUST := Color(0.62, 0.36, 0.22)
const FADE_S := 0.9

var phase := "entry"   # entry | prepare | done

var _t := 0.0
var _entry_s: float = Tuning.pick(Tuning.ENTRY_S, Tuning.ENTRY_DEMO_S)
var _prepare_s: float = Tuning.pick(Tuning.ENTRY_PREPARE_S, Tuning.ENTRY_PREPARE_DEMO_S)
var _feed: FeedView
var _overlay := _Overlay.new()
var _camera := Camera3D.new()
var _capsule := Node3D.new()
var _mars := MarsPlanet.new()
var _glow := StandardMaterial3D.new()
var _noise := FastNoiseLite.new()


func _init() -> void:
	name = "MarsEntry"
	_noise.seed = 31
	_noise.frequency = 1.0


func _ready() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	_feed.set_quality(Tuning.MARS_QUALITY)
	_build_world()
	var layer := CanvasLayer.new()
	layer.layer = 6   # over the landing gauges
	add_child(layer)
	layer.add_child(_overlay)
	render()


func step(dt: float) -> void:
	if phase == "done":
		return
	_t += dt
	if phase == "entry" and _t >= _entry_s:
		skip()
	elif phase == "prepare" and _t >= _prepare_s:
		phase = "done"
		done.emit()


## Cuts to the prepare beat (never past it: the player gets the countdown).
func skip() -> void:
	if phase != "entry":
		return
	phase = "prepare"
	_t = 0.0
	_feed.hide()
	_feed.world.disable_3d = true
	prepare.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		skip()


func _physics_process(delta: float) -> void:
	step(delta)


func _process(_delta: float) -> void:
	render()


func render() -> void:
	var p := clampf(_t / _entry_s, 0.0, 1.0)
	_overlay.phase = phase
	if phase == "entry":
		var shake := Vector3(_noise.get_noise_2d(_t * 19.0, 0.0), _noise.get_noise_2d(_t * 23.0, 7.0), 0.0) \
			* 0.25 * sin(PI * p)
		# The camera falls with the capsule, from beside it to above.
		_camera.position = Vector3(7.5, 1.0, 8.0).lerp(Vector3(2.5, 7.5, 6.0), smoothstep(0.0, 1.0, p)) + shake
		_camera.look_at(Vector3(0.0, -0.6, 0.0) + shake * 0.5)
		_mars.position.y = lerpf(-760.0, -625.0, p)
		_mars.rotation.x = 0.35 + p * 0.25
		var heat := sin(PI * clampf(p * 1.1, 0.0, 1.0))
		_glow.albedo_color = Color(1.0, 0.5, 0.18, 0.6 * heat)
		_capsule.rotation.z = 0.12 * sin(_t * 1.7)
		_overlay.altitude = lerpf(125.0, 2.0, 1.0 - pow(1.0 - p, 2.0))
		_overlay.speed = lerpf(4.8, 0.1, smoothstep(0.1, 0.9, p))
		_overlay.clock_text = EarthLaunch.clock_string(Tuning.ARRIVAL_MET["orbit"] + 5400.0 + p * 420.0)
		# Up out of the dark into the storm.
		_overlay.dust = smoothstep(_entry_s - FADE_S, _entry_s, _t)
		_overlay.fade = 1.0 - smoothstep(0.0, FADE_S, _t)
		HUD.set_objective("LANDING", "Entry", p, "Mars atmosphere")
	else:
		_overlay.dust = 1.0 - smoothstep(0.0, FADE_S, _t)
		_overlay.fade = 0.0
		_overlay.countdown = time_left()
	_overlay.queue_redraw()


## Seconds until the player has control.
func time_left() -> float:
	return maxf(_prepare_s - _t, 0.0)


func _build_world() -> void:
	var world := Node3D.new()
	_feed.world.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("05060d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e0a080")
	env.ambient_light_energy = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, -50.0, 0.0)
	world.add_child(sun)
	_mars.approach(1.0)
	_mars.scale = Vector3.ONE * 600.0
	_mars.position = Vector3(0.0, -760.0, -60.0)
	world.add_child(_mars)
	world.add_child(_capsule)
	# Profiles run top-down, as EarthFx.lathe faces them outwards.
	var shield := EarthFx.lathe(PackedVector2Array([Vector2(1.75, 0.0), Vector2(1.7, -0.15),
		Vector2(1.1, -0.65), Vector2(0.05, -0.9)]), 32)
	var back := EarthFx.lathe(PackedVector2Array([Vector2(0.05, 1.6), Vector2(0.4, 1.55),
		Vector2(0.65, 1.4), Vector2(1.75, 0.0)]), 32)
	for spec: Array in [[shield, Color("4a2a1c"), 0.9], [back, Color("b9b4ab"), 0.45]]:
		var mat := ArtKit.material(spec[1], spec[2], 0.2)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_capsule.add_child(ArtKit.part(spec[0], mat))
	# The bow shock under the shield.
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow.albedo_color = Color(1.0, 0.5, 0.18, 0.0)
	var shock := ArtKit.part(ArtKit.sphere(2.0, 1.8, 32), _glow, Vector3(0.0, -0.75, 0.0))
	shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_capsule.add_child(shock)
	var trail := EarthFx.particles({"amount": 220, "life": 0.7, "direction": Vector3.UP, "spread": 14.0,
		"speed": Vector2(9.0, 16.0), "size": 0.9, "grow": Vector2(0.9, 2.6), "glow": true,
		"box": Vector3(1.5, 0.1, 1.5),
		"colors": [Color(3.0, 1.8, 0.8, 0.45), Color(1.8, 0.6, 0.15, 0.25), Color(0.6, 0.15, 0.05, 0.0)],
		"offsets": [0.0, 0.35, 1.0]})
	trail.position.y = -0.4
	_capsule.add_child(trail)
	_camera.fov = 52.0
	_camera.far = 4000.0
	_camera.current = true
	world.add_child(_camera)


## The 2D over both beats.
class _Overlay extends Control:
	var phase := "entry"
	var altitude := 0.0
	var speed := 0.0
	var countdown := 0.0
	var clock_text := ""
	var dust := 0.0
	var fade := 0.0

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if fade > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, fade))
		if dust > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(DUST, dust))
		var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
		if phase == "entry":
			var x := size.x * 0.76 - 200.0
			_line(caps, Vector2(x, size.y * 0.40), "ENTRY · DESCENT · LANDING", HudStyle.LABEL, HudStyle.CYAN, 400.0)
			_line(HudStyle.font("mono", 34), Vector2(x, size.y * 0.40 + 46.0), clock_text, 34, HudStyle.TEXT, 400.0)
			_line(HudStyle.font("mono", HudStyle.LABEL), Vector2(x, size.y * 0.40 + 80.0),
				"ALT %3.0f km   %.1f km/s" % [altitude, speed], HudStyle.LABEL, HudStyle.TEXT, 400.0)
			_line(caps, Vector2(size.x - 448.0, size.y - 96.0), "ENTER  skip", HudStyle.LABEL,
				HudStyle.TEXT_DIM, 400.0)
		elif phase == "prepare":
			var mid := size * 0.5
			var w := 720.0
			var frame := Rect2(mid.x - w * 0.5, mid.y - 110.0, w, 220.0)
			# The whole picture dims (no panel), so the words read over the bright storm.
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.4))
			for corner: Array in [[frame.position, 1.0, 1.0], [Vector2(frame.end.x, frame.position.y), -1.0, 1.0],
					[Vector2(frame.position.x, frame.end.y), 1.0, -1.0], [frame.end, -1.0, -1.0]]:
				var at: Vector2 = corner[0]
				HudStyle.draw_rule(self, at, at + Vector2(18.0 * float(corner[1]), 0.0), HudStyle.CYAN, 1.5)
				HudStyle.draw_rule(self, at, at + Vector2(0.0, 18.0 * float(corner[2])), HudStyle.CYAN, 1.5)
			var left := mid.x - w * 0.5
			_line(HudStyle.font("title", 40), Vector2(left, mid.y - 48.0), "PREPARE FOR LANDING", 40,
				HudStyle.TEXT, w)
			_line(HudStyle.font("label", 22), Vector2(left, mid.y), "WASD lean  ·  SPACE more thrust  ·  SHIFT less  ·  E cut engines",
				22, HudStyle.TEXT, w)
			_line(caps, Vector2(left, mid.y + 38.0), "YOUR COMMANDS TAKE %.1f s TO ARRIVE" % Tuning.LANDING_DELAY,
				HudStyle.LABEL, HudStyle.AMBER, w)
			_line(caps, Vector2(left, mid.y + 82.0), "CONTROLS IN %d" % ceili(countdown), HudStyle.LABEL,
				HudStyle.CYAN, w)

	func _line(font: Font, at: Vector2, text: String, font_size: int, colour: Color, width: float) -> void:
		HudStyle.draw_text(self, font, at, text, font_size, colour, HORIZONTAL_ALIGNMENT_CENTER, width)
