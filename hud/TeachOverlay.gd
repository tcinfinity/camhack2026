extends CanvasLayer
## CB-002 §1.3 pause-and-teach: pauses the tree (Link, the mission and the rest
## of the HUD stop), dims the screen, rings one HUD element and shows Houston's
## text. Space continues; under --autoplay it continues by itself. Only this
## layer keeps processing (and the dev panel, which sits above it). Use
## HUD.teach(); Owner: D.

signal finished(element_id: String)

const TEXT_W := 760.0
const RING_PAD := Vector2(10.0, 4.0)  # tight above and below: rows sit close
const DIM := Color(0.03, 0.02, 0.04, 0.66)
const FADE_S := 0.2
const RING_GAP := 24.0   # text kept this far from the ring

## Element id -> Rect2 to ring, in screen coordinates (empty = no ring).
var target: Callable
var auto_continue := GameState.has_arg("--autoplay")

var _active := false
var _element := ""
var _pending: Array = []   # [element, text] asked for while another beat was up
var _was_paused := false
var _t := 0.0
var _armed := false        # Space went down during this beat
var _paint: Control
var _box: VBoxContainer
var _text: Label
var _prompt: Label


func _init() -> void:
	layer = 20  # above the HUD (10), below the dev panel (100)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_paint = Control.new()
	_paint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint.draw.connect(_draw_dim_and_ring)
	add_child(_paint)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_box.custom_minimum_size.x = TEXT_W
	_paint.add_child(_box)
	var who := HudStyle.text(Strings.MISSION_CONTROL, HudStyle.LABEL, HudStyle.AMBER, "caps_bold")
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(who)
	_text = HudStyle.text("", 28, HudStyle.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.custom_minimum_size.x = TEXT_W
	_box.add_child(_text)
	_prompt = HudStyle.text("SPACE · CONTINUE", HudStyle.LABEL, HudStyle.CYAN, "caps_bold")
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(_prompt)
	HudStyle.ignore_mouse(_paint)


func is_active() -> bool:
	return _active


func element() -> String:
	return _element if _active else ""


## Starts a beat. While one is already up, this one waits its turn.
func start(element_id: String, text: String) -> void:
	if _active:
		_pending.append([element_id, text])
		return
	_active = true
	_element = element_id
	_t = 0.0
	_armed = false
	_was_paused = get_tree().paused
	get_tree().paused = true
	_text.text = "“%s”" % text
	_prompt.visible = not auto_continue
	visible = true
	_layout()


## Ends the beat that is up and emits `finished`.
func proceed() -> void:
	if not _active:
		return
	var done := _element
	_close()
	finished.emit(done)
	# The handler may have started the next beat itself.
	if not _active and not _pending.is_empty():
		var next: Array = _pending.pop_front()
		start(next[0], next[1])


## Drops the beat without `finished`: the mission that asked is going away
## (HUD.clear(), HUD hidden, mission skipped).
func cancel() -> void:
	_pending.clear()
	if _active:
		_close()


func _close() -> void:
	_active = false
	visible = false
	get_tree().paused = _was_paused


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if not _active:
		return
	_t += delta
	if auto_continue and _t >= Tuning.TEACH_AUTOPLAY_S:
		proceed()
		return
	_layout()


## Space continues. It takes a press that starts during the beat (a Space held
## from the game does not count) and acts on release, so the same press never
## also reaches the unpaused mission.
func _input(event: InputEvent) -> void:
	if not _active or not event.is_action("primary"):
		return
	get_viewport().set_input_as_handled()
	if event.is_echo():
		return
	if event.is_pressed():
		_armed = _t >= Tuning.TEACH_MIN_S
	elif _armed:
		proceed()


func _ring_rect() -> Rect2:
	if not target.is_valid():
		return Rect2()
	var r: Rect2 = target.call(_element)
	return r.grow_individual(RING_PAD.x, RING_PAD.y, RING_PAD.x, RING_PAD.y) if r.has_area() else Rect2()


## Text centred, in the half of the screen away from the ringed element.
func _layout() -> void:
	var screen := _paint.size
	var ring := _ring_rect()
	_box.size = _box.get_combined_minimum_size()
	var y := screen.y * 0.42
	if ring.has_area():
		y = screen.y * (0.30 if ring.get_center().y > screen.y * 0.5 else 0.62)
		y = _clear_of(ring, y, _box.size.y, screen.y)
	_box.position = Vector2((screen.x - _box.size.x) * 0.5, y)
	_paint.modulate.a = clampf(_t / FADE_S, 0.0, 1.0)
	_paint.queue_redraw()


## `y`, or for a tall ring that it would lie across, just under or over the
## ring: whichever side has more room.
static func _clear_of(ring: Rect2, y: float, height: float, screen_h: float) -> float:
	if y + height <= ring.position.y or y >= ring.end.y:
		return y
	var under := screen_h - ring.end.y
	var over := ring.position.y
	if maxf(under, over) < height + RING_GAP:
		return y
	return ring.end.y + RING_GAP if under >= over else over - RING_GAP - height


## The dim, with a hole over the element, and a gently breathing ring round it.
func _draw_dim_and_ring() -> void:
	var screen := Rect2(Vector2.ZERO, _paint.size)
	var ring := _ring_rect().intersection(screen)
	if not ring.has_area():
		_paint.draw_rect(screen, DIM)
		return
	_paint.draw_rect(Rect2(0.0, 0.0, screen.size.x, ring.position.y), DIM)
	_paint.draw_rect(Rect2(0.0, ring.end.y, screen.size.x, screen.size.y - ring.end.y), DIM)
	_paint.draw_rect(Rect2(0.0, ring.position.y, ring.position.x, ring.size.y), DIM)
	_paint.draw_rect(Rect2(ring.end.x, ring.position.y, screen.size.x - ring.end.x, ring.size.y), DIM)
	var breath := 0.5 + 0.5 * sin(_t * 4.0)
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = HudStyle.AMBER
	sb.shadow_color = Color(HudStyle.AMBER, 0.18 + 0.14 * breath)
	sb.shadow_size = int(6.0 + 4.0 * breath)
	_paint.draw_style_box(sb, ring.grow(breath * 2.0))
