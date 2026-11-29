extends Control
## The chase's big flashing instruction: which keys call the missile and when,
## then where to lead the Echo and when to get out. "" hides it.

const TITLE_SIZE := 30
const DETAIL_SIZE := 18
const PAD := Vector2(22.0, 10.0)

var y := 0.17              # of the screen's height: under the banner
var title := ""
var detail := ""
var flash_hz := 0.0        # 0 = steady


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_prompt(new_title: String, new_detail := "", hz := 0.0) -> void:
	title = new_title
	detail = new_detail
	flash_hz = hz
	queue_redraw()


func _draw() -> void:
	if title == "":
		return
	var bold := HudStyle.font("caps_bold", TITLE_SIZE)
	var small := HudStyle.font("caps_bold", DETAIL_SIZE)
	var w := bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x
	var dw := small.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x
	var box := Vector2(maxf(w, dw), TITLE_SIZE + DETAIL_SIZE + 8.0) + PAD * 2.0
	var at := Vector2((size.x - box.x) * 0.5, size.y * y)
	var lit := flash_hz <= 0.0 or fmod(Link.now * flash_hz, 1.0) < 0.65
	var color := HudStyle.AMBER if lit else Color(HudStyle.AMBER, 0.3)
	draw_rect(Rect2(at, box), Color(0.03, 0.02, 0.04, 0.6))
	draw_rect(Rect2(at, box), color, false, 2.0)
	HudStyle.draw_text(self, bold, Vector2((size.x - w) * 0.5, at.y + PAD.y + TITLE_SIZE * 0.85),
			title, TITLE_SIZE, color)
	HudStyle.draw_text(self, small, Vector2((size.x - dw) * 0.5, at.y + box.y - PAD.y - 3.0),
			detail, DETAIL_SIZE, HudStyle.TEXT)
