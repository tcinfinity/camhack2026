class_name DevPanel
extends CanvasLayer
## Dev / difficulty panel (Timothy's playtest request). Owned by Debug; toggled
## with the key left of 1 (` on US, § on UK MacBooks). Owner: A.
##
## Crisp overlay above everything (layer 100): delay slider (Link.dev_scale),
## feed delay (Tuning.FEED_DELAY), camera Mk I-IV, SKIP MISSION, TRIGGER
## BLACKOUT, REFILL HULL, FORCE GLITCH, add resources, and a status line. Nothing
## takes keyboard focus by itself, so WASD / Space / Enter always reach the game;
## only the amount field does, on Tab or a click, until it is used or left.

const WIDTH := 330.0
const DEV_MIN := 0.0
const DEV_MAX := 1.5
## What the player owns that Economy does not hold: GameState fields.
const STATE_STORES: Array[String] = ["echo_shards", "water", "propellant"]
const QUICK_AMOUNTS: Array[int] = [10, 50, 100, 500]

var _status: Label
var _delay_value: Label
var _slider: HSlider
var _down_buttons := {}   # scale -> Button
var _tier_buttons: Array[Button] = []
# The "Add resources" row; all null / empty in a soak.
var _res_picker: OptionButton
var _res_amount: LineEdit
var _res_quick: Array[Button] = []
var _res_add: Button
var _res_add_all: Button
var _res_note: Label


func _init() -> void:
	layer = 100
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HudStyle.panel(Color(HudStyle.CYAN, 0.5), Color(0.02, 0.03, 0.06, 0.92), 14.0))
	panel.custom_minimum_size.x = WIDTH
	# Left-middle: below the HUD's link block (its Δt is what you're tuning) and
	# above the in-flight commands; clear of Mining's editor on the right.
	panel.position = Vector2(16.0, 236.0)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var head := HBoxContainer.new()
	var title := HudStyle.label("Dev panel", 13, HudStyle.CYAN, "caps_bold")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(HudStyle.label("` / § to close", 11, HudStyle.TEXT_DIM, "caps"))
	box.add_child(head)

	# Delay: dev_scale slider with the effective seconds live.
	var drow := HBoxContainer.new()
	var dl := HudStyle.label("Delay ×", 12, HudStyle.TEXT_DIM, "caps")
	dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drow.add_child(dl)
	_delay_value = HudStyle.label("", 14, HudStyle.AMBER, "mono_bold")
	drow.add_child(_delay_value)
	box.add_child(drow)
	_slider = HSlider.new()
	_slider.min_value = DEV_MIN
	_slider.max_value = DEV_MAX
	_slider.step = 0.05
	_slider.value = Link.dev_scale
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.custom_minimum_size.x = WIDTH - 28.0
	_slider.value_changed.connect(func(v: float) -> void: Link.dev_scale = v)
	box.add_child(_slider)

	box.add_child(_section("Feed delay (telemetry)"))
	var down := HBoxContainer.new()
	for v: float in Debug.FEED_STEPS:
		var b := _button("%.1f s" % v, func() -> void: Tuning.FEED_DELAY = v, true)
		_down_buttons[v] = b
		down.add_child(b)
	box.add_child(down)

	box.add_child(_section("Camera"))
	var tiers := HBoxContainer.new()
	for t in range(1, Tuning.CAMERA_TIERS.size() + 1):
		var b := _button(str(Tuning.CAMERA_TIERS[t - 1]["name"]), func() -> void: GameState.camera_tier = t, true)
		_tier_buttons.append(b)
		tiers.add_child(b)
	box.add_child(tiers)

	box.add_child(_section("Actions"))
	var a1 := HBoxContainer.new()
	a1.add_child(_button("Skip mission", func() -> void: Debug.skip()))
	a1.add_child(_button("Trigger blackout", func() -> void: Link.blackout(Tuning.MINING_BLACKOUT_DURATION)))
	box.add_child(a1)
	var a2 := HBoxContainer.new()
	a2.add_child(_button("Refill hull", func() -> void: Debug.refill_hull()))
	a2.add_child(_button("Force glitch", func() -> void: get_tree().call_group("feed_view", "force_glitch")))
	box.add_child(a2)
	box.add_child(_button("Final boss (dev kit)", func() -> void: Bosses.dev_final_boss()))
	if resources_allowed(OS.get_cmdline_user_args()):
		_build_resources(box)

	_status = HudStyle.label("", 12, HudStyle.TEXT, "mono")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH - 28.0
	box.add_child(_status)
	box.add_child(HudStyle.label("Keys: - / = delay · Shift+Enter skip", 11, HudStyle.TEXT_DIM, "caps"))


func toggle() -> void:
	visible = not visible


## Unattended soaks (--autoplay) get no way to change what is owned.
static func resources_allowed(args: PackedStringArray) -> bool:
	return not args.has("--autoplay")


func _build_resources(box: VBoxContainer) -> void:
	box.add_child(_section("Add resources (Tab · ↑↓ · Enter · Ctrl+Enter: all)"))
	var row := HBoxContainer.new()
	_res_picker = OptionButton.new()
	_res_picker.focus_mode = Control.FOCUS_NONE
	_res_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_picker.add_theme_font_size_override("font_size", 12)
	for id: String in Economy.RESOURCES + STATE_STORES:
		_res_picker.add_item(str(Economy.NAMES.get(id, id.capitalize())))
		_res_picker.set_item_metadata(-1 + _res_picker.item_count, id)
	row.add_child(_res_picker)
	_res_amount = LineEdit.new()
	_res_amount.text = str(QUICK_AMOUNTS[2])
	_res_amount.max_length = 6
	_res_amount.select_all_on_focus = true
	_res_amount.custom_minimum_size.x = 90.0
	_res_amount.add_theme_font_size_override("font_size", 12)
	row.add_child(_res_amount)
	box.add_child(row)
	var quick := HBoxContainer.new()
	for n in QUICK_AMOUNTS:
		var b := _button(str(n), func() -> void:
			_res_amount.text = str(n)
			_res_amount.release_focus())
		_res_quick.append(b)
		quick.add_child(b)
	box.add_child(quick)
	var add := HBoxContainer.new()
	_res_add = _button("Add", func() -> void: _add_resources(false))
	_res_add_all = _button("Add to all", func() -> void: _add_resources(true))
	add.add_child(_res_add)
	add.add_child(_res_add_all)
	box.add_child(add)
	_res_note = HudStyle.label("", 12, HudStyle.AMBER, "mono_bold")
	box.add_child(_res_note)


## Pays the typed amount of the picked resource, or of every one. Economy.earn
## takes its own and announces the change, so the hub, stores and save follow.
func _add_resources(all: bool) -> void:
	_res_amount.release_focus()
	var typed := _res_amount.text.strip_edges()
	var n := typed.to_int() if typed.is_valid_int() else 0
	if n <= 0:
		_res_note.text = "Type a whole number above 0"
		return
	var picked: String = _res_picker.get_item_metadata(_res_picker.selected)
	var amounts := {}
	for id: String in (Economy.RESOURCES + STATE_STORES if all else [picked]):
		amounts[id] = n
		if id in STATE_STORES:
			GameState.set(id, int(GameState.get(id)) + n)
	Economy.earn(amounts)  # skips the GameState ids; emits `changed` either way
	_res_note.text = "+%d %s" % [n, "of everything" if all else _res_picker.get_item_text(_res_picker.selected).to_lower()]


## The amount field's keys, taken before the game's own _input handlers (digits
## strike lanes and answer choices in some missions).
func _input(event: InputEvent) -> void:
	if _res_amount == null or not visible:
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and not _res_amount.get_global_rect().has_point(click.position):
		_res_amount.release_focus()
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if not _res_amount.has_focus():
		if key.keycode != KEY_TAB:
			return
		_res_amount.grab_focus()
		_res_amount.edit()
		_res_amount.select_all()
	elif key.keycode == KEY_TAB or key.keycode == KEY_ESCAPE:
		_res_amount.release_focus()
	elif key.keycode == KEY_UP or key.keycode == KEY_DOWN:
		var by := -1 if key.keycode == KEY_UP else 1
		_res_picker.select(posmod(_res_picker.selected + by, _res_picker.item_count))
	elif (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER) and not key.shift_pressed:
		_add_resources(key.ctrl_pressed or key.meta_pressed)
	elif (key.keycode >= KEY_0 and key.keycode <= KEY_9) or (key.keycode >= KEY_KP_0 and key.keycode <= KEY_KP_9):
		var zero := KEY_0 if key.keycode <= KEY_9 else KEY_KP_0
		if _res_amount.has_selection():
			_res_amount.delete_text(_res_amount.get_selection_from_column(), _res_amount.get_selection_to_column())
			_res_amount.deselect()
		_res_amount.insert_text_at_caret(str(key.keycode - zero))
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_equal_approx(_slider.value, Link.dev_scale):
		_slider.set_value_no_signal(Link.dev_scale)
	_delay_value.text = "%.2f  →  %.1f s" % [Link.dev_scale, Link.delay]
	for v: float in _down_buttons:
		_down_buttons[v].button_pressed = is_equal_approx(Tuning.FEED_DELAY, v)
	for i in _tier_buttons.size():
		_tier_buttons[i].button_pressed = GameState.camera_tier == i + 1
	_status.text = "%s · now %.1f s\nbase %.2f s · effective %.2f s%s" % [
		Debug.current_step_name(), Link.now, Link.base_delay, Link.delay,
		" · BLACKOUT" if Link.is_blackout() else ""]


func _section(text: String) -> Label:
	return HudStyle.label(text, 11, HudStyle.TEXT_DIM, "caps")


## `selectable`: shows which option is current (the state is re-read every frame).
func _button(text: String, action: Callable, selectable := false) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.toggle_mode = selectable
	b.focus_mode = Control.FOCUS_NONE  # Space / Enter must never press it
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", HudStyle.font("caps_bold", 12))
	b.add_theme_font_size_override("font_size", 12)
	var normal := HudStyle.panel(Color(HudStyle.TEXT, 0.25), Color(1, 1, 1, 0.03), 6.0)
	var lit := HudStyle.panel(HudStyle.CYAN, Color(HudStyle.CYAN, 0.18), 6.0)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("pressed", lit)
	b.add_theme_stylebox_override("hover_pressed", lit)
	b.add_theme_color_override("font_color", HudStyle.TEXT)
	b.add_theme_color_override("font_pressed_color", HudStyle.CYAN)
	b.pressed.connect(action)
	return b
