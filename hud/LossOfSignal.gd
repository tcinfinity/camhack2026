extends PanelContainer
## Loss-of-signal centre card (design 03 content in the 06 style): SOLAR
## CONJUNCTION / LOSS OF SIGNAL / link restored in mm:ss / ROVER RUNNING
## <program> / what it means. No heavy box: floating text on a soft dark haze,
## between thin red rules. Shown while Link is in a blackout. The
## frozen greyscale frame with static is FeedView's job; the Sun on the packet
## line, the counting-up signal age and "Uplink offline" are the link block's
## and the uplink queue's. Owner: A (restyle: D).

const WIDTH := 720.0
const RULE_OVERHANG := 40.0  # card edge to the text and the rules on each side

var program_name := ""
var uploaded_at := -1.0   # Earth time of day the last program was sent, -1 = unknown
var centre_x := 0.5       # card centre as a fraction of the screen width
var _restore: Label
var _program: Label


func _init() -> void:
	# A soft dark haze behind the text: an even fill whose feathered edge fades
	# out over 80 px, so it reads as shade on the feed, not a box.
	var haze := StyleBoxFlat.new()
	haze.bg_color = Color(HudStyle.SHADOW, 0.26)
	haze.set_corner_radius_all(120)
	haze.shadow_color = Color(HudStyle.SHADOW, 0.26)
	haze.shadow_size = 80
	haze.set_content_margin_all(0.0)
	add_theme_stylebox_override("panel", haze)
	custom_minimum_size.x = WIDTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	box.add_child(_red_rule(28.0))
	box.add_child(_centred(HudStyle.text("SOLAR CONJUNCTION", HudStyle.LABEL, HudStyle.RED, "caps_bold")))
	box.add_child(_centred(HudStyle.text("LOSS OF SIGNAL", 64, HudStyle.TEXT, "bold")))
	box.add_child(_centred(HudStyle.text("Link restored in", 19, HudStyle.TEXT_DIM)))
	_restore = _centred(HudStyle.text("00:00", 60, HudStyle.AMBER, "mono"))
	box.add_child(_restore)
	var rule := ColorRect.new()
	rule.color = HudStyle.SEGMENT_OFF
	rule.custom_minimum_size = Vector2(WIDTH - 2.0 * RULE_OVERHANG, 1.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(rule)
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = WIDTH - 2.0 * RULE_OVERHANG
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var running := HudStyle.text("ROVER RUNNING", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	running.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(running)
	_program = HudStyle.text("", 18, HudStyle.CYAN, "mono_bold")
	row.add_child(_program)
	box.add_child(row)
	var note := HudStyle.text("Nothing you press now will arrive. Whatever happens out there, "
			+ "you'll find out when the signal comes back.", 18, HudStyle.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.custom_minimum_size.x = WIDTH - 2.0 * RULE_OVERHANG
	note.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(note)
	box.add_child(_red_rule(28.0))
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


## A thin red rule across the card, centred in a `gap` px tall strip.
func _red_rule(gap: float) -> Control:
	var holder := Control.new()
	var w := WIDTH - 2.0 * RULE_OVERHANG
	holder.custom_minimum_size = Vector2(w, gap)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var y := floorf(gap * 0.5) + 0.5  # on a pixel row, not between two
	holder.draw.connect(func() -> void:
		HudStyle.draw_rule(holder, Vector2(0.0, y), Vector2(w, y), Color(HudStyle.RED, 0.9), 1.0))
	return holder


func _centred(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
