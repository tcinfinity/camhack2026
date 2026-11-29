class_name ChaseSfx
extends Node
## The chase's sounds, synthesised like Audio's placeholder tones and played on
## its "SFX" bus. Add one to the chase scene.
##   sfx.play("blast")                  # "whistle" "blast" "heartbeat" "hit" "destroyed"
##   sfx.incoming(shot_id, seconds_left)  # every frame: one rising whistle per missile

signal played(id: String, from_s: float)

const IDS: Array[String] = ["whistle", "blast", "heartbeat", "hit", "destroyed"]
const MIX_RATE := 22050
const WHISTLE_S := 2.0
const VOICES := 4
const BURST_GAP_S := 0.28       # matches the fireballs of ChaseHit
const LENGTHS := {"whistle": WHISTLE_S, "blast": 1.4, "heartbeat": 0.4, "hit": 0.4, "destroyed": 2.2}

static var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _whistled := {}             # missile keys already sounding


func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)


## Starts the whistle when `seconds_left` reaches WHISTLE_S; a late first call
## joins part-way through, so it always peaks at the impact.
func incoming(key: int, seconds_left: float) -> void:
	if seconds_left > WHISTLE_S or seconds_left <= 0.0 or _whistled.has(key):
		return
	_whistled[key] = true
	play("whistle", WHISTLE_S - seconds_left)


func play(id: String, from_s := 0.0, volume_db := 0.0) -> void:
	var wav := stream(id)
	if wav == null:
		push_warning("ChaseSfx.play: unknown id '%s'" % id)
		return
	played.emit(id, from_s)
	# Nothing is heard headless, and a stream still playing at quit leaks.
	if _players.is_empty() or AudioServer.get_driver_name() == "Dummy":
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = wav
	p.volume_db = volume_db
	p.play(from_s)


## Silences everything and forgets the missiles (a restart).
func stop() -> void:
	_whistled.clear()
	for p in _players:
		p.stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and get_tree().auto_accept_quit:  # not while asking
		stop()


static func stream(id: String) -> AudioStreamWAV:
	if not id in IDS:
		return null
	if not _streams.has(id):
		_streams[id] = _synth(id)
	return _streams[id]


static func _synth(id: String) -> AudioStreamWAV:
	var length: float = LENGTHS[id]
	var frames := int(length * MIX_RATE)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var phase := 0.0
	var low := 0.0              # low-passed noise
	for i in frames:
		var t := float(i) / MIX_RATE
		var p := t / length
		var noise := rng.randf_range(-1.0, 1.0)
		var s := 0.0
		match id:
			"whistle":   # rising and swelling to the impact, with a slight flutter
				phase += (lerpf(520.0, 2300.0, p * p) + 25.0 * sin(TAU * 11.0 * t)) / MIX_RATE
				s = sin(TAU * phase) * lerpf(0.08, 0.5, p) + noise * 0.08 * p * p
			"blast":     # a crack over a falling boom
				low += (noise - low) * lerpf(0.35, 0.03, minf(p * 2.0, 1.0))
				phase += lerpf(95.0, 32.0, p) / MIX_RATE
				s = (low * 1.4 + sin(TAU * phase) * 0.6) * exp(-3.2 * t) + noise * 0.5 * exp(-40.0 * t)
			"heartbeat": # lub-dub; the harmonic carries on small speakers
				for thump: Array in [[0.0, 82.0, 0.8], [ChaseProximity.DUB_AT_S, 68.0, 0.55]]:
					var x: float = t - thump[0]
					if x >= 0.0:
						var f: float = thump[1]
						s += (sin(TAU * f * x) + 0.4 * sin(TAU * f * 2.0 * x)) * float(thump[2]) * exp(-28.0 * x)
			"hit":       # struck metal
				s = (sin(TAU * 310.0 * t) + sin(TAU * 467.0 * t) + sin(TAU * 811.0 * t)) * 0.22 * exp(-9.0 * t) \
						+ noise * 0.6 * exp(-30.0 * t)
			"destroyed": # three bursts over a dying groan
				low += (noise - low) * 0.12
				var burst := 0.0
				for n in 3:
					var x := t - n * BURST_GAP_S
					if x >= 0.0:
						burst += exp(-6.0 * x)
				phase += lerpf(240.0, 45.0, p) / MIX_RATE
				s = low * burst * 1.1 + (fmod(phase, 1.0) - 0.5) * 0.45 * (1.0 - p)
		var env := minf(1.0, minf(i / 60.0, (frames - i) / 300.0))
		data.encode_s16(i * 2, int(clampf(s * env, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = data
	return wav
