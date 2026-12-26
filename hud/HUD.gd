extends CanvasLayer
## Shared HUD. See docs/CONTRACTS.md §HUD. Owner: A.
##
## Built in code from the components beside this file: link block, uplink
## queue, status panel, notifications, banner, radio subtitles, telemetry tag,
## tracker, loss-of-signal card. Layout and style follow docs/design/06 (CB-001 §4):
## link block top-left, commands bottom-left, status bottom-right, radio
## bottom-centre. In mining and dig the right side belongs to the program editor,
## so status, objective and notifications move to the left.

const LinkPanelScript := preload("res://hud/LinkPanel.gd")
const UplinkQueueScript := preload("res://hud/UplinkQueue.gd")
const StatusPanelScript := preload("res://hud/StatusPanel.gd")
const NotificationsScript := preload("res://hud/Notifications.gd")
const BannerScript := preload("res://hud/Banner.gd")
const RadioSubtitleScript := preload("res://hud/RadioSubtitle.gd")
const TelemetryTagScript := preload("res://hud/TelemetryTag.gd")
const TrackerScript := preload("res://hud/Tracker.gd")
const LossOfSignalScript := preload("res://hud/LossOfSignal.gd")
const ObjectiveScript := preload("res://hud/Objective.gd")
const TeachScript := preload("res://hud/TeachOverlay.gd")
const WeaponBarScript := preload("res://hud/WeaponBar.gd")
const BossBarScript := preload("res://hud/BossBar.gd")
const TOP := 40.0       # screen top to the link block
const BOTTOM := 48.0    # screen bottom to the lowest text line
const STACK_GAP := 28.0 # mining: between the uplink queue and the status panel
## The craft commands fly to, by mode (the in-flight header).
const CRAFT_NAMES := {"launch": "ROCKET", "landing": "LANDER", "dig": "DRILL BOT",
		"dig_layers": "ROVER"}
const BANNER_TOP := 34.0
const RADIO_OVER_BAR := 18.0
const BANNER_TOP_BOSS := 64.0   # under the boss bar
const BANNER_TOP_TITLED := 112.0  # dig_layers: under DigHud's layer title
const DIG_MAP_LEFT := 340.0  # dig_layers: right of the layer stack
const DIG_MAP_CENTRE := 740.0
const DIG_NOTES_TOP := 212.0  # below a banner
const OBJECTIVE_GAP := 24.0  # mining: link block to objective, objective to notifications
const BANNER_CLEAR := 28.0  # banner ends to the link block / block editor

var _feed: Node = null
var _mode := ""
var _status := {}
var _root: Control
var _frame: Control  # the feed's 16:9 rect: everything but the tracker lays out in it
var _link_panel: Control
var _queue: Control
var _status_panel: Control
var _notes: Control
var _banner: Control
var _radio: Control
var _telemetry: Control
var _tracker: Control
var _los: Control
var _objective: Control
var _teach: CanvasLayer
var _glitch_tag: Label
var _weapons: Control
var _boss: Control



func _ready() -> void:
	layer = 10
	_build()
	_teach = TeachScript.new()
	_teach.name = "Teach"
	add_child(_teach)
	_teach.target = teach_rect
	_teach.finished.connect(func(id: String) -> void: teach_done.emit(id))
	_connect_skip.call_deferred()  # Debug is added after the HUD
	Link.radio_arrived.connect(_on_radio_arrived)
	set_mode("")


func _process(_delta: float) -> void:
	if not visible:
		return
	_fit_frame()
	# Brackets and the telemetry tag would sit on a frozen frame, so they hide.
	_tracker.visible = not Link.is_blackout()
	var glitch: GlitchFX = null
	if is_instance_valid(_feed) and _feed is FeedView:
		glitch = _feed.glitch
	_glitch_tag.visible = glitch != null and Link.now < glitch.tag_until
	if _glitch_tag.visible:
		_glitch_tag.text = "PACKET LOSS · FRAME %07d REBUILT" % glitch.frame_id


## "" hides the HUD. "launch" | "landing" | "run" | "boss" | "mining" | "dig" pick which
## ("boss" is "run" without the slope, power-up and ore rows)
## panels show and where. "dig_layers" is the CB-005 dig: DigHud draws its own
## rover numbers and title, so no status block; the banner sits under the title,
## notes left of the map, the radio line under DigHud's tile key.
func set_mode(mode: String) -> void:
	_mode = mode
	visible = mode != ""
	if mode == "":
		_teach.cancel()
	_status_panel.set_mode(mode)
	_status_panel.visible = mode != "dig_layers"
	_queue.visible = mode != "dig_layers"  # the dig lists its commands in its own column
	_status_panel.set_align_left(_editor_mode())
	_objective.set_align_left(_editor_mode())
	_queue.set_craft(CRAFT_NAMES.get(mode, "ROVER"))
	var layered := mode == "dig_layers"
	_notes.set_left(_editor_mode() or layered)
	if layered:
		_notes.offset_left = DIG_MAP_LEFT  # the layer stack has the left edge
	_link_panel.sonar_only = layered
	# Mining: centred between the uplink queue and the block editor.
	_los.centre_x = {"mining": 0.4375, "dig": 0.33, "dig_layers": 0.4625}.get(mode, 0.5)
	_place_panels()


## Removes all tracks, notifications, banners and radio text. Call when a mission starts.
func clear() -> void:
	_teach.cancel()
	teach_focus = Callable()
	_tracker.clear()
	_notes.clear()
	_banner.clear()
	_radio.clear()
	_objective.clear()
	_telemetry.anchor = null
	_tracker.avoid = null
	_los.program_name = ""
	_los.uploaded_at = -1.0
	_status = {}
	_status_panel.clear()
	_queue.set_hints("")
	_weapons.set_slots([])
	_boss.set_boss("", 1, 0, 1.0)


## Called by FeedView. The HUD projects tracked nodes through feed.project().
func set_feed(feed: Node) -> void:
	_feed = feed
	_telemetry.feed = feed
	_tracker.feed = feed
	_fit_frame()


## Merges into the status panel. Keys: see CONTRACTS.md.
func set_status(values: Dictionary) -> void:
	_status.merge(values, true)
	_status_panel.set_status(values)


func set_hints(text: String) -> void:
	_queue.set_hints(text.replace(" · ", "    "))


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
	_tracker.avoid = node  # tracked labels keep off the craft and its tag


## CB-002 §1.3 pause-and-teach: pauses the tree (Link, the mission and the HUD
## stop), dims the screen, rings the HUD element and shows `text` until the
## player presses Space; under --autoplay it continues after
## Tuning.TEACH_AUTOPLAY_S. Await `teach_done`.
## element_id: "delay" | "packet_line" | "status_light" | "queue" | "telemetry_tag"
## | "objective" | "speed" | "cargo" | "world" (the rect teach_focus returns: a
## thing in the feed) | "" (no ring). A hidden element gets no
## ring. A second call while one is up waits its turn. HUD.clear(),
## set_mode("") and skipping the mission drop a beat without teach_done.
signal teach_done(element_id: String)
## CB-005: the mission's Rect2 for the "world" element. Dropped by clear().
var teach_focus := Callable()


func teach(element_id: String, text: String) -> void:
	# The HUD is about to freeze, so bring it up to date first.
	_link_panel._process(0.0)
	_telemetry._process(0.0)
	_queue.settle()
	_place_panels()
	_teach.start(element_id, text)


func is_teaching() -> bool:
	return _teach.is_active()


## Screen rect of a teach element's visible content; empty if it is not shown.
func teach_rect(element_id: String) -> Rect2:
	if not visible:
		return Rect2()
	var c: Control = null
	match element_id:
		"world":
			return teach_focus.call() if teach_focus.is_valid() else Rect2()
		"delay":
			c = _link_panel.delay_row
		"packet_line":
			c = _link_panel.packet_line
		"status_light":
			c = _queue.status_light
		"queue":
			c = _queue
		"telemetry_tag":
			c = _telemetry
		"objective":
			c = _objective
		"speed":
			c = _status_panel.row("speed")
		"cargo":
			c = _status_panel.row("cargo")
			if not c.visible:  # a run without cargo counts ore
				c = _status_panel.row("ore")
	return _content_rect(c) if c != null else Rect2()


## The union of what `c` actually shows: containers stretch wider than their text.
static func _content_rect(c: Control) -> Rect2:
	if not c.is_visible_in_tree() or c.modulate.a <= 0.0:
		return Rect2()
	if c.has_method("content_rect"):
		return c.content_rect()
	var out := Rect2()
	var has_children := false
	for child in c.get_children():
		if child is Control:
			has_children = true
			var r := _content_rect(child)
			if r.has_area():
				out = r if not out.has_area() else out.merge(r)
	return out if has_children else c.get_global_rect()


func _connect_skip() -> void:
	Debug.skip_mission.connect(func() -> void: _teach.cancel())


## CB-001 §4: the mission objective, top-right (left under the link block in
## mining). `title` is the small spaced mission label, `text` the objective
## sentence, `progress` 0..1 draws the thin progress line (negative hides it),
## `detail` the remaining text under it. Empty title and text hide the block.
func set_objective(title: String, text: String, progress := -1.0, detail := "") -> void:
	_objective.set_objective(title, text, progress, detail)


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
	_frame = Control.new()
	_frame.name = "Frame"
	_frame.size = _root.size
	_root.add_child(_frame)

	_link_panel = LinkPanelScript.new()
	_frame.add_child(_link_panel)
	_link_panel.position = Vector2(HudStyle.INSET, TOP)

	_queue = UplinkQueueScript.new()
	_frame.add_child(_queue)
	_queue.minimum_size_changed.connect(_place_panels, CONNECT_DEFERRED)

	_status_panel = StatusPanelScript.new()
	_frame.add_child(_status_panel)
	_status_panel.minimum_size_changed.connect(_place_panels, CONNECT_DEFERRED)
	_frame.resized.connect(_place_panels)
	_root.resized.connect(_fit_frame)

	_tracker = TrackerScript.new()
	_root.add_child(_tracker)
	_root.move_child(_tracker, 0)  # under every panel; fits itself to the feed
	_telemetry = TelemetryTagScript.new()
	_root.add_child(_telemetry)
	_notes = NotificationsScript.new()
	_frame.add_child(_notes)
	_radio = RadioSubtitleScript.new()
	_frame.add_child(_radio)
	_banner = BannerScript.new()
	_frame.add_child(_banner)

	_objective = ObjectiveScript.new()
	_frame.add_child(_objective)
	_objective.minimum_size_changed.connect(_place_panels, CONNECT_DEFERRED)
	_objective.visibility_changed.connect(_place_panels, CONNECT_DEFERRED)

	_los = LossOfSignalScript.new()
	_frame.add_child(_los)

	# "PACKET LOSS · FRAME ####### REBUILT", under the link block.
	_weapons = WeaponBarScript.new()
	_frame.add_child(_weapons)
	_boss = BossBarScript.new()
	_frame.add_child(_boss)

	_glitch_tag = HudStyle.text("", HudStyle.LABEL, HudStyle.CYAN, "caps_bold")
	_glitch_tag.position = Vector2(HudStyle.INSET, TOP + _link_panel.get_combined_minimum_size().y + 12.0)
	_glitch_tag.visible = false
	_frame.add_child(_glitch_tag)
	Link.command_sent.connect(_on_command_sent)
	HudStyle.ignore_mouse(_root)


## The HUD lays out in the feed's 16:9 rect, so on a 16:10 screen nothing sits
## on the letterbox bars; the whole HUD when there is no feed.
func _fit_frame() -> void:
	var r := Rect2(Vector2.ZERO, _root.size)
	if is_instance_valid(_feed) and _feed.has_method("_feed_rect"):
		r = _feed._feed_rect()
	if r != Rect2(_frame.position, _frame.size):
		_frame.position = r.position
		_frame.size = r.size


## Top-centre, between the link block and its mirror on the right. In mining
## the banner and the radio line are centred in the space left of the block
## editor instead.
func _place_banner() -> void:
	var left := HudStyle.INSET + _link_panel.get_combined_minimum_size().x + BANNER_CLEAR
	var right := _frame.size.x - left
	_radio.centre = -1.0
	var radio_width: float = _radio.WIDTH
	if _mode == "dig_layers":
		_radio.centre = DIG_MAP_CENTRE + (_frame.size.x - 1600.0) * 0.5
	if _editor_mode():
		right = _editor_left() - BANNER_CLEAR
		var queue_end := HudStyle.INSET + _queue.size.x
		_radio.centre = (queue_end + _editor_left()) * 0.5
		radio_width = minf(radio_width, _editor_left() - queue_end - BANNER_CLEAR)
	_radio.width = radio_width
	_banner.position = Vector2(left, BANNER_TOP_TITLED if _mode == "dig_layers" \
			else (BANNER_TOP_BOSS if _boss.visible else BANNER_TOP))
	_banner.size = Vector2(maxf(right - left, 200.0), _banner.HEIGHT)
	_radio.place()


## Top-right, level with the link block. In mining the right third belongs to
## the block editor, so it goes on the left under the link block and the
## notifications start under it.
func _place_objective() -> void:
	_objective.size = _objective.get_combined_minimum_size()
	_notes.top = DIG_NOTES_TOP if _mode == "dig_layers" else _notes.TOP
	if _editor_mode():
		var y := TOP + _link_panel.get_combined_minimum_size().y + OBJECTIVE_GAP
		_objective.position = Vector2(HudStyle.INSET, y)
		if _objective.visible:
			_notes.top = maxf(_notes.TOP, y + _objective.size.y + OBJECTIVE_GAP)
	else:
		_objective.position = Vector2(_frame.size.x - HudStyle.INSET - _objective.size.x, TOP)


## Mining and dig give their right side to a program editor.
func _editor_mode() -> bool:
	return _mode in ["mining", "dig"]


## Where that editor starts.
func _editor_left() -> float:
	var w: float = Tuning.HUD_DIG_EDITOR_WIDTH if _mode == "dig" else Tuning.MINING_EDITOR_WIDTH
	return _frame.size.x - HudStyle.INSET - w


## Status bottom-right with the in-flight commands bottom-left. In mining the
## right third belongs to the block editor, so the status panel sits
## bottom-left and the commands stack above it.
func _place_panels() -> void:
	_place_weapons()
	_place_banner()
	_place_objective()
	var h := _frame.size.y
	_status_panel.size = _status_panel.get_combined_minimum_size()
	_queue.size = _queue.get_combined_minimum_size()
	var status_y := h - BOTTOM - _status_panel.size.y
	if _editor_mode():
		_status_panel.position = Vector2(HudStyle.INSET, status_y)
		_queue.position = Vector2(HudStyle.INSET, status_y - STACK_GAP - _queue.size.y)
	else:
		_status_panel.position = Vector2(_frame.size.x - HudStyle.INSET - _status_panel.size.x, status_y)
		_queue.position = Vector2(HudStyle.INSET, h - BOTTOM - _queue.size.y)


## A boss's health, top centre (BossBar.gd): `title` (empty hides it), one thin
## segment per phase, `left` 0..1 of the current one.
func set_boss(title: String, phases: int, phase: int, left: float) -> void:
	var was: bool = _boss.visible
	_boss.set_boss(title, phases, phase, left)
	if _boss.visible != was:
		_place_panels()


## The weapons bar (WeaponBar.gd): one slot per weapon, bottom centre; an
## empty array hides it. Slot keys: id, name, key, ready (0..1), count (-1 = no
## limit), available, lands_in (-1 = nothing in the air). The radio line moves
## up over it.
func set_weapons(slots: Array) -> void:
	var was: bool = _weapons.visible
	_weapons.set_slots(slots)
	if _weapons.visible != was:
		_place_panels()
	else:
		_weapons.place(_frame.size)


func _place_weapons() -> void:
	_weapons.place(_frame.size)
	_boss.place(_frame.size)
	if _mode == "dig_layers":
		_radio.bottom = 16.0
	elif _weapons.visible:
		_radio.bottom = _weapons.BOTTOM + _weapons.HEIGHT + RADIO_OVER_BAR  # over the bar, its wash too
	else:
		_radio.bottom = _radio.BOTTOM
	_radio.plate = _weapons.visible and _mode != "dig_layers"


## The loss-of-signal card names the last program uploaded and when;
## set_program_name() overrides the name.
func _on_command_sent(entry: Dictionary) -> void:
	var cmd: Dictionary = entry["cmd"]
	if cmd.get("type", "") == "program":
		_los.program_name = str(cmd.get("name", "PROGRAM"))
		_los.uploaded_at = HudStyle.earth_now()
