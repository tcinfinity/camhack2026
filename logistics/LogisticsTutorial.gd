class_name LogisticsTutorial
extends Node
## The first opening of the LOGISTICS tab: Houston pauses and walks through the
## shipments panel, ringing each part. Once a save. Words in
## story/teach/logistics.json. Added beside the panel it explains. Owner: WS-6.

const Teach := preload("res://hud/TeachOverlay.gd")
const SEEN := "logistics_intro_seen"  # GameState.story
const BEATS: Array[String] = ["logistics_canister", "logistics_propellant",
		"logistics_transit", "logistics_returns"]
const LAYER := 25  # over the hub, as the base's introduction is
const PLATE_PAD := Vector2(28.0, 16.0)

var teach: Teach
var plate: Control  # behind Houston's words: the panel's own text is busy
var _panel: Control
var _wait := 3  # frames: the panel must be laid out before anything is ringed


func _init(panel: Control) -> void:
	_panel = panel
	process_mode = Node.PROCESS_MODE_ALWAYS  # the plate follows the words while paused


static func wanted() -> bool:
	return not GameState.demo_mode and not StoryDirector.flag(SEEN)


func _process(_delta: float) -> void:
	if teach != null:
		plate.queue_redraw()
		return
	_wait -= 1
	if _wait <= 0:
		_start()


func _start() -> void:
	StoryDirector.set_flag(SEEN)
	teach = Teach.new()
	teach.layer = LAYER
	teach.target = rect_of
	teach.finished.connect(_on_beat)
	teach.tree_exiting.connect(teach.cancel)  # leaving mid-way must not stay paused
	add_child(teach)
	_add_plate()
	for id in BEATS:
		teach.start(id, StoryText.text("teach", id))
	_say(BEATS[0])


func _on_beat(done: String) -> void:
	var next := BEATS.find(done) + 1
	if next < BEATS.size():
		_say(BEATS[next])


func _say(id: String) -> void:
	Audio.voice(StoryText.text("teach", id), "control", "teach:" + id)


## Drawn over the overlay's dim and under its words.
func _add_plate() -> void:
	plate = Control.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim: Control = teach.get_child(0)
	dim.add_child(plate)
	dim.move_child(plate, 0)
	plate.draw.connect(_draw_plate.bind(dim.get_child(1)))


func _draw_plate(words: Control) -> void:
	var rect := Rect2(words.position, words.size).grow_individual(PLATE_PAD.x, PLATE_PAD.y, PLATE_PAD.x, PLATE_PAD.y)
	plate.draw_rect(rect, Color(HudStyle.PANEL_BG, 0.97))
	plate.draw_rect(rect, HudStyle.BORDER, false, 1.0)
	plate.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 2.0)), HudStyle.AMBER)
	var count := "%d / %d" % [BEATS.find(teach.element()) + 1, BEATS.size()]
	plate.draw_string(HudStyle.font("mono"), rect.end - Vector2(66.0, 12.0), count,
			HORIZONTAL_ALIGNMENT_RIGHT, 52.0, 13, HudStyle.TEXT_DIM)


## What each beat rings.
func rect_of(beat: String) -> Rect2:
	match beat:
		"logistics_canister":
			return _panel.section("send")
		"logistics_propellant":
			return _panel.section("propellant")
		"logistics_transit":
			return _panel.section("transit")
		"logistics_returns":
			return _panel.section("arsenal")
	return Rect2()
