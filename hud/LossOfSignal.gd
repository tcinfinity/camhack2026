extends PanelContainer
## Loss-of-signal centre card (design 03): SOLAR CONJUNCTION / LOSS OF SIGNAL /
## link restored in mm:ss / ROVER RUNNING <program>. Shown while Link is in a
## blackout. The frozen greyscale frame with static is FeedView's job. Owner: A.

const WIDTH := 720.0

var program_name := ""
var uploaded_at := -1.0   # Earth time of day the last program was sent, -1 = unknown
var centre_x := 0.5       # card centre as a fraction of the screen width
var _restore: Label
var _program: Label


func _init() -> void:
	add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.RED, Color(0.035, 0.04, 0.07, 0.93), 0.0))
	custom_minimum_size.x = WIDTH
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 44)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	box.add_child(_centred(HudStyle.label("SOLAR CONJUNCTION", 13, HudStyle.RED, "caps")))
	box.add_child(_centred(HudStyle.label("LOSS OF SIGNAL", 64, HudStyle.TEXT, "bold")))
	box.add_child(_centred(HudStyle.label("Link restored in", 16, HudStyle.TEXT_DIM, "mono")))
	_restore = _centred(HudStyle.label("00:00", 56, HudStyle.AMBER, "mono_bold"))
	box.add_child(_restore)
	var rule := ColorRect.new()
	rule.color = HudStyle.BORDER
	rule.custom_minimum_size.y = 1.0
	box.add_child(rule)
	var row := HBoxContainer.new()
	var running := HudStyle.label("ROVER RUNNING", 15, HudStyle.TEXT_DIM, "mono")
	running.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(running)
	_program = HudStyle.label("", 15, HudStyle.CYAN, "mono_bold")
	row.add_child(_program)
	box.add_child(row)
	var note := HudStyle.label("Nothing you press now will arrive. Whatever happens out there, "
			+ "you'll find out when the signal comes back.", 16, HudStyle.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.custom_minimum_size.x = WIDTH - 88.0
	box.add_child(note)
	HudStyle.ignore_mouse(self)
	visible = false


func _process(_delta: float) -> void:
	var dark := Link.is_blackout()
	if dark != visible:
		visible = dark
	if not dark:
		return
	var left := ceili(Link.blackout_remaining())
	_restore.text = "%02d:%02d" % [left / 60, left % 60]
	var name_text := program_name if program_name != "" else "NO PROGRAM"
	if uploaded_at >= 0.0:
		name_text += " · uploaded " + HudStyle.clock(uploaded_at).left(8)
	_program.text = name_text
	size = get_combined_minimum_size()
	var parent := get_parent_control()
	if parent != null:
		position = Vector2(parent.size.x * centre_x - size.x * 0.5, (parent.size.y - size.y) * 0.5 + 20.0)


func _centred(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
