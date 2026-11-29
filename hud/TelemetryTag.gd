extends Label
## Small amber "T−x.x s" under the displayed craft (design 06): how old the
## picture of the craft is. No box. Owner: A (restyle: D).

## Anchor point to the top of the text. Missions anchor the tag below the craft
## (the rocket's engine, the rover's rear axle); the tag stays this far under it.
const GAP := 24.0

var anchor: Node3D = null
var feed: Node = null


func _init() -> void:
	add_theme_font_override("font", HudStyle.font("caps_bold", HudStyle.LABEL))
	add_theme_font_size_override("font_size", HudStyle.LABEL)
	add_theme_color_override("font_color", HudStyle.AMBER)
	HudStyle.floating(self, HudStyle.TRACK_SHADOW)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(_delta: float) -> void:
	var ok := anchor != null and is_instance_valid(anchor) and anchor.is_inside_tree() \
			and feed != null and is_instance_valid(feed) and not Link.is_blackout() \
			and Tuning.FEED_DELAY > 0.0  # a live picture has no age to show
	if ok:
		ok = not feed.is_behind(anchor.global_position)
	visible = ok
	if not ok:
		return
	text = "T−%.1fs" % Link.displayed_age()
	size = get_combined_minimum_size()
	var p: Vector2 = feed.project(anchor.global_position)
	# The label box starts above the glyphs: lift it so the text itself starts GAP below.
	var f := label_settings.font
	var inset := f.get_ascent(label_settings.font_size) - label_settings.font_size * 0.7
	position = Vector2(p.x - size.x * 0.5, p.y + GAP - inset)
