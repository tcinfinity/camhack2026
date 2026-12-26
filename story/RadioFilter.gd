class_name RadioFilter
extends RefCounted
## Houston's radio: what the Comms bus does to his voice, from one strength
## (0 = a clean studio link, 1 = the worst link). Applied at run time, so the
## recorded clips stay clean. Owner: A.


## Strength at a location: a mission id, or "menu" (hub, cards, Earth's side).
static func strength(location: String) -> float:
	return float(Tuning.RADIO_STRENGTH.get(location, Tuning.RADIO_STRENGTH["menu"]))


## {low_hz, high_hz: the band; makeup_db: what a narrower band costs in loudness; drive, gain_db: distortion; static_db: the hiss
## under a line; dropouts_per_s}
static func params(s: float) -> Dictionary:
	s = clampf(s, 0.0, 1.0)
	return {
		"low_hz": lerpf(270.0, 520.0, s),
		"high_hz": lerpf(4100.0, 2300.0, s),
		"makeup_db": lerpf(8.0, 14.0, s),
		"drive": lerpf(0.05, 0.4, s),
		"static_db": lerpf(-46.0, -26.0, s),
		"dropouts_per_s": maxf(s - 0.5, 0.0) * 1.2,
	}


## Adds the radio chain to an empty bus.
static func build(bus: int) -> void:
	var high := AudioEffectHighPassFilter.new()
	var low := AudioEffectLowPassFilter.new()
	for f: AudioEffectFilter in [high, low]:
		f.db = AudioEffectFilter.FILTER_24DB  # a real voice channel ends abruptly
		AudioServer.add_bus_effect(bus, f)
	# The transmitter levels the voice hard, then clips it a little.
	var comp := AudioEffectCompressor.new()
	comp.threshold = -26.0
	comp.ratio = 8.0
	comp.attack_us = 500.0
	comp.release_ms = 120.0
	AudioServer.add_bus_effect(bus, comp)
	var dist := AudioEffectDistortion.new()
	dist.mode = AudioEffectDistortion.MODE_LOFI
	AudioServer.add_bus_effect(bus, dist)
	apply(bus, strength("menu"))


static func apply(bus: int, s: float) -> void:
	var p := params(s)
	for i in AudioServer.get_bus_effect_count(bus):
		var fx := AudioServer.get_bus_effect(bus, i)
		if fx is AudioEffectHighPassFilter:
			fx.cutoff_hz = p["low_hz"]
		elif fx is AudioEffectLowPassFilter:
			fx.cutoff_hz = p["high_hz"]
		elif fx is AudioEffectCompressor:
			fx.gain = p["makeup_db"]
		elif fx is AudioEffectDistortion:
			fx.drive = p["drive"]
