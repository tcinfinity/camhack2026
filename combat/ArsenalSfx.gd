class_name ArsenalSfx
extends Node
## The orbital weapons' sounds, synthesised like ChaseSfx and played on the
## "SFX" bus: "call" (the platform answers), "incoming" (rods falling), "impact",
## "charge" (the array spinning up), "beam" (the sweep), "rumble" (the ground
## after any big weapon, for WeaponShake). Owner: WS-2.

signal played(id: String)

const MIX_RATE := 22050
const LENGTHS := {"call": 0.5, "incoming": 1.2, "impact": 1.6, "charge": 2.5, "beam": 1.6,
		"rumble": 1.1}

static var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for i in 3:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)


func play(id: String, volume_db := 0.0) -> void:
	played.emit(id)
	# Nothing is heard headless, and a stream still playing at quit leaks.
	if _players.is_empty() or AudioServer.get_driver_name() == "Dummy":
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = stream(id)
	p.volume_db = volume_db
	p.play()


static func stream(id: String) -> AudioStreamWAV:
	if not _streams.has(id):
		_streams[id] = _synth(id)
	return _streams[id]


static func _synth(id: String) -> AudioStreamWAV:
	var length: float = LENGTHS[id]
	var frames := int(length * MIX_RATE)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var phase := 0.0
	var low := 0.0              # low-passed noise
	for i in frames:
		var t := float(i) / MIX_RATE
		var p := t / length
		var noise := rng.randf_range(-1.0, 1.0)
		var s := 0.0
		match id:
			"call":      # two clean blips, a fifth apart
				var f := 880.0 if t < 0.22 else 1320.0
				s = sin(TAU * f * t) * 0.3 * (1.0 if fmod(t, 0.22) < 0.16 else 0.0)
			"incoming":  # a falling shriek, swelling
				phase += lerpf(2600.0, 600.0, p) / MIX_RATE
				low += (noise - low) * 0.3
				s = (sin(TAU * phase) * 0.35 + low * 0.25) * p * p
			"impact":    # a deep double boom
				low += (noise - low) * lerpf(0.3, 0.02, p)
				phase += lerpf(80.0, 26.0, p) / MIX_RATE
				var again := exp(-5.0 * (t - 0.18)) if t > 0.18 else 0.0
				s = (low * 1.3 + sin(TAU * phase) * 0.7) * (exp(-4.0 * t) + again * 0.8)
			"charge":    # a whine climbing over a hum that pulses faster
				phase += lerpf(140.0, 1500.0, p * p) / MIX_RATE
				s = sin(TAU * phase) * 0.25 * p + sin(TAU * 70.0 * t) * 0.25 * (0.5 + 0.5 * sin(TAU * lerpf(3.0, 14.0, p) * t))
			"beam":      # a hard electric drone
				phase += (190.0 + 8.0 * sin(TAU * 31.0 * t)) / MIX_RATE
				s = (fmod(phase, 1.0) - 0.5) * 0.7 + sin(TAU * phase * 6.01) * 0.2 + noise * 0.15
				s *= 1.0 - p * p
			"rumble":    # mostly felt: filtered noise over a low throb
				low += (noise - low) * 0.025
				s = (low * 3.0 + sin(TAU * 38.0 * t) * 0.5) * exp(-2.6 * t)
		var env := minf(1.0, minf(i / 60.0, (frames - i) / 300.0))
		data.encode_s16(i * 2, int(clampf(s * env, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = data
	return wav
