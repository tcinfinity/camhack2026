class_name IceView
extends Node3D
## The ice on screen: the sheets, and ICE · LOW GRIP before the rover gets there.

var _track: IceTrack
var _warned_to := -INF   # patches starting before this have been announced


func build(level: RunLevel, track: IceTrack, from_index := 0) -> void:
	_track = track
	for i in range(from_index, track.patches.size()):
		var p: Dictionary = track.patches[i]
		var sheet := PolarLook.ice_patch(level, p["lane"], p["start"], p["end"])
		sheet.set_meta("to", p["end"])
		add_child(sheet)


## Frees sheets that end before `before` metres (endless runs).
func prune(before: float) -> void:
	for sheet in get_children():
		if sheet.get_meta("to") < before:
			sheet.queue_free()


## Every frame, from the DISPLAYED rover.
func update(shown: float, speed: float) -> void:
	if speed <= 0.1 or shown + _track.next_ahead(shown) <= _warned_to:
		return
	var ahead := _track.next_ahead(shown)
	if ahead / speed > IceRules.notice_lead(Link.delay, Tuning.FEED_DELAY):
		return
	# patches that start close together are one warning
	_warned_to = shown + ahead + speed * Tuning.ICE_NOTICE_S
	HUD.notify("ICE · LOW GRIP", "hazard", 3.0, "commands wait for grip")
	Audio.sfx("alarm")
