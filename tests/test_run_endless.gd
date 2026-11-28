extends "res://tests/TestCase.gd"
## Endless prospecting runs (CB-002 §2.2): chunk generation and difficulty.

const SITES: Array[String] = ["plains_of_dust", "ash_ridge", "deep_canyon", "polar_rim"]


func after() -> void:
	GameState.demo_mode = false


func test_pools_are_well_formed_and_hazards_stay_off_the_joints() -> void:
	var data := RunGenerator.pools()
	for id: String in data["chunks"]:
		var c: Dictionary = data["chunks"][id]
		for e: Dictionary in c.get("hazards", []) + c.get("events", []):
			var at := float(e["at"])
			var end := at + float(e.get("length", 0.0))
			check(at >= Tuning.RUN_CHUNK_EDGE_M and end <= float(c["length"]) - Tuning.RUN_CHUNK_EDGE_M,
				"%s: %s at %.0f clear of the joints" % [id, e["type"], at])
	for site in SITES:
		var tiers: Array = data["sites"].get(site, [])
		check(tiers.size() == 3, "%s has three tiers" % site)
		for pool: Array in tiers:
			for id: String in pool:
				check(data["chunks"].has(id), "%s: unknown chunk %s" % [site, id])


func test_generation_is_deterministic() -> void:
	var a := _road("deep_canyon", 7, 3000.0)
	var b := _road("deep_canyon", 7, 3000.0)
	var c := _road("deep_canyon", 8, 3000.0)
	check_eq(_ids(a), _ids(b), "same seed, same road")
	check(_ids(a) != _ids(c), "another seed, another road")


func test_every_site_is_fair_at_length() -> void:
	for site in SITES:
		for run_seed in 5:
			var chunks := _road(site, run_seed, 4000.0)
			var rows: Array = []   # [at, blocked rock lanes]
			for chunk in chunks:
				for h: Dictionary in chunk["hazards"]:
					rows.append([h["at"], h["lanes"] if h["type"] == "rock" else []])
				for e: Dictionary in chunk["events"]:
					if e["type"] == "eruption":
						check(e["lanes"].size() < Tuning.RUN_LANES, "%s: eruption leaves a lane" % site)
			rows.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
			var worst := INF
			for i in rows.size():
				check(rows[i][1].size() < Tuning.RUN_LANES, "%s: rocks never block every lane" % site)
				if i > 0:
					worst = minf(worst, rows[i][0] - rows[i - 1][0])
			check(worst >= 2.0 * Tuning.RUN_CHUNK_EDGE_M, "%s seed %d: hazard rows %.0f m apart"
				% [site, run_seed, worst])


func test_pads_come_every_300_to_500_m() -> void:
	for site in SITES:
		var chunks := _road(site, 3, 6000.0)
		var last := 0.0
		var count := 0
		for chunk in chunks:
			for pad: float in chunk["pads"]:
				check(pad - last >= Tuning.BANK_PAD_EVERY_MIN_M - 0.01
					and pad - last <= Tuning.BANK_PAD_EVERY_MAX_M + 0.01,
					"%s: pad %.0f m after the last" % [site, pad - last])
				last = pad
				count += 1
		check(count >= 12, "%s: %d pads over 6 km" % [site, count])
	GameState.demo_mode = true
	var demo := _road("deep_canyon", 1, 600.0)
	var first := INF
	for chunk in demo:
		for pad: float in chunk["pads"]:
			first = minf(first, pad)
	check(first > 150.0 and first < 400.0, "demo: an early pad at %.0f m" % first)


func test_difficulty_grows_with_distance() -> void:
	check_eq(RunGenerator.tier_at(0.0), 0, "tier 0 at the start")
	check_eq(RunGenerator.tier_at(5000.0), 2, "top tier far out")
	check_near(RunGenerator.speed_mult(0.0), 1.0, 0.001, "normal speed at the start")
	check(RunGenerator.speed_mult(2000.0) > RunGenerator.speed_mult(500.0), "faster further out")
	check(RunGenerator.speed_mult(1e6) <= Tuning.RUN_SPEED_MULT_MAX, "capped")
	check_near(RunGenerator.delay_at(0.0), Tuning.RUN_DELAY_START, 0.001, "starts at the base delay")
	check(RunGenerator.delay_at(2000.0) > RunGenerator.delay_at(200.0), "delay grows")
	check(RunGenerator.delay_at(2000.0, 0.5) < RunGenerator.delay_at(2000.0), "relay upgrade helps")
	check(RunGenerator.delay_at(1e6) <= Tuning.RUN_RELAY_DELAY_MAX, "delay capped")
	var early := _hazards_per_km(_road("deep_canyon", 2, 400.0), 400.0)
	var late := 0.0
	for chunk in _road("deep_canyon", 2, 4000.0):
		if chunk["start"] >= 1200.0:
			late += chunk["hazards"].size() + chunk["events"].size()
	late /= 2.8
	check(late > early, "denser further out: %.1f vs %.1f per km" % [late, early])


func test_chunks_append_to_a_continuous_road() -> void:
	var gen := RunGenerator.new("ash_ridge", 4)
	var level := RunLevel.endless("ash_ridge")
	while level.length < 3000.0:
		level.append_chunk(gen.next_chunk())
	check_near(level.length, gen.distance, 0.01, "length")
	var worst := 0.0
	var highest := 0.0
	for seg in level.segments:
		var joint: float = seg["start"]
		worst = maxf(worst, absf(level.height_at(joint - 0.01) - level.height_at(joint + 0.01)))
		highest = maxf(highest, absf(level.height_at(joint)))
	check(worst < 0.01, "no steps at the joints (%.3f m)" % worst)
	check(highest <= Tuning.RUN_HEIGHT_LIMIT_M + 7.3, "stays near the start height (%.1f m)" % highest)
	var copy := level.road_snapshot()
	level.append_chunk(gen.next_chunk())
	check(copy.length < level.length and copy.segments.size() < level.segments.size(), "a real copy")


func _road(site: String, run_seed: int, metres: float) -> Array:
	var gen := RunGenerator.new(site, run_seed)
	var out := []
	while gen.distance < metres:
		out.append(gen.next_chunk())
	return out


func _ids(chunks: Array) -> Array:
	return chunks.map(func(c: Dictionary) -> String: return c["id"])


func _hazards_per_km(chunks: Array, metres: float) -> float:
	var n := 0
	for chunk in chunks:
		n += chunk["hazards"].size() + chunk["events"].size()
	return n / (metres / 1000.0)
