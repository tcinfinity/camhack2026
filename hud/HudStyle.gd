class_name HudStyle
extends RefCounted
## The HUD look in one place: colours, fonts, panel style, label factory. Owner: A.
## Colour meaning is fixed everywhere: cyan = commands going up, amber = telemetry
## coming down and delay readouts, red = hazards, green = power-ups.

const TEXT := Color("eaf2ff")
const TEXT_DIM := Color("a9b6cc")
const PANEL_BG := Color(6 / 255.0, 10 / 255.0, 18 / 255.0, 0.72)
const BORDER := Color(234 / 255.0, 242 / 255.0, 1.0, 0.25)
const CYAN := Color("5ce1e6")
const AMBER := Color("ffb547")
const RED := Color("ff5b5b")
const GREEN := Color("7cffb0")
const SEGMENT_OFF := Color(234 / 255.0, 242 / 255.0, 1.0, 0.16)
const MARGIN := 24.0   # screen edge to the corner brackets
const INSET := 48.0    # screen edge to panels

const _FONTS := {
	"label": "res://hud/fonts/ChakraPetch-Medium.ttf",
	"bold": "res://hud/fonts/ChakraPetch-SemiBold.ttf",
	"mono": "res://hud/fonts/JetBrainsMono.ttf",
}
static var _cache := {}


## kind: "label" | "bold" | "mono" | "caps" (label font with wide letter spacing)
## | "mono_bold".
static func font(kind: String) -> Font:
	if _cache.has(kind):
		return _cache[kind]
	var f: Font
	if kind == "caps":
		var fv := FontVariation.new()
		fv.base_font = load(_FONTS["label"])
		fv.spacing_glyph = 2
		f = fv
	elif kind == "mono_bold":
		var fv := FontVariation.new()
		fv.base_font = load(_FONTS["mono"])
		fv.variation_embolden = 0.6
		f = fv
	else:
		f = load(_FONTS[kind])
	_cache[kind] = f
	return f


static func label(text: String, size: int, color := TEXT, kind := "label") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func panel(border := BORDER, bg := PANEL_BG, margin := 14.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = false
	return sb


## For text that sits straight on the feed with no panel: a faint dark plate
## behind it. (An outline or offset shadow makes 11-12 px text look doubled
## on the pale sky.)
static func floating(l: Label) -> Label:
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(PANEL_BG, 0.42)
	plate.set_corner_radius_all(2)
	plate.content_margin_left = 6.0
	plate.content_margin_right = 6.0
	plate.content_margin_top = 2.0
	plate.content_margin_bottom = 2.0
	l.add_theme_stylebox_override("normal", plate)
	return l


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


## hh:mm:ss.s for a time of day in seconds.
static func clock(seconds: float) -> String:
	var s := fposmod(seconds, 86400.0)
	return "%02d:%02d:%04.1f" % [int(s / 3600.0), int(fmod(s, 3600.0) / 60.0), fmod(s, 60.0)]
