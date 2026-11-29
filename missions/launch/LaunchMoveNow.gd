class_name LaunchMoveNow
extends CanvasLayer
## The first time the crosshair goes red and the player has not steered by the
## last moment a command could still miss the rock: pause, ring the rock and the
## keys, say to move, and resume on a direction. Once per mission (a checkpoint
## restart does not repeat it); never under --autoplay. Launch calls watch()
## every frame of the field before the blind stretch.
##
## Its own overlay rather than HUD.teach, which only continues on Space.

signal resumed

const BEAT_ID := "move_now"
const ACTIONS: Array[String] = ["move_left", "move_right", "move_up", "move_down"]
const DIM := Color(0.03, 0.02, 0.04, 0.55)
const KEY_SIZE := 56.0
const KEY_GAP := 8.0
const TEXT_W := 760.0

## True once the player has steered at a red crosshair, or been told to.
var done := false
var autoplay := GameState.has_arg("--autoplay")

var _rock := {}            # the first rock that turned the crosshair red
var _feed: FeedView
var _was_paused := false
var _up := false
var _paint: Control
var _label: Label


func _init() -> void:
	layer = 20   # with the HUD's teach overlay: above the HUD, below the menus
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_paint = Control.new()
	_paint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paint.draw.connect(_draw_beat)
	add_child(_paint)
	_label = HudStyle.text("", 28, HudStyle.TEXT)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.custom_minimum_size.x = TEXT_W
	_paint.add_child(_label)
	HudStyle.ignore_mouse(_paint)


func is_up() -> bool:
	return _up


func text() -> String:
	return _label.text


## The player sent a direction. Once a rock is being watched, that settles it.
func steered() -> void:
	if not _rock.is_empty():
		done = true


## `blocking` is the rock turning the crosshair red ({} if none), `moving` that
## the player is holding a direction or one is still on its way.
func watch(feed: FeedView, ship: Vector2, blocking: Dictionary, delay: float,
		moving: bool) -> void:
	if done or autoplay or _up:
		return
	if _rock.is_empty():
		if blocking.is_empty():
			return
		_rock = blocking
		if moving:
			done = true
			return
	if _rock["crossed"] or not is_instance_valid(_rock["node"]):
		_rock = {}
		return
	var pos: Vector3 = _rock["pos"]
	var reach := float(_rock["radius"]) + Tuning.LAUNCH_ROCKET_RADIUS
	var latest := delay + clear_s(ship, Vector2(pos.x, pos.y), reach) + Tuning.LAUNCH_MOVE_NOW_MARGIN_S
	if -pos.z / LaunchField.speed_of(_rock) <= latest:
		_open(feed)


## Seconds of steering, from rest at `ship`, until the ship is `reach` from
## `rock` in the quickest of the eight directions.
static func clear_s(ship: Vector2, rock: Vector2, reach: float) -> float:
	const STEP := 1.0 / 60.0
	const LIMIT := 2.0
	var best := LIMIT
	for x: float in [-1.0, 0.0, 1.0]:
		for y: float in [-1.0, 0.0, 1.0]:
			var probe := LaunchRocket.new()
			probe.launched = true
			probe.pos = ship
			probe.axis = Vector2(x, y)
			var t := 0.0
			while t < best and probe.pos.distance_to(rock) < reach:
				probe.step(STEP)
				t += STEP
			best = minf(best, t)
	return best


## The ringed rock on screen.
func rock_rect() -> Rect2:
	if _rock.is_empty() or not is_instance_valid(_rock["node"]):
		return Rect2()
	return RunTutorial.screen_rect(_feed,
		{"node": _rock["node"], "size": Vector3.ONE * float(_rock["radius"]) * 2.0})


func _open(feed: FeedView) -> void:
	_feed = feed
	_up = true
	done = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	_label.text = StoryText.text("teach", BEAT_ID)
	Audio.voice(_label.text, "control", "teach:" + BEAT_ID)
	visible = true
	_paint.queue_redraw()


## Unpauses; also if the mission goes away mid-beat (skip).
func close() -> void:
	if not _up:
		return
	_up = false
	visible = false
	_rock = {}
	get_tree().paused = _was_paused


func _exit_tree() -> void:
	close()


func _input(event: InputEvent) -> void:
	if not _up or event.is_echo() or _menu_open():
		return
	for action in ACTIONS:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			close()
			resumed.emit()
			return


func _menu_open() -> bool:
	var menu := get_tree().root.find_child("SettingsMenu", true, false) as SettingsMenu
	return menu != null and menu.is_open()


func _process(_delta: float) -> void:
	if _up:
		_paint.queue_redraw()


## Dim, a ring round the rock, the words and the four keys.
func _draw_beat() -> void:
	var screen := _paint.size
	var rock := rock_rect().grow(14.0).intersection(Rect2(Vector2.ZERO, screen))
	if rock.has_area():
		_paint.draw_rect(Rect2(0.0, 0.0, screen.x, rock.position.y), DIM)
		_paint.draw_rect(Rect2(0.0, rock.end.y, screen.x, screen.y - rock.end.y), DIM)
		_paint.draw_rect(Rect2(0.0, rock.position.y, rock.position.x, rock.size.y), DIM)
		_paint.draw_rect(Rect2(rock.end.x, rock.position.y, screen.x - rock.end.x, rock.size.y), DIM)
		_paint.draw_rect(rock, LaunchReticle.RED, false, 3.0)
	else:
		_paint.draw_rect(Rect2(Vector2.ZERO, screen), DIM)
	_label.size = _label.get_combined_minimum_size()
	_label.position = Vector2((screen.x - _label.size.x) * 0.5, screen.y * 0.22)
	var middle := Vector2(screen.x * 0.5, screen.y * 0.70)
	var step := KEY_SIZE + KEY_GAP
	var font := _label.get_theme_font("font")
	for key: Array in [["W", Vector2(0, 0)], ["A", Vector2(-1, 1)], ["S", Vector2(0, 1)],
			["D", Vector2(1, 1)]]:
		var box := Rect2(middle + (key[1] as Vector2) * step - Vector2(KEY_SIZE * 0.5, 0.0),
			Vector2(KEY_SIZE, KEY_SIZE))
		_paint.draw_rect(box, Color(HudStyle.AMBER, 0.18))
		_paint.draw_rect(box, HudStyle.AMBER, false, 3.0)
		_paint.draw_string(font, box.position + Vector2(0.0, KEY_SIZE * 0.68), key[0],
			HORIZONTAL_ALIGNMENT_CENTER, KEY_SIZE, 28, HudStyle.AMBER)
