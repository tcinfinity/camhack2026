extends RefCounted
## The dev skip (CB-005): every upgrade, Earth weapon and missile the final
## fight needs. Owner: final boss.

const BUILDINGS := {"command_hab": 3, "comms_array": 3, "optics_lab": 2, "workshop": 3,
	"refinery": 2, "water_plant": 3, "sensor_mast": 2, "armoury": 3}
const MODULES: Array[String] = ["shield", "auto_turret", "tachyon_lance"]
const MISSILES := 8
const TRUST := 3


static func grant() -> void:
	for id: String in BUILDINGS:
		GameState.buildings[id] = BUILDINGS[id]
	Loadout.restore_garage({"chassis": ["pathfinder"], "modules": MODULES})
	Loadout.from_dict({"chassis": "pathfinder", "modules": MODULES})
	for id: String in EarthArsenal.IDS:
		EarthArsenal.grant(id)
	GameState.story[Shipments.MISSILES] = MISSILES
	GameState.solkin_trust = maxi(GameState.solkin_trust, TRUST)
