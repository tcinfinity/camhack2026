class_name ArsenalView
extends Node3D
## Draws an EarthArsenal (CB-005 step 8): the marked stretch of lane with its
## countdown, an inset of the platform in orbit, and the strike from the sky.
## The interceptor drops a volley of rods; the laser array holds a thin aiming
## beam while it charges, then sweeps a thick one down the stretch. All of it
## runs to when the feed shows the hit. Add it to the 3D world:
## ArsenalView.new(arsenal, func(lane: int, at: float) -> Vector3). Owner: WS-2.

const INTERCEPTOR := "orbital_interceptor"
const LASER := "laser_array"
const COLORS := {INTERCEPTOR: Color("7fd8ff"), LASER: Color("d36bff")}
const LIFT := 0.15
const WIDTH := 0.85            # of a lane
const SKY := Vector3(14.0, 70.0, -25.0)  # where a strike comes from, off the target
const RODS := 5
const DESCENT_S := 0.9         # the rods are in shot this long before they land
const AFTER_S := 1.4           # the streaks and scorch linger this long
## Big enough that the countdown shows while the mark is far off.
const LABEL_BOX := Vector3(6.0, 4.0, 6.0)
const POST_M := 2.4            # corner beacons: the flat mark is thin far away

## The feed's glitch for the blasts to kick, if the mission has one.
var glitch: GlitchFX
## A mission with its own weapons bar sets this: no launch inset and no
## world tag, only the mark, the strike and countdown().
var quiet := false
## Tests set this to false and call update().
var auto_step := true
var sfx := ArsenalSfx.new()

var _arsenal: EarthArsenal
var _ground: Callable
var _drawn := {}               # strike id -> {strike, node, mark, rods|beam, track, cues}
var _inset_layer := CanvasLayer.new()
var _inset := OrbitInset.new()


func _init(arsenal: EarthArsenal, ground: Callable) -> void:
	_arsenal = arsenal
	_ground = ground


func _ready() -> void:
	add_child(sfx)
	add_child(_inset_layer)    # on the screen, not in the feed
	_inset_layer.add_child(_inset)
	_inset.visible = false
	_arsenal.fired.connect(_on_fired)


func _exit_tree() -> void:
	for id: int in _drawn:
		HUD.untrack(_drawn[id]["track"])


func _process(_delta: float) -> void:
	if auto_step:
		update()


func update() -> void:
	for id: int in _drawn.keys():
		var d: Dictionary = _drawn[id]
		var s: Dictionary = d["strike"]
		var since: float = Link.now - s["shown_at"]   # < 0: still to come
		if since > s["sweep_s"] + AFTER_S:
			HUD.untrack(d["track"])
			d["node"].queue_free()
			_drawn.erase(id)
			continue
		if since < 0.0:
			_pose_mark(d, -since)
		elif not d["cues"].has("hit"):
			_hit(d)
		if s["weapon"] == LASER:
			_pose_beam(d, since)
		else:
			_pose_rods(d, since)
	_inset.update()


## A strike's mark, rods or beam and scorch, for a warm-up draw.
func samples() -> Array[Node3D]:
	var node := Node3D.new()
	node.add_child(_build_mark({"lane": 0, "at": 0.0, "half_m": 2.0}, COLORS[INTERCEPTOR]))
	for weapon: String in [INTERCEPTOR, LASER]:
		_beam(node, 1.0, COLORS[weapon])
	_beam(node, 0.35, Color.WHITE)
	node.add_child(_glow(TargetMarkers.box(Vector3(1.0, 0.05, 1.0)), Color("ffb06a")))
	return [node]


## Strikes still on screen, including the afterglow.
func strikes_drawn() -> int:
	return _drawn.size()


## Seconds until the feed shows `weapon`'s hit, or -1 with none coming.
func countdown(weapon: String) -> float:
	var d := _latest(weapon)
	if d.is_empty() or d["cues"].has("hit"):
		return -1.0
	return maxf(d["strike"]["shown_at"] - Link.now, 0.0)


func hit_shown(weapon: String) -> bool:
	return _latest(weapon).get("cues", {}).has("hit")


## [near end, far end] of the marked stretch, on the road.
func mark_span(weapon: String) -> Array:
	var s: Dictionary = _latest(weapon)["strike"]
	return [_road(s, s["at"] - s["half_m"]), _road(s, s["at"] + s["half_m"])]


## Where the sweeping beam meets the road, or Vector3.INF while it is not firing.
func beam_head(weapon: String) -> Vector3:
	var d := _latest(weapon)
	if d.is_empty() or not d["cues"].has("hit"):
		return Vector3.INF
	var s: Dictionary = d["strike"]
	var since: float = Link.now - s["shown_at"]
	return Vector3.INF if since > s["sweep_s"] else _head(s, since)


func inset_visible() -> bool:
	return _inset.visible


func _latest(weapon: String) -> Dictionary:
	var out := {}
	for d: Dictionary in _drawn.values():
		if d["strike"]["weapon"] == weapon:
			out = d
	return out


func _road(s: Dictionary, at: float) -> Vector3:
	return _ground.call(s["lane"], at)


func _head(s: Dictionary, since: float) -> Vector3:
	var k := clampf(since / s["sweep_s"], 0.0, 1.0)
	return _road(s, s["at"] - s["half_m"] + 2.0 * s["half_m"] * k)


func _on_fired(s: Dictionary) -> void:
	var color: Color = COLORS[s["weapon"]]
	var node := Node3D.new()
	add_child(node)
	var mark := _build_mark(s, color)
	node.add_child(mark)
	var d := {"strike": s, "node": node, "mark": mark, "cues": {},
		"track": -1 if quiet else HUD.track(mark, "info", "", {"size": LABEL_BOX})}
	if s["weapon"] == LASER:
		d["beam"] = _beam(node, 1.0, color)
		d["core"] = _beam(node, 0.35, Color.WHITE)
		d["scorch"] = _glow(TargetMarkers.box(Vector3(Tuning.RUN_LANE_WIDTH * 0.45, 0.05, 1.0)), Color("ffb06a"))
		node.add_child(d["scorch"])
		d["scorch"].visible = false
		sfx.play("call")
		sfx.play("charge")
	else:
		var rods: Array = []
		for i in RODS:
			rods.append(_beam(node, 0.28, color))
		d["rods"] = rods
		sfx.play("call")
	_drawn[s["id"]] = d
	if not quiet:
		_inset.start(s, _arsenal.info(s["weapon"])["name"], color)


func _build_mark(s: Dictionary, color: Color) -> Node3D:
	var mark := Node3D.new()
	mark.position = _road(s, s["at"]) + Vector3.UP * LIFT
	var width := Tuning.RUN_LANE_WIDTH * WIDTH
	var length: float = s["half_m"] * 2.0
	mark.add_child(TargetMarkers.part(TargetMarkers.box(Vector3(width, 0.04, length)), 0.08, color))
	for side: float in [-0.5, 0.5]:
		var edge := TargetMarkers.part(TargetMarkers.box(Vector3(0.05, 0.08, length)), 0.95, color)
		edge.position.x = side * width
		mark.add_child(edge)
		var end := TargetMarkers.part(TargetMarkers.box(Vector3(width, 0.08, 0.1)), 0.95, color)
		end.position.z = side * length
		mark.add_child(end)
		for corner: float in [-0.5, 0.5]:
			var post := TargetMarkers.part(TargetMarkers.box(Vector3(0.06, POST_M, 0.06)), 0.9, color)
			post.position = Vector3(corner * width, POST_M * 0.5, side * length)
			mark.add_child(post)
	var closing := TargetMarkers.ring(1.3, 0.05, 0.9)
	(closing.material_override as StandardMaterial3D).albedo_color = Color(color, 0.9)
	closing.name = "Closing"
	mark.add_child(closing)
	return mark


func _pose_mark(d: Dictionary, left: float) -> void:
	var s: Dictionary = d["strike"]
	var lead: float = s["shown_at"] - s["fired_at"]
	var closing: Node3D = d["mark"].get_node("Closing")
	closing.scale = Vector3.ONE * lerpf(1.0, TargetMarkers.CLOSE_FROM, left / lead)
	closing.scale.y = 0.2
	if d["track"] < 0:
		return
	HUD.update_track(d["track"], "%s · LANE %d · %.1f s"
			% [_arsenal.info(s["weapon"])["name"].to_upper(), s["lane"] + 1, left])


## The feed has the hit: the mark goes, the ground takes it.
func _hit(d: Dictionary) -> void:
	var s: Dictionary = d["strike"]
	d["cues"]["hit"] = true
	HUD.untrack(d["track"])
	d["mark"].visible = false
	WeaponShake.of(self).kick(s["weapon"], _road(s, s["at"]))
	if s["weapon"] == LASER:
		sfx.play("beam")
		return
	sfx.play("impact")
	for i in RODS:
		_blast(d["node"], _rod_target(s, i), 2.6, i == RODS / 2)


## Only one blast of a strike flashes the screen: together they white it out.
func _blast(parent: Node, at: Vector3, radius: float, flash: bool) -> void:
	var blast := ChaseBlast.spawn(parent, at, glitch, radius)
	if not flash:
		blast._flash_peak = 0.0
		blast._shake = 0.0


func _rod_target(s: Dictionary, i: int) -> Vector3:
	var at: float = s["at"] - s["half_m"] + s["half_m"] * 2.0 * (i + 0.5) / RODS
	return _road(s, at)


## Rods streak down from orbit together, then their trails fade.
func _pose_rods(d: Dictionary, since: float) -> void:
	var s: Dictionary = d["strike"]
	if since >= -DESCENT_S and not d["cues"].has("incoming"):
		d["cues"]["incoming"] = true
		sfx.play("incoming")
	for i in RODS:
		var rod: MeshInstance3D = d["rods"][i]
		rod.visible = since >= -DESCENT_S
		if not rod.visible:
			continue
		var to := _rod_target(s, i)
		var from := to + SKY + Vector3((i - RODS / 2) * 7.0, 0.0, 0.0)   # a fan, not one line
		var k := clampf(1.0 + since / DESCENT_S, 0.0, 1.0)
		var tip := from.lerp(to, k)
		_stretch(rod, from.lerp(to, maxf(k - 0.45, 0.0)), tip)
		_alpha(rod, 1.0 - clampf(since / AFTER_S, 0.0, 1.0))


func _pose_beam(d: Dictionary, since: float) -> void:
	var s: Dictionary = d["strike"]
	var beam: MeshInstance3D = d["beam"]
	var core: MeshInstance3D = d["core"]
	var scorch: MeshInstance3D = d["scorch"]
	var start := _road(s, s["at"] - s["half_m"])
	var sky := _road(s, s["at"]) + SKY
	if since < 0.0:   # charging: a thin line that thickens and flickers
		var charge := clampf(1.0 + since / (s["shown_at"] - s["fired_at"]), 0.0, 1.0)
		var flicker := 0.75 + 0.25 * sin(Link.now * TAU * lerpf(2.0, 12.0, charge))
		_stretch(beam, sky, start)
		beam.scale.x = lerpf(0.04, 0.22, charge * charge) * flicker
		beam.scale.z = beam.scale.x
		_alpha(beam, lerpf(0.35, 0.85, charge))
		WeaponShake.of(self).tremor(LASER, charge)
		core.visible = false
		return
	var head := _head(s, since)
	var fade := 1.0 - clampf((since - s["sweep_s"]) / AFTER_S, 0.0, 1.0)
	var firing: bool = since <= s["sweep_s"]
	beam.visible = firing
	core.visible = firing
	if firing:
		WeaponShake.of(self).tremor(LASER, 1.0, 0.75)   # the beam still burning
		var shake := 1.0 + 0.15 * sin(Link.now * 90.0)
		for mesh: MeshInstance3D in [beam, core]:
			_stretch(mesh, sky, head)
			mesh.scale.x = shake * (1.3 if mesh == beam else 1.0)
			mesh.scale.z = mesh.scale.x
		_alpha(beam, 0.75)
		_alpha(core, 1.0)
		if int(since / 0.2) > d["cues"].get("bursts", -1):
			d["cues"]["bursts"] = int(since / 0.2)
			_blast(d["node"], head, 1.8, d["cues"]["bursts"] == 0)
	scorch.visible = true
	scorch.position = (start + head) * 0.5 + Vector3.UP * LIFT
	scorch.scale.z = maxf(start.distance_to(head), 0.1)
	_alpha(scorch, 0.8 * fade)


## A unit cylinder of radius `radius`, glowing, to be stretched between two points.
func _beam(parent: Node, radius: float, color: Color) -> MeshInstance3D:
	var mesh := _glow(ArtKit.cylinder(radius, 1.0, 10), color)
	mesh.visible = false
	parent.add_child(mesh)
	return mesh


func _glow(mesh: Mesh, color: Color) -> MeshInstance3D:
	var part := TargetMarkers.part(mesh, 0.9, color)
	(part.material_override as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return part


func _stretch(mesh: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var along := to - from
	mesh.visible = along.length() > 0.01
	if not mesh.visible:
		return
	mesh.position = (from + to) * 0.5
	mesh.basis = Basis(Quaternion(Vector3.UP, along.normalized())) * Basis.from_scale(Vector3(1.0, along.length(), 1.0))


func _alpha(mesh: MeshInstance3D, alpha: float) -> void:
	(mesh.material_override as StandardMaterial3D).albedo_color.a = alpha


## The platform in orbit over Mars (it is far from Earth and the rover, and what
## it does here is only the picture of the call): rods leaving their rack, or
## the array's emitters lighting one by one.
class OrbitInset:
	extends Control

	const SIZE := Vector2(300.0, 170.0)
	const SHOWN_S := 3.2
	const SKY := Color("060814")
	const MARS := Color("b0522f")
	const HAZE := Color("ff9d6b")
	const HULL := Color("c9d2e0")

	var _strike := {}
	var _title := ""
	var _color := Color.WHITE

	func _init() -> void:
		size = SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		offset_left = -SIZE.x - HudStyle.INSET
		offset_right = -HudStyle.INSET
		offset_top = -SIZE.y
		offset_bottom = 0.0

	func start(strike: Dictionary, title: String, color: Color) -> void:
		_strike = strike
		_title = title.to_upper()
		_color = color
		visible = true

	func update() -> void:
		if visible and Link.now - float(_strike["fired_at"]) >= SHOWN_S:
			visible = false
		queue_redraw()

	func _draw() -> void:
		if _strike.is_empty():
			return
		var t: float = Link.now - _strike["fired_at"]
		draw_rect(Rect2(Vector2.ZERO, SIZE), SKY)
		var rng := RandomNumberGenerator.new()
		rng.seed = 11   # the same stars every frame
		for i in 40:
			draw_circle(Vector2(rng.randf() * SIZE.x, rng.randf() * SIZE.y), 1.0, Color(1, 1, 1, 0.5))
		var centre := Vector2(SIZE.x * 0.65, SIZE.y + 300.0)
		draw_circle(centre, 340.0, Color(HAZE, 0.3))
		draw_circle(centre, 334.0, MARS)
		var at := Vector2(SIZE.x * 0.34 + t * 5.0, 66.0)
		# Bus, two solar wings, and a keel pointing down at the planet.
		draw_rect(Rect2(at + Vector2(-24.0, -9.0), Vector2(48.0, 18.0)), HULL)
		for side: float in [-1.0, 1.0]:
			var wing := at + Vector2(side * 56.0 - 26.0, -7.0)
			draw_rect(Rect2(wing, Vector2(52.0, 14.0)), Color("1d3d7a"))
			for k in 5:
				draw_line(wing + Vector2(10.4 * k, 0.0), wing + Vector2(10.4 * k, 14.0), Color(_color, 0.5), 1.0)
		if _strike["weapon"] == ArsenalView.LASER:
			var charge := clampf(t / 2.5, 0.0, 1.0)
			draw_arc(at, 20.0, 0.0, TAU * charge, 40, _color, 3.0, true)
			for k in 6:
				var dot := at + Vector2.from_angle(TAU * k / 6.0) * 20.0
				draw_circle(dot, 3.0, _color if charge * 6.0 > k else Color(1, 1, 1, 0.25))
			draw_circle(at, 3.0 + 7.0 * charge, Color(_color, 0.8))
			if charge >= 1.0:
				draw_line(at, at + Vector2(40.0, 104.0), _color, 5.0, true)
				draw_line(at, at + Vector2(40.0, 104.0), Color.WHITE, 2.0, true)
		else:
			for k in ArsenalView.RODS:
				var rack := at + Vector2(-18.0 + 9.0 * k, 12.0)
				var go := maxf(t - 0.7 - 0.12 * k, 0.0)
				var nose := rack + Vector2(16.0, 34.0) * go * go * 3.0 + Vector2(0.0, 9.0)
				if go > 0.0:
					draw_line(rack, nose, Color(_color, 0.6), 2.0, true)
				draw_line(nose - Vector2(0.0, 9.0), nose, Color.WHITE, 3.0)
		draw_rect(Rect2(Vector2.ZERO, SIZE), Color(_color, 0.85), false, 1.5)
		HudStyle.draw_text(self, HudStyle.font("caps_bold", 15), Vector2(10.0, 22.0), _title, 15, _color)
		HudStyle.draw_text(self, HudStyle.font("caps", 12), Vector2(10.0, SIZE.y - 10.0), "MARS ORBIT", 12,
				HudStyle.TEXT_DIM)
