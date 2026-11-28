class_name BlockRow
extends PanelContainer
## The header line of one block in the program list: icon, name, parameters, delete.
## It is the drag source for moving the block and a drop target: the top half inserts
## before this block, the bottom half after it. Built by BlockEditor.

const ROW_H := 28.0
const N_MAX := 12

## Condition dropdown entries: [label, cond, not].
const COND_ITEMS := [
	["rock ahead", "rock_ahead", false], ["no rock ahead", "rock_ahead", true],
	["ore here", "ore_here", false], ["no ore here", "ore_here", true],
	["battery low", "battery_low", false], ["battery ok", "battery_low", true],
	["at base", "at_base", false], ["not at base", "at_base", true],
	["in danger zone", "in_danger_zone", false], ["out of danger", "in_danger_zone", true],
	["quake warning", "quake_warning", false], ["no quake warning", "quake_warning", true],
	["eruption warning", "eruption_warning", false], ["no eruption warning", "eruption_warning", true],
	["debris overhead", "debris_overhead", false], ["no debris overhead", "debris_overhead", true],
]
const NAMES := {
	"forward": "FORWARD", "turn_left": "TURN LEFT", "turn_right": "TURN RIGHT",
	"drill": "DRILL", "wait": "WAIT", "move_to_safe_tile": "MOVE TO SAFE TILE", "repeat": "REPEAT", "repeat_until": "REPEAT UNTIL",
	"if": "IF",
}
const UNITS := {"forward": "tiles", "wait": "steps", "repeat": "times"}

var editor: Node  # BlockEditor
var path: Array = []
var block: Dictionary = {}
## "" | "run" | "crash": the late highlight from telemetry.
var active := "": set = _set_active

var _drop_hint := 0  # -1 before, +1 after, 0 none


func _init(owner_editor: Node, block_path: Array, data: Dictionary) -> void:
	editor = owner_editor
	path = block_path
	block = data
	custom_minimum_size.y = ROW_H
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	_restyle()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var op: String = block["op"]
	row.add_child(BlockGlyph.make(op, 16.0))
	var name_label := HudStyle.label(NAMES.get(op, op.to_upper()), 13, HudStyle.TEXT, "bold")
	row.add_child(name_label)
	if block.has("n"):
		_add_stepper(row)
	if block.has("cond"):
		_add_condition(row)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	var del := BlockEditor.flat_button("×", HudStyle.TEXT_DIM, 15)
	del.tooltip_text = "Delete block"
	del.pressed.connect(func() -> void: editor.delete_block(path))
	row.add_child(del)


static func accent_color(op: String) -> Color:
	return HudStyle.CYAN if op in ProgramModel.ACTIONS else HudStyle.TEXT


func _add_stepper(row: HBoxContainer) -> void:
	var minus := BlockEditor.flat_button("−", HudStyle.TEXT_DIM, 14)
	var value := HudStyle.label(str(int(block["n"])), 14, HudStyle.TEXT, "mono")
	value.custom_minimum_size.x = 20
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := BlockEditor.flat_button("+", HudStyle.TEXT_DIM, 14)
	var step := func(d: int) -> void:
		block["n"] = clampi(int(block["n"]) + d, 1, N_MAX)
		value.text = str(block["n"])
		editor.edited()
	minus.pressed.connect(step.bind(-1))
	plus.pressed.connect(step.bind(1))
	row.add_child(minus)
	row.add_child(value)
	row.add_child(plus)
	var unit := HudStyle.label(UNITS.get(block["op"], ""), 12, HudStyle.TEXT_DIM, "label")
	row.add_child(unit)


func _add_condition(row: HBoxContainer) -> void:
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.fit_to_longest_item = true
	BlockEditor.style_dropdown(pick)
	var selected := 0
	for i in COND_ITEMS.size():
		pick.add_item(COND_ITEMS[i][0], i)
		if COND_ITEMS[i][1] == block["cond"] and COND_ITEMS[i][2] == bool(block.get("not", false)):
			selected = i
	pick.select(selected)
	pick.item_selected.connect(func(i: int) -> void:
		block["cond"] = COND_ITEMS[i][1]
		if COND_ITEMS[i][2]:
			block["not"] = true
		else:
			block.erase("not")
		editor.edited())
	row.add_child(pick)


func _restyle() -> void:
	var border := HudStyle.BORDER
	match active:
		"run":
			border = HudStyle.AMBER
		"crash":
			border = HudStyle.RED
	var sb := HudStyle.panel(border, HudStyle.PANEL_BG, 6.0)
	sb.content_margin_left = 12
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	if active != "":
		sb.set_border_width_all(2)
		sb.bg_color = Color(border, 0.16)
	add_theme_stylebox_override("panel", sb)
	queue_redraw()


func _set_active(v: String) -> void:
	if v == active:
		return
	active = v
	_restyle()


func _draw() -> void:
	if active == "":
		draw_rect(Rect2(0, 0, 3, size.y), Color(accent_color(block.get("op", "")), 0.8))
	if _drop_hint != 0:
		var y := 0.0 if _drop_hint < 0 else size.y - 2.0
		draw_rect(Rect2(0, y, size.x, 2), HudStyle.CYAN)


func _get_drag_data(_at: Vector2) -> Variant:
	if get_viewport().gui_is_dragging():
		set_drag_preview(BlockEditor.drag_preview(block["op"]))
	return {"kind": "move", "path": path}


func _can_drop_data(at: Vector2, data: Variant) -> bool:
	if not editor.accepts(data, path.slice(0, -1)):
		_set_hint(0)
		return false
	_set_hint(-1 if at.y < size.y * 0.5 else 1)
	return true


func _drop_data(at: Vector2, data: Variant) -> void:
	var index := int(path[-1]) + (0 if at.y < size.y * 0.5 else 1)
	_set_hint(0)
	editor.drop(data, path.slice(0, -1), index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT or what == NOTIFICATION_DRAG_END:
		_set_hint(0)


func _set_hint(v: int) -> void:
	if v != _drop_hint:
		_drop_hint = v
		queue_redraw()
