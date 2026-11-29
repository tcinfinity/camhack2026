class_name BlockEditor
extends PanelContainer
## The block editor (build prompt §5.3): a palette, the program as a nested list of
## BlockRows, and Upload. Drag and drop uses Godot's built-in _get_drag_data /
## _can_drop_data / _drop_data. The program (CONTRACTS §5) is the source of truth; the
## rows are rebuilt from it after every structural change.
##
## Drag data: {"kind": "new", "op": String} from the palette,
##            {"kind": "move", "path": Array} from a program row.
##
## The mission connects upload_requested and feeds telemetry to show_telemetry(), so the
## highlight of the running block is as late as everything else Earth sees.

signal upload_requested(program: Array, program_name: String)
## "abort" | "retreat" (CB-001 §5.3): the mission sends it through Link.
signal interrupt_requested(type: String)
## Dig editor only (CB-002 §5.2): dry-run the program, or use a consumable by hand.
signal simulate_requested
signal consumable_requested(item: String)

## "" (mining), "dig" (side-on) or "dig_layers" (CB-005).
var kind := ""
var program: Array = []
var palette: BlockPalette

var _list_root: VBoxContainer
var _scroll: ScrollContainer
var _name_label: Label
var _footer: Label
var _state_label: Label
var _upload_button: Button
var _probe_button: Button
var _note_label: Label
var _interrupts := {}  # "abort" | "retreat" -> Button
var _rows := {}  # ProgramModel.path_key(block path) -> BlockRow
var _slots := {}  # ProgramModel.path_key(list path) -> DropSlot
var _uploads := 0
var _uploaded_json := ""
var _matches_upload := false
var _active_key := ""


func _init(editor_kind := "") -> void:
	kind = editor_kind
	add_theme_stylebox_override("panel", HudStyle.panel())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	head.add_child(HudStyle.label("PROGRAM", 12, HudStyle.TEXT_DIM, "caps"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_name_label = HudStyle.label("", 13, HudStyle.TEXT, "mono")
	head.add_child(_name_label)
	var clear := flat_button("CLEAR", HudStyle.TEXT_DIM, 11)
	clear.tooltip_text = "Remove every block"
	clear.pressed.connect(func() -> void: set_program([]))
	head.add_child(clear)

	var ops: Array[String] = BlockPalette.OPS
	if is_dig():
		ops = BlockPalette.LAYER_OPS if kind == "dig_layers" else BlockPalette.DIG_OPS
	palette = BlockPalette.new(self, ops)
	col.add_child(palette)
	col.add_child(HudStyle.label("drag blocks below · drag back to the palette to delete", 11,
		HudStyle.TEXT_DIM, "label"))

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)
	_list_root = VBoxContainer.new()
	_list_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_root.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list_root)

	var stop_row := HBoxContainer.new()
	stop_row.add_theme_constant_override("separation", 8)
	col.add_child(stop_row)
	var stop_label := HudStyle.label("INTERRUPT", 11, HudStyle.TEXT_DIM, "caps")
	stop_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stop_row.add_child(stop_label)
	for type: String in ["abort", "retreat"]:
		var b := _make_interrupt_button(type)
		b.pressed.connect(func() -> void: interrupt_requested.emit(type))
		stop_row.add_child(b)
		_interrupts[type] = b
	if is_dig():
		# Below the shadow nothing reaches the bot, so no interrupts: a dry run and,
		# while the link is up, consumables by hand.
		stop_row.visible = false
		var dig_row := HBoxContainer.new()
		dig_row.add_theme_constant_override("separation", 8)
		col.add_child(dig_row)
		var sim := _make_plain_button("SIMULATE ON MAPPED AREA", HudStyle.TEXT)
		sim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sim.pressed.connect(func() -> void: simulate_requested.emit())
		dig_row.add_child(sim)
		_probe_button = _make_plain_button("", HudStyle.AMBER)
		_probe_button.pressed.connect(func() -> void: consumable_requested.emit("echo_probe"))
		dig_row.add_child(_probe_button)
		set_probes(0)
		_note_label = HudStyle.label("", 13, HudStyle.TEXT_DIM, "label")
		_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(_note_label)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	col.add_child(foot)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	foot.add_child(info)
	_footer = HudStyle.label("", 12, HudStyle.TEXT_DIM, "mono")
	info.add_child(_footer)
	_state_label = HudStyle.label("", 12, HudStyle.AMBER, "mono")
	info.add_child(_state_label)
	_upload_button = _make_upload_button()
	_upload_button.pressed.connect(upload)
	foot.add_child(_upload_button)
	_rebuild()


## Replaces the program (deep copy) and rebuilds the rows.
func set_program(new_program: Array) -> void:
	program = new_program.duplicate(true)
	edited()
	_rebuild()


func row(path: Array) -> BlockRow:
	return _rows.get(ProgramModel.path_key(path))


func slot(list_path: Array) -> DropSlot:
	return _slots.get(ProgramModel.path_key(list_path))


## Whether `data` may be dropped into the list at `list_path`.
func accepts(data: Variant, list_path: Array) -> bool:
	if not data is Dictionary:
		return false
	match data.get("kind", ""):
		"new":
			return true
		"move":
			return not ProgramModel.starts_with(list_path, data["path"])
	return false


func drop(data: Dictionary, list_path: Array, index: int) -> void:
	if not accepts(data, list_path):
		return
	if data["kind"] == "new":
		ProgramModel.insert(program, list_path, index, _new_block(data["op"]))
	else:
		ProgramModel.move(program, data["path"], list_path, index)
	_changed()


func delete_block(path: Array) -> void:
	ProgramModel.remove(program, path)
	_changed()


func is_dig() -> bool:
	return kind == "dig" or kind == "dig_layers"


func _new_block(op: String) -> Dictionary:
	var block := ProgramModel.new_block(op)
	if not is_dig():
		return block
	match op:
		"drill":
			block["n"] = 1
		"if":
			block["cond"] = "gas_ahead"
		"repeat_until":
			block["cond"] = "cargo_full"
		"use":
			if kind == "dig_layers":
				block["item"] = "deep_sonar"
	return block


## Dig: echo probes left to use by hand.
func set_probes(count: int) -> void:
	if _probe_button != null:
		_probe_button.text = "ECHO PROBE ×%d" % count
		_probe_button.disabled = count <= 0


## Dig: what the dry run found, or that the bot did not hear an upload.
func show_note(text: String, color := HudStyle.TEXT_DIM) -> void:
	if _note_label != null:
		_note_label.text = text
		_note_label.add_theme_color_override("font_color", color)


## Dig: the upload button says when the program would arrive.
func set_arrival(seconds: float) -> void:
	_upload_button.text = "UPLOAD · ARRIVES IN %.1fs" % seconds


func version_name(upload_number: int) -> String:
	return "DIG_DEEP v%d" % upload_number if is_dig() else "PRG-%02d" % upload_number


## Rows call this after editing a value in place (n, condition).
func edited() -> void:
	_matches_upload = _uploads > 0 and JSON.stringify(program) == _uploaded_json
	if not _matches_upload:
		_clear_highlight()
	_update_footer()


func upload() -> void:
	_uploads += 1
	var program_name := version_name(_uploads)
	_uploaded_json = JSON.stringify(program)
	_matches_upload = true
	upload_requested.emit(program.duplicate(true), program_name)
	Audio.sfx("click")
	_update_footer()


## Telemetry from the rover: the path of the running block and program_state.
func interrupt_button(type: String) -> Button:
	return _interrupts.get(type)


## program_name from telemetry: "RETREAT" and "ABORTED" are named on the state line.
func show_telemetry(active_path: Array, state: String, program_name := "") -> void:
	var key := ProgramModel.path_key(active_path)
	var craft := "BOT" if is_dig() else "ROVER"
	var mode := ""
	if _matches_upload and not active_path.is_empty():
		mode = "crash" if state == "crashed" else ("run" if state == "running" else "")
	if mode == "":
		key = ""
	var moved := key != _active_key
	if moved:
		_clear_highlight()
	_active_key = key
	var r: BlockRow = _rows.get(key)
	if r != null:
		r.active = mode
		if moved and _scroll.is_inside_tree():
			_scroll.ensure_control_visible(r)
	match state if program_name not in ["RETREAT", "ABORTED"] else program_name:
		"RETREAT":
			_state_label.text = "ROVER RETREATING · T−%.1f s" % Link.displayed_age() if state == "running" \
				else "RETREAT FINISHED"
		"ABORTED":
			_state_label.text = "PROGRAM ABORTED"
		"running":
			_state_label.text = "%s RUNNING · T−%.1f s" % [craft, Link.displayed_age()] if _matches_upload \
				else "%s RUNNING AN OLDER UPLOAD" % craft
		"crashed":
			_state_label.text = "%s CRASHED · program stopped" % craft
		"done":
			_state_label.text = "PROGRAM FINISHED"
		_:
			_state_label.text = ""
	_state_label.add_theme_color_override("font_color",
		HudStyle.RED if state == "crashed" else HudStyle.AMBER)


func _clear_highlight() -> void:
	var r: BlockRow = _rows.get(_active_key)
	if r != null:
		r.active = ""
	_active_key = ""


func _changed() -> void:
	edited()
	# Drops arrive inside a row's own callback, so rebuild after it returns.
	_rebuild.call_deferred()


func _rebuild() -> void:
	for child in _list_root.get_children():
		_list_root.remove_child(child)
		child.queue_free()
	_rows.clear()
	_slots.clear()
	_active_key = ""
	_build_list(program, [], _list_root)
	_update_footer()


func _build_list(list: Array, list_path: Array, into: VBoxContainer) -> void:
	for i in list.size():
		var block: Dictionary = list[i]
		var path := list_path + [i]
		var r := BlockRow.new(self, path, block)
		into.add_child(r)
		_rows[ProgramModel.path_key(path)] = r
		for child: String in ProgramModel.child_lists(block):
			if child == "else":
				var label := HudStyle.label("ELSE", 11, HudStyle.TEXT_DIM, "caps")
				label.add_theme_constant_override("line_spacing", 0)
				var pad := MarginContainer.new()
				pad.add_theme_constant_override("margin_left", 12)
				pad.add_child(label)
				into.add_child(pad)
			var nest := Nest.new()
			into.add_child(nest)
			var inner := VBoxContainer.new()
			inner.add_theme_constant_override("separation", 4)
			nest.add_child(inner)
			_build_list(block.get(child, []), path + [child], inner)
	var s := DropSlot.new(self, list_path, list.size(), 56.0 if list_path.is_empty() else 26.0)
	into.add_child(s)
	_slots[ProgramModel.path_key(list_path)] = s


func _update_footer() -> void:
	if _footer == null:
		return
	var bytes := JSON.stringify(program).length()
	var transit := Link.delay + bytes / Tuning.BANDWIDTH_BYTES_PER_S
	_footer.text = "%d B · uplink ≈ %.1f s" % [bytes, transit]
	_name_label.text = version_name(_uploads if _matches_upload else _uploads + 1)
	_name_label.add_theme_color_override("font_color",
		HudStyle.CYAN if _matches_upload else HudStyle.TEXT)
	if _uploads > 0 and not _matches_upload:
		_state_label.text = "EDITED · not uploaded"
		_state_label.add_theme_color_override("font_color", HudStyle.TEXT_DIM)
	_upload_button.disabled = program.is_empty()


func _make_upload_button() -> Button:
	var b := Button.new()
	b.text = "UPLOAD"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(128, 40)
	b.add_theme_font_override("font", HudStyle.font("bold"))
	b.add_theme_font_size_override("font_size", 15)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, HudStyle.CYAN)
	b.add_theme_color_override("font_disabled_color", Color(HudStyle.TEXT_DIM, 0.5))
	var alphas := {"normal": 0.10, "hover": 0.22, "pressed": 0.34, "disabled": 0.0}
	for state: String in alphas:
		var sb := HudStyle.panel(HudStyle.CYAN if state != "disabled" else HudStyle.BORDER,
			Color(HudStyle.CYAN, alphas[state]), 8.0)
		b.add_theme_stylebox_override(state, sb)
	b.icon = null
	return b


func _make_plain_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(140, 30)
	b.add_theme_font_override("font", HudStyle.font("bold"))
	b.add_theme_font_size_override("font_size", 13)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, color)
	b.add_theme_color_override("font_disabled_color", Color(HudStyle.TEXT_DIM, 0.4))
	var alphas := {"normal": 0.05, "hover": 0.16, "pressed": 0.28, "disabled": 0.0}
	for state: String in alphas:
		b.add_theme_stylebox_override(state, HudStyle.panel(Color(color, 0.6), Color(color, alphas[state]), 4.0))
	return b


## ABORT (red) and RETREAT (amber): small outlined buttons, never focused.
func _make_interrupt_button(type: String) -> Button:
	var color := HudStyle.RED if type == "abort" else HudStyle.AMBER
	var b := Button.new()
	b.text = type.to_upper()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(96, 26)
	b.tooltip_text = "Stop the program now" if type == "abort" else "Drive back to the base pad"
	b.add_theme_font_override("font", HudStyle.font("bold"))
	b.add_theme_font_size_override("font_size", 12)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, color)
	var alphas := {"normal": 0.06, "hover": 0.18, "pressed": 0.3}
	for state: String in alphas:
		b.add_theme_stylebox_override(state, HudStyle.panel(Color(color, 0.8), Color(color, alphas[state]), 4.0))
	return b


## A text-only button in HUD style that never takes keyboard focus (so WASD and Space
## keep driving the rover).
static func flat_button(text: String, color: Color, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", HudStyle.font("mono"))
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", HudStyle.CYAN)
	b.add_theme_color_override("font_pressed_color", HudStyle.CYAN)
	var none := StyleBoxEmpty.new()
	none.set_content_margin_all(2)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, none)
	return b


static func style_dropdown(pick: OptionButton) -> void:
	pick.add_theme_font_override("font", HudStyle.font("label"))
	pick.add_theme_font_size_override("font_size", 13)
	pick.add_theme_color_override("font_color", HudStyle.AMBER)
	pick.add_theme_color_override("font_hover_color", HudStyle.AMBER)
	pick.add_theme_color_override("font_pressed_color", HudStyle.AMBER)
	for state: String in ["normal", "hover", "pressed"]:
		var sb := HudStyle.panel(Color(HudStyle.AMBER, 0.5 if state == "normal" else 0.9),
			Color(HudStyle.AMBER, 0.08), 1.0)
		sb.content_margin_left = 6
		pick.add_theme_stylebox_override(state, sb)
	var popup := pick.get_popup()
	popup.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.BORDER,
		Color(HudStyle.PANEL_BG, 0.96), 4.0))
	popup.add_theme_font_override("font", HudStyle.font("label"))
	popup.add_theme_font_size_override("font_size", 13)
	popup.add_theme_color_override("font_color", HudStyle.TEXT)
	popup.add_theme_color_override("font_hover_color", HudStyle.AMBER)


static func drag_preview(op: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.CYAN, HudStyle.PANEL_BG, 6.0))
	p.add_child(HudStyle.label(BlockRow.NAMES.get(op, op), 13, HudStyle.CYAN, "bold"))
	return p


## The indented child list of a repeat / if block, with a thin guide line on its left.
class Nest:
	extends MarginContainer

	func _init() -> void:
		add_theme_constant_override("margin_left", 18)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		draw_line(Vector2(7, 0), Vector2(7, size.y - 4), Color(HudStyle.TEXT, 0.35), 1.0)
