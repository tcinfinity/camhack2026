extends Control
## One high-priority warning, top-centre (design 06): a small red level label
## (WARNING / DANGER / CRITICAL), a large spaced title, a one-line detail and
## thin red lines running out left and right; an optional countdown sits after
## the title. Wipes in from the centre, pulses gently, plays an alarm blip.
## One at a time; a lower level never replaces a higher one. Owner: A (restyle: D).
##
## "VOLCANO ERUPTION · LANES 2–3" shows VOLCANO ERUPTION as the title and
## "Lanes 2–3" as the detail. HUD sets this control's rect (_place_banner) so it
## stays clear of the link block, and of the block editor in mining.

const LEVELS := {"warning": 0, "danger": 1, "critical": 2}
const LEVEL_NAMES := ["WARNING", "DANGER", "CRITICAL"]
const HEIGHT := 92.0
const TITLE_SIZE := 30
const TITLE_MIN := 20
const DETAIL_SIZE := 16
const LINE_GAP := 22.0    # title to the red lines
const WIPE_S := 0.22
const FADE_S := 0.2

var text := ""
var level := -1          # -1 = nothing showing
var remaining := -1.0    # countdown seconds, -1 = none
var _t := 0.0
var _fading := false
var _link_now := 0.0     # Link.now at the last advance()
var _clip: Control       # grows from the centre for the wipe
var _paint: Control      # banner-sized, inside _clip; the banner draws on it


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(720.0, HEIGHT)
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_paint = Control.new()
	_paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint.draw.connect(_draw_banner)
	_clip.add_child(_paint)
	visible = false


## Returns false when a higher-level banner is already up.
func show_banner(new_text: String, new_level: String, countdown: float) -> bool:
	var lv: int = LEVELS.get(new_level, 0)
	if is_active() and lv < level:
		return false
	text = new_text
	level = lv
	remaining = countdown if countdown > 0.0 else -1.0
	_link_now = Link.now
	_t = 0.0
	_fading = false
	modulate.a = 1.0
	visible = true
	Audio.sfx("alarm")
	return true


func hide_banner() -> void:
	if is_active():
		_fading = true
		_t = 0.0


func clear() -> void:
	level = -1
	text = ""
	_fading = false
	visible = false


func is_active() -> bool:
	return level >= 0 and not _fading


func _process(delta: float) -> void:
	advance(delta)


## The countdown follows Link.now, so it agrees with the mission's own timers
## on long frames and when a mission steps Link by itself. When the link clock
## has not moved (tests driving advance() directly, the HUD demo) it falls back
## to `delta`. The wipe and pulse always use `delta`.
func advance(delta: float) -> void:
	if level < 0:
		return
	var link_step := Link.now - _link_now
	_link_now = Link.now
	_t += delta
	if _fading:
		modulate.a = maxf(1.0 - _t / FADE_S, 0.0)
		if modulate.a <= 0.0:
			clear()
		return
	if remaining > 0.0:
		# Link.reset puts the clock back: that step counts as nothing.
		remaining -= delta if link_step == 0.0 else maxf(link_step, 0.0)
		if remaining <= 0.0:
			remaining = 0.0
			hide_banner()
	var reveal := 1.0 - pow(1.0 - clampf(_t / WIPE_S, 0.0, 1.0), 3.0)
	var w := size.x * reveal
	_clip.position = Vector2((size.x - w) * 0.5, 0.0)
	_clip.size = Vector2(w, size.y)
	_paint.position = -_clip.position
	_paint.size = size
	_paint.queue_redraw()


func _draw_banner() -> void:
	var parts := text.split(" · ", false, 1)
	var title := parts[0] if parts.size() > 0 else ""
	var detail := HudStyle.sentence(parts[1]) if parts.size() > 1 else ""
	var pulse := 0.5 + 0.5 * sin(_t * (9.0 if level >= 2 else 5.0))
	var cx := size.x * 0.5

	var label_font := HudStyle.font("caps_bold", HudStyle.LABEL)
	# Steady, not pulsing, with the strong shadow: small red caps over the sky.
	HudStyle.draw_text(_paint, label_font, Vector2(0.0, 15.0), LEVEL_NAMES[clampi(level, 0, 2)],
			HudStyle.LABEL, HudStyle.RED, HORIZONTAL_ALIGNMENT_CENTER, size.x, HudStyle.TRACK_SHADOW)

	# Title (+ countdown), shrunk until it leaves room for the red lines.
	var count := ""
	if remaining >= 0.0:
		count = "%d" % ceili(remaining) if remaining >= 1.0 else "%.1f" % remaining
	var fs := TITLE_SIZE
	var title_w := 0.0
	var count_w := 0.0
	var gap := 0.0
	while true:
		title_w = HudStyle.font("title", fs).get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		count_w = HudStyle.font("mono", fs).get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		gap = fs * 0.6 if count != "" else 0.0
		if title_w + gap + count_w <= size.x - 2.0 * (LINE_GAP + 28.0) or fs <= TITLE_MIN:
			break
		fs -= 1
	var total := title_w + gap + count_w
	var x0 := cx - total * 0.5
	var baseline := 52.0
	HudStyle.draw_text(_paint, HudStyle.font("title", fs), Vector2(x0, baseline), title, fs, HudStyle.TEXT)
	if count != "":
		HudStyle.draw_text(_paint, HudStyle.font("mono", fs), Vector2(x0 + title_w + gap, baseline), count, fs,
				HudStyle.RED.lerp(HudStyle.TEXT, pulse * 0.35))

	# Thin red lines out to both ends, at the title's mid-height.
	var y := baseline - fs * 0.36
	var line := Color(HudStyle.RED, 0.8 + 0.2 * pulse)
	if x0 - LINE_GAP > 0.0:
		HudStyle.draw_rule(_paint, Vector2(0.0, y), Vector2(x0 - LINE_GAP, y), line, 1.0)
	if x0 + total + LINE_GAP < size.x:
		HudStyle.draw_rule(_paint, Vector2(x0 + total + LINE_GAP, y), Vector2(size.x, y), line, 1.0)

	if detail != "":
		HudStyle.draw_text(_paint, HudStyle.font("label"), Vector2(0.0, baseline + 26.0), detail, DETAIL_SIZE,
				HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
