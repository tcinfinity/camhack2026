extends Node
## Bosses and telemetry dead zones (CB-003 §6). Data: data/bosses.json. Owner:
## WS-7. Nothing here acts by itself: the hub (or a demo) opens a dead zone and
## the fight reports the defeat.

const DATA := "res://data/bosses.json"
const THREAT := "EXTREME"
const WARNING := "A destroyed rover loses its modules."
const FINAL := "silence"
const SKIP_ARG := "--boss-final"
const SKIP_SCENE := "res://bosses/silence/SilenceDemo.tscn"

var _data := {}


func _ready() -> void:
	if GameState.has_arg(SKIP_ARG):
		# Let the title settle first: swapping mid-setup leaves its focus calls
		# on a freed screen.
		for i in 2:
			await get_tree().process_frame
		dev_final_boss()


## The dev skip (CB-005): straight to the final fight with every upgrade, Earth
## weapon and missile it needs. The dev panel and --boss-final call this.
func dev_final_boss() -> void:
	Cutscene.skip_all()
	get_tree().paused = false
	get_tree().change_scene_to_file(SKIP_SCENE)


func def(boss_id: String) -> BossDef:
	var bosses: Dictionary = _load().get("bosses", {})
	return BossDef.from_dict(boss_id, bosses[boss_id]) if bosses.has(boss_id) else null


func chunk(chunk_id: String) -> Dictionary:
	return _load().get("chunks", {}).get(chunk_id, {})


## The site goes dark and Houston reports it (with advice the first time ever).
## False if the boss is unknown, beaten, or already there.
func open_dead_zone(boss_id: String) -> bool:
	var boss := def(boss_id)
	if boss == null or StoryDirector.flag(boss_id + "_defeated") \
			or SiteRegistry.telemetry_lost(boss.site):
		return false
	SiteRegistry.set_telemetry_lost(boss.site, true, boss_id)
	Link.radio("boss_dead_zone")
	if not StoryDirector.flag("dead_zone_warned"):
		StoryDirector.set_flag("dead_zone_warned")
		Link.radio("boss_dead_zone_first")
	return true


## Telemetry comes back and the story moves on.
func defeated(boss_id: String) -> void:
	var boss := def(boss_id)
	if boss == null:
		return
	SiteRegistry.set_telemetry_lost(boss.site, false)
	Link.radio("boss_%s_down" % boss_id)
	StoryDirector.set_flag(boss_id + "_defeated")
	StoryDirector.on_event("boss_defeated")


## The briefing card before a fight. A soft gate: the player can always go.
func briefing(boss_id: String) -> Dictionary:
	var boss := def(boss_id)
	if boss == null:
		return {}
	var recommended: Array = boss.recommended.map(func(r: Dictionary) -> Dictionary:
		return {"item": r["item"], "done": _met(r)})
	return {"name": boss.name, "site": boss.site, "threat": THREAT, "warning": WARNING,
		"recommended": recommended}


## The hub checklist that gates a story beat: [{"item": String, "done": bool}],
## with "fit" on what is put right at the loadout.
## Only the final boss has one.
func readiness(boss_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if boss_id != FINAL:
		return out
	var need := Tuning.SILENCE_MISSILES_NEEDED
	var have := Shipments.missiles()
	out.assign([
		{"item": "Earth missiles shipped: %d / %d" % [mini(have, need), need], "done": have >= need},
		{"item": "Armoury tier 3", "done": Buildings.tier("armoury") >= 3},
		{"item": "Comms Array tier 3: relay satellite", "done": Buildings.tier("comms_array") >= 3},
		{"item": "Laser array in orbit", "done": EarthArsenal.owned("laser_array") > 0},
		{"item": "Orbital interceptor in orbit", "done": EarthArsenal.owned("orbital_interceptor") > 0},
		{"item": "Tachyon lance fitted", "done": "tachyon_lance" in Loadout.modules, "fit": true},
		{"item": "Shield fitted", "done": "shield" in Loadout.modules, "fit": true},
		{"item": "The Solkin's trust",
			"done": GameState.solkin_trust >= Tuning.SILENCE_TRUST_NEEDED},
	])
	return out


## Normal play may start the fight only with the whole checklist met.
func can_enter(boss_id: String) -> bool:
	var items := readiness(boss_id)
	return not items.is_empty() and items.all(func(i: Dictionary) -> bool: return i["done"])


## True if all that is still unmet can be put right at the loadout (a wrecked
## rover takes its modules with it), so the player may go there.
func can_fit_out(boss_id: String) -> bool:
	var items := readiness(boss_id)
	return not items.is_empty() and items.all(func(i: Dictionary) -> bool:
		return i["done"] or i.get("fit", false))


func _met(r: Dictionary) -> bool:
	if r.has("trust"):
		return GameState.solkin_trust >= int(r["trust"])
	return Buildings.tier(r["building"]) >= int(r["tier"])


func _load() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if parsed is Dictionary:
			_data = parsed
		else:
			push_error("Bosses: %s is not a JSON object" % DATA)
	return _data
