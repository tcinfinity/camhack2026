class_name SettingsMenu
extends CanvasLayer
## Esc anywhere: pauses the game and opens graphics, frame-rate and volume
## settings (GraphicsSettings). Esc or Resume closes it. Changes apply at once and are
## saved. While Main runs a game (anywhere past the splash) it also offers to save
## and return to the main menu, asking first in a mission. Also draws the optional FPS counter and the "Press Esc for settings"
## hint at the top left. Created by Controls, so it exists in every scene.
##
## Also, anywhere: M mutes every sound and M again gives the sliders' levels back
## (for the session; nothing saved), with a note at the top. And every way out of
## the game (the menu's and the splash's Quit, the window's close and Cmd+Q) asks
## "Are you sure?" over a short glitch flash, and QUIT plays the glitch out to
## black. Unattended runs (headless, --autoplay, --soak, captures) quit at once.

signal closed

const WIDTH := 460.0
## The hint's top-left corner: the HUD's left inset, above the link block
## (which starts at HUD.TOP), so it never covers the clocks.
const HINT_POS := Vector2(HudStyle.INSET, 10.0)
const HINT_SIZE := 14

var _root: Control
var _rows: Dictionary = {}   # setting id -> OptionButton
var _sliders: Dictionary = {}  # audio channel -> HSlider
var _resume: Button
## The running game (Main), or null: can_return_to_title(), mission_running(),
## return_to_title().
var host: Node
var title_button: Button
var stay_button: Button
var leave_button: Button
var _foot: Control
var _ask_box: VBoxContainer  # the confirm, in the foot's place
var _ask: Label
var _fps: Label
## "Press Esc for settings", top left in every scene; hidden while the menu is open.
var hint: Control
var _was_paused := false
## Focus before opening, given back on close (keyboard play on the splash).
var _focus_before: Control
## Where choose() saves (tests point it elsewhere).
var save_path := GraphicsSettings.PATH
## Ask before quitting (false when nobody is there to answer). Holds the window's
## close request back while true.
var ask_before_quit := false: set = _set_ask_before_quit
## How the game quits in the end; tests put a stand-in here.
var quit_now := Callable()
var title_button_row: HBoxContainer
var menu_quit_button: Button
var stay_quit_button: Button
var quit_button: Button
var _mute_note: Label
var _mute_row: Control  # [M] and the note, top right
var _mute_note_left := 0.0
var _quit_layer: CanvasLayer
var _quit_ask: Label
var _quit_was_paused := false
var _quitting := false
var _glitch: Transition
const MUTE_NOTE_S := 1.6      # SOUND ON shows this long; MUTED stays
const QUIT_FLASH_S := 0.25
const QUIT_FLASH_PEAK := 0.35  # how far the strips brush in (1 = black)
const UNATTENDED_ARGS: Array[String] = ["--autoplay", "--soak", "--capture", "--write-movie"]


func _init() -> void:
	layer = 120   # above the HUD and the dev panel
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "SettingsMenu"


func _ready() -> void:
	_build()
	add_child(GraphicsQuality.new())   # the quality in every scene
	_root.visible = false
	GraphicsSettings.current.apply(get_tree())
	get_tree().node_added.connect(_on_node_added)
	_build_quit_prompt()
	ask_before_quit = asks_before_quit(DisplayServer.get_name() == "headless", OS.get_cmdline_user_args())
	_sync()


func is_open() -> bool:
	return _root.visible


func open() -> void:
	if is_open():
		return
	_was_paused = get_tree().paused
	var owner_now := get_viewport().gui_get_focus_owner()
	_focus_before = owner_now if owner_now != null and not _root.is_ancestor_of(owner_now) else null
	get_tree().paused = true
	_sync()
	_show_ask(false)
	title_button.visible = is_instance_valid(host) and host.can_return_to_title()
	_root.visible = true
	hint.visible = false
	_resume.grab_focus.call_deferred()


func close() -> void:
	if not is_open():
		return
	_root.visible = false
	hint.visible = true
	get_tree().paused = _was_paused
	if is_instance_valid(_focus_before) and _focus_before.is_visible_in_tree():
		_focus_before.grab_focus.call_deferred()
	_focus_before = null
	closed.emit()


## The confirm's line, or "" when it is not up.
func confirm_text() -> String:
	return _ask.text if _ask_box.visible else ""


func _on_title_pressed() -> void:
	if host.mission_running():
		_show_ask(true)
		stay_button.grab_focus.call_deferred()
	else:
		_return_to_title()


func _return_to_title() -> void:
	_focus_before = null  # the screen it was on is going
	close()
	if is_instance_valid(host):
		host.return_to_title()


func _show_ask(on: bool) -> void:
	_ask_box.visible = on
	_foot.visible = not on


# --- mute ---------------------------------------------------------------------

func is_muted() -> bool:
	return AudioSettings.muted


## What the note at the top says (or last said).
func mute_note() -> String:
	return _mute_note.text


func toggle_mute() -> void:
	AudioSettings.muted = not AudioSettings.muted
	var master := AudioServer.get_bus_index("Master")
	# A slider at zero is the player's own silence: unmuting keeps it.
	AudioServer.set_bus_mute(master, AudioSettings.muted or AudioServer.get_bus_volume_db(master) <= -79.9)
	_mute_note.text = "MUTED" if AudioSettings.muted else "SOUND ON"
	HudStyle.recolor(_mute_note, HudStyle.AMBER if AudioSettings.muted else HudStyle.TEXT_DIM)
	_mute_row.visible = true
	_mute_note_left = MUTE_NOTE_S


## Before the GUI: M is for no button. A text field being typed in keeps it.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != KEY_M \
			or key.ctrl_pressed or key.meta_pressed or key.alt_pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	get_viewport().set_input_as_handled()
	toggle_mute()


# --- quit ---------------------------------------------------------------------

## False for tests, unattended runs and captures, which must quit at once.
static func asks_before_quit(headless: bool, args: PackedStringArray) -> bool:
	return not headless and not Array(args).any(func(a: String) -> bool:
		return a.get_slice("=", 0) in UNATTENDED_ARGS)


func _set_ask_before_quit(on: bool) -> void:
	ask_before_quit = on
	if is_inside_tree():
		get_tree().auto_accept_quit = not on


func quit_prompt_open() -> bool:
	return _quit_layer.visible


func quit_question() -> String:
	return _quit_ask.text


## Every Quit comes here.
func request_quit() -> void:
	if _quitting:
		return
	if not ask_before_quit:
		_quit()
		return
	if quit_prompt_open():
		return
	_quit_was_paused = get_tree().paused
	get_tree().paused = true
	_quit_layer.visible = true
	hint.visible = false
	_glitch.flash(QUIT_FLASH_S, QUIT_FLASH_PEAK)
	stay_quit_button.grab_focus.call_deferred()


## STAY: back to whatever was there, the Esc menu included.
func close_quit_prompt() -> void:
	if not quit_prompt_open():
		return
	_quit_layer.visible = false
	get_tree().paused = _quit_was_paused
	if is_open():
		menu_quit_button.grab_focus.call_deferred()


## QUIT: the glitch to black, then out.
func _confirm_quit() -> void:
	_quitting = true
	stay_quit_button.disabled = true
	quit_button.disabled = true
	_glitch.play(_quit)


func _quit() -> void:
	_quitting = true
	if quit_now.is_valid():
		quit_now.call()
		_quitting = false
		return
	# What stops the sounds on a close request (a stream left playing leaks).
	get_tree().auto_accept_quit = true
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree() and not get_tree().auto_accept_quit:
		request_quit()


## Unhandled, so a scene that uses Esc itself (the globe closing a briefing) and
## an open dropdown (Esc closes just the list) win.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if quit_prompt_open():
			if not _quitting:
				close_quit_prompt()
		elif is_open():
			close()
		else:
			open()


func _process(delta: float) -> void:
	if _mute_note_left > 0.0:
		_mute_note_left -= delta
	_mute_row.visible = AudioSettings.muted or _mute_note_left > 0.0
	# Not on the judged demo's frames; Esc still opens the menu.
	hint.visible = not is_open() and not quit_prompt_open() and not GameState.demo_mode
	if _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()


## A new native-size view (the globe's) picks up the resolution scale.
func _on_node_added(node: Node) -> void:
	if node is SubViewport and not node.get_parent() is FeedView:
		GraphicsSettings.current.scale_viewport(node, true)


# --- settings -----------------------------------------------------------------

## Sets one audio channel (0..1) at once; release_volume() saves it.
func set_volume(id: String, v: float) -> void:
	GraphicsSettings.current.volumes[id] = v
	AudioSettings.set_channel(id, v)
	_sync_slider(id)


## A slider was let go: save, and let the player hear the level.
func release_volume(id: String) -> void:
	GraphicsSettings.current.save_file(save_path)
	Audio.preview(id)


## Shows what is playing (in --demo that is the game's mix, not the saved one).
func _sync_slider(id: String) -> void:
	var bus := AudioServer.get_bus_index(AudioSettings.CHANNELS[id][1][0])
	var s: HSlider = _sliders[id]
	var v := float(GraphicsSettings.current.volumes[id])
	if bus != -1:
		# by level, not mute: M mutes without moving the slider
		var db := AudioServer.get_bus_volume_db(bus)
		v = 0.0 if db <= -79.9 else db_to_linear(db)
	s.set_value_no_signal(v)
	(s.get_meta("value_label") as Label).text = "%d%%" % roundi(s.value * 100.0)


## Sets one setting by id and option index, applies and saves (also used by tests).
func choose(id: String, index: int) -> void:
	var g := GraphicsSettings.current
	match id:
		"quality":
			g.quality = index
		"scale":
			g.render_scale = GraphicsSettings.SCALES[index]
		"display":
			g.display = index
		"vsync":
			g.vsync = index == 0
		"max_fps":
			g.max_fps = GraphicsSettings.FPS_CAPS[index]
		"show_fps":
			g.show_fps = index == 0
	g.apply(get_tree())
	g.save_file(save_path)
	_sync()


## Shows the current values.
func _sync() -> void:
	var g := GraphicsSettings.current
	_select("quality", g.quality)
	_select("scale", _nearest(GraphicsSettings.SCALES, g.render_scale))
	_select("display", g.display)
	_select("vsync", 0 if g.vsync else 1)
	var fps_i := GraphicsSettings.FPS_CAPS.find(g.max_fps)
	_select("max_fps", fps_i if fps_i != -1 else GraphicsSettings.FPS_CAPS.size() - 1)
	_select("show_fps", 0 if g.show_fps else 1)
	_fps.visible = g.show_fps
	for id: String in _sliders:
		_sync_slider(id)


func _select(id: String, index: int) -> void:
	var b: OptionButton = _rows[id]
	if b.selected != index:
		b.select(index)


static func _nearest(values: Array[float], v: float) -> int:
	var best := 0
	for i in values.size():
		if absf(values[i] - v) < absf(values[best] - v):
			best = i
	return best


# --- layout -------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.04, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.BORDER, Color(HudStyle.PANEL_BG, 0.94), 26.0))
	panel.custom_minimum_size.x = WIDTH
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	box.add_child(HudStyle.text("Paused", 13, HudStyle.AMBER, "caps"))
	box.add_child(HudStyle.text("Settings", 34, HudStyle.TEXT, "bold"))
	box.add_child(_rule())

	var scales := PackedStringArray()
	for s in GraphicsSettings.SCALES:
		scales.append("%d%%" % roundi(s * 100.0))
	var caps := PackedStringArray()
	for c in GraphicsSettings.FPS_CAPS:
		caps.append(str(c) if c > 0 else "Unlimited")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	_add_row(grid, "quality", "Graphics quality", PackedStringArray(GraphicsSettings.QUALITY_NAMES))
	_add_row(grid, "scale", "Resolution scale", scales)
	_add_row(grid, "display", "Display", PackedStringArray(GraphicsSettings.DISPLAY_NAMES))
	_add_row(grid, "vsync", "VSync", PackedStringArray(["On", "Off"]))
	_add_row(grid, "max_fps", "Max FPS", caps)
	_add_row(grid, "show_fps", "FPS counter", PackedStringArray(["On", "Off"]))
	var note := HudStyle.text("Quality sets shadows, ambient occlusion, fog and glow. Resolution scale "
			+ "applies to full-resolution views; the rover's low-res camera keeps its look.", 13, HudStyle.TEXT_DIM, "label")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = WIDTH
	box.add_child(note)
	box.add_child(_rule())
	_add_sliders(box, "Volume", ["master", "music", "sfx"])
	_add_sliders(box, "Voices", ["narration", "radio", "solkin"])
	box.add_child(_rule())

	var bottom := VBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	box.add_child(bottom)
	_foot = VBoxContainer.new()
	bottom.add_child(_foot)
	var foot := HBoxContainer.new()
	_foot.add_child(foot)
	_resume = Button.new()
	_resume.text = "RESUME"
	_style_button(_resume)
	_resume.pressed.connect(close)
	foot.add_child(_resume)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	var hint := HudStyle.text("Esc · resume", 13, HudStyle.TEXT_DIM, "caps")
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(hint)
	title_button = Button.new()
	title_button.text = "SAVE AND RETURN TO MAIN MENU"
	_style_button(title_button)
	title_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_button.pressed.connect(_on_title_pressed)
	title_button_row = HBoxContainer.new()
	_foot.add_child(title_button_row)
	title_button_row.add_child(title_button)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_button_row.add_child(gap)
	menu_quit_button = Button.new()
	menu_quit_button.text = "QUIT"
	_style_button(menu_quit_button)
	menu_quit_button.custom_minimum_size.x = 0.0
	menu_quit_button.pressed.connect(request_quit)
	title_button_row.add_child(menu_quit_button)
	_build_ask(bottom)

	_fps = HudStyle.text("", 13, HudStyle.TEXT_DIM, "mono")
	_fps.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fps.position.y = 10.0
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fps)
	_build_hint()
	_build_mute_note()


func _build_ask(parent: Control) -> void:
	_ask_box = VBoxContainer.new()
	_ask_box.visible = false
	parent.add_child(_ask_box)
	_ask = HudStyle.text("Leave the mission? Unbanked cargo is lost.", 17, HudStyle.AMBER, "label")
	_ask_box.add_child(_ask)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	_ask_box.add_child(row)
	stay_button = Button.new()
	stay_button.text = "STAY"
	stay_button.pressed.connect(func() -> void:
		_show_ask(false)
		title_button.grab_focus.call_deferred())
	leave_button = Button.new()
	leave_button.text = "LEAVE"
	leave_button.pressed.connect(_return_to_title)
	for b: Button in [stay_button, leave_button]:
		_style_button(b)
		row.add_child(b)


## [M] MUTED at the top right, as the Esc hint is drawn at the top left.
func _build_mute_note() -> void:
	var row := HBoxContainer.new()
	row.name = "MuteNote"
	row.add_theme_constant_override("separation", 7)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_right = -HudStyle.INSET
	row.offset_left = -HudStyle.INSET
	row.offset_top = HINT_POS.y
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_key_box("M"))
	_mute_note = HudStyle.text("", HINT_SIZE + 2, HudStyle.AMBER, "caps_bold")
	row.add_child(_mute_note)
	row.visible = false
	add_child(row)
	_mute_row = row


func _key_box(text: String) -> PanelContainer:
	var key := PanelContainer.new()
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = Color(HudStyle.CYAN, 0.8)
	box.set_border_width_all(1)
	box.content_margin_left = 6.0
	box.content_margin_right = 4.0
	key.add_theme_stylebox_override("panel", box)
	key.add_child(HudStyle.text(text, HINT_SIZE, HudStyle.CYAN, "caps_bold"))
	return key


## The quit prompt: over everything, the Esc menu included, with its own glitch.
func _build_quit_prompt() -> void:
	_quit_layer = CanvasLayer.new()
	_quit_layer.layer = layer + 1
	_quit_layer.visible = false
	add_child(_quit_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quit_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.04, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.BORDER, Color(HudStyle.PANEL_BG, 0.96), 26.0))
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	_quit_ask = HudStyle.text("Are you sure you want to quit?", 24, HudStyle.TEXT, "bold")
	box.add_child(_quit_ask)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	stay_quit_button = Button.new()
	stay_quit_button.text = "STAY"
	stay_quit_button.pressed.connect(close_quit_prompt)
	quit_button = Button.new()
	quit_button.text = "QUIT"
	quit_button.pressed.connect(_confirm_quit)
	for b: Button in [stay_quit_button, quit_button]:
		_style_button(b)
		row.add_child(b)
	_glitch = Transition.new()
	_glitch.layer = layer + 2
	add_child(_glitch)


## PRESS [ESC] FOR SETTINGS: small spaced caps like the HUD's labels, the key in
## a thin cyan outline like the camera badge.
func _build_hint() -> void:
	var row := HBoxContainer.new()
	row.name = "EscHint"
	row.add_theme_constant_override("separation", 7)
	row.position = HINT_POS
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(HudStyle.text("Press", HINT_SIZE, HudStyle.TEXT_DIM, "caps_bold"))
	var key := PanelContainer.new()
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = Color(HudStyle.CYAN, 0.8)
	box.set_border_width_all(1)
	box.content_margin_left = 6.0
	box.content_margin_right = 4.0
	key.add_theme_stylebox_override("panel", box)
	key.add_child(HudStyle.text("Esc", HINT_SIZE, HudStyle.CYAN, "caps_bold"))
	row.add_child(key)
	row.add_child(HudStyle.text("for settings", HINT_SIZE, HudStyle.TEXT_DIM, "caps_bold"))
	add_child(row)
	hint = row


func _add_sliders(box: VBoxContainer, title: String, ids: Array) -> void:
	box.add_child(HudStyle.text(title, 13, HudStyle.CYAN, "caps"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	box.add_child(grid)
	for id: String in ids:
		var l := HudStyle.text(AudioSettings.CHANNELS[id][0], 16, HudStyle.TEXT, "label")
		l.custom_minimum_size.x = 150.0
		grid.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = 1.0
		s.custom_minimum_size = Vector2(220.0, 22.0)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(s)
		var value := HudStyle.text("100%", 13, HudStyle.TEXT_DIM, "mono")
		value.custom_minimum_size.x = 46.0
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(value)
		s.set_meta("value_label", value)
		s.value_changed.connect(func(v: float) -> void: set_volume(id, v))
		s.drag_ended.connect(func(_changed: bool) -> void: release_volume(id))
		s.gui_input.connect(func(e: InputEvent) -> void:  # keys end no drag
			if e.is_action_released("ui_left") or e.is_action_released("ui_right"):
				release_volume(id))
		_sliders[id] = s


func _add_row(grid: GridContainer, id: String, title: String, options: PackedStringArray) -> void:
	var l := HudStyle.text(title, 17, HudStyle.TEXT, "label")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(l)
	var b := OptionButton.new()
	for o in options:
		b.add_item(o)
	b.custom_minimum_size = Vector2(170.0, 34.0)
	b.add_theme_font_override("font", HudStyle.font("label", 16))
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", HudStyle.TEXT)
	b.add_theme_color_override("font_hover_color", HudStyle.CYAN)
	b.add_theme_color_override("font_focus_color", HudStyle.CYAN)
	b.add_theme_color_override("font_pressed_color", HudStyle.CYAN)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb := HudStyle.panel(Color(HudStyle.CYAN, 0.9 if state == "focus" else 0.45 if state == "hover" else 0.2),
				Color(HudStyle.TEXT, 0.0 if state == "focus" else 0.07), 6.0)
		sb.content_margin_left = 10.0
		b.add_theme_stylebox_override(state, sb)
	var popup := b.get_popup()
	popup.add_theme_stylebox_override("panel", HudStyle.panel(Color(HudStyle.CYAN, 0.45), Color(HudStyle.PANEL_BG, 0.98), 4.0))
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(HudStyle.CYAN, 0.14)
	popup.add_theme_stylebox_override("hover", hover)
	popup.add_theme_font_override("font", HudStyle.font("label"))
	popup.add_theme_font_size_override("font_size", 16)
	popup.add_theme_color_override("font_color", HudStyle.TEXT)
	popup.add_theme_color_override("font_hover_color", HudStyle.CYAN)
	b.item_selected.connect(func(i: int) -> void: choose(id, i))
	grid.add_child(b)
	_rows[id] = b


func _style_button(b: Button) -> void:
	b.flat = true
	b.custom_minimum_size = Vector2(150.0, 38.0)
	b.add_theme_font_override("font", HudStyle.font("caps_bold", 20))
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", HudStyle.TEXT)
	b.add_theme_color_override("font_hover_color", HudStyle.CYAN)
	b.add_theme_color_override("font_focus_color", HudStyle.CYAN)
	b.add_theme_color_override("font_pressed_color", HudStyle.CYAN)


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(HudStyle.TEXT, 0.14)
	r.custom_minimum_size = Vector2(WIDTH, 1.0)
	return r
