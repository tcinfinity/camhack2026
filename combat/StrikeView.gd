class_name StrikeView
extends Node3D
## Draws an Interceptor (CB-004 §2): the marked stretch of lane with its
## countdown, a small inset of the launch from Earth, the missile coming down
## and the blast. Add it to the 3D world; `ground` places it on the road. The
## countdown runs to when the feed shows the blast. Owner: WS-2.

const NOW := Color("ffb03a")
const LIFT := 0.18
const WIDTH := 0.85             # of a lane
const DESCENT_S := 1.2          # the missile is in shot this long before it lands
const DESCENT_FROM_M := 45.0
const BLASTS := 5
## Bracketed box: big enough that the countdown shows while the mark is far off.
const LABEL_BOX := Vector3(6.0, 4.0, 6.0)

## The mission's cue (e.g. "steer out now"): the marker turns amber and quickens.
var urgent := false

var _interceptor: Node
var _ground: Callable           # func(lane: int, at: float) -> Vector3
var _marker := Node3D.new()
var _parts: Array[MeshInstance3D] = []
var _closing: MeshInstance3D
var _track := -1
var _missile: MeshInstance3D
var _inset_layer := CanvasLayer.new()
var _inset := LaunchInset.new()


func _init(interceptor: Node, ground: Callable) -> void:
	_interceptor = interceptor
	_ground = ground


func _ready() -> void:
	add_child(_marker)
	_marker.visible = false
	_missile = ArtKit.part(ArtKit.cylinder(0.45, 3.2, 12), ArtKit.material(NOW, 0.4, 0.0, 3.0))
	_missile.visible = false
	add_child(_missile)
	_interceptor.add_child(_inset_layer)   # on the screen, not in the feed
	_inset_layer.add_child(_inset)
	_inset.visible = false
	_interceptor.fired.connect(_on_fired)
	_interceptor.shown.connect(_on_shown)


func _exit_tree() -> void:
	HUD.untrack(_track)
	_track = -1
	if is_instance_valid(_inset_layer):
		_inset_layer.queue_free()


func _process(_delta: float) -> void:
	var pending: Array = _interceptor.pending()
	_marker.visible = not pending.is_empty()
	if pending.is_empty():
		_missile.visible = false
		return
	var s: Dictionary = pending[0]
	var left := maxf(s["shown_at"] - Link.now, 0.0)
	var pulse := 0.5 + 0.5 * sin(Link.now * TAU * (4.0 if urgent else 1.5))
	for mesh in _parts:
		var mat := mesh.material_override as StandardMaterial3D
		mat.albedo_color = Color(NOW if urgent else TargetMarkers.CYAN,
				mesh.get_meta("alpha") * lerpf(0.6, 1.0, pulse))
	_closing.scale = Vector3.ONE * lerpf(1.0, TargetMarkers.CLOSE_FROM, left / _interceptor.lead_s)
	_closing.scale.y = 0.2
	HUD.update_track(_track, "INTERCEPTOR · LANE %d · %.1f s" % [s["lane"] + 1, left])
	_missile.visible = left < DESCENT_S
	_missile.position = _marker.position + Vector3(0.0, DESCENT_FROM_M * left / DESCENT_S, 0.0)


## Seconds on the marker right now, or -1 with none up (for tests and the HUD).
func countdown() -> float:
	var pending: Array = _interceptor.pending()
	return -1.0 if pending.is_empty() else maxf(pending[0]["shown_at"] - Link.now, 0.0)


func inset_visible() -> bool:
	return _inset.visible


func _on_fired(s: Dictionary) -> void:
	for child in _marker.get_children():
		child.queue_free()
	_parts.clear()
	_marker.position = _ground.call(s["lane"], s["at"]) + Vector3.UP * LIFT
	var width := Tuning.RUN_LANE_WIDTH * WIDTH
	var length: float = _interceptor.half_m * 2.0
	_add(TargetMarkers.part(TargetMarkers.box(Vector3(width, 0.04, length)), 0.25), 0.25)
	for side: float in [-0.5, 0.5]:
		var edge := TargetMarkers.part(TargetMarkers.box(Vector3(0.14, 0.08, length)), 0.95)
		edge.position.x = side * width
		_add(edge, 0.95)
		var end := TargetMarkers.part(TargetMarkers.box(Vector3(width, 0.08, 0.3)), 0.95)
		end.position.z = side * length
		_add(end, 0.95)
	_add(TargetMarkers.ring(1.2, 0.25, 0.95), 0.95)
	_closing = TargetMarkers.ring(1.2, 0.1, 0.8)
	_add(_closing, 0.8)
	HUD.untrack(_track)
	_track = HUD.track(_marker, "info", "INTERCEPTOR", {"size": LABEL_BOX})
	_inset.start()
	Audio.sfx("upload")


func _on_shown(s: Dictionary, _hit_ids: Array) -> void:
	HUD.untrack(_track)
	_track = -1
	_marker.visible = false
	_missile.visible = false
	WeaponShake.of(self).kick("chase_interceptor", _ground.call(s["lane"], s["at"]))
	for i in BLASTS:
		var mat := ArtKit.material(Color("ffb06a"), 0.6, 0.0, 2.5)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var along: float = s["at"] + (i - (BLASTS - 1) * 0.5) * _interceptor.half_m * 2.0 / BLASTS
		var ball := ArtKit.part(ArtKit.sphere(1.0, 2.0, 12), mat,
				_ground.call(s["lane"], along) + Vector3.UP)
		ball.scale = Vector3.ONE * 0.3
		add_child(ball)
		var tween := ball.create_tween().set_parallel()
		tween.tween_property(ball, "scale", Vector3.ONE * 3.0, 0.7).set_ease(Tween.EASE_OUT)
		tween.tween_property(mat, "albedo_color:a", 0.0, 0.7)
		tween.chain().tween_callback(ball.queue_free)
	Audio.sfx("impact")


func _add(mesh: MeshInstance3D, alpha: float) -> void:
	mesh.set_meta("alpha", alpha)
	_marker.add_child(mesh)
	_parts.append(mesh)


## The launch, seen on Earth (no delay: it is happening here): the interceptor
## climbing off the limb of the planet.
class LaunchInset:
	extends Control

	const SIZE := Vector2(300.0, 170.0)
	const SHOWN_S := 2.8
	const SKY := Color("070b18")
	const EARTH := Color("2f6fb8")
	const AIR := Color("8fd0ff")
	const FLAME := Color("ffb03a")

	var _from := 0.0

	func _init() -> void:
		size = SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		# Right-hand side, between the notifications and the status block.
		set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		offset_left = -SIZE.x - HudStyle.INSET
		offset_right = -HudStyle.INSET
		offset_top = -40.0
		offset_bottom = -40.0 + SIZE.y

	func start() -> void:
		_from = Link.now
		visible = true

	func _process(_delta: float) -> void:
		if visible and Link.now - _from >= SHOWN_S:
			visible = false
		queue_redraw()

	func _draw() -> void:
		var k := clampf((Link.now - _from) / SHOWN_S, 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, SIZE), SKY)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5   # the same stars every frame
		for i in 40:
			draw_circle(Vector2(rng.randf() * SIZE.x, rng.randf() * SIZE.y), 1.0, Color(1, 1, 1, 0.5))
		var centre := Vector2(SIZE.x * 0.4, SIZE.y + 330.0)
		draw_circle(centre, 370.0, Color(AIR, 0.35))
		draw_circle(centre, 364.0, EARTH)
		# A gravity turn: up first, then leaning away.
		var pad := Vector2(SIZE.x * 0.4, SIZE.y - 34.0)
		var trail := PackedVector2Array()
		for i in 13:
			var t := k * i / 12.0
			trail.append(pad + Vector2(150.0 * t * t, -128.0 * t))
		if k > 0.02:
			draw_polyline(trail, Color(1, 1, 1, 0.55), 3.0, true)
			var tip := trail[-1]
			var dir := (tip - trail[-2]).normalized()
			var side := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([tip + dir * 11.0, tip + side * 4.5 - dir * 4.0,
					tip - side * 4.5 - dir * 4.0]), Color.WHITE)
			draw_circle(tip - dir * 8.0, 4.0 + 1.5 * sin(Link.now * 40.0), FLAME)
		draw_rect(Rect2(Vector2.ZERO, SIZE), Color(TargetMarkers.CYAN, 0.8), false, 1.5)
		var font := HudStyle.font("caps_bold", 15)
		HudStyle.draw_text(self, font, Vector2(10.0, 22.0), "LAUNCH FROM EARTH", 15, TargetMarkers.CYAN)
