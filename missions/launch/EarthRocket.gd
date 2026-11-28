class_name EarthRocket
extends Node3D
## The full-size rocket of the Earth launch (Mk IV close-up, so smooth and
## glossy; art/rocket.tscn stays the small one of the tutorial). y = 0 is the
## engine plane, about 42 m to the tip. Owner: E.
##
## Two groups so a later stage separation can part them: first_stage (0..23 m)
## and upper (23 m up).

const RADIUS := 2.0
const HEIGHT := 42.0
const STAGE_AT := 23.0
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

	# First stage: engines, thrust section, tank, grid fins.
	var bell := EarthFx.lathe(PackedVector2Array([Vector2(0.68, -0.2), Vector2(0.5, 0.4),
		Vector2(0.34, 0.9), Vector2(0.3, 1.3)]), 20)
	for i in 5:
		var at := Vector3.ZERO if i == 0 else Vector3(cos(TAU * i / 4.0), 0.0, sin(TAU * i / 4.0)) * 1.22
		first_stage.add_child(ArtKit.part(bell, steel, at))
	first_stage.add_child(ArtKit.part(ArtKit.cylinder(RADIUS * 1.03, 1.8, 40), dark, Vector3(0, 2.0, 0)))
	first_stage.add_child(ArtKit.part(ArtKit.cylinder(RADIUS, 18.0, 40), paint, Vector3(0, 11.9, 0)))
	first_stage.add_child(ArtKit.part(ArtKit.cylinder(RADIUS * 1.01, 0.35, 40), stripe, Vector3(0, 18.4, 0)))
	first_stage.add_child(ArtKit.part(ArtKit.cylinder(RADIUS * 1.012, 2.2, 40), dark, Vector3(0, 22.0, 0)))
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

	# Upper stage and fairing.
	upper.add_child(ArtKit.part(ArtKit.cylinder(RADIUS, 8.6, 40), paint, Vector3(0, 27.4, 0)))
	upper.add_child(ArtKit.part(ArtKit.cylinder(RADIUS * 1.01, 0.25, 40), dark, Vector3(0, 31.6, 0)))
	var fairing := PackedVector2Array([Vector2(RADIUS, 31.7), Vector2(2.4, 32.6), Vector2(2.4, 35.4)])
	for i in range(1, 11):
		var s := i / 10.0
		fairing.append(Vector2(maxf(2.4 * sqrt(1.0 - s * s), 0.03), 35.4 + 6.6 * s))
	upper.add_child(ArtKit.part(EarthFx.lathe(fairing, 40), paint))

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
