class_name TrenchShovel
extends RefCounted
## The trench shovel (CB-003 §5.2), on Mars: once DIG arrives it takes
## ECHO_DIG_DEPLOY_S to dig, the rover stays dug in for ECHO_DIG_LASTS_S, then
## the shovel reloads. Times are Link.now timestamps.

var _dug_from := -1.0
var _dug_to := -1.0
var _ready_at := 0.0


## Starts digging at `t`. False (nothing happens) while busy or reloading.
func dig(t: float) -> bool:
	if t < _ready_at:
		return false
	_dug_from = t + Tuning.ECHO_DIG_DEPLOY_S
	_dug_to = _dug_from + Tuning.ECHO_DIG_LASTS_S
	_ready_at = _dug_to + Tuning.ECHO_DIG_RELOAD_S
	return true


func is_digging(t: float) -> bool:
	return t < _dug_from and _dug_from >= 0.0


func is_dug(t: float) -> bool:
	return t >= _dug_from and t < _dug_to


## Seconds until DIG works again (0 = ready).
func reload_left(t: float) -> float:
	return maxf(_ready_at - t, 0.0)
