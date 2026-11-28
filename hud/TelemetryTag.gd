extends PanelContainer
## Small amber "TELEMETRY T−x.x s" chip centred under the displayed craft:
## how old the picture of the craft is. Owner: A.

const BELOW := 18.0

var anchor: Node3D = null
var feed: Node = null
var _label: Label


func _init() -> void:
	add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.AMBER, HudStyle.PANEL_BG, 0.0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	add_child(margin)
	_label = HudStyle.label("", 13, HudStyle.AMBER, "mono_bold")
	margin.add_child(_label)
	HudStyle.ignore_mouse(self)
	visible = false


func _process(_delta: float) -> void:
	var ok := anchor != null and is_instance_valid(anchor) and anchor.is_inside_tree() \
			and feed != null and is_instance_valid(feed) and not Link.is_blackout()
	if ok:
		ok = not feed.is_behind(anchor.global_position)
	visible = ok
	if not ok:
		return
	_label.text = "TELEMETRY T−%.1f s" % Link.displayed_age()
	size = get_combined_minimum_size()
	var p: Vector2 = feed.project(anchor.global_position)
	position = Vector2(p.x - size.x * 0.5, p.y + BELOW)
