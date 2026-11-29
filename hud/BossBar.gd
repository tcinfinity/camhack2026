extends Control
## A boss's health as one thin line, top centre: its name and phase in small
## spaced caps, then one segment per phase; spent phases are empty and the
## current one drains. No panel (CB-001). Fed by HUD.set_boss(). Owner: D.

const WIDTH := 420.0
const HEIGHT := 34.0
const TOP := 22.0
const GAP := 6.0
const COLOR := Color("b45cff")

var title := ""
var phases := 1
var phase := 0
var left := 1.0   # of the current phase


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	visible = false


func set_boss(new_title: String, phase_count: int, current: int, phase_left: float) -> void:
	title = new_title
	phases = maxi(phase_count, 1)
	phase = clampi(current, 0, phases)
	left = clampf(phase_left, 0.0, 1.0)
	visible = title != ""
	queue_redraw()


## 0..1: what is left of the boss across all its phases.
func health() -> float:
	return (phases - phase - 1 + left) / phases if phase < phases else 0.0


func place(parent_size: Vector2) -> void:
	size = custom_minimum_size
	position = Vector2(roundf((parent_size.x - WIDTH) * 0.5), TOP)


func _draw() -> void:
	HudStyle.draw_text(self, HudStyle.font("caps_bold", 13), Vector2(0.0, 12.0), title, 13,
			HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
	var seg := (WIDTH - GAP * (phases - 1)) / phases
	var y := 26.0
	for i in phases:
		var x := i * (seg + GAP)
		HudStyle.draw_rule(self, Vector2(x, y), Vector2(x + seg, y), HudStyle.SEGMENT_OFF, 2.0)
		var fill := 0.0 if i < phase else (left if i == phase else 1.0)
		if fill > 0.0:
			draw_line(Vector2(x, y), Vector2(x + seg * fill, y), COLOR, 2.0, true)
