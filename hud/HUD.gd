extends CanvasLayer
## Shared HUD. See docs/CONTRACTS.md §HUD. Owner: A.
##
## STUB: the API is final; the visuals are a plain debug label until M2 lands.

var _feed: Node = null
var _mode := ""
var _status := {}
var _banner_text := ""
var _notes: Array[String] = []
var _radio_text := ""
var _tracks := {}
var _next_handle := 1

@onready var _label: Label = $StubLabel


func _ready() -> void:
	layer = 10
	Link.radio_arrived.connect(_on_radio_arrived)
	set_mode("")


func _process(_delta: float) -> void:
	if not visible:
		return
	var lines := PackedStringArray()
	lines.append("HUD STUB [%s]   dt %.1f s   in flight %d%s" % [
		_mode, Link.delay, Link.in_flight_commands().size(),
		"   LOSS OF SIGNAL %.0f" % Link.blackout_remaining() if Link.is_blackout() else "",
	])
	if _banner_text != "":
		lines.append("!! " + _banner_text)
	for n in _notes:
		lines.append("> " + n)
	if not _status.is_empty():
		lines.append(str(_status))
	if _radio_text != "":
		lines.append(_radio_text)
	_label.text = "\n".join(lines)


## "" hides the HUD. "launch" | "run" | "mining" pick which panels show.
func set_mode(mode: String) -> void:
	_mode = mode
	visible = mode != ""


## Removes all tracks, notifications, banners and radio text. Call when a mission starts.
func clear() -> void:
	_tracks.clear()
	_notes.clear()
	_banner_text = ""
	_radio_text = ""
	_status = {}


## Called by FeedView. The HUD projects tracked nodes through feed.project().
func set_feed(feed: Node) -> void:
	_feed = feed


## Merges into the status panel. Keys: see CONTRACTS.md.
func set_status(values: Dictionary) -> void:
	_status.merge(values, true)


func set_hints(_text: String) -> void:
	pass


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
