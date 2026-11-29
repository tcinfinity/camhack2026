extends Node3D
## The rover (CB-001 §2): rounded light body #C7CCD6 with a warm rim light, dark
## solar deck, mast with camera head, glowing red tail light, six wheels on a
## rocker-bogie. Faces -Z; about 2.4 m wide and 2.6 m long.
##
## Built in _init so the parts exist as soon as the scene is instantiated: Run's
## predictor ghost restyles the DIRECT MeshInstance3D children straight away, so
## every part is a direct child (no nested nodes).
##
## Read from above (the Mining map) it is: a light front with the T-shaped camera
## head and the arm (the heading), a blue solar deck with a light frame at the
## back, and six wheels standing clear of the body on both sides.

const BODY := ArtKit.ROVER
const BODY_SHADE := Color("aab1bd")   # inset side panels, a step darker than the body
const DECK := Color("dfe2e8")
const TRIM := Color("2c3346")
const TYRE := Color("221e1d")
const HUB := Color("8e939c")
const GLASS := Color("10161f")
const TAIL := Color("ff4a4a")
const HEADLIGHT := Color("fff0d2")
const MARKING := Color("ffb547")
const CELL := Color("243766")
const CELL_SHEEN := Color("3c5a99")
const CELL_GAP := Color("9aaed6")

const WHEEL_X := 1.02
const WHEEL_R := 0.4
const WHEEL_Y := 0.4
const WHEEL_Z: Array[float] = [-0.9, 0.0, 0.9]
const STRUT_X := 0.82            # rocker-bogie beams, between body and wheels

static var _wheel_mesh: Mesh
static var _hub_mesh: Mesh
static var _cells: Texture2D


func _init() -> void:
	# a faint self-light stands in for fill light: the sun is behind the rover
	var body := ArtKit.material(BODY, 0.45, 0.1, 0.12, 0.6)
	var shade := ArtKit.material(BODY_SHADE, 0.55, 0.15, 0.08, 0.4)
	var trim := ArtKit.material(TRIM, 0.6, 0.2)
	var metal := ArtKit.material(HUB, 0.35, 0.7)
	var glass := ArtKit.material(GLASS, 0.08, 0.9)
	var deck := ArtKit.material(DECK, 0.5, 0.05, 0.0, 0.4)
	_build_body(body, shade, trim, deck, metal, glass)
	_build_mast(body, trim, metal, glass)
	_build_antennas(body, trim, metal)
	_build_arm(body, trim, metal)
	_build_suspension(body, trim, metal)
	var tyre := ArtKit.material(TYRE, 0.95)
	for side: float in [-1.0, 1.0]:
		for z: float in WHEEL_Z:
			_add("Wheel", _wheel(), tyre, Vector3(side * WHEEL_X, WHEEL_Y, z))
			_add("Hub", _hub(), metal, Vector3(side * WHEEL_X, WHEEL_Y, z))


# --- Body -------------------------------------------------------------------------

func _build_body(body: Material, shade: Material, trim: Material, deck: Material,
		metal: Material, glass: Material) -> void:
	_add("Chassis", ArtKit.rounded_box(Vector3(1.46, 0.52, 2.16), 0.12), body, Vector3(0, 0.86, 0))
	_add("Belly", ArtKit.rounded_box(Vector3(1.2, 0.14, 1.8), 0.05), trim, Vector3(0, 0.6, 0))
	# the seam all the way round between the lower hull and the upper bay
	_add("Trim", ArtKit.rounded_box(Vector3(1.49, 0.04, 2.19), 0.02), trim, Vector3(0, 0.98, 0))
	for side: float in [-1.0, 1.0]:
		var x := side * 0.735
		_add("SidePanel", ArtKit.rounded_box(Vector3(0.02, 0.2, 0.62), 0.01), shade, Vector3(x, 0.8, -0.38))
		_add("SidePanel", ArtKit.rounded_box(Vector3(0.02, 0.2, 0.62), 0.01), shade, Vector3(x, 0.8, 0.38))
		for z: float in [-0.74, 0.0, 0.74]:
			_add("Seam", ArtKit.rounded_box(Vector3(0.02, 0.36, 0.025), 0.005), trim, Vector3(x, 0.82, z))
		_add("Marking", ArtKit.rounded_box(Vector3(0.02, 0.05, 0.3), 0.01),
			ArtKit.material(MARKING, 0.5, 0.0, 0.35), Vector3(x, 1.06, -0.82))
		_add("Bolt", ArtKit.rounded_box(Vector3(0.02, 0.05, 0.05), 0.01), metal, Vector3(x, 1.06, 0.82))
	# deck: a light plate; the solar array covers its back two thirds
	_add("Deck", ArtKit.rounded_box(Vector3(1.6, 0.06, 2.24), 0.03), deck, Vector3(0, 1.15, 0))
	# two solar wings in metal frames either side of a light spine: from above the
	# spine runs nose to tail and gives the heading
	var cells := StandardMaterial3D.new()
	cells.albedo_texture = _cell_texture()
	cells.roughness = 0.3
	cells.metallic = 0.3
	var wing := PlaneMesh.new()
	wing.size = Vector2(0.6, 1.36)
	for side: float in [-1.0, 1.0]:
		_add("SolarFrame", ArtKit.rounded_box(Vector3(0.66, 0.04, 1.42), 0.02), metal,
			Vector3(side * 0.39, 1.2, 0.33))
		_add("SolarPanel", wing, cells, Vector3(side * 0.39, 1.222, 0.33))
	_add("Spine", ArtKit.rounded_box(Vector3(0.1, 0.06, 1.5), 0.02), deck, Vector3(0, 1.21, 0.3))
	# a warm light bar on the leading edge of the deck: the heading from above
	_add("StatusBar", ArtKit.rounded_box(Vector3(0.7, 0.03, 0.06), 0.01),
		ArtKit.material(HEADLIGHT, 0.4, 0.0, 1.6), Vector3(0, 1.19, -1.06))
	# front: bumper, two headlights, the hazard-camera pair
	_add("Bumper", ArtKit.rounded_box(Vector3(1.3, 0.14, 0.08), 0.03), trim, Vector3(0, 0.7, -1.09))
	var lamp := ArtKit.material(HEADLIGHT, 0.3, 0.0, 2.2)
	for side: float in [-1.0, 1.0]:
		_add("Headlight", ArtKit.rounded_box(Vector3(0.22, 0.07, 0.04), 0.02), lamp, Vector3(side * 0.47, 0.93, -1.09))
	_add("HazCam", ArtKit.rounded_box(Vector3(0.34, 0.09, 0.05), 0.02), trim, Vector3(0, 0.93, -1.09))
	for side: float in [-1.0, 1.0]:
		var lens := _add("HazLens", ArtKit.cylinder(0.025, 0.04, 12), glass, Vector3(side * 0.09, 0.93, -1.115))
		lens.rotation.x = PI * 0.5
	# back: the tail light, a vent grille and a tow eye
	_add("TailLight", ArtKit.rounded_box(Vector3(0.45, 0.13, 0.05), 0.03),
		ArtKit.material(TAIL, 0.4, 0.0, 3.0), Vector3(0.4, 0.8, 1.09))
	for i in 3:
		_add("Vent", ArtKit.rounded_box(Vector3(0.42, 0.03, 0.03), 0.01), trim,
			Vector3(-0.35, 0.74 + i * 0.07, 1.09))
	_add("TowEye", ArtKit.rounded_box(Vector3(0.16, 0.08, 0.06), 0.02), metal, Vector3(0, 0.62, 1.1))


# --- Mast and camera head ---------------------------------------------------------

func _build_mast(body: Material, trim: Material, metal: Material, glass: Material) -> void:
	const MZ := -0.72
	_add("MastBase", ArtKit.rounded_box(Vector3(0.24, 0.08, 0.24), 0.03), metal, Vector3(0, 1.21, MZ))
	_add("Mast", ArtKit.cylinder(0.055, 0.84, 12), body, Vector3(0, 1.66, MZ))
	_add("MastCollar", ArtKit.cylinder(0.075, 0.06, 12), metal, Vector3(0, 1.5, MZ))
	_rod("Cable", Vector3(0.08, 1.2, MZ + 0.02), Vector3(0.07, 2.0, MZ + 0.02), 0.014, trim)
	_add("MastJoint", ArtKit.sphere(0.085, 0.17, 12), metal, Vector3(0, 2.06, MZ))
	_add("Head", ArtKit.rounded_box(Vector3(0.72, 0.2, 0.28), 0.07), body, Vector3(0, 2.16, MZ))
	_add("HeadTop", ArtKit.rounded_box(Vector3(0.24, 0.08, 0.2), 0.03), body, Vector3(0.12, 2.29, MZ + 0.02))
	_add("HeadPlate", ArtKit.rounded_box(Vector3(0.62, 0.13, 0.02), 0.01), trim, Vector3(0, 2.16, MZ - 0.14))
	# two stereo cameras and a narrow one between them, glass in metal rings
	var lenses: Array[Vector3] = [Vector3(-0.21, 2.16, 0), Vector3(0.21, 2.16, 0), Vector3(0.02, 2.17, 0)]
	for i in lenses.size():
		var r := 0.05 if i < 2 else 0.032
		var at := lenses[i] + Vector3(0, 0, MZ - 0.15)
		var ring := _add("LensRing", ArtKit.cylinder(r + 0.015, 0.04, 14), metal, at)
		ring.rotation.x = PI * 0.5
		var lens := _add("Lens", ArtKit.cylinder(r, 0.05, 14), glass, at + Vector3(0, 0, -0.008))
		lens.rotation.x = PI * 0.5


# --- Antennas ---------------------------------------------------------------------

func _build_antennas(body: Material, trim: Material, metal: Material) -> void:
	# a flat hexagonal high-gain dish on a short post, front right
	_add("DishPost", ArtKit.cylinder(0.035, 0.2, 10), metal, Vector3(0.5, 1.28, -0.62))
	var dish := _add("Dish", ArtKit.cylinder(0.22, 0.035, 6), body, Vector3(0.5, 1.4, -0.62))
	dish.rotation = Vector3(0.45, 0.0, -0.35)
	var feed := _add("DishFeed", ArtKit.cylinder(0.04, 0.05, 10), trim, Vector3(0.5, 1.43, -0.62))
	feed.rotation = dish.rotation
	# a whip antenna, front left, with a small amber beacon
	_add("Whip", ArtKit.cylinder(0.012, 0.62, 6), trim, Vector3(-0.6, 1.49, -0.86))
	_add("Beacon", ArtKit.sphere(0.03, 0.06, 8), ArtKit.material(MARKING, 0.4, 0.0, 1.5), Vector3(-0.6, 1.81, -0.86))
	_add("WhipBase", ArtKit.cylinder(0.04, 0.05, 10), metal, Vector3(-0.6, 1.2, -0.86))


# --- Robotic arm, stowed across the front ----------------------------------------

func _build_arm(body: Material, trim: Material, metal: Material) -> void:
	var shoulder := Vector3(0.5, 0.86, -1.16)
	var elbow := Vector3(-0.32, 0.84, -1.2)
	var wrist := Vector3(-0.32, 0.66, -1.26)
	var hinge := _add("ArmShoulder", ArtKit.cylinder(0.07, 0.12, 12), metal, shoulder)
	hinge.rotation.x = PI * 0.5
	_beam("ArmUpper", shoulder, elbow, 0.08, body)
	_add("ArmElbow", ArtKit.sphere(0.065, 0.13, 12), metal, elbow)
	_beam("ArmFore", elbow, wrist, 0.07, body)
	_rod("ArmCable", shoulder + Vector3(0, 0.06, -0.03), elbow + Vector3(0, 0.06, -0.03), 0.012, trim)
	_add("ArmTurret", ArtKit.rounded_box(Vector3(0.2, 0.14, 0.18), 0.04), metal, wrist + Vector3(0, -0.06, 0))
	_add("Drill", ArtKit.cone(0.004, 0.045, 0.16, 10), metal, wrist + Vector3(0, -0.2, 0))
	_add("Scoop", ArtKit.rounded_box(Vector3(0.1, 0.06, 0.14), 0.02), trim, wrist + Vector3(0.14, -0.05, 0))


# --- Rocker-bogie -----------------------------------------------------------------

func _build_suspension(body: Material, trim: Material, metal: Material) -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * STRUT_X
		var pivot := Vector3(x, 0.9, -0.15)
		var front_top := Vector3(x, 0.78, WHEEL_Z[0])
		var bogie := Vector3(x, 0.66, 0.45)
		var mid_top := Vector3(x, 0.7, WHEEL_Z[1])
		var rear_top := Vector3(x, 0.74, WHEEL_Z[2])
		var joint := _add("RockerPivot", ArtKit.cylinder(0.09, 0.08, 14), metal, pivot)
		joint.rotation.z = PI * 0.5
		_beam("Rocker", pivot, front_top, 0.075, body)
		_beam("Rocker", pivot, bogie, 0.075, body)
		var bj := _add("BogiePivot", ArtKit.cylinder(0.07, 0.08, 12), metal, bogie)
		bj.rotation.z = PI * 0.5
		_beam("Bogie", bogie, mid_top, 0.065, body)
		_beam("Bogie", bogie, rear_top, 0.065, body)
		# legs down to the axles; the corner wheels steer, with a motor on top
		for top: Vector3 in [front_top, mid_top, rear_top]:
			_beam("Leg", top, Vector3(x, WHEEL_Y, top.z), 0.06, body)
			var axle := _add("Axle", ArtKit.cylinder(0.05, 0.16, 10), metal, Vector3(side * 0.93, WHEEL_Y, top.z))
			axle.rotation.z = PI * 0.5
		for top: Vector3 in [front_top, rear_top]:
			_add("SteerMotor", ArtKit.cylinder(0.065, 0.1, 12), trim, top + Vector3(0, 0.05, 0))
			_rod("Cable", Vector3(side * 0.74, 0.74, top.z * 0.75), top + Vector3(0, 0.08, 0), 0.013, trim)


# --- Helpers ----------------------------------------------------------------------

func _add(part_name: String, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := ArtKit.part(mesh, mat, pos)
	mi.name = part_name
	add_child(mi, true)
	return mi


## A square rounded beam from a to b.
func _beam(part_name: String, a: Vector3, b: Vector3, thickness: float, mat: Material) -> MeshInstance3D:
	var d := b - a
	var mesh := ArtKit.rounded_box(Vector3(thickness, thickness, d.length() + thickness), thickness * 0.4, 2)
	var mi := _add(part_name, mesh, mat, (a + b) * 0.5)
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.BACK
	mi.basis = Basis.looking_at(d, up)
	return mi


## A thin cylinder (cable, wire) from a to b.
func _rod(part_name: String, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var d := b - a
	var mi := _add(part_name, ArtKit.cylinder(radius, d.length(), 6), mat, (a + b) * 0.5)
	mi.basis = Basis(Quaternion(Vector3.UP, d.normalized()))
	return mi


## Tyre with grousers and the dark recess of the wheel face, axle along X. Shared.
static func _wheel() -> Mesh:
	if _wheel_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var to_x := Basis(Vector3.BACK, PI * 0.5)
		st.append_from(ArtKit.cylinder(WHEEL_R - 0.015, 0.3, 24), 0, Transform3D(to_x, Vector3.ZERO))
		st.append_from(ArtKit.cylinder(0.26, 0.32, 20), 0, Transform3D(to_x, Vector3.ZERO))
		var grouser := ArtKit.rounded_box(Vector3(0.3, 0.05, 0.07), 0.015, 2)
		for i in 18:
			var b := Basis(Vector3.RIGHT, TAU * i / 18.0)
			st.append_from(grouser, 0, Transform3D(b, b * Vector3(0, WHEEL_R - 0.01, 0)))
		_wheel_mesh = st.commit()
	return _wheel_mesh


## The metal of a wheel: rim ring, six spokes on each face and the hub cap. Shared.
static func _hub() -> Mesh:
	if _hub_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var to_x := Basis(Vector3.BACK, PI * 0.5)
		st.append_from(ArtKit.cylinder(0.3, 0.31, 24), 0, Transform3D(to_x, Vector3.ZERO))
		st.append_from(ArtKit.cylinder(0.085, 0.4, 14), 0, Transform3D(to_x, Vector3.ZERO))
		var spoke := ArtKit.rounded_box(Vector3(0.02, 0.2, 0.045), 0.008, 2)
		for face: float in [-1.0, 1.0]:
			for i in 6:
				var b := Basis(Vector3.RIGHT, TAU * i / 6.0)
				st.append_from(spoke, 0, Transform3D(b, b * Vector3(face * 0.17, 0.17, 0)))
		_hub_mesh = st.commit()
	return _hub_mesh


## Solar cells for one wing: 3 x 7 blue cells with a soft sheen, light gaps and bus bars.
static func _cell_texture() -> Texture2D:
	if _cells == null:
		const C := 16
		var img := Image.create_empty(3 * C, 7 * C, false, Image.FORMAT_RGB8)
		for y in img.get_height():
			for x in img.get_width():
				var cx := x % C
				var cy := y % C
				var col := CELL.lerp(CELL_SHEEN, clampf((cx + cy) / float(2 * C) * 0.9, 0.0, 1.0))
				if cx == 8:
					col = col.lerp(CELL_GAP, 0.35)   # bus bar
				if cx < 1 or cy < 1:
					col = CELL_GAP
				img.set_pixel(x, y, col)
		img.generate_mipmaps()
		_cells = ImageTexture.create_from_image(img)
	return _cells
