class_name LoadoutCard
extends Button
## One translucent pick on the loadout screen: the upgrade's icon, its name, a
## line about it and its price. States: "open", "selected" (cyan, ticked),
## "unaffordable" (red edge, short numbers red) and "locked" (dimmed, padlock,
## what it needs). Owner: D.

const GLASS := Color(0.03, 0.05, 0.09, 0.56)
const GLASS_LOCKED := Color(0.03, 0.04, 0.06, 0.4)
const GLASS_SELECTED := Color(0.07, 0.28, 0.34, 0.74)
const EDGE := Color(1.0, 1.0, 1.0, 0.16)
const ICON := 32

var state := "open"
var cost_row := CostRow.new(16)

var _icon: UpgradeIcon
var _name: Label
var _detail: Label
var _mark: Control
var _body := VBoxContainer.new()


## `detail` may be "". With `inline` the price sits on the name's line,
## otherwise under the detail.
func _init(id: String, title: String, detail: String, width: float, inline := true) -> void:
	focus_mode = Control.FOCUS_NONE  # Space is Launch, never "press this card"
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10.0
	row.offset_right = -10.0
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_icon = UpgradeIcon.make(id, ICON)
	row.add_child(_icon)
	_body.add_theme_constant_override("separation", 0)
	_body.alignment = BoxContainer.ALIGNMENT_CENTER
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(head)
	_name = HudStyle.label(title, 18, HudStyle.TEXT, "bold")
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name)
	# the tick or padlock, beside the name
	_mark = Control.new()
	_mark.custom_minimum_size = Vector2(14, 14)
	_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	_detail = HudStyle.label(detail, 13, HudStyle.TEXT_DIM)
	_detail.visible = detail != ""
	if inline:
		head.add_child(cost_row)
		head.add_child(_mark)
		_body.add_child(_detail)
	else:
		head.add_child(_mark)
		_body.add_child(_detail)
		_body.add_child(cost_row)
	var lines := 1 + int(detail != "") + int(not inline)
	custom_minimum_size = Vector2(width, [46.0, 50.0, 68.0][lines - 1])
	set_state("open")


## Locks the card, saying what it needs.
func lock(requirement: String) -> void:
	disabled = true
	_detail.text = requirement
	_detail.visible = true
	HudStyle.recolor(_detail, HudStyle.AMBER)
	cost_row.visible = false
	custom_minimum_size.y = maxf(custom_minimum_size.y, 50.0)
	set_state("locked")


func set_state(to: String) -> void:
	state = to
	var bg := GLASS
	var edge := EDGE
	match state:
		"selected":
			bg = GLASS_SELECTED
			edge = HudStyle.CYAN
		"unaffordable":
			edge = Color(HudStyle.RED, 0.6)
		"locked":
			bg = GLASS_LOCKED
			edge = Color(1.0, 1.0, 1.0, 0.07)
	var box := style(bg, edge, 2 if state == "selected" else 1)
	var hover: StyleBoxFlat = box.duplicate()
	hover.border_color = HudStyle.CYAN
	hover.bg_color = bg.lightened(0.08)
	for slot: String in ["normal", "pressed", "disabled"]:
		add_theme_stylebox_override(slot, box)
	add_theme_stylebox_override("hover", hover)
	var faded := 0.45 if state == "locked" else (0.7 if state == "unaffordable" else 1.0)
	_icon.color = Color(HudStyle.CYAN if state == "selected" else HudStyle.TEXT, faded)
	_name.modulate.a = faded
	_mark.visible = state in ["selected", "locked"]
	_mark.queue_redraw()


## The see-through panel the screen's cards, summary and buttons share.
static func style(bg := GLASS, edge := EDGE, border := 1) -> StyleBoxFlat:
	var box := HudStyle.panel(edge, bg, 12.0)
	box.set_border_width_all(border)
	box.set_corner_radius_all(8)
	box.anti_aliasing = true
	return box


func _draw_mark() -> void:
	if state == "selected":
		_mark.draw_polyline(PackedVector2Array([Vector2(1, 7), Vector2(5, 11), Vector2(13, 3)]),
				HudStyle.CYAN, 2.4, true)
	elif state == "locked":
		var c := Color(HudStyle.AMBER, 0.8)
		_mark.draw_rect(Rect2(2, 6, 10, 8), c)
		_mark.draw_arc(Vector2(7, 6), 3.5, PI, TAU, 12, c, 1.6, true)
