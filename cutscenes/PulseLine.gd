class_name PulseLine
extends RefCounted
## One line of Solkin speech (CB-003 §7.1): a pulse of light per letter on Mars,
## and the HUD's decoding of it, letter by letter, `lag` seconds behind.

## Share of a letter's beat that the light stays on.
const LIT := 0.7

var text := ""
var start := 0.0
var letter_s := 0.2
var lag := 0.0


func _init(line := "", at := 0.0, per_letter := 0.2, decode_lag := 0.0) -> void:
	text = line
	start = at
	letter_s = maxf(per_letter, 0.01)
	lag = maxf(decode_lag, 0.0)


## Light on the speaker, 0..1, at time t. A space is a dark beat.
func glow(t: float) -> float:
	var beat := (t - start) / letter_s
	var i := floori(beat)
	if i < 0 or i >= text.length() or text[i] == " ":
		return 0.0
	var k := (beat - i) / LIT
	return sin(PI * k) * 0.4 + 0.6 if k < 1.0 else 0.0


## What has been decoded by time t.
func decoded(t: float) -> String:
	var since := t - start - lag
	if since < 0.0:
		return ""
	return text.left(floori(since / letter_s + 0.0001) + 1)


## When the last letter has been decoded.
func end() -> float:
	return start + maxi(text.length() - 1, 0) * letter_s + lag
