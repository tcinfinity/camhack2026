class_name TargetMarkers
extends Node3D
## Where and when each shot lands (CB-003 §4.2), like the command markers: a
## cyan ring on the ground with a second ring closing onto it as the countdown
## runs out (a strip down the lane for a beam), labelled through the HUD. Also
## the fainter aim marker for the shot not fired yet. Owner: WS-2.

const CYAN := Color("6fe3e8")
const LIFT := 0.08
const CLOSE_FROM := 2.6        # outer ring scale at the start of the countdown
const BEAM_LENGTH := 60.0
const MIN_RADIUS := 0.8

## Size of the box the HUD brackets, big enough for it to show the label.
const LABEL_BOX := {"size": Vector3(2.4, 1.2, 2.4)}

## (shot position) -> where to draw it, for a target that moves with the craft.
var place := Callable()
## Stand the rings up to face the camera, for a target that is not on the ground.
var upright := false

var _shots := {}                # shot number -> {node, ring, handle}
var _aim: Node3D
var _aim_weapon := ""
var _aim_handle := 0


func _exit_tree() -> void:
	for n: int in _shots:
		HUD.untrack(_shots[n]["handle"])
	HUD.untrack(_aim_handle)


## Shows where `weapon_id` would land if fired now, and how long that takes.
func set_aim(weapon_id: String, target: Vector3) -> void:
	if weapon_id != _aim_weapon:
		_aim_weapon = weapon_id
		HUD.untrack(_aim_handle)
		if _aim != null:
			_aim.free()
		_aim = _build(Combat.weapon(weapon_id), 0.35)
		_aim_handle = HUD.track(_aim, "info", "", LABEL_BOX)
	var marker: Dictionary = Combat.target_marker(weapon_id, target)
	_aim.position = _at(marker["pos"])
	HUD.update_track(_aim_handle, "AIM · LANDS IN %.1f s" % marker["eta"])


## Takes the aim marker down (nothing left to aim at).
func clear_aim() -> void:
	HUD.untrack(_aim_handle)
	if _aim != null:
		_aim.free()
		_aim = null
	_aim_weapon = ""


## Call once per frame.
func update() -> void:
	var live := {}
	for shot: Dictionary in Combat.pending_shots():
		var n: int = shot["shot"]
		var w: Weapon = Combat.weapon(shot["weapon"])
		var left := maxf(shot["shown_at"] - Link.now, 0.0)
		live[n] = true
		if not _shots.has(n):
			var node := _build(w, 0.95)
			var closing := ring(maxf(w.aoe, MIN_RADIUS), 0.08, 0.8)
			node.add_child(closing)
			_shots[n] = {"node": node, "ring": closing, "handle": HUD.track(node, "info", "", LABEL_BOX)}
		var view: Dictionary = _shots[n]
		(view["node"] as Node3D).position = _at(shot["pos"])
		var share := clampf(left / maxf(Combat.lead_time(w.id), 0.001), 0.0, 1.0)
		(view["ring"] as Node3D).scale = Vector3.ONE * lerpf(1.0, CLOSE_FROM, share)
		HUD.update_track(view["handle"], "%s · %.1f s" % [w.name.to_upper(), left])
	for n: int in _shots.keys():
		if not live.has(n):
			HUD.untrack(_shots[n]["handle"])
			_shots[n]["node"].queue_free()
			_shots.erase(n)


## A landed shot stays marked until the feed shows the hit (with a delayed
## feed, that is after the craft has resolved it).
func count() -> int:
	return _shots.size()


func _at(pos: Vector3) -> Vector3:
	return (place.call(pos) if place.is_valid() else pos) + Vector3.UP * LIFT


func _build(w: Weapon, alpha: float) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	if upright:
		node.rotation.x = PI * 0.5
	var radius := maxf(w.aoe, MIN_RADIUS)
	node.add_child(ring(radius, 0.18, alpha))
	node.add_child(part(box(Vector3(0.22, 0.04, 0.22)), alpha))
	if w.beam:
		var strip := part(box(Vector3(radius * 0.5, 0.02, BEAM_LENGTH)), alpha * 0.45)
		node.add_child(strip)
	return node


static func ring(radius: float, width: float, alpha: float) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - width
	torus.outer_radius = radius
	torus.rings = 32
	torus.ring_segments = 4
	var mesh := part(torus, alpha)
	mesh.scale.y = 0.2
	return mesh


static func box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func part(mesh: Mesh, alpha: float, color := CYAN) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true
	mat.albedo_color = Color(color, alpha)
	return ArtKit.part(mesh, mat)
