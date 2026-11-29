class_name EarthMap
extends RefCounted
## A coarse map of the Earth drawn from hand-entered outlines (nothing is
## downloaded): red = land, green = desert, blue = ice. Equirectangular,
## longitude -180 at the left, north at the top. earth_planet.gdshader roughens
## the coasts and colours it. Owner: E.

const SIZE := Vector2i(1024, 512)
## Latitude, longitude shown to the camera as it leaves for Mars.
const FACING := Vector2(14.0, -2.0)
const TILT := 0.42             # radians from straight up, towards the Sun

## Outlines as [lon, lat, lon, lat, ...].
const LAND: Array[Array] = [
	# North and Central America
	[-168, 66, -156, 71, -128, 70, -110, 68, -95, 69, -82, 68, -94, 60, -92, 57, -82, 55, -80, 51,
		-77, 56, -78, 62, -65, 60, -56, 52, -66, 50, -60, 46, -70, 43, -75, 38, -76, 35, -81, 31,
		-80, 25, -83, 29, -90, 30, -97, 27, -97, 22, -91, 19, -87, 21, -88, 16, -83, 15, -83, 9,
		-78, 9, -81, 7, -86, 11, -92, 14, -105, 20, -110, 24, -115, 30, -121, 35, -124, 40,
		-124, 48, -132, 55, -140, 60, -152, 60, -165, 55, -158, 59, -165, 61],
	# South America
	[-78, 9, -72, 12, -62, 10, -51, 5, -50, 0, -35, -5, -37, -13, -41, -22, -48, -26, -53, -34,
		-58, -38, -65, -42, -65, -47, -69, -52, -68, -55, -74, -52, -73, -42, -71, -30, -70, -18,
		-76, -14, -81, -6, -80, 1, -77, 4],
	# Africa
	[-6, 36, 10, 37, 11, 33, 20, 31, 25, 32, 32, 31, 34, 27, 39, 17, 43, 12, 51, 12, 48, 5, 40, -3,
		40, -11, 36, -19, 35, -24, 28, -33, 20, -35, 18, -32, 12, -17, 13, -9, 9, -1, 9, 4, -2, 5,
		-8, 4, -13, 9, -17, 14, -16, 21, -10, 30],
	# Europe and Asia
	[-9, 37, -9, 43, -2, 43, -1, 46, -5, 48, 2, 51, 8, 54, 8, 57, 11, 57, 11, 54, 20, 55, 24, 59,
		30, 60, 22, 60, 21, 63, 25, 66, 22, 66, 17, 62, 19, 60, 16, 56, 12, 56, 11, 59, 6, 58,
		5, 62, 14, 68, 25, 71, 41, 67, 33, 66, 37, 64, 44, 66, 55, 69, 69, 73, 80, 73, 105, 78,
		113, 74, 140, 73, 160, 70, 179, 69, 179, 65, 163, 60, 156, 51, 156, 57, 143, 59, 135, 55,
		141, 52, 140, 46, 130, 42, 129, 35, 126, 34, 125, 40, 121, 40, 118, 38, 122, 37, 120, 32,
		122, 29, 117, 23, 110, 21, 106, 20, 109, 12, 105, 9, 100, 13, 100, 8, 104, 1, 98, 8,
		97, 16, 92, 22, 86, 20, 80, 15, 78, 8, 73, 17, 72, 21, 67, 25, 57, 25, 50, 30, 48, 30,
		52, 24, 56, 26, 59, 23, 55, 17, 43, 13, 39, 21, 35, 28, 33, 30, 35, 36, 27, 37, 26, 40,
		23, 40, 23, 37, 20, 40, 14, 45, 12, 44, 18, 40, 16, 38, 12, 42, 9, 44, 3, 43, 0, 39,
		-2, 37, -6, 36],
	# Britain, Ireland, Iceland, Japan
	[-5, 50, 1, 51, 2, 53, -2, 56, -2, 58, -6, 58, -5, 54, -3, 53, -5, 52],
	[-10, 52, -6, 52, -6, 55, -9, 55],
	[-24, 65, -18, 66, -14, 65, -19, 63],
	[130, 31, 136, 34, 141, 35, 142, 40, 141, 42, 145, 44, 142, 45, 140, 41, 136, 37, 131, 34],
	# Greenland, Arctic islands, Madagascar
	[-45, 60, -40, 65, -22, 70, -18, 76, -20, 81, -35, 83, -60, 82, -72, 78, -58, 75, -54, 68],
	[-88, 74, -68, 71, -61, 66, -72, 63, -82, 70, -100, 72, -118, 72, -122, 76, -100, 78, -90, 82,
		-65, 82, -80, 76],
	[44, -25, 47, -25, 50, -16, 49, -12, 44, -17],
	# Indonesia, Borneo, New Guinea, Philippines
	[95, 5, 100, 2, 106, -3, 105, -6, 101, -3],
	[105, -6, 114, -7, 114, -9, 106, -8],
	[109, 1, 115, 5, 119, 5, 117, -3, 110, -3],
	[119, -1, 125, 1, 123, -5, 120, -5],
	[131, -1, 141, -3, 150, -10, 141, -9, 133, -4],
	[120, 18, 122, 18, 126, 7, 122, 7, 120, 14],
	# Australia, New Zealand
	[114, -22, 122, -18, 130, -12, 136, -12, 136, -15, 140, -17, 142, -11, 146, -19, 153, -26,
		150, -37, 140, -38, 135, -34, 129, -32, 115, -34],
	[173, -35, 178, -38, 175, -41, 172, -44, 167, -46, 171, -41],
	# Antarctica
	[-180, -78, -150, -76, -120, -73, -75, -72, -58, -63, -60, -75, -30, -77, 0, -70, 40, -69,
		90, -66, 135, -66, 170, -72, 180, -78, 180, -90, -180, -90],
]
const DESERT: Array[Array] = [
	[-16, 18, -10, 29, 10, 33, 32, 30, 37, 20, 30, 15, 0, 15],        # Sahara
	[35, 30, 44, 32, 56, 24, 52, 17, 43, 16],                          # Arabia
	[52, 34, 66, 26, 74, 28, 68, 40, 54, 45],                          # Iran to Turan
	[76, 38, 90, 46, 112, 45, 108, 39, 92, 37],                        # Gobi
	[116, -22, 128, -19, 140, -24, 140, -31, 124, -31, 115, -29],      # Australia
	[13, -18, 22, -21, 21, -28, 16, -29],                              # Namib, Kalahari
	[-118, 37, -108, 36, -103, 28, -112, 27],                          # south-west America
	[-71, -16, -68, -22, -70, -28, -72, -20],                          # Atacama
]
const ICE: Array[Array] = [
	[-55, 61, -24, 70, -20, 81, -40, 83, -60, 80, -58, 74, -50, 67],   # Greenland
	[-180, -68, 180, -68, 180, -90, -180, -90],
]

static var _image: Image
static var _texture: ImageTexture


static func image() -> Image:
	if _image == null:
		var data := PackedByteArray()
		data.resize(SIZE.x * SIZE.y * 3)
		var channels: Array = [LAND, DESERT, ICE]
		for channel in 3:
			for outline: Array in channels[channel]:
				_fill(data, outline, channel)
		_image = Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8, data)
	return _image


static func texture() -> ImageTexture:
	if _texture == null:
		_texture = ImageTexture.create_from_image(image())
	return _texture


## Where a latitude and longitude (degrees) are on the unit globe, matching the
## shader: north is +Y, longitude 0 is +Z, east of it +X.
static func direction(lat: float, lon: float) -> Vector3:
	var a := deg_to_rad(lat)
	var b := deg_to_rad(lon)
	return Vector3(cos(a) * sin(b), sin(a), cos(a) * cos(b))


## Turns the globe so FACING is up towards the camera, leaning to the Sun, with
## north towards +X (the top of the departing picture).
static func globe_basis(sun: Vector3) -> Basis:
	var level := Vector3(sun.x, 0.0, sun.z).normalized()
	var shown := (Vector3.UP * cos(TILT) + level * sin(TILT)).normalized()
	return _frame(shown, Vector3.RIGHT) * _frame(direction(FACING.x, FACING.y), Vector3.UP).inverse()


## An orthonormal frame: Y along `up`, Z as near `north` as it can be.
static func _frame(up: Vector3, north: Vector3) -> Basis:
	var z := (north - up * north.dot(up)).normalized()
	return Basis(up.cross(z), up, z)


## Scanline fill of one outline into one channel.
static func _fill(data: PackedByteArray, outline: Array, channel: int) -> void:
	var points := PackedVector2Array()
	for i in range(0, outline.size(), 2):
		points.append(Vector2((float(outline[i]) + 180.0) / 360.0 * SIZE.x,
			(90.0 - float(outline[i + 1])) / 180.0 * SIZE.y))
	for y in SIZE.y:
		var line := y + 0.5
		var crossings: Array[float] = []
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			if (a.y <= line) != (b.y <= line):
				crossings.append(a.x + (line - a.y) / (b.y - a.y) * (b.x - a.x))
		crossings.sort()
		for i in range(0, crossings.size() - 1, 2):
			for x in range(maxi(ceili(crossings[i] - 0.5), 0), mini(ceili(crossings[i + 1] - 0.5), SIZE.x)):
				data[(y * SIZE.x + x) * 3 + channel] = 255
