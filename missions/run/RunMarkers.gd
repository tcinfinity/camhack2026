class_name RunMarkers
extends Node3D
## Cyan chevrons on the road where each sent command will take effect, as Earth
## sees it: like notes in a rhythm game, the displayed rover drives up to the
## marker and the effect shows on screen when it gets there.
##
## Earth only knows the telemetry on screen and the commands it has sent, so the
## landing point is predicted from exactly that: a copy of the DISPLAYED rover is
## stepped forward to each command's arrival time, applying earlier commands on
## the way. On a flat road at constant speed a fresh command lands
## Link.landing_distance(v) = v * (delay + FEED_DELAY) ahead of the displayed rover; queued
## speed changes and slopes move the markers, which is intended (§5.2).

const CYAN := Color("5ce1e6")
const LIFT := 0.06            # metres above the road surface

var level: RunLevel
var end_distance := INF

var _sent: Array[Dictionary] = []   # {id, cmd, arrive_at}, in send order
var _views := {}                    # id -> MeshInstance3D
var _meshes := {}                   # command type -> Mesh


func _ready() -> void:
	Link.command_sent.connect(_on_command_sent)


## Clears all markers (checkpoint restart).
func reset() -> void:
	_sent.clear()
	for id: int in _views:
		_views[id].queue_free()
	_views.clear()


## Call once per frame after Link has stepped. `displayed` is Link.displayed_state().
func update(displayed: Dictionary) -> void:
	var seen_at := Link.link_time - Link.displayed_age()
	while not _sent.is_empty() and _sent[0]["arrive_at"] <= seen_at:
		_sent.pop_front()
	var shown := float(displayed.get("distance", 0.0))
	var landings := predict(displayed, seen_at)
	var keep := {}
	for id: int in landings:
		keep[id] = true
		var land: Dictionary = landings[id]
		var view: MeshInstance3D = _views.get(id)
		if view == null:
			view = _make_view(land["type"])
			_views[id] = view
		var d: float = land["distance"]
		view.position = Vector3(land["x"], RunTerrain.height(level, land["x"], d) + LIFT, -d)
		view.rotation.x = atan(level.slope_at(d))
		var fade := clampf((d - shown - Tuning.RUN_MARKER_GONE_M) / Tuning.RUN_MARKER_FADE_M, 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(Link.now * TAU * Tuning.RUN_MARKER_PULSE_HZ)
		var alpha := fade * lerpf(Tuning.RUN_MARKER_PULSE_MIN, 1.0, pulse)
		(view.material_override as StandardMaterial3D).albedo_color = Color(CYAN, alpha)
	for id: int in _views.keys():
		if not keep.has(id):
			_views[id].queue_free()
			_views.erase(id)


## Landing point of every command whose effect is not on screen yet:
## {id: {distance, x, type}}. `seen_at` is the link time of the displayed state.
func predict(displayed: Dictionary, seen_at: float) -> Dictionary:
	var out := {}
	if _sent.is_empty():
		return out
	var ghost := RunRover.from_state(displayed, level, end_distance)
	var t := seen_at
	for e in _sent:
		var arrive: float = e["arrive_at"]
		while t < arrive:
			var dt := minf(Tuning.RUN_MARKER_STEP_S, arrive - t)
			ghost.step(dt)
			t += dt
		out[e["id"]] = {"distance": ghost.distance, "x": ghost.x, "type": e["cmd"].get("type", "")}
		ghost.apply(e["cmd"])
	return out


## Where the craft will be at link time `until`, given what Earth sees and every
## command already sent: where a command arriving then takes effect.
func craft_at(displayed: Dictionary, seen_at: float, until: float) -> RunRover:
	var ghost := _copy_of(displayed)
	var t := seen_at
	for e in _sent:
		var arrive: float = e["arrive_at"]
		if arrive > until:
			break
		_step_for(ghost, arrive - t)
		t = maxf(t, arrive)
		ghost.apply(e["cmd"])
	_step_for(ghost, until - t)
	return ghost


func _copy_of(displayed: Dictionary) -> RunRover:
	return RunRover.from_state(displayed, level, end_distance)


func _step_for(ghost: RunRover, seconds: float) -> void:
	while seconds > 0.0:
		var dt := minf(Tuning.RUN_MARKER_STEP_S, seconds)
		ghost.step(dt)
		seconds -= dt


func _on_command_sent(entry: Dictionary) -> void:
	if entry["cmd"].get("type") in ["bank", "return"]:
		return   # nothing happens at a spot on the road: no marker
	_sent.append({"id": entry["id"], "cmd": entry["cmd"], "arrive_at": entry["arrive_at"]})


func _make_view(type: String) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = _mesh_for(type)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = CYAN
	view.material_override = mat
	add_child(view)
	return view


## A big flat chevron on the road plus a thin vertical beam, so a marker reads
## as a line on the road and never as an object (crystals share the cyan).
## Pointing away from the camera means forward.
func _mesh_for(type: String) -> Mesh:
	if _meshes.has(type):
		return _meshes[type]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	match type:
		"slow_down":
			_chevron(st, Vector2.DOWN, 0.0)
		"lane_left":
			_chevron(st, Vector2.LEFT, 0.0)
		"lane_right":
			_chevron(st, Vector2.RIGHT, 0.0)
		"jump":
			_chevron(st, Vector2.UP, -0.55)
			_chevron(st, Vector2.UP, 0.55)
		_:
			_chevron(st, Vector2.UP, 0.0)
	_beam(st)
	var mesh := st.commit()
	_meshes[type] = mesh
	return mesh


## One chevron on the road, pointing along `dir` (Vector2.UP = forward), shifted
## by `offset` along dir. It is tilted up by RUN_MARKER_TILT so it is more than a
## pixel tall at 320x180.
func _chevron(st: SurfaceTool, dir: Vector2, offset: float) -> void:
	const HALF_WIDTH := 1.15
	const DEPTH := 1.3
	const THICK := 0.5
	dir = Vector2(dir.x, -dir.y)  # Vector2.UP is (0, -1); flip so forward is +y
	var side := Vector2(-dir.y, dir.x)
	var tip := dir * (DEPTH * 0.5 + offset)
	var arms: Array[Vector2] = [
		tip - dir * DEPTH + side * HALF_WIDTH, tip - dir * DEPTH - side * HALF_WIDTH,
	]
	var tilt := Basis(Vector3.RIGHT, Tuning.RUN_MARKER_TILT)
	var lift := Vector3(0.0, (DEPTH + THICK) * 0.5 * sin(Tuning.RUN_MARKER_TILT), 0.0)
	for arm in arms:
		var quad: Array[Vector2] = [tip, arm, arm - dir * THICK, tip - dir * THICK]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(tilt * Vector3(quad[i].x, 0.0, -quad[i].y) + lift)


## A thin upright beam at the marker, facing the camera.
func _beam(st: SurfaceTool) -> void:
	const HALF := 0.07
	var h := Tuning.RUN_MARKER_BEAM_M
	var quad: Array[Vector3] = [
		Vector3(-HALF, 0.0, 0.0), Vector3(HALF, 0.0, 0.0), Vector3(HALF, h, 0.0), Vector3(-HALF, h, 0.0),
	]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.add_vertex(quad[i])
