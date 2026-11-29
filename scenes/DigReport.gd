extends VBoxContainer
## The hub after a mission ended a background dig (CB-005 §6.4): one line per site
## with what is now at the base, and a STOP for a repeating one. Bottom left of
## the globe, no box. Main adds one when AutoDig has reports; DISMISS removes it.

const SiteCatalog := preload("res://scenes/SiteCatalog.gd")
const BOTTOM := 76.0  # clear of the globe's controls hint
const WIDTH := 420.0
const LOSSES := {"gas": "gas explosion", "cave_in": "cave-in", "battery": "battery flat",
	"stranded": "stranded below the radio shadow"}


## "Plains of Dust · banked 3 lumenite · still digging".
static func line(report: Dictionary) -> String:
	var parts := PackedStringArray([str(SiteCatalog.site(report["site_id"])["name"])])
	var got := PackedStringArray()
	for res: String in report["res"]:
		got.append("%d %s" % [int(report["res"][res]), str(Economy.NAMES.get(res, res)).to_lower()])
	if not got.is_empty():
		parts.append("banked " + " · ".join(got))
	if report["lost"]:
		parts.append("rover lost: " + str(LOSSES.get(report["reason"], report["reason"])))
	elif got.is_empty():
		parts.append("nothing brought home: worked out, or the program misses the ore")
	if report["running"]:
		parts.append("still digging")
	return " · ".join(parts)


func _init(reports: Array = []) -> void:
	name = "DigReport"
	add_theme_constant_override("separation", 2)
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = HudStyle.INSET
	offset_right = HudStyle.INSET + WIDTH
	offset_bottom = -BOTTOM
	offset_top = offset_bottom
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add("DIG REPORT", HudStyle.LABEL, HudStyle.AMBER, "caps_bold")
	for report: Dictionary in reports:
		_add(line(report), 17, HudStyle.TEXT, "medium")
		if report["running"]:
			var site_id: String = report["site_id"]
			var stop := _button("STOP DIGGING")
			stop.pressed.connect(func() -> void:
				AutoDig.stop(site_id)
				SaveGame.autosave()
				stop.text = "STOPPED"
				stop.disabled = true)
	_button("DISMISS").pressed.connect(queue_free)


## Only over the globe itself, not its base or logistics pages.
func _process(_delta: float) -> void:
	var hub := get_parent()
	visible = hub == null or hub.get("page") in [null, "globe"]


func _add(text: String, size: int, color: Color, kind: String) -> void:
	var l := HudStyle.text(text, size, color, kind)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_override("font", HudStyle.font("caps_bold", 14))
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", HudStyle.CYAN)
	add_child(b)
	return b
