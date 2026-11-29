extends Control
## Earth's timing board, panel-free (CB-001). In the bombardment: which lane the front node will be
## over, second by second, where the missiles in flight land, and where one
## called now would. In the static phase: the copies' cycle and the laser's
## lead. Owner: final boss.

const Fight := preload("res://bosses/silence/SilenceFight.gd")
const SPAN_S := 14.0
const SIZE := Vector2(380.0, 104.0)
const LEFT := 30.0
const ROW := 20.0
const TOP := 26.0
const PLACE_Y := 200.0   # feed top to the board

var fight: Fight


func _init(the_fight: Fight) -> void:
	fight = the_fight
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	# Under the link block in the feed's 16:9 frame (letterboxed on 16:10).
	var screen := get_viewport_rect().size
	var frame := Vector2(minf(screen.x, screen.y * 16.0 / 9.0), minf(screen.y, screen.x * 9.0 / 16.0))
	position = (screen - frame) * 0.5 + Vector2(HudStyle.INSET, PLACE_Y)
	visible = fight.outcome.is_empty() and fight.phase in [Fight.BOMBARDMENT, Fight.STATIC]
	queue_redraw()


func _x(t: float) -> float:
	return LEFT + (SIZE.x - LEFT - 8.0) * clampf((t - Link.now) / SPAN_S, 0.0, 1.0)


func _draw() -> void:
	# CB-001: no panel. Floating caps, a thin line per lane, the beats on it.
	var nodes := fight.phase == Fight.BOMBARDMENT
	var title := "FRONT NODE · NEXT %d s" % SPAN_S if nodes else "COPIES SHUFFLE · NEXT %d s" % SPAN_S
	_text(Vector2(0.0, 14.0), title, 13, HudStyle.TEXT_DIM, "caps_bold")
	for lane in Tuning.RUN_LANES:
		var y := _lane_y(lane)
		_text(Vector2(0.0, y + 4.0), "L%d" % (lane + 1), 12, HudStyle.TEXT_DIM, "caps")
		HudStyle.draw_rule(self, Vector2(LEFT, y), Vector2(SIZE.x - 8.0, y), HudStyle.SEGMENT_OFF, 1.0)
	var lead := fight.missile_lead() if nodes else float(fight.arsenal.info(Fight.LASER)["lead_s"])
	if nodes:
		_draw_beats()
		for m in fight.flying:
			draw_circle(Vector2(_x(m["lands_at"]), _lane_y(m["lane"])), 3.5, HudStyle.CYAN)
	else:
		var cycle := fight.static_cycle_s()
		var t := fight.phase_started + (fight.static_cycle(Link.now) + 1) * cycle
		while t < Link.now + SPAN_S:
			draw_line(Vector2(_x(t), _lane_y(0) - 6.0), Vector2(_x(t), _lane_y(2) + 6.0), HudStyle.AMBER, 1.0, true)
			t += cycle
		var marked := fight.marked_lane(Link.now - Tuning.FEED_DELAY)
		if marked >= 0:
			var until := minf(t - cycle, Link.now + SPAN_S)
			draw_line(Vector2(LEFT, _lane_y(marked)), Vector2(_x(until), _lane_y(marked)), HudStyle.CYAN, 3.0, true)
	var x := _x(Link.now + lead)
	draw_dashed_line(Vector2(x, _lane_y(0) - 8.0), Vector2(x, _lane_y(2) + 8.0), HudStyle.CYAN, 1.0, 4.0, true, true)
	_text(Vector2(x - 60.0, SIZE.y - 2.0), "LANDS +%.1f s" % lead, 12, HudStyle.CYAN, "caps_bold", 120.0)


func _lane_y(lane: int) -> float:
	return TOP + lane * ROW + ROW * 0.5


func _text(at: Vector2, content: String, font_size: int, color: Color, kind: String, width := -1.0) -> void:
	HudStyle.draw_text(self, HudStyle.font(kind, font_size), at, content, font_size, color,
			HORIZONTAL_ALIGNMENT_CENTER if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT, width)


func _draw_beats() -> void:
	var beat := Tuning.SILENCE_NODE_BEAT_S
	var t := floorf(Link.now / beat) * beat
	while t < Link.now + SPAN_S:
		var from := t + Tuning.SILENCE_NODE_SLIDE_S
		if t + beat > Link.now:
			var y := _lane_y(fight.node_lane(from))
			draw_line(Vector2(_x(from), y), Vector2(_x(t + beat), y), Color("b45cff"), 4.0, true)
		t += beat
