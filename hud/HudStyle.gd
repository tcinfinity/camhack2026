class_name HudStyle
extends RefCounted
## The HUD look in one place: colours, fonts, text shadow, label factory.
## CB-001 §4 / docs/design/06: no panels on the feed, text floats over it with a
## soft dark shadow, lines are 1-2 px. One family, B612 (drawn for Airbus cockpit
## displays), for labels, sentences and numbers. Caps are set close, corners are
## square, and a picked menu item is inverse video: cyan belongs to commands.
## Colour meaning is fixed everywhere: cyan = commands going up, amber = telemetry
## coming down and delay readouts, red = hazards, green = power-ups.

const TEXT := Color("f4f1ec")
## CB-002 §1.3 command status light. Timothy confirms these at the first
## playtest, so change them here only.
const LIGHT_IDLE := Color("f4f1ec")       # white: nothing in flight
const LIGHT_SENT := Color("ff6a5c")       # red: sent, not yet at the craft
const LIGHT_RECEIVED := Color("ffe14d")   # yellow: executing, confirmation not back
const LIGHT_CONFIRMED := Color("8cf5b5")  # green: telemetry shows its effect
const TEXT_DIM := Color("d6cfc6")
const INK := Color("0b0d10")  # letters on a picked (inverse) item
const CYAN := Color("6fe3e8")
const AMBER := Color("ffc46b")
const RED := Color("ff6a5c")
const GREEN := Color("8cf5b5")
## The soft dark shadow under floating text (CSS 0 1px 8px rgba(20,10,8,0.55)).
const SHADOW := Color(20 / 255.0, 10 / 255.0, 8 / 255.0, 0.55)
## Unlit part of a thin track or segment line.
const SEGMENT_OFF := Color(244 / 255.0, 241 / 255.0, 236 / 255.0, 0.28)
## Panels are gone from the feed; these stay for the block editor, story cards
## and other screens that still draw a panel.
const PANEL_BG := Color(6 / 255.0, 10 / 255.0, 18 / 255.0, 0.72)
const BORDER := Color(244 / 255.0, 241 / 255.0, 236 / 255.0, 0.25)
## Small spaced caps labels (EARTH, IN FLIGHT TO ROVER, HULL, WARNING...):
## about 11 px cap height at 1512x982, the 16:10 demo screen, where the 16:9
## feed is letterboxed and drawn at 0.945 scale.
const LABEL := 18
## Small sentence text (hints, effect lines, sublines).
const SMALL := 15
## Feed edge to HUD text (and to the block editor and other side panels).
const INSET := 48.0
## Soft text shadow: (outline size in px at 14 px text, alpha) per layer. Wide
## and gently falling off, so it reads as one blurred shadow, not an outline.
const SHADOW_LAYERS: Array[Vector2] = [Vector2(3, 0.14), Vector2(6, 0.12), Vector2(10, 0.09),
		Vector2(15, 0.06), Vector2(21, 0.04)]
## No layer gets darker than this however strong the shadow: a stronger shadow
## deepens the whole blur instead of turning the innermost layer into a hard rim
## (which made small caps look outlined at 1512x982).
const SHADOW_LAYER_MAX := 0.3
## Letter spacing of the caps labels, as a fraction of the font size.
const CAPS_SPACING := 0.03
## Shadow multiplier for floating caps labels (review #66 finding 3).
const CAPS_SHADOW := 1.6
## Tracked-object label stacks: red and amber labels over pale sand and sky
## need more than the link block, which sits on a steadier background.
const TRACK_SHADOW := 2.4

const _FONTS := {
	"label": "res://hud/fonts/B612-Regular.ttf",
	"bold": "res://hud/fonts/B612-Bold.ttf",
}
static var _cache := {}


## kind: "label" (sentences, and numbers: every B612 figure is equally wide, so
## clocks tick without jitter) | "bold" | "caps" / "caps_bold" (label() sets these
## in capitals; pass `size` for their slight spacing). "medium", "mono_bold",
## "cond_medium", "cond_bold" and "title" are the bold; "mono" and "cond" the regular.
static func font(kind: String, size := 0) -> Font:
	var key := "%s@%d" % [kind, size] if kind.begins_with("caps") else kind
	if _cache.has(key):
		return _cache[key]
	var heavy := kind.ends_with("bold") or kind in ["medium", "cond_medium", "title"]
	var f: Font = load(_FONTS["bold" if heavy else "label"])
	if kind.begins_with("caps"):
		var spaced := FontVariation.new()
		spaced.base_font = f
		spaced.spacing_glyph = roundi(size * CAPS_SPACING)
		f = spaced
	_cache[key] = f
	return f


static func label(text: String, size: int, color := TEXT, kind := "label") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind, size))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.uppercase = kind.begins_with("caps")
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A floating label: text straight on the feed with the soft dark shadow.
## Small spaced caps get a stronger shadow: they are thin and sit over the
## brightest parts of the feed (the sky behind the link block).
static func text(content: String, size: int, color := TEXT, kind := "label") -> Label:
	return floating(label(content, size, color, kind), CAPS_SHADOW if kind.begins_with("caps") else 1.0)


static func panel(border := BORDER, bg := PANEL_BG, margin := 14.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = false
	return sb


## A menu button: plain bold text that turns inverse (dark on a light bar) while
## it is pointed at or has the keyboard. `framed` draws its outline at rest.
static func menu_button(b: Button, size: int, color := TEXT, framed := false, pad := 12.0) -> void:
	b.flat = false
	b.add_theme_font_override("font", font("bold"))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_disabled_color", Color(color, 0.35))
	for state: String in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, INK)
	for state: String in ["normal", "disabled", "hover", "pressed", "focus"]:
		var lit := state in ["hover", "pressed", "focus"]
		var box := panel(color if framed else Color.TRANSPARENT, color if lit else Color(PANEL_BG, 0.72 if framed else 0.0), pad)
		if state == "disabled":
			box.border_color.a *= 0.35
		box.content_margin_top = pad * 0.5
		box.content_margin_bottom = pad * 0.5
		b.add_theme_stylebox_override(state, box)


## Gives a label the soft dark shadow so it reads over bright sky and dark rock.
## Godot has no shadow blur, so the shadow is a stack of widening, fainter
## outlines (1 px down), which reads as a soft blur. The label then takes
## its look from label_settings: change its colour with recolor().
static func floating(l: Label, strength := 1.0) -> Label:
	var ls := LabelSettings.new()
	ls.font = l.get_theme_font("font")
	ls.font_size = l.get_theme_font_size("font_size")
	ls.font_color = l.get_theme_color("font_color")
	var spread := clampf(ls.font_size / 14.0, 1.0, 2.2)
	for layer: Vector2 in SHADOW_LAYERS:
		var i := ls.stacked_shadow_count
		ls.add_stacked_shadow()
		ls.set_stacked_shadow_offset(i, Vector2(0.0, 1.0))
		ls.set_stacked_shadow_outline_size(i, roundi(layer.x * spread))
		ls.set_stacked_shadow_color(i, Color(SHADOW, _layer_alpha(layer, strength)))
	l.label_settings = ls
	return l


## Status text as a sentence would put it: "HIT · STILL COMING" -> "HIT, STILL COMING".
static func plain(s: String) -> String:
	return s.replace(" · ", ", ")


## "LANES 2–3" -> "Lanes 2–3": caps text for a sentence line.
static func sentence(s: String) -> String:
	var low := s.to_lower()
	return low.left(1).to_upper() + low.substr(1)


static func _layer_alpha(layer: Vector2, strength: float) -> float:
	return minf(layer.y * strength, SHADOW_LAYER_MAX)


## Sets a label's text colour, floating or not.
static func recolor(l: Label, color: Color) -> void:
	if l.label_settings != null:
		l.label_settings.font_color = color
	else:
		l.add_theme_color_override("font_color", color)


## Puts a small floating label (in an HBox beside `big`) on the big label's
## baseline, as "2.3s SIGNAL DELAY" and "42 KM/H".
static func share_baseline(small: Label, big: Label) -> void:
	var b := big.label_settings
	var s := small.label_settings
	small.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	small.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	small.custom_minimum_size.y = b.font.get_ascent(b.font_size) + s.font.get_descent(s.font_size)


## draw_string with the floating-text shadow under it, for _draw() code. Alerts
## drawn this way (banner, tracked identifiers) sit on any part of the feed,
## bright haze included, so their shadow is half again as strong by default.
static func draw_text(ci: CanvasItem, f: Font, pos: Vector2, content: String, size: int,
		color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, strength := 1.5) -> void:
	content = plain(content)
	var spread := clampf(size / 14.0, 1.0, 2.2)
	for layer: Vector2 in SHADOW_LAYERS:
		ci.draw_string_outline(f, pos + Vector2(0.0, 1.0), content, align, width, size,
				roundi(layer.x * spread), Color(SHADOW, _layer_alpha(layer, strength) * color.a))
	ci.draw_string(f, pos, content, align, width, size, color)


## A thin line with a soft shadow under it, for _draw() code. Antialiased, so
## a 1 px line still shows when the HUD is scaled (0.945 at 1512x982).
static func draw_rule(ci: CanvasItem, from: Vector2, to: Vector2, color: Color, width := 1.0) -> void:
	ci.draw_line(from + Vector2(0.0, 1.0), to + Vector2(0.0, 1.0), Color(SHADOW, 0.35 * color.a), width + 2.0)
	ci.draw_line(from, to, color, width, true)


## Colour of the command status light for a Link command state.
static func light_color(state: String) -> Color:
	match state:
		"sent":
			return LIGHT_SENT
		"received":
			return LIGHT_RECEIVED
		"confirmed":
			return LIGHT_CONFIRMED
	return LIGHT_IDLE


## Colour for a track / notification kind.
static func kind_color(kind: String) -> Color:
	match kind:
		"hazard", "falling_rock":
			return RED
		"powerup":
			return GREEN
		"pickup", "delay":
			return AMBER
	return TEXT


## The HUD never takes mouse input, so UI under it (the block editor) stays usable.
static func ignore_mouse(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		ignore_mouse(child)


## Earth wall-clock time of day in seconds (with tenths).
static func earth_now() -> float:
	var t := Time.get_time_dict_from_system()
	return t["hour"] * 3600.0 + t["minute"] * 60.0 + t["second"] \
			+ fmod(Time.get_unix_time_from_system(), 1.0)


## hh:mm:ss.s for a time of day in seconds. Truncated to tenths first, so
## 59.96 s reads 59.9, not 60.0.
static func clock(seconds: float) -> String:
	var s := floorf(fposmod(seconds, 86400.0) * 10.0) / 10.0
	return "%02d:%02d:%04.1f" % [int(s / 3600.0), int(fmod(s, 3600.0) / 60.0), fmod(s, 60.0)]
