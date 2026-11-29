class_name EchoView
extends Node3D
## Draws the encounter: the Hurler on the ridge, its rocks with their shadows,
## rolling boulders, trench grooves, and the HUD brackets with countdowns.
## Rocks and boulders are drawn live, like the Run's falling rocks. Owner: WS-5.

const SHADOW := preload("res://art/shadow.tscn")
const ECHO_BODY := Color("1d1a26")
const ECHO_GLOW := Color("ff5b8f")
const TRENCH := Color("1a0f0c")
const HURLER_SIDE_M := -13.0   # left of the road
const HURLER_AHEAD_M := 34.0
const HURLER_HEIGHT_M := 4.5   # the ridge it stands on
const BOULDER_RADIUS := 1.35
const ROCK_ARC_M := 7.0
const KNOTS := 14

## What to say under its name about firing ("FIRE NOW"); "" when unarmed.
var cue := ""

var _flash: MeshInstance3D
var _flash_until := 0.0
var _arms: Array[Node3D] = []
var _level: RunLevel
var _hurler: EchoHurler
var _body: Node3D
var _body_track := -1
var _attacks := {}             # hazard id -> {h, node, shadow, track}
var _grooves := {}             # trench index -> node
var _dug: Node3D
var _shown_d := 0.0


func setup(level: RunLevel, hurler: EchoHurler) -> void:
	_level = level
	_hurler = hurler
	_body = _make_hurler()
	_body.visible = false
	add_child(_body)
	_flash = ArtKit.part(ArtKit.sphere(1.1, 2.2), ArtKit.material(Color("ffd27a"), 0.4, 0.0, 3.0))
	_flash.visible = false
	add_child(_flash)
	_dug = _groove(Tuning.ECHO_TRENCH_LENGTH_M * 0.5)
	_dug.visible = false
	add_child(_dug)


func on_warned(h: Dictionary) -> void:
	var boulder: bool = h["type"] == "boulder"
	var node := Node3D.new()
	node.add_child(ArtKit.part(ArtKit.sphere(BOULDER_RADIUS if boulder else 0.9,
		(BOULDER_RADIUS if boulder else 0.9) * 2.0, 18),
		ArtKit.material(ArtKit.BOULDER, 0.9, 0.0, 0.0, 0.3)))
	for i in KNOTS:   # glowing Echo knots: it rolls visibly and is not a road rock
		var lump := ArtKit.part(ArtKit.sphere(0.24, 0.48, 10),
			ArtKit.material(ECHO_GLOW, 0.5, 0.0, 1.8))
		var y := 1.0 - 2.0 * (i + 0.5) / KNOTS   # spread evenly over the ball
		var ring := sqrt(1.0 - y * y)
		lump.position = Vector3(cos(i * 2.4) * ring, y, sin(i * 2.4) * ring) \
			* (BOULDER_RADIUS if boulder else 0.9) * 0.97
		node.add_child(lump)
	add_child(node)
	var shadow: Node3D = null
	if not boulder:
		shadow = SHADOW.instantiate()
		add_child(shadow)
	var track := HUD.track(node if boulder else shadow, "hazard", "INCOMING",
		{"size": Vector3(2.6, 2.6, 2.6) if boulder else Vector3(2.4, 0.4, 2.4)})
	_attacks[h["id"]] = {"h": h, "node": node, "shadow": shadow, "track": track}


func on_struck(h: Dictionary) -> void:
	_drop(h["id"])


## Where shots are drawn: the chest of the figure on screen.
func chest() -> Vector3:
	return _body.position + Vector3(0.0, 1.9, 0.0)


## A shot landed on it; small and brief when the armour turned it.
func on_hit(weak: bool) -> void:
	_flash.scale = Vector3.ONE * (1.4 if weak else 0.5)
	_flash_until = Link.now + 0.25


func on_ended() -> void:
	_flash.visible = false
	for id: int in _attacks.keys():
		_drop(id)
	_body.visible = false
	_dug.visible = false
	if _body_track >= 0:
		HUD.untrack(_body_track)
		_body_track = -1


func update(shown: Dictionary) -> void:
	_shown_d = float(shown.get("distance", 0.0))
	_draw_trenches()
	_flash.visible = Link.now < _flash_until
	_flash.position = chest() + Vector3(0.6, 0.0, 0.9)
	if not _hurler.active:
		return
	var at := _shown_d + HURLER_AHEAD_M
	_body.visible = true
	_body.position = Vector3(HURLER_SIDE_M + sin(Link.now * 0.7) * 1.5,
		_level.height_at(at) + HURLER_HEIGHT_M, -at)
	# Arms up while its armour is open, as the feed shows it.
	var reared := _hurler.damageable.is_open(Link.now - Tuning.FEED_DELAY)
	for i in _arms.size():
		_arms[i].rotation.z = (i * 2.0 - 1.0) * (2.5 if reared else 0.35)
		_arms[i].position.y = 3.2 if reared else 1.9
	var label := "ECHO HURLER · ARMOUR %d" % ceili(_hurler.damageable.hp)
	if cue != "":
		label += " · " + cue
	if _body_track < 0:
		_body_track = HUD.track(_body, "hazard", label, {"size": Vector3(2.4, 3.4, 2.0)})
	HUD.update_track(_body_track, label)
	for id: int in _attacks:
		_draw_attack(_attacks[id])
	var x := float((shown.get("position", Vector3.ZERO) as Vector3).x)
	_dug.visible = _hurler.shovel.is_dug(Link.now)
	if _dug.visible:
		_place(_dug, x, _shown_d)


func _draw_attack(a: Dictionary) -> void:
	var h: Dictionary = a["h"]
	var node: Node3D = a["node"]
	var left := maxf(float(h["strike_at"]) - (Link.now - Tuning.FEED_DELAY), 0.0)
	var x := RunRover.lane_x(int(h["lane"]))
	if h["type"] == "boulder":
		var d := _shown_d + Tuning.ECHO_BOULDER_ROLL_MPS * left
		node.position = Vector3(x, _level.height_at(d) + BOULDER_RADIUS, -d)
		node.rotation.x = left * Tuning.ECHO_BOULDER_ROLL_MPS / BOULDER_RADIUS
	else:
		var spot := float(h["at"])
		var ground := Vector3(x, _level.height_at(spot), -spot)
		(a["shadow"] as Node3D).position = ground + Vector3(0.0, 0.12, 0.0)
		var k := 1.0 - clampf(left / float(h["lead"]), 0.0, 1.0)
		node.position = _body.position.lerp(ground, k) \
			+ Vector3(0.0, 4.0 * ROCK_ARC_M * k * (1.0 - k), 0.0)
		node.rotation = Vector3(k * 5.0, k * 3.0, 0.0)
	HUD.update_track(a["track"], "%s · LANE %d · %.1f s"
		% ["BOULDER" if h["type"] == "boulder" else "IMPACT", int(h["lane"]) + 1, left])


func _draw_trenches() -> void:
	for i in _hurler.trenches.size():
		var t: Dictionary = _hurler.trenches[i]
		var ahead: float = t["at"] - _shown_d
		var near: bool = ahead < Tuning.RUN_ITEM_DRAW_AHEAD_M and ahead + float(t["length"]) > -10.0
		if near and not _grooves.has(i):
			var groove := _groove(t["length"])
			add_child(groove)
			_place(groove, RunRover.lane_x(t["lane"]), t["at"] + t["length"] * 0.5)
			_grooves[i] = groove
		elif not near and _grooves.has(i):
			_grooves[i].queue_free()
			_grooves.erase(i)


## A dark slot in the road with a lit lip, so it reads as a hole, not a rock.
func _groove(length: float) -> Node3D:
	var root := Node3D.new()
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = TRENCH
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(Tuning.RUN_LANE_WIDTH * 0.8, 0.06, length)
	root.add_child(ArtKit.part(floor_box, dark))
	var lip := ArtKit.material(Color("c98a5c"), 0.9)
	for side: float in [-1.0, 1.0]:
		var edge := ArtKit.rounded_box(Vector3(0.28, 0.3, length), 0.1)
		root.add_child(ArtKit.part(edge, lip, Vector3(side * Tuning.RUN_LANE_WIDTH * 0.43, 0.08, 0.0)))
	return root


func _place(node: Node3D, x: float, d: float) -> void:
	node.position = Vector3(x, RunTerrain.height(_level, x, d) + 0.08, -d)
	node.rotation.x = atan(_level.slope_at(d))


## A tall dark figure with long arms and one glowing eye, on a rock outcrop.
func _make_hurler() -> Node3D:
	var root := Node3D.new()
	var skin := ArtKit.material(ECHO_BODY, 0.6, 0.3, 0.0, 0.6)
	var rock := ArtKit.material(ArtKit.BOULDER, 0.95)
	root.add_child(ArtKit.part(ArtKit.cylinder(2.6, HURLER_HEIGHT_M, 9), rock,
		Vector3(0.0, -HURLER_HEIGHT_M * 0.5, 0.0)))
	root.add_child(ArtKit.part(ArtKit.sphere(0.75, 2.4), skin, Vector3(0.0, 1.9, 0.0)))
	root.add_child(ArtKit.part(ArtKit.sphere(0.45, 0.9), skin, Vector3(0.0, 3.35, 0.0)))
	root.add_child(ArtKit.part(ArtKit.sphere(0.17, 0.34, 10),
		ArtKit.material(ECHO_GLOW, 0.4, 0.0, 2.5), Vector3(0.3, 3.4, 0.33)))
	for side: float in [-1.0, 1.0]:
		var arm := ArtKit.part(ArtKit.rounded_box(Vector3(0.28, 2.3, 0.28), 0.13), skin,
			Vector3(side * 1.0, 1.9, 0.0))
		arm.rotation.z = side * 0.35
		root.add_child(arm)
		_arms.append(arm)
		root.add_child(ArtKit.part(ArtKit.rounded_box(Vector3(0.38, 1.3, 0.38), 0.17), skin,
			Vector3(side * 0.4, 0.5, 0.0)))
	return root


func _drop(id: int) -> void:
	if not _attacks.has(id):
		return
	var a: Dictionary = _attacks[id]
	HUD.untrack(a["track"])
	a["node"].queue_free()
	if a["shadow"] != null:
		a["shadow"].queue_free()
	_attacks.erase(id)


func _exit_tree() -> void:
	on_ended()
