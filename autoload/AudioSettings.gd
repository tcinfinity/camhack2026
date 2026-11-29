class_name AudioSettings
extends RefCounted
## The player's volume sliders: one 0..1 value per channel, applied to the audio
## buses (on top of the game's own mix; 0 mutes). Stored by GraphicsSettings with
## the other settings, edited in the Esc menu. Owner: A.

## channel -> [label, buses]
const CHANNELS := {
	"master": ["Master", ["Master"]],
	"music": ["Music", ["Music"]],
	"sfx": ["Effects", ["SFX"]],
	"narration": ["Narration", ["Voice"]],
	"radio": ["Houston radio", ["Comms", "Radio"]],
	"solkin": ["Solkin voices", ["Solkin"]],
}


## M (SettingsMenu): every sound off for the session, on top of the sliders,
## which keep their values.
static var muted := false


static func defaults() -> Dictionary:
	var out := {}
	for id: String in CHANNELS:
		out[id] = 1.0
	return out


## The volumes to start with: the saved ones for a player, the game's own mix for
## --demo and unattended runs.
static func at_start(saved: Dictionary, unattended: bool) -> Dictionary:
	return defaults() if unattended else saved


static func apply(volumes: Dictionary) -> void:
	for id: String in CHANNELS:
		set_channel(id, float(volumes.get(id, 1.0)))


static func set_channel(id: String, v: float) -> void:
	for bus: String in CHANNELS[id][1]:
		var i := AudioServer.get_bus_index(bus)
		if i == -1:
			continue
		AudioServer.set_bus_mute(i, v <= 0.0 or (muted and id == "master"))
		AudioServer.set_bus_volume_db(i, linear_to_db(clampf(v, 0.0001, 1.0)))
