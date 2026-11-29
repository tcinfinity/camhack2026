extends Control
## Every scene cue and boss loop on a key, with its waveform (CB-005).
## A loop's key toggles it; SPACE stops everything.
##
## Run:     tools/godot.sh --path . res://audio/cues/CueDemo.tscn
## Capture: ... -- --capture=out/cues.png --capture-after=3.0

const KEYS := "1234567890QWERTYUIOPASDFGHJKLZXCVBNM"
const COLUMNS := 2
const WAVE := Vector2(250.0, 30.0)
const LIT := Color("ffd166")
const DIM := Color("8fa3b8")

var keys := {}              # Key -> cue or track id
var _waves := {}            # id -> PackedFloat32Array of peaks
var _last := ""
var _gust_side := 1.0
var _rock := 0


func _ready() -> void:
	var ids: Array = CueSynth.CUES.keys() + BossMusic.TRACKS.keys()
	for i in ids.size():
		keys[OS.find_keycode_from_string(KEYS[i])] = ids[i]
		_waves[ids[i]] = _peaks(BossMusic.stream(ids[i]) if BossMusic.TRACKS.has(ids[i])
				else CueSynth.stream(ids[i]), int(WAVE.x))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	HUD.clear()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and not key.echo:
		press(key.physical_keycode)


func press(key: Key) -> void:
	if key == KEY_SPACE:
		Audio.music("")
		Audio.cues.stop()
		_last = ""
	elif keys.has(key):
		_sound(keys[key])
	queue_redraw()


func _sound(id: String) -> void:
	_last = id
	if BossMusic.TRACKS.has(id):
		Audio.music("" if Audio.music_track() == id else id)
	elif CueSynth.is_loop(id):
		Audio.cues.loop(id, self, 0.0 if Audio.cues.level_of(id) > 0.0 else 1.0)
	elif id == "gust":             # from each side in turn
		_gust_side = -_gust_side
		Audio.cues.gust(Vector2(_gust_side, 0.0))
	elif id == "asteroid_incoming":
		_rock += 1
		Audio.cues.incoming(_rock, CueSynth.INCOMING_S)
	else:
		Audio.cues.play(id)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0d1117"))
	var font := get_theme_default_font()
	draw_string(font, Vector2(300.0, 36.0), "SCENE CUES   key = play / toggle loop   SPACE = stop",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
	var rows := ceili(float(keys.size()) / COLUMNS)
	var step := Vector2((size.x - 48.0) / COLUMNS, (size.y - 70.0) / rows)
	var i := 0
	for key: Key in keys:
		var id: String = keys[key]
		var at := Vector2(24.0 + step.x * (i / rows), 70.0 + step.y * (i % rows))
		var on := id == _last or Audio.cues.level_of(id) > 0.0 or Audio.music_track() == id
		var colour := LIT if on else DIM
		var kind := "music" if BossMusic.TRACKS.has(id) else ("loop" if CueSynth.is_loop(id) else "")
		draw_string(font, at + Vector2(0.0, 14.0), "%s   %s  %s" % [OS.get_keycode_string(key), id, kind],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, colour)
		var peaks: PackedFloat32Array = _waves[id]
		var mid := at + Vector2(step.x - WAVE.x - 24.0, 9.0)
		for x in peaks.size():
			var h := maxf(peaks[x] * WAVE.y * 0.5, 0.5)
			draw_line(mid + Vector2(x, -h), mid + Vector2(x, h), colour)
		i += 1


## The loudest sample (0..1) of each of `columns` slices.
static func _peaks(wav: AudioStreamWAV, columns: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(columns)
	var n := wav.data.size() / 2
	for i in n:
		var c := i * columns / n
		out[c] = maxf(out[c], absf(wav.data.decode_s16(i * 2) / 32768.0))
	return out
