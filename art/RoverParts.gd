class_name RoverParts
extends RefCounted
## The bolt-on parts RoverDressing hangs on art/rover.tscn, one builder per name
## used in a data "preview" entry. Each returns a Node3D in the rover's space
## (faces -Z, deck top about y = 1.2).

const NAMES: Array[String] = ["patches", "armour", "light_bar", "cargo_bins", "scoop",
		"battery_pack", "sensor_mast", "camera_mk2", "recall_thrusters", "cannon", "turret",
		"lance", "ice_tyres", "probe_rack", "sonar_puck", "brace_struts", "cooling_fins", "buoy"]

const BODY := ArtKit.ROVER
const DARK := Color("2c3346")
const METAL := Color("8e939c")
const GUN := Color("4a505e")
const RUST := Color("8a4b2a")
const HAZARD := Color("ffb547")
const CHARGE := Color("6dff9a")
const CYAN := Color("66e0eb")
const VIOLET := Color("9a5cff")
const FLAME := Color("ff8a3d")
const ICE := Color("bfe6ff")
const GLASS := Color("10161f")


static func build(part: String, rover: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = part
	match part:
		"patches":
			for at: Vector3 in [Vector3(-0.75, 0.9, 0.5), Vector3(0.75, 0.8, -0.2), Vector3(0.75, 0.95, 0.7)]:
				_box(root, Vector3(0.03, 0.26, 0.34), at, _mat(RUST, 0.95)).rotation.x = 0.2
				_box(root, Vector3(0.04, 0.04, 0.04), at + Vector3(0, 0.09, 0.12), _mat(METAL, 0.6, 0.5))
			_box(root, Vector3(0.4, 0.03, 0.34), Vector3(-0.42, 1.235, 0.75), _mat(RUST, 0.95)).rotation.y = 0.3
		"armour":
			var plate := _mat(GUN, 0.4, 0.6)
			for side: float in [-1.0, 1.0]:
				for z: float in [-0.68, 0.0, 0.68]:
					_box(root, Vector3(0.07, 0.36, 0.6), Vector3(side * 0.79, 0.88, z), plate)
					_box(root, Vector3(0.02, 0.05, 0.4), Vector3(side * 0.832, 0.99, z), _mat(HAZARD, 0.5, 0.0, 0.3))
			for x: float in [-0.55, 0.55]:
				_box(root, Vector3(0.08, 0.3, 0.1), Vector3(x, 0.66, -1.36), plate)
			_box(root, Vector3(1.5, 0.1, 0.1), Vector3(0, 0.76, -1.38), plate)
		"light_bar":
			for x: float in [-0.68, 0.68]:
				_box(root, Vector3(0.06, 0.6, 0.06), Vector3(x, 1.5, 1.02), _mat(METAL, 0.35, 0.7))
			_box(root, Vector3(1.42, 0.08, 0.08), Vector3(0, 1.82, 1.02), _mat(DARK, 0.5, 0.2))
			for x: float in [-0.45, -0.15, 0.15, 0.45]:
				_box(root, Vector3(0.18, 0.1, 0.06), Vector3(x, 1.89, 1.02), _mat(Color("fff0d2"), 0.3, 0.0, 2.4))
		"cargo_bins":
			var bin := _mat(Color("7d8698"), 0.5, 0.35)
			for side: float in [-1.0, 1.0]:
				var x := side * 0.98
				_box(root, Vector3(0.34, 0.26, 0.92), Vector3(x, 1.07, 0.5), bin)
				_box(root, Vector3(0.37, 0.05, 0.96), Vector3(x, 1.21, 0.5), _mat(DARK, 0.6, 0.2))
				_box(root, Vector3(0.02, 0.06, 0.8), Vector3(side * 1.16, 1.08, 0.5), _mat(HAZARD, 0.5, 0.0, 0.3))
				for i in 4:
					var ore := _box(root, Vector3.ONE * (0.12 + 0.02 * (i % 2)),
							Vector3(x, 1.27, 0.16 + 0.22 * i), _mat(Color("a85a34") if i % 2 == 0 else CYAN, 0.8,
							0.0, 0.0 if i % 2 == 0 else 0.6), 0.02)
					ore.rotation = Vector3(0.5 * i, 0.8 * i, 0.3)
		"scoop":
			var steel := _mat(Color("d6a13c"), 0.45, 0.4)
			for x: float in [-0.5, 0.5]:
				_box(root, Vector3(0.07, 0.07, 0.6), Vector3(x, 0.5, -1.36), _mat(METAL, 0.35, 0.7)).rotation.x = -0.4
			_box(root, Vector3(1.5, 0.05, 0.36), Vector3(0, 0.27, -1.7), steel).rotation.x = -0.12
			_box(root, Vector3(1.5, 0.27, 0.05), Vector3(0, 0.39, -1.52), steel).rotation.x = -0.2
			for x: float in [-0.75, 0.75]:
				_box(root, Vector3(0.05, 0.25, 0.36), Vector3(x, 0.37, -1.68), steel)
		"battery_pack":
			_box(root, Vector3(1.04, 0.42, 0.28), Vector3(0, 1.1, 1.28), _mat(DARK, 0.45, 0.3), 0.05)
			for i in 4:
				_box(root, Vector3(0.14, 0.26, 0.02), Vector3(-0.3 + 0.2 * i, 1.1, 1.425), _mat(CHARGE, 0.4, 0.0, 2.0))
			for x: float in [-0.38, 0.38]:
				_cyl(root, 0.05, 0.08, Vector3(x, 1.35, 1.28), _mat(HAZARD, 0.4, 0.7))
		"sensor_mast":
			var at := Vector3(-0.56, 0, 0.92)
			_cyl(root, 0.04, 1.2, at + Vector3(0, 1.8, 0), _mat(METAL, 0.35, 0.7))
			_cyl(root, 0.2, 0.1, at + Vector3(0, 2.42, 0), _mat(BODY, 0.4, 0.1, 0.1))
			_cyl(root, 0.205, 0.035, at + Vector3(0, 2.42, 0), _mat(CYAN, 0.4, 0.0, 2.5))
			_cyl(root, 0.08, 0.12, at + Vector3(0, 2.53, 0), _mat(DARK, 0.5, 0.2))
			for y: float in [1.95, 2.15]:
				_box(root, Vector3(0.46, 0.025, 0.025), at + Vector3(0, y, 0), _mat(METAL, 0.35, 0.7))
				for x: float in [-0.23, 0.23]:
					_box(root, Vector3(0.05, 0.1, 0.05), at + Vector3(x, y, 0), _mat(CYAN, 0.4, 0.0, 1.2))
		"camera_mk2":
			# a big long lens beside the head and a sun hood over the stereo pair
			var at := Vector3(-0.47, 2.18, -0.78)
			_box(root, Vector3(0.24, 0.24, 0.3), at, _mat(DARK, 0.45, 0.3), 0.06)
			_cyl(root, 0.11, 0.2, at + Vector3(0, 0, -0.22), _mat(METAL, 0.3, 0.8)).rotation.x = PI * 0.5
			_cyl(root, 0.095, 0.03, at + Vector3(0, 0, -0.325), _mat(CYAN, 0.1, 0.6, 1.6)).rotation.x = PI * 0.5
			_cyl(root, 0.06, 0.04, at + Vector3(0, 0, -0.33), _mat(GLASS, 0.05, 0.9)).rotation.x = PI * 0.5
			_box(root, Vector3(0.68, 0.03, 0.2), Vector3(0, 2.29, -0.92), _mat(HAZARD, 0.5, 0.2, 0.2))
		"recall_thrusters":
			for x: float in [-0.6, 0.6]:
				var nozzle := MeshInstance3D.new()
				nozzle.mesh = ArtKit.cone(0.17, 0.09, 0.34)
				nozzle.material_override = _mat(GUN, 0.35, 0.7)
				nozzle.position = Vector3(x, 0.66, 1.3)
				nozzle.rotation.x = -PI * 0.5  # the wide end faces back
				root.add_child(nozzle)
				_cyl(root, 0.12, 0.03, Vector3(x, 0.66, 1.475), _mat(FLAME, 0.4, 0.0, 3.0)).rotation.x = PI * 0.5
		"cannon":
			var base := Vector3(-0.42, 1.3, 0.18)
			_cyl(root, 0.24, 0.12, base, _mat(GUN, 0.4, 0.6))
			_box(root, Vector3(0.3, 0.2, 0.4), base + Vector3(0, 0.16, 0), _mat(BODY, 0.45, 0.2, 0.1), 0.07)
			_cyl(root, 0.06, 0.95, base + Vector3(0, 0.18, -0.64), _mat(GUN, 0.3, 0.75)).rotation.x = PI * 0.5
			_cyl(root, 0.09, 0.14, base + Vector3(0, 0.18, -1.14), _mat(DARK, 0.5, 0.4)).rotation.x = PI * 0.5
			_box(root, Vector3(0.31, 0.04, 0.1), base + Vector3(0, 0.18, 0.1), _mat(HAZARD, 0.5, 0.0, 0.5))
		"turret":
			var base := Vector3(0.46, 1.27, 0.8)
			_cyl(root, 0.2, 0.08, base, _mat(GUN, 0.4, 0.6))
			_ball(root, 0.17, base + Vector3(0, 0.15, 0), _mat(BODY, 0.4, 0.2, 0.1))
			for x: float in [-0.08, 0.08]:
				_cyl(root, 0.032, 0.46, base + Vector3(x, 0.18, -0.3), _mat(GUN, 0.3, 0.75)).rotation.x = PI * 0.5
			_ball(root, 0.035, base + Vector3(0, 0.3, -0.08), _mat(Color("ff4a4a"), 0.4, 0.0, 3.0))
		"lance":
			for z: float in [-0.2, 0.42]:
				_box(root, Vector3(0.08, 0.4, 0.1), Vector3(0.4, 1.42, z), _mat(GUN, 0.4, 0.6))
			_box(root, Vector3(0.14, 0.12, 1.4), Vector3(0.4, 1.66, -0.02), _mat(DARK, 0.35, 0.5))
			_box(root, Vector3(0.22, 0.2, 0.26), Vector3(0.4, 1.66, 0.62), _mat(BODY, 0.4, 0.2, 0.1), 0.06)
			for i in 5:
				_cyl(root, 0.12, 0.05, Vector3(0.4, 1.66, 0.3 - 0.23 * i), _mat(VIOLET, 0.3, 0.2, 1.0)).rotation.x = PI * 0.5
			_ball(root, 0.07, Vector3(0.4, 1.66, -0.8), _mat(VIOLET, 0.2, 0.0, 1.8))
		"ice_tyres":
			var band := _mat(ICE, 0.25, 0.3, 0.25)
			var stud := _mat(Color("e8eef5"), 0.25, 0.85)
			for child in rover.get_children():
				if not str(child.name).begins_with("Wheel"):
					continue
				var wheel: Vector3 = (child as Node3D).position
				var out := Vector3(signf(wheel.x) * 0.165, 0, 0)
				var ring := TorusMesh.new()
				ring.inner_radius = 0.31
				ring.outer_radius = 0.37
				_add(root, ring, band, wheel + out).rotation.z = PI * 0.5
				for i in 10:
					var b := Basis(Vector3.RIGHT, TAU * i / 10.0)
					var spike := MeshInstance3D.new()
					spike.mesh = ArtKit.cone(0.035, 0.004, 0.11, 8)
					spike.material_override = stud
					spike.transform = Transform3D(b, wheel + b * Vector3(signf(wheel.x) * 0.07, 0.43, 0))
					root.add_child(spike)
		"probe_rack":
			_box(root, Vector3(0.1, 0.1, 0.5), Vector3(-0.8, 0.96, -0.5), _mat(DARK, 0.5, 0.2))
			for i in 3:
				var at := Vector3(-0.86, 1.14, -0.66 + 0.16 * i)
				_cyl(root, 0.06, 0.42, at, _mat(BODY, 0.4, 0.3))
				_ball(root, 0.06, at + Vector3(0, 0.22, 0), _mat(CYAN, 0.4, 0.0, 1.8))
		"sonar_puck":
			var at := Vector3(-0.46, 1.24, -0.36)
			_cyl(root, 0.2, 0.1, at, _mat(HAZARD, 0.5, 0.3))
			_cyl(root, 0.15, 0.04, at + Vector3(0, 0.06, 0), _mat(DARK, 0.4, 0.4))
			_cyl(root, 0.09, 0.03, at + Vector3(0, 0.085, 0), _mat(HAZARD, 0.5, 0.3, 0.5))
			_ball(root, 0.04, at + Vector3(0, 0.11, 0), _mat(CYAN, 0.4, 0.0, 2.0))
		"brace_struts":
			var paint := _mat(Color("e0662f"), 0.5, 0.3)
			for y: float in [0.88, 0.99, 1.1]:
				_cyl(root, 0.045, 0.85, Vector3(0.87, y, -0.48), paint).rotation.x = PI * 0.5
			for z: float in [-0.72, -0.24]:
				_box(root, Vector3(0.13, 0.36, 0.07), Vector3(0.86, 0.99, z), _mat(DARK, 0.5, 0.2))
		"cooling_fins":
			_box(root, Vector3(0.34, 0.06, 0.52), Vector3(0, 1.26, 0.48), _mat(METAL, 0.35, 0.7))
			for i in 6:
				_box(root, Vector3(0.32, 0.2, 0.025), Vector3(0, 1.39, 0.26 + 0.088 * i),
						_mat(Color("5fb7ff"), 0.3, 0.6, 0.45))
		"buoy":
			var at := Vector3(0, 1.38, 0.98)
			_cyl(root, 0.1, 0.32, at, _mat(Color("e8eef5"), 0.4, 0.2))
			_cyl(root, 0.105, 0.07, at, _mat(Color("e0662f"), 0.5, 0.2))
			_cyl(root, 0.012, 0.22, at + Vector3(0, 0.26, 0), _mat(METAL, 0.35, 0.7))
			_ball(root, 0.05, at + Vector3(0, 0.39, 0), _mat(HAZARD, 0.4, 0.0, 3.0))
		_:
			push_warning("RoverParts: unknown part '%s'" % part)
	return root


static func _mat(color: Color, roughness: float, metallic := 0.0, emission := 0.0) -> StandardMaterial3D:
	# the same faint self-light and rim as the rover's body, for the low sun
	return ArtKit.material(color, roughness, metallic, maxf(emission, 0.05), 0.35)


static func _add(root: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := ArtKit.part(mesh, mat, at)
	root.add_child(mi)
	return mi


static func _box(root: Node3D, size: Vector3, at: Vector3, mat: Material, radius := 0.015) -> MeshInstance3D:
	return _add(root, ArtKit.rounded_box(size, radius), mat, at)


static func _cyl(root: Node3D, radius: float, height: float, at: Vector3, mat: Material) -> MeshInstance3D:
	return _add(root, ArtKit.cylinder(radius, height), mat, at)


static func _ball(root: Node3D, radius: float, at: Vector3, mat: Material) -> MeshInstance3D:
	return _add(root, ArtKit.sphere(radius, radius * 2.0), mat, at)
