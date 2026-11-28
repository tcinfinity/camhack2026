extends CanvasLayer
## Shared HUD. See docs/CONTRACTS.md §HUD. Owner: A.
##
## Built in code from the components beside this file. Done: frame, link panel,
## uplink queue, status panel, notifications, banner, radio subtitles, telemetry
## tag, tracker, loss-of-signal card.

const LinkPanelScript := preload("res://hud/LinkPanel.gd")
const UplinkQueueScript := preload("res://hud/UplinkQueue.gd")
const StatusPanelScript := preload("res://hud/StatusPanel.gd")
const HudFrameScript := preload("res://hud/HudFrame.gd")
const NotificationsScript := preload("res://hud/Notifications.gd")
const BannerScript := preload("res://hud/Banner.gd")
const RadioSubtitleScript := preload("res://hud/RadioSubtitle.gd")
const TelemetryTagScript := preload("res://hud/TelemetryTag.gd")
const TrackerScript := preload("res://hud/Tracker.gd")
const LossOfSignalScript := preload("res://hud/LossOfSignal.gd")
const SIDE_PANELS_TOP := 330.0

var _feed: Node = null
var _mode := ""
var _status := {}
var _root: Control
var _queue: Control
var _status_panel: Control
var _notes: Control
var _banner: Control
var _radio: Control
var _telemetry: Control
var _tracker: Control
var _los: Control
var _glitch_tag: PanelContainer
var _glitch_label: Label



func _ready() -> void:
	layer = 10
	_build()
	Link.radio_arrived.connect(_on_radio_arrived)
	set_mode("")


func _process(_delta: float) -> void:
	if not visible:
		return
	# Brackets and the telemetry tag would sit on a frozen frame, so they hide.
	_tracker.visible = not Link.is_blackout()
	var glitch: GlitchFX = null
	if is_instance_valid(_feed) and _feed is FeedView:
		glitch = _feed.glitch
	_glitch_tag.visible = glitch != null and Link.now < glitch.tag_until
	if _glitch_tag.visible:
		_glitch_label.text = "PACKET LOSS · FRAME %07d REBUILT" % glitch.frame_id


## "" hides the HUD. "launch" | "run" | "mining" pick which panels show.
func set_mode(mode: String) -> void:
	_mode = mode
	visible = mode != ""
	_status_panel.set_mode(mode)
	_notes.set_left(mode == "mining")
	# Mining: centred between the uplink queue and the block editor.
	_los.centre_x = 0.4375 if mode == "mining" else 0.5
	_place_status()


## Removes all tracks, notifications, banners and radio text. Call when a mission starts.
func clear() -> void:
	_tracker.clear()
	_notes.clear()
	_banner.clear()
	_radio.clear()
	_telemetry.anchor = null
	_los.program_name = ""
	_los.uploaded_at = -1.0
	_status = {}
	_status_panel.clear()
	_queue.set_hints("")


## Called by FeedView. The HUD projects tracked nodes through feed.project().
func set_feed(feed: Node) -> void:
	_feed = feed
	_telemetry.feed = feed
	_tracker.feed = feed


## Merges into the status panel. Keys: see CONTRACTS.md.
func set_status(values: Dictionary) -> void:
	_status.merge(values, true)
	_status_panel.set_status(values)


func set_hints(text: String) -> void:
	_queue.set_hints(text)


## Brackets + label chip that follow `node` in the feed. kinds: hazard, powerup,
## pickup, info, falling_rock. opts: size (Vector3), edge_arrow (bool);
## falling_rock also shadow (Node3D, required), lane (int), impact_at (Link.now).
func track(node: Node3D, kind: String, label: String, opts := {}) -> int:
	return _tracker.add(node, kind, label, opts)


func update_track(handle: int, label: String, opts := {}) -> void:
	_tracker.update(handle, label, opts)


## Safe on unknown handles; freed nodes untrack themselves.
func untrack(handle: int) -> void:
	_tracker.remove(handle)


## Slides in under the link panel, holds for `seconds`, slides out. Max 3.
## kinds: info, hazard, powerup, pickup, delay.
func notify(text: String, kind := "info", seconds := 3.0, subtext := "") -> void:
	_notes.add(text, kind, seconds, subtext)


## Wide warning band. levels: warning < danger < critical; a lower level never
## replaces a higher one. countdown > 0 counts down and removes itself.
func banner(text: String, level := "warning", countdown := -1.0) -> void:
	_banner.show_banner(text, level, countdown)


func clear_banner() -> void:
	_banner.hide_banner()


## The node the TELEMETRY T-x.x s chip hangs under (the displayed craft).
func set_telemetry_anchor(node: Node3D) -> void:
	_telemetry.anchor = node


## CB-001 §4: the top-right mission objective. `progress` 0..1 draws the thin
## progress line (negative hides it). STUB until the HUD restyle lands.
func set_objective(_title: String, _text: String, _progress := -1.0, _detail := "") -> void:
	pass


## Name shown on the loss-of-signal card ("ROVER RUNNING <name>").
func set_program_name(program_name: String) -> void:
	_los.program_name = program_name


func _on_radio_arrived(line_id: String, lateness: float) -> void:
	_radio.show_line(RadioLines.text(line_id), lateness)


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

	_tracker = TrackerScript.new()
	_root.add_child(_tracker)
	_root.move_child(_tracker, 1)  # above the frame, under every panel
	_telemetry = TelemetryTagScript.new()
	_root.add_child(_telemetry)
	_notes = NotificationsScript.new()
	_root.add_child(_notes)
	_radio = RadioSubtitleScript.new()
	_root.add_child(_radio)
	_banner = BannerScript.new()
	_root.add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_KEEP_SIZE)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.position.y = _banner.TOP

	_los = LossOfSignalScript.new()
	_root.add_child(_los)

	# "PACKET LOSS · FRAME ####### REBUILT", above the uplink queue.
	_glitch_tag = PanelContainer.new()
	_glitch_tag.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.CYAN, HudStyle.PANEL_BG, 0.0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	_glitch_tag.add_child(margin)
	_glitch_label = HudStyle.label("", 12, HudStyle.CYAN, "mono")
	margin.add_child(_glitch_label)
	_glitch_tag.position = Vector2(HudStyle.INSET, SIDE_PANELS_TOP - 40.0)
	_glitch_tag.visible = false
	_root.add_child(_glitch_tag)
	HudStyle.ignore_mouse(_glitch_tag)
	Link.command_sent.connect(_on_command_sent)
	HudStyle.ignore_mouse(_root)


## Right side under the link panel; in mining the right third belongs to the
## block editor, so the panel sits bottom-left above the feed label instead.
func _place_status() -> void:
	_status_panel.size = _status_panel.get_combined_minimum_size()
	if _mode == "mining":
		_status_panel.position = Vector2(HudStyle.INSET, _root.size.y - 96.0 - _status_panel.size.y)
	else:
		_status_panel.position = Vector2(_root.size.x - HudStyle.INSET - _status_panel.size.x, SIDE_PANELS_TOP)


## The loss-of-signal card names the last program uploaded and when;
## set_program_name() overrides the name.
func _on_command_sent(entry: Dictionary) -> void:
	var cmd: Dictionary = entry["cmd"]
	if cmd.get("type", "") == "program":
		_los.program_name = str(cmd.get("name", "PROGRAM"))
		_los.uploaded_at = HudStyle.earth_now()
