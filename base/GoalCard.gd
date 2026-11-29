extends Control
## The hub's goal card: gold, top right on every hub page, its bottom-left
## corner cut. It names the goal and the next step; HELP (or H) lists every step
## with its costs against the stores, and SHOW ME goes there. When a goal
## completes it flashes and moves on. Words and conditions: story/GoalGuide.gd.
## The hub adds one; BaseUI's is for the BASE view run alone. Not in --demo.
##
## Capture: res://base/Base.tscn -- --capture=out/goal.png [--goal-help]
##          [--goal-chapter=3] [--goal-hover] [--goal-done]

const Guide := preload("res://story/GoalGuide.gd")
const Face := preload("res://base/GoalCardFace.gd")
const SEEN := "goal_card"     # GameState.story: {key, title} last shown
const WIDTH := 296.0          # clears the LOGISTICS panel
const HELP_WIDTH := 460.0
const TOP := 58.0             # level with the hub tabs
const LIFT := 6.0             # hovering: up ...
const GROW := 0.025           # ... out ...
const TILT := 0.016           # ... and tipped toward the pointer (radians)
const CELEBRATE_S := 2.4
const FLASH_S := 0.7
const POLL_S := 0.5

var face: Control             # the card itself
var help: Control             # the steps, while open
var help_button: Button
var _goal := {}               # {key, title} on the card
var _old := {}                # the finished goal, while it is celebrated
var _celebrate := 0.0
var _flash := 0.0
var _poll := 0.0
var _hover := 0.0
var _shown := ""              # what the labels were built from
var _lines: VBoxContainer
var _head: Label
var _title: Label
var _next: Label
var _note: Label
var _count: Label
var _steps: VBoxContainer
var _help_title: Label
var _scroll: ScrollContainer


func _init() -> void:
	name = "GoalCard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_face()
	_build_help()


func _ready() -> void:
	# In the hub, the hub's own card is the one: BaseUI's would double it.
	if not get_parent() is Globe and _hub() != null:
		queue_free()
		return
	if GameState.demo_mode:  # the demo never moves the goal: no card, no work
		hide()
		set_process(false)
		set_process_unhandled_input(false)
		return
	var seen: Dictionary = GameState.story.get(SEEN, {})
	_goal = seen.duplicate()
	if GameState.has_arg("--goal-done"):
		_goal = {"key": "chapter:1", "title": "Land on Mars"}
	refresh()
	if GameState.has_arg("--goal-chapter") or GameState.has_arg("--goal-help"):
		_pose.call_deferred()  # captures: after Base.tscn's own set-up
	face.modulate.a = 0.0
	create_tween().tween_property(face, "modulate:a", 1.0, 0.35)


func _pose() -> void:
	StoryDirector.set_flag("landed")
	GameState.chapter = int(GameState.arg_value("--goal-chapter", str(GameState.chapter)))
	_celebrate = 0.0
	_goal = {}
	refresh()
	if GameState.has_arg("--goal-done"):
		_goal = {"key": "chapter:1", "title": "Land on Mars"}
		refresh()
	if GameState.has_arg("--goal-help"):
		open_help()


func celebrating() -> bool:
	return _celebrate > 0.0


## Reads the story again; a finished goal is celebrated before the next shows.
func refresh() -> void:
	var now := Guide.current()
	if not celebrating() and not _goal.is_empty() and now.get("key", "") != _goal["key"] \
			and Guide.done(_goal["key"]):
		_old = _goal
		_celebrate = CELEBRATE_S
		_flash = FLASH_S
		Audio.sfx("upload")
	_goal = now
	if now.is_empty():
		GameState.story.erase(SEEN)
	else:
		GameState.story[SEEN] = now.duplicate()
	_fill()


## Moves the card's own clock on: celebration, flash and polling.
func advance(delta: float) -> void:
	_flash = maxf(_flash - delta, 0.0)
	if celebrating():
		_celebrate -= delta
		if _celebrate <= 0.0:
			_flash = FLASH_S
			_fill()
		return
	_poll += delta
	if _poll >= POLL_S:
		_poll = 0.0
		refresh()


func open_help() -> void:
	if _goal.is_empty() or celebrating():
		return
	help.visible = true
	help_button.text = "CLOSE"
	_fill_help()
	Audio.sfx("click")


func close_help() -> void:
	help.visible = false
	help_button.text = "HELP"


func _process(delta: float) -> void:
	advance(delta)
	var hub := _hub()
	if hub != null and get_index() < hub.get_child_count() - 1:
		move_to_front()  # pages open over the globe; the card stays over them
	visible = (celebrating() or not _goal.is_empty()) and not _busy()
	if not visible:
		return
	# A briefing on the globe wants the right-hand side: the card shrinks.
	var compact: bool = hub != null and hub.selected != "" and not help.visible
	_next.visible = not compact and _next.text != ""
	_note.visible = not compact and _note.text != ""
	_place(delta)


## H opens and closes HELP; Esc closes it. Open, it keeps the build keys from
## acting underneath.
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	var key := event as InputEventKey
	if key != null and key.pressed and key.physical_keycode == KEY_H:
		if help.visible:
			close_help()
		else:
			open_help()
	elif not help.visible:
		return
	elif event.is_action_pressed("ui_cancel"):
		close_help()
	elif not (event.is_action_pressed("primary") or event.is_action_pressed("ui_accept")):
		return
	get_viewport().set_input_as_handled()


## Something else has the screen: the build fan or the readiness list.
func _busy() -> bool:
	var hub := _hub()
	if hub == null:
		return bool(get_parent().get("menu_open"))
	if hub.briefing != null:
		return true
	var page := hub.page_node()
	return hub.page in ["base", "upgrades"] and page != null and page.ui.menu_open


func _hub() -> Globe:
	var node := get_parent()
	while node != null and not node is Globe:
		node = node.get_parent()
	return node as Globe


func _build_face() -> void:
	face = Face.new()
	face.size.x = WIDTH
	add_child(face)
	_lines = VBoxContainer.new()
	_lines.position = Vector2(20.0, 12.0)
	_lines.custom_minimum_size.x = WIDTH - 40.0
	_lines.add_theme_constant_override("separation", 4)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(_lines)
	_head = _label(_lines, 14, Face.GOLD, "caps_bold")
	_title = _label(_lines, 23, Face.PALE, "bold")
	_next = _label(_lines, 15, HudStyle.TEXT, "medium")
	_note = _label(_lines, 14, Face.WARN, "label")
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.add_child(row)
	_count = HudStyle.label("", 14, Face.GOLD, "caps")
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(_count)
	help_button = _button("HELP", func() -> void:
		if help.visible:
			close_help()
		else:
			open_help())
	help_button.name = "Help"
	help_button.custom_minimum_size.x = 104.0
	_solid(help_button)
	row.add_child(help_button)


func _build_help() -> void:
	help = Face.new()
	help.plain = true
	help.visible = false
	help.size.x = HELP_WIDTH
	add_child(help)
	var column := VBoxContainer.new()
	column.position = Vector2(22.0, 16.0)
	column.add_theme_constant_override("separation", 10)
	help.add_child(column)
	column.add_child(HudStyle.label("HOW TO DO IT", 14, Face.GOLD, "caps_bold"))
	_help_title = _label(column, 20, Face.PALE, "bold", HELP_WIDTH - 44.0)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size.x = HELP_WIDTH - 36.0
	column.add_child(_scroll)
	_steps = VBoxContainer.new()
	_steps.add_theme_constant_override("separation", 12)
	_scroll.add_child(_steps)


## Puts the words on the card.
func _fill() -> void:
	# Everything a step can depend on: the steps are only worked out when it moves.
	var state := str([_goal, celebrating(), Economy.inventory(), GameState.story.hash(),
			GameState.buildings, GameState.sites, GameState.propellant, GameState.water,
			GameState.echo_shards, GameState.solkin_trust, Loadout.modules])
	if state == _shown:
		return
	_shown = state
	var all: Array = [] if celebrating() or _goal.is_empty() else Guide.steps(_goal["key"])
	var open := all.filter(func(s: Dictionary) -> bool: return not s["done"])
	var step: Dictionary = {} if open.is_empty() else open[0]
	_head.text = "Goal complete" if celebrating() else "Current goal"
	_title.text = str((_old if celebrating() else _goal).get("title", ""))
	_next.text = "" if step.is_empty() else "Next: %s" % step["title"]
	_count.text = "%d of %d steps done" % [all.size() - open.size(), all.size()] if all.size() > 1 else ""
	_note.text = str(step.get("note", ""))
	_next.visible = _next.text != ""
	_note.visible = _note.text != ""
	help_button.visible = not celebrating()
	face.done = celebrating()
	HudStyle.recolor(_head, Face.INK if celebrating() else Face.GOLD)
	HudStyle.recolor(_title, Face.INK if celebrating() else Face.PALE)
	if celebrating():
		close_help()
	elif help.visible:
		_fill_help()


func _fill_help() -> void:
	for child in _steps.get_children():
		_steps.remove_child(child)
		child.queue_free()
	_help_title.text = _goal["title"]
	var all := Guide.steps(_goal["key"])
	var current := all.map(func(s: Dictionary) -> bool: return s["done"]).find(false)
	for i in all.size():
		_steps.add_child(_step_row(i, all[i], i == current))


## A numbered step; the one to do now is lit, finished ones are ticked.
func _step_row(i: int, step: Dictionary, current: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var badge := Face.Badge.new()
	badge.number = i + 1
	badge.done = step["done"]
	badge.current = current
	row.add_child(badge)
	var width := HELP_WIDTH - 90.0
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	row.add_child(column)
	var dim: bool = step["done"]
	_label(column, 17, HudStyle.TEXT_DIM if dim else (Face.PALE if current else HudStyle.TEXT), "bold", width) \
			.text = step["title"]
	if dim:
		row.modulate.a = 0.6
		return row
	_label(column, 15, HudStyle.TEXT_DIM, "label", width).text = step["where"]
	if not (step["costs"] as Array).is_empty():
		var costs := HFlowContainer.new()
		costs.custom_minimum_size.x = width
		costs.add_theme_constant_override("separation", 5)
		for cost: Dictionary in step["costs"]:
			var id: String = cost["id"]
			costs.add_child(ResourceIcon.make("echo_shard" if id == "echo_shards" else id, 18))
			costs.add_child(HudStyle.label("need %d · have %d" % [cost["need"], cost["have"]], 14,
					HudStyle.GREEN if cost["have"] >= cost["need"] else HudStyle.RED, "mono_bold"))
			var gap := Control.new()
			gap.custom_minimum_size.x = 12.0
			costs.add_child(gap)
		column.add_child(costs)
	if step["note"] != "":
		_label(column, 14, Face.WARN, "label", width).text = step["note"]
	if step.has("tab") and current:
		var go := _button("SHOW ME", _show_me.bind(step))
		go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.add_child(go)
	return row


## Goes to the step's page and lights its plot.
func _show_me(step: Dictionary) -> void:
	close_help()
	var hub := _hub()
	if hub == null:
		var base := get_parent().get_parent()
		base.show_tab(step["tab"])
		if step.has("plot"):
			base.select(step["plot"])
		return
	hub.show_page(step["tab"])
	if step.has("plot") and hub.page == "base":
		hub.page_node().select(step["plot"])


func _place(delta: float) -> void:
	face.size = Vector2(WIDTH, _lines.get_combined_minimum_size().y + 24.0)
	_lines.size = _lines.get_combined_minimum_size()
	var home := Vector2(size.x - HudStyle.INSET - WIDTH, TOP)
	var mouse := get_local_mouse_position()
	var over := Rect2(home, face.size).grow(4.0).has_point(mouse) or GameState.has_arg("--goal-hover")
	_hover = move_toward(_hover, 1.0 if over else 0.0, delta * 6.0)
	var ease_in := smoothstep(0.0, 1.0, _hover)
	var lean := clampf((mouse.x - home.x) / WIDTH * 2.0 - 1.0, -1.0, 1.0)
	face.pivot_offset = face.size * 0.5
	face.position = home + Vector2(0.0, -LIFT * ease_in)
	face.scale = Vector2.ONE * (1.0 + GROW * ease_in + 0.04 * sin(PI * _flash / FLASH_S))
	face.rotation = lean * TILT * ease_in
	face.hover = ease_in
	face.flash = _flash / FLASH_S
	if not help.visible:
		return
	var top := TOP + face.size.y + 12.0
	var head := 16.0 + _help_title.get_combined_minimum_size().y + 40.0
	var room := size.y - top - head - 40.0
	_scroll.custom_minimum_size.y = minf(_steps.get_combined_minimum_size().y, room)
	var column: Control = _scroll.get_parent()
	column.size = column.get_combined_minimum_size()
	help.size = Vector2(HELP_WIDTH, column.size.y + 34.0)
	help.position = Vector2(size.x - HudStyle.INSET - HELP_WIDTH, top)


func _label(to: Container, at: int, color: Color, kind: String, width := WIDTH - 40.0) -> Label:
	var l := HudStyle.label("", at, color, kind)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	to.add_child(l)
	return l


## The card's one call to action: solid gold, dark letters.
func _solid(b: Button) -> void:
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(colour, Face.INK)
	b.add_theme_stylebox_override("normal", HudStyle.panel(Face.PALE, Face.GOLD, 6.0))
	b.add_theme_stylebox_override("hover", HudStyle.panel(Color.WHITE, Face.PALE, 6.0))
	b.add_theme_stylebox_override("pressed", HudStyle.panel(Face.PALE, Face.DEEP, 6.0))


func _button(content: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = content
	b.focus_mode = Control.FOCUS_NONE  # keys: H and Esc
	b.add_theme_font_override("font", HudStyle.font("caps_bold", 16))
	b.add_theme_font_size_override("font_size", 16)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(colour, Face.PALE)
	b.add_theme_stylebox_override("normal", HudStyle.panel(Face.GOLD, Color(Face.GOLD, 0.12), 6.0))
	b.add_theme_stylebox_override("hover", HudStyle.panel(Face.PALE, Color(Face.GOLD, 0.35), 6.0))
	b.add_theme_stylebox_override("pressed", HudStyle.panel(Face.PALE, Color(Face.GOLD, 0.5), 6.0))
	b.pressed.connect(action)
	return b
