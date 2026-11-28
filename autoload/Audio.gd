extends Node
## Audio facade. STUB: every call is a no-op until Worker A implements it.
## See docs/CONTRACTS.md §Audio.

## Plays a one-shot placeholder sound. ids: "alarm", "packet", "impact", "pickup",
## "powerup", "upload", "click".
func sfx(_id: String) -> void:
	pass


## Starts looping music for a mission ("launch", "run", "mining", "" to stop).
func music(_track: String) -> void:
	pass
