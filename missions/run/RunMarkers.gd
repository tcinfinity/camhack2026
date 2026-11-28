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
## Link.landing_distance(v) = 2 * v * delay ahead of the displayed rover; queued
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
		view.position = Vector3(land["x"], level.height_at(d) + LIFT, -d)
		view.rotation.x = atan(level.slope_at(d))
		var fade := clampf((d - shown) / Tuning.RUN_MARKER_FADE_M, 0.0, 1.0)
		(view.material_override as StandardMaterial3D).albedo_color.a = fade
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


func _on_command_sent(entry: Dictionary) -> void:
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


## Chevrons standing on the road, leaning back towards the camera so they read
## at 320x180. Pointing up on screen means forward.
func _mesh_for(type: String) -> Mesh:
	if _meshes.has(type):
		return _meshes[type]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	match type:
		"slow_down":
			_chevron(st, Vector2.DOWN, 0.0)
		"lane_left":
			_chevron(st, Vector2.LEFT, 0.0)
		"lane_right":
			_chevron(st, Vector2.RIGHT, 0.0)
		"jump":
			_chevron(st, Vector2.UP, -0.3)
			_chevron(st, Vector2.UP, 0.3)
		_:
			_chevron(st, Vector2.UP, 0.0)
	var mesh := st.commit()
	_meshes[type] = mesh
	return mesh


## One chevron pointing along `dir` (screen-style: UP is +y), shifted by `offset`
## along dir. Drawn in a plane that leans back by MARKER_LEAN from upright.
func _chevron(st: SurfaceTool, dir: Vector2, offset: float) -> void:
	const HALF_WIDTH := 0.8
	const DEPTH := 0.6
	const THICK := 0.35
	const CENTRE := 0.75      # height of the chevron's centre above the road
	dir = Vector2(dir.x, -dir.y)  # Vector2.UP is (0, -1); flip to +y
	var side := Vector2(-dir.y, dir.x)
	var tip := dir * (DEPTH * 0.5 + offset)
	var arms: Array[Vector2] = [
		tip - dir * DEPTH + side * HALF_WIDTH, tip - dir * DEPTH - side * HALF_WIDTH,
	]
	var lean := Basis(Vector3.RIGHT, -Tuning.RUN_MARKER_LEAN)
	for arm in arms:
		var quad: Array[Vector2] = [tip, arm, arm - dir * THICK, tip - dir * THICK]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(lean * Vector3(quad[i].x, quad[i].y + CENTRE, 0.0))
