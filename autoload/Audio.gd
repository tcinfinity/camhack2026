extends Node
## Audio facade with generated placeholder tones. See docs/CONTRACTS.md §Audio.
## Owner: A.
##
## Buses (created in code so project.godot stays untouched):
##   Radio - band-pass + light distortion; radio lines play here
##   Music - a delay whose time and feedback grow with Link.delay, so the music
##           drifts out of sync as the delay grows
##   SFX
##   Comms - Houston's voice-over through RadioFilter: subtle near Earth, worse
##           from Mars (narrower, more static, slight dropouts)
##   Voice - the narrator, dry with a touch of room
##   Solkin - the Martians: pitched down, with a long, wide echo
## Swap points for recorded audio: put a file path in SFX_FILES / MUSIC_FILES
## (or "audio" in story/radio.json) and it is used instead of the tone.
## Voice-over clips are found by line id, else by text (VoiceLines); see voice().

const MIX_RATE := 22050
const SFX_FILES := {}    # id -> "res://audio/....ogg"
## track -> file. The tutorial (the launch) has its own theme; everything else
## shares the soundtrack, which carries on between scenes without restarting.
## Both boss fights have the battle track. Track changes cross-fade.
const TUTORIAL_THEME := "res://audio/music/dunes_of_tharsis.mp3"
const SOUNDTRACK := "res://audio/music/beyond_the_red.mp3"
const BOSS_THEME := "res://audio/music/boss_battle.mp3"
const BOSS_TRACKS: Array[String] = ["miniboss", "final_boss"]
const MUSIC_FILES := {
	"launch": TUTORIAL_THEME,
	"menu": SOUNDTRACK,
	"run": SOUNDTRACK,
	"mining": SOUNDTRACK,
	"landing": SOUNDTRACK,
	"dig": SOUNDTRACK,
	"miniboss": BOSS_THEME,
	"final_boss": BOSS_THEME,
}
const MUSIC_ROOTS := {"launch": 220.0, "run": 196.0, "mining": 174.6}
const SFX_VOICES := 8
const MUSIC_DB := -14.0        # the generated tones
const MUSIC_FILE_DB := -11.0   # recorded tracks, under the voice-over
const DROPOUT_S := 0.07        # how long a radio dropout lasts
const DROPOUT_DB := -30.0
const VOICE_TAIL_S := 0.4      # the silence a clip ends on: dropping it cuts nothing
## The line each voice slider plays as its sample.
const PREVIEW_LINES := {
	"narration": "title:intro",
	"radio": "radio:launch_e_tower",
	"solkin": "solkin:run_to_the_mine:150",
}

## Scene cues (CB-005): Audio.cues.play / loop / stop. See audio/cues/Cues.gd.
var cues: Cues

var _sfx: Dictionary = {}   # id -> AudioStream
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0
var _music := Deck.new()       # the track music() was last given
var _music_out := Deck.new()   # the one before it, fading out
var _fade_s := 0.0             # how long the change under way takes
var _resume_at := {}           # file -> seconds, for what a boss fight interrupted
var _radio: AudioStreamPlayer
var _music_track := ""
var _music_delay: AudioEffectDelay
var _voice: AudioStreamPlayer
var _voice_queue: Array[Dictionary] = []  # {stream, id, role}
var _line := {}                 # the one being said, {} = quiet
var _line_t := 0.0              # how long it has been
var _voice_role := ""
var _static: AudioStreamPlayer
var _radio_location := "menu"
var _dropout_left := 0.0
var _duck := 0.0                # dB taken off the music right now
var _preview: AudioStreamPlayer


## One of the two music players; a cross-fade has both sounding.
class Deck:
	var player: AudioStreamPlayer
	var key := ""        # the file, or the id of a generated track; "" = empty
	var base_db := 0.0   # before ducking and fading
	var level := 0.0     # 0 silent .. 1 faded in

	## Equal power, so two half-faded tracks are as loud as one.
	func db(duck_db: float) -> float:
		return base_db - duck_db + linear_to_db(maxf(sin(level * PI * 0.5), 0.0001))

	func apply(duck_db: float) -> void:
		player.volume_db = db(duck_db)

	func clear() -> void:
		player.stop()
		player.stream = null
		key = ""
		level = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	for i in SFX_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		p.volume_db = Tuning.SFX_DB
		add_child(p)
		_players.append(p)
	for deck: Deck in [_music, _music_out]:
		deck.player = AudioStreamPlayer.new()
		deck.player.bus = "Music"
		add_child(deck.player)
	_radio = AudioStreamPlayer.new()
	_radio.bus = "Radio"
	add_child(_radio)
	_voice = AudioStreamPlayer.new()
	_voice.finished.connect(_on_voice_finished)
	add_child(_voice)
	_static = AudioStreamPlayer.new()
	_static.bus = "Comms"
	_static.stream = _static_loop()
	add_child(_static)
	set_radio_location(_radio_location)
	get_tree().node_added.connect(_on_node_added)
	cues = Cues.new()
	add_child(cues)   # after the buses: its players are on "SFX"
	_preview = AudioStreamPlayer.new()
	add_child(_preview)
	var unattended := GameState.demo_mode or GameState.has_arg("--demo") or GameState.has_arg("--autoplay") \
			or GameState.has_arg("--capture") or DisplayServer.get_name() == "headless"
	AudioSettings.apply(AudioSettings.at_start(GraphicsSettings.current.volumes, unattended))
	Link.delay_changed.connect(_on_delay_changed)
	Link.radio_arrived.connect(_on_radio_arrived)
	_on_delay_changed(Link.delay)


## Plays a one-shot placeholder sound. ids: "alarm", "packet", "impact", "pickup",
## "powerup", "upload", "click", "coin" (a counter tick), "chime" (all counted).
## `pitch` scales the playback rate.
func sfx(id: String, pitch := 1.0) -> void:
	if _silent():
		return
	var stream := _sfx_stream(id)
	if stream == null:
		push_warning("Audio.sfx: unknown id '%s'" % id)
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = stream
	p.pitch_scale = pitch
	p.play()


## Starts looping music: a mission ("launch", "run", "mining", ...), "menu"
## (splash, hub, cards), a boss ("miniboss", "final_boss") or "" to stop. The
## old track fades out as the new one fades in over fade_s (0 = cut). A track
## that uses the file already playing keeps playing from where it is, and what a
## boss fight interrupted carries on from where it was.
func music(track: String, fade_s := Tuning.MUSIC_FADE_S) -> void:
	if track == _music_track and fade_s > 0.0:
		return
	var was_boss := _music_track in BOSS_TRACKS
	_music_track = track
	_fade_s = fade_s
	var key: String = MUSIC_FILES.get(track, track)
	if key != _music.key:
		if track in BOSS_TRACKS and not was_boss and _music.player.playing:
			_resume_at[_music.key] = _music.player.get_playback_position()
		_change_deck(track, key)
	fade_music(0.0 if fade_s > 0.0 else INF)


## Moves a track change on by dt seconds.
func fade_music(dt: float) -> void:
	var step := dt / _fade_s if _fade_s > 0.0 else INF
	if _music.key != "":
		_music.level = move_toward(_music.level, 1.0, step)
		_music.apply(_duck)
	if _music_out.key != "":
		_music_out.level = move_toward(_music_out.level, 0.0, step)
		_music_out.apply(_duck)
		if _music_out.level <= 0.0:
			_music_out.clear()


## The current deck becomes the outgoing one and `key` comes in on the other. If
## that one is still fading out with it, it comes back from where it is; with a
## third track, the quieter of the two is cut.
func _change_deck(track: String, key: String) -> void:
	var back := key != "" and key == _music_out.key
	if back or _music.level >= _music_out.level:
		var old := _music
		_music = _music_out
		_music_out = old
	if back:
		_resume_at.erase(key)   # never stopped, so there is nothing to resume
		return
	_music.clear()
	if track == "":
		return
	var file: String = MUSIC_FILES.get(track, "")
	if file != "":
		var stream: AudioStream = load(file)
		if stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = true
		_music.player.stream = stream
		_music.base_db = MUSIC_FILE_DB
	else:
		_music.player.stream = generated_track(track)
		_music.base_db = MUSIC_DB
	_music.key = key
	_music.apply(_duck)
	var from: float = _resume_at.get(key, 0.0)
	_resume_at.erase(key)
	if not _silent():
		_music.player.play(from)


## The synthesised loop of a track with no file: a boss loop, else an arpeggio.
func generated_track(track: String) -> AudioStream:
	var boss := BossMusic.stream(track)
	return boss if boss != null else _music_loop(MUSIC_ROOTS.get(track, 196.0))


## The music's level now, ducking and fading included.
func music_db() -> float:
	return _music.player.volume_db


func music_stream() -> AudioStream:
	return _music.player.stream


## The track still fading out (null = no change under way) and its level.
func fading_stream() -> AudioStream:
	return _music_out.player.stream


func fading_db() -> float:
	return _music_out.player.volume_db


## Moves the music towards ducked (someone is speaking) or full by dt seconds:
## down quickly, back up gently.
func duck(dt: float, speaking: bool) -> void:
	var target: float = Tuning.MUSIC_DUCK_DB if speaking else 0.0
	var rate := Tuning.MUSIC_DUCK_DB / (Tuning.MUSIC_DUCK_IN_S if speaking else Tuning.MUSIC_DUCK_OUT_S)
	_duck = move_toward(_duck, target, rate * dt)
	_music.apply(_duck)
	_music_out.apply(_duck)


## Plays a short sample at a slider's level. Returns the bus used.
func preview(channel: String) -> String:
	_preview.bus = {"music": "Music", "narration": "Voice", "radio": "Comms",
			"solkin": "Solkin"}.get(channel, "SFX")
	_preview.stream = preview_stream(channel)
	if not _silent():
		_preview.play()
	return _preview.bus


func preview_stream(channel: String) -> AudioStream:
	var stream: AudioStream = null
	if PREVIEW_LINES.has(channel):
		stream = _voice_stream("", PREVIEW_LINES[channel])
	return stream if stream != null else _sfx_stream("pickup")


## The track id music() was last given ("" = silence).
func music_track() -> String:
	return _music_track


func _on_radio_arrived(line_id: String, _lateness: float) -> void:
	var path := RadioLines.audio(line_id)
	if path != "" and ResourceLoader.exists(path):
		_radio.stream = load(path)
		if not _silent():
			_radio.play()
	elif voice(RadioLines.text(line_id), "control", "radio:" + line_id) <= 0.0:
		_squelch()  # not recorded yet: the link still clicks


## Speaks a line of dialogue with its recorded voice-over. role: "control"
## (Houston, over the radio), "narrator" or "solkin". id: the line's stable id
## (VoiceLines), so a changed line still plays. Houston and the Solkin wait for
## whichever of them is speaking; the narrator (a new card or title) cuts in.
## Returns the clip's length in seconds (0 when there is no clip), also in
## headless runs, where nothing is played.
func voice(text: String, role := "control", id := "") -> float:
	var texts: Array[String] = [text]
	var ids: Array[String] = [id]
	return voice_lines(texts, role, ids)


## Speaks several lines one after the other (a story card). Returns the total length.
func voice_lines(texts: Array[String], role := "narrator", ids: Array[String] = []) -> float:
	var lines: Array[Dictionary] = []
	var total := 0.0
	for i in texts.size():
		var id: String = ids[i] if i < ids.size() else ""
		var stream := _voice_stream(texts[i], id)
		if stream != null:
			lines.append({"stream": stream, "id": id if id != "" else texts[i], "role": role})
			total += stream.get_length()
	if role == "narrator" or _line.get("role", "narrator") == "narrator":
		stop_voice()
		_voice_queue.append_array(lines)
		_next_voice()
		return total
	if lines.is_empty():
		return total  # not recorded: nothing to cut for
	# A teach page replaces the one before it: only the page on screen is read.
	if str(lines[0]["id"]).begins_with("teach:"):
		_voice_queue = _voice_queue.filter(func(l: Dictionary) -> bool: return not str(l["id"]).begins_with("teach:"))
		if str(_line["id"]).begins_with("teach:"):
			_voice_queue = lines + _voice_queue
			_next_voice()
			return total
	_voice_queue.append_array(lines)
	advance_voice(0.0)  # the one before may have finished its word
	return total


## A screen change: cuts the line being said and drops those waiting.
func stop_voice() -> void:
	if not _line.is_empty() and _line_t < _speaking_s(_line) - VOICE_TAIL_S:
		_log("VOICE CUT %s %.1f s left" % [_line["id"], _speaking_s(_line) - _line_t])
	for l in _voice_queue:
		_log("VOICE CUT %s never said" % l["id"])
	_voice_queue.clear()
	_line = {}
	if _voice != null:
		_voice.stop()
		_static.stop()


## The id of the line being said ("" = quiet).
func voice_line() -> String:
	return str(_line.get("id", ""))


func is_speaking() -> bool:
	return _voice != null and _voice.playing


## The bus the line being (or last) spoken uses.
func voice_bus() -> String:
	return {"control": "Comms", "narrator": "Voice", "solkin": "Solkin"}.get(_voice_role, "Voice")


## Moves the line being said on by dt seconds. A waiting line starts when it
## ends, or, after a countdown number, as soon as the word is out.
func advance_voice(dt: float) -> void:
	if _line.is_empty():
		return
	_line_t += dt
	var length: float = (_line["stream"] as AudioStream).get_length()
	if not _voice_queue.is_empty() and _speaking_s(_line) < length and _line_t >= _speaking_s(_line):
		_next_voice()
	elif _silent() and _line_t >= length:
		_next_voice()  # no player to say it has finished


## How long a line holds the channel: a countdown number's clip is mostly the
## silence after the word, and the next number must land on its second.
func _speaking_s(line: Dictionary) -> float:
	var length: float = (line["stream"] as AudioStream).get_length()
	return minf(Tuning.VOICE_COUNT_WORD_S, length) if line["id"] in Tuning.VOICE_COUNT_LINES else length


## The demo soak reads these to check that no line is cut.
func _log(what: String) -> void:
	if GameState.has_arg("--soak"):
		print(what)


## Where Houston is heard from: a mission id, or "menu" (Earth's side).
func set_radio_location(location: String) -> void:
	_radio_location = location
	var bus := AudioServer.get_bus_index("Comms")
	RadioFilter.apply(bus, RadioFilter.strength(location))
	_static.volume_db = RadioFilter.params(RadioFilter.strength(location))["static_db"]


func radio_location() -> String:
	return _radio_location


## A mission scene (res://missions/<id>/...) sets the radio while it is in the tree.
func _on_node_added(node: Node) -> void:
	if not node is Mission:
		return
	var parts := node.scene_file_path.trim_prefix("res://").split("/")
	if parts.size() < 2 or parts[0] != "missions":
		return
	var id := parts[1]
	set_radio_location(id)
	node.tree_exiting.connect(func() -> void:
		if _radio_location == id:
			set_radio_location("menu"), CONNECT_ONE_SHOT)


func _next_voice() -> void:
	_voice.volume_db = 0.0
	_dropout_left = 0.0
	_line_t = 0.0
	if _voice_queue.is_empty():
		_line = {}
		_voice.stop()
		_static.stop()
		return
	_line = _voice_queue.pop_front()
	_voice_role = _line["role"]
	_log("VOICE " + str(_line["id"]))
	if _silent():
		return
	_voice.stream = _line["stream"]
	_voice.bus = voice_bus()
	_voice.play()
	if _voice_role == "control":
		_squelch("key_on")
		_static.play()
	else:
		_static.stop()


func _on_voice_finished() -> void:
	if _voice_role == "control":
		_squelch("key_off")
	_next_voice()


## The tones round a transmission: the Quindar tones of the real Houston loop
## (2525 Hz as the key goes down, 2475 Hz as it comes up).
func _squelch(id := "radio") -> void:
	if _silent():
		return
	_radio.stream = _sfx_stream(id)
	_radio.play()


## Fades between tracks, ducks the music under any voice; slight radio dropouts
## while Houston talks.
func _process(delta: float) -> void:
	# Capped: a scene load must not swallow the fade it starts.
	fade_music(minf(delta, 0.1))
	advance_voice(delta)
	duck(delta, _voice.playing)
	if not _voice.playing or _voice_role != "control":
		return
	if _dropout_left > 0.0:
		_dropout_left -= delta
		if _dropout_left <= 0.0:
			_voice.volume_db = 0.0
	elif randf() < RadioFilter.params(RadioFilter.strength(_radio_location))["dropouts_per_s"] * delta:
		_dropout_left = DROPOUT_S
		_voice.volume_db = DROPOUT_DB


func _voice_stream(text: String, id := "") -> AudioStream:
	var path := VoiceLines.clip(text, id)
	return load(path) if path != "" else null


## Headless runs (tests, CI) have no listener, and a stream still playing at
## quit leaks, so nothing is played there.
func _silent() -> bool:
	return AudioServer.get_driver_name() == "Dummy"


func _on_delay_changed(d: float) -> void:
	if _music_delay == null:
		return
	var ms := clampf(d * 90.0, 0.0, 1400.0)
	_music_delay.tap1_active = d > 0.05
	_music_delay.tap1_delay_ms = ms
	_music_delay.feedback_active = d > 0.05
	_music_delay.feedback_delay_ms = maxf(ms, 1.0)
	_music_delay.feedback_level_db = lerpf(-30.0, -7.0, clampf(d / 5.0, 0.0, 1.0))


func _make_buses() -> void:
	for bus_name: String in ["Radio", "Music", "SFX", "Comms", "Voice", "Solkin"]:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
		match bus_name:
			"Radio":
				var band := AudioEffectBandPassFilter.new()
				band.cutoff_hz = 1700.0
				band.resonance = 0.6
				AudioServer.add_bus_effect(idx, band)
				var dist := AudioEffectDistortion.new()
				dist.mode = AudioEffectDistortion.MODE_LOFI
				dist.drive = 0.25
				AudioServer.add_bus_effect(idx, dist)
			"Comms":
				RadioFilter.build(idx)
				_add_lift(idx, Tuning.HOUSTON_GAIN_DB)
			"Voice":
				var room := AudioEffectReverb.new()
				room.room_size = 0.25
				room.wet = 0.08
				room.dry = 1.0
				AudioServer.add_bus_effect(idx, room)
				_add_lift(idx, Tuning.NARRATOR_GAIN_DB)
			"Solkin":
				var shift := AudioEffectPitchShift.new()
				shift.pitch_scale = 0.82
				AudioServer.add_bus_effect(idx, shift)
				var chorus := AudioEffectChorus.new()
				chorus.wet = 0.35
				AudioServer.add_bus_effect(idx, chorus)
				var echo := AudioEffectReverb.new()
				echo.room_size = 0.85
				echo.spread = 1.0
				echo.wet = 0.3
				echo.dry = 0.9
				AudioServer.add_bus_effect(idx, echo)
			"Music":
				_music_delay = AudioEffectDelay.new()
				_music_delay.dry = 1.0
				_music_delay.tap1_level_db = -8.0
				_music_delay.tap2_active = false
				AudioServer.add_bus_effect(idx, _music_delay)


## The game's own gain for a voice, kept off the bus volume (the player's slider)
## and limited so it never clips.
func _add_lift(bus: int, gain_db: float) -> void:
	var lift := AudioEffectHardLimiter.new()
	lift.pre_gain_db = gain_db
	lift.ceiling_db = -1.0
	AudioServer.add_bus_effect(bus, lift)


func _sfx_stream(id: String) -> AudioStream:
	if _sfx.has(id):
		return _sfx[id]
	var stream: AudioStream = null
	if SFX_FILES.has(id):
		stream = load(SFX_FILES[id])
	else:
		match id:
			"alarm":
				stream = _wav([[880.0, 0.11, 0.5], [0.0, 0.04, 0.0], [660.0, 0.11, 0.5],
						[0.0, 0.04, 0.0], [880.0, 0.11, 0.5], [0.0, 0.04, 0.0], [660.0, 0.11, 0.5]], "square")
			"packet":
				stream = _wav([[1600.0, 0.035, 0.25]], "sine")
			"click":
				stream = _wav([[2200.0, 0.015, 0.3]], "square")
			"impact":
				stream = _wav([[0.0, 0.35, 0.8]], "noise")
			"pickup":
				stream = _wav([[660.0, 0.06, 0.4], [990.0, 0.1, 0.4]], "sine")
			"powerup":
				stream = _wav([[523.0, 0.06, 0.4], [659.0, 0.06, 0.4], [784.0, 0.06, 0.4], [1046.0, 0.14, 0.4]], "sine")
			"upload":
				stream = _wav([[400.0, 0.08, 0.35], [600.0, 0.08, 0.35], [900.0, 0.08, 0.35], [1200.0, 0.12, 0.35]], "square")
			"uplink":   # cargo safe in orbit: two rising notes, the second ringing on
				stream = _wav([[784.0, 0.11, 0.4], [1175.0, 0.09, 0.45], [1175.0, 0.2, 0.25]], "sine")
			"coin":
				stream = _wav([[1318.5, 0.035, 0.3], [1975.5, 0.11, 0.25]], "sine")
			"chime":
				stream = _wav([[1046.5, 0.09, 0.35], [1318.5, 0.09, 0.35], [1568.0, 0.09, 0.35],
						[2093.0, 0.4, 0.3]], "sine")
			"key_on":
				stream = _wav([[2525.0, 0.25, 0.12]], "sine")
			"key_off":
				stream = _wav([[2475.0, 0.25, 0.12]], "sine")
			"radio":
				stream = _wav([[0.0, 0.07, 0.3], [1200.0, 0.05, 0.2]], "noise")
	if stream != null:
		_sfx[id] = stream
	return stream


## notes: [[freq_hz (0 = rest or noise), seconds, volume 0..1], ...]
func _wav(notes: Array, wave: String) -> AudioStreamWAV:
	var data := PackedByteArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for n: Array in notes:
		var freq: float = n[0]
		var frames := int(n[1] * MIX_RATE)
		var vol: float = n[2]
		var start := data.size()
		data.resize(start + frames * 2)
		for i in frames:
			var t := float(i) / MIX_RATE
			var env := minf(1.0, minf(i / 80.0, (frames - i) / 200.0))
			var s := 0.0
			if wave == "noise" and freq == 0.0:
				s = rng.randf_range(-1.0, 1.0) * (1.0 - float(i) / frames)
			elif freq > 0.0:
				var ph := fmod(t * freq, 1.0)
				s = (1.0 if ph < 0.5 else -1.0) * 0.6 if wave == "square" else sin(TAU * ph)
			data.encode_s16(start + i * 2, int(clampf(s * vol * env, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


## Two seconds of faint hiss, looped under Houston's lines.
func _static_loop() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(2 * MIX_RATE * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for i in data.size() / 2:
		data.encode_s16(i * 2, int(rng.randf_range(-1.0, 1.0) * 16000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = data.size() / 2
	return wav


## An 8-second soft arpeggio loop on `root` Hz.
func _music_loop(root: float) -> AudioStreamWAV:
	var steps := [0, 7, 12, 15, 12, 7, 3, 10]
	var notes := []
	for bar in 4:
		var shift: int = [0, -2, -4, -5][bar]
		for s: int in steps:
			notes.append([root * pow(2.0, (s + shift) / 12.0), 0.25, 0.35])
	var wav := _wav(notes, "sine")
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = wav.data.size() / 2
	return wav



## A stream still playing when the engine shuts down leaks (Godot 4.6), and
## stopping in _exit_tree is too late, so stop on the window close request.
## Debug's --capture stops the music itself before it quits.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and get_tree().auto_accept_quit:  # not while asking
		_stop_all()


## Stops music, radio and every sound effect.
func _stop_all() -> void:
	_music_track = ""
	_voice_queue.clear()
	_line = {}
	_music.clear()
	_music_out.clear()
	for p: AudioStreamPlayer in _players + [_radio, _voice, _static, _preview]:
		p.stop()
