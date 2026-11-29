extends Control
## The layered dig's HUD chrome (CB-005 §7, docs/design/13 and 12): the mineshaft
## layer stack, the site and layer title, the Manual / Program tab header, the
## rover's numbers and the tile key. CB-001 style: no panels, text over the map.
## The link block and the objective are the shared HUD's (mode "dig_layers"), and
## the program editor stays the dig's: it goes in editor_rect().
## Fed only by apply() with the CONTRACTS §15 dig_hud_changed dictionary. Owner: D.

const Palette := preload("res://missions/dig/DigPalette.gd")
## All in the 1600 x 900 HUD space.
const STACK_X := 56.0
const STACK_TOP := 278.0
const STACK_ROW_Y: Array[float] = [304.0, 356.0, 425.0, 508.0, 626.0, 696.0]
const SHADOW_GAP := 53.0  # the radio-shadow line sits this far above its layer
const COLUMN_W := 348.0
const TABS_Y := 230.0
const EDITOR_TOP := 252.0
const ROVER_Y := 690.0
const KEY_Y := 780.0
const KEY_X := 340.0
const KEY_ROW_H := 30.0
const LOCKED := Color(0.84, 0.81, 0.78, 0.5)
## [label, swatch, colour]; "rock" takes the current layer's name.
const KEY_ITEMS := [
	["Shaft · lift", "shaft", Palette.SHAFT], ["Tunnel", "tile", Palette.TUNNEL],
	["Cave", "tile", Color("241519")], ["rock", "tile", Color("4b2a1d")],
	["Basalt · Mk II", "hatch", Palette.BASALT_HATCH], ["Lumenite", "diamond", Color("66e0eb")],
	["Iron", "iron", Color("e0a955")], ["Ice", "ice", Color("bfdcea")],
	["Gas", "gas", Palette.GAS], ["Unstable", "crack", Palette.UNSTABLE],
	["Unmapped", "dashed", HudStyle.SEGMENT_OFF]]

var state := {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func apply(new_state: Dictionary) -> void:
	state = new_state.duplicate(true)
	queue_redraw()


## The right-hand column between the tabs and the rover's numbers.
func editor_rect() -> Rect2:
	return Rect2(size.x - HudStyle.INSET - COLUMN_W, EDITOR_TOP, COLUMN_W, ROVER_Y - EDITOR_TOP - 12.0)


## The mineshaft stack, surface first: {head, lines, reason, locked, here}.
func layer_rows() -> Array:
	if state.is_empty():
		return []
	var current := int(state.get("layer", 0))
	var rows := [{"head": "SURFACE", "lines": ["Drill rig · bank pad"], "reason": "", "locked": false,
			"here": current == 0}]
	for layer: Dictionary in state.get("layers", []):
		var locked: bool = layer.get("locked", false)
		var lines := [str(layer.get("name", ""))]
		var explored := float(layer.get("explored", 0.0))
		if not locked and explored > 0.0:
			lines.append("Explored %d%%" % roundi(explored * 100.0))
		rows.append({"head": "L%d · −%s M" % [int(layer["id"]), _depth(layer.get("depth_m", 0))],
				"lines": lines, "reason": str(layer.get("reason", "")) if locked else "",
				"locked": locked, "here": current == int(layer["id"])})
	return rows


## The layer_rows() index the radio-shadow line sits above; -1 if no layer is that deep.
func shadow_row() -> int:
	var layers: Array = state.get("layers", [])
	for i in layers.size():
		var depth: Variant = layers[i].get("depth_m", 0)
		if float(depth[0] if depth is Array else depth) >= float(state.get("shadow_m", INF)):
			return i + 1
	return -1


## [the small site line, the large layer line].
func titles() -> Array:
	if state.is_empty():
		return ["", ""]
	var site := str(state.get("site_title", "")).to_upper()
	if site != "" and not site.begins_with("DEEP DIG"):
		site = "DEEP DIG · " + site
	var current := int(state.get("layer", 0))
	var layer_name := _layer_name(current)
	return [site, "SURFACE" if current == 0 else "LAYER %d · %s" % [current, layer_name.to_upper()]]


func tabs() -> Array:
	var program: bool = state.get("mode", "manual") == "program"
	return [{"text": "MANUAL", "active": not program},
			{"text": "PROGRAM · LOCKED" if state.get("program_locked", false) else "PROGRAM",
			"active": program}]


## The rover's numbers: {value, label, color}.
func stats() -> Array:
	var out := [
		{"value": "%d%%" % roundi(float(state.get("battery", 0.0)) * 100.0), "label": "BATTERY", "color": HudStyle.TEXT},
		{"value": "%d / %d" % [int(state.get("cargo", 0)), int(state.get("cargo_max", 0))], "label": "CARGO", "color": HudStyle.TEXT},
		{"value": "MK II" if int(state.get("drill_tier", 1)) >= 2 else "MK I", "label": "DRILL", "color": HudStyle.TEXT}]
	var counts: Dictionary = state.get("counts", {})
	for res: String in counts:
		if int(counts[res]) > 0:
			out.append({"value": str(int(counts[res])), "label": res.replace("_", " ").to_upper(),
					"color": Palette.ORE.get(res, HudStyle.TEXT)})
	return out


## The largest caps size, up to `size_at_most`, at which `content` fits `width`.
static func _fit(content: String, size_at_most: int, width: float) -> int:
	var font_size := size_at_most
	while font_size > 11 and HudStyle.font("caps_bold", font_size).get_string_size(content.to_upper(),
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	return font_size


## A number as it is; the data file's [top, bottom] as a range.
static func _depth(depth: Variant) -> String:
	if depth is Array:
		return "%d–%d" % [int(depth[0]), int(depth[1])]
	return str(int(depth))


## The layer's name without a second "· …" part, for the title and the key.
func _layer_name(id: int) -> String:
	for layer: Dictionary in state.get("layers", []):
		if int(layer["id"]) == id:
			return str(layer.get("name", "")).get_slice(" · ", 0)
	return ""


func _draw() -> void:
	if state.is_empty():
		return
	_draw_title()
	_draw_stack()
	_draw_column()
	_draw_key()


func _draw_title() -> void:
	var lines := titles()
	_text(Vector2(0.0, 58.0), lines[0], HudStyle.LABEL, HudStyle.TEXT_DIM, "caps", HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0.0, 94.0), lines[1], 36, HudStyle.TEXT, "caps_bold", HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_stack() -> void:
	var rows := layer_rows()
	_text(Vector2(STACK_X, STACK_TOP), "MINESHAFT · LAYERS", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps")
	var x := STACK_X + 7.0
	var count := mini(rows.size(), STACK_ROW_Y.size())
	var here := 0
	for i in count:
		if rows[i]["here"]:
			here = i
	# The shaft line: cyan down to the rover, grey below it.
	for i in count - 1:
		HudStyle.draw_rule(self, Vector2(x, STACK_ROW_Y[i] + 7.0), Vector2(x, STACK_ROW_Y[i + 1] - 7.0),
				Palette.SHAFT if i < here else HudStyle.SEGMENT_OFF, 2.0)
	for i in count:
		var row: Dictionary = rows[i]
		var y := STACK_ROW_Y[i]
		var ink := LOCKED if row["locked"] else HudStyle.TEXT
		if row["here"]:
			draw_circle(Vector2(x, y), 11.0, Color(Palette.SHAFT, 0.25))
			draw_circle(Vector2(x, y), 7.0, Palette.SHAFT)
		elif row["locked"]:
			draw_rect(Rect2(x - 6.0, y - 6.0, 12.0, 12.0), LOCKED, false, 1.5)
		else:
			draw_arc(Vector2(x, y), 6.0, 0.0, TAU, 24, HudStyle.TEXT, 1.5, true)
		var tx := STACK_X + 28.0
		_text(Vector2(tx, y + 4.0), row["head"], HudStyle.LABEL, Palette.SHAFT if row["here"] else ink, "caps_bold")
		var ly := y + 22.0
		for line: String in row["lines"]:
			_text(Vector2(tx, ly), line, HudStyle.SMALL, ink, "label")
			ly += 17.0
		if row["reason"] != "":
			_text(Vector2(tx, ly), row["reason"], HudStyle.SMALL, HudStyle.RED, "label")
		elif row["here"]:
			_text(Vector2(tx, ly - 2.0), "ROVER HERE", 14, Palette.SHAFT, "caps")
	var below := shadow_row()
	if below > 0 and below < count:
		var y := STACK_ROW_Y[below] - SHADOW_GAP
		draw_dashed_line(Vector2(STACK_X - 6.0, y), Vector2(STACK_X + 224.0, y), HudStyle.RED, 1.5, 4.0)
		_text(Vector2(STACK_X, y + 24.0), "RADIO SHADOW · −%d M" % int(state["shadow_m"]), 15, HudStyle.RED, "caps")


func _draw_column() -> void:
	var left := size.x - HudStyle.INSET - COLUMN_W
	var half := COLUMN_W * 0.5
	var header := tabs()
	for i in 2:
		var x := left + half * i
		var active: bool = header[i]["active"]
		var label_size := _fit(header[i]["text"], HudStyle.LABEL, half - 6.0)
		_text(Vector2(x, TABS_Y - 10.0), header[i]["text"], label_size,
				HudStyle.TEXT if active else LOCKED, "caps_bold", HORIZONTAL_ALIGNMENT_CENTER, half - 4.0)
		HudStyle.draw_rule(self, Vector2(x, TABS_Y + 6.0), Vector2(x + half - 4.0, TABS_Y + 6.0),
				Palette.SHAFT if active else HudStyle.SEGMENT_OFF, 2.0)
	_text(Vector2(left, ROVER_Y), "ROVER", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps")
	var at := Vector2(left, ROVER_Y + 38.0)
	for stat: Dictionary in stats():
		var number := HudStyle.font("cond_bold")
		var name_font := HudStyle.font("caps", 13)
		var w := maxf(number.get_string_size(stat["value"], HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x,
				name_font.get_string_size(stat["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
		if at.x + w > left + COLUMN_W:
			at = Vector2(left, at.y + 54.0)
		_text(at, stat["value"], 32, stat["color"], "cond_bold")
		_text(at + Vector2(0.0, 18.0), stat["label"], 13, HudStyle.TEXT_DIM, "caps")
		at.x += w + 24.0


func _draw_key() -> void:
	var right := size.x - HudStyle.INSET - COLUMN_W - 24.0
	var f := HudStyle.font("caps", 15)
	var at := Vector2(KEY_X, KEY_Y)
	var rock := _layer_name(int(state.get("layer", 0)))
	for item: Array in KEY_ITEMS:
		var text: String = item[0]
		if text == "rock":
			if rock == "" or rock == "Basalt":  # basalt has its own entry
				continue
			text = rock
		text = text.to_upper()
		var w := 30.0 + f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		if at.x + w > right:
			at = Vector2(KEY_X, at.y + KEY_ROW_H)
		_swatch(Rect2(at + Vector2(0.0, -14.0), Vector2(18.0, 18.0)), item[1], item[2])
		_text(at + Vector2(28.0, 0.0), text, 15, HudStyle.TEXT_DIM, "caps")
		at.x += w + 26.0


func _swatch(r: Rect2, kind: String, color: Color) -> void:
	var c := r.get_center()
	match kind:
		"shaft":
			draw_arc(c, 8.0, 0.0, TAU, 24, color, 2.0, true)
		"tile", "hatch", "crack":
			draw_rect(r, Color("4b2a1d") if kind == "crack" else (Palette.BASALT if kind == "hatch" else color))
			draw_rect(r, HudStyle.SEGMENT_OFF, false, 1.0)
			if kind == "hatch":
				for d in [6.0, 12.0]:
					draw_line(r.position + Vector2(0.0, d), r.position + Vector2(18.0 - d, 18.0), color, 2.0)
					draw_line(r.position + Vector2(d, 0.0), r.position + Vector2(18.0, 18.0 - d), color, 2.0)
			elif kind == "crack":
				draw_line(r.position + Vector2(2.0, 14.0), r.position + Vector2(16.0, 4.0), color, 2.0, true)
		"diamond":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0),
					c + Vector2(0, 7), c + Vector2(-7, 0)]), color)
		"iron":
			draw_rect(Rect2(c + Vector2(-8, -5), Vector2(7, 7)), color)
			draw_rect(Rect2(c + Vector2(1, -2), Vector2(7, 7)), color)
		"ice":
			draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), color)
		"gas":
			for i in 8:
				draw_arc(c, 8.0, TAU * i / 8.0, TAU * (i + 0.6) / 8.0, 5, color, 1.5, true)
		"dashed":
			for i in 4:
				var corner := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
				draw_dashed_line(corner[i], corner[(i + 1) % 4], color, 1.0, 4.0)


## A floating line at a baseline; "caps" kinds are upper-cased.
func _text(at: Vector2, content: String, font_size: int, color: Color, kind: String,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	HudStyle.draw_text(self, HudStyle.font(kind, font_size), at,
			content.to_upper() if kind.begins_with("caps") else content, font_size, color, align, width, 1.0)
