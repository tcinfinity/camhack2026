class_name CutsceneScript
extends RefCounted
## A cutscene file, story/cutscenes/<id>.json, as pure lookups by time (CB-003
## §7.1). All times are seconds from the start; positions are [x, y, z] metres.
##
## {
##   "duration": 30.0,
##   "set": "roadside" | "ridge" | "base" | "cave" | "hell",  // cutscenes/sets/
##   "skippable": true,                     // also on the first viewing
##   "card": {"t", "title", "lines", "dim"}, // fades to a title card at t
##            "demo_only": true: only --demo has it; in play the scene ends there
##   "camera":    [{"t", "pos", "look", "fov"}],        // smooth between keys
##   "actors":    [{"id", "kind": "solkin"|"echo"|"martian"|"wreck"|"rover"|"rock", "spawn": t,
##                  "model": glb or scene for martian / wreck (placeholder until it exists),
##                  "model_height" m, "model_turn" deg to face +Z,
##                  "pose": "watch"|"point"|"lean"|"crouch" for a martian,
##                  "leave": t, "scale": 1.0,
##                  "keys": [{"t", "pos", "yaw" deg, "gesture" 0..1, "flicker" 0..1}]}],
##   "subtitles": [{"t", "dur", "speaker", "text"}],
##   "pulses":    [{"t", "actor", "text", "letter_s", "decode_lag"}],
##   "radio":     [{"t", "line": id in story/radio.json}],
##   "audio":     [{"t", "sfx": id for Audio.sfx}],
##   "glitches":  [{"t", "dur", "kind": "shift"|"repeat"|"freeze"}],  // FeedView glitches
##   "recap": true,                         // card and radio from story/Recap.gd
##   "choice":    {"t", "flag", "replies": [{"text", "trust": int, "answer"}, x2]}
## }

const DIR := "res://story/cutscenes/"
const Recap := preload("res://story/Recap.gd")
## Held after a dropped card's time, so the last line is heard out.
const NO_CARD_TAIL_S := 0.6

var data := {}
var duration := 0.0


func _init(d := {}) -> void:
	data = d
	duration = float(d.get("duration", 0.0))


## null (and an engine warning) when there is no readable file for `id`.
static func load_id(id: String) -> CutsceneScript:
	var path := DIR + id + ".json"
	if not FileAccess.file_exists(path):
		push_warning("Cutscene: no file %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_warning("Cutscene: %s is not a JSON object" % path)
		return null
	if parsed.get("recap", false):
		Recap.fill(parsed)  # the words depend on the save
	if parsed.get("card", {}).get("demo_only", false) and not GameState.demo_mode:
		_drop_card(parsed)
	return CutsceneScript.new(parsed)


## The story goes on: no card, none of its sounds, and no time held for it.
static func _drop_card(d: Dictionary) -> void:
	var at := float(d["card"].get("t", 0.0))
	d.erase("card")
	d["duration"] = minf(float(d.get("duration", 0.0)), at + NO_CARD_TAIL_S)
	# The camera moves on to its last framing by the new end.
	var camera: Array = d.get("camera", [])
	if not camera.is_empty() and float(camera.back().get("t", 0.0)) > d["duration"]:
		var last: Dictionary = camera.back()
		last["t"] = d["duration"]
		d["camera"] = camera.filter(func(k: Dictionary) -> bool: return float(k["t"]) < d["duration"]) + [last]
	d["audio"] = d.get("audio", []).filter(func(c: Dictionary) -> bool: return float(c.get("t", 0.0)) < at)


## {"pos": Vector3, "look": Vector3, "fov": float}.
func camera_at(t: float) -> Dictionary:
	var s := _span(data.get("camera", []), t)
	if s.is_empty():
		return {"pos": Vector3(0, 2, 6), "look": Vector3.ZERO, "fov": 60.0}
	var a: Dictionary = s[0]
	var b: Dictionary = s[1]
	var k: float = s[2]
	k = k * k * (3.0 - 2.0 * k)  # ease in and out
	return {
		"pos": vec(a.get("pos")).lerp(vec(b.get("pos")), k),
		"look": vec(a.get("look")).lerp(vec(b.get("look")), k),
		"fov": lerpf(float(a.get("fov", 60.0)), float(b.get("fov", 60.0)), k),
	}


## {"visible", "pos": Vector3, "yaw": degrees, "gesture": 0..1, "flicker": 0..1}.
func actor_at(id: String, t: float) -> Dictionary:
	for actor: Dictionary in data.get("actors", []):
		if actor.get("id") != id:
			continue
		var s := _span(actor.get("keys", []), t)
		var a: Dictionary = s[0] if not s.is_empty() else {}
		var b: Dictionary = s[1] if not s.is_empty() else {}
		var k: float = s[2] if not s.is_empty() else 0.0
		return {
			"visible": t >= float(actor.get("spawn", 0.0)) and t < float(actor.get("leave", INF)),
			"pos": vec(a.get("pos")).lerp(vec(b.get("pos")), k),
			"yaw": lerpf(float(a.get("yaw", 0.0)), float(b.get("yaw", 0.0)), k),
			"gesture": lerpf(float(a.get("gesture", 0.0)), float(b.get("gesture", 0.0)), k),
			"flicker": lerpf(float(a.get("flicker", 0.0)), float(b.get("flicker", 0.0)), k),
		}
	return {"visible": false, "pos": Vector3.ZERO, "yaw": 0.0, "gesture": 0.0, "flicker": 0.0}


## The feed glitch running at t, or {}.
func glitch_at(t: float) -> Dictionary:
	for g: Dictionary in data.get("glitches", []):
		var at := float(g.get("t", 0.0))
		if t >= at and t < at + float(g.get("dur", 0.3)):
			return g
	return {}


## The subtitle on screen at t, or {}.
func subtitle_at(t: float) -> Dictionary:
	for s: Dictionary in data.get("subtitles", []):
		var at := float(s.get("t", 0.0))
		if t >= at and t < at + float(s.get("dur", 3.0)):
			return s
	return {}


## The radio and audio cues with from < t <= to, in time order.
func cues_between(from: float, to: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for group: String in ["radio", "audio"]:
		for c: Dictionary in data.get(group, []):
			var at := float(c.get("t", 0.0))
			if at > from and at <= to:
				out.append(c)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
	return out


static func vec(v: Variant) -> Vector3:
	if v is Array and v.size() == 3:
		return Vector3(v[0], v[1], v[2])
	return Vector3.ZERO


## [key before t, key after t, fraction between them]; [] with no keys.
static func _span(keys: Array, t: float) -> Array:
	if keys.is_empty():
		return []
	var a: Dictionary = keys[0]
	for b: Dictionary in keys:
		var bt := float(b.get("t", 0.0))
		if bt >= t:
			var at := float(a.get("t", 0.0))
			return [a, b, clampf((t - at) / (bt - at), 0.0, 1.0) if bt > at else 1.0]
		a = b
	return [a, a, 0.0]
