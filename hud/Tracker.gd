extends Control
## Tracked identifiers (design 06): thin corner brackets around 3D objects in
## the feed, a dashed leader to a label stack (small spaced label, then the
## value), edge chevrons for off-screen hazards, and the falling-rock special
## case. See CONTRACTS §HUD track(). Owner: A (restyle: D).
##
## A label "SUPPLY CRATE · ORE ×3" shows SUPPLY CRATE as the label and
## "Ore ×3" as the value.
##
## Each frame every tracked node is projected through the FeedView (320x180 ->
## HUD space). Brackets ease in when an object comes on screen and fade once it
## is behind the camera, so they follow objects as they pass.
##
## falling_rock: `node` is the rock in the sky; opts.shadow is the ground
## shadow. The red ellipse is 1 m across at shadow scale 1, so scaling the
## shadow node to grow it also grows the ellipse.

const FADE_IN_S := 0.25
const FADE_OUT_S := 0.3
const ARM_MAX := 14.0
const MIN_BOX := 18.0
## While either side of the projected box is under this (px), only small
## brackets are drawn, with no leader line or chip, so objects near the
## vanishing point do not pile up labels. falling_rock always keeps its chip.
const CHIP_MIN_BOX := 28.0
const LEADER := Vector2(30.0, -24.0)
const VALUE_FONT := 15
const IMPACT_FONT := 26   # the falling-rock countdown
const ARROW_MARGIN := 34.0
const DASH := 6.0

var feed: Node = null
var _tracks := {}  # handle -> {node, kind, label, opts, alpha, grow}
var _next := 1
var _chip_rects: Array[Rect2] = []  # labels placed this frame, for decluttering
var _targets: Array[Rect2] = []     # bracket boxes drawn this frame: labels keep off them
var _pending: Array[Dictionary] = []  # labels waiting for the placement pass
## The displayed craft (HUD's telemetry anchor): labels keep off it and its tag.
var avoid: Node3D = null
var _avoid_id := 0
var _avoid_aabb := AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
var _avoid_age := 0.0
## How often the craft's bounds are re-measured (meshes show and hide, as the
## rocket's plume does at liftoff).
const BOUNDS_REFRESH_S := 0.5


func _init() -> void:
	# Sized to the feed rect each frame (see _fit_to_feed) and clipped to it, so
	# nothing draws over letterbox bars. Drawing stays in HUD coordinates via
	# draw_set_transform(-position).
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add(node: Node3D, kind: String, label: String, opts: Dictionary) -> int:
	var h := _next
	_next += 1
	_tracks[h] = {"node": node, "kind": kind, "label": label, "opts": opts.duplicate(),
			"alpha": 0.0, "grow": 1.0}
	return h


func update(handle: int, label: String, opts: Dictionary) -> void:
	if _tracks.has(handle):
		_tracks[handle]["label"] = label
		_tracks[handle]["opts"].merge(opts, true)


func remove(handle: int) -> void:
	_tracks.erase(handle)


func clear() -> void:
	_tracks.clear()


func has(handle: int) -> bool:
	return _tracks.has(handle)


func count() -> int:
	return _tracks.size()


func _process(delta: float) -> void:
	_fit_to_feed()
	advance(delta)
	queue_redraw()


## The feed's 16:9 rect in HUD space (FeedView fills the HUD from its origin);
## the whole parent when there is no feed.
func _fit_to_feed() -> void:
	var r := Rect2(Vector2.ZERO, get_parent_control().size if get_parent_control() != null else size)
	if feed != null and is_instance_valid(feed) and feed.has_method("_feed_rect"):
		r = feed._feed_rect()
	position = r.position
	size = r.size


func _frame() -> Rect2:
	return Rect2(position, size)


## Drops freed nodes and eases each track's alpha towards visible / hidden.
func advance(delta: float) -> void:
	for h: int in _tracks.keys():
		var t: Dictionary = _tracks[h]
		var node: Variant = t["node"]
		if not is_instance_valid(node) or not (node as Node3D).is_inside_tree():
			_tracks.erase(h)
			continue
		var target := 1.0 if _on_screen(t) else 0.0
		if target > t["alpha"]:
			if t["alpha"] <= 0.0:
				t["grow"] = 1.5  # brackets close in as the object appears
			t["alpha"] = minf(t["alpha"] + delta / FADE_IN_S, 1.0)
		else:
			t["alpha"] = maxf(t["alpha"] - delta / FADE_OUT_S, 0.0)
		t["grow"] = lerpf(t["grow"], 1.0, minf(delta * 10.0, 1.0))


func _draw() -> void:
	draw_set_transform(-position)  # draw in HUD coordinates, clipped to the feed
	_chip_rects.clear()
	_targets.clear()
	_pending.clear()
	if feed == null or not is_instance_valid(feed) or feed.camera() == null:
		return
	# Brackets first, so every label can be placed clear of every target.
	for h: int in _tracks:
		var t: Dictionary = _tracks[h]
		var node: Node3D = t["node"]
		var color := HudStyle.kind_color(t["kind"])
		if t["kind"] == "falling_rock":
			_draw_falling_rock(t, node, color)
			continue
		if t["alpha"] > 0.01:
			var extent: Vector3 = t["opts"].get("size", Vector3.ONE)
			var raw := _box(node, extent, 0.0)
			var box := _box(node, extent)
			_brackets(box.grow(box.size.x * (t["grow"] - 1.0) * 0.5), Color(color, t["alpha"]))
			_targets.append(box)
			if minf(raw.size.x, raw.size.y) >= CHIP_MIN_BOX:
				_chip(box, t["label"], color, t["alpha"])
		if t["opts"].get("edge_arrow", false) and t["alpha"] <= 0.01 and _off_frame_ahead(node):
			_edge_arrow(node.global_position, color)
	_place_labels()


func _draw_falling_rock(t: Dictionary, rock: Node3D, color: Color) -> void:
	var shadow: Node3D = t["opts"].get("shadow")
	if shadow == null or not is_instance_valid(shadow) or not shadow.is_inside_tree():
		return
	var cam: Camera3D = feed.camera()
	# The shadow is what matters, so the tracker is fully visible while it is
	# in front of the camera, even if the rock itself is above the frame.
	var a := 1.0
	var rock_seen: bool = not feed.is_behind(rock.global_position)
	if feed.is_behind(shadow.global_position):
		return
	if _off_frame_ahead(shadow):
		_edge_arrow(shadow.global_position, color)
		return
	var c: Vector2 = feed.project(shadow.global_position)
	var r := 0.5 * shadow.global_basis.get_scale().x
	var rx: float = absf(feed.project(shadow.global_position + cam.global_basis.x * r).x - c.x)
	var ry: float = absf(feed.project(shadow.global_position + Vector3(0.0, 0.0, r)).y - c.y)
	rx = maxf(rx, 6.0)
	ry = maxf(ry, 3.0)
	if rock_seen:
		_dashed(feed.project(rock.global_position), c - Vector2(0.0, ry), Color(color, 0.8 * a))
		var rock_box := _box(rock, t["opts"].get("size", Vector3.ONE))
		_brackets(rock_box, Color(color, a))
	_ellipse(c, Vector2(rx, ry), Color(color, a))
	var box := Rect2(c - Vector2(rx, ry) - Vector2(6.0, 6.0), Vector2(rx, ry) * 2.0 + Vector2(12.0, 12.0))
	_brackets(box, Color(color, a))
	_targets.append(box)
	var lane: int = t["opts"].get("lane", 0)
	var left := maxf(float(t["opts"].get("impact_at", Link.now)) - Link.now, 0.0)
	var title := "IMPACT · LANE %d" % lane if lane > 0 else "IMPACT"
	if t["label"] != "" and t["label"] != title:
		title = t["label"]
	_chip(box, title, color, a, "%.1fs" % left, IMPACT_FONT)


## Screen rect of a world-space box centred on the node (corners behind the
## camera are skipped).
func _box(node: Node3D, extent: Vector3, min_box := MIN_BOX) -> Rect2:
	var cam: Camera3D = feed.camera()
	var basis := node.global_basis.orthonormalized()
	var pts := PackedVector2Array()
	for x: float in [-0.5, 0.5]:
		for y: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				var p := node.global_position + basis * (Vector3(x, y, z) * extent)
				if not cam.is_position_behind(p):
					pts.append(feed.project(p))
	if pts.is_empty():
		return Rect2(feed.project(node.global_position), Vector2.ZERO)
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	if r.size.x < min_box or r.size.y < min_box:
		var gx := maxf((min_box - r.size.x) * 0.5, 0.0)
		var gy := maxf((min_box - r.size.y) * 0.5, 0.0)
		r = r.grow_individual(gx, gy, gx, gy)
	return r


## True while the object is in front of the camera and any part of its box is
## in frame, so brackets follow it out past the frame edge as it passes.
func _on_screen(t: Dictionary) -> bool:
	if feed == null or not is_instance_valid(feed) or feed.camera() == null:
		return false
	var node: Node3D = t["node"]
	if t["kind"] == "falling_rock":
		node = t["opts"].get("shadow", node)
		if not is_instance_valid(node):
			return false
	if feed.is_behind(node.global_position):
		return false
	return _frame().intersects(_box(node, t["opts"].get("size", Vector3.ONE)))


## In front of the camera but outside the frame: worth an edge arrow. Objects
## already behind the camera have been passed, so they get none.
func _off_frame_ahead(node: Node3D) -> bool:
	if feed.is_behind(node.global_position):
		return false
	var p: Vector2 = feed.project(node.global_position)
	return not _frame().has_point(p)


func _brackets(r: Rect2, color: Color) -> void:
	var arm := minf(ARM_MAX, minf(r.size.x, r.size.y) * 0.35)
	for corner: Vector2 in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var dx := arm if corner.x == r.position.x else -arm
		var dy := arm if corner.y == r.position.y else -arm
		var pts := PackedVector2Array([corner + Vector2(dx, 0.0), corner, corner + Vector2(0.0, dy)])
		draw_polyline(_offset(pts, Vector2(0.0, 1.0)), Color(HudStyle.SHADOW, 0.4 * color.a), 3.0)
		draw_polyline(pts, color, 1.5)


## Dashed leader from the box's top-right corner to a label stack: the label in
## spaced caps, the value under it. Splits "LABEL · VALUE" when no value is given.
## Queues a label stack for `box`: the label in spaced caps, the value under it.
## Splits "LABEL · VALUE" when no value is given. Drawn by _place_labels().
func _chip(box: Rect2, text: String, color: Color, alpha: float, sub := "", sub_size := VALUE_FONT) -> void:
	if text == "" or alpha <= 0.01:
		return
	if sub == "":
		var parts := text.split(" · ", false, 1)
		if parts.size() > 1:
			text = parts[0]
			sub = HudStyle.sentence(parts[1])
	_pending.append({"box": box, "text": text.to_upper(), "color": color, "alpha": alpha,
			"sub": sub, "sub_size": sub_size})


## Places each queued label where it covers no target, no other label and not
## the displayed craft, then draws it with its dashed leader.
func _place_labels() -> void:
	var occupied: Array[Rect2] = []
	for r in _targets:
		occupied.append(r.grow(4.0))
	var craft := _craft_rect()
	if craft.has_area():
		occupied.append(craft.grow_individual(6.0, 6.0, 6.0, 40.0))  # and its telemetry tag
	var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
	for item in layout_labels(_pending, occupied, _frame()):
		var color: Color = item["color"]
		var alpha: float = item["alpha"]
		var rect: Rect2 = item["rect"]
		var w := rect.size.x
		_chip_rects.append(rect)
		_dashed(item["start"], item["end"], Color(color, 0.75 * alpha), 1.0, 3.0)
		var align := HORIZONTAL_ALIGNMENT_RIGHT if item["left"] else HORIZONTAL_ALIGNMENT_LEFT
		HudStyle.draw_text(self, caps, Vector2(rect.position.x, rect.position.y + 12.0), item["text"], HudStyle.LABEL,
				Color(color, alpha), align, w, HudStyle.TRACK_SHADOW)
		if item["sub"] != "":
			var sub_size: int = item["sub_size"]
			HudStyle.draw_text(self, _value_font(sub_size), Vector2(rect.position.x, rect.position.y + 14.0 + sub_size),
					item["sub"], sub_size, Color(HudStyle.TEXT, alpha), align, w, HudStyle.TRACK_SHADOW)


## Where each label goes (no drawing, so tests can check it). For each label in
## `labels` ({box, text, sub, sub_size, ...}) tries right of its box, left,
## below right, below left, taking the first spot inside `frame` (less the inset
## on the right, so labels flip left before the edge) that misses `occupied` and
## the labels placed before it; with none free, the side that fits is moved up
## past what it hits. Returns the labels with rect, start, end and left added.
static func layout_labels(labels: Array[Dictionary], occupied: Array[Rect2], frame: Rect2) -> Array[Dictionary]:
	var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
	var inside := frame.grow_individual(-12.0, -8.0, -HudStyle.INSET, -8.0)
	var taken := occupied.duplicate()
	var out: Array[Dictionary] = []
	for p in labels:
		var box: Rect2 = p["box"]
		var sub: String = p["sub"]
		var sub_size: int = p["sub_size"]
		var w := maxf(caps.get_string_size(p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, HudStyle.LABEL).x,
				_value_font(sub_size).get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size).x if sub != "" else 0.0)
		var h := 16.0 + (sub_size + 4.0 if sub != "" else 0.0)
		# [leader start, leader end, label on the left?] for each candidate spot.
		var spots := [
			[Vector2(box.end.x, box.position.y), Vector2(box.end.x, box.position.y) + LEADER, false],
			[box.position, box.position + Vector2(-LEADER.x, LEADER.y), true],
			[box.end, box.end + Vector2(LEADER.x, -LEADER.y), false],
			[Vector2(box.position.x, box.end.y), Vector2(box.position.x, box.end.y) + Vector2(-LEADER.x, -LEADER.y), true],
		]
		var pick := -1
		var rect := Rect2()
		for i in spots.size():
			var r := _label_rect(spots[i][1], w, h, spots[i][2])
			if inside.encloses(r) and not _hits(r, taken):
				pick = i
				rect = r
				break
		var end: Vector2
		if pick >= 0:
			end = spots[pick][1]
		else:  # nowhere free: the side that fits the frame, moved up past what it hits
			pick = 0 if inside.encloses(_label_rect(spots[0][1], w, h, false)) else 1
			end = spots[pick][1]
			rect = _label_rect(end, w, h, spots[pick][2])
			for i in 8:
				if not _hits(rect, taken):
					break
				rect.position.y -= rect.size.y + 8.0
			end.y = rect.position.y + 12.0
		taken.append(rect.grow(4.0))
		var item := p.duplicate()
		item["rect"] = rect
		item["start"] = spots[pick][0]
		item["end"] = end
		item["left"] = spots[pick][2]
		out.append(item)
	return out


static func _value_font(sub_size: int) -> Font:
	return HudStyle.font("mono" if sub_size > VALUE_FONT else "label")


## The label rect for a leader ending at `at`: beside it, caps line level with it.
static func _label_rect(at: Vector2, w: float, h: float, left: bool) -> Rect2:
	return Rect2(Vector2(at.x - 6.0 - w if left else at.x + 6.0, at.y - 12.0), Vector2(w, h))


static func _hits(r: Rect2, occupied: Array[Rect2]) -> bool:
	for o in occupied:
		if o.intersects(r):
			return true
	return false


## Screen rect of the displayed craft (its meshes' bounds), or an empty rect.
func _craft_rect() -> Rect2:
	if avoid == null or not is_instance_valid(avoid) or not avoid.is_inside_tree() or feed.is_behind(avoid.global_position):
		return Rect2()
	_avoid_age += get_process_delta_time()
	if avoid.get_instance_id() != _avoid_id or _avoid_age > BOUNDS_REFRESH_S:
		_avoid_id = avoid.get_instance_id()
		_avoid_age = 0.0
		_avoid_aabb = local_bounds(avoid)
	var cam: Camera3D = feed.camera()
	var pts := PackedVector2Array()
	for i in 8:
		var p := avoid.global_transform * _avoid_aabb.get_endpoint(i)
		if not cam.is_position_behind(p):
			pts.append(feed.project(p))
	if pts.is_empty():
		return Rect2()
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


## Bounds of a node's visible meshes in its own space, capped at 8 m a side so
## a large attached effect cannot blank out the whole screen; a 1 m cube when it
## has none.
static func local_bounds(node: Node3D) -> AABB:
	var out := AABB()
	var found := false
	var to_local := node.global_transform.affine_inverse()
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for m: MeshInstance3D in meshes:
		if not m.is_visible_in_tree():
			continue  # e.g. the exhaust plume while the rocket sits on the pad
		var b := (to_local * m.global_transform) * m.get_aabb()
		out = b if not found else out.merge(b)
		found = true
	if not found:
		return AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	var size := out.size.min(Vector3(8.0, 8.0, 8.0))
	return AABB(out.get_center() - size * 0.5, size)


## A thin chevron on the frame edge pointing at an off-screen object.
func _edge_arrow(world: Vector3, color: Color) -> void:
	var centre := _frame().get_center()
	var dir: Vector2 = feed.project(world) - centre
	if dir.length() < 1.0:
		dir = Vector2.DOWN
	dir = dir.normalized()
	var half := size * 0.5 - Vector2(ARROW_MARGIN, ARROW_MARGIN)
	var k := minf(absf(half.x / dir.x) if dir.x != 0.0 else INF, absf(half.y / dir.y) if dir.y != 0.0 else INF)
	var tip := centre + dir * k
	var side := Vector2(-dir.y, dir.x)
	var pulse := 0.6 + 0.4 * sin(Link.now * 8.0)
	for i in 2:  # two nested chevrons
		var t := tip - dir * (i * 7.0)
		var pts := PackedVector2Array([t - dir * 12.0 + side * 10.0, t, t - dir * 12.0 - side * 10.0])
		draw_polyline(_offset(pts, Vector2(0.0, 1.0)), Color(HudStyle.SHADOW, 0.4 * pulse), 4.0)
		draw_polyline(pts, Color(color, pulse * (1.0 - i * 0.4)), 2.0)


func _offset(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p + by)
	return out


func _dashed(a: Vector2, b: Vector2, color: Color, width := 1.5, dash := DASH) -> void:
	var len := a.distance_to(b)
	if len < 1.0:
		return
	var d := (b - a) / len
	var s := 0.0
	while s < len:
		draw_line(a + d * s, a + d * minf(s + dash, len), color, width)
		s += dash * 2.0


func _ellipse(c: Vector2, r: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var ang := TAU * i / 40.0
		pts.append(c + Vector2(cos(ang) * r.x, sin(ang) * r.y))
	draw_polyline(pts, color, 1.5, true)
