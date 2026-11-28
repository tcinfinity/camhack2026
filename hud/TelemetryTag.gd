extends Label
## Small amber "T−x.x s" under the displayed craft (design 06): how old the
## picture of the craft is. No box. Owner: A (restyle: D).

const BELOW := 22.0

var anchor: Node3D = null
var feed: Node = null


func _init() -> void:
	add_theme_font_override("font", HudStyle.font("caps_bold", HudStyle.LABEL))
	add_theme_font_size_override("font_size", HudStyle.LABEL)
	add_theme_color_override("font_color", HudStyle.AMBER)
	HudStyle.floating(self, HudStyle.CAPS_SHADOW)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(_delta: float) -> void:
	var ok := anchor != null and is_instance_valid(anchor) and anchor.is_inside_tree() \
			and feed != null and is_instance_valid(feed) and not Link.is_blackout()
	if ok:
		ok = not feed.is_behind(anchor.global_position)
	visible = ok
	if not ok:
		return
	text = "T−%.1fs" % Link.displayed_age()
	size = get_combined_minimum_size()
	var p: Vector2 = feed.project(anchor.global_position)
	position = Vector2(p.x - size.x * 0.5, p.y + BELOW)
