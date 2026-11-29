class_name RunSolkin
extends Node3D
## The Solkin encounter (build prompt §5.2, stretch). Only built when
## GameState.flag("solkin_encounter") is on.
##
## A Solkin stands beside the road (drawn live). As the DISPLAYED rover comes
## near, their message types out letter by letter: it reached Earth through the
## downlink, so it is already late. Press 1 or 2 to pick a reply before it
## finishes. The reply goes up through Link ({"type": "reply"}), and Earth hears
## the outcome one more delay after it arrives. A good reply:
## GameState.solkin_trust += 1 and bonus ore.
##
## Level event: {"type": "solkin", "at": m, "side": "left"|"right",
##               "message": String, "replies": [{"text": String, "good": bool}, x2]}

enum { WAIT, TYPING, CLOSED }

const FIGURE := preload("res://art/solkin.tscn")

var encounters: Array[Dictionary] = []
var panel: SolkinPanel
var _level_name := ""   # names the voice-over clips
var _pending: Array[Dictionary] = []   # outcomes on their way back: {good, show_at}


func build(level: RunLevel, end: float, ui_parent: Node) -> void:
	_level_name = level.name
	for e: Dictionary in level.events:
		if e.get("type") != "solkin" or float(e.get("at", 0.0)) >= end:
			continue
		var at := float(e["at"])
		var side := -1.0 if e.get("side", "right") == "left" else 1.0
		var figure: Node3D = FIGURE.instantiate()
		figure.position = Vector3(side * Tuning.RUN_SOLKIN_X, level.height_at(at), -at)
		figure.rotation.y = -side * 0.5   # turned towards the road
		add_child(figure)
		encounters.append({
			"at": at, "message": str(e.get("message", "")), "replies": e.get("replies", []),
			"state": WAIT, "typed": 0.0, "choice": -1, "node": figure, "track": -1,
		})
	panel = SolkinPanel.new()
	panel.visible = false
	ui_parent.add_child(panel)


## Earth side, every frame, with the displayed distance.
func update(shown: float, delta: float) -> void:
	for e in encounters:
		match e["state"]:
			WAIT:
				if shown >= e["at"] - Tuning.RUN_SOLKIN_START_M:
					e["state"] = TYPING
					panel.open(e["replies"], Link.delay)
					Audio.voice(e["message"], "solkin", VoiceLines.solkin_id(_level_name, e["at"]))
					e["track"] = HUD.track(e["node"], "info", Strings.FRIENDLY_MARTIANS.to_upper(),
						{"size": Vector3(1.6, 2.8, 1.0)})
			TYPING:
				e["typed"] += Tuning.RUN_SOLKIN_CPS * delta
				var message: String = e["message"]
				panel.show_text(message.left(int(e["typed"])))
				var closes := message.length() + Tuning.RUN_SOLKIN_GRACE_S * Tuning.RUN_SOLKIN_CPS
				if e["typed"] >= closes:
					e["state"] = CLOSED
					panel.visible = false
					HUD.untrack(e["track"])
					if e["choice"] < 0:
						HUD.notify("NO REPLY", "info", 3.0,
							"the %s turns away" % Strings.FRIENDLY_MARTIANS)
	for i in range(_pending.size() - 1, -1, -1):
		if Link.now >= _pending[i]["show_at"]:
			_resolve(_pending[i]["good"])
			_pending.remove_at(i)


## Picks reply `index` of the encounter that is typing. Returns false if none is.
func choose(index: int) -> bool:
	for e in encounters:
		if e["state"] == TYPING and e["choice"] < 0 and index < e["replies"].size():
			e["choice"] = index
			panel.mark(index)
			Link.send({"type": "reply", "choice": index, "label": "REPLY %d" % (index + 1)})
			return true
	return false


## Mars side: a reply command reached the rover; the answer comes back a delay later.
func on_reply_arrived(cmd: Dictionary) -> void:
	for e in encounters:
		if e["choice"] == int(cmd.get("choice", -1)) and e["state"] != WAIT:
			var good := bool(e["replies"][e["choice"]].get("good", false))
			_pending.append({"good": good, "show_at": Link.now + Tuning.FEED_DELAY})
			return


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode in [KEY_1, KEY_2] and choose(1 if key.keycode == KEY_2 else 0):
		get_viewport().set_input_as_handled()


func _resolve(good: bool) -> void:
	var who := Strings.FRIENDLY_MARTIANS.to_upper()
	if good:
		GameState.solkin_trust += 1
		GameState.ore += Tuning.RUN_SOLKIN_ORE
		HUD.notify("%s TRUST +1" % who, "pickup", 3.5, "a gift: ore ×%d" % Tuning.RUN_SOLKIN_ORE)
		Audio.sfx("pickup")
	else:
		HUD.notify("THE %s WALKS AWAY" % who, "info", 3.5, "")
