extends "res://tests/TestCase.gd"
## One distinct icon per resource, and the store strips that carry them.

const ALL: Array[String] = ["iron", "ice", "lumenite", "vantrium", "areite",
		"solite", "water", "propellant", "echo_shard"]


func test_every_resource_has_its_own_icon_that_stays_in_its_box() -> void:
	var outlines := {}
	var colors := {}
	for id: String in ALL:
		var facets: Array = ResourceIcon.facets(id)
		check(facets.size() >= 3, "%s is faceted" % id)
		for f: Array in facets:
			check(Geometry2D.triangulate_polygon(f[1]).size() > 0, "%s facet can be drawn" % id)
			for p: Vector2 in f[1]:
				check(Rect2(0, 0, 1.001, 1.001).has_point(p), "%s inside the box: %s" % [id, p])
		outlines[str(facets.map(func(f: Array) -> PackedVector2Array: return f[1]))] = true
		colors[ResourceIcon.color(id)] = true
	check_eq(outlines.size(), ALL.size(), "distinct shapes")
	check_eq(colors.size(), ALL.size(), "distinct colours")


func test_make_gives_a_square_control_of_that_size() -> void:
	var icon := ResourceIcon.make("ice", 24)
	check_eq(icon.custom_minimum_size, Vector2(24, 24), "size")
	icon.free()


func test_a_strip_shows_an_icon_and_amount_per_resource() -> void:
	var strip := ResourceStrip.new()
	strip.show_stock({"iron": 31, "ice": 0, "lumenite": 4, "areite": 2})
	check_eq(strip.icons().size(), Economy.RESOURCES.size(), "one each")
	for part: String in ["Iron 31", "Ice 0", "Lumenite 4", "Areite 2", "Solite 0"]:
		check(part in strip.text, "%s in %s" % [part, strip.text])
	strip.show_stock({"iron": 1})
	check_eq(strip.icons().size(), Economy.RESOURCES.size(), "redrawn, not appended")
	strip.free()
