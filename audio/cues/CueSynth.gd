class_name CueSynth
extends RefCounted
## The scene cues' sounds (CB-005), synthesised like Audio's placeholder tones.
## Every cue is scaled to its own peak, so the mix is set by CUES alone.
## Play them through Audio.cues (Cues.gd).

const MIX_RATE := 22050
const INCOMING_S := 2.0      # asteroid_incoming: how long before the impact it starts
const FADE_S := 0.12         # a loop's end is faded into its start

## id -> [seconds, peak 0..1, loops]
const CUES := {
	# landing
	"land_wind": [3.0, 0.45, true], "gust": [1.6, 0.7, false], "throttle": [2.0, 0.65, true],
	"low_fuel": [0.8, 0.5, true], "touchdown_soft": [0.7, 0.5, false],
	"touchdown_hard": [0.9, 0.75, false], "touchdown_crash": [1.8, 0.85, false],
	"reentry": [2.5, 0.7, true],
	# base arrival
	"base_wind": [4.0, 0.25, true], "hab_hum": [2.0, 0.22, true],
	# scene change
	"transition": [0.9, 0.6, false],
	# asteroid
	"asteroid_incoming": [INCOMING_S, 0.55, false], "asteroid_boom": [1.6, 0.85, false],
	"debris": [1.5, 0.5, false],
	# base building
	"holo_shimmer": [2.0, 0.2, true], "build_confirm": [0.35, 0.45, false],
	"build_complete": [1.3, 0.5, false],
	# loadout
	"equip_chassis": [0.3, 0.55, false], "equip_module": [0.18, 0.45, false],
	"equip_weapon": [0.32, 0.55, false], "equip_shield": [0.45, 0.45, false],
	"equip_consumable": [0.14, 0.4, false], "shield_hum": [2.0, 0.22, true],
	# bosses and finds
	"miniboss_sting": [2.0, 0.75, false], "final_boss_sting": [3.2, 0.85, false],
	"lumenite_found": [2.2, 0.5, false],
}

static var _streams := {}
static var _lock := Mutex.new()   # Cues prewarms on a worker thread


static func is_loop(id: String) -> bool:
	return CUES.has(id) and CUES[id][2]


static func is_ready(id: String) -> bool:
	_lock.lock()
	var ready := _streams.has(id)
	_lock.unlock()
	return ready


static func stream(id: String) -> AudioStreamWAV:
	if not CUES.has(id):
		return null
	if not is_ready(id):   # synthesised outside the lock: twice at worst
		var length: float = CUES[id][0]
		var loops: bool = CUES[id][2]
		var n := int(length * MIX_RATE)
		# low_fuel already loops on silence: a fade would swallow its first beep.
		var extra := int(FADE_S * MIX_RATE) if loops and id != "low_fuel" else 0
		var samples := _render(id, n + extra, length)
		for i in extra:
			samples[i] = lerpf(samples[n + i], samples[i], float(i) / extra)
		samples.resize(n)
		if not loops:   # no click at either end
			for i in n:
				samples[i] *= minf(1.0, minf(i / 60.0, (n - 1 - i) / 400.0))
		var made := wav(samples, CUES[id][1], loops)
		_lock.lock()
		if not _streams.has(id):
			_streams[id] = made
		_lock.unlock()
	_lock.lock()
	var out: AudioStreamWAV = _streams[id]
	_lock.unlock()
	return out


## 16-bit mono, scaled so the loudest sample is `peak`.
static func wav(samples: PackedFloat32Array, peak: float, loops: bool) -> AudioStreamWAV:
	var top := 0.0001
	for s in samples:
		top = maxf(top, absf(s))
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(samples[i] / top * peak * 32767.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = MIX_RATE
	out.data = data
	if loops:
		out.loop_mode = AudioStreamWAV.LOOP_FORWARD
		out.loop_end = samples.size()
	return out


static func _render(id: String, n: int, length: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var low := 0.0       # low-passed noise, gentle
	var deep := 0.0      # low-passed noise, rumble
	var phase := 0.0     # for swept tones
	var held := 0.0      # sample-and-hold, for glitches and debris
	var env := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		var p := t / length
		var noise := rng.randf_range(-1.0, 1.0)
		low += (noise - low) * 0.18
		deep += (noise - deep) * 0.025
		var s := 0.0
		match id:
			"land_wind":       # whistling dust storm
				var swell := 0.7 + 0.3 * sin(TAU * t / length)
				phase += (620.0 + 140.0 * sin(TAU * 2.0 * t / length)) / MIX_RATE
				s = (deep * 3.0 + (low - deep) * 0.8 + sin(TAU * phase) * 0.06) * swell
			"gust":            # a rush that swells and passes
				var bell := pow(sin(PI * p), 2.0)
				low += (noise - low) * (0.05 + 0.4 * bell)
				s = low * bell
			"throttle":        # engine roar: rumble, rasp and a throb
				s = deep * 3.5 + (low - deep) * 0.7 + _sine(48.0, t) * 0.25 * (0.7 + 0.3 * _sine(11.0, t))
			"low_fuel":        # two short beeps, then a gap
				var into := fmod(t, 0.2)
				if into < 0.11 and t < 0.4:   # soft edges: no click
					s = _square(1180.0, t) * minf(1.0, minf(into, 0.11 - into) / 0.004)
			"touchdown_soft":  # legs settle, a little dust
				s = _thump(t, 90.0, 12.0) + low * 0.35 * exp(-7.0 * t)
			"touchdown_hard":  # heavy thud and a creaking strut
				s = _thump(t, 62.0, 8.0) * 1.3 + low * exp(-6.0 * t) \
						+ _sine(233.0 + 30.0 * _sine(6.0, t), t) * 0.25 * exp(-4.0 * t)
			"touchdown_crash": # impact, torn metal, falling pieces
				if rng.randf() < 0.002:
					env = rng.randf_range(0.4, 1.0)
				env *= 0.996
				s = _thump(t, 48.0, 4.0) + low * 1.6 * exp(-2.6 * t) + noise * env * (1.0 - p) * 0.7 \
						+ (_sine(317.0, t) + _sine(523.0, t)) * 0.18 * exp(-3.5 * t)
			"reentry":         # plasma roar with crackle
				if rng.randf() < 0.003:
					env = rng.randf_range(0.3, 1.0)
				env *= 0.99
				s = deep * 3.0 + low * (0.9 + 0.2 * _sine(3.2, t)) + noise * env * 0.5
			"base_wind":       # thin, high, lonely
				var breath := 0.55 + 0.45 * sin(TAU * t / length)
				phase += (840.0 + 90.0 * sin(TAU * t / length * 3.0)) / MIX_RATE
				s = (low - deep) * breath + sin(TAU * phase) * 0.05 * breath * breath
			"hab_hum":         # 55 Hz mains with harmonics and air handling
				s = _sine(55.0, t) * 0.5 + _sine(110.0, t) * 0.3 + _sine(220.5, t) * 0.1 + low * 0.12
			"transition":      # whoosh in from the right, then a glitch stutter
				var rise := pow(sin(PI * minf(p / 0.75, 1.0) * 0.5), 2.0)
				low += (noise - low) * (0.04 + 0.5 * rise)
				s = low * rise * (1.0 if p < 0.7 else maxf(0.0, 1.0 - (p - 0.7) * 4.0))
				if p > 0.55:
					if i % 90 == 0:
						held = rng.randf_range(-1.0, 1.0)
					if fmod(t, 0.07) < 0.035:
						s += held * 0.45 + _square(90.0 + 1400.0 * absf(held), t) * 0.2
			"asteroid_incoming":  # rising tone, pulsing faster and faster
				phase += lerpf(280.0, 1500.0, p * p) / MIX_RATE
				var pulse := fmod(3.0 * t + 4.0 * t * t, 1.0)
				s = (sin(TAU * phase) + sin(TAU * phase * 2.0) * 0.25) * lerpf(0.25, 1.0, p) \
						* (1.0 if pulse < 0.55 else 0.25)
			"asteroid_boom":   # crack over a falling boom
				phase += lerpf(88.0, 26.0, minf(p * 2.0, 1.0)) / MIX_RATE
				s = (deep * 4.0 + sin(TAU * phase)) * exp(-2.8 * t) + noise * 0.8 * exp(-35.0 * t)
			"debris":          # stones pattering down, thinning out
				if rng.randf() < 0.004 * (1.0 - p):
					env = rng.randf_range(0.3, 1.0)
					held = rng.randf_range(300.0, 1600.0)
				env *= 0.985
				s = (noise * 0.6 + _sine(held, t) * 0.5) * env
			"holo_shimmer":    # glassy partials beating against each other
				s = (_sine(880.0, t) + _sine(883.0, t) + _sine(1320.0, t) * 0.6 + _sine(1324.5, t) * 0.6) \
						* (0.6 + 0.4 * _sine(5.0, t))
			"build_confirm":   # two firm notes up
				var second := t >= 0.12
				var f := 659.25 if second else 440.0
				var since := t - 0.12 if second else t
				s = (_sine(f, t) + _square(f, t) * 0.2) * exp(-9.0 * since)
			"build_complete":  # a rising major chord left ringing
				for k in 4:
					var x := t - k * 0.11
					if x >= 0.0:
						var f: float = [523.25, 659.25, 783.99, 1046.5][k]
						s += _sine(f, x) * exp(-2.8 * x) * minf(x * 200.0, 1.0)
			"equip_chassis":   # a heavy clunk
				s = _thump(t, 105.0, 16.0) + (_sine(410.0, t) + _sine(655.0, t)) * 0.2 * exp(-20.0 * t) \
						+ noise * exp(-120.0 * t)
			"equip_module":    # a latch
				for at: float in [0.0, 0.07]:
					if t >= at:
						s += (noise * 0.6 + _sine(1900.0, t)) * exp(-90.0 * (t - at))
			"equip_weapon":    # rack and lock
				for at: float in [0.0, 0.14]:
					if t >= at:
						var x := t - at
						s += low * 2.0 * exp(-35.0 * x) + (_sine(720.0, x) + _sine(1130.0, x)) * 0.35 * exp(-28.0 * x)
			"equip_shield":    # a field coming up
				phase += lerpf(220.0, 880.0, sqrt(p)) / MIX_RATE
				s = (sin(TAU * phase) + sin(TAU * phase * 1.5) * 0.5) * (1.0 - p) + noise * 0.4 * exp(-80.0 * t)
			"equip_consumable":  # a soft pop into the rack
				phase += lerpf(900.0, 320.0, p) / MIX_RATE
				s = sin(TAU * phase) * exp(-22.0 * t)
			"shield_hum":      # wavering field
				s = (_sine(130.0, t) + _sine(195.0, t) * 0.5 + _sine(390.0, t) * 0.15) * (0.75 + 0.25 * _sine(7.0, t))
			"miniboss_sting":  # two brass stabs and a low hit
				for hit: Array in [[0.0, 146.83], [0.32, 138.59]]:
					if t >= float(hit[0]):
						var x: float = t - hit[0]
						s += _brass(hit[1], x) * exp(-2.4 * x)
				s += _thump(t, 55.0, 5.0)
			"final_boss_sting":  # a falling tritone over a long roar
				for hit: Array in [[0.0, 110.0], [0.45, 103.83], [0.9, 77.78]]:
					if t >= float(hit[0]):
						var x: float = t - hit[0]
						s += _brass(hit[1], x) * exp(-1.3 * x) + _thump(x, 41.0, 4.0)
				s += deep * 2.5 * (1.0 - p)
			"lumenite_found":  # crystal arpeggio with a long shimmer
				for k in 5:
					var x := t - k * 0.13
					if x >= 0.0:
						var f: float = [880.0, 1174.66, 1318.51, 1760.0, 2349.32][k]
						s += (_sine(f, x) + _sine(f * 2.01, x) * 0.25) * exp(-2.6 * x) * minf(x * 300.0, 1.0)
		out[i] = s
	return out


static func _sine(freq: float, t: float) -> float:
	return sin(TAU * freq * t)


static func _square(freq: float, t: float) -> float:
	return 0.6 if fmod(freq * t, 1.0) < 0.5 else -0.6


## A drum-like hit: a low sine that dies away.
static func _thump(t: float, freq: float, decay: float) -> float:
	return sin(TAU * freq * t) * exp(-decay * t) * minf(t * 400.0, 1.0)


## A buzzy chord voice: the first few harmonics of a sawtooth, slightly detuned.
static func _brass(freq: float, t: float) -> float:
	var s := 0.0
	for k in range(1, 6):
		s += (sin(TAU * freq * k * t) + sin(TAU * freq * 1.006 * k * t)) / (2.0 * k)
	return s * minf(t * 60.0, 1.0)
