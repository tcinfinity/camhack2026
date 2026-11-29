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
## Dig condition dropdown entries (CONTRACTS §13).
const DIG_COND_ITEMS := [
	["gas ahead", "gas_ahead", false], ["no gas ahead", "gas_ahead", true],
	["hard rock ahead", "hard_rock_ahead", false], ["no hard rock ahead", "hard_rock_ahead", true],
	["ore here", "ore_here", false], ["no ore here", "ore_here", true],
	["cargo full", "cargo_full", false], ["cargo not full", "cargo_full", true],
	["signal lost", "signal_lost", false], ["signal ok", "signal_lost", true],
	["at shaft", "at_base", false], ["not at shaft", "at_base", true],
]
## Layered dig conditions (CONTRACTS §15).
const LAYER_COND_ITEMS := [
	["gas ahead", "gas_ahead", false], ["no gas ahead", "gas_ahead", true],
	["hard rock ahead", "hard_rock_ahead", false], ["no hard rock ahead", "hard_rock_ahead", true],
	["unmapped ahead", "wall_unmapped_ahead", false], ["mapped ahead", "wall_unmapped_ahead", true],
	["ore here", "ore_here", false], ["no ore here", "ore_here", true],
	["cargo full", "cargo_full", false], ["cargo not full", "cargo_full", true],
	["signal lost", "signal_lost", false], ["signal ok", "signal_lost", true],
	["at shaft", "at_base", false], ["not at shaft", "at_base", true],
	["on layer 1", {"cond": "on_layer", "n": 1}, false], ["on layer 2", {"cond": "on_layer", "n": 2}, false],
	["on layer 3", {"cond": "on_layer", "n": 3}, false], ["on layer 4", {"cond": "on_layer", "n": 4}, false],
	["on layer 5", {"cond": "on_layer", "n": 5}, false],
]
## The deepest layer "lift to" offers.
const DEEPEST_LAYER := 5
const ITEM_NAMES := {"echo_probe": "echo probe", "deep_sonar": "deep sonar",
	"brace_kit": "brace kit", "cooling_pack": "cooling pack", "signal_buoy": "signal buoy"}
const NAMES := {
	"turn_up": "TURN UP", "turn_down": "TURN DOWN", "extract": "EXTRACT", "brace": "BRACE TUNNEL",
	"return_to_shaft": "RETURN TO SHAFT", "use": "USE",
	"go_to_shaft": "GO TO SHAFT", "lift_to": "LIFT TO",
	"forward": "FORWARD", "turn_left": "TURN LEFT", "turn_right": "TURN RIGHT",
	"drill": "DRILL", "wait": "WAIT", "move_to_safe_tile": "MOVE TO SAFE TILE", "repeat": "REPEAT", "repeat_until": "REPEAT UNTIL",
	"if": "IF",
}
const UNITS := {"forward": "tiles", "drill": "tiles", "wait": "steps", "repeat": "times",
	"lift_to": "layer"}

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
	if block.has("item"):
		row.add_child(_pill(ITEM_NAMES.get(block["item"], str(block["item"]))))
	if block.has("cond"):
		var items: Array = COND_ITEMS
		if editor.is_dig():
			items = LAYER_COND_ITEMS if editor.kind == "dig_layers" else DIG_COND_ITEMS
		if items.any(func(i: Array) -> bool: return _same_cond(i[1], block["cond"])):
			_add_condition(row, items)
		else:
			# Numbered and "any" conditions show as written; change them by replacing the block.
			var text := cond_text(block["cond"])
			row.add_child(_pill("not " + text if block.get("not", false) else text))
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


## A condition in words, including the dig forms with a number and "any".
static func cond_text(cond: Variant) -> String:
	if not cond is Dictionary:
		return str(cond).replace("_", " ")
	if cond.has("any"):
		return " or ".join(PackedStringArray((cond["any"] as Array).map(cond_text)))
	var text: String
	match str(cond.get("cond", "")):
		"depth_gt":
			text = "depth > %d m" % int(cond.get("n", 0))
		"battery_lt":
			text = "battery < %d%%" % int(cond.get("n", 0))
		"on_layer":
			text = "on layer %d" % int(cond.get("n", 0))
		var cond_name:
			text = cond_name.replace("_", " ")
	return "not " + text if cond.get("not", false) else text


## Whether a dropdown entry is the block's condition. A numbered one must say the
## same in words (JSON gives back floats) and carry no "not" of its own.
static func _same_cond(entry: Variant, cond: Variant) -> bool:
	if entry is String:
		return cond is String and cond == entry
	return cond is Dictionary and not cond.has("not") and cond_text(cond) == cond_text(entry)


func _pill(text: String) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := HudStyle.panel(Color(HudStyle.CYAN, 0.55), Color(HudStyle.CYAN, 0.06), 8.0)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(HudStyle.label(text, 13, HudStyle.TEXT, "label"))
	return p


func _add_stepper(row: HBoxContainer) -> void:
	var minus := BlockEditor.flat_button("−", HudStyle.TEXT_DIM, 14)
	# Lifting goes from the surface (0) to the deepest layer; the rest count from 1.
	var lift: bool = block["op"] == "lift_to"
	var value := HudStyle.label(str(int(block["n"])), 14, HudStyle.TEXT, "mono")
	value.custom_minimum_size.x = 20
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := BlockEditor.flat_button("+", HudStyle.TEXT_DIM, 14)
	var step := func(d: int) -> void:
		block["n"] = clampi(int(block["n"]) + d, 0 if lift else 1, DEEPEST_LAYER if lift else N_MAX)
		value.text = str(block["n"])
		editor.edited()
	minus.pressed.connect(step.bind(-1))
	plus.pressed.connect(step.bind(1))
	row.add_child(minus)
	row.add_child(value)
	row.add_child(plus)
	var unit := HudStyle.label(UNITS.get(block["op"], ""), 12, HudStyle.TEXT_DIM, "label")
	row.add_child(unit)


func _add_condition(row: HBoxContainer, items: Array) -> void:
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.fit_to_longest_item = true
	BlockEditor.style_dropdown(pick)
	var selected := 0
	for i in items.size():
		pick.add_item(items[i][0], i)
		if _same_cond(items[i][1], block["cond"]) and items[i][2] == bool(block.get("not", false)):
			selected = i
	pick.select(selected)
	pick.item_selected.connect(func(i: int) -> void:
		block["cond"] = items[i][1].duplicate() if items[i][1] is Dictionary else items[i][1]
		if items[i][2]:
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
