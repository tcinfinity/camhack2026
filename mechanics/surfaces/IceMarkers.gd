class_name IceMarkers
extends RunMarkers
## Command markers on ice: a command that will land on a patch is marked at the
## patch exit, its chip says WAITING FOR GRIP, and what is already waiting on
## Mars stays marked there.

const WAITING := "WAITING FOR GRIP"

var ice: IceTrack


func predict(displayed: Dictionary, seen_at: float) -> Dictionary:
	var out := {}
	var ghost := IceRover.predictor(displayed, level, end_distance, ice)
	var held: Array = displayed.get("waiting", [])
	for i in held.size():
		out[-1 - i] = {"distance": float(held[i]["exit"]), "x": ghost.x, "type": held[i]["type"],
			"waiting": true}
	var t := seen_at
	for e in _sent:
		var arrive: float = e["arrive_at"]
		while t < arrive:
			var dt := minf(Tuning.RUN_MARKER_STEP_S, arrive - t)
			ghost.step(dt)
			t += dt
		var cmd: Dictionary = e["cmd"]
		var type := str(cmd.get("type", ""))
		var exit := ice.defer_to(type, ghost.occupied_lane(), ghost.distance)
		out[e["id"]] = {"distance": ghost.distance if exit < 0.0 else exit, "x": ghost.x,
			"type": type, "waiting": exit >= 0.0}
		if exit >= 0.0:
			cmd["label"] = WAITING
		elif cmd.get("label") == WAITING:
			cmd.erase("label")
		ghost.apply(cmd)
	return out


func _copy_of(displayed: Dictionary) -> RunRover:
	return IceRover.predictor(displayed, level, end_distance, ice)


## Labels the command before its chip is made.
func _on_command_sent(entry: Dictionary) -> void:
	super._on_command_sent(entry)
	var shown := Link.displayed_state()
	if ice != null and not shown.is_empty():
		predict(shown, Link.link_time - Link.displayed_age())
