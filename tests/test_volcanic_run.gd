extends "res://tests/TestCase.gd"
## CB-005 volcanic map on surface runs: the chunk pool is well formed and fair
## at every joint, and VolcanicRun follows a growing road.

var made: Array[Node] = []


func after() -> void:
	for n in made:
		n.free()
	made.clear()
	HUD.clear()


func _placed(def: Dictionary, key: String, from: float) -> Array:
	var out := []
	for e: Dictionary in def.get(key, []):
		var copy := e.duplicate(true)
		copy["at"] = from + float(e["at"])
		out.append(copy)
	return out


func test_ash_ridge_is_a_volcanic_run_and_the_first_maps_are_not() -> void:
	check(VolcanicSite.uses("ash_ridge"), "ash ridge")
	check(VolcanicSite.uses("cinder_fields"), "cinder fields")
	for site: String in ["plains_of_dust", "deep_canyon", "polar_rim"]:
		check(not VolcanicSite.uses(site), site)


func test_the_pool_is_well_formed() -> void:
	var data := VolcanicSite.chunks()
	var chunks: Dictionary = data["chunks"]
	check(chunks.has("start") and chunks.has("pad"), "the generator needs start and pad")
	check_eq(data["tiers"].size(), 3, "three tiers")
	for pool: Array in data["tiers"]:
		for id: String in pool:
			check(chunks.has(id), "unknown chunk " + id)
	var used := {}
	for id: String in chunks:
		var c: Dictionary = chunks[id]
		for e: Dictionary in c.get("hazards", []) + c.get("events", []):
			used[e["type"]] = true
			var at := float(e["at"])
			check(at >= Tuning.RUN_CHUNK_EDGE_M and at <= float(c["length"]) - Tuning.RUN_CHUNK_EDGE_M,
				"%s: %s at %.0f clear of the joints" % [id, e["type"], at])
	for type: String in LavaRules.TYPES:
		check(used.has(type), type + " appears")


func test_every_pair_of_chunks_is_fair() -> void:
	var chunks: Dictionary = VolcanicSite.chunks()["chunks"]
	for a: String in chunks:
		for b: String in chunks:
			var events := []
			var hazards := []
			var from := 0.0
			for def: Dictionary in [chunks[a], chunks[b]]:
				events.append_array(_placed(def, "events", from))
				hazards.append_array(_placed(def, "hazards", from))
				from += float(def["length"])
			var bad := LavaRules.unfair(events, hazards)
			check(bad.is_empty(), "%s then %s: %s" % [a, b, bad])


func test_volcanic_run_follows_a_growing_road() -> void:
	var level := RunLevel.endless("ash_ridge")
	level.append_chunk({"slope": 0.0, "length": 300.0,
		"events": [{"type": "lava_bomb", "lane": 1, "at": 60.0}]})
	var env := MarsEnvironment.new()
	var road := Node3D.new()
	road.add_child(MeshInstance3D.new())
	var run := VolcanicRun.new()
	for n: Node in [env, road, run]:
		tree.root.add_child(n)
		made.append(n)
	run.setup(level, env, road)
	check(road.get_child(0).material_override is ShaderMaterial, "basalt on the road already built")
	var later := MeshInstance3D.new()
	road.add_child(later)
	check(later.material_override is ShaderMaterial, "and on what streams in")
	check_eq(run.hazards.items.size(), 1, "the first event")
	var stretches := run.scenery.get_child_count()
	level.append_chunk({"slope": 0.0, "length": 300.0,
		"events": [{"type": "ash_cloud", "at": 360.0}]})
	var rover := RunRover.new()
	rover.level = level
	rover.speed = Tuning.RUN_SPEEDS[rover.speed_step]
	rover.distance = 30.0
	run.tick(rover)
	check_eq(run.hazards.items.size(), 2, "the new chunk's event, once")
	check(run.scenery.get_child_count() > stretches, "more scenery")
	check(run.next_impact_in() < INF, "the bomb is warned")
