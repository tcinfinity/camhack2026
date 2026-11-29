extends Mission
## The chase finale (CB-004 §2): the unarmed rover, the Echo on its tracks, and
## a fast interceptor launched from Earth. Mark a lane, keep the Echo on your
## tracks through it, and steer out just before it lands. Two real hits.
##
## Two variants (Tuning.CHASE_VARIANT):
##   "encounter"  it walks up from ahead, the rover stops, it charges, a fade,
##                and the rover flees with it behind, gaining
##   "pursuit"    the chase from the start, the Echo behind
##
## Run:     tools/godot.sh --path . res://missions/chase/Chase.tscn [-- --autoplay]
## Keys:    A/D lane · W/S speed · SPACE jump (late by the delay) · 1/2/3 mark
##          that lane
## Options: --variant=encounter|pursuit, --feed-delay=<s> (default
##          Tuning.FEED_DELAY), --camera-tier=N
## Capture: ... -- --autoplay --capture=out/chase.png --capture-after=14.0
##
## finished: {kind: "chase", reason: "destroyed"|"escaped"|"caught",
##   missiles_used, hits (rover), time}

const Rules := preload("res://missions/chase/ChaseRules.gd")
const View := preload("res://missions/chase/ChaseView.gd")
const Interceptor := preload("res://combat/Interceptor.gd")
const ChaseStrikeView := preload("res://missions/chase/ChaseStrikeView.gd")
const EncounterRules := preload("res://missions/chase/ChaseEncounterRules.gd")
const EncounterView := preload("res://missions/chase/ChaseEncounterView.gd")
const Prompt := preload("res://missions/chase/ChasePrompt.gd")
const ChaseWarm := preload("res://missions/chase/ChaseWarm.gd")
const HINTS := "A/D lane · W/S speed · SPACE jump · 1 2 3 missile\nIt follows your tracks: steer out late"
const INPUT_COMMANDS := {"move_left": "lane_left", "move_right": "lane_right", "primary": "jump",
	"move_up": "speed_up", "move_down": "slow_down"}
const CUE_LEAVE_S := 0.6       # aim for the lane change to act this long before the blast
# "steer out" shows this long before the key is due. Much earlier and a player
# who obeys at once is out so soon that the Echo follows them out.
const CUE_EARLY_S := 0.4
const READY_LINE_S := 4.0
const STANDALONE_RESTART_S := 6.0
## Seconds of chase at which the scripted win marks.
const AUTOPLAY_STRIKES := {"pursuit": [10.0, 22.0], "encounter": [4.8, 14.5]}
## What Earth says and shows as each phase of the encounter reaches the feed:
## phase -> [banner, radio line]
const BEATS := {
	"stop": ["STOPPING THE ROVER", "chase_stop"],
	"charge": ["IT'S COMING STRAIGHT AT YOU", "chase_charge"],
	"chase": ["TURN IT ROUND", "chase_reverse"],
}
const AHEAD_LINE_S := 0.8
const HELD_HINTS := "DRIVE HELD BY HOUSTON\nYour commands queue but do not drive"
const REVERSE_HINTS := "A/D lane · W/S speed · SPACE jump · 1 2 3 missile\nIt is behind you, and gaining"
const AUTOPLAY_DODGE_M := 9.0
const AUTOPLAY_CLEAR_M := 45.0     # road before the impact that it wants free of rocks
# Back to the marked lane between these many seconds before it must leave it.
const AUTOPLAY_RETURN_S := 3.0
const AUTOPLAY_SETTLE_S := 1.2

static var taught := false      # the pause-and-teach beat has been shown

var variant: String = Tuning.CHASE_VARIANT
var prompt := Prompt.new()
var speed_prompt := Prompt.new()   # "it is gaining: speed up"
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
var _driving_off := false
var _off_s: float = Tuning.pick(Tuning.CHASE_OFF_S, Tuning.CHASE_OFF_DEMO_S)
var _jumped_at := -INF
var _old_feed_delay := 0.0
var _phase := "chase"          # the encounter's phase on the feed
var _said_ahead := false
var _said_speed := false
var _ready_at := READY_LINE_S  # Link.now of the "no weapons" lines


func _ready() -> void:
	ChaseWarm.finish()
	autoplay = autoplay or GameState.has_arg("--autoplay")
	_old_feed_delay = Tuning.FEED_DELAY
	Tuning.FEED_DELAY = maxf(float(GameState.arg_value("--feed-delay", str(Tuning.FEED_DELAY))), 0.0)
	variant = GameState.arg_value("--variant", variant)
	var encounter := variant == "encounter"
	var hazards := track_hazards()
	rules = EncounterRules.new(hazards) if encounter else Rules.new(hazards)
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
	_view = EncounterView.new() if encounter else View.new()
	_view.feed = feed
	feed.world.add_child(_view)
	# The encounter lays its hazards when the rover turns back.
	_view.build([] as Array[Dictionary] if encounter else hazards)
	_view.update(_start_state, 0.0)
	HUD.set_telemetry_anchor(_view.rover)
	_add_interceptor(feed)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(prompt)
	speed_prompt.y = 0.28
	layer.add_child(speed_prompt)
	if encounter:
		_start_encounter()
	else:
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
	var intro: float = rules.intro_time if rules is EncounterRules else 0.0
	return {"kind": "chase", "reason": rules.outcome, "hits": rules.rover_hits,
		"time": intro + rules.time,
		"missiles_used": Tuning.CHASE_MISSILES - interceptor.missiles}


func _add_interceptor(feed: FeedView) -> void:
	interceptor = Interceptor.new()
	interceptor.missiles = Tuning.CHASE_MISSILES
	interceptor.half_m = Tuning.CHASE_BLAST_HALF_M
	interceptor.lead_s = Tuning.CHASE_MISSILE_LEAD
	interceptor.targets = func() -> Array:
		return rules.guided_targets(interceptor.pending()[0]["at"])
	interceptor.aim = func(_mark_lane: int) -> float:
		return Rules.aim(_shown(), Tuning.CHASE_MISSILE_LEAD + Tuning.FEED_DELAY)
	interceptor.fired.connect(_on_fired)
	interceptor.landed.connect(func(s: Dictionary, ids: Array) -> void:
		_results[s["id"]] = rules.resolve(ids, interceptor.missiles))
	interceptor.shown.connect(_on_shown)
	add_child(interceptor)
	_strike_view = ChaseStrikeView.new(interceptor, _view.on_road)
	_strike_view.steer = func() -> float:
		return Rules.aim(_shown(), maxf(_strike.get("shown_at", Link.now) - Link.now, 0.0))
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
	if variant == "encounter":
		_follow_encounter()
	if not _said_ready and Link.now >= _ready_at and seen_outcome == "":
		_said_ready = true
		Link.radio("chase_unarmed")
		Link.radio("chase_interceptor_ready")
		if not taught:
			taught = true
			HUD.teach("", StoryText.text("radio", "chase_teach"))
	var cue := _cue()
	_strike_view.urgent = cue == "steer"
	if not _strike.is_empty():
		_view.incoming(_strike["id"], _strike["shown_at"] - Link.now)
		if cue == "steer" and _said_clear != _strike["id"]:
			_said_clear = _strike["id"]
			Link.radio("chase_clear_lane")
	_update_hud(cue)
	_update_prompt(cue)
	_update_speed_prompt()
	if seen_outcome != "":
		_wrap_up(delta)


func _wrap_up(delta: float) -> void:
	_over_for += delta
	var hold := Tuning.CHASE_END_HOLD_S
	if seen_outcome == "destroyed":
		hold = Tuning.CHASE_OFF_BEAT_S + _off_s
		if not _driving_off and _over_for >= Tuning.CHASE_OFF_BEAT_S:
			_drive_off()
	if _over_for >= hold and not _finished:
		GameState.hull = rules.rover.hull
		finish(result())
	if _over_for >= STANDALONE_RESTART_S and get_tree().current_scene == self:
		get_tree().reload_current_scene()


## The road beyond the wreck clears and the rover is let go.
func _drive_off() -> void:
	_driving_off = true
	rules.clear_road()
	_view.clear_road(rules.pursuer_distance())
	_view.drive_off(float(_shown()["speed"]), _off_s)
	HUD.set_telemetry_anchor(null)
	HUD.set_hints("")
	HUD.notify("ROAD CLEAR", "pickup", 3.0, "Drive released")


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
	if left > _due() + CUE_EARLY_S:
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
	# Where it steered to: the stretch the Echo on screen has reached.
	_view.strike_landed(s["lane"], Rules.aim(_shown(), 0.0), did["pursuer_hit"], did["destroyed"])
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
	elif _phase != "chase":
		detail = "Something on the track ahead" if _phase == "approach" \
			else "DRIVE HELD · commands are not moving the rover"
	elif cue == "stay":
		detail = "Stay in lane %d so it follows you" % (_strike["lane"] + 1)
	elif cue == "steer":
		detail = "STEER OUT OF LANE %d NOW" % (_strike["lane"] + 1)
	elif cue == "clear":
		detail = "Clear. Watch it land"
	elif interceptor.missiles == 0:
		detail = "No missiles left"
	HUD.set_objective("CHASE · MISSILES %d" % interceptor.missiles, detail,
		clampf((rules.time - Tuning.FEED_DELAY) / rules.limit, 0.0, 1.0),
		_echo_line(shown))
	HUD.set_status({"hull": shown["hull"], "hull_max": Tuning.HULL_MAX,
		"speed": float(shown["speed"]) * 3.6})


func _update_prompt(cue: String) -> void:
	if seen_outcome != "" or not _said_ready:
		prompt.show_prompt("")
	elif _strike.is_empty():
		if interceptor.missiles == 0:
			prompt.show_prompt("")
		else:
			prompt.show_prompt("PRESS 1  2  3 TO LAUNCH", "CALLS A MISSILE ON THAT LANE · IT LANDS IN %.0f s"
				% (Tuning.CHASE_MISSILE_LEAD + Tuning.FEED_DELAY), 1.2)
	else:
		var lane: int = _strike["lane"]
		var left: float = _strike["shown_at"] - Link.now
		if cue == "stay" and _lane == lane:
			prompt.show_prompt("LEAD IT INTO LANE %d" % (lane + 1), "GET OUT IN %.1f s" % (left - _due()))
		elif cue == "stay":
			prompt.show_prompt("GET INTO LANE %d" % (lane + 1), "SO IT FOLLOWS YOU THERE", 2.0)
		elif cue == "steer":
			var keys := "PRESS D" if lane == 0 else ("PRESS A" if lane == Tuning.RUN_LANES - 1 else "PRESS A OR D")
			prompt.show_prompt("GET OUT OF LANE %d NOW" % (lane + 1), keys, 4.0)
		else:
			prompt.show_prompt("CLEAR", "IMPACT IN %.1f s" % maxf(left, 0.0))


## Flashes while the Echo has gained and the rover is not at top speed (or on its
## way there).
func _update_speed_prompt() -> void:
	var shown := _shown()
	var rules_far: float = rules.far_gap
	var faster := Link.command_states().any(func(c: Dictionary) -> bool:
		return c["cmd"]["type"] == "speed_up" and c["state"] != "confirmed")
	if seen_outcome == "" and _said_ready and not faster \
			and int(shown["speed_step"]) < Tuning.RUN_SPEEDS.size() - 1 \
			and float(shown["gap"]) <= rules_far - Tuning.CHASE_SPEED_PROMPT_M:
		speed_prompt.show_prompt("PRESS W: SPEED UP", "IT IS GAINING ON YOU", 2.0)
		if not _said_speed:
			_said_speed = true
			Link.radio("chase_speed_up")
	else:
		speed_prompt.show_prompt("")


## Seconds before the blast shows that the steering key should be pressed: it
## acts after d, and the countdown runs f behind Mars.
func _due() -> float:
	return Link.delay + Tuning.FEED_DELAY + CUE_LEAVE_S


func _echo_line(shown: Dictionary) -> String:
	if _phase != "chase":
		return "Echo %.0f m ahead" % shown["ahead"]
	return "Echo %.0f m behind · hits %d/%d" % [shown["gap"], shown["pursuer_hits"],
		Tuning.CHASE_HITS_TO_DESTROY]


func _start_encounter() -> void:
	_phase = "approach"
	_ready_at = INF
	interceptor.keys = false
	HUD.set_hints("A/D lane · SPACE jump")


## Moves the screen and Houston on as the feed reaches each phase.
func _follow_encounter() -> void:
	var shown := _shown()
	if not _said_ahead and Link.now >= AHEAD_LINE_S:
		_said_ahead = true
		HUD.banner("SOMETHING AHEAD", "warning", 3.0)
		Link.radio("chase_ahead")
	var phase: String = shown["phase"]
	if phase != _phase:
		_phase = phase
		if BEATS.has(phase):
			HUD.banner(BEATS[phase][0], "danger", 2.0)
			Link.radio(BEATS[phase][1])
		if phase == "stop":
			HUD.set_hints(HELD_HINTS)
			HUD.notify("DRIVE HELD", "hazard", 4.0, "Houston has stopped the rover")
		elif phase == "chase":
			_turned_round(shown)


func _turned_round(shown: Dictionary) -> void:
	_view.add_hazards(rules.hazards)
	interceptor.keys = true
	_ready_at = Link.now + READY_LINE_S * 0.5
	HUD.set_hints(REVERSE_HINTS)
	HUD.notify("NO WEAPONS ABOARD", "hazard", 4.0, "Earth is readying an interceptor")
	# The commands sent while held did nothing: count only those still on the way.
	_lane = int(shown["lane"])
	for c in Link.in_flight_commands():
		var step: int = {"lane_left": -1, "lane_right": 1}.get(c["cmd"]["type"], 0)
		_lane = clampi(_lane + step, 0, Tuning.RUN_LANES - 1)


## The scripted win: speed up when told, dodge rocks, jump cracks, mark a lane
## that will be clear, be back in it in time and swerve late.
func _play() -> void:
	if seen_outcome != "" or rules.outcome != "" or _phase != "chase":
		return
	if speed_prompt.title != "":
		send("speed_up")
	var used := Tuning.CHASE_MISSILES - interceptor.missiles
	var strikes: Array = AUTOPLAY_STRIKES[variant]
	if used < strikes.size() and rules.time >= strikes[used]:
		interceptor.strike(_clear_lane())
	# Where the rover will be when a command sent now arrives.
	var at: float = rules.rover.distance + rules.rover.speed * Link.delay
	# Seconds to the latest moment for leaving the marked lane.
	var spare: float = INF if _strike.is_empty() else _strike["lands_at"] - Link.delay - CUE_LEAVE_S - Link.now
	if spare <= 0.0 and _lane == _strike["lane"]:
		_swerve(at)
	elif spare > AUTOPLAY_SETTLE_S and spare < AUTOPLAY_RETURN_S and _lane != _strike["lane"]:
		var step := signi(_strike["lane"] - _lane)
		if not _hazard_ahead("rock", _lane + step, at, AUTOPLAY_DODGE_M):
			send("lane_left" if step < 0 else "lane_right")
	elif _hazard_ahead("crack", _lane, at, AUTOPLAY_DODGE_M * 0.4):
		if Link.now - _jumped_at > 1.0:
			_jumped_at = Link.now
			send("jump")
	elif _hazard_ahead("rock", _lane, at, AUTOPLAY_DODGE_M):
		_swerve(at)


## A lane with no rock where the rover will be as a missile called now lands:
## its own if it can.
func _clear_lane() -> int:
	var land: float = rules.rover.distance + rules.rover.speed * Tuning.CHASE_MISSILE_LEAD
	for lane: int in [_lane, 1, 0, 2]:
		if not _hazard_ahead("rock", lane, land - AUTOPLAY_CLEAR_M, AUTOPLAY_CLEAR_M + 10.0):
			return lane
	return _lane


## Into a lane with plenty of room, or failing that with just enough: at top
## speed, waiting for plenty can mean riding out the blast.
func _swerve(at: float) -> void:
	for reach: float in [24.0, AUTOPLAY_DODGE_M]:
		for step: int in [-1, 1]:
			var to := _lane + step
			if to >= 0 and to < Tuning.RUN_LANES and not _hazard_ahead("rock", to, at, reach):
				send("lane_left" if step < 0 else "lane_right")
				return


func _hazard_ahead(type: String, lane: int, at: float, reach: float) -> bool:
	return rules.hazards.any(func(h: Dictionary) -> bool:
		return h["type"] == type and h["lane"] == lane and h["at"] > at - 1.0 and h["at"] < at + reach)
