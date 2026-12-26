extends Control
## The BASE view's plot markers: a small square over every plot, on a line to
## what stands there, so a plot behind a building can be pointed at too. They
## push each other apart and never overlap, and one whose plot is out of the
## picture (the Defence Grid) waits at the edge. What it shows: "!" glowing, something
## here can be built for the first time; "+" an empty plot with something to
## build; an arrow, an upgrade within reach; else a dot. Base picks with at().

const SIZE := 26.0
const GAP := 8.0
const RISE := 26.0          # marker centre above the top of the building
const NEON := Color("5cf2ff")   # the holograms' light, not the menus'
const PASSES := 40
const TOP := 126.0          # under the tabs
const BOTTOM := 112.0       # over Houston's line
const STORES := Vector2(230.0, 300.0)   # bottom-left corner kept for the stores list

var anchor: Callable        # plot -> screen position of the top of what stands there
var selected := ""
var centres := {}           # plot -> marker centre
var _kinds := {}            # plot -> "new" | "build" | "upgrade" | ""
var _t := 0.0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## What each plot has to offer, from Buildings.
func refresh() -> void:
	_kinds.clear()
	for plot: String in Buildings.ids():
		_kinds[plot] = kind_of(plot)
	queue_redraw()


static func kind_of(plot: String) -> String:
	if not Buildings.fresh(plot).is_empty():
		return "new"
	if Buildings.available(plot).is_empty():
		return ""
	return "build" if Buildings.on_plot(plot) == "" else "upgrade"


func kind(plot: String) -> String:
	return _kinds.get(plot, "")


## The plot whose marker is under `point`; "" for none.
func at(point: Vector2) -> String:
	if not visible:
		return ""
	for plot: String in centres:
		if _box(plot).grow(GAP * 0.5).has_point(point):
			return plot
	return ""


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not anchor.is_valid():
		return
	_t += delta
	place()
	queue_redraw()


## Each marker over its plot, then neighbours pushed apart sideways.
func place() -> void:
	centres.clear()
	for plot: String in _kinds:
		centres[plot] = _inside((anchor.call(plot) as Vector2) - Vector2(0.0, RISE))
	var room := SIZE + GAP
	var plots := centres.keys()
	for n in PASSES:
		var moved := false
		for i in plots.size():
			for j in range(i + 1, plots.size()):
				var apart: Vector2 = centres[plots[j]] - centres[plots[i]]
				if absf(apart.x) >= room or absf(apart.y) >= room:
					continue
				var push := (room - absf(apart.x)) * 0.5 + 0.5
				var side := 1.0 if apart.x >= 0.0 else -1.0
				centres[plots[i]] = _inside(centres[plots[i]] - Vector2(push * side, 0.0))
				centres[plots[j]] = _inside(centres[plots[j]] + Vector2(push * side, 0.0))
				moved = true
		if not moved:
			return


func _inside(at: Vector2) -> Vector2:
	var edge := HudStyle.INSET + SIZE * 0.5
	at.x = clampf(at.x, edge, maxf(size.x - edge, edge))
	var floor_y := size.y - (STORES.y if at.x < STORES.x else BOTTOM)
	at.y = clampf(at.y, TOP + SIZE * 0.5, maxf(floor_y, TOP + SIZE * 0.5))
	return at


func _box(plot: String) -> Rect2:
	return Rect2(centres[plot] - Vector2.ONE * SIZE * 0.5, Vector2.ONE * SIZE)


func _draw() -> void:
	for plot: String in centres:
		var box := _box(plot)
		var what := kind(plot)
		var fresh := what == "new"
		var on := plot == selected
		var ink: Color = NEON if fresh else (HudStyle.TEXT if on or what != "" else Color(HudStyle.TEXT, 0.55))
		var foot: Vector2 = anchor.call(plot)
		draw_line(Vector2(box.get_center().x, box.end.y), foot, Color(ink, 0.5), 1.0, true)
		if fresh:  # a slow pulse of light round it
			var pulse := 0.55 + 0.45 * sin(_t * 3.2)
			for ring in 5:
				draw_rect(box.grow(2.0 + ring * 2.5), Color(NEON, (0.26 - ring * 0.045) * pulse), false, 2.5)
		draw_rect(box, HudStyle.TEXT if on else Color(0.03, 0.045, 0.06, 0.88))
		draw_rect(box, ink, false, 2.0 if fresh else 1.0)
		_glyph(box.get_center(), what, HudStyle.INK if on else ink)


func _glyph(c: Vector2, what: String, ink: Color) -> void:
	match what:
		"new":
			draw_rect(Rect2(c + Vector2(-2.0, -8.0), Vector2(4.0, 10.0)), ink)
			draw_rect(Rect2(c + Vector2(-2.0, 4.5), Vector2(4.0, 4.0)), ink)
		"build":
			draw_rect(Rect2(c + Vector2(-7.0, -1.0), Vector2(14.0, 2.0)), ink)
			draw_rect(Rect2(c + Vector2(-1.0, -7.0), Vector2(2.0, 14.0)), ink)
		"upgrade":
			draw_polyline(PackedVector2Array([c + Vector2(-6.0, 0.0), c + Vector2(0.0, -6.0), c + Vector2(6.0, 0.0)]), ink, 2.0, true)
			draw_line(c + Vector2(0.0, -5.0), c + Vector2(0.0, 7.0), ink, 2.0)
		_:
			draw_rect(Rect2(c - Vector2.ONE * 2.0, Vector2.ONE * 4.0), ink)
