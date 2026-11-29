class_name EarthRumble
extends Node
## Placeholder engine sound (CB-002 §1.2: rumble, then crackle): two generated
## loops on Audio's SFX bus whose loudness follows the thrust. Audio.sfx() has
## only one-shot tones, so the loops live here. Owner: E.

const MIX_RATE := 22050
const LOOP_S := 2.0
const FADE_SAMPLES := 1200
const SILENT_DB := -60.0

var _rumble := AudioStreamPlayer.new()
var _crackle := AudioStreamPlayer.new()
var _enabled := false


func _init() -> void:
	# Parented at once: they are freed with this node even when audio is off.
	add_child(_rumble)
	add_child(_crackle)


func _ready() -> void:
	# Headless has no listener, and a stream still playing when a capture quits
	# leaks (see Audio._silent / _notification).
	_enabled = AudioServer.get_driver_name() != "Dummy" and not GameState.has_arg("--capture")
	if not _enabled:
		return
	_rumble.stream = _loop(false)
	_crackle.stream = _loop(true)
	for p: AudioStreamPlayer in [_rumble, _crackle]:
		p.bus = "SFX"
		p.volume_db = SILENT_DB


## engine 0..1; distance_fade 0..1 fades it out as the rocket gets away.
func set_level(engine: float, distance_fade := 1.0) -> void:
	if not _enabled:
		return
	_apply(_rumble, engine * distance_fade, -2.0)
	_apply(_crackle, clampf((engine - 0.45) * 1.8, 0.0, 1.0) * distance_fade, -7.0)


func _apply(p: AudioStreamPlayer, level: float, full_db: float) -> void:
	if level <= 0.01:
		p.stop()
		return
	p.volume_db = full_db + linear_to_db(level)
	if not p.playing:
		p.play()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and get_tree().auto_accept_quit:  # not while asking
		_rumble.stop()
		_crackle.stop()


## Brown noise under a 36 Hz throb, or sparse sharp pops; the end fades into
## the start so the loop has no click.
func _loop(crackle: bool) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 if crackle else 6
	var n := int(MIX_RATE * LOOP_S)
	var samples := PackedFloat32Array()
	samples.resize(n + FADE_SAMPLES)
	var brown := 0.0
	var pop := 0.0
	for i in samples.size():
		var white := rng.randf_range(-1.0, 1.0)
		if crackle:
			if rng.randf() < 0.0022:
				pop = rng.randf_range(0.4, 1.0)
			samples[i] = white * pop
			pop *= 0.985
		else:
			brown = clampf(brown * 0.995 + white * 0.06, -1.0, 1.0)
			var t := float(i) / MIX_RATE
			samples[i] = brown * 0.85 + sin(TAU * 36.0 * t) * 0.18 * (0.7 + 0.3 * sin(TAU * 7.0 * t))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := samples[i]
		if i < FADE_SAMPLES:
			s = lerpf(samples[n + i], s, float(i) / FADE_SAMPLES)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = n
	return wav
