class_name RunShock
extends RefCounted
## CB-005: what an impact does to the picture, scaled by its distance from the
## camera: a shake, and dust that briefly cuts visibility. Both stop at once
## when `fair` is false (another hazard is about to reach the rover, blackout,
## or the "glitches" flag off: GlitchFX's guards). HUD brackets and command
## markers ignore the dust.

## How much of the view the dust has taken, 0..1.
var dust := 0.0

var _shake := ChaseShake.new()
var _peak := 0.0
var _age := INF


static func strength(distance: float) -> float:
	return clampf(inverse_lerp(Tuning.RUN_IMPACT_FAR_M, Tuning.RUN_IMPACT_NEAR_M, distance), 0.0, 1.0)


func hit(distance: float) -> void:
	var s := strength(distance)
	if s <= 0.0:
		return
	_shake.add(s)
	_peak = maxf(s, dust)
	_age = 0.0


## Every frame, after the camera is placed.
func step(delta: float, camera: Camera3D, fair: bool) -> void:
	_age += delta
	if not fair:
		_peak = 0.0
	_shake.apply(camera, delta, fair)
	# up in a fifth of a second (the blast reaching the lens), then settling
	var rise := minf(_age / 0.2, 1.0)
	var fall := clampf(1.0 - _age / Tuning.RUN_IMPACT_DUST_S, 0.0, 1.0)
	dust = _peak * rise * fall
