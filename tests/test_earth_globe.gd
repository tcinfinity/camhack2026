extends "res://tests/TestCase.gd"
## The Earth below the Earth launch reads as Earth: the land is where it should
## be, and the side facing the departing camera is in daylight.


func test_land_and_ocean_are_where_they_are_on_earth() -> void:
	var map := EarthMap.image()
	for place: Array in [["Sahara", 23, 10], ["Congo", 0, 22], ["Amazon", -5, -62],
			["Great Plains", 42, -100], ["Siberia", 62, 100], ["India", 22, 79],
			["Australia", -25, 134], ["France", 47, 2], ["Antarctica", -82, 30]]:
		check(_at(map, place[1], place[2]).r > 0.5, "%s is land" % place[0])
	for place: Array in [["mid Atlantic", 25, -40], ["South Atlantic", -25, -15],
			["Pacific", 0, -140], ["Indian Ocean", -25, 80], ["Mediterranean", 35, 18],
			["Gulf of Mexico", 25, -90], ["Arctic", 84, 0]]:
		check(_at(map, place[1], place[2]).r < 0.5, "%s is water" % place[0])
	check(_at(map, 23, 10).g > 0.5 and _at(map, 0, 22).g < 0.5, "desert and forest differ")


func test_africa_faces_the_departing_camera_in_daylight() -> void:
	var basis := EarthMap.globe_basis(EarthOrbitWorld.SUN_DIR.normalized())
	var africa := basis * EarthMap.direction(EarthMap.FACING.x, EarthMap.FACING.y)
	check(africa.y > 0.8, "turned towards the camera above (%.2f)" % africa.y)
	check(africa.dot(EarthOrbitWorld.SUN_DIR.normalized()) > 0.4, "and lit")
	var north := basis * Vector3.UP
	check(north.x > 0.5, "north up the screen")
	check_near(basis.determinant(), 1.0, 0.001, "a rotation, not a mirror")


func _at(map: Image, lat: float, lon: float) -> Color:
	return map.get_pixel(int((lon + 180.0) / 360.0 * map.get_width()),
		int((90.0 - lat) / 180.0 * map.get_height()))
