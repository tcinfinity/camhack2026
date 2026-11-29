extends Mission
## The chase finale (CB-004 §2): the unarmed rover, the Echo on its tracks, and
## a fast interceptor launched from Earth. Mark a lane, keep the Echo on your
## tracks through it, and steer out just before it lands. Two real hits.
##
## Run:     tools/godot.sh --path . res://missions/chase/Chase.tscn [-- --autoplay]
## Keys:    A/D lane · SPACE jump (late by the delay) · 1/2/3 mark that lane
## Options: --feed-delay=<s> (default Tuning.FEED_DELAY), --camera-tier=N
## Capture: ... -- --autoplay --capture=out/chase.png --capture-after=14.0
##
## finished: {kind: "chase", reason: "destroyed"|"escaped"|"caught",
##   missiles_used, hits (rover), time}

const Rules := preload("res://missions/chase/ChaseRules.gd")
const View := preload("res://missions/chase/ChaseView.gd")
const Interceptor := preload("res://combat/Interceptor.gd")
const ChaseStrikeView := preload("res://missions/chase/ChaseStrikeView.gd")
const HINTS := "A/D lane · SPACE jump · 1 2 3 call a missile\nIt follows your tracks: steer out late"
const INPUT_COMMANDS := {"move_left": "lane_left", "move_right": "lane_right", "primary": "jump"}
const CUE_LEAVE_S := 0.6       # aim for the lane change to act this long before the blast
const CUE_EARLY_S := 1.0       # "steer out" shows this long before the key is due
const READY_LINE_S := 4.0
const STANDALONE_RESTART_S := 6.0
const AUTOPLAY_STRIKES: Array[float] = [11.0, 22.0]   # seconds: when it marks
const AUTOPLAY_DODGE_M := 9.0

var rules: Rules
var interceptor: Interceptor
var autoplay := false
var seen_outcome := ""         # the outcome Earth has seen

var _view: View
var _strike_view: StrikeView
var _lane := 1                 # the lane the commands sent so far lead to
var _strike := {}              # the marker on screen
var _results := {}             # strike id -> what it did, until the feed shows it
var _events: Array[Dictionary] = []   # {at, type}: Mars events not on the feed yet
var _start_state := {}
var _said_ready := false
var _said_clear := 0           # strike id the "get clear" line was said for
var _over_for := 0.0
var _jumped_at := -INF
var _old_feed_delay := 0.0


func _ready() -> void:
	autoplay = autoplay or GameState.has_arg("--autoplay")
	_old_feed_delay = Tuning.FEED_DELAY
	Tuning.FEED_DELAY = maxf(float(GameState.arg_value("--feed-delay", str(Tuning.FEED_DELAY))), 0.0)
	var hazards := track_hazards()
	rules = Rules.new(hazards)
	_start_state = rules.state()
	Link.reset(Tuning.CHASE_DELAY)
	Link.set_craft(self)
	Link.command_arrived.connect(rules.apply)
	GameState.camera_tier = int(GameState.arg_value("--camera-tier", "3"))
	HUD.clear()
	HUD.set_mode("run")
	HUD.set_hints(HINTS)
	var feed := FeedView.new()
	add_child(feed)
	_view = View.new()
	_view.feed = feed
	feed.world.add_child(_view)
	_view.build(hazards)
	_view.update(_start_state, 0.0)
	HUD.set_telemetry_anchor(_view.rover)
	_add_interceptor(feed)
	HUD.banner("THE ECHO IS FOLLOWING YOU", "danger", 4.0)
	HUD.notify("NO WEAPONS ABOARD", "hazard", 5.0, "Earth is readying an interceptor")
	Link.radio("chase_start")
	Audio.music("run")


func _exit_tree() -> void:
	Tuning.FEED_DELAY = _old_feed_delay
	if rules != null and Link.command_arrived.is_connected(rules.apply):
		Link.command_arrived.disconnect(rules.apply)
	HUD.clear()


## The dusk track's hazards (levels/chase/), one entry per lane.
static func track_hazards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h: Dictionary in ChaseArena.level(Tuning.CHASE_TRACK_LOOPS).hazards:
		for lane: float in h["lanes"]:
			out.append({"type": "rock" if h["type"] == "rock" else "crack", "lane": int(lane),
				"at": float(h["at"])})
	return out


func get_true_state() -> Dictionary:
	return rules.state()


func send(type: String) -> void:
	if seen_outcome != "":
		return
	if type == "lane_left" or type == "lane_right":
		var to := _lane + (-1 if type == "lane_left" else 1)
		if to < 0 or to >= Tuning.RUN_LANES:
			return
		_lane = to
	Link.send({"type": type})


func result() -> Dictionary:
	return {"kind": "chase", "reason": rules.outcome, "hits": rules.rover_hits, "time": rules.time,
		"missiles_used": Tuning.CHASE_MISSILES - interceptor.missiles}


func _add_interceptor(feed: FeedView) -> void:
	interceptor = Interceptor.new()
	interceptor.missiles = Tuning.CHASE_MISSILES
	interceptor.half_m = Tuning.CHASE_BLAST_HALF_M
	interceptor.lead_s = Tuning.CHASE_MISSILE_LEAD
	interceptor.targets = rules.targets
	interceptor.aim = func(_mark_lane: int) -> float:
		return Rules.aim(_shown(), Tuning.CHASE_MISSILE_LEAD + Tuning.FEED_DELAY)
	interceptor.fired.connect(_on_fired)
	interceptor.landed.connect(func(s: Dictionary, ids: Array) -> void:
		_results[s["id"]] = rules.resolve(ids, interceptor.missiles))
	interceptor.shown.connect(_on_shown)
	add_child(interceptor)
	_strike_view = ChaseStrikeView.new(interceptor, _view.on_road)
	feed.world.add_child(_strike_view)


func _physics_process(delta: float) -> void:
	for event in rules.step(delta):
		_events.append({"at": Link.now + Tuning.FEED_DELAY, "type": event["type"]})
	if autoplay:
		_play()


func _process(delta: float) -> void:
	_view.update(_shown(), delta)
	while not _events.is_empty() and _events[0]["at"] <= Link.now:
		_show(_events.pop_front()["type"])
	if not _said_ready and Link.now >= READY_LINE_S and seen_outcome == "":
		_said_ready = true
		Link.radio("chase_unarmed")
		Link.radio("chase_interceptor_ready")
	var cue := _cue()
	_strike_view.urgent = cue == "steer"
	if not _strike.is_empty():
		_view.incoming(_strike["id"], _strike["shown_at"] - Link.now)
		if cue == "steer" and _said_clear != _strike["id"]:
			_said_clear = _strike["id"]
			Link.radio("chase_clear_lane")
	_update_hud(cue)
	if seen_outcome != "":
		_wrap_up(delta)


func _wrap_up(delta: float) -> void:
	_over_for += delta
	if _over_for >= Tuning.CHASE_END_HOLD_S and not _finished:
		GameState.hull = rules.rover.hull
		finish(result())
	if _over_for >= STANDALONE_RESTART_S and get_tree().current_scene == self:
		get_tree().reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	for action: String in INPUT_COMMANDS:
		if event.is_action_pressed(action):
			send(INPUT_COMMANDS[action])
			return


func _shown() -> Dictionary:
	var shown := Link.displayed_state()
	return _start_state if shown.is_empty() else shown


## "" | "stay" (keep to the marked lane) | "steer" (leave it now) | "clear".
func _cue() -> String:
	if _strike.is_empty() or seen_outcome != "":
		return ""
	var left: float = _strike["shown_at"] - Link.now
	# A key pressed now acts after d, and the countdown runs f behind Mars.
	var due := Link.delay + Tuning.FEED_DELAY + CUE_LEAVE_S
	if left > due + CUE_EARLY_S:
		return "stay"
	return "steer" if _lane == _strike["lane"] else "clear"


func _on_fired(s: Dictionary) -> void:
	rules.missile_fired()
	_strike = s
	Link.radio("chase_last_missile" if interceptor.missiles == 0 else "chase_missile_away")


## The feed shows the blast.
func _on_shown(s: Dictionary, _ids: Array) -> void:
	var did: Dictionary = _results[s["id"]]
	_strike = {}
	_view.strike_landed(s["lane"], s["at"], did["pursuer_hit"], did["destroyed"])
	if did["rover_hit"]:
		HUD.notify("ROVER CAUGHT IN THE BLAST", "hazard", 3.0)
	if did["destroyed"]:
		_end("destroyed")
	elif did["pursuer_hit"]:
		HUD.notify("HIT · IT IS STILL COMING", "pickup", 4.0, "It is projecting copies: only the real one counts")
		Link.radio("chase_hit")
		Link.radio("chase_copies")
	else:
		HUD.notify("THAT ONE WAS A COPY" if did["fake_hit"] else "MISSED", "hazard", 3.0,
			"Missiles left: %d" % interceptor.missiles)
		Link.radio("chase_fake_hit" if did["fake_hit"] else "chase_miss")


func _show(type: String) -> void:
	match type:
		"rock", "crack":
			HUD.notify("HIT · IT IS CLOSING", "hazard", 2.5)
			Audio.sfx("impact")
			_view.jolt()
		"ram":
			HUD.notify("THE ECHO RAMMED THE ROVER", "hazard", 3.0)
			Link.radio("chase_close")
			Audio.sfx("alarm")
			_view.jolt()
		"over":
			_end(rules.outcome)


func _end(how: String) -> void:
	if seen_outcome != "":
		return
	seen_outcome = how
	var title: String = {"destroyed": "THE ECHO IS DOWN", "escaped": "YOU PULLED CLEAR",
		"caught": "IT CAUGHT THE ROVER"}[how]
	HUD.banner(title, "critical" if how == "caught" else "warning")
	Link.radio("chase_" + how)


func _update_hud(cue: String) -> void:
	var shown := _shown()
	var detail := "Press 1, 2 or 3 to call a missile"
	if seen_outcome != "":
		detail = "The chase is over"
	elif cue == "stay":
		detail = "Stay in lane %d so it follows you" % (_strike["lane"] + 1)
	elif cue == "steer":
		detail = "STEER OUT OF LANE %d NOW" % (_strike["lane"] + 1)
	elif cue == "clear":
		detail = "Clear. Watch it land"
	elif interceptor.missiles == 0:
		detail = "No missiles left"
	HUD.set_objective("CHASE · MISSILES %d" % interceptor.missiles, detail,
		clampf((rules.time - Tuning.FEED_DELAY) / Tuning.CHASE_SECONDS, 0.0, 1.0),
		"Echo %.0f m behind · hits %d/%d" % [shown["gap"], shown["pursuer_hits"],
			Tuning.CHASE_HITS_TO_DESTROY])
	HUD.set_status({"hull": shown["hull"], "hull_max": Tuning.HULL_MAX,
		"speed": float(shown["speed"]) * 3.6})


## The scripted win: dodge rocks, jump cracks, mark its own lane, swerve late.
func _play() -> void:
	if seen_outcome != "" or rules.outcome != "":
		return
	var used := Tuning.CHASE_MISSILES - interceptor.missiles
	if used < AUTOPLAY_STRIKES.size() and Link.now >= AUTOPLAY_STRIKES[used]:
		interceptor.strike(_lane)
	# Where the rover will be when a command sent now arrives.
	var at: float = rules.rover.distance + rules.rover.speed * Link.delay
	if not _strike.is_empty() and _lane == _strike["lane"] \
			and Link.now >= _strike["lands_at"] - Link.delay - CUE_LEAVE_S:
		_swerve(at)
	elif _hazard_ahead("crack", _lane, at, AUTOPLAY_DODGE_M * 0.4):
		if Link.now - _jumped_at > 1.0:
			_jumped_at = Link.now
			send("jump")
	elif _hazard_ahead("rock", _lane, at, AUTOPLAY_DODGE_M):
		_swerve(at)


func _swerve(at: float) -> void:
	for step: int in [-1, 1]:
		var to := _lane + step
		if to >= 0 and to < Tuning.RUN_LANES and not _hazard_ahead("rock", to, at, 24.0):
			send("lane_left" if step < 0 else "lane_right")
			return


func _hazard_ahead(type: String, lane: int, at: float, reach: float) -> bool:
	return rules.hazards.any(func(h: Dictionary) -> bool:
		return h["type"] == type and h["lane"] == lane and h["at"] > at - 1.0 and h["at"] < at + reach)
