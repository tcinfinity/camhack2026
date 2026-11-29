extends Control
## The commands in flight, in the dig's right-hand column (docs/design/12): each with
## its status colour, "SENT · 0.7 s" and a thin progress line, oldest first, and how
## many more there are in the header. Reads Link.command_states() by itself. Owner: C.

const ROW_H := 28.0
const HEAD_H := 22.0
const WORDS := {"sent": "SENT", "received": "EXECUTING", "confirmed": "CONFIRMED"}

## How many commands get a row of their own.
var max_rows := 4: set = _set_max_rows

var _rows: Array[Dictionary] = []
var _more := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_set_max_rows(max_rows)


## [{text, state, word, left: seconds to arrival, progress: 0..1}], as drawn.
func rows() -> Array[Dictionary]:
	return _rows


## Commands beyond the rows.
func more() -> int:
	return _more


func refresh() -> void:
	var commands := Link.command_states()
	_rows = []
	for c: Dictionary in commands.slice(0, max_rows):
		var cmd: Dictionary = c["cmd"]
		var type := str(cmd.get("type", ""))
		var text := "Upload · %s" % cmd.get("name", "program") if type == "program" \
			else _sentence(str(cmd.get("label", type)))
		var left := maxf(float(c["arrive_at"]) - Link.link_time, 0.0)
		var transit := maxf(float(c["arrive_at"]) - float(c["sent_at"]), 0.001)
		_rows.append({"text": text, "state": c["state"], "word": WORDS[c["state"]], "left": left,
			"progress": clampf(1.0 - left / transit, 0.0, 1.0)})
	_more = maxi(commands.size() - max_rows, 0)
	queue_redraw()


func _process(_delta: float) -> void:
	refresh()


## "LIFT TO L2" -> "Lift to L2".
static func _sentence(label: String) -> String:
	var text := label.to_lower().replace("_", " ")
	for layer in range(1, 10):
		text = text.replace(" l%d" % layer, " L%d" % layer)
	return text.left(1).to_upper() + text.substr(1)


func _set_max_rows(n: int) -> void:
	max_rows = n
	custom_minimum_size = Vector2(0.0, HEAD_H + n * ROW_H)
	refresh()


func _draw() -> void:
	_text(Vector2(0, 15), "COMMANDS IN FLIGHT" + (" · +%d MORE" % _more if _more > 0 else ""), 15,
		HudStyle.TEXT_DIM, "caps")
	if _rows.is_empty():
		_text(Vector2(0, HEAD_H + 17), "None", 15, HudStyle.TEXT_DIM, "label")
	for i in _rows.size():
		var row := _rows[i]
		var y := HEAD_H + i * ROW_H
		var light := HudStyle.light_color(row["state"])
		draw_rect(Rect2(0, y + 6, 10, 10), light)
		_text(Vector2(20, y + 17), row["text"], 15, HudStyle.TEXT, "label")
		var right: String = row["word"] + (" · %.1f s" % row["left"] if row["state"] == "sent" else "")
		_text(Vector2(0, y + 16), right, 13, HudStyle.TEXT_DIM, "caps", HORIZONTAL_ALIGNMENT_RIGHT, size.x)
		draw_rect(Rect2(20, y + 23, size.x - 20, 2), HudStyle.SEGMENT_OFF)
		draw_rect(Rect2(20, y + 23, (size.x - 20) * row["progress"], 2), light)


func _text(at: Vector2, text: String, font_size: int, color: Color, kind: String,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font := HudStyle.font(kind, font_size)
	draw_string_outline(font, at, text, align, width, font_size, 4, HudStyle.SHADOW)
	draw_string(font, at, text, align, width, font_size, color)
