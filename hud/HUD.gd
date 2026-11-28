extends CanvasLayer
## Shared HUD. See docs/CONTRACTS.md §HUD. Owner: A.
##
## Built in code from the components beside this file. Done: frame, link panel,
## uplink queue, status panel. STUB until later PRs: notifications, banner and
## radio show as plain text; tracks, telemetry tag and loss-of-signal are no-ops.

const LinkPanelScript := preload("res://hud/LinkPanel.gd")
const UplinkQueueScript := preload("res://hud/UplinkQueue.gd")
const StatusPanelScript := preload("res://hud/StatusPanel.gd")
const HudFrameScript := preload("res://hud/HudFrame.gd")
const SIDE_PANELS_TOP := 330.0

var _feed: Node = null
var _mode := ""
var _status := {}
var _banner_text := ""
var _notes: Array[String] = []
var _radio_text := ""
var _tracks := {}
var _next_handle := 1
var _root: Control
var _queue: Control
var _status_panel: Control

@onready var _label: Label = $StubLabel


func _ready() -> void:
	layer = 10
	_build()
	Link.radio_arrived.connect(_on_radio_arrived)
	set_mode("")


func _process(_delta: float) -> void:
	if not visible:
		return
	var lines := PackedStringArray()
	if Link.is_blackout():
		lines.append("LOSS OF SIGNAL %.0f" % Link.blackout_remaining())
	if _banner_text != "":
		lines.append("!! " + _banner_text)
	for n in _notes:
		lines.append("> " + n)
	if _radio_text != "":
		lines.append(_radio_text)
	_label.text = "\n".join(lines)


## "" hides the HUD. "launch" | "run" | "mining" pick which panels show.
func set_mode(mode: String) -> void:
	_mode = mode
	visible = mode != ""
	_status_panel.set_mode(mode)
	_place_status()


## Removes all tracks, notifications, banners and radio text. Call when a mission starts.
func clear() -> void:
	_tracks.clear()
	_notes.clear()
	_banner_text = ""
	_radio_text = ""
	_status = {}
	_status_panel.clear()
	_queue.set_hints("")


## Called by FeedView. The HUD projects tracked nodes through feed.project().
func set_feed(feed: Node) -> void:
	_feed = feed


## Merges into the status panel. Keys: see CONTRACTS.md.
func set_status(values: Dictionary) -> void:
	_status.merge(values, true)
	_status_panel.set_status(values)


func set_hints(text: String) -> void:
	_queue.set_hints(text)


func track(node: Node3D, kind: String, label: String, opts := {}) -> int:
	var handle := _next_handle
	_next_handle += 1
	_tracks[handle] = {"node": node, "kind": kind, "label": label, "opts": opts}
	return handle


func update_track(handle: int, label: String, opts := {}) -> void:
	if _tracks.has(handle):
		_tracks[handle]["label"] = label
		_tracks[handle]["opts"].merge(opts, true)


func untrack(handle: int) -> void:
	_tracks.erase(handle)


func notify(text: String, _kind := "info", seconds := 3.0, subtext := "") -> void:
	var line := text if subtext == "" else "%s · %s" % [text, subtext]
	_notes.append(line)
	if _notes.size() > Tuning.NOTIFY_MAX:
		_notes.pop_front()
	get_tree().create_timer(seconds).timeout.connect(func() -> void: _notes.erase(line))


func banner(text: String, _level := "warning", countdown := -1.0) -> void:
	_banner_text = text
	if countdown > 0.0:
		get_tree().create_timer(countdown).timeout.connect(
			func() -> void:
				if _banner_text == text:
					_banner_text = ""
		)


func clear_banner() -> void:
	_banner_text = ""


## The node the TELEMETRY T-x.x s chip hangs under (the displayed craft).
func set_telemetry_anchor(_node: Node3D) -> void:
	pass


## Name shown on the loss-of-signal card ("ROVER RUNNING <name>").
func set_program_name(_program_name: String) -> void:
	pass


func _on_radio_arrived(line_id: String, lateness: float) -> void:
	_radio_text = "%s · +%.1f s  %s" % [Strings.MISSION_CONTROL, lateness, line_id]


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	move_child(_root, 0)
	_root.add_child(HudFrameScript.new())

	var link_panel: Control = LinkPanelScript.new()
	_root.add_child(link_panel)
	link_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	link_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	link_panel.position.y = 28.0

	_queue = UplinkQueueScript.new()
	_root.add_child(_queue)
	_queue.position = Vector2(HudStyle.INSET, SIDE_PANELS_TOP)

	_status_panel = StatusPanelScript.new()
	_root.add_child(_status_panel)
	_status_panel.minimum_size_changed.connect(_place_status, CONNECT_DEFERRED)
	_root.resized.connect(_place_status)

	_label.position = Vector2(HudStyle.INSET, 120.0)
	_label.add_theme_font_override("font", HudStyle.font("label"))
	HudStyle.ignore_mouse(_root)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Right side under the link panel; in mining the right third belongs to the
## block editor, so the panel sits bottom-left above the feed label instead.
func _place_status() -> void:
	_status_panel.size = _status_panel.get_combined_minimum_size()
	if _mode == "mining":
		_status_panel.position = Vector2(HudStyle.INSET, _root.size.y - 96.0 - _status_panel.size.y)
	else:
		_status_panel.position = Vector2(_root.size.x - HudStyle.INSET - _status_panel.size.x, SIDE_PANELS_TOP)
