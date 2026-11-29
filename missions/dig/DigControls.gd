extends Control
## The dig's right-hand column (CB-005 §5): the Manual and Program tabs, the manual
## keys, the commands in flight (under the keys, or under the HUD's rover numbers in
## the program tab, where the editor needs the room), ABORT and RETREAT, consumables
## and "run in background". It sits where the HUD's dig chrome leaves room for it, and draws the tabs only without that chrome.
## Owner: C.

signal command(op: String, to: int)
signal consumable(item: String)
signal background

## The HUD's dig column (hud/DigHud.gd editor_rect), in its 1600 x 900 space.
const TABS_WIDTH := 348.0
## Wider than the tab header: the block editor needs it, and the map ends left of it.
const WIDTH := 396.0
const TOP := 252.0
const BOTTOM := 668.0  # clear of the HUD's rover numbers
## Program tab: the commands in flight go below those numbers (they may wrap to two rows).
const UNDER_ROVER := 810.0
const QueueView := preload("res://missions/dig/DigQueue.gd")
const KEYS := {"move_up": "north", "move_left": "west", "move_down": "south", "move_right": "east",
	"primary": "drill", "use_powerup": "extract"}

var mode := "manual"  # "manual" | "program"
var editor: BlockEditor
var queue: Control = QueueView.new()
## The layer Earth last saw the rover on (the lift buttons count from it).
var layer := 1

var _manual := VBoxContainer.new()
var _program := VBoxContainer.new()
var _tabs := {}       # mode -> Button
var _items := {}      # consumable id -> Button
var _background: Button
var _locked := false
var _column := VBoxContainer.new()
var _shared := HBoxContainer.new()


func _init(autonomy: bool, can_leave: bool, draw_tabs: bool) -> void:
	_locked = not autonomy
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -HudStyle.INSET - WIDTH
	offset_right = -HudStyle.INSET
	offset_top = TOP
	offset_bottom = BOTTOM
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := _column
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	# The tab buttons lie over the HUD's tab header when it has one, unseen.
	var tabs := HBoxContainer.new()
	for id: String in ["manual", "program"]:
		var b := _button("PROGRAM · LOCKED" if id == "program" and _locked else id.to_upper(),
			func() -> void: set_mode(id))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not draw_tabs:
			b.modulate.a = 0.0
		tabs.add_child(b)
		_tabs[id] = b
	if draw_tabs:
		column.add_child(tabs)
	else:
		add_child(tabs)
		tabs.position = Vector2(WIDTH - TABS_WIDTH, 202.0 - TOP)
		tabs.size = Vector2(TABS_WIDTH, 36.0)
	_build_manual()
	column.add_child(_manual)
	editor = BlockEditor.new("dig_layers")
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_program.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_program.add_child(editor)
	column.add_child(_program)
	column.add_child(queue)
	var shared := _shared
	column.add_child(shared)
	for op: String in ["abort", "retreat"]:
		var b := _button(op.to_upper(), func() -> void: command.emit(op, -1))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shared.add_child(b)
	for item: String in ["deep_sonar", "brace_kit"]:
		var b := _button("", func() -> void: consumable.emit(item))
		shared.add_child(b)
		_items[item] = b
	_background = _button("RUN IN BACKGROUND", func() -> void: background.emit())
	_background.visible = can_leave
	_background.disabled = true
	_program.add_child(_background)
	set_mode("manual")


func set_mode(to: String) -> void:
	if to == "program" and _locked:
		return
	mode = to
	_manual.visible = to == "manual"
	_program.visible = to == "program"
	_place_queue()
	for id: String in _tabs:
		(_tabs[id] as Button).add_theme_color_override("font_color", HudStyle.CYAN if id == to else HudStyle.TEXT_DIM)


func _place_queue() -> void:
	var under := mode == "program"
	var parent: Control = self if under else _column
	if queue.get_parent() != parent:
		queue.get_parent().remove_child(queue)
		parent.add_child(queue)
		if not under:
			_column.move_child(queue, _shared.get_index())
	queue.max_rows = 2 if under else 4
	if under:
		queue.position = Vector2(WIDTH - TABS_WIDTH, UNDER_ROVER - TOP)
		queue.size = Vector2(TABS_WIDTH, queue.custom_minimum_size.y)


## A program has been sent: it can now be left running.
func uploaded() -> void:
	_background.disabled = false


func set_items(carried: Dictionary) -> void:
	for item: String in _items:
		var n := int(carried.get(item, 0))
		var b: Button = _items[item]
		b.text = "%s ×%d" % ["SONAR" if item == "deep_sonar" else "BRACE", n]
		b.visible = n > 0


func _unhandled_input(event: InputEvent) -> void:
	if mode != "manual" or not event.is_pressed() or event.is_echo():
		return
	for action: String in KEYS:
		if event.is_action(action):
			command.emit(KEYS[action], -1)
			get_viewport().set_input_as_handled()
			return
	var key := event as InputEventKey
	if key != null and key.physical_keycode in [KEY_R, KEY_F]:
		command.emit("lift", layer + (-1 if key.physical_keycode == KEY_R else 1))
		get_viewport().set_input_as_handled()


func _build_manual() -> void:
	_manual.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_manual.add_theme_constant_override("separation", 6)
	var hint := HudStyle.label("Each key sends one command; it arrives a delay later."
		+ ("\nPrograms unlock with Autonomy (Sensor Mast)." if _locked else ""), 15, HudStyle.TEXT_DIM, "label")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_manual.add_child(hint)
	var grid := GridContainer.new()
	grid.columns = 3
	_manual.add_child(grid)
	for entry: Array in [["", ""], ["W", "north"], ["", ""], ["A", "west"], ["S", "south"], ["D", "east"],
			["SPACE · DRILL", "drill"], ["E · EXTRACT", "extract"], ["", ""]]:
		if entry[1] == "":
			grid.add_child(Control.new())
			continue
		var b := _button(entry[0], func() -> void: command.emit(entry[1], -1))
		b.custom_minimum_size = Vector2(108, 38)
		grid.add_child(b)
	var lift := HBoxContainer.new()
	_manual.add_child(lift)
	for step: Array in [["R · LIFT UP", -1], ["F · LIFT DOWN", 1]]:
		var b := _button(step[0], func() -> void: command.emit("lift", layer + int(step[1])))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lift.add_child(b)


## Space must drill, not press whatever was clicked last: no button takes focus.
func _button(text: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", HudStyle.font("cond_bold"))
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(pressed)
	return b
