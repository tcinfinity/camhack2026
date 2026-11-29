extends "res://tests/TestCase.gd"
## Eruption scenery: lobbed bombs leave the crater, land where told, and never
## by the road.


func test_lobbed_bombs_land_clear_of_the_road() -> void:
	for preset: String in ["cinder", "hell"]:
		for c: Dictionary in VolcanicScenery.cones(preset, 0.0, 3000.0):
			for at: Vector3 in VolcanicScenery.landings(c):
				var x: float = float(c["x"]) + at.x
				# 3 m covers the puddle's own reach
				check(signf(x) == signf(c["x"]) and absf(x) - 3.0 >= VolcanicScenery.ROAD_CLEAR_M,
					"%s cone at %.0f lands at x %.1f" % [preset, c["d"], x])


func test_the_arc_runs_from_the_crater_to_the_ground() -> void:
	var from := Vector3(0.0, 20.0, 0.0)
	var to := Vector3(18.0, 1.6, 4.0)
	check(CraterBombs.arc(from, to, 0.0).is_equal_approx(from), "starts at the crater")
	check(CraterBombs.arc(from, to, 1.0).is_equal_approx(to), "ends on the target")
	check(CraterBombs.arc(from, to, 0.5).y > 20.0, "goes up and over")


func test_a_cone_keeps_lobbing() -> void:
	var bombs := CraterBombs.new(Vector3(0, 20, 0), [Vector3(18, 1.6, 0)] as Array[Vector3])
	tree.root.add_child(bombs)
	var rock := bombs.get_child(0) as LavaRock
	var flights := 0
	var was := false
	for i in 400:
		bombs.advance(0.05)
		flights += int(rock.visible and not was)
		was = rock.visible
	check(flights >= 3, "thrown again and again: %d" % flights)
	bombs.free()
