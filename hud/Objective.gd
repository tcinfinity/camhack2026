extends VBoxContainer
## The mission objective (design 06, CB-001 §4): a small spaced mission label,
## the objective sentence, a thin progress line and the remaining text. Top-right;
## in mining HUD places it on the left under the link block, because the right
## third belongs to the block editor. Driven by HUD.set_objective(). Owner: D.

const LINE_W := 220.0
const EASE := 6.0  # the progress line eases to a new value at this rate (1/s)

var _title: Label
var _text: Label
var _line: Control
var _detail: Label
var _progress := -1.0   # target, -1 = no line
var _shown := 0.0       # drawn fill, eases towards _progress


func _init() -> void:
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = HudStyle.text("", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	add_child(_title)
	_text = HudStyle.text("", 19, HudStyle.TEXT)
	add_child(_text)
	_line = Control.new()
	_line.custom_minimum_size = Vector2(LINE_W, 9.0)
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.draw.connect(_draw_line)
	add_child(_line)
	_detail = HudStyle.text("", HudStyle.SMALL, HudStyle.TEXT_DIM)
	add_child(_detail)
	set_align_left(false)
	visible = false


## Empty title and text hide the block; progress < 0 hides the line, otherwise
## it is clamped to 0..1.
func set_objective(title: String, text: String, progress: float, detail: String) -> void:
	_title.text = HudStyle.plain(title)
	_title.visible = title != ""
	_text.text = HudStyle.plain(text)
	_text.visible = text != ""
	var had_line := _progress >= 0.0
	_progress = clampf(progress, 0.0, 1.0) if progress >= 0.0 else -1.0
	if not had_line:
		_shown = maxf(_progress, 0.0)  # a new line starts where it is, no sweep
	_line.visible = _progress >= 0.0
	_detail.text = HudStyle.plain(detail)
	_detail.visible = detail != ""
	visible = title != "" or text != ""
	_line.queue_redraw()


func clear() -> void:
	set_objective("", "", -1.0, "")


## The progress the line is heading to (0..1), or -1 with no line.
func progress() -> float:
	return _progress


## Right-aligned at the top-right; left-aligned when HUD puts it on the left.
func set_align_left(left: bool) -> void:
	var flag := Control.SIZE_SHRINK_BEGIN if left else Control.SIZE_SHRINK_END
	var align := HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
	for c: Control in [_title, _text, _line, _detail]:
		c.size_flags_horizontal = flag
	for l: Label in [_title, _text, _detail]:
		l.horizontal_alignment = align


func _process(delta: float) -> void:
	if not visible or _progress < 0.0 or is_equal_approx(_shown, _progress):
		return
	_shown = move_toward(_shown, _progress, maxf(absf(_progress - _shown), 0.02) * minf(delta * EASE, 1.0))
	_line.queue_redraw()


func _draw_line() -> void:
	var y := 4.0
	var w := _line.size.x
	HudStyle.draw_rule(_line, Vector2(0.0, y), Vector2(w, y), HudStyle.SEGMENT_OFF, 2.0)
	_line.draw_line(Vector2(0.0, y), Vector2(w * _shown, y), HudStyle.TEXT, 2.0)
