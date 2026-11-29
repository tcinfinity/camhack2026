extends Control
## Earth's timing board. In the bombardment: which lane the front node will be
## over, second by second, where the missiles in flight land, and where one
## called now would. In the static phase: the copies' cycle and the laser's
## lead. Owner: final boss.

const Fight := preload("res://bosses/silence/SilenceFight.gd")
const SPAN_S := 14.0
const SIZE := Vector2(380.0, 104.0)
const LEFT := 34.0
const ROW := 20.0
const TOP := 26.0

var fight: Fight


func _init(the_fight: Fight) -> void:
	fight = the_fight
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	visible = fight.outcome.is_empty() and fight.phase in [Fight.BOMBARDMENT, Fight.STATIC]
	queue_redraw()


func _x(t: float) -> float:
	return LEFT + (SIZE.x - LEFT - 8.0) * clampf((t - Link.now) / SPAN_S, 0.0, 1.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.02, 0.03, 0.06, 0.82))
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(HudStyle.CYAN, 0.35), false, 1.0)
	var font := HudStyle.font("caps_bold", 12)
	var nodes := fight.phase == Fight.BOMBARDMENT
	var title := "FRONT NODE · NEXT %d s" % SPAN_S if nodes else "LASER LEAD vs THE COPIES' SHUFFLE"
	draw_string(font, Vector2(10.0, 17.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HudStyle.TEXT)
	for lane in Tuning.RUN_LANES:
		var y := TOP + lane * ROW
		draw_string(font, Vector2(10.0, y + 14.0), "L%d" % (lane + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HudStyle.TEXT_DIM)
		draw_rect(Rect2(LEFT, y + 1.0, SIZE.x - LEFT - 8.0, ROW - 2.0), Color(1, 1, 1, 0.05))
	var lead := fight.missile_lead() if nodes else float(fight.arsenal.info(Fight.LASER)["lead_s"])
	if nodes:
		_draw_beats()
		for m in fight.flying:
			var at := Vector2(_x(m["lands_at"]), TOP + m["lane"] * ROW + ROW * 0.5)
			draw_circle(at, 5.0, HudStyle.CYAN)
	else:
		var cycle := fight.static_cycle_s()
		var t := fight.phase_started + (fight.static_cycle(Link.now) + 1) * cycle
		while t < Link.now + SPAN_S:
			draw_line(Vector2(_x(t), TOP), Vector2(_x(t), TOP + ROW * 3.0), HudStyle.AMBER, 2.0)
			t += cycle
		var marked := fight.marked_lane(Link.now - Tuning.FEED_DELAY)
		if marked >= 0:
			var until := minf(t - cycle, Link.now + SPAN_S)
			draw_rect(Rect2(LEFT, TOP + marked * ROW + 1.0, _x(until) - LEFT, ROW - 2.0),
					Color(HudStyle.CYAN, 0.35))
	var x := _x(Link.now + lead)
	draw_dashed_line(Vector2(x, TOP - 2.0), Vector2(x, TOP + ROW * 3.0 + 2.0), HudStyle.CYAN, 2.0, 5.0)
	draw_string(font, Vector2(x - 60.0, SIZE.y - 5.0), "LANDS +%.1f s" % lead,
			HORIZONTAL_ALIGNMENT_CENTER, 120.0, 11, HudStyle.CYAN)


func _draw_beats() -> void:
	var beat := Tuning.SILENCE_NODE_BEAT_S
	var t := floorf(Link.now / beat) * beat
	while t < Link.now + SPAN_S:
		var from := t + Tuning.SILENCE_NODE_SLIDE_S
		if t + beat > Link.now:
			var y := TOP + fight.node_lane(from) * ROW
			draw_rect(Rect2(_x(from), y + 2.0, _x(t + beat) - _x(from), ROW - 4.0),
					Color("b45cff", 0.85))
		t += beat
