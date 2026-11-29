class_name BossMusic
extends RefCounted
## The synthesised boss loops (CB-005). The fights now play the recorded battle
## track (Audio.MUSIC_FILES); these are left for the cue demo's waveforms.
## Notes are mixed round the end of the buffer into its start, so the loop is
## seamless.

const MIX_RATE := CueSynth.MIX_RATE
const PEAK := 0.75
## track -> [beats per minute, bass notes (semitones above `root`, one per half
## beat), root Hz]. The pattern repeats `bars` times.
const TRACKS := {
	"miniboss": {"bpm": 144.0, "bars": 4, "root": 73.42,   # D
			"bass": [0, 0, 12, 0, 0, 1, 0, 0], "drive": false},
	"final_boss": {"bpm": 162.0, "bars": 8, "root": 55.0,  # A
			"bass": [0, 0, 12, 0, 6, 0, 1, 0], "drive": true},
}
## The final boss's bass climbs a bar at a time.
const CLIMB := [0, 0, 1, 1, 3, 3, 6, 5]

static var _streams := {}
static var _lock := Mutex.new()   # Cues prewarms on a worker thread


static func stream(track: String) -> AudioStreamWAV:
	if not TRACKS.has(track):
		return null
	_lock.lock()
	if not _streams.has(track):
		_streams[track] = CueSynth.wav(_render(TRACKS[track]), PEAK, true)
	var out: AudioStreamWAV = _streams[track]
	_lock.unlock()
	return out


static func _render(t: Dictionary) -> PackedFloat32Array:
	var beat: float = 60.0 / t["bpm"]
	var bars: int = t["bars"]
	var drive: bool = t["drive"]
	var root: float = t["root"]
	var out := PackedFloat32Array()
	out.resize(int(bars * 4 * beat * MIX_RATE))
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for bar in bars:
		var start := bar * 4 * beat
		var shift: int = CLIMB[bar] if drive else (1 if bar == bars - 1 else 0)
		for step in 8:   # the bass ostinato
			var note: int = t["bass"][step] + shift
			_tone(out, start + step * beat * 0.5, beat * 0.45, root * pow(2.0, note / 12.0), 0.35, 9.0)
		for b in 4:      # kick on every beat, snare on 2 and 4
			_kick(out, start + b * beat, 0.8)
			if b % 2 == 1:
				_hiss(out, start + b * beat, 0.14, 0.35, 28.0, rng)
		for h in (16 if drive else 8):   # ticking hats
			_hiss(out, start + h * beat * (0.25 if drive else 0.5), 0.03, 0.12, 120.0, rng)
		# A high, uneasy pad: a semitone clash over the root.
		for semi: int in [24, 25 if bar % 2 == 1 else 31]:
			_pad(out, start, 4 * beat, root * pow(2.0, (semi + shift) / 12.0), 0.07)
		if drive:        # war drums into the bar
			for d in 3:
				_kick(out, start + (3.25 + d * 0.25) * beat, 0.5 + d * 0.15)
	return out


static func _tone(out: PackedFloat32Array, at: float, seconds: float, freq: float, vol: float, decay: float) -> void:
	var from := int(at * MIX_RATE)
	var n := int(seconds * MIX_RATE)
	for i in n:
		var x := float(i) / MIX_RATE
		var s := sin(TAU * freq * x) + sin(TAU * freq * 2.0 * x) * 0.5 + sin(TAU * freq * 3.0 * x) * 0.33
		var env := minf(1.0, minf(i / 60.0, (n - i) / 200.0)) * exp(-decay * x * 0.5)
		out[(from + i) % out.size()] += s * vol * env


static func _kick(out: PackedFloat32Array, at: float, vol: float) -> void:
	var from := int(at * MIX_RATE)
	var phase := 0.0
	for i in int(0.22 * MIX_RATE):
		var x := float(i) / MIX_RATE
		phase += (45.0 + 90.0 * exp(-35.0 * x)) / MIX_RATE
		out[(from + i) % out.size()] += sin(TAU * phase) * vol * exp(-16.0 * x) * minf(i / 30.0, 1.0)


static func _hiss(out: PackedFloat32Array, at: float, seconds: float, vol: float, decay: float,
		rng: RandomNumberGenerator) -> void:
	var from := int(at * MIX_RATE)
	for i in int(seconds * MIX_RATE):
		var x := float(i) / MIX_RATE
		out[(from + i) % out.size()] += rng.randf_range(-1.0, 1.0) * vol * exp(-decay * x) * minf(i / 20.0, 1.0)


static func _pad(out: PackedFloat32Array, at: float, seconds: float, freq: float, vol: float) -> void:
	var from := int(at * MIX_RATE)
	var n := int(seconds * MIX_RATE)
	for i in n:
		var x := float(i) / MIX_RATE
		var env := minf(1.0, minf(i / 2000.0, (n - i) / 2000.0))
		out[(from + i) % out.size()] += sin(TAU * freq * x) * vol * env * (0.7 + 0.3 * sin(TAU * 6.0 * x))
