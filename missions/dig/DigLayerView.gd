extends Control
## The deep dig's map (CB-005 §4 and §7, docs/design/13): one layer from above, as
## Earth last heard it. It is given a DigState.survey(), which holds mapped tiles
## only, so it cannot show more. Owner: C.
##
## Drawn in three passes: the tiles, the fog over them (dig_fog.gdshader and the
## vignette), and on top the rover, the ping ring, the preview path and the notes.

const Palette := preload("res://missions/dig/DigPalette.gd")
const FOG := preload("res://missions/dig/dig_fog.gdshader")
const VIGNETTE := preload("res://missions/dig/dig_vignette.gdshader")
const TILE := 40.0
const FOG_MARGIN := 2  # tiles of haze beyond the layer
const DISCOVERY_S := 6.0
## The map's centre on a 1600 x 900 screen: right of the layer stack, left of the panel.
const CENTRE := Vector2(740.0, 440.0)

var survey := {}
var title := ""  # drawn only when there is no HUD chrome to draw it
var news_head := ""   # the latest event, "" once it has had its time
var discovery := ""   # a mineral just found for the first time, "" after its time
var path: Array[Vector2i] = []  # where the program or the commands will take the rover
## Where the rover probably is by now; drawn only when the map is delayed.
var estimate := Vector2i(-1, -1)

var _tiles := Control.new()
var _fog := ColorRect.new()
var _vignette := ColorRect.new()
var _marks := Control.new()
var _time := 0.0
var _news_sub := ""
var _news_color := HudStyle.TEXT
var _news_left := 0.0
var _discovery_left := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog.material = _material(FOG)
	_fog.material.set_shader_parameter("haze", Palette.HAZE)
	_fog.material.set_shader_parameter("margin", float(FOG_MARGIN))
	_vignette.material = _material(VIGNETTE)
	for child: Control in [_tiles, _fog, _vignette, _marks]:
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(child)
	_tiles.draw.connect(_draw_tiles)
	_marks.draw.connect(_draw_marks)
	resized.connect(_layout)


## A new picture (DigState.survey()).
func show_survey(picture: Dictionary) -> void:
	survey = picture
	_fog.material.set_shader_parameter("steps", ImageTexture.create_from_image(survey["fog"]))
	_fog.material.set_shader_parameter("grid", Vector2(survey["size"]))
	set_path(path)
	_layout()
	_tiles.queue_redraw()


## The preview path, cut at the first tile the map does not have.
func set_path(cells: Array) -> void:
	var known: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if not survey.get("tiles", {}).has(cell):
			break
		known.append(cell)
	path = known
	_marks.queue_redraw()


## What just happened, said over the map. kind: a HUD kind.
func show_news(head: String, sub: String, kind: String, seconds: float) -> void:
	news_head = head
	_news_sub = sub
	_news_color = HudStyle.kind_color(kind)
	_news_left = seconds


## A mineral found for the first time: a card over the map.
func discover(resource: String) -> void:
	discovery = resource
	_discovery_left = DISCOVERY_S


## The layer's grid on screen.
func map_rect() -> Rect2:
	var dims := Vector2(survey.get("size", Tuning.DIG_LAYER_SIZE)) * TILE
	var centre := CENTRE + (size - Vector2(1600, 900)) * 0.5
	return Rect2((centre - dims * 0.5).round(), dims)


func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(map_rect().position + Vector2(cell) * TILE, Vector2(TILE, TILE))


func cell_center(cell: Vector2i) -> Vector2:
	return cell_rect(cell).get_center()


func _process(delta: float) -> void:
	_news_left -= delta
	if _news_left <= 0.0:
		news_head = ""
	_discovery_left -= delta
	if _discovery_left <= 0.0:
		discovery = ""
	_time += delta
	_marks.queue_redraw()  # the ping ring moves


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND)
	# A slightly lighter centre.
	var centre := map_rect().get_center()
	for i in 12:
		draw_circle(centre, 620.0 - i * 40.0, Color(Palette.BACKGROUND_CENTRE, 0.09))


func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("background", Palette.BACKGROUND)
	return material


func _layout() -> void:
	var map := map_rect()
	var margin := Vector2(FOG_MARGIN, FOG_MARGIN) * TILE
	_fog.position = map.position - margin
	_fog.size = map.size + margin * 2.0
	_vignette.position = _fog.position - margin
	_vignette.size = _fog.size + margin * 2.0
	queue_redraw()
	_tiles.queue_redraw()
	_marks.queue_redraw()


# --- Tiles --------------------------------------------------------------------------

func _draw_tiles() -> void:
	for cell: Vector2i in survey.get("tiles", {}):
		var tile: Dictionary = survey["tiles"][cell]
		var r := cell_rect(cell)
		match str(tile["kind"]):
			"open":
				_draw_open(r, cell, tile["dug"])
			"shaft":
				_draw_shaft(r)
			"basalt":
				_draw_basalt(r)
			"bedrock":
				_tiles.draw_rect(r, Palette.BEDROCK)
			var kind:
				_draw_rock(r, cell, kind)
				if kind == "gas":
					_draw_gas(r.get_center())
				elif kind == "unstable":
					_draw_cracks(r, tile["braced"])
		if tile.has("ore"):
			_draw_ore(r.get_center(), tile["ore"]["res"])


## A fixed number per tile, so rock is not flat and does not shimmer.
static func _grain(cell: Vector2i) -> int:
	return posmod(cell.x * 73 + cell.y * 151 + cell.x * cell.y * 31, 97)


## Raised: a lit top-left edge, a dark bottom-right one.
func _draw_rock(r: Rect2, cell: Vector2i, kind: String) -> void:
	var base: Color = Palette.ROCK[_grain(cell) % Palette.ROCK.size()]
	base *= Palette.ROCK_TINT.get(kind, Color.WHITE)
	# A faint warm light from the top left.
	var lit := base.blend(Palette.ROCK_HIGHLIGHT)
	_tiles.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
		Vector2(r.position.x, r.end.y)]), PackedColorArray([lit, base, base.darkened(0.12), base]))
	_tiles.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Palette.LIT_EDGE)
	_tiles.draw_rect(Rect2(r.position, Vector2(1, r.size.y)), Palette.LIT_EDGE)
	_tiles.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), Palette.DARK_EDGE)
	_tiles.draw_rect(Rect2(r.end.x - 1, r.position.y, 1, r.size.y), Palette.DARK_EDGE)


## Dug in: dark floor with a shadow under the wall above and to the left.
func _draw_open(r: Rect2, cell: Vector2i, dug: bool) -> void:
	_tiles.draw_rect(r, Palette.TUNNEL if dug else Palette.CAVE[_grain(cell) % Palette.CAVE.size()])
	for step in 3:
		var shade := Color(Palette.INNER_SHADOW, Palette.INNER_SHADOW.a * (1.0 - step / 3.0))
		if _walled(cell + Vector2i.UP):
			_tiles.draw_rect(Rect2(r.position.x, r.position.y + step * 2, r.size.x, 2), shade)
		if _walled(cell + Vector2i.LEFT):
			_tiles.draw_rect(Rect2(r.position.x + step * 2, r.position.y, 2, r.size.y), shade)


func _walled(cell: Vector2i) -> bool:
	return survey["tiles"].get(cell, {}).get("kind", "") not in ["", "open", "shaft"]


func _draw_basalt(r: Rect2) -> void:
	_tiles.draw_rect(r, Palette.BASALT)
	for i in range(1, 8):
		var d := i * r.size.x * 0.25
		var a := Vector2(minf(d, r.size.x), maxf(d - r.size.x, 0.0))
		_tiles.draw_line(r.position + a, r.position + Vector2(a.y, a.x), Palette.BASALT_HATCH, 3.0)
	_tiles.draw_rect(r, Palette.DARK_EDGE, false, 1.0)


func _draw_shaft(r: Rect2) -> void:
	var c := r.get_center()
	_tiles.draw_rect(r, Palette.SHAFT_TILE)
	for i in 4:
		_tiles.draw_circle(c, 18.0 - i * 3.0, Color(Palette.SHAFT, 0.05))
	_tiles.draw_rect(r.grow(-0.5), Color(Palette.SHAFT, 0.7), false, 1.0)
	_tiles.draw_arc(c, 11.0, 0.0, TAU, 32, Palette.SHAFT, 2.0, true)
	_tiles.draw_circle(c, 4.0, Palette.SHAFT)


func _draw_ore(c: Vector2, res: String) -> void:
	var col: Color = Palette.ORE.get(res, Palette.ROVER)
	match res:
		"iron":
			_tiles.draw_rect(Rect2(c + Vector2(-8, -7), Vector2(7, 7)), col)
			_tiles.draw_rect(Rect2(c + Vector2(1, 1), Vector2(7, 7)), col)
		"ice":
			var box := StyleBoxFlat.new()
			box.bg_color = col
			box.set_corner_radius_all(3)
			_tiles.draw_style_box(box, Rect2(c - Vector2(6.5, 6.5), Vector2(13, 13)))
		_:
			for i in 3:
				_tiles.draw_circle(c, 15.0 - i * 3.5, Color(col, 0.08))
			_tiles.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(8, 0),
				c + Vector2(0, 8), c + Vector2(-8, 0)]), col)


func _draw_gas(c: Vector2) -> void:
	for i in 3:
		_tiles.draw_circle(c, 18.0 - i * 4.0, Color(Palette.GAS, 0.07))
	for i in 8:
		_tiles.draw_arc(c, 12.0, i * TAU / 8.0, (i + 0.6) * TAU / 8.0, 6, Palette.GAS, 1.5, true)
	_tiles.draw_circle(c, 3.0, Palette.GAS)


func _draw_cracks(r: Rect2, braced: bool) -> void:
	var o := r.position
	_tiles.draw_polyline(PackedVector2Array([o + Vector2(7, 32), o + Vector2(19, 22), o + Vector2(33, 9)]),
		Palette.UNSTABLE, 2.0, true)
	_tiles.draw_line(o + Vector2(19, 22), o + Vector2(30, 28), Palette.UNSTABLE, 1.0, true)
	if braced:
		for x: float in [6.0, 34.0]:
			_tiles.draw_line(o + Vector2(x, 4), o + Vector2(x, 36), Palette.ROVER, 2.0)
		_tiles.draw_line(o + Vector2(6, 8), o + Vector2(34, 8), Palette.ROVER, 2.0)


# --- The rover and the notes -----------------------------------------------------

func _draw_marks() -> void:
	if survey.is_empty():
		return
	_draw_notes()
	var rover := cell_center(survey["rover"])
	# The sonar's reach, with a fainter ring going out to it at each ping.
	var reach := (Tuning.DIG_SONAR_RADIUS + 0.4) * TILE
	_marks.draw_arc(rover, reach, 0.0, TAU, 96, Color(Palette.SHAFT, 0.22), 1.0, true)
	var out := fmod(_time, Tuning.SONAR_PING_INTERVAL) / 1.2
	if out < 1.0:
		_marks.draw_arc(rover, reach * out, 0.0, TAU, 96, Color(Palette.SHAFT, 0.4 * (1.0 - out)), 1.5, true)
	for i in range(1, path.size()):
		_marks.draw_dashed_line(cell_center(path[i - 1]), cell_center(path[i]), Palette.SHAFT, 2.0, 6.0)
		_marks.draw_circle(cell_center(path[i]), 3.5, Palette.SHAFT)
	_draw_rover(rover, survey["heading"])
	_draw_messages()
	if Tuning.FEED_DELAY > 0.0 and estimate != survey["rover"] and survey["tiles"].has(estimate):
		var r := cell_rect(estimate).grow(-2.0)
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			_marks.draw_dashed_line(corners[i], corners[(i + 1) % 4], HudStyle.AMBER, 1.5, 4.0)
		_text(r.position + Vector2(-4, -8), "T−%.1fs" % Tuning.FEED_DELAY, 13, HudStyle.AMBER, "caps_bold")


func _draw_rover(c: Vector2, heading: int) -> void:
	for i in 3:
		_marks.draw_circle(c, 24.0 - i * 4.0, Color(Palette.ROVER, 0.05))
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.ROVER
	box.set_corner_radius_all(6)
	_marks.draw_style_box(box, Rect2(c - Vector2(15, 15), Vector2(30, 30)))
	var f := Vector2(DigState.DIRS[heading])
	var side := f.orthogonal()
	_marks.draw_colored_polygon(PackedVector2Array([c + f * 8.0, c - f * 5.0 + side * 8.0,
		c - f * 5.0 - side * 8.0]), Palette.ROVER_MARK)


## The title (without the HUD's), the news under it and the discovery card.
func _draw_messages() -> void:
	var map := map_rect()
	var left := map.position.x
	if title != "":
		_text(Vector2(left, 60), title, 20, HudStyle.TEXT, "caps", HORIZONTAL_ALIGNMENT_CENTER, map.size.x)
	if news_head != "":
		_text(Vector2(left, 120), news_head, 18, _news_color, "caps_bold", HORIZONTAL_ALIGNMENT_CENTER, map.size.x)
		_text(Vector2(left, 140), _news_sub, 15, HudStyle.TEXT, "label", HORIZONTAL_ALIGNMENT_CENTER, map.size.x)
	if discovery == "":
		return
	var col := ResourceIcon.color(discovery)
	var card := Rect2(map.get_center() - Vector2(190, 200), Vector2(380, 108))
	_marks.draw_rect(card, Color(Palette.BACKGROUND, 0.94))
	_marks.draw_rect(card, col, false, 2.0)
	ResourceIcon.paint(_marks, discovery, Rect2(card.position + Vector2(24, 22), Vector2(64, 64)))
	var x := card.position.x + 110.0
	_text(Vector2(x, card.position.y + 38.0), "NEW MINERAL", 14, HudStyle.TEXT_DIM, "caps_bold")
	_text(Vector2(x, card.position.y + 74.0), str(Economy.NAMES[discovery]).to_upper(), 30, col, "bold")
	_text(Vector2(x, card.position.y + 96.0), "first sample aboard", 14, HudStyle.TEXT, "label")


## Names what the map has found: the gas, the basalt, unstable rock and a cave.
func _draw_notes() -> void:
	var found := {}  # kind -> mapped cells
	for cell: Vector2i in survey["tiles"]:
		var tile: Dictionary = survey["tiles"][cell]
		var kind: String = tile["kind"]
		if kind == "open" and not tile["dug"]:
			kind = "cave"
		found.get_or_add(kind, []).append(cell)
	if found.has("gas"):
		var box := _bounds(found["gas"]).grow(6.0)
		_corners(box, Palette.GAS)
		_note(Vector2(box.get_center().x, box.end.y + 18), "GAS POCKET", "Explodes if drilled", Palette.GAS, true)
	if found.has("basalt"):
		var box := _bounds(found["basalt"])
		_note(Vector2(box.position.x - 8, box.position.y - 28), "BASALT", "Needs Drill Mk II", Palette.GAS)
	if found.has("unstable"):
		var box := _bounds(found["unstable"])
		_note(Vector2(box.end.x + 8, box.position.y + 14), "UNSTABLE", "Brace or avoid", Palette.UNSTABLE)
	if found.has("cave"):
		var box := _bounds(found["cave"])
		_text(Vector2(box.position.x, box.position.y - 10), "NATURAL CAVE", 14, HudStyle.TEXT_DIM, "caps")


func _bounds(cells: Array) -> Rect2:
	var box := cell_rect(cells[0])
	for cell: Vector2i in cells:
		box = box.merge(cell_rect(cell))
	return box


func _corners(box: Rect2, color: Color) -> void:
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		var at := box.position + box.size * corner
		var inward := Vector2.ONE - corner * 2.0
		_marks.draw_line(at, at + Vector2(14.0 * inward.x, 0), color, 2.0)
		_marks.draw_line(at, at + Vector2(0, 14.0 * inward.y), color, 2.0)


func _note(at: Vector2, head: String, sub: String, color: Color, centred := false) -> void:
	var shift := Vector2(-80, 0) if centred else Vector2.ZERO
	var align := HORIZONTAL_ALIGNMENT_CENTER if centred else HORIZONTAL_ALIGNMENT_LEFT
	_text(at + shift, head, 14, color, "caps_bold", align, 160.0 if centred else -1.0)
	_text(at + shift + Vector2(0, 17), sub, 15, HudStyle.TEXT, "label", align, 160.0 if centred else -1.0)


func _text(at: Vector2, text: String, font_size: int, color: Color, kind: String,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font := HudStyle.font(kind, font_size)
	_marks.draw_string_outline(font, at, text, align, width, font_size, 5, HudStyle.SHADOW)
	_marks.draw_string(font, at, text, align, width, font_size, color)
