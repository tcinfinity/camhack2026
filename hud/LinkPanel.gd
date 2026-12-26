extends VBoxContainer
## Top-left link block (design 06): EARTH and SIGNAL clocks (with a live feed,
## where those would be equal, when an order is SENT and how late it ARRIVES),
## the packet line, the camera tier badge and the large amber one-way delay. Reads Link and
## GameState by itself. Owner: A (restyle: D).

const PULSE_SCALE := 1.22
const PULSE_S := 0.35
const WIDTH := 430.0

var packet_line: Control   # teach targets
var delay_row: Control
var _earth: Label
var _last: Label
var _tier_row: HBoxContainer
var _blocked: Label  # replaces the tier row while the Sun blocks the link
var _tier_name: Label
var _tier_label: Label
var _delta: Label
var _delta_caption: Label
var _shown_delay := ""
var _pulse: Tween
## CB-005 dig: no camera underground, so the badge names none.
var sonar_only := false


func _init() -> void:
	add_theme_constant_override("separation", 6)
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var clocks := HBoxContainer.new()
	_earth = HudStyle.text("EARTH 00:00:00.0", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	_earth.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clocks.add_child(_earth)
	_last = HudStyle.text("SIGNAL 00:00:00.0", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	clocks.add_child(_last)
	add_child(clocks)

	var strip := PacketStrip.new()
	packet_line = strip
	strip.blocked_label = false  # shown below, inside the block
	add_child(strip)

	# Camera tier badge: thin outlined name, then the resolution label.
	_tier_row = HBoxContainer.new()
	var tier := _tier_row
	tier.add_theme_constant_override("separation", 12)
	var badge := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = HudStyle.TEXT
	box.set_border_width_all(1)
	box.content_margin_left = 8.0
	box.content_margin_right = 6.0
	box.content_margin_top = 1.0
	box.content_margin_bottom = 1.0
	badge.add_theme_stylebox_override("panel", box)
	_tier_name = HudStyle.text("", HudStyle.LABEL, HudStyle.TEXT, "caps_bold")
	badge.add_child(_tier_name)
	tier.add_child(badge)
	_tier_label = HudStyle.text("", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	tier.add_child(_tier_label)
	add_child(tier)
	_blocked = HudStyle.text("LINK BLOCKED BY THE SUN", HudStyle.LABEL, HudStyle.RED, "caps_bold")
	_blocked.visible = false
	add_child(_blocked)

	var delay := HBoxContainer.new()
	delay_row = delay
	delay.add_theme_constant_override("separation", 12)
	_delta = HudStyle.floating(HudStyle.label("0.0s", 46, HudStyle.AMBER, "mono"), HudStyle.CAPS_SHADOW)
	delay.add_child(_delta)
	_delta_caption = HudStyle.text("SIGNAL DELAY", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	HudStyle.share_baseline(_delta_caption, _delta)
	delay.add_child(_delta_caption)
	add_child(delay)
	HudStyle.ignore_mouse(self)


func _ready() -> void:
	GameState.camera_tier_changed.connect(_show_tier)
	_show_tier(GameState.camera_tier)


## The badge names the rover's camera; the label says what the feed is drawn
## at, which the graphics quality may raise (GraphicsSettings.look_tier).
func _show_tier(tier: int) -> void:
	var n := Tuning.CAMERA_TIERS.size()
	var t: Dictionary = Tuning.CAMERA_TIERS[clampi(tier, 1, n) - 1]
	var drawn: Dictionary = Tuning.CAMERA_TIERS[clampi(GraphicsSettings.look_tier(tier), 1, n) - 1]
	_tier_name.text = "CAM " + str(t["name"])
	_tier_label.text = str(drawn["label"])


## While the shown FeedView has a quality set, the badge names no tier.
func _show_quality() -> void:
	var feed: Variant = HUD.get("_feed")
	if is_instance_valid(feed) and feed is FeedView and feed.quality >= 0.0:
		_tier_name.text = "CAMERA"
		_tier_label.text = feed.quality_label
	elif _tier_name.text == "CAMERA":
		_show_tier(GameState.camera_tier)


func _process(_dt: float) -> void:
	_show_quality()
	if sonar_only:
		_tier_name.text = "NO CAMERA, SONAR ONLY"
		_tier_label.text = ""
	elif _tier_name.text == "NO CAMERA, SONAR ONLY":
		_show_tier(GameState.camera_tier)
	var earth := HudStyle.earth_now()
	var dark := Link.is_blackout()
	if Tuning.FEED_DELAY == 0.0 and not dark:
		_earth.text = "SENT " + HudStyle.clock(earth)
		_last.text = "ARRIVES +%.1f s" % Link.delay
	else:
		_earth.text = "EARTH " + HudStyle.clock(earth)
		# Frozen during a blackout, because displayed_age() keeps counting up.
		_last.text = "SIGNAL " + HudStyle.clock(earth - Link.displayed_age())
	_blocked.visible = dark
	_tier_row.visible = not dark
	if dark:
		# The picture's age replaces the delay, in red, counting up.
		_delta.text = "%.1fs" % Link.displayed_age()
		HudStyle.recolor(_delta, HudStyle.RED)
		_delta_caption.text = "SINCE LAST SIGNAL"
		_shown_delay = ""
		return
	var text := "%.1fs" % Link.delay
	if text != _shown_delay:
		HudStyle.recolor(_delta, HudStyle.AMBER)
		_delta_caption.text = "SIGNAL DELAY"
		if _shown_delay != "":
			_do_pulse()
		_shown_delay = text
		_delta.text = text


## The number briefly grows and flashes white when the delay changes.
func _do_pulse() -> void:
	if _pulse != null and _pulse.is_running():
		return
	_delta.pivot_offset = Vector2(0.0, _delta.size.y * 0.5)
	_delta.scale = Vector2.ONE * PULSE_SCALE
	HudStyle.recolor(_delta, HudStyle.TEXT)
	_pulse = create_tween().set_parallel()
	_pulse.tween_property(_delta, "scale", Vector2.ONE, PULSE_S).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_pulse.tween_method(
			func(c: Color) -> void: HudStyle.recolor(_delta, c),
			HudStyle.TEXT, HudStyle.AMBER, PULSE_S)
