extends Control
## One weapons bar, bottom centre (CB-001 style: no panels, thin lines). A slot
## per weapon: a thin line icon inside a ring that fills as it reloads or
## charges, its key above, the name and the shots left under it. A weapon that
## can't fire now is greyed. An Earth weapon in the air shows its countdown on
## the slot ("LANDS 4.2 s"), because that lag is the point. Fed by
## HUD.set_weapons(slots). Owner: D.
##
## A slot: {id, name, key, ready: 0..1 (1 = can fire), count: int (-1 = no
## limit), available: bool, lands_in: float (-1 = nothing in the air)}.

const SLOT_W := 112.0
const RING_R := 19.0
const HEIGHT := 92.0
const BOTTOM := 18.0   # screen bottom to the name line
const GREY := Color(0.84, 0.81, 0.78, 0.38)
const ICONS := {"earth_missiles": "missile", "orbital_interceptor": "rods", "laser_array": "beam",
	"tachyon_lance": "lance", "rover_cannon": "cannon"}

var slots: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_slots(new_slots: Array) -> void:
	slots = new_slots
	visible = not slots.is_empty()
	custom_minimum_size = Vector2(SLOT_W * slots.size(), HEIGHT)
	queue_redraw()


## Bottom-centre of `parent_size`, centred on `centre_x` if given.
func place(parent_size: Vector2, centre_x := -1.0) -> void:
	size = custom_minimum_size
	var cx := centre_x if centre_x >= 0.0 else parent_size.x * 0.5
	position = Vector2(roundf(cx - size.x * 0.5), parent_size.y - BOTTOM - HEIGHT)


## The name under the ring (the count sits at the ring's lower right).
static func caption(slot: Dictionary) -> String:
	return str(slot.get("name", "")).to_upper()


## Amber line over the ring while something is in the air, else "".
static func countdown(slot: Dictionary) -> String:
	var t := float(slot.get("lands_in", -1.0))
	return "" if t < 0.0 else "LANDS %.1f s" % t


func _draw() -> void:
	for i in slots.size():
		_draw_slot(slots[i], Vector2(SLOT_W * (i + 0.5), 0.0))


func _draw_slot(slot: Dictionary, top: Vector2) -> void:
	var on: bool = slot.get("available", true)
	var ready := clampf(float(slot.get("ready", 1.0)), 0.0, 1.0)
	var full := on and ready >= 1.0
	var ink := HudStyle.TEXT if on else GREY
	var centre := top + Vector2(0.0, 40.0)
	var flying := countdown(slot)
	if flying != "":
		_text(top + Vector2(0.0, 10.0), flying, 13, HudStyle.AMBER, "caps_bold")
	else:
		_text(top + Vector2(0.0, 12.0), str(slot.get("key", "")), 13, ink if full else GREY, "caps_bold")
	# The ring: a faint track, the filled part cyan when ready, white while it fills.
	draw_arc(centre, RING_R + 1.0, 0.0, TAU, 48, Color(HudStyle.SHADOW, 0.5), 4.0, true)
	draw_arc(centre, RING_R, 0.0, TAU, 48, HudStyle.SEGMENT_OFF if on else Color(GREY, 0.2), 1.5, true)
	if on and ready > 0.0:
		draw_arc(centre, RING_R, -PI * 0.5, -PI * 0.5 + TAU * ready, 48,
				HudStyle.CYAN if full else HudStyle.TEXT, 2.0, true)
	_icon(ICONS.get(slot.get("id", ""), ""), centre, HudStyle.CYAN if full else ink)
	var n := int(slot.get("count", -1))
	if n >= 0:
		HudStyle.draw_text(self, HudStyle.font("mono_bold"), centre + Vector2(RING_R + 5.0, RING_R - 2.0),
				"×%d" % n, 14, ink if n > 0 else HudStyle.RED)
	_text(top + Vector2(0.0, 80.0), caption(slot), 13, ink if on else GREY, "caps")


## Thin line glyphs, 24 px across.
func _icon(kind: String, c: Vector2, color: Color) -> void:
	var w := 1.6
	match kind:
		"missile":   # a dart falling to the road
			draw_line(c + Vector2(0, -9), c + Vector2(0, 7), color, w, true)
			draw_polyline(PackedVector2Array([c + Vector2(-4, 3), c + Vector2(0, 8), c + Vector2(4, 3)]), color, w, true)
			draw_line(c + Vector2(-4, -9), c + Vector2(4, -9), color, w, true)
		"rods":      # three rods from orbit
			for x: float in [-5.0, 0.0, 5.0]:
				draw_line(c + Vector2(x - 2.0, -8), c + Vector2(x + 2.0, 7), color, w, true)
		"beam":      # an emitter and its beam
			draw_arc(c + Vector2(0, -6), 3.5, 0.0, TAU, 16, color, w, true)
			draw_line(c + Vector2(0, -2), c + Vector2(0, 9), color, w * 1.6, true)
		"lance":     # an arrow straight ahead
			draw_line(c + Vector2(0, 9), c + Vector2(0, -8), color, w, true)
			draw_polyline(PackedVector2Array([c + Vector2(-5, -3), c + Vector2(0, -9), c + Vector2(5, -3)]), color, w, true)
		"cannon":
			draw_rect(Rect2(c + Vector2(-6, 0), Vector2(12, 6)), color, false, w)
			draw_line(c + Vector2(0, 0), c + Vector2(0, -9), color, w * 1.4, true)


func _text(at: Vector2, content: String, font_size: int, color: Color, kind: String) -> void:
	var w := SLOT_W - 6.0
	HudStyle.draw_text(self, HudStyle.font(kind, font_size), at + Vector2(-w * 0.5, 0.0), content,
			font_size, color, HORIZONTAL_ALIGNMENT_CENTER, w)
