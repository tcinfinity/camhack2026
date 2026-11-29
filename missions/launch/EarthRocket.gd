class_name EarthRocket
extends Node3D
## The full-size rocket of the Earth launch (Mk IV close-up, so smooth and
## glossy; art/rocket.tscn stays the small one of the tutorial). y = 0 is the
## engine plane, about 42 m to the tip. Owner: E.
##
## Two groups so stage separation can part them: first_stage (0..23 m, ending in
## the hollow interstage) and upper (23 m up, with its engine tucked inside it).

const RADIUS := 2.0
const HEIGHT := 42.0
const STAGE_AT := 23.0
const UPPER_NOZZLE_Y := 21.4      # exit of the second stage's engine
const INTERSTAGE := Vector2(20.9, 23.1)
## Attitude thruster pods (height up the rocket) on each stage, four apiece.
const RCS_UPPER_Y := 24.1
const RCS_FIRST_Y := 19.9
const RCS_ANGLE := PI * 0.25 + 0.3
const WHITE := Color("e8e6e1")
const BLACK := Color("1b1c20")
const STEEL := Color("6f7480")
const ORANGE := Color("d8662c")

var first_stage := Node3D.new()
var upper := Node3D.new()


func _init() -> void:
	add_child(first_stage)
	add_child(upper)
	var paint := ArtKit.material(WHITE, 0.32, 0.15)
	var dark := ArtKit.material(BLACK, 0.55, 0.2)
	var steel := ArtKit.material(STEEL, 0.38, 0.85)
	var stripe := ArtKit.material(ORANGE, 0.4, 0.1)

	# First stage: engines, thrust section, tank, interstage, grid fins.
	var throat := ArtKit.material(Color("5a3a2c"), 0.5, 0.7)
	for i in 5:
		var at := Vector3.ZERO if i == 0 else Vector3(cos(TAU * i / 4.0), 0.0, sin(TAU * i / 4.0)) * 1.22
		_bell(first_stage, at, [Vector2(0.68, -0.2), Vector2(0.5, 0.4), Vector2(0.34, 0.9),
			Vector2(0.3, 1.3)], steel, throat)
	first_stage.add_child(ArtKit.part(ArtKit.cylinder(RADIUS * 1.03, 1.8, 40), dark, Vector3(0, 2.0, 0)))
	_ring(first_stage, steel, RADIUS * 1.03, 1.1)
	first_stage.add_child(ArtKit.part(ArtKit.cylinder(RADIUS, 18.0, 40), paint, Vector3(0, 11.9, 0)))
	first_stage.add_child(ArtKit.part(ArtKit.cylinder(RADIUS * 1.01, 0.35, 40), stripe, Vector3(0, 18.4, 0)))
	_interstage(dark, steel)
	for y: float in [5.6, 8.8, 15.2]:
		_ring(first_stage, steel, RADIUS, y)
	_ring(first_stage, dark, RADIUS, 2.95)
	_raceway(first_stage, dark, 3.2, 18.0)
	_rcs_pods(first_stage, steel, dark, RCS_FIRST_Y)
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var dir := Vector3(cos(a), 0.0, sin(a))
		var fin := ArtKit.part(ArtKit.rounded_box(Vector3(1.4, 1.2, 0.16), 0.05), steel,
			dir * (RADIUS + 0.75) + Vector3(0, 21.4, 0))
		fin.rotation.y = -a
		first_stage.add_child(fin)
		var strake := ArtKit.part(ArtKit.rounded_box(Vector3(1.0, 3.4, 0.22), 0.08), dark,
			dir * (RADIUS + 0.4) + Vector3(0, 3.0, 0))
		strake.rotation.y = -a
		first_stage.add_child(strake)

	# Upper stage: engine, thrust bulkhead, tank, then the fairing and nose cap.
	var nozzle := ArtKit.material(Color("8a7a6a"), 0.35, 0.9)
	_bell(upper, Vector3.ZERO, [Vector2(1.15, UPPER_NOZZLE_Y), Vector2(0.85, UPPER_NOZZLE_Y + 0.6),
		Vector2(0.45, UPPER_NOZZLE_Y + 1.7)], nozzle, throat)
	upper.add_child(ArtKit.part(ArtKit.cylinder(RADIUS * 0.96, 0.3, 40),
		ArtKit.material(Color("33353b"), 0.6, 0.4), Vector3(0, 23.15, 0)))
	for i in 3:   # propellant spheres around the engine mount
		var a := TAU * i / 3.0 + 0.5
		upper.add_child(ArtKit.part(ArtKit.sphere(0.32, 0.64), steel,
			Vector3(cos(a) * 1.35, 23.0, sin(a) * 1.35)))
	upper.add_child(ArtKit.part(ArtKit.cylinder(RADIUS, 8.6, 40), paint, Vector3(0, 27.4, 0)))
	upper.add_child(ArtKit.part(ArtKit.cylinder(RADIUS * 1.01, 0.25, 40), dark, Vector3(0, 31.6, 0)))
	for y: float in [23.2, 26.2, 29.0]:
		_ring(upper, steel, RADIUS, y)
	_raceway(upper, dark, 23.5, 31.2)
	_rcs_pods(upper, steel, dark, RCS_UPPER_Y)
	var fairing := PackedVector2Array([Vector2(RADIUS, 31.7), Vector2(2.4, 32.6), Vector2(2.4, 35.4)])
	for i in range(1, 11):
		var s := i / 10.0
		fairing.append(Vector2(maxf(2.4 * sqrt(1.0 - s * s), 0.03), 35.4 + 6.6 * s))
	upper.add_child(ArtKit.part(EarthFx.lathe(fairing, 40), paint))
	for y: float in [32.65, 35.4]:
		_ring(upper, steel, 2.4, y)
	# The line where the two fairing halves join, and the dark nose cap.
	for turn: float in [0.0, PI]:
		var seam := ArtKit.part(ArtKit.rounded_box(Vector3(0.07, 2.8, 0.07), 0.02), dark,
			Vector3(cos(turn), 0.0, sin(turn)) * 2.4 + Vector3(0, 34.0, 0))
		upper.add_child(seam)
	var cap := PackedVector2Array()
	for i in range(7, 11):
		var s := i / 10.0
		cap.append(Vector2(2.4 * sqrt(1.0 - s * s) + 0.015, 35.4 + 6.6 * s))
	cap.append(Vector2(0.0, 42.05))
	upper.add_child(ArtKit.part(EarthFx.lathe(cap, 40), dark))

	var name_label := Label3D.new()
	name_label.text = "LAST SIGNAL"
	name_label.font = HudStyle.font("cond_bold")
	name_label.font_size = 256
	name_label.pixel_size = 0.006
	name_label.modulate = BLACK
	name_label.outline_size = 0
	name_label.shaded = true
	name_label.double_sided = false
	name_label.position = Vector3(0, 11.0, RADIUS + 0.03)
	name_label.rotation.z = PI * 0.5
	first_stage.add_child(name_label)


## An engine bell seen from outside and in: `profile` runs up from the exit to
## the throat, which is closed.
func _bell(parent: Node3D, at: Vector3, profile: Array, outside: Material,
		inside: StandardMaterial3D) -> void:
	var outer := PackedVector2Array(profile)
	var inner := PackedVector2Array()
	for p in outer:
		inner.append(Vector2(p.x - 0.04, p.y))
	parent.add_child(ArtKit.part(EarthFx.lathe(outer, 28), outside, at))
	var lining := inside.duplicate() as StandardMaterial3D
	lining.cull_mode = BaseMaterial3D.CULL_FRONT
	parent.add_child(ArtKit.part(EarthFx.lathe(inner, 28), lining, at))
	var exit := outer[0]
	_ring(parent, outside, exit.x - 0.02, exit.y, 0.04, at)
	var throat := outer[outer.size() - 1]
	parent.add_child(ArtKit.part(ArtKit.cylinder(throat.x, 0.08, 20), inside,
		at + Vector3(0, throat.y, 0)))


## The open collar between the stages: outer skin, inner wall, a rim at the top
## and the first stage's tank dome at the bottom.
func _interstage(skin: Material, rim: Material) -> void:
	var length := INTERSTAGE.y - INTERSTAGE.x
	var out := RADIUS * 1.012
	var outer := PackedVector2Array([Vector2(out, INTERSTAGE.x), Vector2(out, INTERSTAGE.y)])
	first_stage.add_child(ArtKit.part(EarthFx.lathe(outer, 40), skin))
	var liner := ArtKit.material(Color("4a4c55"), 0.7, 0.4)
	liner.cull_mode = BaseMaterial3D.CULL_FRONT
	first_stage.add_child(ArtKit.part(EarthFx.lathe(PackedVector2Array([
		Vector2(out - 0.09, INTERSTAGE.x), Vector2(out - 0.09, INTERSTAGE.y)]), 40), liner))
	_ring(first_stage, rim, out - 0.05, INTERSTAGE.x + length, 0.05)
	var dome := PackedVector2Array()
	for i in 7:
		var a := PI * 0.5 * i / 6.0
		dome.append(Vector2(maxf(cos(a) * (out - 0.09), 0.0), INTERSTAGE.x + sin(a) * 0.4))
	first_stage.add_child(ArtKit.part(EarthFx.lathe(dome, 40), ArtKit.material(Color("9a9ca4"), 0.45, 0.7)))
	for i in 8:   # stiffeners on the outside
		var a := TAU * i / 8.0
		var rib := ArtKit.part(ArtKit.rounded_box(Vector3(0.08, length - 0.2, 0.12), 0.03), rim,
			Vector3(cos(a), 0.0, sin(a)) * out + Vector3(0, INTERSTAGE.x + length * 0.5, 0))
		rib.rotation.y = -a
		first_stage.add_child(rib)


## A raised band (a weld line, a flange) around the body at height `y`.
func _ring(parent: Node3D, mat: Material, radius: float, y: float, thickness := 0.025,
		at := Vector3.ZERO) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	mesh.rings = 40
	mesh.ring_segments = 8
	parent.add_child(ArtKit.part(mesh, mat, at + Vector3(0, y, 0)))


## Cable duct up the side.
func _raceway(parent: Node3D, mat: Material, from: float, to: float) -> void:
	var a := PI * 0.75
	var duct := ArtKit.part(ArtKit.rounded_box(Vector3(0.12, to - from, 0.3), 0.05), mat,
		Vector3(cos(a), 0.0, sin(a)) * (RADIUS + 0.03) + Vector3(0, (from + to) * 0.5, 0))
	duct.rotation.y = -a
	parent.add_child(duct)


## Four cold-gas thruster pods, each with its nozzles.
func _rcs_pods(parent: Node3D, body: Material, nozzle: Material, y: float) -> void:
	for i in 4:
		var a := TAU * i / 4.0 + RCS_ANGLE
		var pod := Node3D.new()
		pod.position = Vector3(cos(a), 0.0, sin(a)) * (RADIUS + 0.07) + Vector3(0, y, 0)
		pod.rotation.y = -a
		pod.add_child(ArtKit.part(ArtKit.rounded_box(Vector3(0.22, 0.55, 0.42), 0.08), body))
		for side: float in [-1.0, 1.0]:
			var jet := ArtKit.part(ArtKit.cone(0.05, 0.09, 0.13, 10), nozzle,
				Vector3(0.04, 0.0, side * 0.26))
			jet.rotation.x = PI * 0.5 * side
			pod.add_child(jet)
			var axial := ArtKit.part(ArtKit.cone(0.05, 0.09, 0.13, 10), nozzle,
				Vector3(0.04, side * 0.33, 0.0))
			axial.rotation.x = PI if side < 0.0 else 0.0
			pod.add_child(axial)
		parent.add_child(pod)
